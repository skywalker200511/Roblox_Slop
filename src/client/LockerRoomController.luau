--!strict
-- Split Lobby Locker Room (Right Side [L]) & Dedicated Item Shop (Left Side [B])
-- + Live 3D Orbit Preview Camera & Click-Card Try-On / Equip:
-- - Right-side top-right Lobby bar: Coin balance + pop-out "LOCKER ROOM [L]" button
--   with custom jersey-on-hanger icon, 3D arcade lip, animated gloss sweep & hover pop
--   -> Opens the pure Right-Side Locker Room drawer (owned/free items + 1–99 Jersey Number editor)
-- - Left-side Lobby bar: pop-out "ITEM SHOP [B]" button with custom shopping cart icon,
--   3D arcade lip, pulsing glow, animated gloss sweep & hover pop
--   -> Opens the dedicated Left-Side Item Shop drawer with bespoke 60 FPS floating item logos
-- - Clicking ANY item card equips it live on your character (permanent equip for owned
--   Locker Room items; live 3D try-on preview for locked Shop items, automatically
--   restoring your owned outfit when closing the Shop) — same for Celebrations with
--   no separate PREVIEW button.
-- - Smooth 3D orbit preview camera automatically framing the character on the open half
--   of the screen with drag-to-rotate and Front/Back toggle.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local CosmeticIconBuilder = require(script.Parent.CosmeticIconBuilder)
local UIStyle = require(script.Parent.UIStyle)

local LockerRoomController = {}
LockerRoomController.__index = LockerRoomController

local P = UIStyle.Palette

local THEME = {
	Bg = P.BgDark,
	BgTop = Color3.fromRGB(40, 26, 86),
	BgMid = Color3.fromRGB(28, 20, 62),
	BgBottom = Color3.fromRGB(18, 14, 42),
	Panel = P.Panel,
	PanelDark = Color3.fromRGB(30, 22, 62),
	Card = Color3.fromRGB(42, 32, 82),
	CardBottom = Color3.fromRGB(28, 22, 58),
	CardHover = Color3.fromRGB(58, 44, 112),
	Stroke = P.Purple,
	Text = P.Text,
	Muted = P.Muted,
	Gold = P.Gold,
	Green = P.Lime,
	EquippedTop = Color3.fromRGB(32, 92, 74),
	EquippedBottom = Color3.fromRGB(20, 56, 48),
	PreviewTop = Color3.fromRGB(24, 72, 114),
	PreviewBottom = Color3.fromRGB(18, 42, 76),
	DisabledBg = Color3.fromRGB(42, 36, 68),
}

local TABS: { { Id: string, Label: string, Accent: Color3, Dark: Color3 } } = {
	{ Id = "Appearance", Label = "LOOK", Accent = P.Cyan, Dark = Color3.fromRGB(26, 108, 168) },
	{ Id = "Kit", Label = "KIT", Accent = P.Pink, Dark = Color3.fromRGB(168, 40, 108) },
	{ Id = "Boots", Label = "BOOTS", Accent = P.Orange, Dark = Color3.fromRGB(178, 78, 24) },
	{ Id = "Accessories", Label = "GEAR", Accent = P.Lime, Dark = Color3.fromRGB(38, 142, 84) },
	{ Id = "Celebrations", Label = "CELEBS", Accent = P.Gold, Dark = Color3.fromRGB(178, 126, 22) },
}

local TAB_META: { [string]: { Accent: Color3, Dark: Color3 } } = {}
for _, tab in TABS do
	TAB_META[tab.Id] = { Accent = tab.Accent, Dark = tab.Dark }
end

local RARITY_STYLE: { [string]: { Accent: Color3, CardTop: Color3, CardBottom: Color3, PatternAlpha: number } } = {
	Free = {
		Accent = Color3.fromRGB(122, 184, 232),
		CardTop = Color3.fromRGB(42, 36, 82),
		CardBottom = Color3.fromRGB(28, 24, 58),
		PatternAlpha = 0.93,
	},
	Common = {
		Accent = P.Lime,
		CardTop = Color3.fromRGB(30, 68, 72),
		CardBottom = Color3.fromRGB(22, 42, 54),
		PatternAlpha = 0.90,
	},
	Rare = {
		Accent = P.Cyan,
		CardTop = Color3.fromRGB(28, 56, 104),
		CardBottom = Color3.fromRGB(20, 34, 72),
		PatternAlpha = 0.88,
	},
	Epic = {
		Accent = P.Pink,
		CardTop = Color3.fromRGB(78, 30, 114),
		CardBottom = Color3.fromRGB(44, 20, 76),
		PatternAlpha = 0.85,
	},
	Legendary = {
		Accent = P.Gold,
		CardTop = Color3.fromRGB(98, 64, 24),
		CardBottom = Color3.fromRGB(54, 30, 26),
		PatternAlpha = 0.80,
	},
}

local TAB_SLOTS: { [string]: { { Slot: string, Title: string } } } = {
	Appearance = {
		{ Slot = "SkinColor", Title = "SKIN COLOR" },
		{ Slot = "HairStyle", Title = "HAIRSTYLES" },
		{ Slot = "HairColor", Title = "HAIR COLORS" },
		{ Slot = "FacialHair", Title = "FACIAL HAIR" },
	},
	Kit = {
		{ Slot = "SleeveStyle", Title = "SLEEVES & COLLAR" },
		{ Slot = "SockStyle", Title = "SOCK FIT" },
	},
	Boots = {
		{ Slot = "BootColor", Title = "BOOT COLORS" },
		{ Slot = "BootPattern", Title = "BOOT PATTERNS & LEGENDARY TRAILS" },
	},
	Accessories = {
		{ Slot = "AccessoryHead", Title = "HEADWEAR" },
		{ Slot = "AccessoryArms", Title = "ARMS & HANDS" },
		{ Slot = "AccessoryNeck", Title = "NECKWEAR" },
		{ Slot = "AccessoryLegs", Title = "LEG TAPE" },
	},
	Celebrations = {
		{ Slot = "Celebration", Title = "GOAL CELEBRATIONS" },
	},
}

local CAMERA_PRESETS: { [string]: { Dist: number, FocusY: number, PitchDeg: number } } = {
	Appearance = { Dist = 6.2, FocusY = 1.60, PitchDeg = -4 },
	Kit = { Dist = 8.6, FocusY = 0.35, PitchDeg = -6 },
	Boots = { Dist = 5.6, FocusY = -1.95, PitchDeg = -18 },
	Accessories = { Dist = 7.6, FocusY = 0.70, PitchDeg = -5 },
	Celebrations = { Dist = 11.4, FocusY = 0.55, PitchDeg = -6 },
}

local LOCKER_DRAWER_WIDTH = 456
local SHOP_DRAWER_WIDTH = 496
local PREVIEW_DURATION = 3.2

type DrawerUI = {
	Frame: Frame,
	Stroke: UIStroke,
	Glow: Frame,
	ShimmerGrad: UIGradient,
	CoinLabel: TextLabel,
	TabButtons: { [string]: TextButton },
	TabGradients: { [string]: UIGradient },
	TabStrokes: { [string]: UIStroke },
	ItemsScroll: ScrollingFrame,
	StatusBar: TextLabel,
}

type PopButtonHandle = {
	Wrapper: Frame,
	Button: TextButton,
	Scale: UIScale,
	Glow: Frame,
	IconBadge: Frame,
	ShineBar: Frame,
	BasePos: UDim2,
	Hovered: boolean,
	Pressed: boolean,
	CurrentScale: number,
	CurrentLiftY: number,
	CurrentIconRot: number,
	Phase: number,
}

function LockerRoomController.new(
	shopActionRemote: RemoteEvent,
	dataSyncRemote: RemoteEvent,
	cameraController: any
)
	local self = setmetatable({}, LockerRoomController)

	self.ShopActionRemote = shopActionRemote
	self.DataSyncRemote = dataSyncRemote
	self.CameraController = cameraController
	self.LocalPlayer = Players.LocalPlayer
	self.CosmeticPreviewRemote = nil :: RemoteEvent?

	task.spawn(function()
		local remotesFolder = ReplicatedStorage:WaitForChild("Remotes", 10)
		if remotesFolder then
			local re = remotesFolder:WaitForChild("CosmeticPreview", 10)
			if re and re:IsA("RemoteEvent") then
				self.CosmeticPreviewRemote = re
			end
		end
	end)

	self.IsOpen = false
	self.WasMouseLocked = true
	self.ActiveMode = "Locker" -- "Locker" (right drawer) | "Shop" (left drawer)
	self.ActiveTab = "Appearance"

	self.Coins = (self.LocalPlayer:GetAttribute("Coins") :: number?) or 0
	self.Owned = {} :: { [string]: boolean }
	self.Loadout = CosmeticsConfig.cloneDefaultLoadout()
	for _, item in CosmeticsConfig.Items do
		if CosmeticsConfig.isFreeItem(item.Id) then
			self.Owned[item.Id] = true
		end
	end

	-- 3D Orbit preview camera state
	self.OrbitYaw = math.rad(16)
	self.TargetOrbitYaw = math.rad(16)
	self.CurrentDist = 6.8
	self.CurrentFocusY = 1.4
	self.CurrentPitch = math.rad(-5)
	self.ZoomOffset = 0
	self.IsDraggingViewport = false
	self.LastDragX = 0

	-- Live Shop try-on preview state (Slot -> itemId) + Celebration preview state
	self.PreviewOverrides = {} :: { [string]: string }
	self.PreviewingCelebrationId = nil :: string?
	self.PreviewEndTime = 0

	-- Animated gradient, floating shop logo & pop-out button refs
	self.LegendaryGradients = {} :: { UIGradient }
	self.FloatingIcons = {} :: { CosmeticIconBuilder.FloatingIconHandle }
	self.PopButtons = {} :: { PopButtonHandle }

	self.ToastHideAt = 0
	self.StatusHideAt = 0

	self:_buildUI()
	self:_bindInputs()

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

		-- Drop any Shop try-on overrides for items that are now owned (just purchased)
		for slotName, itemId in pairs(self.PreviewOverrides) do
			if self:_isOwned(itemId) then
				self.PreviewOverrides[slotName] = nil
			end
		end

		self:_updateCoinLabels()
		self:_updateResetPreviewButton()
		if self.IsOpen then
			if self.ActiveMode == "Shop" and self:_hasActivePreviewOverrides() then
				self:_pushShopPreviewToServer()
			end
			self:_rebuildItemList()
		end

		if typeof(payload.coinDelta) == "number" and payload.coinDelta ~= 0 then
			local reason = if typeof(payload.reason) == "string" then payload.reason else ""
			self:showCoinToast(payload.coinDelta, reason)
		end
	end)

	self.LocalPlayer:SetAttribute("LockerRoomOpen", false)
	self.LocalPlayer:SetAttribute("LockerPreviewTab", "")

	task.defer(function()
		self.ShopActionRemote:FireServer("RequestSync")
	end)

	return self
