--!strict
-- Client 2D HUD & Controls Guide (Tasks 7–9 Colorful Border + Slight Glow + Playful "Slop" Style):
-- - Vibrant broadcast Scoreboard (RED [score] - [score] BLUE | 1ST/2ND clock) with crisp cyan/purple border & soft glow
-- - Compact top-right chunky "EXIT TO LOBBY" button during active match play
-- - Colorful bottom-center meters (Stamina, Shot Charge, Curve active badge, Power Shot 20s timer,
--   contextual tilted Volley / Bicycle badge, and Slide Tackle / Poke cooldown pills)
-- - Auto-hides cleanly in the Lobby, during Goal Replays, and during Halftime/Fulltime screens
-- - Collapsible Controls Guide positioned cleanly at middle-right (clear of left-side Item Shop, top-right buttons & PlayerList, toggleable via H or click)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local InputConfig = require(ReplicatedStorage.Shared.InputConfig)
local UIStyle = require(script.Parent.UIStyle)

local HUDController = {}
HUDController.__index = HUDController

local P = UIStyle.Palette

local THEME = {
	Bg = P.BgDark,
	BgBottom = Color3.fromRGB(36, 24, 68),
	Panel = P.Panel,
	Stroke = P.Cyan,
	StrokeSoft = P.Purple,
	Text = P.Text,
	Muted = P.Muted,
	Accent = P.Cyan,
	Stamina = P.Lime,
	StaminaLow = P.Orange,
	StaminaExhaust = P.CoralRed,
	ChargeLow = P.Cyan,
	ChargeMid = P.Gold,
	ChargeHigh = P.Pink,
	Curve = Color3.fromRGB(116, 214, 255),
	Power = P.Orange,
	CooldownBg = Color3.fromRGB(58, 22, 44),
	CooldownText = Color3.fromRGB(255, 144, 162),
	Volley = P.Gold,
	Bicycle = P.Pink,
	Goal = P.Gold,
	ExitLobbyBg = Color3.fromRGB(224, 64, 114),
	ExitLobbyBgDark = Color3.fromRGB(164, 38, 86),
	ExitLobbyStroke = Color3.fromRGB(255, 186, 212),
}

