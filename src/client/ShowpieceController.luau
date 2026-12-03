--!strict
-- Task 15C-2: Lobby Showpiece Walk-Up Bundle Inspect, Prorated Pricing & Buy/Equip UI.
-- - Scans LobbyDressingRoom.Showpieces for all ShowpieceTrigger pads (Common,
--   Epic, and Legendary pedestals work automatically via their BundleId attribute)
-- - Syncs Coins, Owned cosmetics, and Equipped Loadout live from PlayerDataSync
-- - Populates included bundle item rows with rarity strips, color swatches, slot
--   labels, and live OWNED vs. individual coin badges
-- - Computes dynamic prorated bundle quotes via CosmeticsConfig.computeBundleQuote
--   and wires one-click BuyBundle / EquipBundle actions on ShopActionRemote

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local UIStyle = require(script.Parent.UIStyle)

local ShowpieceController = {}
ShowpieceController.__index = ShowpieceController

local P = UIStyle.Palette

type PadEntry = {
	Pad: BasePart,
	BundleId: string,
}

local RARITY_ACCENTS: { [string]: Color3 } = {
	Free = Color3.fromRGB(132, 184, 232),
	Common = P.Lime,
	Rare = P.Cyan,
	Epic = P.Pink,
	Legendary = P.Gold,
}

local RARITY_HEADER_GRAD: { [string]: { Top: Color3, Bot: Color3 } } = {
	Common = { Top = Color3.fromRGB(32, 118, 86), Bot = Color3.fromRGB(22, 56, 62) },
	Rare = { Top = Color3.fromRGB(34, 96, 168), Bot = Color3.fromRGB(22, 42, 88) },
	Epic = { Top = Color3.fromRGB(142, 36, 138), Bot = Color3.fromRGB(54, 22, 86) },
	Legendary = { Top = Color3.fromRGB(172, 112, 22), Bot = Color3.fromRGB(72, 34, 26) },
}

local SLOT_LABELS: { [string]: string } = {
	SkinColor = "SKIN TONE",
	HairStyle = "HAIRSTYLE",
	HairColor = "HAIR COLOR",
	FacialHair = "FACIAL HAIR",
	SleeveStyle = "SLEEVES",
	SockStyle = "SOCK FIT",
	BootColor = "BOOT COLOR",
	BootPattern = "BOOT PATTERN",
	AccessoryHead = "HEADWEAR",
	AccessoryArms = "ARMWEAR",
	AccessoryNeck = "NECKWEAR",
	AccessoryLegs = "LEG TAPE",
	Celebration = "CELEBRATION",
}

local DEFAULT_STATUS_TEXT = "STEP OFF THE PAD OR PRESS [ESC] TO CLOSE"

function ShowpieceController.new(
	shopActionRemote: RemoteEvent,
	dataSyncRemote: RemoteEvent,
	cameraController: any
)
	local self = setmetatable({}, ShowpieceController)

	self.ShopActionRemote = shopActionRemote
	self.DataSyncRemote = dataSyncRemote
	self.CameraController = cameraController
	self.LocalPlayer = Players.LocalPlayer

	self.TriggerPads = {} :: { PadEntry }
	self.PadSet = {} :: { [BasePart]: boolean }

	self.IsOpen = false
	self.ActiveBundleId = nil :: string?
	self.ActivePad = nil :: BasePart?
	self.RequireStepOffPad = nil :: BasePart?
	self.WasMouseLocked = true
	self.StatusHideAt = 0

	self.Coins = (self.LocalPlayer:GetAttribute("Coins") :: number?) or 0
	self.Owned = {} :: { [string]: boolean }
	self.Loadout = CosmeticsConfig.cloneDefaultLoadout()
	for _, item in CosmeticsConfig.Items do
		if CosmeticsConfig.isFreeItem(item.Id) then
			self.Owned[item.Id] = true
		end
	end

	self.LocalPlayer:SetAttribute("ShowpieceModalOpen", false)

	self:_buildUI()
	self:_bindInputs()
	self:_watchShowpieces()

	dataSyncRemote.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		if typeof(payload.coins) == "number" then
			self.Coins = payload.coins
		end
		if typeof(payload.owned) == "table" then
			self.Owned = payload.owned
		end
		if typeof(payload.loadout) == "table" then
			self.Loadout = payload.loadout
		end

		if self.IsOpen then
			self:_refreshBundleView()
		end
	end)

	task.defer(function()
		self.ShopActionRemote:FireServer("RequestSync")
	end)

	return self