end

function LockerRoomController:_isInLobby(): boolean
	if self.LocalPlayer:GetAttribute("InLobby") == true then
		return true
	end
	local char = self.LocalPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	return (root ~= nil) and (root.Position.Y >= 60)
end

function LockerRoomController:_isOwned(itemId: string): boolean
	return self.Owned[itemId] == true or CosmeticsConfig.isFreeItem(itemId)
end

function LockerRoomController:_isEquipped(item: CosmeticsConfig.CosmeticItem): boolean
	return (self.Loadout :: any)[item.Slot] == item.Id
end

function LockerRoomController:_isTryingOn(item: CosmeticsConfig.CosmeticItem): boolean
	if item.Slot == "Celebration" then
		return self.PreviewingCelebrationId == item.Id
	end
	return self.PreviewOverrides[item.Slot] == item.Id
end

function LockerRoomController:_hasActivePreviewOverrides(): boolean
	for _ in pairs(self.PreviewOverrides) do
		return true
	end
	return false
end

function LockerRoomController:_getActiveDrawerUI(): DrawerUI
	if self.ActiveMode == "Shop" then
		return self.ShopDrawerUI
	end
	return self.LockerDrawerUI
end

function LockerRoomController:_updateResetPreviewButton()
	if not self.ResetPreviewBtn then
		return
	end
	local show = self.IsOpen and (self.ActiveMode == "Shop") and self:_hasActivePreviewOverrides()
	self.ResetPreviewBtn.Visible = show
end

function LockerRoomController:_buildMergedPreviewLoadout(): CosmeticsConfig.PlayerLoadout
	local merged = CosmeticsConfig.cloneDefaultLoadout()
	local mergedAny = merged :: any
	local baseAny = self.Loadout :: any
	for slotName in CosmeticsConfig.ValidSlots do
		if typeof(baseAny[slotName]) == "string" then
			mergedAny[slotName] = baseAny[slotName]
		end
	end
	merged.JerseyNumber = self.Loadout.JerseyNumber or 10

	for slotName, itemId in pairs(self.PreviewOverrides) do
		if slotName ~= "Celebration" and CosmeticsConfig.ValidSlots[slotName] then
			mergedAny[slotName] = itemId
		end
	end
	return merged
end

function LockerRoomController:_pushShopPreviewToServer()
	if not self:_isInLobby() then
		return
	end
	local remote = self.CosmeticPreviewRemote
	if not remote then
		local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
		local found = if remotesFolder then remotesFolder:FindFirstChild("CosmeticPreview") else nil
		if found and found:IsA("RemoteEvent") then
			remote = found
			self.CosmeticPreviewRemote = found
		end
	end
	if remote then
		remote:FireServer("ApplyPreview", self:_buildMergedPreviewLoadout())
	end
end

function LockerRoomController:_restoreRealLoadoutOnServer()
	-- Re-equip an already-owned slot (SkinColor) so init.server.luau refreshes the
	-- character rig straight from the authoritative PlayerDataManager profile.
	local ownedSkin = self.Loadout.SkinColor or "skin_light_warm"
	self.ShopActionRemote:FireServer("EquipItem", ownedSkin)
end

function LockerRoomController:clearShopPreviews(skipRebuild: boolean?)
	local hadAny = self:_hasActivePreviewOverrides()
	table.clear(self.PreviewOverrides)
	self:_updateResetPreviewButton()
	if hadAny then
		self:_restoreRealLoadoutOnServer()
		if not skipRebuild and self.IsOpen then
			self:_rebuildItemList()
		end
	end
end

function LockerRoomController:toggleShopTryOn(item: CosmeticsConfig.CosmeticItem)
	if item.Slot == "Celebration" then
		self:startCelebrationPreview(item)
		return
	end

	if self.PreviewOverrides[item.Slot] == item.Id then
		self.PreviewOverrides[item.Slot] = nil
		if self:_hasActivePreviewOverrides() then
			self:_pushShopPreviewToServer()
		else
			self:_restoreRealLoadoutOnServer()
		end
		self:_setStatus("Removed " .. item.Name .. " try-on", THEME.Muted)
	else
		self.PreviewOverrides[item.Slot] = item.Id
		self:_pushShopPreviewToServer()
		local accent = if item.Rarity == "Legendary" then P.Gold else P.Cyan
		self:_setStatus("★ Trying on " .. item.Name .. " — click BUY to unlock!", accent)
	end

	self:_updateResetPreviewButton()
	if self.IsOpen then
		self:_rebuildItemList()
	end
end

function LockerRoomController:startCelebrationPreview(item: CosmeticsConfig.CosmeticItem)
	local char = self.LocalPlayer.Character
	if not char or not char.Parent then
		return
	end

	self.PreviewingCelebrationId = item.Id
	self.PreviewEndTime = os.clock() + PREVIEW_DURATION

	char:SetAttribute("PreviewCelebration", item.Id)
	char:SetAttribute("AnimState", "Celebrate")
	char:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())

	local accent = if item.Rarity == "Legendary" then THEME.Gold else P.Cyan
	if self:_isOwned(item.Id) then
		self:_setStatus("★ Equipped & playing " .. item.Name, P.Lime)
	else
		self:_setStatus("★ Trying on " .. item.Name .. " — click BUY to unlock!", accent)
	end

	if self.IsOpen and self.ActiveTab == "Celebrations" then
		self:_rebuildItemList()
	end
end

function LockerRoomController:stopCelebrationPreview(skipRebuild: boolean?)
	local wasActive = (self.PreviewingCelebrationId ~= nil)
	self.PreviewingCelebrationId = nil
	self.PreviewEndTime = 0

	local char = self.LocalPlayer.Character
	if char and char.Parent then
		char:SetAttribute("PreviewCelebration", "")
		if char:GetAttribute("AnimState") == "Celebrate" then
			char:SetAttribute("AnimState", "Idle")
			char:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
		end
	end

	if wasActive and not skipRebuild and self.IsOpen and self.ActiveTab == "Celebrations" then
		self:_rebuildItemList()
	end
end