function HUDController.new(onExitToLobby: (() -> ())?)
	local self = setmetatable({}, HUDController)
	self.OnExitToLobby = onExitToLobby

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild("ArcadeFootballHUD")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "ArcadeFootballHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- =========================================================================
	-- 1. TOP-CENTER BROADCAST SCOREBOARD (Colorful Border + Soft Glow + Shadow)
	-- =========================================================================
	local scoreFrame = Instance.new("Frame")
	scoreFrame.Name = "Scoreboard"
	scoreFrame.Size = UDim2.new(0, 360, 0, 50)
	scoreFrame.Position = UDim2.new(0.5, -180, 0, 12)
	scoreFrame.BackgroundColor3 = THEME.Bg
	scoreFrame.BackgroundTransparency = 0.06
	scoreFrame.BorderSizePixel = 0
	scoreFrame.ZIndex = 4
	scoreFrame.Parent = gui

	UIStyle.addCorner(scoreFrame, 14)
	UIStyle.addGradient(scoreFrame, Color3.fromRGB(34, 24, 72), Color3.fromRGB(20, 16, 44), 90)
	UIStyle.addBorder(scoreFrame, P.Cyan, 2.4, 0.06)
	UIStyle.addSoftGlow(scoreFrame, P.Purple, 14, 5, 0.80)
	UIStyle.addSlopShadow(scoreFrame, 14, 4)
	UIStyle.addTopGloss(scoreFrame, 14, 3)

	local redBadge = Instance.new("TextLabel")
	redBadge.Name = "RedBadge"
	redBadge.Size = UDim2.new(0, 56, 0, 30)
	redBadge.Position = UDim2.new(0, 10, 0.5, -15)
	redBadge.BackgroundColor3 = Color3.fromRGB(244, 82, 104)
	redBadge.BorderSizePixel = 0
	redBadge.Font = Enum.Font.GothamBlack
	redBadge.Text = "RED"
	redBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
	redBadge.TextSize = 13
	redBadge.ZIndex = 6
	redBadge.Parent = scoreFrame
	UIStyle.addCorner(redBadge, 8)
	UIStyle.addBorder(redBadge, Color3.fromRGB(255, 178, 190), 1.6)
	UIStyle.addGradient(redBadge, Color3.fromRGB(255, 98, 118), Config.Lobby.RedColor, 90)
	UIStyle.addTextOutline(redBadge, Color3.fromRGB(96, 18, 32), 1.4)

	local redScoreLbl = Instance.new("TextLabel")
	redScoreLbl.Name = "RedScore"
	redScoreLbl.Size = UDim2.new(0, 30, 1, 0)
	redScoreLbl.Position = UDim2.new(0, 70, 0, 0)
	redScoreLbl.BackgroundTransparency = 1
	redScoreLbl.Font = Enum.Font.GothamBlack
	redScoreLbl.Text = "0"
	redScoreLbl.TextColor3 = THEME.Text
	redScoreLbl.TextSize = 22
	redScoreLbl.ZIndex = 6
	redScoreLbl.Parent = scoreFrame
	UIStyle.addTextOutline(redScoreLbl, P.InkDark, 2.0)

	local dashLbl = Instance.new("TextLabel")
	dashLbl.Size = UDim2.new(0, 14, 1, 0)
	dashLbl.Position = UDim2.new(0, 100, 0, 0)
	dashLbl.BackgroundTransparency = 1
	dashLbl.Font = Enum.Font.GothamBlack
	dashLbl.Text = ":"
	dashLbl.TextColor3 = P.Gold
	dashLbl.TextSize = 20
	dashLbl.ZIndex = 6
	dashLbl.Parent = scoreFrame

	local blueScoreLbl = Instance.new("TextLabel")
	blueScoreLbl.Name = "BlueScore"
	blueScoreLbl.Size = UDim2.new(0, 30, 1, 0)
	blueScoreLbl.Position = UDim2.new(0, 114, 0, 0)
	blueScoreLbl.BackgroundTransparency = 1
	blueScoreLbl.Font = Enum.Font.GothamBlack
	blueScoreLbl.Text = "0"
	blueScoreLbl.TextColor3 = THEME.Text
	blueScoreLbl.TextSize = 22
	blueScoreLbl.ZIndex = 6
	blueScoreLbl.Parent = scoreFrame
	UIStyle.addTextOutline(blueScoreLbl, P.InkDark, 2.0)

	local blueBadge = Instance.new("TextLabel")
	blueBadge.Name = "BlueBadge"
	blueBadge.Size = UDim2.new(0, 60, 0, 30)
	blueBadge.Position = UDim2.new(0, 148, 0.5, -15)
	blueBadge.BackgroundColor3 = Color3.fromRGB(72, 168, 255)
	blueBadge.BorderSizePixel = 0
	blueBadge.Font = Enum.Font.GothamBlack
	blueBadge.Text = "BLUE"
	blueBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
	blueBadge.TextSize = 13
	blueBadge.ZIndex = 6
	blueBadge.Parent = scoreFrame
	UIStyle.addCorner(blueBadge, 8)
	UIStyle.addBorder(blueBadge, Color3.fromRGB(168, 224, 255), 1.6)
	UIStyle.addGradient(blueBadge, Color3.fromRGB(92, 184, 255), Config.Lobby.BlueColor, 90)
	UIStyle.addTextOutline(blueBadge, Color3.fromRGB(16, 46, 98), 1.4)

	local divider = Instance.new("Frame")
	divider.Size = UDim2.new(0, 2, 0, 28)
	divider.Position = UDim2.new(0, 217, 0.5, -14)
	divider.BackgroundColor3 = P.Purple
	divider.BorderSizePixel = 0
	divider.ZIndex = 6
	divider.Parent = scoreFrame

	local halfBadge = Instance.new("TextLabel")
	halfBadge.Name = "HalfBadge"
	halfBadge.Size = UDim2.new(0, 50, 0, 26)
	halfBadge.Position = UDim2.new(0, 227, 0.5, -13)
	halfBadge.BackgroundColor3 = Color3.fromRGB(58, 36, 98)
	halfBadge.BorderSizePixel = 0
	halfBadge.Font = Enum.Font.GothamBlack
	halfBadge.Text = "1ST"
	halfBadge.TextColor3 = P.Gold
	halfBadge.TextSize = 12
	halfBadge.Rotation = -2
	halfBadge.ZIndex = 6
	halfBadge.Parent = scoreFrame
	UIStyle.addCorner(halfBadge, 7)
	UIStyle.addBorder(halfBadge, P.Gold, 1.5, 0.15)
	UIStyle.addTextOutline(halfBadge, P.InkDark, 1.4)

	local timerText = Instance.new("TextLabel")
	timerText.Name = "TimerText"
	timerText.Size = UDim2.new(0, 72, 1, 0)
	timerText.Position = UDim2.new(0, 282, 0, 0)
	timerText.BackgroundTransparency = 1
	timerText.Font = Enum.Font.GothamBlack
	timerText.Text = "2:30"
	timerText.TextColor3 = P.Cyan
	timerText.TextSize = 18
	timerText.TextXAlignment = Enum.TextXAlignment.Center
	timerText.ZIndex = 6
	timerText.Parent = scoreFrame
	UIStyle.addTextOutline(timerText, P.InkDark, 1.8)

	-- =========================================================================
	-- 2. TOP-RIGHT EXIT TO LOBBY BUTTON (Chunky Playful Arcade Pill)
	-- =========================================================================
	local exitBtn = Instance.new("TextButton")
	exitBtn.Name = "ExitToLobbyButton"
	exitBtn.Size = UDim2.new(0, 146, 0, 38)
	exitBtn.Position = UDim2.new(1, -162, 0, 16)
	exitBtn.BackgroundColor3 = THEME.ExitLobbyBg
	exitBtn.BorderSizePixel = 0
	exitBtn.AutoButtonColor = true
	exitBtn.Font = Enum.Font.GothamBlack
	exitBtn.Text = "EXIT TO LOBBY"
	exitBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	exitBtn.TextSize = 13
	exitBtn.Visible = false
	exitBtn.ZIndex = 5
	exitBtn.Parent = gui

	UIStyle.addCorner(exitBtn, 11)
	UIStyle.addGradient(exitBtn, THEME.ExitLobbyBg, THEME.ExitLobbyBgDark, 90)
	UIStyle.addBorder(exitBtn, THEME.ExitLobbyStroke, 2.0)
	UIStyle.addSoftGlow(exitBtn, P.Pink, 11, 4, 0.82)
	UIStyle.addSlopShadow(exitBtn, 11, 3)
	UIStyle.addTextOutline(exitBtn, Color3.fromRGB(74, 14, 42), 1.5)

	exitBtn.MouseButton1Click:Connect(function()
		if self.OnExitToLobby then
			self.OnExitToLobby()
		end
	end)

	-- =========================================================================
	-- 3. GOAL CELEBRATION BANNER (Punchy Tilted "Slop" Pop + Glow)
	-- =========================================================================
	local bannerFrame = Instance.new("Frame")
	bannerFrame.Name = "Banner"
	bannerFrame.Size = UDim2.new(0, 360, 0, 56)
	bannerFrame.Position = UDim2.new(0.5, -180, 0, 72)
	bannerFrame.BackgroundColor3 = Color3.fromRGB(48, 22, 82)
	bannerFrame.BackgroundTransparency = 0.04
	bannerFrame.BorderSizePixel = 0
	bannerFrame.Rotation = -1.8
	bannerFrame.Visible = false
	bannerFrame.ZIndex = 8
	bannerFrame.Parent = gui

	UIStyle.addCorner(bannerFrame, 15)
	UIStyle.addGradient(bannerFrame, Color3.fromRGB(82, 32, 128), Color3.fromRGB(36, 18, 66), 90)
	UIStyle.addBorder(bannerFrame, P.Gold, 2.8)
	UIStyle.addSoftGlow(bannerFrame, P.Gold, 15, 7, 0.72)
	UIStyle.addSlopShadow(bannerFrame, 15, 5)
	UIStyle.addTopGloss(bannerFrame, 15, 4)

	local bannerLabel = Instance.new("TextLabel")
	bannerLabel.Name = "BannerLabel"
	bannerLabel.Size = UDim2.fromScale(1, 1)
	bannerLabel.BackgroundTransparency = 1
	bannerLabel.Font = Enum.Font.GothamBlack
	bannerLabel.Text = "GOAL!!"
	bannerLabel.TextColor3 = P.Gold
	bannerLabel.TextSize = 26
	bannerLabel.ZIndex = 10
	bannerLabel.Parent = bannerFrame
	UIStyle.addTextOutline(bannerLabel, P.InkDark, 2.4)

	-- =========================================================================
	-- 4. BOTTOM-CENTER STAMINA, POWER & MODE CLUSTER
	-- =========================================================================
	local meterCluster = Instance.new("Frame")
	meterCluster.Name = "MeterCluster"
	meterCluster.Size = UDim2.new(0, 322, 0, 64)
	meterCluster.Position = UDim2.new(0.5, -161, 1, -78)
	meterCluster.BackgroundColor3 = THEME.Bg
	meterCluster.BackgroundTransparency = 0.08
	meterCluster.BorderSizePixel = 0
	meterCluster.ZIndex = 4
	meterCluster.Parent = gui

	UIStyle.addCorner(meterCluster, 15)
	UIStyle.addGradient(meterCluster, Color3.fromRGB(34, 24, 72), Color3.fromRGB(20, 16, 44), 90)
	UIStyle.addBorder(meterCluster, P.Purple, 2.2)
	UIStyle.addSoftGlow(meterCluster, P.Cyan, 15, 5, 0.84)
	UIStyle.addSlopShadow(meterCluster, 15, 4)
	UIStyle.addTopGloss(meterCluster, 15, 3)

	local stamLabel = Instance.new("TextLabel")
	stamLabel.Size = UDim2.new(0, 76, 0, 18)
	stamLabel.Position = UDim2.new(0, 12, 0, 8)
	stamLabel.BackgroundTransparency = 1
	stamLabel.Font = Enum.Font.GothamBlack
	stamLabel.Text = "STAMINA"
	stamLabel.TextColor3 = P.Lime
	stamLabel.TextSize = 10
	stamLabel.TextXAlignment = Enum.TextXAlignment.Left
	stamLabel.ZIndex = 6
	stamLabel.Parent = meterCluster
	UIStyle.addTextOutline(stamLabel, P.InkDark, 1.2)

	local stamTrack = Instance.new("Frame")
	stamTrack.Size = UDim2.new(1, -24, 0, 10)
	stamTrack.Position = UDim2.new(0, 12, 0, 29)
	stamTrack.BackgroundColor3 = Color3.fromRGB(18, 14, 38)
	stamTrack.BorderSizePixel = 0
	stamTrack.ZIndex = 6
	stamTrack.Parent = meterCluster
	UIStyle.addCorner(stamTrack, 6)
	UIStyle.addBorder(stamTrack, Color3.fromRGB(82, 68, 134), 1.2)

	local stamFill = Instance.new("Frame")
	stamFill.Size = UDim2.new(1, 0, 1, 0)
	stamFill.BackgroundColor3 = THEME.Stamina
	stamFill.BorderSizePixel = 0
	stamFill.ZIndex = 7
	stamFill.Parent = stamTrack
	UIStyle.addCorner(stamFill, 6)
	UIStyle.addGradient(stamFill, Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 212, 224), 90)

	local chargeTrack = Instance.new("Frame")
	chargeTrack.Size = UDim2.new(1, -24, 0, 9)
	chargeTrack.Position = UDim2.new(0, 12, 0, 44)
	chargeTrack.BackgroundColor3 = Color3.fromRGB(18, 14, 38)
	chargeTrack.BorderSizePixel = 0
	chargeTrack.ZIndex = 6
	chargeTrack.Parent = meterCluster
	UIStyle.addCorner(chargeTrack, 6)
	UIStyle.addBorder(chargeTrack, Color3.fromRGB(82, 68, 134), 1.2)

	local chargeFill = Instance.new("Frame")
	chargeFill.Size = UDim2.new(0, 0, 1, 0)
	chargeFill.BackgroundColor3 = THEME.ChargeLow
	chargeFill.BorderSizePixel = 0
	chargeFill.ZIndex = 7
	chargeFill.Parent = chargeTrack
	UIStyle.addCorner(chargeFill, 6)
	UIStyle.addGradient(chargeFill, Color3.fromRGB(255, 255, 255), Color3.fromRGB(205, 205, 225), 90)

	local curveBadge = Instance.new("TextLabel")
	curveBadge.Name = "CurveBadge"
	curveBadge.Size = UDim2.new(0, 96, 0, 18)
	curveBadge.Position = UDim2.new(0, 94, 0, 7)
	curveBadge.BackgroundColor3 = THEME.Panel
	curveBadge.BorderSizePixel = 0
	curveBadge.Font = Enum.Font.GothamBlack
	curveBadge.Text = "CURVE: OFF"
	curveBadge.TextColor3 = THEME.Muted
	curveBadge.TextSize = 10
	curveBadge.ZIndex = 6
	curveBadge.Parent = meterCluster
	UIStyle.addCorner(curveBadge, 6)
	local curveStroke = UIStyle.addBorder(curveBadge, Color3.fromRGB(92, 78, 148), 1.3)

	local powerBadge = Instance.new("TextLabel")
	powerBadge.Name = "PowerBadge"
	powerBadge.Size = UDim2.new(0, 108, 0, 18)
	powerBadge.Position = UDim2.new(1, -120, 0, 7)
	powerBadge.BackgroundColor3 = THEME.Panel
	powerBadge.BorderSizePixel = 0
	powerBadge.Font = Enum.Font.GothamBlack
	powerBadge.Text = "⚡ POWER READY"
	powerBadge.TextColor3 = P.Gold
	powerBadge.TextSize = 10
	powerBadge.ZIndex = 6
	powerBadge.Parent = meterCluster
	UIStyle.addCorner(powerBadge, 6)
	local powerStroke = UIStyle.addBorder(powerBadge, P.Orange, 1.3, 0.25)

	-- Compact cooldown pills for Slide Tackle (3s) & Poke (1.5s)
	local tackleCooldownRow = Instance.new("Frame")
	tackleCooldownRow.Name = "TackleCooldownRow"
	tackleCooldownRow.Size = UDim2.new(0, 232, 0, 24)
	tackleCooldownRow.Position = UDim2.new(0.5, -116, 1, -106)
	tackleCooldownRow.BackgroundTransparency = 1
	tackleCooldownRow.ZIndex = 5
	tackleCooldownRow.Parent = gui

	local cdLayout = Instance.new("UIListLayout")
	cdLayout.FillDirection = Enum.FillDirection.Horizontal
	cdLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cdLayout.Padding = UDim.new(0, 8)
	cdLayout.Parent = tackleCooldownRow

	local function makeCooldownPill(name: string): TextLabel
		local pill = Instance.new("TextLabel")
		pill.Name = name
		pill.Size = UDim2.new(0, 104, 0, 22)
		pill.BackgroundColor3 = THEME.CooldownBg
		pill.BackgroundTransparency = 0.08
		pill.BorderSizePixel = 0
		pill.Font = Enum.Font.GothamBlack
		pill.Text = ""
		pill.TextColor3 = THEME.CooldownText
		pill.TextSize = 10
		pill.Visible = false
		pill.ZIndex = 6
		pill.Parent = tackleCooldownRow
		UIStyle.addCorner(pill, 7)
		UIStyle.addBorder(pill, P.Pink, 1.5, 0.15)
		UIStyle.addTextOutline(pill, P.InkDark, 1.2)
		return pill
	end

	local slideCooldownPill = makeCooldownPill("SlideCooldownPill")
	local pokeCooldownPill = makeCooldownPill("PokeCooldownPill")

	-- Contextual Volley / Bicycle badge (playful tilt + soft glow)
	local airBadge = Instance.new("TextLabel")
	airBadge.Name = "AirBadge"
	airBadge.Size = UDim2.new(0, 200, 0, 28)
	airBadge.Position = UDim2.new(0.5, -100, 1, -138)
	airBadge.BackgroundColor3 = Color3.fromRGB(48, 22, 80)
	airBadge.BackgroundTransparency = 0.06
	airBadge.BorderSizePixel = 0
	airBadge.Font = Enum.Font.GothamBlack
	airBadge.Text = ""
	airBadge.TextColor3 = THEME.Volley
	airBadge.TextSize = 12
	airBadge.Rotation = -1.6
	airBadge.Visible = false
	airBadge.ZIndex = 7
	airBadge.Parent = gui
	UIStyle.addCorner(airBadge, 9)
	local airStroke = UIStyle.addBorder(airBadge, THEME.Volley, 2.0)
	local airGlow = UIStyle.addSoftGlow(airBadge, THEME.Volley, 9, 4, 0.78)
	UIStyle.addTextOutline(airBadge, P.InkDark, 1.5)

	-- =========================================================================
	-- 5. COLLAPSIBLE CONTROLS GUIDE (Middle-Right, Clear of Item Shop & Topbar)
	-- =========================================================================
	local helpContainer = Instance.new("Frame")
	helpContainer.Name = "ControlsGuide"
	helpContainer.AnchorPoint = Vector2.new(1, 0.5)
	helpContainer.Size = UDim2.new(0, 238, 0, 28)
	helpContainer.Position = UDim2.new(1, -14, 0.56, 0)
	helpContainer.BackgroundColor3 = THEME.Bg
	helpContainer.BackgroundTransparency = 0.10
	helpContainer.BorderSizePixel = 0
	helpContainer.ClipsDescendants = true
	helpContainer.ZIndex = 4
	helpContainer.Parent = gui
	UIStyle.addCorner(helpContainer, 11)
	UIStyle.addGradient(helpContainer, Color3.fromRGB(34, 24, 72), Color3.fromRGB(20, 16, 44), 90)
	UIStyle.addBorder(helpContainer, P.Purple, 1.8, 0.10)

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Name = "ToggleHeader"
	toggleBtn.Size = UDim2.new(1, 0, 0, 28)
	toggleBtn.BackgroundTransparency = 1
	toggleBtn.Font = Enum.Font.GothamBlack
	toggleBtn.Text = "★ CONTROLS  [H]"
	toggleBtn.TextColor3 = P.Cyan
	toggleBtn.TextSize = 11
	toggleBtn.ZIndex = 6
	toggleBtn.Parent = helpContainer
	UIStyle.addTextOutline(toggleBtn, P.InkDark, 1.2)

	local listHolder = Instance.new("Frame")
	listHolder.Name = "Rows"
	listHolder.Size = UDim2.new(1, -14, 0, 340)
	listHolder.Position = UDim2.new(0, 7, 0, 30)
	listHolder.BackgroundTransparency = 1
	listHolder.ZIndex = 5
	listHolder.Parent = helpContainer

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 2)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = listHolder

	local rowHeight = 19
	local orderCount = 0
	for idx, actionName in InputConfig.DisplayOrder do
		local binding = InputConfig.getBinding(actionName)
		if binding then
			orderCount += 1
			local row = Instance.new("Frame")
			row.Name = actionName
			row.Size = UDim2.new(1, 0, 0, rowHeight)
			row.BackgroundTransparency = 1
			row.LayoutOrder = idx
			row.ZIndex = 5
			row.Parent = listHolder

			local keyLbl = Instance.new("TextLabel")
			keyLbl.Size = UDim2.new(0.42, 0, 1, 0)
			keyLbl.BackgroundTransparency = 1
			keyLbl.Font = Enum.Font.GothamBlack
			keyLbl.Text = binding.DisplayKey
			keyLbl.TextColor3 = if orderCount % 2 == 1 then P.Cyan else P.Gold
			keyLbl.TextSize = 10
			keyLbl.TextXAlignment = Enum.TextXAlignment.Left
			keyLbl.TextTruncate = Enum.TextTruncate.AtEnd
			keyLbl.ZIndex = 6
			keyLbl.Parent = row

			local descLbl = Instance.new("TextLabel")
			descLbl.Size = UDim2.new(0.58, 0, 1, 0)
			descLbl.Position = UDim2.new(0.42, 0, 0, 0)
			descLbl.BackgroundTransparency = 1
			descLbl.Font = Enum.Font.GothamBold
			descLbl.Text = binding.Description
			descLbl.TextColor3 = THEME.Text
			descLbl.TextSize = 10
			descLbl.TextXAlignment = Enum.TextXAlignment.Right
			descLbl.TextTruncate = Enum.TextTruncate.AtEnd
			descLbl.ZIndex = 6
			descLbl.Parent = row
		end
	end

	self.Gui = gui
	self.Player = player
	self.ScoreFrame = scoreFrame
	self.RedScoreLabel = redScoreLbl
	self.BlueScoreLabel = blueScoreLbl
	self.HalfBadge = halfBadge
	self.TimerText = timerText
	self.ExitButton = exitBtn
	self.BannerFrame = bannerFrame
	self.BannerLabel = bannerLabel
	self.MeterCluster = meterCluster
	self.StamFill = stamFill
	self.ChargeFill = chargeFill
	self.CurveBadge = curveBadge
	self.CurveStroke = curveStroke
	self.PowerBadge = powerBadge
	self.PowerStroke = powerStroke
	self.SlideCooldownPill = slideCooldownPill
	self.PokeCooldownPill = pokeCooldownPill
	self.AirBadge = airBadge
	self.AirStroke = airStroke
	self.AirGlow = airGlow
	self.HelpContainer = helpContainer
	self.ToggleBtn = toggleBtn
	self.ExpandedHeight = 36 + orderCount * (rowHeight + 2)
	self.HelpOpen = false
	self.BannerHideAt = 0
	self.BannerShownAt = 0
	self.LastSentCharge = -1

	toggleBtn.MouseButton1Click:Connect(function()
		self:toggleHelp()
	end)

	self:_syncVisibility()
	return self
