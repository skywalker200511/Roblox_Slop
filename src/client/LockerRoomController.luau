--!strict
-- Unified Lobby Locker Room & Shop UI + Live 3D Orbit Preview Camera
-- Upgraded for Tasks 10–12 (Rich Colors, Multi-Stop Gradients & Arcade Patterns):
-- - Lobby-only top-right HUD strip showing glowing Coin balance & "LOCKER ROOM [L]" button
-- - Live coin reward toast notification (works on both pitch and lobby on goals/assists/tackles/MVP)
-- - Right-side drawer with rich violet-indigo gradients, clipped diagonal stripe & halftone dot
--   patterns, vibrant per-tab accent colors, rarity-graded cards, and animated shimmer accents
-- - "MY LOCKER" (owned/free items + live 1–99 Jersey Number editor) & "SHOP" (locked items)
-- - 5 Category Tabs: LOOK, KIT, BOOTS, GEAR, CELEBS
-- - Live Celebration Preview ("PREVIEW" / "REPLAY" button on every owned & locked celebration)
-- - Smooth 3D orbit preview camera with per-tab zoom presets, drag-to-rotate, and Front/Back toggle.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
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

local DRAWER_WIDTH = 456
local PREVIEW_DURATION = 3.2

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

	self.IsOpen = false
	self.WasMouseLocked = true
	self.ActiveMode = "Locker" -- "Locker" | "Shop"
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

	-- Live celebration preview state
	self.PreviewingCelebrationId = nil :: string?
	self.PreviewEndTime = 0

	-- Animated gradient refs for subtle shimmer
	self.HeaderShimmerGradient = nil :: UIGradient?
	self.DrawerStroke = nil :: UIStroke?
	self.DrawerGlow = nil :: Frame?
	self.LegendaryGradients = {} :: { UIGradient }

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

		self:_updateCoinLabels()
		if self.IsOpen then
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
	self:_setStatus("★ Previewing " .. item.Name, accent)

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
	-- 1. LOBBY TOP-RIGHT BAR (Glowing Coins + Colorful LOCKER ROOM [L] Button)
	-- =========================================================================
	local topBar = Instance.new("Frame")
	topBar.Name = "LobbyTopBar"
	topBar.Size = UDim2.new(0, 342, 0, 46)
	topBar.Position = UDim2.new(1, -358, 0, 14)
	topBar.BackgroundTransparency = 1
	topBar.ZIndex = 4
	topBar.Parent = gui

	local coinPill = Instance.new("Frame")
	coinPill.Name = "CoinPill"
	coinPill.Size = UDim2.new(0, 144, 1, 0)
	coinPill.Position = UDim2.new(0, 0, 0, 0)
	coinPill.BackgroundColor3 = Color3.fromRGB(48, 32, 72)
	coinPill.BackgroundTransparency = 0.04
	coinPill.BorderSizePixel = 0
	coinPill.ZIndex = 5
	coinPill.Parent = topBar
	UIStyle.addCorner(coinPill, 12)
	UIStyle.addGradient(coinPill, Color3.fromRGB(68, 44, 96), Color3.fromRGB(32, 22, 56), 90)
	UIStyle.addBorder(coinPill, P.Gold, 2.2)
	UIStyle.addSoftGlow(coinPill, P.Gold, 12, 4, 0.80)
	UIStyle.addSlopShadow(coinPill, 12, 3)
	UIStyle.addTopGloss(coinPill, 12, 3)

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

	local openBtn = Instance.new("TextButton")
	openBtn.Name = "OpenLockerButton"
	openBtn.Size = UDim2.new(0, 186, 1, 0)
	openBtn.Position = UDim2.new(0, 154, 0, 0)
	openBtn.BackgroundColor3 = P.Cyan
	openBtn.BorderSizePixel = 0
	openBtn.AutoButtonColor = true
	openBtn.Font = Enum.Font.GothamBlack
	openBtn.Text = "⚡ LOCKER ROOM [L]"
	openBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	openBtn.TextSize = 13
	openBtn.ZIndex = 5
	openBtn.Parent = topBar
	UIStyle.addCorner(openBtn, 12)
	UIStyle.addTriGradient(openBtn, P.Pink, P.Purple, P.SkyBlue, 20)
	UIStyle.addBorder(openBtn, Color3.fromRGB(224, 244, 255), 2.2)
	UIStyle.addSoftGlow(openBtn, P.Pink, 12, 5, 0.78)
	UIStyle.addSlopShadow(openBtn, 12, 3)
	UIStyle.addTopGloss(openBtn, 12, 3)
	UIStyle.addTextOutline(openBtn, P.InkDark, 1.8)

	openBtn.MouseButton1Click:Connect(function()
		self:toggle()
	end)

	-- =========================================================================
	-- 2. FLOATING COIN TOAST (Vibrant Border + Soft Glow)
	-- =========================================================================
	local toastFrame = Instance.new("Frame")
	toastFrame.Name = "CoinToast"
	toastFrame.Size = UDim2.new(0, 276, 0, 38)
	toastFrame.Position = UDim2.new(1, -292, 0, 68)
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
	-- 3. MAIN LOCKER ROOM / SHOP OVERLAY (Right Drawer + Left Orbit Controls)
	-- =========================================================================
	local overlay = Instance.new("Frame")
	overlay.Name = "LockerOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundTransparency = 1
	overlay.Visible = false
	overlay.Parent = gui

	-- Bottom-left 3D Character Orbit Controls (Colorful Arcade Pill)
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

	local function makeOrbitBtn(text: string, xPos: number, width: number, cTop: Color3, cBot: Color3, border: Color3, onClick: () -> ())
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

	-- =========================================================================
	-- RIGHT-SIDE UNIFIED LOCKER & SHOP DRAWER (Colors + Gradients + Patterns)
	-- =========================================================================
	local drawer = Instance.new("Frame")
	drawer.Name = "Drawer"
	drawer.Size = UDim2.new(0, DRAWER_WIDTH, 1, -28)
	drawer.Position = UDim2.new(1, -(DRAWER_WIDTH + 14), 0, 14)
	drawer.BackgroundColor3 = THEME.Bg
	drawer.BackgroundTransparency = 0.02
	drawer.BorderSizePixel = 0
	drawer.ZIndex = 4
	drawer.Parent = overlay
	UIStyle.addCorner(drawer, 18)
	UIStyle.addTriGradient(drawer, THEME.BgTop, THEME.BgMid, THEME.BgBottom, 130)
	local drawerStroke = UIStyle.addBorder(drawer, P.Cyan, 2.8)
	local drawerGlow = UIStyle.addSoftGlow(drawer, P.Purple, 18, 7, 0.76)
	UIStyle.addSlopShadow(drawer, 18, 6)

	-- Background texture patterns clipped cleanly inside the Drawer (stripes + pop-art halftone dots)
	UIStyle.addDiagonalStripes(drawer, 18, P.Purple, 0.91, 9, 26, 5)
	UIStyle.addHalftoneDots(drawer, 18, P.Cyan, 0.90, 11, 14, 5, 5)

	-- Drawer Header (Vibrant Multi-Stop Gradient + Pattern + Animated Shimmer Accent)
	local header = Instance.new("Frame")
	header.Name = "DrawerHeader"
	header.Size = UDim2.new(1, -12, 0, 62)
	header.Position = UDim2.new(0, 6, 0, 6)
	header.BackgroundColor3 = Color3.fromRGB(68, 36, 132)
	header.BorderSizePixel = 0
	header.ZIndex = 7
	header.Parent = drawer
	UIStyle.addCorner(header, 14)
	local headerGrad = UIStyle.addTriGradient(
		header,
		Color3.fromRGB(112, 46, 168),
		Color3.fromRGB(64, 42, 144),
		Color3.fromRGB(36, 92, 168),
		20
	)
	UIStyle.addBorder(header, Color3.fromRGB(196, 158, 255), 1.8, 0.12)
	UIStyle.addDiagonalStripes(header, 14, Color3.fromRGB(255, 255, 255), 0.90, 8, 16, 8)
	UIStyle.addTopGloss(header, 14, 4)

	-- Bottom rainbow shimmer strip along header bottom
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
	headerTitle.Size = UDim2.new(0, 210, 1, 0)
	headerTitle.Position = UDim2.new(0, 14, 0, -1)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = Enum.Font.GothamBlack
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.Text = "★ LOCKER ROOM"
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

	-- Top Mode Switcher: MY LOCKER | SHOP (Vibrant Gradients + Crisp Borders)
	local modeBar = Instance.new("Frame")
	modeBar.Size = UDim2.new(1, -24, 0, 40)
	modeBar.Position = UDim2.new(0, 12, 0, 76)
	modeBar.BackgroundColor3 = THEME.PanelDark
	modeBar.BorderSizePixel = 0
	modeBar.ZIndex = 7
	modeBar.Parent = drawer
	UIStyle.addCorner(modeBar, 11)
	UIStyle.addBorder(modeBar, P.Purple, 1.6, 0.15)

	local lockerModeBtn = Instance.new("TextButton")
	lockerModeBtn.Name = "ModeLocker"
	lockerModeBtn.Size = UDim2.new(0.5, -5, 1, -6)
	lockerModeBtn.Position = UDim2.new(0, 3, 0, 3)
	lockerModeBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	lockerModeBtn.BorderSizePixel = 0
	lockerModeBtn.Font = Enum.Font.GothamBlack
	lockerModeBtn.Text = "MY LOCKER (EQUIP)"
	lockerModeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	lockerModeBtn.TextSize = 12
	lockerModeBtn.ZIndex = 8
	lockerModeBtn.Parent = modeBar
	UIStyle.addCorner(lockerModeBtn, 8)
	local lockerModeGrad = UIStyle.addGradient(lockerModeBtn, P.Cyan, Color3.fromRGB(48, 114, 224), 90)
	local lockerModeStroke = UIStyle.addBorder(lockerModeBtn, P.Cyan, 1.6)
	UIStyle.addTextOutline(lockerModeBtn, P.InkDark, 1.4)

	local shopModeBtn = Instance.new("TextButton")
	shopModeBtn.Name = "ModeShop"
	shopModeBtn.Size = UDim2.new(0.5, -5, 1, -6)
	shopModeBtn.Position = UDim2.new(0.5, 2, 0, 3)
	shopModeBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	shopModeBtn.BorderSizePixel = 0
	shopModeBtn.Font = Enum.Font.GothamBlack
	shopModeBtn.Text = "★ SHOP (BUY)"
	shopModeBtn.TextColor3 = THEME.Muted
	shopModeBtn.TextSize = 12
	shopModeBtn.ZIndex = 8
	shopModeBtn.Parent = modeBar
	UIStyle.addCorner(shopModeBtn, 8)
	local shopModeGrad = UIStyle.addGradient(shopModeBtn, THEME.PanelDark, THEME.PanelDark, 90)
	local shopModeStroke = UIStyle.addBorder(shopModeBtn, THEME.PanelDark, 1.6, 0.5)
	UIStyle.addTextOutline(shopModeBtn, P.InkDark, 1.4)

	lockerModeBtn.MouseButton1Click:Connect(function()
		self:_setMode("Locker")
	end)
	shopModeBtn.MouseButton1Click:Connect(function()
		self:_setMode("Shop")
	end)

	-- 5 Category Sub-Tabs (Per-Tab Vibrant Accent Colors & Gradients)
	local tabBar = Instance.new("Frame")
	tabBar.Size = UDim2.new(1, -24, 0, 34)
	tabBar.Position = UDim2.new(0, 12, 0, 124)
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
	local tabWidth = math.floor((DRAWER_WIDTH - 24 - 20) / #TABS)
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
	scroll.Size = UDim2.new(1, -20, 1, -204)
	scroll.Position = UDim2.new(0, 10, 0, 166)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = P.Cyan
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

	-- Bottom Status Bar (Vibrant Bordered Strip)
	local statusBar = Instance.new("TextLabel")
	statusBar.Name = "StatusBar"
	statusBar.Size = UDim2.new(1, -24, 0, 28)
	statusBar.Position = UDim2.new(0, 12, 1, -34)
	statusBar.BackgroundColor3 = THEME.PanelDark
	statusBar.BorderSizePixel = 0
	statusBar.Font = Enum.Font.GothamBlack
	statusBar.Text = "GOAL +5  •  ASSIST +5  •  TACKLE +1  •  MATCH +20  •  MVP +10"
	statusBar.TextColor3 = P.Gold
	statusBar.TextSize = 10
	statusBar.ZIndex = 8
	statusBar.Parent = drawer
	UIStyle.addCorner(statusBar, 8)
	UIStyle.addGradient(statusBar, Color3.fromRGB(48, 32, 86), Color3.fromRGB(28, 20, 56), 90)
	UIStyle.addBorder(statusBar, P.Purple, 1.4, 0.20)
	UIStyle.addTextOutline(statusBar, P.InkDark, 1.2)

	local _ = headerGrad
	self.Gui = gui
	self.LobbyTopBar = topBar
	self.TopCoinLabel = topCoinLabel
	self.DrawerCoinLabel = drawerCoinPill
	self.ToastFrame = toastFrame
	self.ToastStroke = toastStroke
	self.ToastLabel = toastLabel
	self.Overlay = overlay
	self.Drawer = drawer
	self.DrawerStroke = drawerStroke
	self.DrawerGlow = drawerGlow
	self.HeaderShimmerGradient = shimmerGrad
	self.LockerModeBtn = lockerModeBtn
	self.LockerModeGrad = lockerModeGrad
	self.LockerModeStroke = lockerModeStroke
	self.ShopModeBtn = shopModeBtn
	self.ShopModeGrad = shopModeGrad
	self.ShopModeStroke = shopModeStroke
	self.TabButtons = tabButtons
	self.TabGradients = tabGradients
	self.TabStrokes = tabStrokes
	self.ItemsScroll = scroll
	self.StatusBar = statusBar

	self:_updateModeAndTabStyles()
	self:_updateCoinLabels()
end

function LockerRoomController:_bindInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.L and not gameProcessed then
			if self:_isInLobby() and self.LocalPlayer:GetAttribute("ShowpieceModalOpen") ~= true then
				self:toggle()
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
			not gameProcessed
			and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2)
		then
			local pos = input.Position
			local drawerPos = self.Drawer.AbsolutePosition
			if pos.X < (drawerPos.X - 8) then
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
			local drawerPos = self.Drawer.AbsolutePosition
			if pos.X < (drawerPos.X - 8) then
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
	self.DrawerCoinLabel.Text = txt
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
	self.StatusBar.Text = text
	self.StatusBar.TextColor3 = color or THEME.Text
	self.StatusHideAt = os.clock() + 2.6