-- Builds a bold, tactile 3D arcade pop-out button with a custom icon medallion,
-- chunky extruded lip, pulsing outer glow, animated diagonal light sweep,
-- crisp keycap badge, and smooth hover/press physics.
function LockerRoomController:_createPopOutActionButton(config: {
	Parent: Instance,
	Name: string,
	Size: UDim2,
	Position: UDim2,
	Title: string,
	Subtitle: string,
	Hotkey: string,
	GradColors: { Color3 },
	BorderColor: Color3,
	GlowColor: Color3,
	LipColor: Color3,
	BadgeBg: Color3,
	BadgeBorder: Color3,
	SubColor: Color3,
	BuildIcon: (parent: Instance) -> Frame,
	Phase: number,
	OnClick: () -> (),
}): PopButtonHandle
	local wrapper = Instance.new("Frame")
	wrapper.Name = config.Name .. "_Wrap"
	wrapper.AnchorPoint = Vector2.new(0.5, 0.5)
	wrapper.Size = config.Size
	wrapper.Position = config.Position
	wrapper.BackgroundTransparency = 1
	wrapper.BorderSizePixel = 0
	wrapper.ZIndex = 5
	wrapper.Parent = config.Parent

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 1
	uiScale.Parent = wrapper

	local btn = Instance.new("TextButton")
	btn.Name = config.Name
	btn.AnchorPoint = Vector2.new(0.5, 0.5)
	btn.Size = UDim2.fromScale(1, 1)
	btn.Position = UDim2.fromScale(0.5, 0.5)
	btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ZIndex = 6
	btn.Parent = wrapper

	UIStyle.addCorner(btn, 15)
	UIStyle.addTriGradient(btn, config.GradColors[1], config.GradColors[2], config.GradColors[3], 18)
	UIStyle.addBorder(btn, config.BorderColor, 2.8, 0)
	local glow = UIStyle.addSoftGlow(btn, config.GlowColor, 15, 7, 0.68)
	local lip = UIStyle.addSlopShadow(btn, 15, 6, config.LipColor)
	lip.BackgroundTransparency = 0.04
	UIStyle.addBorder(lip, P.InkDark, 1.5, 0.25)

	UIStyle.addDiagonalStripes(btn, 15, Color3.fromRGB(255, 255, 255), 0.87, 6, 16, 7)
	UIStyle.addTopGloss(btn, 15, 5)

	local shineClip = Instance.new("Frame")
	shineClip.Name = "ShineClip"
	shineClip.Size = UDim2.fromScale(1, 1)
	shineClip.BackgroundTransparency = 1
	shineClip.BorderSizePixel = 0
	shineClip.ClipsDescendants = true
	shineClip.Active = false
	shineClip.ZIndex = 8
	shineClip.Parent = btn
	UIStyle.addCorner(shineClip, 15)

	local shineBar = Instance.new("Frame")
	shineBar.Name = "ShineSweep"
	shineBar.AnchorPoint = Vector2.new(0.5, 0.5)
	shineBar.Size = UDim2.new(0, 34, 2.2, 0)
	shineBar.Position = UDim2.new(-0.4, 0, 0.5, 0)
	shineBar.Rotation = 24
	shineBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	shineBar.BackgroundTransparency = 0.62
	shineBar.BorderSizePixel = 0
	shineBar.Active = false
	shineBar.ZIndex = 8
	shineBar.Parent = shineClip

	local iconBadge = Instance.new("Frame")
	iconBadge.Name = "IconMedallion"
	iconBadge.AnchorPoint = Vector2.new(0.5, 0.5)
	iconBadge.Size = UDim2.new(0, 42, 0, 42)
	iconBadge.Position = UDim2.new(0, 29, 0.5, 0)
	iconBadge.BackgroundColor3 = config.BadgeBg
	iconBadge.BorderSizePixel = 0
	iconBadge.Active = false
	iconBadge.ZIndex = 10
	iconBadge.Parent = btn
	UIStyle.addCorner(iconBadge, 21)
	UIStyle.addGradient(iconBadge, config.BadgeBg:Lerp(Color3.fromRGB(255, 255, 255), 0.14), P.InkDark, 130)
	UIStyle.addBorder(iconBadge, config.BadgeBorder, 2.2, 0.05)

	config.BuildIcon(iconBadge)

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Name = "Title"
	titleLbl.Size = UDim2.new(1, -96, 0, 24)
	titleLbl.Position = UDim2.new(0, 58, 0, 8)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.GothamBlack
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.Text = config.Title
	titleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	titleLbl.TextSize = 15
	titleLbl.Active = false
	titleLbl.ZIndex = 11
	titleLbl.Parent = btn
	UIStyle.addTextOutline(titleLbl, P.InkDark, 2.0)

	local subLbl = Instance.new("TextLabel")
	subLbl.Name = "Subtitle"
	subLbl.Size = UDim2.new(1, -96, 0, 15)
	subLbl.Position = UDim2.new(0, 58, 0, 31)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = Enum.Font.GothamBlack
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.Text = config.Subtitle
	subLbl.TextColor3 = config.SubColor
	subLbl.TextSize = 10
	subLbl.Active = false
	subLbl.ZIndex = 11
	subLbl.Parent = btn
	UIStyle.addTextOutline(subLbl, P.InkDark, 1.3)

	local keycap = Instance.new("Frame")
	keycap.Name = "Keycap"
	keycap.AnchorPoint = Vector2.new(0.5, 0.5)
	keycap.Size = UDim2.new(0, 28, 0, 28)
	keycap.Position = UDim2.new(1, -22, 0.5, 0)
	keycap.BackgroundColor3 = P.InkDark
	keycap.BackgroundTransparency = 0.14
	keycap.BorderSizePixel = 0
	keycap.Active = false
	keycap.ZIndex = 10
	keycap.Parent = btn
	UIStyle.addCorner(keycap, 8)
	UIStyle.addBorder(keycap, config.BorderColor, 1.8, 0.12)

	local keyLbl = Instance.new("TextLabel")
	keyLbl.Size = UDim2.fromScale(1, 1)
	keyLbl.BackgroundTransparency = 1
	keyLbl.Font = Enum.Font.GothamBlack
	keyLbl.Text = config.Hotkey
	keyLbl.TextColor3 = P.Gold
	keyLbl.TextSize = 13
	keyLbl.Active = false
	keyLbl.ZIndex = 12
	keyLbl.Parent = keycap
	UIStyle.addTextOutline(keyLbl, P.InkDark, 1.3)

	local handle: PopButtonHandle = {
		Wrapper = wrapper,
		Button = btn,
		Scale = uiScale,
		Glow = glow,
		IconBadge = iconBadge,
		ShineBar = shineBar,
		BasePos = config.Position,
		Hovered = false,
		Pressed = false,
		CurrentScale = 1,
		CurrentLiftY = 0,
		CurrentIconRot = 0,
		Phase = config.Phase,
	}

	btn.MouseEnter:Connect(function()
		handle.Hovered = true
	end)
	btn.MouseLeave:Connect(function()
		handle.Hovered = false
		handle.Pressed = false
	end)
	btn.MouseButton1Down:Connect(function()
		handle.Pressed = true
	end)
	btn.MouseButton1Up:Connect(function()
		handle.Pressed = false
	end)
	btn.MouseButton1Click:Connect(function()
		handle.Pressed = false
		config.OnClick()
	end)

	table.insert(self.PopButtons, handle)
	return handle
end