end

function HUDController:_isInLobby(): boolean
	if self.Player and self.Player:GetAttribute("InLobby") == true then
		return true
	end
	return false
end

function HUDController:_shouldHideMatchHUD(): boolean
	if self:_isInLobby() then
		return true
	end
	return workspace:GetAttribute("ReplayPlaying") == true or workspace:GetAttribute("MatchFrozen") == true
end

function HUDController:_syncVisibility()
	local hideHUD = self:_shouldHideMatchHUD()
	self.ScoreFrame.Visible = not hideHUD
	self.ExitButton.Visible = not hideHUD
	self.MeterCluster.Visible = not hideHUD

	local modalOpen = self.Player ~= nil
		and (self.Player:GetAttribute("LockerRoomOpen") == true or self.Player:GetAttribute("ShowpieceModalOpen") == true)
	self.HelpContainer.Visible = not modalOpen

	if hideHUD then
		self.AirBadge.Visible = false
		self.SlideCooldownPill.Visible = false
		self.PokeCooldownPill.Visible = false
		if self:_isInLobby() or workspace:GetAttribute("ReplayPlaying") == true then
			self.BannerFrame.Visible = false
		end
	end
end

function HUDController:toggleHelp()
	self.HelpOpen = not self.HelpOpen
	self.HelpContainer.Size = if self.HelpOpen
		then UDim2.new(0, 238, 0, self.ExpandedHeight)
		else UDim2.new(0, 238, 0, 28)
	self.ToggleBtn.Text = if self.HelpOpen then "★ HIDE CONTROLS  [H]" else "★ CONTROLS  [H]"
	self.ToggleBtn.TextColor3 = if self.HelpOpen then P.Gold else P.Cyan