end

function LockerRoomController:_updateModeAndTabStyles()
	if self.ActiveMode == "Locker" then
		self.LockerModeGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, P.Cyan),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(48, 114, 224)),
		})
		self.LockerModeStroke.Color = Color3.fromRGB(192, 244, 255)
		self.LockerModeStroke.Transparency = 0.05
		self.LockerModeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)

		self.ShopModeGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, THEME.Panel),
			ColorSequenceKeypoint.new(1, THEME.PanelDark),
		})
		self.ShopModeStroke.Color = P.Purple
		self.ShopModeStroke.Transparency = 0.55
		self.ShopModeBtn.TextColor3 = THEME.Muted
	else
		self.ShopModeGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, P.Gold),
			ColorSequenceKeypoint.new(1, P.Orange),
		})
		self.ShopModeStroke.Color = Color3.fromRGB(255, 244, 186)
		self.ShopModeStroke.Transparency = 0.05
		self.ShopModeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)

		self.LockerModeGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, THEME.Panel),
			ColorSequenceKeypoint.new(1, THEME.PanelDark),
		})
		self.LockerModeStroke.Color = P.Purple
		self.LockerModeStroke.Transparency = 0.55
		self.LockerModeBtn.TextColor3 = THEME.Muted
	end

	local activeTabAccent = P.Cyan
	for id, btn in self.TabButtons do
		local meta = TAB_META[id] or { Accent = P.Cyan, Dark = Color3.fromRGB(36, 98, 186) }
		local grad = self.TabGradients[id]
		local stroke = self.TabStrokes[id]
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

	-- Tint drawer outer border & glow smoothly to the active tab's color
	if self.DrawerStroke then
		self.DrawerStroke.Color = activeTabAccent
	end
	if self.DrawerGlow then
		self.DrawerGlow.BackgroundColor3 = activeTabAccent
		local gs = self.DrawerGlow:FindFirstChildOfClass("UIStroke")
		if gs then
			gs.Color = activeTabAccent
		end
	end