function LockerRoomController:_buildDrawerPanel(
	overlay: Frame,
	name: string,
	titleText: string,
	width: number,
	pos: UDim2,
	headerColors: { Color3 },
	defaultBorder: Color3
): DrawerUI
	local drawer = Instance.new("Frame")
	drawer.Name = name
	drawer.Size = UDim2.new(0, width, 1, -28)
	drawer.Position = pos
	drawer.BackgroundColor3 = THEME.Bg
	drawer.BackgroundTransparency = 0.02
	drawer.BorderSizePixel = 0
	drawer.Visible = false
	drawer.ZIndex = 4
	drawer.Parent = overlay
	UIStyle.addCorner(drawer, 18)
	UIStyle.addTriGradient(drawer, THEME.BgTop, THEME.BgMid, THEME.BgBottom, 130)
	local drawerStroke = UIStyle.addBorder(drawer, defaultBorder, 2.8)
	local drawerGlow = UIStyle.addSoftGlow(drawer, P.Purple, 18, 7, 0.76)
	UIStyle.addSlopShadow(drawer, 18, 6)

	UIStyle.addDiagonalStripes(drawer, 18, P.Purple, 0.91, 9, 26, 5)
	UIStyle.addHalftoneDots(drawer, 18, defaultBorder, 0.90, 11, 14, 5, 5)

	-- Header
	local header = Instance.new("Frame")
	header.Name = "DrawerHeader"
	header.Size = UDim2.new(1, -12, 0, 62)
	header.Position = UDim2.new(0, 6, 0, 6)
	header.BackgroundColor3 = headerColors[1]
	header.BorderSizePixel = 0
	header.ZIndex = 7
	header.Parent = drawer
	UIStyle.addCorner(header, 14)
	UIStyle.addTriGradient(header, headerColors[1], headerColors[2], headerColors[3], 20)
	UIStyle.addBorder(header, Color3.fromRGB(224, 198, 255), 1.8, 0.12)
	UIStyle.addDiagonalStripes(header, 14, Color3.fromRGB(255, 255, 255), 0.90, 8, 16, 8)
	UIStyle.addTopGloss(header, 14, 4)

	local headerAccentLine = Instance.new("Frame")
	headerAccentLine.Name = "HeaderRainbowBar"
	headerAccentLine.Size = UDim2.new(1, -16, 0, 3)
	headerAccentLine.Position = UDim2.new(0, 8, 1, -4)
	headerAccentLine.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	headerAccentLine.BorderSizePixel = 0
	headerAccentLine.ZIndex = 9
	headerAccentLine.Parent = header
	UIStyle.addCorner(headerAccentLine, 2)
	local shimmerGrad = Instance.new("UIGradient")
	shimmerGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, P.Cyan),
		ColorSequenceKeypoint.new(0.33, P.Pink),
		ColorSequenceKeypoint.new(0.66, P.Gold),
		ColorSequenceKeypoint.new(1.0, P.Lime),
	})
	shimmerGrad.Parent = headerAccentLine

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Size = UDim2.new(0, 224, 1, 0)
	headerTitle.Position = UDim2.new(0, 14, 0, -1)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = Enum.Font.GothamBlack
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.Text = titleText
	headerTitle.TextColor3 = P.Gold
	headerTitle.TextSize = 21
	headerTitle.Rotation = -0.8
	headerTitle.ZIndex = 10
	headerTitle.Parent = header
	UIStyle.addTextOutline(headerTitle, P.InkDark, 2.2)

	local drawerCoinPill = Instance.new("TextLabel")
	drawerCoinPill.Name = "DrawerCoinPill"
	drawerCoinPill.Size = UDim2.new(0, 124, 0, 32)
	drawerCoinPill.Position = UDim2.new(1, -176, 0.5, -16)
	drawerCoinPill.BackgroundColor3 = Color3.fromRGB(36, 22, 62)
	drawerCoinPill.BorderSizePixel = 0
	drawerCoinPill.Font = Enum.Font.GothamBlack
	drawerCoinPill.Text = "★ 0 COINS"
	drawerCoinPill.TextColor3 = P.Gold
	drawerCoinPill.TextSize = 13
	drawerCoinPill.ZIndex = 10
	drawerCoinPill.Parent = header
	UIStyle.addCorner(drawerCoinPill, 9)
	UIStyle.addGradient(drawerCoinPill, Color3.fromRGB(64, 42, 92), Color3.fromRGB(28, 18, 52), 90)
	UIStyle.addBorder(drawerCoinPill, P.Gold, 1.8)
	UIStyle.addTextOutline(drawerCoinPill, P.InkDark, 1.5)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseDrawer"
	closeBtn.Size = UDim2.new(0, 36, 0, 32)
	closeBtn.Position = UDim2.new(1, -44, 0.5, -16)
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
	UIStyle.addTextOutline(closeBtn, P.InkDark, 1.6)
	closeBtn.MouseButton1Click:Connect(function()
		self:close()
	end)

	-- 5 Category Sub-Tabs right beneath header
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.Size = UDim2.new(1, -24, 0, 36)
	tabBar.Position = UDim2.new(0, 12, 0, 78)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 7
	tabBar.Parent = drawer

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 5)
	tabLayout.Parent = tabBar

	local tabButtons: { [string]: TextButton } = {}
	local tabGradients: { [string]: UIGradient } = {}
	local tabStrokes: { [string]: UIStroke } = {}
	local tabWidth = math.floor((width - 24 - 20) / #TABS)
	for _, tab in TABS do
		local tb = Instance.new("TextButton")
		tb.Name = "Tab_" .. tab.Id
		tb.Size = UDim2.new(0, tabWidth, 1, 0)
		tb.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		tb.BorderSizePixel = 0
		tb.AutoButtonColor = true
		tb.Font = Enum.Font.GothamBlack
		tb.Text = tab.Label
		tb.TextColor3 = THEME.Muted
		tb.TextSize = 11
		tb.ZIndex = 8
		tb.Parent = tabBar
		UIStyle.addCorner(tb, 8)
		local tg = UIStyle.addGradient(tb, THEME.Panel, THEME.PanelDark, 90)
		local ts = UIStyle.addBorder(tb, tab.Accent, 1.5, 0.55)
		UIStyle.addTextOutline(tb, P.InkDark, 1.2)
		tb.MouseButton1Click:Connect(function()
			self:_setTab(tab.Id)
		end)
		tabButtons[tab.Id] = tb
		tabGradients[tab.Id] = tg
		tabStrokes[tab.Id] = ts
	end

	-- Scrollable Content Container
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ItemsScroll"
	scroll.Size = UDim2.new(1, -20, 1, -162)
	scroll.Position = UDim2.new(0, 10, 0, 122)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = defaultBorder
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.ZIndex = 7
	scroll.Parent = drawer

	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingLeft = UDim.new(0, 4)
	scrollPad.PaddingRight = UDim.new(0, 10)
	scrollPad.PaddingTop = UDim.new(0, 4)
	scrollPad.PaddingBottom = UDim.new(0, 14)
	scrollPad.Parent = scroll

	local scrollLayout = Instance.new("UIListLayout")
	scrollLayout.Padding = UDim.new(0, 9)
	scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
	scrollLayout.Parent = scroll

	-- Bottom Status Bar
	local statusBar = Instance.new("TextLabel")
	statusBar.Name = "StatusBar"
	statusBar.Size = UDim2.new(1, -24, 0, 28)
	statusBar.Position = UDim2.new(0, 12, 1, -34)
	statusBar.BackgroundColor3 = THEME.PanelDark
	statusBar.BorderSizePixel = 0
	statusBar.Font = Enum.Font.GothamBlack
	statusBar.Text = "CLICK ANY ITEM TO TRY ON / EQUIP  •  GOAL +5  •  MATCH +20"
	statusBar.TextColor3 = P.Gold
	statusBar.TextSize = 10
	statusBar.ZIndex = 8
	statusBar.Parent = drawer
	UIStyle.addCorner(statusBar, 8)
	UIStyle.addGradient(statusBar, Color3.fromRGB(48, 32, 86), Color3.fromRGB(28, 20, 56), 90)
	UIStyle.addBorder(statusBar, P.Purple, 1.4, 0.20)
	UIStyle.addTextOutline(statusBar, P.InkDark, 1.2)

	return {
		Frame = drawer,
		Stroke = drawerStroke,
		Glow = drawerGlow,
		ShimmerGrad = shimmerGrad,
		CoinLabel = drawerCoinPill,
		TabButtons = tabButtons,
		TabGradients = tabGradients,
		TabStrokes = tabStrokes,
		ItemsScroll = scroll,
		StatusBar = statusBar,
	}
end

function LockerRoomController:_buildUI()
	local playerGui = self.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("LockerRoomGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "LockerRoomGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 25
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- =========================================================================
	-- 1A. LOBBY TOP-RIGHT BAR (Coins + Pop-Out LOCKER ROOM [L] Button w/ Icon)
	-- =========================================================================
	local topBar = Instance.new("Frame")
	topBar.Name = "LobbyTopBar"
	topBar.Size = UDim2.new(0, 404, 0, 56)
	topBar.Position = UDim2.new(1, -420, 0, 14)
	topBar.BackgroundTransparency = 1
	topBar.ZIndex = 4
	topBar.Parent = gui

	local coinPill = Instance.new("Frame")
	coinPill.Name = "CoinPill"
	coinPill.Size = UDim2.new(0, 148, 0, 46)
	coinPill.Position = UDim2.new(0, 0, 0.5, -23)
	coinPill.BackgroundColor3 = Color3.fromRGB(48, 32, 72)
	coinPill.BackgroundTransparency = 0.04
	coinPill.BorderSizePixel = 0
	coinPill.ZIndex = 5
	coinPill.Parent = topBar
	UIStyle.addCorner(coinPill, 13)
	UIStyle.addGradient(coinPill, Color3.fromRGB(68, 44, 96), Color3.fromRGB(32, 22, 56), 90)
	UIStyle.addBorder(coinPill, P.Gold, 2.2)
	UIStyle.addSoftGlow(coinPill, P.Gold, 13, 4, 0.80)
	UIStyle.addSlopShadow(coinPill, 13, 4)
	UIStyle.addTopGloss(coinPill, 13, 3)

	local topCoinLabel = Instance.new("TextLabel")
	topCoinLabel.Name = "CoinLabel"
	topCoinLabel.Size = UDim2.fromScale(1, 1)
	topCoinLabel.BackgroundTransparency = 1
	topCoinLabel.Font = Enum.Font.GothamBlack
	topCoinLabel.Text = "★ 0 COINS"
	topCoinLabel.TextColor3 = P.Gold
	topCoinLabel.TextSize = 14
	topCoinLabel.ZIndex = 7
	topCoinLabel.Parent = coinPill
	UIStyle.addTextOutline(topCoinLabel, P.InkDark, 1.8)

	self:_createPopOutActionButton({
		Parent = topBar,
		Name = "OpenLockerButton",
		Size = UDim2.new(0, 236, 0, 54),
		Position = UDim2.new(0, 162 + 118, 0.5, 0),
		Title = "LOCKER ROOM",
		Subtitle = "EQUIP KITS & GEAR",
		Hotkey = "L",
		GradColors = {
			Color3.fromRGB(255, 84, 178),
			Color3.fromRGB(146, 68, 255),
			Color3.fromRGB(42, 168, 255),
		},
		BorderColor = Color3.fromRGB(214, 246, 255),
		GlowColor = P.Cyan,
		LipColor = Color3.fromRGB(72, 24, 118),
		BadgeBg = Color3.fromRGB(34, 20, 68),
		BadgeBorder = P.Cyan,
		SubColor = Color3.fromRGB(204, 244, 255),
		BuildIcon = CosmeticIconBuilder.createLockerIcon,
		Phase = 1.6,
		OnClick = function()
			self:toggle("Locker")
		end,
	})

	-- =========================================================================
	-- 1B. LOBBY LEFT-HAND SIDE POP-OUT ITEM SHOP [B] BUTTON (w/ Shopping Cart)
	-- =========================================================================
	local shopBar = Instance.new("Frame")
	shopBar.Name = "LobbyLeftShopBar"
	shopBar.AnchorPoint = Vector2.new(0, 0.5)
	shopBar.Size = UDim2.new(0, 236, 0, 58)
	shopBar.Position = UDim2.new(0, 14, 0.52, -62)
	shopBar.BackgroundTransparency = 1
	shopBar.ZIndex = 4
	shopBar.Parent = gui

	self:_createPopOutActionButton({
		Parent = shopBar,
		Name = "OpenShopButton",
		Size = UDim2.new(0, 232, 0, 54),
		Position = UDim2.fromScale(0.5, 0.5),
		Title = "ITEM SHOP",
		Subtitle = "BUY NEW COSMETICS",
		Hotkey = "B",
		GradColors = {
			Color3.fromRGB(255, 214, 48),
			Color3.fromRGB(255, 118, 36),
			Color3.fromRGB(238, 48, 126),
		},
		BorderColor = Color3.fromRGB(255, 248, 204),
		GlowColor = P.Gold,
		LipColor = Color3.fromRGB(134, 34, 42),
		BadgeBg = Color3.fromRGB(58, 22, 48),
		BadgeBorder = P.Gold,
		SubColor = Color3.fromRGB(255, 244, 186),
		BuildIcon = CosmeticIconBuilder.createShopCartIcon,
		Phase = 0.0,
		OnClick = function()
			self:toggle("Shop")
		end,
	})

	-- =========================================================================
	-- 2. FLOATING COIN TOAST (visible on pitch & lobby when earning/spending)
	-- =========================================================================
	local toastFrame = Instance.new("Frame")
	toastFrame.Name = "CoinToast"
	toastFrame.Size = UDim2.new(0, 276, 0, 38)
	toastFrame.Position = UDim2.new(1, -292, 0, 82)
	toastFrame.BackgroundColor3 = Color3.fromRGB(48, 30, 84)
	toastFrame.BackgroundTransparency = 0.04
	toastFrame.BorderSizePixel = 0
	toastFrame.Rotation = -1.0
	toastFrame.Visible = false
	toastFrame.ZIndex = 8
	toastFrame.Parent = gui
	UIStyle.addCorner(toastFrame, 11)
	UIStyle.addGradient(toastFrame, Color3.fromRGB(64, 38, 112), Color3.fromRGB(30, 20, 58), 90)
	local toastStroke = UIStyle.addBorder(toastFrame, P.Gold, 2.2)
	UIStyle.addSoftGlow(toastFrame, P.Gold, 11, 4, 0.78)
	UIStyle.addSlopShadow(toastFrame, 11, 3)

	local toastLabel = Instance.new("TextLabel")
	toastLabel.Size = UDim2.new(1, -16, 1, 0)
	toastLabel.Position = UDim2.new(0, 8, 0, 0)
	toastLabel.BackgroundTransparency = 1
	toastLabel.Font = Enum.Font.GothamBlack
	toastLabel.Text = "+5 COINS  •  GOAL"
	toastLabel.TextColor3 = P.Gold
	toastLabel.TextSize = 13
	toastLabel.TextTruncate = Enum.TextTruncate.AtEnd
	toastLabel.ZIndex = 10
	toastLabel.Parent = toastFrame
	UIStyle.addTextOutline(toastLabel, P.InkDark, 1.6)

	-- =========================================================================
	-- 3. MAIN OVERLAY (Right Locker Drawer, Left Shop Drawer + Orbit Controls)
	-- =========================================================================
	local overlay = Instance.new("Frame")
	overlay.Name = "LockerOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundTransparency = 1
	overlay.Visible = false
	overlay.Parent = gui

	-- Floating "RESET TRY-ON" button above OrbitBar (only visible when trying on Shop items)
	local resetPreviewBtn = Instance.new("TextButton")
	resetPreviewBtn.Name = "ResetTryOnButton"
	resetPreviewBtn.Size = UDim2.new(0, 168, 0, 34)
	resetPreviewBtn.Position = UDim2.new(1, -192, 1, -110)
	resetPreviewBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	resetPreviewBtn.BorderSizePixel = 0
	resetPreviewBtn.AutoButtonColor = true
	resetPreviewBtn.Font = Enum.Font.GothamBlack
	resetPreviewBtn.Text = "↺ RESET TRY-ON"
	resetPreviewBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	resetPreviewBtn.TextSize = 12
	resetPreviewBtn.Visible = false
	resetPreviewBtn.ZIndex = 6
	resetPreviewBtn.Parent = overlay
	UIStyle.addCorner(resetPreviewBtn, 10)
	UIStyle.addGradient(resetPreviewBtn, P.CoralRed, Color3.fromRGB(168, 38, 72), 90)
	UIStyle.addBorder(resetPreviewBtn, Color3.fromRGB(255, 194, 210), 1.8)
	UIStyle.addSoftGlow(resetPreviewBtn, P.Pink, 10, 4, 0.80)
	UIStyle.addSlopShadow(resetPreviewBtn, 10, 3)
	UIStyle.addTextOutline(resetPreviewBtn, P.InkDark, 1.4)
	resetPreviewBtn.MouseButton1Click:Connect(function()
		self:clearShopPreviews(false)
		self:_setStatus("Restored your equipped outfit", P.Cyan)
	end)

	-- 3D Character Orbit Controls (bottom-left for Locker, bottom-right for Shop)
	local orbitBar = Instance.new("Frame")
	orbitBar.Name = "OrbitControls"
	orbitBar.Size = UDim2.new(0, 356, 0, 48)
	orbitBar.Position = UDim2.new(0, 24, 1, -68)
	orbitBar.BackgroundColor3 = THEME.Bg
	orbitBar.BackgroundTransparency = 0.06
	orbitBar.BorderSizePixel = 0
	orbitBar.ZIndex = 4
	orbitBar.Parent = overlay
	UIStyle.addCorner(orbitBar, 14)
	UIStyle.addGradient(orbitBar, Color3.fromRGB(44, 28, 92), Color3.fromRGB(22, 16, 48), 90)
	UIStyle.addBorder(orbitBar, P.Cyan, 2.2)
	UIStyle.addSoftGlow(orbitBar, P.Purple, 14, 5, 0.80)
	UIStyle.addSlopShadow(orbitBar, 14, 4)
	UIStyle.addTopGloss(orbitBar, 14, 3)

	local function makeOrbitBtn(
		text: string,
		xPos: number,
		width: number,
		cTop: Color3,
		cBot: Color3,
		border: Color3,
		onClick: () -> ()
	)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(0, width, 0, 32)
		b.Position = UDim2.new(0, xPos, 0.5, -16)
		b.BackgroundColor3 = cTop
		b.BorderSizePixel = 0
		b.AutoButtonColor = true
		b.Font = Enum.Font.GothamBlack
		b.Text = text
		b.TextColor3 = Color3.fromRGB(255, 255, 255)
		b.TextSize = 12
		b.ZIndex = 6
		b.Parent = orbitBar
		UIStyle.addCorner(b, 9)
		UIStyle.addGradient(b, cTop, cBot, 90)
		UIStyle.addBorder(b, border, 1.6)
		UIStyle.addTextOutline(b, P.InkDark, 1.4)
		b.MouseButton1Click:Connect(onClick)
		return b
	end

	makeOrbitBtn("FRONT", 10, 74, P.SkyBlue, Color3.fromRGB(36, 98, 186), P.Cyan, function()
		self.TargetOrbitYaw = math.rad(16)
	end)
	makeOrbitBtn("BACK", 90, 74, P.Pink, Color3.fromRGB(168, 42, 114), Color3.fromRGB(255, 186, 224), function()
		self.TargetOrbitYaw = math.rad(166)
	end)

	local dragHint = Instance.new("TextLabel")
	dragHint.Size = UDim2.new(1, -180, 1, 0)
	dragHint.Position = UDim2.new(0, 174, 0, 0)
	dragHint.BackgroundTransparency = 1
	dragHint.Font = Enum.Font.GothamBlack
	dragHint.TextXAlignment = Enum.TextXAlignment.Left
	dragHint.Text = "DRAG ROTATE • SCROLL ZOOM"
	dragHint.TextColor3 = P.Gold
	dragHint.TextSize = 10
	dragHint.ZIndex = 6
	dragHint.Parent = orbitBar
	UIStyle.addTextOutline(dragHint, P.InkDark, 1.2)

	-- Dedicated Right-Side Locker Room Drawer (owned/free items)
	local lockerDrawerUI = self:_buildDrawerPanel(
		overlay,
		"LockerDrawer",
		"⚡ LOCKER ROOM",
		LOCKER_DRAWER_WIDTH,
		UDim2.new(1, -(LOCKER_DRAWER_WIDTH + 14), 0, 14),
		{
			Color3.fromRGB(112, 46, 168),
			Color3.fromRGB(64, 42, 144),
			Color3.fromRGB(36, 92, 168),
		},
		P.Cyan
	)

	-- Dedicated Left-Side Item Shop Drawer (with floating item logos + click-to-try-on)
	local shopDrawerUI = self:_buildDrawerPanel(
		overlay,
		"ShopDrawer",
		"★ ITEM SHOP",
		SHOP_DRAWER_WIDTH,
		UDim2.new(0, 14, 0, 14),
		{
			Color3.fromRGB(184, 86, 28),
			Color3.fromRGB(132, 38, 108),
			Color3.fromRGB(62, 34, 134),
		},
		P.Gold
	)

	self.Gui = gui
	self.LobbyTopBar = topBar
	self.LobbyShopBar = shopBar
	self.TopCoinLabel = topCoinLabel
	self.ToastFrame = toastFrame
	self.ToastStroke = toastStroke
	self.ToastLabel = toastLabel
	self.Overlay = overlay
	self.OrbitBar = orbitBar
	self.ResetPreviewBtn = resetPreviewBtn
	self.LockerDrawerUI = lockerDrawerUI
	self.ShopDrawerUI = shopDrawerUI

	self:_updateTabStyles()
	self:_updateCoinLabels()
end

function LockerRoomController:_isPointInOpenViewport(screenX: number): boolean
	local drawer = self:_getActiveDrawerUI().Frame
	local drawerPos = drawer.AbsolutePosition
	local drawerSize = drawer.AbsoluteSize
	if self.ActiveMode == "Shop" then
		-- Shop drawer is on the left -> 3D preview viewport is on the right
		return screenX > (drawerPos.X + drawerSize.X + 8)
	end
	-- Locker drawer is on the right -> 3D preview viewport is on the left
	return screenX < (drawerPos.X - 8)
end

function LockerRoomController:_bindInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end

		if input.KeyCode == Enum.KeyCode.L then
			if self:_isInLobby() and self.LocalPlayer:GetAttribute("ShowpieceModalOpen") ~= true then
				self:toggle("Locker")
			end
			return
		elseif input.KeyCode == Enum.KeyCode.B then
			if self:_isInLobby() and self.LocalPlayer:GetAttribute("ShowpieceModalOpen") ~= true then
				self:toggle("Shop")
			end
			return
		end

		if not self.IsOpen then
			return
		end

		if input.KeyCode == Enum.KeyCode.Escape then
			self:close()
			return
		end

		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.MouseButton2
		then
			local pos = input.Position
			if self:_isPointInOpenViewport(pos.X) then
				self.IsDraggingViewport = true
				self.LastDragX = pos.X
			end
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
		if not self.IsOpen then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseMovement and self.IsDraggingViewport then
			local dx = input.Position.X - self.LastDragX
			self.LastDragX = input.Position.X
			self.TargetOrbitYaw -= dx * 0.010
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not gameProcessed then
			local pos = UserInputService:GetMouseLocation()
			if self:_isPointInOpenViewport(pos.X) then
				self.ZoomOffset = math.clamp(self.ZoomOffset - input.Position.Z * 0.65, -1.6, 2.6)
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.MouseButton2
		then
			self.IsDraggingViewport = false
		end
	end)
end

function LockerRoomController:_updateCoinLabels()
	local txt = string.format("★ %d COINS", self.Coins)
	self.TopCoinLabel.Text = txt
	self.LockerDrawerUI.CoinLabel.Text = txt
	self.ShopDrawerUI.CoinLabel.Text = txt
end

function LockerRoomController:showCoinToast(delta: number, reason: string)
	local prefix = if delta > 0 then string.format("+%d COINS", delta) else string.format("%d COINS", delta)
	local fullText = if reason ~= "" then string.format("★ %s  •  %s", prefix, string.upper(reason)) else ("★ " .. prefix)
	local accent = if delta > 0 then P.Gold else P.Cyan

	self.ToastLabel.Text = fullText
	self.ToastLabel.TextColor3 = accent
	self.ToastStroke.Color = accent
	self.ToastFrame.Visible = true
	self.ToastHideAt = os.clock() + 2.6
end

function LockerRoomController:_setStatus(text: string, color: Color3?)
	local col = color or THEME.Text
	self.LockerDrawerUI.StatusBar.Text = text
	self.LockerDrawerUI.StatusBar.TextColor3 = col
	self.ShopDrawerUI.StatusBar.Text = text
	self.ShopDrawerUI.StatusBar.TextColor3 = col
	self.StatusHideAt = os.clock() + 2.6
end

function LockerRoomController:_applyTabStylesToDrawer(drawerUI: DrawerUI)
	local activeTabAccent = P.Cyan
	for id, btn in drawerUI.TabButtons do
		local meta = TAB_META[id] or { Accent = P.Cyan, Dark = Color3.fromRGB(36, 98, 186) }
		local grad = drawerUI.TabGradients[id]
		local stroke = drawerUI.TabStrokes[id]
		if id == self.ActiveTab then
			activeTabAccent = meta.Accent
			grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, meta.Accent),
				ColorSequenceKeypoint.new(1, meta.Dark),
			})
			stroke.Color = Color3.fromRGB(255, 255, 255)
			stroke.Transparency = 0.12
			btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		else
			grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, THEME.Panel),
				ColorSequenceKeypoint.new(1, THEME.PanelDark),
			})
			stroke.Color = meta.Accent
			stroke.Transparency = 0.58
			btn.TextColor3 = THEME.Muted
		end
	end

	drawerUI.Stroke.Color = activeTabAccent
	drawerUI.Glow.BackgroundColor3 = activeTabAccent
	local gs = drawerUI.Glow:FindFirstChildOfClass("UIStroke")
	if gs then
		gs.Color = activeTabAccent
	end