end

function ShowpieceController:_registerPad(inst: Instance)
	if not inst:IsA("BasePart") then
		return
	end
	if inst:GetAttribute("IsShowpieceTrigger") ~= true then
		return
	end
	if self.PadSet[inst] then
		return
	end
	local bundleId = inst:GetAttribute("BundleId")
	if typeof(bundleId) ~= "string" or bundleId == "" then
		return
	end

	self.PadSet[inst] = true
	table.insert(self.TriggerPads, {
		Pad = inst,
		BundleId = bundleId,
	})
end

function ShowpieceController:_watchShowpieces()
	task.spawn(function()
		local lobbyFolder = Workspace:WaitForChild("LobbyDressingRoom", 20)
		if not lobbyFolder then
			return
		end
		local showpieces = lobbyFolder:WaitForChild("Showpieces", 20)
		if not showpieces then
			return
		end

		for _, desc in showpieces:GetDescendants() do
			self:_registerPad(desc)
		end
		showpieces.DescendantAdded:Connect(function(desc: Instance)
			self:_registerPad(desc)
		end)
	end)
end

function ShowpieceController:_isInLobby(): boolean
	if self.LocalPlayer:GetAttribute("InLobby") == true then
		return true
	end
	local char = self.LocalPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	return (root ~= nil) and (root.Position.Y >= 60)
end

function ShowpieceController:_isItemOwned(itemId: string): boolean
	return self.Owned[itemId] == true or CosmeticsConfig.isFreeItem(itemId)
end

function ShowpieceController:_isBundleFullyEquipped(bundle: CosmeticsConfig.ShowpieceBundle): boolean
	local loadoutAny = self.Loadout :: any
	for _, itemId in bundle.ItemIds do
		local item = CosmeticsConfig.getItem(itemId)
		if item and CosmeticsConfig.ValidSlots[item.Slot] then
			if loadoutAny[item.Slot] ~= itemId then
				return false
			end
		end
	end
	return true
end

function ShowpieceController:_setStatus(text: string, color: Color3?)
	self.StatusLabel.Text = text
	self.StatusLabel.TextColor3 = color or P.Text
	self.StatusHideAt = os.clock() + 2.8
end