end

function LockerRoomController:_setMode(mode: string)
	if self.ActiveMode == mode then
		return
	end
	self.ActiveMode = mode
	self:_updateModeAndTabStyles()
	self:_rebuildItemList()
end

function LockerRoomController:_setTab(tabId: string)
	if self.ActiveTab == "Celebrations" and tabId ~= "Celebrations" then
		self:stopCelebrationPreview(true)
	end
	self.ActiveTab = tabId
	self.ZoomOffset = 0
	self.LocalPlayer:SetAttribute("LockerPreviewTab", tabId)
	self:_updateModeAndTabStyles()
	self:_rebuildItemList()
end

function LockerRoomController:_clearScrollItems()
	table.clear(self.LegendaryGradients)
	for _, child in self.ItemsScroll:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

function LockerRoomController:_addSectionHeader(title: string, order: number)
	local meta = TAB_META[self.ActiveTab] or { Accent = P.Cyan, Dark = P.Purple }

	local bar = Instance.new("Frame")
	bar.Name = "Section_" .. title
	bar.Size = UDim2.new(1, 0, 0, 26)
	bar.BackgroundColor3 = Color3.fromRGB(48, 32, 92)
	bar.BackgroundTransparency = 0.15
	bar.BorderSizePixel = 0
	bar.LayoutOrder = order
	bar.ZIndex = 8
	bar.Parent = self.ItemsScroll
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