end

function LockerRoomController:_updateTabStyles()
	self:_applyTabStylesToDrawer(self.LockerDrawerUI)
	self:_applyTabStylesToDrawer(self.ShopDrawerUI)
end

function LockerRoomController:_setTab(tabId: string)
	if self.ActiveTab == "Celebrations" and tabId ~= "Celebrations" then
		self:stopCelebrationPreview(true)
	end
	self.ActiveTab = tabId
	self.ZoomOffset = 0
	self.LocalPlayer:SetAttribute("LockerPreviewTab", tabId)
	self:_updateTabStyles()
	self:_rebuildItemList(true)
end

function LockerRoomController:_clearScrollItems(scroll: ScrollingFrame)
	table.clear(self.LegendaryGradients)
	table.clear(self.FloatingIcons)
	for _, child in scroll:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

function LockerRoomController:_addSectionHeader(scroll: ScrollingFrame, title: string, order: number)
	local meta = TAB_META[self.ActiveTab] or { Accent = P.Cyan, Dark = P.Purple }

	local bar = Instance.new("Frame")
	bar.Name = "Section_" .. title
	bar.Size = UDim2.new(1, 0, 0, 26)
	bar.BackgroundColor3 = Color3.fromRGB(48, 32, 92)
	bar.BackgroundTransparency = 0.15
	bar.BorderSizePixel = 0
	bar.LayoutOrder = order
	bar.ZIndex = 8
	bar.Parent = scroll
	UIStyle.addCorner(bar, 7)
	UIStyle.addGradient(bar, meta.Dark:Lerp(THEME.Panel, 0.45), THEME.PanelDark, 0)
	UIStyle.addBorder(bar, meta.Accent, 1.2, 0.45)
	UIStyle.addHalftoneDots(bar, 7, meta.Accent, 0.86, 10, 1, 4, 8)

	local pip = Instance.new("Frame")
	pip.Size = UDim2.new(0, 5, 0, 14)
	pip.Position = UDim2.new(0, 7, 0.5, -7)
	pip.BackgroundColor3 = meta.Accent
	pip.BorderSizePixel = 0
	pip.ZIndex = 9
	pip.Parent = bar
	UIStyle.addCorner(pip, 3)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -24, 1, 0)
	lbl.Position = UDim2.new(0, 18, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = title
	lbl.TextColor3 = meta.Accent
	lbl.TextSize = 11
	lbl.ZIndex = 9
	lbl.Parent = bar
	UIStyle.addTextOutline(lbl, P.InkDark, 1.2)
end

function LockerRoomController:_addJerseyNumberEditor(scroll: ScrollingFrame, order: number)
	local card = Instance.new("Frame")
	card.Name = "JerseyNumberCard"
	card.Size = UDim2.new(1, 0, 0, 62)
	card.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	card.ZIndex = 8
	card.Parent = scroll
	UIStyle.addCorner(card, 11)
	UIStyle.addGradient(card, Color3.fromRGB(84, 34, 114), Color3.fromRGB(40, 22, 74), 100)
	UIStyle.addBorder(card, P.Pink, 2.0)
	UIStyle.addDiagonalStripes(card, 11, P.Pink, 0.88, 6, 18, 8)
	UIStyle.addTopGloss(card, 11, 3)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0, 150, 0, 22)
	title.Position = UDim2.new(0, 14, 0, 10)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "★ JERSEY NUMBER"
	title.TextColor3 = P.Gold
	title.TextSize = 13
	title.ZIndex = 10
	title.Parent = card
	UIStyle.addTextOutline(title, P.InkDark, 1.5)

	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.new(0, 160, 0, 18)
	sub.Position = UDim2.new(0, 14, 0, 34)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.GothamBold
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.Text = "FREE  •  ANY NUMBER 1–99"
	sub.TextColor3 = Color3.fromRGB(255, 186, 224)
	sub.TextSize = 10
	sub.ZIndex = 10
	sub.Parent = card

	local currentNum = math.clamp(math.floor(self.Loadout.JerseyNumber or 10), 1, 99)

	local function applyNum(n: number)
		local clamped = math.clamp(math.floor(n + 0.5), 1, 99)
		self.Loadout.JerseyNumber = clamped
		self.TargetOrbitYaw = math.rad(166)
		self.ShopActionRemote:FireServer("SetJerseyNumber", clamped)
		self:_setStatus("★ Jersey number set to #" .. tostring(clamped), THEME.Green)
	end

	local minusBtn = Instance.new("TextButton")
	minusBtn.Size = UDim2.new(0, 34, 0, 34)
	minusBtn.Position = UDim2.new(1, -186, 0.5, -17)
	minusBtn.BackgroundColor3 = THEME.Panel
	minusBtn.BorderSizePixel = 0
	minusBtn.Font = Enum.Font.GothamBlack
	minusBtn.Text = "-"
	minusBtn.TextColor3 = P.Cyan
	minusBtn.TextSize = 18
	minusBtn.ZIndex = 10
	minusBtn.Parent = card
	UIStyle.addCorner(minusBtn, 8)
	UIStyle.addBorder(minusBtn, P.Cyan, 1.5)

	local numBox = Instance.new("TextBox")
	numBox.Size = UDim2.new(0, 56, 0, 34)
	numBox.Position = UDim2.new(1, -146, 0.5, -17)
	numBox.BackgroundColor3 = THEME.Bg
	numBox.BorderSizePixel = 0
	numBox.ClearTextOnFocus = false
	numBox.Font = Enum.Font.GothamBlack
	numBox.Text = tostring(currentNum)
	numBox.TextColor3 = P.Gold
	numBox.TextSize = 17
	numBox.ZIndex = 10
	numBox.Parent = card
	UIStyle.addCorner(numBox, 8)
	UIStyle.addBorder(numBox, P.Gold, 1.8)

	local plusBtn = Instance.new("TextButton")
	plusBtn.Size = UDim2.new(0, 34, 0, 34)
	plusBtn.Position = UDim2.new(1, -84, 0.5, -17)
	plusBtn.BackgroundColor3 = THEME.Panel
	plusBtn.BorderSizePixel = 0
	plusBtn.Font = Enum.Font.GothamBlack
	plusBtn.Text = "+"
	plusBtn.TextColor3 = P.Cyan
	plusBtn.TextSize = 18
	plusBtn.ZIndex = 10
	plusBtn.Parent = card
	UIStyle.addCorner(plusBtn, 8)
	UIStyle.addBorder(plusBtn, P.Cyan, 1.5)

	local setBtn = Instance.new("TextButton")
	setBtn.Size = UDim2.new(0, 42, 0, 34)
	setBtn.Position = UDim2.new(1, -46, 0.5, -17)
	setBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	setBtn.BorderSizePixel = 0
	setBtn.Font = Enum.Font.GothamBlack
	setBtn.Text = "OK"
	setBtn.TextColor3 = P.InkDark
	setBtn.TextSize = 12
	setBtn.ZIndex = 10
	setBtn.Parent = card
	UIStyle.addCorner(setBtn, 8)
	UIStyle.addGradient(setBtn, P.Lime, Color3.fromRGB(48, 184, 112), 90)
	UIStyle.addBorder(setBtn, Color3.fromRGB(214, 255, 228), 1.6)

	minusBtn.MouseButton1Click:Connect(function()
		local nextVal = math.clamp((self.Loadout.JerseyNumber or 10) - 1, 1, 99)
		numBox.Text = tostring(nextVal)
		applyNum(nextVal)
	end)
	plusBtn.MouseButton1Click:Connect(function()
		local nextVal = math.clamp((self.Loadout.JerseyNumber or 10) + 1, 1, 99)
		numBox.Text = tostring(nextVal)
		applyNum(nextVal)
	end)
	setBtn.MouseButton1Click:Connect(function()
		local parsed = tonumber(numBox.Text)
		if parsed then
			local clamped = math.clamp(math.floor(parsed), 1, 99)
			numBox.Text = tostring(clamped)
			applyNum(clamped)
		else
			numBox.Text = tostring(self.Loadout.JerseyNumber or 10)
		end
	end)
	numBox.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			local parsed = tonumber(numBox.Text)
			if parsed then
				local clamped = math.clamp(math.floor(parsed), 1, 99)
				numBox.Text = tostring(clamped)
				applyNum(clamped)
			end
		end
	end)