function ShowpieceController:_buildUI()
	local playerGui = self.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("ShowpieceBundleGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "ShowpieceBundleGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 32
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(12, 8, 28)
	backdrop.BackgroundTransparency = 0.34
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = gui

	-- Main Centered Showpiece Modal Card
	local card = Instance.new("Frame")
	card.Name = "ShowpieceCard"
	card.Size = UDim2.new(0, 540, 0, 520)
	card.Position = UDim2.new(0.5, -270, 0.5, -260)
	card.BackgroundColor3 = P.BgDark
	card.BorderSizePixel = 0
	card.ZIndex = 4
	card.Parent = backdrop

	UIStyle.addCorner(card, 18)
	UIStyle.addTriGradient(card, Color3.fromRGB(40, 26, 86), Color3.fromRGB(26, 20, 60), Color3.fromRGB(18, 14, 42), 130)
	local cardStroke = UIStyle.addBorder(card, P.Lime, 2.8)
	local cardGlow = UIStyle.addSoftGlow(card, P.Lime, 18, 7, 0.76)
	UIStyle.addSlopShadow(card, 18, 6)
	UIStyle.addDiagonalStripes(card, 18, P.Purple, 0.91, 8, 24, 5)
	UIStyle.addHalftoneDots(card, 18, P.Cyan, 0.91, 10, 10, 5, 5)

	-- Header Band
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -12, 0, 86)
	header.Position = UDim2.new(0, 6, 0, 6)
	header.BackgroundColor3 = Color3.fromRGB(48, 32, 92)
	header.BorderSizePixel = 0
	header.ZIndex = 7
	header.Parent = card

	UIStyle.addCorner(header, 14)
	local headerGrad = UIStyle.addGradient(header, Color3.fromRGB(32, 118, 86), Color3.fromRGB(22, 56, 62), 90)
	local headerStroke = UIStyle.addBorder(header, P.Lime, 1.8, 0.15)
	UIStyle.addDiagonalStripes(header, 14, Color3.fromRGB(255, 255, 255), 0.90, 7, 16, 8)
	UIStyle.addTopGloss(header, 14, 4)

	local tierLabel = Instance.new("TextLabel")
	tierLabel.Name = "TierLabel"
	tierLabel.Size = UDim2.new(1, -190, 0, 20)
	tierLabel.Position = UDim2.new(0, 16, 0, 10)
	tierLabel.BackgroundTransparency = 1
	tierLabel.Font = Enum.Font.GothamBlack
	tierLabel.TextXAlignment = Enum.TextXAlignment.Left
	tierLabel.Text = "★ COMMON STYLE SHOWPIECE"
	tierLabel.TextColor3 = P.Lime
	tierLabel.TextSize = 12
	tierLabel.ZIndex = 10
	tierLabel.Parent = header
	UIStyle.addTextOutline(tierLabel, P.InkDark, 1.4)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "TitleLabel"
	titleLabel.Size = UDim2.new(1, -190, 0, 32)
	titleLabel.Position = UDim2.new(0, 16, 0, 30)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBlack
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Text = "STREET BALLER"
	titleLabel.TextColor3 = P.Text
	titleLabel.TextSize = 24
	titleLabel.Rotation = -0.6
	titleLabel.ZIndex = 10
	titleLabel.Parent = header
	UIStyle.addTextOutline(titleLabel, P.InkDark, 2.2)

	local taglineLabel = Instance.new("TextLabel")
	taglineLabel.Name = "TaglineLabel"
	taglineLabel.Size = UDim2.new(1, -32, 0, 18)
	taglineLabel.Position = UDim2.new(0, 16, 0, 62)
	taglineLabel.BackgroundTransparency = 1
	taglineLabel.Font = Enum.Font.GothamBold
	taglineLabel.TextXAlignment = Enum.TextXAlignment.Left
	taglineLabel.Text = "CLASSIC CAGE FIT • 7-PIECE COMMON SET"
	taglineLabel.TextColor3 = P.Muted
	taglineLabel.TextSize = 11
	taglineLabel.ZIndex = 10
	taglineLabel.Parent = header

	local coinPill = Instance.new("TextLabel")
	coinPill.Name = "CoinPill"
	coinPill.Size = UDim2.new(0, 120, 0, 32)
	coinPill.Position = UDim2.new(1, -172, 0, 14)
	coinPill.BackgroundColor3 = Color3.fromRGB(36, 22, 62)
	coinPill.BorderSizePixel = 0
	coinPill.Font = Enum.Font.GothamBlack
	coinPill.Text = "★ 0 COINS"
	coinPill.TextColor3 = P.Gold
	coinPill.TextSize = 13
	coinPill.ZIndex = 10
	coinPill.Parent = header
	UIStyle.addCorner(coinPill, 9)
	UIStyle.addBorder(coinPill, P.Gold, 1.8)
	UIStyle.addTextOutline(coinPill, P.InkDark, 1.5)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.new(0, 36, 0, 32)
	closeBtn.Position = UDim2.new(1, -44, 0, 14)
	closeBtn.BackgroundColor3 = P.CoralRed
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = true
	closeBtn.Font = Enum.Font.GothamBlack
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.TextSize = 15
	closeBtn.ZIndex = 10
	closeBtn.Parent = header
	UIStyle.addCorner(closeBtn, 9)
	UIStyle.addGradient(closeBtn, Color3.fromRGB(255, 102, 128), Color3.fromRGB(192, 42, 74), 90)
	UIStyle.addBorder(closeBtn, Color3.fromRGB(255, 194, 208), 1.6)
	UIStyle.addTextOutline(closeBtn, P.InkDark, 1.5)
	closeBtn.MouseButton1Click:Connect(function()
		self:close(true)
	end)

	-- Scrollable Included Items Container
	local itemsScroll = Instance.new("ScrollingFrame")
	itemsScroll.Name = "ItemsScroll"
	itemsScroll.Size = UDim2.new(1, -24, 1, -210)
	itemsScroll.Position = UDim2.new(0, 12, 0, 100)
	itemsScroll.BackgroundColor3 = Color3.fromRGB(24, 18, 50)
	itemsScroll.BackgroundTransparency = 0.25
	itemsScroll.BorderSizePixel = 0
	itemsScroll.ScrollBarThickness = 5
	itemsScroll.ScrollBarImageColor3 = P.Cyan
	itemsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	itemsScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	itemsScroll.ZIndex = 7
	itemsScroll.Parent = card
	UIStyle.addCorner(itemsScroll, 12)
	UIStyle.addBorder(itemsScroll, P.Purple, 1.4, 0.30)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = itemsScroll

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 7)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = itemsScroll

	-- Footer Area (Price Summary + Action Button + Status)
	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.Size = UDim2.new(1, -24, 0, 94)
	footer.Position = UDim2.new(0, 12, 1, -104)
	footer.BackgroundColor3 = Color3.fromRGB(30, 22, 62)
	footer.BorderSizePixel = 0
	footer.ZIndex = 7
	footer.Parent = card
	UIStyle.addCorner(footer, 13)
	UIStyle.addBorder(footer, P.Purple, 1.6, 0.22)

	local priceTitle = Instance.new("TextLabel")
	priceTitle.Name = "PriceTitle"
	priceTitle.Size = UDim2.new(0, 250, 0, 20)
	priceTitle.Position = UDim2.new(0, 14, 0, 10)
	priceTitle.BackgroundTransparency = 1
	priceTitle.Font = Enum.Font.GothamBlack
	priceTitle.TextXAlignment = Enum.TextXAlignment.Left
	priceTitle.Text = "FULL BUNDLE PRICE"
	priceTitle.TextColor3 = P.Muted
	priceTitle.TextSize = 11
	priceTitle.ZIndex = 8
	priceTitle.Parent = footer

	local priceValue = Instance.new("TextLabel")
	priceValue.Name = "PriceValue"
	priceValue.Size = UDim2.new(0, 250, 0, 30)
	priceValue.Position = UDim2.new(0, 14, 0, 30)
	priceValue.BackgroundTransparency = 1
	priceValue.Font = Enum.Font.GothamBlack
	priceValue.TextXAlignment = Enum.TextXAlignment.Left
	priceValue.Text = "1300 COINS"
	priceValue.TextColor3 = P.Gold
	priceValue.TextSize = 21
	priceValue.ZIndex = 8
	priceValue.Parent = footer
	UIStyle.addTextOutline(priceValue, P.InkDark, 1.8)

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "StatusLabel"
	statusLabel.Size = UDim2.new(1, -28, 0, 20)
	statusLabel.Position = UDim2.new(0, 14, 1, -26)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Font = Enum.Font.GothamBold
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
	statusLabel.Text = DEFAULT_STATUS_TEXT
	statusLabel.TextColor3 = P.Muted
	statusLabel.TextSize = 11
	statusLabel.ZIndex = 8
	statusLabel.Parent = footer

	local actionBtn = Instance.new("TextButton")
	actionBtn.Name = "ActionButton"
	actionBtn.Size = UDim2.new(0, 224, 0, 46)
	actionBtn.Position = UDim2.new(1, -238, 0, 12)
	actionBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	actionBtn.BorderSizePixel = 0
	actionBtn.AutoButtonColor = true
	actionBtn.Font = Enum.Font.GothamBlack
	actionBtn.Text = "BUY FULL SET"
	actionBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	actionBtn.TextSize = 15
	actionBtn.ZIndex = 9
	actionBtn.Parent = footer
	UIStyle.addCorner(actionBtn, 11)
	local actionGrad = UIStyle.addGradient(actionBtn, P.Gold, P.Orange, 90)
	local actionStroke = UIStyle.addBorder(actionBtn, Color3.fromRGB(255, 244, 186), 2.0)
	UIStyle.addSlopShadow(actionBtn, 11, 3)
	UIStyle.addTextOutline(actionBtn, P.InkDark, 1.6)

	actionBtn.MouseButton1Click:Connect(function()
		self:_handlePrimaryAction()
	end)

	self.Gui = gui
	self.Backdrop = backdrop
	self.Card = card
	self.CardStroke = cardStroke
	self.CardGlow = cardGlow
	self.HeaderGrad = headerGrad
	self.HeaderStroke = headerStroke
	self.TierLabel = tierLabel
	self.TitleLabel = titleLabel
	self.TaglineLabel = taglineLabel
	self.CoinPill = coinPill
	self.ItemsScroll = itemsScroll
	self.PriceTitle = priceTitle
	self.PriceValue = priceValue
	self.StatusLabel = statusLabel
	self.ActionButton = actionBtn
	self.ActionGrad = actionGrad
	self.ActionStroke = actionStroke