function LockerRoomController:_addJerseyNumberEditor(order: number)
	local card = Instance.new("Frame")
	card.Name = "JerseyNumberCard"
	card.Size = UDim2.new(1, 0, 0, 62)
	card.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	card.ZIndex = 8
	card.Parent = self.ItemsScroll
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

function LockerRoomController:_addItemCard(item: CosmeticsConfig.CosmeticItem, order: number)
	local rStyle = RARITY_STYLE[item.Rarity] or RARITY_STYLE.Free
	local rarityCol = rStyle.Accent
	local owned = self:_isOwned(item.Id)
	local equipped = self:_isEquipped(item)
	local canAfford = self.Coins >= item.Price
	local isCelebration = (item.Slot == "Celebration")
	local isPreviewing = isCelebration and (self.PreviewingCelebrationId == item.Id)
	local isLegendary = (item.Rarity == "Legendary")

	local card = Instance.new("Frame")
	card.Name = "Item_" .. item.Id
	card.Size = UDim2.new(1, 0, 0, 60)
	card.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	card.ZIndex = 8
	card.Parent = self.ItemsScroll
	UIStyle.addCorner(card, 11)

	-- Rich per-rarity & equipped card gradients
	if equipped then
		UIStyle.addGradient(card, THEME.EquippedTop, THEME.EquippedBottom, 100)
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

	local strokeCol = if isPreviewing
		then P.Cyan
		elseif equipped then P.Lime
		elseif isLegendary then P.Gold
		else rarityCol
	local strokeThick = if (equipped or isPreviewing or isLegendary) then 2.2 else 1.4
	local strokeTrans = if (equipped or isPreviewing or isLegendary) then 0.04 else 0.35
	UIStyle.addBorder(card, strokeCol, strokeThick, strokeTrans)

	-- Card interior texture patterns (stripes on Legendary/Epic/Equipped, speed accents on Rare/Common/Free)
	if isLegendary then
		UIStyle.addDiagonalStripes(card, 11, P.Gold, 0.84, 7, 14, 8)
		UIStyle.addTopGloss(card, 11, 3)
	elseif item.Rarity == "Epic" then
		UIStyle.addDiagonalStripes(card, 11, P.Pink, 0.87, 5, 14, 8)
	elseif equipped then
		UIStyle.addSpeedAccents(card, 11, P.Lime, 0.86, 8)
	else
		UIStyle.addSpeedAccents(card, 11, rarityCol, rStyle.PatternAlpha, 8)
	end

	-- Left rarity vertical bar with gradient glow
	local strip = Instance.new("Frame")
	strip.Size = UDim2.new(0, 7, 1, -12)
	strip.Position = UDim2.new(0, 6, 0, 6)
	strip.BackgroundColor3 = rarityCol
	strip.BorderSizePixel = 0
	strip.ZIndex = 10
	strip.Parent = card
	UIStyle.addCorner(strip, 4)
	UIStyle.addGradient(strip, Color3.fromRGB(255, 255, 255), rarityCol, 90)

	local textLeft = 20
	if item.Color then
		local swatch = Instance.new("Frame")
		swatch.Size = UDim2.new(0, 30, 0, 30)
		swatch.Position = UDim2.new(0, 20, 0.5, -15)
		swatch.BackgroundColor3 = item.Color
		swatch.BorderSizePixel = 0
		swatch.ZIndex = 10
		swatch.Parent = card
		UIStyle.addCorner(swatch, 15)
		UIStyle.addBorder(swatch, Color3.fromRGB(246, 250, 255), 1.8)
		textLeft = 58
	end

	local rightReserved = if isCelebration then 182 else 110

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -(textLeft + rightReserved), 0, 22)
	nameLbl.Position = UDim2.new(0, textLeft, 0, 8)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBlack
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.Text = if item.VFX then (item.Name .. "  ★") else item.Name
	nameLbl.TextColor3 = if isLegendary then P.Gold else THEME.Text
	nameLbl.TextSize = 13
	nameLbl.ZIndex = 10
	nameLbl.Parent = card
	UIStyle.addTextOutline(nameLbl, P.InkDark, 1.4)

	local metaLbl = Instance.new("TextLabel")
	metaLbl.Size = UDim2.new(1, -(textLeft + rightReserved), 0, 18)
	metaLbl.Position = UDim2.new(0, textLeft, 0, 32)
	metaLbl.BackgroundTransparency = 1
	metaLbl.Font = Enum.Font.GothamBold
	metaLbl.TextXAlignment = Enum.TextXAlignment.Left
	metaLbl.TextTruncate = Enum.TextTruncate.AtEnd
	local tagStr = string.upper(item.Rarity)
	if item.VFX then
		tagStr ..= " VFX"
	end
	metaLbl.Text = string.format("%s  •  %s", tagStr, item.Description)
	metaLbl.TextColor3 = rarityCol:Lerp(THEME.Text, 0.45)
	metaLbl.TextSize = 10
	metaLbl.ZIndex = 10
	metaLbl.Parent = card

	if isCelebration then
		local previewBtn = Instance.new("TextButton")
		previewBtn.Name = "PreviewButton"
		previewBtn.Size = UDim2.new(0, 68, 0, 34)
		previewBtn.Position = UDim2.new(1, -172, 0.5, -17)
		previewBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		previewBtn.BorderSizePixel = 0
		previewBtn.AutoButtonColor = true
		previewBtn.Font = Enum.Font.GothamBlack
		previewBtn.Text = if isPreviewing then "REPLAY" else "PREVIEW"
		previewBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		previewBtn.TextSize = 11
		previewBtn.ZIndex = 10
		previewBtn.Parent = card
		UIStyle.addCorner(previewBtn, 9)
		if isPreviewing then
			UIStyle.addGradient(previewBtn, P.Pink, P.Purple, 90)
			UIStyle.addBorder(previewBtn, Color3.fromRGB(255, 204, 234), 1.6)
		else
			UIStyle.addGradient(previewBtn, P.SkyBlue, Color3.fromRGB(40, 88, 178), 90)
			UIStyle.addBorder(previewBtn, P.Cyan, 1.5)
		end
		UIStyle.addTextOutline(previewBtn, P.InkDark, 1.3)

		previewBtn.MouseButton1Click:Connect(function()
			self:startCelebrationPreview(item)
		end)
	end

	local actionWidth = if isCelebration then 90 else 96
	local actionBtn = Instance.new("TextButton")
	actionBtn.Name = "ActionButton"
	actionBtn.Size = UDim2.new(0, actionWidth, 0, 34)
	actionBtn.Position = UDim2.new(1, -(actionWidth + 8), 0.5, -17)
	actionBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	actionBtn.BorderSizePixel = 0
	actionBtn.AutoButtonColor = not equipped
	actionBtn.Font = Enum.Font.GothamBlack
	actionBtn.TextSize = 12
	actionBtn.ZIndex = 10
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
		if equipped then
			if isCelebration then
				self:startCelebrationPreview(item)
			end
			return
		end
		if owned then
			(self.Loadout :: any)[item.Slot] = item.Id
			self.ShopActionRemote:FireServer("EquipItem", item.Id)
			if isCelebration then
				self:startCelebrationPreview(item)
			else
				self:_setStatus("★ Equipped " .. item.Name, THEME.Green)
				self:_rebuildItemList()
			end
		elseif canAfford then
			self.ShopActionRemote:FireServer("BuyItem", item.Id)
			if isCelebration then
				self:startCelebrationPreview(item)
			else
				self:_setStatus("★ Purchasing " .. item.Name .. "...", THEME.Gold)
			end
		else
			local need = item.Price - self.Coins
			self:_setStatus(string.format("Need %d more coins to unlock %s", need, item.Name), P.CoralRed)
		end
	end)