end

function HUDController:updateScore(
	redScore: number,
	blueScore: number,
	timerStr: string,
	halfLabel: string?,
	clockOnly: string?
)
	self.RedScoreLabel.Text = tostring(redScore)
	self.BlueScoreLabel.Text = tostring(blueScore)
	if halfLabel and clockOnly then
		self.HalfBadge.Text = halfLabel
		self.TimerText.Text = clockOnly
	else
		self.HalfBadge.Text = "MATCH"
		self.TimerText.Text = timerStr
	end
end

function HUDController:showBanner(text: string, style: string?)
	if self:_isInLobby() then
		return
	end
	if style ~= "Goal" then
		return
	end
	self.BannerLabel.Text = "★ " .. text .. " ★"
	self.BannerLabel.TextColor3 = THEME.Goal
	self.BannerFrame.Visible = true
	self.BannerShownAt = os.clock()
	self.BannerHideAt = self.BannerShownAt + 2.4
end

function HUDController:updateCurveMode(mode: string)
	if mode == "Left" then
		self.CurveBadge.Text = "CURVE: LEFT"
		self.CurveBadge.TextColor3 = THEME.Curve
		self.CurveStroke.Color = P.Cyan
	elseif mode == "Right" then
		self.CurveBadge.Text = "CURVE: RIGHT"
		self.CurveBadge.TextColor3 = THEME.Curve
		self.CurveStroke.Color = P.Cyan
	else
		self.CurveBadge.Text = "CURVE: OFF"
		self.CurveBadge.TextColor3 = THEME.Muted
		self.CurveStroke.Color = Color3.fromRGB(92, 78, 148)
	end