end

function LockerRoomController:_addItemCard(
	scroll: ScrollingFrame,
	item: CosmeticsConfig.CosmeticItem,
	order: number,
	isShopCard: boolean
)
	local rStyle = RARITY_STYLE[item.Rarity] or RARITY_STYLE.Free
	local rarityCol = rStyle.Accent
	local owned = self:_isOwned(item.Id)
	local equipped = self:_isEquipped(item)
	local canAfford = self.Coins >= item.Price
	local isCelebration = (item.Slot == "Celebration")
	local isTryingOn = self:_isTryingOn(item)
	local isLegendary = (item.Rarity == "Legendary")

	local cardHeight = if isShopCard then 72 else 60
	-- Entire card is a clickable TextButton so clicking anywhere tries on / equips the item
	local card = Instance.new("TextButton")
	card.Name = "Item_" .. item.Id
	card.Size = UDim2.new(1, 0, 0, cardHeight)
	card.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	card.BorderSizePixel = 0
	card.AutoButtonColor = false
	card.Text = ""
	card.LayoutOrder = order
	card.ZIndex = 8
	card.Parent = scroll
	UIStyle.addCorner(card, 11)

	if equipped then
		UIStyle.addGradient(card, THEME.EquippedTop, THEME.EquippedBottom, 100)
	elseif isTryingOn then
		UIStyle.addGradient(card, THEME.PreviewTop, THEME.PreviewBottom, 100)
	elseif isLegendary then
		local legGrad = UIStyle.addTriGradient(
			card,
			Color3.fromRGB(118, 76, 22),
			Color3.fromRGB(82, 46, 28),
			Color3.fromRGB(122, 72, 24),
			25
		)
		table.insert(self.LegendaryGradients, legGrad)
	else
		UIStyle.addGradient(card, rStyle.CardTop, rStyle.CardBottom, 100)
	end

	local baseStrokeCol = if isTryingOn
		then P.Cyan
		elseif equipped then P.Lime
		elseif isLegendary then P.Gold
		else rarityCol
	local baseStrokeThick = if (equipped or isTryingOn or isLegendary) then 2.3 else 1.4
	local baseStrokeTrans = if (equipped or isTryingOn or isLegendary) then 0.04 else 0.35
	local cardStroke = UIStyle.addBorder(card, baseStrokeCol, baseStrokeThick, baseStrokeTrans)

	if isLegendary then
		UIStyle.addDiagonalStripes(card, 11, P.Gold, 0.84, 7, 14, 8)
		UIStyle.addTopGloss(card, 11, 3)
	elseif item.Rarity == "Epic" then
		UIStyle.addDiagonalStripes(card, 11, P.Pink, 0.87, 5, 14, 8)
	elseif equipped then
		UIStyle.addSpeedAccents(card, 11, P.Lime, 0.86, 8)
	elseif isTryingOn then
		UIStyle.addSpeedAccents(card, 11, P.Cyan, 0.82, 8)
	else
		UIStyle.addSpeedAccents(card, 11, rarityCol, rStyle.PatternAlpha, 8)
	end

	-- Left rarity vertical bar
	local strip = Instance.new("Frame")
	strip.Size = UDim2.new(0, 7, 1, -12)
	strip.Position = UDim2.new(0, 6, 0, 6)
	strip.BackgroundColor3 = if isTryingOn then P.Cyan else rarityCol
	strip.BorderSizePixel = 0
	strip.Active = false
	strip.ZIndex = 10
	strip.Parent = card
	UIStyle.addCorner(strip, 4)
	UIStyle.addGradient(strip, Color3.fromRGB(255, 255, 255), if isTryingOn then P.Cyan else rarityCol, 90)

	-- Visual preview beside the item name
	local textLeft = 20
	if isShopCard then
		local iconHandle = CosmeticIconBuilder.createIcon(card, item, rarityCol, order * 0.65)
		table.insert(self.FloatingIcons, iconHandle)
		textLeft = 78
	elseif item.Color then
		local swatch = Instance.new("Frame")
		swatch.Size = UDim2.new(0, 30, 0, 30)
		swatch.Position = UDim2.new(0, 20, 0.5, -15)
		swatch.BackgroundColor3 = item.Color
		swatch.BorderSizePixel = 0
		swatch.Active = false
		swatch.ZIndex = 10
		swatch.Parent = card
		UIStyle.addCorner(swatch, 15)
		UIStyle.addBorder(swatch, Color3.fromRGB(246, 250, 255), 1.8)
		textLeft = 58
	end

	-- Uniform right padding (no separate PREVIEW button anymore)
	local rightReserved = 112
	local nameTopY = if isShopCard then 13 else 8
	local metaTopY = if isShopCard then 38 else 32

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -(textLeft + rightReserved), 0, 22)
	nameLbl.Position = UDim2.new(0, textLeft, 0, nameTopY)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBlack
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.Text = if item.VFX then (item.Name .. "  ★") else item.Name
	nameLbl.TextColor3 = if isLegendary then P.Gold else THEME.Text
	nameLbl.TextSize = 13
	nameLbl.Active = false
	nameLbl.ZIndex = 10
	nameLbl.Parent = card
	UIStyle.addTextOutline(nameLbl, P.InkDark, 1.4)

	local metaLbl = Instance.new("TextLabel")
	metaLbl.Size = UDim2.new(1, -(textLeft + rightReserved), 0, 18)
	metaLbl.Position = UDim2.new(0, textLeft, 0, metaTopY)
	metaLbl.BackgroundTransparency = 1
	metaLbl.Font = Enum.Font.GothamBold
	metaLbl.TextXAlignment = Enum.TextXAlignment.Left
	metaLbl.TextTruncate = Enum.TextTruncate.AtEnd
	local tagStr = string.upper(item.Rarity)
	if item.VFX then
		tagStr ..= " VFX"
	end
	if isTryingOn and not owned then
		metaLbl.Text = string.format("TRYING ON  •  %s  •  %s", tagStr, item.Description)
		metaLbl.TextColor3 = P.Cyan
	else
		metaLbl.Text = string.format("%s  •  %s", tagStr, item.Description)
		metaLbl.TextColor3 = rarityCol:Lerp(THEME.Text, 0.45)
	end
	metaLbl.TextSize = 10
	metaLbl.Active = false
	metaLbl.ZIndex = 10
	metaLbl.Parent = card

	-- Subtle hover highlight so cards clearly feel clickable
	card.MouseEnter:Connect(function()
		cardStroke.Color = Color3.fromRGB(255, 255, 255)
		cardStroke.Transparency = 0.05
	end)
	card.MouseLeave:Connect(function()
		cardStroke.Color = baseStrokeCol
		cardStroke.Transparency = baseStrokeTrans
	end)

	local function equipOwnedItem()
		if equipped then
			if isCelebration then
				self:startCelebrationPreview(item)
			end
			return
		end
		(self.Loadout :: any)[item.Slot] = item.Id
		self.ShopActionRemote:FireServer("EquipItem", item.Id)
		if isCelebration then
			self:startCelebrationPreview(item)
		else
			self:_setStatus("★ Equipped " .. item.Name, THEME.Green)
			self:_rebuildItemList()
		end
	end

	-- Clicking the item card equips owned items (or tries on locked Shop items live on your character)
	card.MouseButton1Click:Connect(function()
		if owned then
			equipOwnedItem()
		else
			self:toggleShopTryOn(item)
		end
	end)

	local actionWidth = 96
	local actionBtn = Instance.new("TextButton")
	actionBtn.Name = "ActionButton"
	actionBtn.Size = UDim2.new(0, actionWidth, 0, 34)
	actionBtn.Position = UDim2.new(1, -(actionWidth + 8), 0.5, -17)
	actionBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	actionBtn.BorderSizePixel = 0
	actionBtn.AutoButtonColor = not equipped
	actionBtn.Font = Enum.Font.GothamBlack
	actionBtn.TextSize = 12
	actionBtn.ZIndex = 12
	actionBtn.Parent = card
	UIStyle.addCorner(actionBtn, 9)

	if equipped then
		UIStyle.addGradient(actionBtn, P.Lime, Color3.fromRGB(44, 178, 108), 90)
		UIStyle.addBorder(actionBtn, Color3.fromRGB(214, 255, 228), 1.6)
		actionBtn.TextColor3 = P.InkDark
		actionBtn.Text = "EQUIPPED"
	elseif owned then
		UIStyle.addGradient(actionBtn, Color3.fromRGB(82, 64, 148), Color3.fromRGB(48, 36, 96), 90)
		UIStyle.addBorder(actionBtn, P.Cyan, 1.5, 0.20)
		actionBtn.TextColor3 = THEME.Text
		actionBtn.Text = "EQUIP"
		UIStyle.addTextOutline(actionBtn, P.InkDark, 1.2)
	elseif canAfford then
		UIStyle.addGradient(actionBtn, P.Gold, P.Orange, 90)
		UIStyle.addBorder(actionBtn, Color3.fromRGB(255, 246, 194), 1.8)
		actionBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		actionBtn.Text = string.format("BUY %d", item.Price)
		UIStyle.addTextOutline(actionBtn, P.InkDark, 1.5)
	else
		UIStyle.addGradient(actionBtn, Color3.fromRGB(54, 44, 82), Color3.fromRGB(34, 28, 56), 90)
		UIStyle.addBorder(actionBtn, Color3.fromRGB(108, 92, 148), 1.2, 0.35)
		actionBtn.TextColor3 = THEME.Muted
		actionBtn.Text = string.format("%d C", item.Price)
	end

	actionBtn.MouseButton1Click:Connect(function()
		if owned then
			equipOwnedItem()
		elseif canAfford then
			self.PreviewOverrides[item.Slot] = nil
			self:_updateResetPreviewButton()
			self.ShopActionRemote:FireServer("BuyItem", item.Id)
			if isCelebration then
				self:startCelebrationPreview(item)
			else
				self:_setStatus("★ Purchasing " .. item.Name .. "...", THEME.Gold)
			end
		else
			-- Let player preview it even if they can't afford it yet, while showing how many coins they need
			if not isTryingOn then
				self:toggleShopTryOn(item)
			end
			local need = item.Price - self.Coins
			self:_setStatus(string.format("Need %d more coins to unlock %s", need, item.Name), P.CoralRed)
		end
	end)