end

function ShowpieceController:_bindInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if not self.IsOpen then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			self:close(true)
		end
	end)
end

function ShowpieceController:_clearItemRows()
	for _, child in self.ItemsScroll:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

function ShowpieceController:_addBundleItemRow(item: CosmeticsConfig.CosmeticItem, order: number)
	local owned = self:_isItemOwned(item.Id)
	local rarityAccent = RARITY_ACCENTS[item.Rarity] or P.Lime
	local slotLabel = SLOT_LABELS[item.Slot] or string.upper(item.Slot)

	local row = Instance.new("Frame")
	row.Name = "BundleItem_" .. item.Id
	row.Size = UDim2.new(1, 0, 0, 50)
	row.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	row.BorderSizePixel = 0
	row.LayoutOrder = order
	row.ZIndex = 8
	row.Parent = self.ItemsScroll
	UIStyle.addCorner(row, 10)

	if owned then
		UIStyle.addGradient(row, Color3.fromRGB(30, 78, 66), Color3.fromRGB(20, 48, 46), 100)
		UIStyle.addBorder(row, P.Lime, 1.6, 0.15)
	else
		UIStyle.addGradient(row, Color3.fromRGB(48, 34, 92), Color3.fromRGB(30, 22, 62), 100)
		UIStyle.addBorder(row, rarityAccent, 1.3, 0.42)
	end

	-- Left rarity accent strip
	local strip = Instance.new("Frame")
	strip.Size = UDim2.new(0, 6, 1, -10)
	strip.Position = UDim2.new(0, 6, 0, 5)
	strip.BackgroundColor3 = rarityAccent
	strip.BorderSizePixel = 0
	strip.ZIndex = 10
	strip.Parent = row
	UIStyle.addCorner(strip, 3)

	local textLeft = 20
	if item.Color then
		local swatch = Instance.new("Frame")
		swatch.Size = UDim2.new(0, 24, 0, 24)
		swatch.Position = UDim2.new(0, 20, 0.5, -12)
		swatch.BackgroundColor3 = item.Color
		swatch.BorderSizePixel = 0
		swatch.ZIndex = 10
		swatch.Parent = row
		UIStyle.addCorner(swatch, 12)
		UIStyle.addBorder(swatch, Color3.fromRGB(244, 248, 255), 1.6)
		textLeft = 52
	end

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -(textLeft + 104), 0, 20)
	nameLbl.Position = UDim2.new(0, textLeft, 0, 6)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBlack
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.Text = if item.VFX then (item.Name .. "  ★") else item.Name
	nameLbl.TextColor3 = if item.Rarity == "Legendary" then P.Gold else P.Text
	nameLbl.TextSize = 13
	nameLbl.ZIndex = 10
	nameLbl.Parent = row
	UIStyle.addTextOutline(nameLbl, P.InkDark, 1.3)

	local subLbl = Instance.new("TextLabel")
	subLbl.Size = UDim2.new(1, -(textLeft + 104), 0, 16)
	subLbl.Position = UDim2.new(0, textLeft, 0, 27)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = Enum.Font.GothamBold
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.TextTruncate = Enum.TextTruncate.AtEnd
	subLbl.Text = string.format("%s  •  %s", slotLabel, item.Description)
	subLbl.TextColor3 = rarityAccent:Lerp(P.Text, 0.45)
	subLbl.TextSize = 10
	subLbl.ZIndex = 10
	subLbl.Parent = row

	local badge = Instance.new("TextLabel")
	badge.Name = "StatusBadge"
	badge.Size = UDim2.new(0, 86, 0, 26)
	badge.Position = UDim2.new(1, -94, 0.5, -13)
	badge.BorderSizePixel = 0
	badge.Font = Enum.Font.GothamBlack
	badge.TextSize = 11
	badge.ZIndex = 10
	badge.Parent = row
	UIStyle.addCorner(badge, 7)

	if owned then
		badge.BackgroundColor3 = P.Lime
		badge.TextColor3 = P.InkDark
		badge.Text = "✓ OWNED"
	else
		badge.BackgroundColor3 = Color3.fromRGB(36, 26, 68)
		badge.TextColor3 = P.Gold
		badge.Text = string.format("%d C", item.Price)
		UIStyle.addBorder(badge, P.Gold, 1.2, 0.35)
	end