end

function LockerRoomController:_rebuildItemList()
	self:_clearScrollItems()
	local order = 1

	if self.ActiveTab == "Kit" and self.ActiveMode == "Locker" then
		self:_addSectionHeader("JERSEY NUMBER", order)
		order += 1
		self:_addJerseyNumberEditor(order)
		order += 1
	end

	local slotDefs = TAB_SLOTS[self.ActiveTab] or {}
	local totalShown = 0

	for _, sDef in slotDefs do
		local matching: { CosmeticsConfig.CosmeticItem } = {}
		for _, item in CosmeticsConfig.Items do
			if item.Slot == sDef.Slot then
				local owned = self:_isOwned(item.Id)
				if (self.ActiveMode == "Locker" and owned) or (self.ActiveMode == "Shop" and not owned) then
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

			self:_addSectionHeader(sDef.Title, order)
			order += 1
			for _, item in matching do
				self:_addItemCard(item, order)
				order += 1
				totalShown += 1
			end
		end
	end

	if totalShown == 0 and not (self.ActiveTab == "Kit" and self.ActiveMode == "Locker") then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 72)
		empty.BackgroundTransparency = 1
		empty.Font = Enum.Font.GothamBlack
		empty.Text = if self.ActiveMode == "Shop"
			then "★ ALL ITEMS OWNED IN THIS CATEGORY!"
			else "NO ITEMS UNLOCKED HERE YET — CHECK THE SHOP TAB"
		empty.TextColor3 = P.Gold
		empty.TextSize = 13
		empty.LayoutOrder = order
		empty.ZIndex = 9
		empty.Parent = self.ItemsScroll
	end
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

