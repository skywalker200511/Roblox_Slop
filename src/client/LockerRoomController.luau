--!strict
-- Unified Lobby Locker Room & Shop UI + Live 3D Orbit Preview Camera:
-- - Lobby-only top-right HUD strip showing live Coin balance and "LOCKER ROOM [L]" button
-- - Live coin reward toast notification (works on both pitch and lobby on goals/assists/tackles/MVP)
-- - Right-side drawer with "MY LOCKER" (owned/free items + live 1–99 Jersey Number editor)
--   and "SHOP" (locked items grouped by slot with rarity badges & coin prices)
-- - 5 Category Tabs: Appearance, Kit, Boots, Accessories, Celebrations
-- - Live Celebration Preview ("PREVIEW" / "REPLAY" button on every owned & locked celebration
--   in the CELEBS tab, playing the full procedural animation + Legendary VFX on your character)
-- - Smooth 3D orbit preview camera framing the character on the left half of the screen
--   with per-tab zoom presets (Head/Torso/Boots/Full), drag-to-rotate, and Front/Back toggle.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)

local LockerRoomController = {}
LockerRoomController.__index = LockerRoomController

local THEME = {
	Bg = Color3.fromRGB(18, 22, 30),
	Panel = Color3.fromRGB(25, 30, 40),
	Card = Color3.fromRGB(32, 38, 50),
	CardHover = Color3.fromRGB(40, 48, 62),
	Stroke = Color3.fromRGB(64, 74, 92),
	Text = Color3.fromRGB(236, 240, 246),
	Muted = Color3.fromRGB(150, 162, 184),
	Gold = Color3.fromRGB(232, 184, 58),
	Green = Color3.fromRGB(78, 186, 124),
	EquippedBg = Color3.fromRGB(34, 62, 50),
	BuyBg = Color3.fromRGB(58, 118, 184),
	DisabledBg = Color3.fromRGB(42, 46, 56),
}