end

function ShowpieceController:_refreshBundleView()
	local bundleId = self.ActiveBundleId
	if not bundleId then
		return
	end
	local bundle = CosmeticsConfig.getBundle(bundleId)
	if not bundle then
		return
	end

	local accent = RARITY_ACCENTS[bundle.Rarity] or P.Lime
	local hGrad = RARITY_HEADER_GRAD[bundle.Rarity] or RARITY_HEADER_GRAD.Common

	self.CardStroke.Color = accent
	self.CardGlow.BackgroundColor3 = accent
	local gs = self.CardGlow:FindFirstChildOfClass("UIStroke")
	if gs then
		gs.Color = accent
	end

	self.HeaderGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, hGrad.Top),
		ColorSequenceKeypoint.new(1, hGrad.Bot),
	})
	self.HeaderStroke.Color = accent

	self.TierLabel.Text = string.format("★ %s STYLE SHOWPIECE ★", string.upper(bundle.Rarity))
	self.TierLabel.TextColor3 = accent
	self.TitleLabel.Text = bundle.Name
	self.TaglineLabel.Text = bundle.Tagline
	self.CoinPill.Text = string.format("★ %d COINS", self.Coins)

	-- Rebuild item list
	self:_clearItemRows()
	local order = 1
	for _, itemId in bundle.ItemIds do
		local item = CosmeticsConfig.getItem(itemId)
		if item then
			self:_addBundleItemRow(item, order)
			order += 1
		end
	end

	-- Compute live prorated quote
	local remainingPrice, originalRemaining, missingIds, isFullyOwned =
		CosmeticsConfig.computeBundleQuote(bundleId, self.Owned)
	local totalItems = #bundle.ItemIds
	local ownedCount = totalItems - #missingIds

	if isFullyOwned then
		local equipped = self:_isBundleFullyEquipped(bundle)
		self.PriceTitle.Text = string.format("ALL %d ITEMS UNLOCKED!", totalItems)
		self.PriceTitle.TextColor3 = P.Lime
		self.PriceValue.Text = if equipped then "★ SET EQUIPPED" else "READY TO EQUIP"
		self.PriceValue.TextColor3 = P.Lime

		if equipped then
			self.ActionButton.Text = "★ EQUIPPED"
			self.ActionButton.TextColor3 = P.InkDark
			self.ActionGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, P.Lime),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(44, 178, 108)),
			})
			self.ActionStroke.Color = Color3.fromRGB(214, 255, 228)
		else
			self.ActionButton.Text = "EQUIP FULL SET"
			self.ActionButton.TextColor3 = Color3.fromRGB(255, 255, 255)
			self.ActionGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, P.Cyan),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(48, 114, 224)),
			})
			self.ActionStroke.Color = Color3.fromRGB(192, 244, 255)
		end
	else
		local savings = math.max(0, originalRemaining - remainingPrice)
		if ownedCount > 0 then
			self.PriceTitle.Text = string.format("PRORATED (%d/%d OWNED • WAS %d C)", ownedCount, totalItems, originalRemaining)
		else
			self.PriceTitle.Text = string.format("BUNDLE DEAL • WAS %d C (SAVE %d!)", originalRemaining, savings)
		end
		self.PriceTitle.TextColor3 = P.Cyan
		self.PriceValue.Text = string.format("%d COINS", remainingPrice)
		self.PriceValue.TextColor3 = P.Gold

		if self.Coins >= remainingPrice then
			self.ActionButton.Text = string.format("BUY SET  •  %d C", remainingPrice)
			self.ActionButton.TextColor3 = Color3.fromRGB(255, 255, 255)
			self.ActionGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, P.Gold),
				ColorSequenceKeypoint.new(1, P.Orange),
			})
			self.ActionStroke.Color = Color3.fromRGB(255, 244, 186)
		else
			local need = remainingPrice - self.Coins
			self.ActionButton.Text = string.format("NEED %d MORE C", need)
			self.ActionButton.TextColor3 = P.Muted
			self.ActionGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(58, 46, 90)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(36, 28, 60)),
			})
			self.ActionStroke.Color = Color3.fromRGB(116, 98, 162)
		end
	end