end

function HUDController:updateMeters(
	staminaRatio: number,
	exhausted: boolean,
	chargeRatio: number,
	curveActive: boolean,
	powerActive: boolean,
	aerialOption: string?,
	_hasBall: boolean,
	powerCooldownRemain: number?,
	slideCooldownRemain: number?,
	pokeCooldownRemain: number?
)
	if self:_shouldHideMatchHUD() then
		self.MeterCluster.Visible = false
		self.AirBadge.Visible = false
		self.SlideCooldownPill.Visible = false
		self.PokeCooldownPill.Visible = false
		return
	end

	self.MeterCluster.Visible = true

	local s = math.clamp(staminaRatio, 0, 1)
	self.StamFill.Size = UDim2.new(s, 0, 1, 0)
	if exhausted or s <= 0.15 then
		self.StamFill.BackgroundColor3 = THEME.StaminaExhaust
	elseif s <= 0.40 then
		self.StamFill.BackgroundColor3 = THEME.StaminaLow
	else
		self.StamFill.BackgroundColor3 = THEME.Stamina
	end

	local c = math.clamp(chargeRatio, 0, 1)
	self.ChargeFill.Size = UDim2.new(c, 0, 1, 0)
	if c < 0.45 then
		self.ChargeFill.BackgroundColor3 = THEME.ChargeLow
	elseif c < 0.78 then
		self.ChargeFill.BackgroundColor3 = THEME.ChargeMid
	else
		self.ChargeFill.BackgroundColor3 = THEME.ChargeHigh
	end

	if curveActive then
		self.CurveBadge.BackgroundColor3 = Color3.fromRGB(26, 62, 108)
	else
		self.CurveBadge.BackgroundColor3 = THEME.Panel
	end

	local pRemain = powerCooldownRemain or 0
	if pRemain > 0.05 then
		self.PowerBadge.BackgroundColor3 = THEME.CooldownBg
		self.PowerBadge.TextColor3 = THEME.CooldownText
		self.PowerStroke.Color = P.Pink
		self.PowerBadge.Text = string.format("POWER: %ds", math.ceil(pRemain))
	elseif powerActive then
		self.PowerBadge.BackgroundColor3 = Color3.fromRGB(112, 46, 22)
		self.PowerBadge.TextColor3 = P.Gold
		self.PowerStroke.Color = P.Gold
		self.PowerBadge.Text = "⚡ POWER SHOT!"
	else
		self.PowerBadge.BackgroundColor3 = Color3.fromRGB(56, 36, 94)
		self.PowerBadge.TextColor3 = P.Gold
		self.PowerStroke.Color = P.Orange
		self.PowerBadge.Text = "⚡ POWER READY"
	end

	local sRemain = slideCooldownRemain or 0
	if sRemain > 0.05 then
		self.SlideCooldownPill.Text = string.format("TACKLE %.1fs", sRemain)
		self.SlideCooldownPill.Visible = true
	else
		self.SlideCooldownPill.Visible = false
	end

	local kRemain = pokeCooldownRemain or 0
	if kRemain > 0.05 then
		self.PokeCooldownPill.Text = string.format("POKE %.1fs", kRemain)
		self.PokeCooldownPill.Visible = true
	else
		self.PokeCooldownPill.Visible = false
	end

	if aerialOption == "BicycleKick" then
		self.AirBadge.Text = "⚡ BICYCLE KICK READY!"
		self.AirBadge.TextColor3 = THEME.Bicycle
		self.AirStroke.Color = THEME.Bicycle
		self.AirGlow.BackgroundColor3 = THEME.Bicycle
		self.AirBadge.Visible = true
	elseif aerialOption == "Volley" then
		self.AirBadge.Text = "★ VOLLEY READY!"
		self.AirBadge.TextColor3 = THEME.Volley
		self.AirStroke.Color = THEME.Volley
		self.AirGlow.BackgroundColor3 = THEME.Volley
		self.AirBadge.Visible = true
	else
		self.AirBadge.Visible = false
	end

	if math.abs(c - self.LastSentCharge) >= 0.03 then
		self.LastSentCharge = c
		local char = self.Player.Character
		if char then
			char:SetAttribute("ChargeAlpha", c)
		end
	end
end

function HUDController:updateFrame(_ball: BasePart?, _character: Model?)
	self:_syncVisibility()
	local now = os.clock()
	if self.BannerFrame.Visible then
		if now >= self.BannerHideAt then
			self.BannerFrame.Visible = false
		else
			-- Subtle playful wobble on the GOAL banner
			local t = now - self.BannerShownAt
			self.BannerFrame.Rotation = -1.6 + math.sin(t * 10) * 1.4
		end
	end
	if self.AirBadge.Visible then
		self.AirBadge.Rotation = math.sin(now * 8) * 2.0
	end
end

return HUDController