function LockerRoomController:open()
	if self.IsOpen or not self:_isInLobby() then
		return
	end
	if self.LocalPlayer:GetAttribute("ShowpieceModalOpen") == true then
		return
	end

	self.IsOpen = true
	self.IsDraggingViewport = false
	self.ZoomOffset = 0
	self.TargetOrbitYaw = math.rad(16)
	self.OrbitYaw = self.TargetOrbitYaw

	self.LocalPlayer:SetAttribute("LockerRoomOpen", true)
	self.LocalPlayer:SetAttribute("LockerPreviewTab", self.ActiveTab)

	self:_forceCharacterVisible()
	self:_updateModeAndTabStyles()
	self:_rebuildItemList()
	self.Overlay.Visible = true
	self.LobbyTopBar.Visible = false

	if self.CameraController then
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
	self.IsOpen = false
	self.IsDraggingViewport = false
	self.Overlay.Visible = false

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

function LockerRoomController:toggle()
	if self.IsOpen then
		self:close()
	else
		self:open()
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
	local framedLook = focusPoint + camRight * (self.CurrentDist * 0.21)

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
		self.StatusBar.Text = "GOAL +5  •  ASSIST +5  •  TACKLE +1  •  MATCH +20  •  MVP +10"
		self.StatusBar.TextColor3 = P.Gold
	end

	if self.PreviewEndTime > 0 and now >= self.PreviewEndTime then
		self:stopCelebrationPreview(false)
	end

	if not inLobby and self.IsOpen then
		self:close()
	end

	self.LobbyTopBar.Visible = inLobby and (not self.IsOpen) and (not showpieceOpen)

	if self.IsOpen then
		-- Subtle live shimmer sweep across header rainbow bar and Legendary item cards
		if self.HeaderShimmerGradient then
			self.HeaderShimmerGradient.Offset = Vector2.new(math.sin(now * 1.4) * 0.35, 0)
		end
		local shimmerX = math.sin(now * 2.1) * 0.22
		for _, grad in self.LegendaryGradients do
			if grad.Parent then
				grad.Offset = Vector2.new(shimmerX, 0)
			end
		end

		self:_updatePreviewCamera(dt)
	end
end

return LockerRoomController