end

function ShowpieceController:_handlePrimaryAction()
	local bundleId = self.ActiveBundleId
	if not bundleId then
		return
	end
	local bundle = CosmeticsConfig.getBundle(bundleId)
	if not bundle then
		return
	end

	local remainingPrice, _, _, isFullyOwned = CosmeticsConfig.computeBundleQuote(bundleId, self.Owned)
	if isFullyOwned then
		if self:_isBundleFullyEquipped(bundle) then
			self:_setStatus("★ You already have the full " .. bundle.Name .. " set equipped!", P.Lime)
			return
		end
		self.ShopActionRemote:FireServer("EquipBundle", bundleId)
		self:_setStatus("★ Equipped full " .. bundle.Name .. " set!", P.Lime)
	elseif self.Coins >= remainingPrice then
		self.ShopActionRemote:FireServer("BuyBundle", bundleId)
		self:_setStatus("★ Purchasing " .. bundle.Name .. " bundle...", P.Gold)
	else
		local need = remainingPrice - self.Coins
		self:_setStatus(string.format("Need %d more coins to unlock %s!", need, bundle.Name), P.CoralRed)
	end
end

function ShowpieceController:open(bundleId: string, pad: BasePart)
	if self.IsOpen then
		return
	end
	if self.LocalPlayer:GetAttribute("LockerRoomOpen") == true then
		return
	end

	local bundle = CosmeticsConfig.getBundle(bundleId)
	if not bundle then
		return
	end

	self.IsOpen = true
	self.ActiveBundleId = bundleId
	self.ActivePad = pad
	self.StatusHideAt = 0
	self.StatusLabel.Text = DEFAULT_STATUS_TEXT
	self.StatusLabel.TextColor3 = P.Muted
	self.LocalPlayer:SetAttribute("ShowpieceModalOpen", true)

	self:_refreshBundleView()
	self.Backdrop.Visible = true

	if self.CameraController then
		self.WasMouseLocked = self.CameraController.MouseLocked == true
		self.CameraController:setMouseLocked(false)
	end