end

function LockerRoomController:_rebuildItemList(resetScroll: boolean?)
	local isShopMode = (self.ActiveMode == "Shop")
	local scroll = self:_getActiveDrawerUI().ItemsScroll
	local savedCanvasPos = if resetScroll then Vector2.zero else scroll.CanvasPosition

	self:_clearScrollItems(scroll)
	local order = 1

	if self.ActiveTab == "Kit" and not isShopMode then
		self:_addSectionHeader(scroll, "JERSEY NUMBER", order)
		order += 1
		self:_addJerseyNumberEditor(scroll, order)
		order += 1
	end

	local slotDefs = TAB_SLOTS[self.ActiveTab] or {}
	local totalShown = 0

	for _, sDef in slotDefs do
		local matching: { CosmeticsConfig.CosmeticItem } = {}
		for _, item in CosmeticsConfig.Items do
			if item.Slot == sDef.Slot then
				local owned = self:_isOwned(item.Id)
				if (not isShopMode and owned) or (isShopMode and not owned) then
					table.insert(matching, item)
				end
			end
		end

		if #matching > 0 then
			table.sort(matching, function(a: CosmeticsConfig.CosmeticItem, b: CosmeticsConfig.CosmeticItem): boolean
				if a.Price ~= b.Price then
					return a.Price < b.Price
				end
				return a.Name < b.Name
			end)

			self:_addSectionHeader(scroll, sDef.Title, order)
			order += 1
			for _, item in matching do
				self:_addItemCard(scroll, item, order, isShopMode)
				order += 1
				totalShown += 1
			end
		end
	end

	if totalShown == 0 and not (self.ActiveTab == "Kit" and not isShopMode) then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 72)
		empty.BackgroundTransparency = 1
		empty.Font = Enum.Font.GothamBlack
		empty.Text = if isShopMode
			then "★ ALL ITEMS OWNED IN THIS CATEGORY!"
			else "NO ITEMS UNLOCKED HERE YET — OPEN ITEM SHOP [B] ON THE LEFT!"
		empty.TextColor3 = P.Gold
		empty.TextSize = 12
		empty.TextWrapped = true
		empty.LayoutOrder = order
		empty.ZIndex = 9
		empty.Parent = scroll
	end

	scroll.CanvasPosition = savedCanvasPos
end

function LockerRoomController:_forceCharacterVisible()
	local char = self.LocalPlayer.Character
	if not char then
		return
	end
	for _, desc in char:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.LocalTransparencyModifier = 0
		end
	end
end