local TABS: { { Id: string, Label: string } } = {
	{ Id = "Appearance", Label = "LOOK" },
	{ Id = "Kit", Label = "KIT" },
	{ Id = "Boots", Label = "BOOTS" },
	{ Id = "Accessories", Label = "GEAR" },
	{ Id = "Celebrations", Label = "CELEBS" },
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

local DRAWER_WIDTH = 440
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

	local accent = if item.Rarity == "Legendary" then THEME.Gold else Config.Lobby.BlueAccent
	self:_setStatus("Previewing " .. item.Name, accent)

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
	-- 1. LOBBY TOP-RIGHT BAR (Coins + LOCKER ROOM [L] button, hidden on pitch)
	-- =========================================================================
	local topBar = Instance.new("Frame")
	topBar.Name = "LobbyTopBar"
	topBar.Size = UDim2.new(0, 316, 0, 42)
	topBar.Position = UDim2.new(1, -332, 0, 14)
	topBar.BackgroundTransparency = 1
	topBar.Parent = gui

	local coinPill = Instance.new("Frame")
	coinPill.Name = "CoinPill"
	coinPill.Size = UDim2.new(0, 134, 1, 0)
	coinPill.Position = UDim2.new(0, 0, 0, 0)
	coinPill.BackgroundColor3 = THEME.Bg
	coinPill.BackgroundTransparency = 0.10
	coinPill.BorderSizePixel = 0
	coinPill.Parent = topBar
	Instance.new("UICorner", coinPill).CornerRadius = UDim.new(0, 10)
	local coinStroke = Instance.new("UIStroke")
	coinStroke.Color = THEME.Gold
	coinStroke.Thickness = 1.5
	coinStroke.Parent = coinPill

	local topCoinLabel = Instance.new("TextLabel")
	topCoinLabel.Name = "CoinLabel"
	topCoinLabel.Size = UDim2.fromScale(1, 1)
	topCoinLabel.BackgroundTransparency = 1
	topCoinLabel.Font = Enum.Font.GothamBlack
	topCoinLabel.Text = "0 COINS"
	topCoinLabel.TextColor3 = THEME.Gold
	topCoinLabel.TextSize = 14
	topCoinLabel.Parent = coinPill

	local openBtn = Instance.new("TextButton")
	openBtn.Name = "OpenLockerButton"
	openBtn.Size = UDim2.new(0, 172, 1, 0)
	openBtn.Position = UDim2.new(0, 144, 0, 0)
	openBtn.BackgroundColor3 = Config.Lobby.BlueColor
	openBtn.BorderSizePixel = 0
	openBtn.AutoButtonColor = true
	openBtn.Font = Enum.Font.GothamBlack
	openBtn.Text = "LOCKER ROOM  [L]"
	openBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	openBtn.TextSize = 13
	openBtn.Parent = topBar
	Instance.new("UICorner", openBtn).CornerRadius = UDim.new(0, 10)

	openBtn.MouseButton1Click:Connect(function()
		self:toggle()
	end)

	-- =========================================================================
	-- 2. FLOATING COIN TOAST (visible on pitch & lobby when earning/spending)
	-- =========================================================================
	local toastFrame = Instance.new("Frame")
	toastFrame.Name = "CoinToast"
	toastFrame.Size = UDim2.new(0, 260, 0, 36)
	toastFrame.Position = UDim2.new(1, -276, 0, 64)
	toastFrame.BackgroundColor3 = THEME.Bg
	toastFrame.BackgroundTransparency = 0.08
	toastFrame.BorderSizePixel = 0
	toastFrame.Visible = false
	toastFrame.Parent = gui
	Instance.new("UICorner", toastFrame).CornerRadius = UDim.new(0, 9)
	local toastStroke = Instance.new("UIStroke")
	toastStroke.Color = THEME.Gold
	toastStroke.Thickness = 1.5
	toastStroke.Parent = toastFrame

	local toastLabel = Instance.new("TextLabel")
	toastLabel.Size = UDim2.new(1, -16, 1, 0)
	toastLabel.Position = UDim2.new(0, 8, 0, 0)
	toastLabel.BackgroundTransparency = 1
	toastLabel.Font = Enum.Font.GothamBlack
	toastLabel.Text = "+5 COINS  •  GOAL"
	toastLabel.TextColor3 = THEME.Gold
	toastLabel.TextSize = 13
	toastLabel.TextTruncate = Enum.TextTruncate.AtEnd
	toastLabel.Parent = toastFrame

	-- =========================================================================
	-- 3. MAIN LOCKER ROOM / SHOP OVERLAY (Right Drawer + Left Orbit Controls)
	-- =========================================================================
	local overlay = Instance.new("Frame")
	overlay.Name = "LockerOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundTransparency = 1
	overlay.Visible = false
	overlay.Parent = gui

	-- Bottom-left 3D Character Orbit Controls (Front / Back / Hint)
	local orbitBar = Instance.new("Frame")
	orbitBar.Name = "OrbitControls"
	orbitBar.Size = UDim2.new(0, 330, 0, 44)
	orbitBar.Position = UDim2.new(0, 24, 1, -64)
	orbitBar.BackgroundColor3 = THEME.Bg
	orbitBar.BackgroundTransparency = 0.14
	orbitBar.BorderSizePixel = 0
	orbitBar.Parent = overlay
	Instance.new("UICorner", orbitBar).CornerRadius = UDim.new(0, 12)
	local orbStroke = Instance.new("UIStroke")
	orbStroke.Color = THEME.Stroke
	orbStroke.Thickness = 1.4
	orbStroke.Parent = orbitBar

	local function makeOrbitBtn(text: string, xPos: number, width: number, onClick: () -> ())
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(0, width, 0, 30)
		b.Position = UDim2.new(0, xPos, 0.5, -15)
		b.BackgroundColor3 = THEME.Card
		b.BorderSizePixel = 0
		b.AutoButtonColor = true
		b.Font = Enum.Font.GothamBold
		b.Text = text
		b.TextColor3 = THEME.Text
		b.TextSize = 12
		b.Parent = orbitBar
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 7)
		b.MouseButton1Click:Connect(onClick)
		return b
	end

	makeOrbitBtn("FRONT", 8, 72, function()
		self.TargetOrbitYaw = math.rad(16)
	end)
	makeOrbitBtn("BACK", 86, 72, function()
		self.TargetOrbitYaw = math.rad(166)
	end)

	local dragHint = Instance.new("TextLabel")
	dragHint.Size = UDim2.new(1, -172, 1, 0)
	dragHint.Position = UDim2.new(0, 166, 0, 0)
	dragHint.BackgroundTransparency = 1
	dragHint.Font = Enum.Font.GothamBold
	dragHint.TextXAlignment = Enum.TextXAlignment.Left
	dragHint.Text = "DRAG TO ROTATE  •  SCROLL ZOOM"
	dragHint.TextColor3 = THEME.Muted
	dragHint.TextSize = 10
	dragHint.Parent = orbitBar

	-- Right-side Unified Locker & Shop Drawer
	local drawer = Instance.new("Frame")
	drawer.Name = "Drawer"
	drawer.Size = UDim2.new(0, DRAWER_WIDTH, 1, -28)
	drawer.Position = UDim2.new(1, -(DRAWER_WIDTH + 14), 0, 14)
	drawer.BackgroundColor3 = THEME.Bg
	drawer.BackgroundTransparency = 0.04
	drawer.BorderSizePixel = 0
	drawer.Parent = overlay
	Instance.new("UICorner", drawer).CornerRadius = UDim.new(0, 14)
	local drawerStroke = Instance.new("UIStroke")
	drawerStroke.Color = THEME.Stroke
	drawerStroke.Thickness = 1.6
	drawerStroke.Parent = drawer

	-- Drawer Header
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 56)
	header.BackgroundColor3 = THEME.Panel
	header.BorderSizePixel = 0
	header.Parent = drawer
	Instance.new("UICorner", header).CornerRadius = UDim.new(0, 14)

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Size = UDim2.new(0, 180, 1, 0)
	headerTitle.Position = UDim2.new(0, 18, 0, 0)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = Enum.Font.GothamBlack
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.Text = "LOCKER ROOM"
	headerTitle.TextColor3 = THEME.Text
	headerTitle.TextSize = 20
	headerTitle.Parent = header

	local drawerCoinPill = Instance.new("TextLabel")
	drawerCoinPill.Name = "DrawerCoinPill"
	drawerCoinPill.Size = UDim2.new(0, 118, 0, 30)
	drawerCoinPill.Position = UDim2.new(1, -172, 0.5, -15)
	drawerCoinPill.BackgroundColor3 = THEME.Bg
	drawerCoinPill.BorderSizePixel = 0
	drawerCoinPill.Font = Enum.Font.GothamBlack
	drawerCoinPill.Text = "0 COINS"
	drawerCoinPill.TextColor3 = THEME.Gold
	drawerCoinPill.TextSize = 13
	drawerCoinPill.Parent = header
	Instance.new("UICorner", drawerCoinPill).CornerRadius = UDim.new(0, 8)
	local dcs = Instance.new("UIStroke")
	dcs.Color = THEME.Gold
	dcs.Thickness = 1.2
	dcs.Parent = drawerCoinPill

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseDrawer"
	closeBtn.Size = UDim2.new(0, 34, 0, 30)
	closeBtn.Position = UDim2.new(1, -46, 0.5, -15)
	closeBtn.BackgroundColor3 = Config.Lobby.RedColor
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = true
	closeBtn.Font = Enum.Font.GothamBlack
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.TextSize = 15
	closeBtn.Parent = header
	Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)
	closeBtn.MouseButton1Click:Connect(function()
		self:close()
	end)

	-- Top Mode Switcher: MY LOCKER | SHOP
	local modeBar = Instance.new("Frame")
	modeBar.Size = UDim2.new(1, -24, 0, 36)
	modeBar.Position = UDim2.new(0, 12, 0, 66)
	modeBar.BackgroundColor3 = THEME.Panel
	modeBar.BorderSizePixel = 0
	modeBar.Parent = drawer
	Instance.new("UICorner", modeBar).CornerRadius = UDim.new(0, 9)

	local lockerModeBtn = Instance.new("TextButton")
	lockerModeBtn.Name = "ModeLocker"
	lockerModeBtn.Size = UDim2.new(0.5, -4, 1, -6)
	lockerModeBtn.Position = UDim2.new(0, 3, 0, 3)
	lockerModeBtn.BackgroundColor3 = Config.Lobby.BlueColor
	lockerModeBtn.BorderSizePixel = 0
	lockerModeBtn.Font = Enum.Font.GothamBlack
	lockerModeBtn.Text = "MY LOCKER (EQUIP)"
	lockerModeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	lockerModeBtn.TextSize = 12
	lockerModeBtn.Parent = modeBar
	Instance.new("UICorner", lockerModeBtn).CornerRadius = UDim.new(0, 7)

	local shopModeBtn = Instance.new("TextButton")
	shopModeBtn.Name = "ModeShop"
	shopModeBtn.Size = UDim2.new(0.5, -4, 1, -6)
	shopModeBtn.Position = UDim2.new(0.5, 1, 0, 3)
	shopModeBtn.BackgroundColor3 = THEME.Panel
	shopModeBtn.BorderSizePixel = 0
	shopModeBtn.Font = Enum.Font.GothamBlack
	shopModeBtn.Text = "SHOP (BUY)"
	shopModeBtn.TextColor3 = THEME.Muted
	shopModeBtn.TextSize = 12
	shopModeBtn.Parent = modeBar
	Instance.new("UICorner", shopModeBtn).CornerRadius = UDim.new(0, 7)

	lockerModeBtn.MouseButton1Click:Connect(function()
		self:_setMode("Locker")
	end)
	shopModeBtn.MouseButton1Click:Connect(function()
		self:_setMode("Shop")
	end)

	-- 5 Category Sub-Tabs
	local tabBar = Instance.new("Frame")
	tabBar.Size = UDim2.new(1, -24, 0, 32)
	tabBar.Position = UDim2.new(0, 12, 0, 110)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = drawer

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 5)
	tabLayout.Parent = tabBar

	local tabButtons: { [string]: TextButton } = {}
	local tabWidth = math.floor((DRAWER_WIDTH - 24 - 20) / #TABS)
	for _, tab in TABS do
		local tb = Instance.new("TextButton")
		tb.Name = "Tab_" .. tab.Id
		tb.Size = UDim2.new(0, tabWidth, 1, 0)
		tb.BackgroundColor3 = THEME.Panel
		tb.BorderSizePixel = 0
		tb.AutoButtonColor = true
		tb.Font = Enum.Font.GothamBlack
		tb.Text = tab.Label
		tb.TextColor3 = THEME.Muted
		tb.TextSize = 11
		tb.Parent = tabBar
		Instance.new("UICorner", tb).CornerRadius = UDim.new(0, 7)
		tb.MouseButton1Click:Connect(function()
			self:_setTab(tab.Id)
		end)
		tabButtons[tab.Id] = tb
	end

	-- Scrollable Content Container
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ItemsScroll"
	scroll.Size = UDim2.new(1, -20, 1, -186)
	scroll.Position = UDim2.new(0, 10, 0, 150)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = Color3.fromRGB(98, 110, 132)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.Parent = drawer

	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingLeft = UDim.new(0, 4)
	scrollPad.PaddingRight = UDim.new(0, 8)
	scrollPad.PaddingTop = UDim.new(0, 4)
	scrollPad.PaddingBottom = UDim.new(0, 14)
	scrollPad.Parent = scroll

	local scrollLayout = Instance.new("UIListLayout")
	scrollLayout.Padding = UDim.new(0, 8)
	scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
	scrollLayout.Parent = scroll

	-- Bottom Status Bar (feedback on purchase / insufficient coins / equip / preview)
	local statusBar = Instance.new("TextLabel")
	statusBar.Name = "StatusBar"
	statusBar.Size = UDim2.new(1, -24, 0, 26)
	statusBar.Position = UDim2.new(0, 12, 1, -32)
	statusBar.BackgroundColor3 = THEME.Panel
	statusBar.BorderSizePixel = 0
	statusBar.Font = Enum.Font.GothamBold
	statusBar.Text = "GOAL +5  •  ASSIST +5  •  TACKLE +1  •  MATCH +20  •  MVP +10"
	statusBar.TextColor3 = THEME.Muted
	statusBar.TextSize = 10
	statusBar.Parent = drawer
	Instance.new("UICorner", statusBar).CornerRadius = UDim.new(0, 7)

	self.Gui = gui
	self.LobbyTopBar = topBar
	self.TopCoinLabel = topCoinLabel
	self.DrawerCoinLabel = drawerCoinPill
	self.ToastFrame = toastFrame
	self.ToastStroke = toastStroke
	self.ToastLabel = toastLabel
	self.Overlay = overlay
	self.Drawer = drawer
	self.LockerModeBtn = lockerModeBtn
	self.ShopModeBtn = shopModeBtn
	self.TabButtons = tabButtons
	self.ItemsScroll = scroll
	self.StatusBar = statusBar

	self:_updateModeAndTabStyles()
	self:_updateCoinLabels()
end

function LockerRoomController:_bindInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.L and not gameProcessed then
			if self:_isInLobby() then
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
	local txt = string.format("%d COINS", self.Coins)
	self.TopCoinLabel.Text = txt
	self.DrawerCoinLabel.Text = txt
end

function LockerRoomController:showCoinToast(delta: number, reason: string)
	local prefix = if delta > 0 then string.format("+%d COINS", delta) else string.format("%d COINS", delta)
	local fullText = if reason ~= "" then string.format("%s  •  %s", prefix, string.upper(reason)) else prefix
	local accent = if delta > 0 then THEME.Gold else Config.Lobby.BlueAccent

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
		self.LockerModeBtn.BackgroundColor3 = Config.Lobby.BlueColor
		self.LockerModeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		self.ShopModeBtn.BackgroundColor3 = THEME.Panel
		self.ShopModeBtn.TextColor3 = THEME.Muted
	else
		self.ShopModeBtn.BackgroundColor3 = THEME.Gold
		self.ShopModeBtn.TextColor3 = Color3.fromRGB(20, 24, 32)
		self.LockerModeBtn.BackgroundColor3 = THEME.Panel
		self.LockerModeBtn.TextColor3 = THEME.Muted
	end

	for id, btn in self.TabButtons do
		if id == self.ActiveTab then
			btn.BackgroundColor3 = THEME.CardHover
			btn.TextColor3 = THEME.Text
		else
			btn.BackgroundColor3 = THEME.Panel
			btn.TextColor3 = THEME.Muted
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
	for _, child in self.ItemsScroll:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

function LockerRoomController:_addSectionHeader(title: string, order: number)
	local lbl = Instance.new("TextLabel")
	lbl.Name = "Section_" .. title
	lbl.Size = UDim2.new(1, 0, 0, 22)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = title
	lbl.TextColor3 = THEME.Muted
	lbl.TextSize = 11
	lbl.LayoutOrder = order
	lbl.Parent = self.ItemsScroll
end

function LockerRoomController:_addJerseyNumberEditor(order: number)
	local card = Instance.new("Frame")
	card.Name = "JerseyNumberCard"
	card.Size = UDim2.new(1, 0, 0, 56)
	card.BackgroundColor3 = THEME.Card
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	card.Parent = self.ItemsScroll
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 9)
	local st = Instance.new("UIStroke")
	st.Color = THEME.Stroke
	st.Thickness = 1.2
	st.Parent = card

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0, 140, 0, 22)
	title.Position = UDim2.new(0, 12, 0, 8)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "JERSEY NUMBER"
	title.TextColor3 = THEME.Text
	title.TextSize = 13
	title.Parent = card

	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.new(0, 150, 0, 18)
	sub.Position = UDim2.new(0, 12, 0, 30)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.GothamBold
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.Text = "FREE  •  ANY NUMBER 1–99"
	sub.TextColor3 = THEME.Muted
	sub.TextSize = 10
	sub.Parent = card

	local currentNum = math.clamp(math.floor(self.Loadout.JerseyNumber or 10), 1, 99)

	local function applyNum(n: number)
		local clamped = math.clamp(math.floor(n + 0.5), 1, 99)
		self.Loadout.JerseyNumber = clamped
		self.TargetOrbitYaw = math.rad(166)
		self.ShopActionRemote:FireServer("SetJerseyNumber", clamped)
		self:_setStatus("Jersey number set to #" .. tostring(clamped), THEME.Green)
	end

	local minusBtn = Instance.new("TextButton")
	minusBtn.Size = UDim2.new(0, 34, 0, 32)
	minusBtn.Position = UDim2.new(1, -184, 0.5, -16)
	minusBtn.BackgroundColor3 = THEME.Panel
	minusBtn.BorderSizePixel = 0
	minusBtn.Font = Enum.Font.GothamBlack
	minusBtn.Text = "-"
	minusBtn.TextColor3 = THEME.Text
	minusBtn.TextSize = 18
	minusBtn.Parent = card
	Instance.new("UICorner", minusBtn).CornerRadius = UDim.new(0, 7)

	local numBox = Instance.new("TextBox")
	numBox.Size = UDim2.new(0, 56, 0, 32)
	numBox.Position = UDim2.new(1, -144, 0.5, -16)
	numBox.BackgroundColor3 = THEME.Bg
	numBox.BorderSizePixel = 0
	numBox.ClearTextOnFocus = false
	numBox.Font = Enum.Font.GothamBlack
	numBox.Text = tostring(currentNum)
	numBox.TextColor3 = THEME.Gold
	numBox.TextSize = 16
	numBox.Parent = card
	Instance.new("UICorner", numBox).CornerRadius = UDim.new(0, 7)

	local plusBtn = Instance.new("TextButton")
	plusBtn.Size = UDim2.new(0, 34, 0, 32)
	plusBtn.Position = UDim2.new(1, -82, 0.5, -16)
	plusBtn.BackgroundColor3 = THEME.Panel
	plusBtn.BorderSizePixel = 0
	plusBtn.Font = Enum.Font.GothamBlack
	plusBtn.Text = "+"
	plusBtn.TextColor3 = THEME.Text
	plusBtn.TextSize = 18
	plusBtn.Parent = card
	Instance.new("UICorner", plusBtn).CornerRadius = UDim.new(0, 7)

	local setBtn = Instance.new("TextButton")
	setBtn.Size = UDim2.new(0, 40, 0, 32)
	setBtn.Position = UDim2.new(1, -44, 0.5, -16)
	setBtn.BackgroundColor3 = Config.Lobby.BlueColor
	setBtn.BorderSizePixel = 0
	setBtn.Font = Enum.Font.GothamBlack
	setBtn.Text = "OK"
	setBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	setBtn.TextSize = 12
	setBtn.Parent = card
	Instance.new("UICorner", setBtn).CornerRadius = UDim.new(0, 7)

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
	local rarityCol = (CosmeticsConfig.RarityColors :: any)[item.Rarity] or THEME.Muted
	local owned = self:_isOwned(item.Id)
	local equipped = self:_isEquipped(item)
	local canAfford = self.Coins >= item.Price
	local isCelebration = (item.Slot == "Celebration")
	local isPreviewing = isCelebration and (self.PreviewingCelebrationId == item.Id)

	local card = Instance.new("Frame")
	card.Name = "Item_" .. item.Id
	card.Size = UDim2.new(1, 0, 0, 56)
	card.BackgroundColor3 = if equipped then THEME.EquippedBg else THEME.Card
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	card.Parent = self.ItemsScroll
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 9)

	local stroke = Instance.new("UIStroke")
	stroke.Color = if isPreviewing
		then Config.Lobby.BlueAccent
		elseif equipped then THEME.Green
		else THEME.Stroke
	stroke.Thickness = if (equipped or isPreviewing) then 1.8 else 1.0
	stroke.Parent = card

	-- Left rarity color strip
	local strip = Instance.new("Frame")
	strip.Size = UDim2.new(0, 6, 1, -10)
	strip.Position = UDim2.new(0, 5, 0, 5)
	strip.BackgroundColor3 = rarityCol
	strip.BorderSizePixel = 0
	strip.Parent = card
	Instance.new("UICorner", strip).CornerRadius = UDim.new(0, 4)

	local textLeft = 18
	if item.Color then
		local swatch = Instance.new("Frame")
		swatch.Size = UDim2.new(0, 28, 0, 28)
		swatch.Position = UDim2.new(0, 18, 0.5, -14)
		swatch.BackgroundColor3 = item.Color
		swatch.BorderSizePixel = 0
		swatch.Parent = card
		Instance.new("UICorner", swatch).CornerRadius = UDim.new(1, 0)
		local swStroke = Instance.new("UIStroke")
		swStroke.Color = Color3.fromRGB(220, 226, 236)
		swStroke.Thickness = 1.4
		swStroke.Parent = swatch
		textLeft = 54
	end

	local rightReserved = if isCelebration then 176 else 106

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -(textLeft + rightReserved), 0, 22)
	nameLbl.Position = UDim2.new(0, textLeft, 0, 7)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBlack
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.Text = if item.VFX then (item.Name .. "  ★") else item.Name
	nameLbl.TextColor3 = if item.Rarity == "Legendary" then THEME.Gold else THEME.Text
	nameLbl.TextSize = 13
	nameLbl.Parent = card

	local metaLbl = Instance.new("TextLabel")
	metaLbl.Size = UDim2.new(1, -(textLeft + rightReserved), 0, 18)
	metaLbl.Position = UDim2.new(0, textLeft, 0, 30)
	metaLbl.BackgroundTransparency = 1
	metaLbl.Font = Enum.Font.GothamBold
	metaLbl.TextXAlignment = Enum.TextXAlignment.Left
	metaLbl.TextTruncate = Enum.TextTruncate.AtEnd
	local tagStr = string.upper(item.Rarity)
	if item.VFX then
		tagStr ..= " VFX"
	end
	metaLbl.Text = string.format("%s  •  %s", tagStr, item.Description)
	metaLbl.TextColor3 = THEME.Muted
	metaLbl.TextSize = 10
	metaLbl.Parent = card

	if isCelebration then
		local previewBtn = Instance.new("TextButton")
		previewBtn.Name = "PreviewButton"
		previewBtn.Size = UDim2.new(0, 64, 0, 32)
		previewBtn.Position = UDim2.new(1, -166, 0.5, -16)
		previewBtn.BackgroundColor3 = if isPreviewing then Config.Lobby.BlueColor else THEME.Panel
		previewBtn.BorderSizePixel = 0
		previewBtn.AutoButtonColor = true
		previewBtn.Font = Enum.Font.GothamBlack
		previewBtn.Text = if isPreviewing then "REPLAY" else "PREVIEW"
		previewBtn.TextColor3 = if isPreviewing then Color3.fromRGB(255, 255, 255) else Config.Lobby.BlueAccent
		previewBtn.TextSize = 11
		previewBtn.Parent = card
		Instance.new("UICorner", previewBtn).CornerRadius = UDim.new(0, 8)
		local pStroke = Instance.new("UIStroke")
		pStroke.Color = Config.Lobby.BlueColor
		pStroke.Thickness = 1.1
		pStroke.Parent = previewBtn

		previewBtn.MouseButton1Click:Connect(function()
			self:startCelebrationPreview(item)
		end)
	end

	local actionWidth = if isCelebration then 88 else 92
	local actionBtn = Instance.new("TextButton")
	actionBtn.Name = "ActionButton"
	actionBtn.Size = UDim2.new(0, actionWidth, 0, 32)
	actionBtn.Position = UDim2.new(1, -(actionWidth + 8), 0.5, -16)
	actionBtn.BorderSizePixel = 0
	actionBtn.AutoButtonColor = not equipped
	actionBtn.Font = Enum.Font.GothamBlack
	actionBtn.TextSize = 12
	actionBtn.Parent = card
	Instance.new("UICorner", actionBtn).CornerRadius = UDim.new(0, 8)

	if equipped then
		actionBtn.BackgroundColor3 = THEME.Green
		actionBtn.TextColor3 = Color3.fromRGB(16, 24, 20)
		actionBtn.Text = "EQUIPPED"
	elseif owned then
		actionBtn.BackgroundColor3 = THEME.Panel
		actionBtn.TextColor3 = THEME.Text
		actionBtn.Text = "EQUIP"
	elseif canAfford then
		actionBtn.BackgroundColor3 = THEME.Gold
		actionBtn.TextColor3 = Color3.fromRGB(20, 24, 32)
		actionBtn.Text = string.format("BUY %d", item.Price)
	else
		actionBtn.BackgroundColor3 = THEME.DisabledBg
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
				self:_setStatus("Equipped " .. item.Name, THEME.Green)
				self:_rebuildItemList()
			end
		elseif canAfford then
			self.ShopActionRemote:FireServer("BuyItem", item.Id)
			if isCelebration then
				self:startCelebrationPreview(item)
			else
				self:_setStatus("Purchasing " .. item.Name .. "...", THEME.Gold)
			end
		else
			local need = item.Price - self.Coins
			self:_setStatus(string.format("Need %d more coins to unlock %s", need, item.Name), Config.Lobby.RedAccent)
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
		empty.Font = Enum.Font.GothamBold
		empty.Text = if self.ActiveMode == "Shop"
			then "ALL ITEMS OWNED IN THIS CATEGORY!"
			else "NO ITEMS UNLOCKED HERE YET — CHECK THE SHOP TAB"
		empty.TextColor3 = THEME.Muted
		empty.TextSize = 13
		empty.LayoutOrder = order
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

	if self.ToastFrame.Visible and now >= self.ToastHideAt then
		self.ToastFrame.Visible = false
	end

	if self.StatusHideAt > 0 and now >= self.StatusHideAt then
		self.StatusHideAt = 0
		self.StatusBar.Text = "GOAL +5  •  ASSIST +5  •  TACKLE +1  •  MATCH +20  •  MVP +10"
		self.StatusBar.TextColor3 = THEME.Muted
	end

	if self.PreviewEndTime > 0 and now >= self.PreviewEndTime then
		self:stopCelebrationPreview(false)
	end

	if not inLobby and self.IsOpen then
		self:close()
	end

	self.LobbyTopBar.Visible = inLobby and (not self.IsOpen)

	if self.IsOpen then
		self:_updatePreviewCamera(dt)
	end
end

return LockerRoomController