end

function ShowpieceController:close(requireStepOff: boolean?)
	if not self.IsOpen then
		return
	end

	local closedPad = self.ActivePad
	self.IsOpen = false
	self.ActiveBundleId = nil
	self.ActivePad = nil
	if requireStepOff and closedPad then
		self.RequireStepOffPad = closedPad
	end

	self.LocalPlayer:SetAttribute("ShowpieceModalOpen", false)
	self.Backdrop.Visible = false

	if self.CameraController then
		self.CameraController:setMouseLocked(self.WasMouseLocked)
	end
end

local function isRootOnPad(rootPos: Vector3, pad: BasePart): (boolean, boolean)
	local localPos = pad.CFrame:PointToObjectSpace(rootPos)
	local halfX = pad.Size.X * 0.5
	local halfZ = pad.Size.Z * 0.5

	local onPad = (math.abs(localPos.X) <= (halfX + 0.45))
		and (math.abs(localPos.Z) <= (halfZ + 0.45))
		and (localPos.Y >= -1.0 and localPos.Y <= 7.5)

	local steppedClearlyOff = (math.abs(localPos.X) > (halfX + 1.8))
		or (math.abs(localPos.Z) > (halfZ + 1.8))
		or (localPos.Y < -2.0 or localPos.Y > 9.0)

	return onPad, steppedClearlyOff