function LockerRoomController:open(mode: string?)
	local targetMode = if mode == "Shop" then "Shop" else "Locker"
	if not self:_isInLobby() then
		return
	end
	if self.LocalPlayer:GetAttribute("ShowpieceModalOpen") == true then
		return
	end

	for _, popBtn in self.PopButtons do
		popBtn.Hovered = false
		popBtn.Pressed = false
	end

	local wasAlreadyOpen = self.IsOpen
	-- Switching from Shop -> Locker restores real outfit cleanly
	if targetMode ~= "Shop" and self:_hasActivePreviewOverrides() then
		self:clearShopPreviews(true)
	end

	self.IsOpen = true
	self.ActiveMode = targetMode
	self.IsDraggingViewport = false
	self.ZoomOffset = 0

	if not wasAlreadyOpen then
		self.TargetOrbitYaw = math.rad(16)
		self.OrbitYaw = self.TargetOrbitYaw
	end

	self.LocalPlayer:SetAttribute("LockerRoomOpen", true)
	self.LocalPlayer:SetAttribute("LockerPreviewTab", self.ActiveTab)

	local isShop = (targetMode == "Shop")
	self.ShopDrawerUI.Frame.Visible = isShop
	self.LockerDrawerUI.Frame.Visible = not isShop
	self.OrbitBar.Position = if isShop then UDim2.new(1, -380, 1, -68) else UDim2.new(0, 24, 1, -68)
	self:_updateResetPreviewButton()

	self:_forceCharacterVisible()
	self:_updateTabStyles()
	self:_rebuildItemList(true)
	self.Overlay.Visible = true
	self.LobbyTopBar.Visible = false
	self.LobbyShopBar.Visible = false

	if not wasAlreadyOpen and self.CameraController then
		self.WasMouseLocked = self.CameraController.MouseLocked == true
		self.CameraController:setOverrideActive(true)
		self.CameraController:setMouseLocked(false)
	end
end

function LockerRoomController:close()
	if not self.IsOpen then
		return
	end

	self:stopCelebrationPreview(true)
	self:clearShopPreviews(true)
	self.IsOpen = false
	self.IsDraggingViewport = false
	self.Overlay.Visible = false
	self.LockerDrawerUI.Frame.Visible = false
	self.ShopDrawerUI.Frame.Visible = false
	self:_updateResetPreviewButton()
	table.clear(self.FloatingIcons)

	self.LocalPlayer:SetAttribute("LockerRoomOpen", false)
	self.LocalPlayer:SetAttribute("LockerPreviewTab", "")

	local cam = Workspace.CurrentCamera
	if cam then
		cam.FieldOfView = Config.Camera.FieldOfView
	end

	if self.CameraController then
		self.CameraController:setOverrideActive(false)
		self.CameraController:setMouseLocked(self.WasMouseLocked)
	end
end

function LockerRoomController:toggle(mode: string?)
	local targetMode = if mode == "Shop" then "Shop" else "Locker"
	if self.IsOpen and self.ActiveMode == targetMode then
		self:close()
	else
		self:open(targetMode)
	end
end

function LockerRoomController:_updatePreviewCamera(dt: number)
	local cam = Workspace.CurrentCamera
	local char = self.LocalPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not cam or not root then
		return
	end

	self:_forceCharacterVisible()

	local preset = CAMERA_PRESETS[self.ActiveTab] or CAMERA_PRESETS.Kit
	local targetDist = math.clamp(preset.Dist + self.ZoomOffset, 4.0, 14.5)
	local targetFocusY = preset.FocusY
	local targetPitch = math.rad(preset.PitchDeg)

	local smooth = 1 - math.exp(-10 * dt)
	self.OrbitYaw += (self.TargetOrbitYaw - self.OrbitYaw) * smooth
	self.CurrentDist += (targetDist - self.CurrentDist) * smooth
	self.CurrentFocusY += (targetFocusY - self.CurrentFocusY) * smooth
	self.CurrentPitch += (targetPitch - self.CurrentPitch) * smooth

	local look = root.CFrame.LookVector
	local flatFront = Vector3.new(look.X, 0, look.Z)
	if flatFront.Magnitude < 0.01 then
		flatFront = Vector3.new(0, 0, -1)
	else
		flatFront = flatFront.Unit
	end

	local rotCF = CFrame.fromAxisAngle(Vector3.yAxis, self.OrbitYaw)
	local horizDir = rotCF:VectorToWorldSpace(flatFront)
	local rightAxis = horizDir:Cross(Vector3.yAxis)
	if rightAxis.Magnitude < 0.01 then
		rightAxis = Vector3.new(1, 0, 0)
	else
		rightAxis = rightAxis.Unit
	end

	local pitchCF = CFrame.fromAxisAngle(rightAxis, self.CurrentPitch)
	local camDir = pitchCF:VectorToWorldSpace(horizDir).Unit

	local focusPoint = root.Position + Vector3.new(0, self.CurrentFocusY, 0)
	local camPos = focusPoint + camDir * self.CurrentDist

	local camForward = (focusPoint - camPos).Unit
	local camRight = camForward:Cross(Vector3.yAxis)
	if camRight.Magnitude > 0.01 then
		camRight = camRight.Unit
	else
		camRight = Vector3.new(1, 0, 0)
	end
	local frameSign = if self.ActiveMode == "Shop" then -1 else 1
	local framedLook = focusPoint + camRight * (self.CurrentDist * 0.21 * frameSign)

	local minCamY = Config.Lobby.Center.Y + 0.75
	if camPos.Y < minCamY then
		camPos = Vector3.new(camPos.X, minCamY, camPos.Z)
	end

	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView += (52 - cam.FieldOfView) * smooth
	cam.CFrame = CFrame.lookAt(camPos, framedLook)
end

function LockerRoomController:update(dt: number)
	local now = os.clock()
	local inLobby = self:_isInLobby()
	local showpieceOpen = self.LocalPlayer:GetAttribute("ShowpieceModalOpen") == true

	if self.ToastFrame.Visible and now >= self.ToastHideAt then
		self.ToastFrame.Visible = false
	end

	if self.StatusHideAt > 0 and now >= self.StatusHideAt then
		self.StatusHideAt = 0
		local defaultTxt = "CLICK ANY ITEM TO TRY ON / EQUIP  •  GOAL +5  •  MATCH +20"
		self.LockerDrawerUI.StatusBar.Text = defaultTxt
		self.LockerDrawerUI.StatusBar.TextColor3 = P.Gold
		self.ShopDrawerUI.StatusBar.Text = defaultTxt
		self.ShopDrawerUI.StatusBar.TextColor3 = P.Gold
	end

	if self.PreviewEndTime > 0 and now >= self.PreviewEndTime then
		self:stopCelebrationPreview(false)
	end

	if not inLobby and self.IsOpen then
		self:close()
	end

	local showLobbyButtons = inLobby and (not self.IsOpen) and (not showpieceOpen)
	self.LobbyTopBar.Visible = showLobbyButtons
	self.LobbyShopBar.Visible = showLobbyButtons

	-- Eye-catching 60 FPS pop-out physics, icon wiggle, pulsing halo & shine sweep on lobby buttons
	if showLobbyButtons then
		local smooth = 1 - math.exp(-16 * dt)
		for _, pop in self.PopButtons do
			local idlePulse = math.sin(now * 2.8 + pop.Phase)
			local targetScale = if pop.Pressed
				then 0.95
				elseif pop.Hovered then 1.07
				else (1.0 + idlePulse * 0.015)
			local targetLift = if pop.Pressed
				then 3
				elseif pop.Hovered then -3.5
				else 0
			local targetRot = if pop.Hovered
				then -10
				else (math.sin(now * 2.4 + pop.Phase) * 4.5)

			pop.CurrentScale += (targetScale - pop.CurrentScale) * smooth
			pop.CurrentLiftY += (targetLift - pop.CurrentLiftY) * smooth
			pop.CurrentIconRot += (targetRot - pop.CurrentIconRot) * smooth

			pop.Scale.Scale = pop.CurrentScale
			pop.Wrapper.Position = UDim2.new(
				pop.BasePos.X.Scale,
				pop.BasePos.X.Offset,
				pop.BasePos.Y.Scale,
				math.round(pop.BasePos.Y.Offset + pop.CurrentLiftY)
			)
			pop.IconBadge.Rotation = pop.CurrentIconRot

			local baseAlpha = if pop.Hovered then 0.50 else 0.68
			pop.Glow.BackgroundTransparency = math.clamp(baseAlpha + math.sin(now * 3.4 + pop.Phase) * 0.09, 0.35, 0.85)

			local cycle = (now + pop.Phase * 1.1) % 3.2
			if cycle < 0.62 then
				local p = cycle / 0.62
				pop.ShineBar.Visible = true
				pop.ShineBar.Position = UDim2.new(-0.35 + p * 1.70, 0, 0.5, 0)
			else
				pop.ShineBar.Visible = false
			end
		end
	end

	if self.IsOpen then
		local activeDrawer = self:_getActiveDrawerUI()
		if activeDrawer.ShimmerGrad then
			activeDrawer.ShimmerGrad.Offset = Vector2.new(math.sin(now * 1.4) * 0.35, 0)
		end

		local shimmerX = math.sin(now * 2.1) * 0.22
		for _, grad in self.LegendaryGradients do
			if grad.Parent then
				grad.Offset = Vector2.new(shimmerX, 0)
			end
		end

		-- Smooth 60 FPS floating bob, gentle rock, and breathing ground shadow on Shop logos
		for _, icon in self.FloatingIcons do
			if icon.FloatRoot.Parent then
				local wave = math.sin(now * 2.85 + icon.Phase)
				local bobPx = wave * 3.4
				icon.FloatRoot.Position = UDim2.new(0.5, 0, 0.45, math.round(bobPx))
				icon.FloatRoot.Rotation = math.sin(now * 1.85 + icon.Phase) * 4.2

				local shadowW = math.round(27 - wave * 4)
				icon.Shadow.Size = UDim2.new(0, shadowW, 0, 6)
				icon.Shadow.BackgroundTransparency = 0.44 + wave * 0.12

				if icon.Halo and icon.IsLegendary then
					icon.Halo.BackgroundTransparency = 0.64 + math.sin(now * 3.6 + icon.Phase) * 0.10
				end
			end
		end

		self:_updatePreviewCamera(dt)
	end
end

return LockerRoomController