end

function ShowpieceController:update(_dt: number)
	if self.StatusHideAt > 0 and os.clock() >= self.StatusHideAt then
		self.StatusHideAt = 0
		self.StatusLabel.Text = DEFAULT_STATUS_TEXT
		self.StatusLabel.TextColor3 = P.Muted
	end

	if not self:_isInLobby() then
		if self.IsOpen then
			self:close(false)
		end
		return
	end

	if self.LocalPlayer:GetAttribute("LockerRoomOpen") == true then
		if self.IsOpen then
			self:close(false)
		end
		return
	end

	local char = self.LocalPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not root then
		if self.IsOpen then
			self:close(false)
		end
		return
	end

	local rootPos = root.Position

	if self.RequireStepOffPad then
		local reqPad = self.RequireStepOffPad
		if not reqPad.Parent then
			self.RequireStepOffPad = nil
		else
			local _, steppedOff = isRootOnPad(rootPos, reqPad)
			if steppedOff then
				self.RequireStepOffPad = nil
			end
		end
	end

	if self.IsOpen then
		local activePad = self.ActivePad
		if not activePad or not activePad.Parent then
			self:close(false)
		else
			local _, steppedOff = isRootOnPad(rootPos, activePad)
			if steppedOff then
				self:close(false)
			end
		end
		return
	end

	for _, entry in self.TriggerPads do
		if entry.Pad.Parent and entry.Pad ~= self.RequireStepOffPad then
			local onPad = isRootOnPad(rootPos, entry.Pad)
			if onPad then
				self:open(entry.BundleId, entry.Pad)
				break
			end
		end
	end
end

return ShowpieceController
