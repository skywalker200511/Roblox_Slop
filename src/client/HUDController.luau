--!strict
-- Client 2D HUD & Controls Guide:
-- - Broadcast-style top-center Scoreboard (RED [score] - [score] BLUE | 1ST/2ND clock)
-- - Compact top-right "EXIT TO LOBBY" button during active match play
-- - Sleek bottom-center meters (Stamina, Shot Charge, Curve active indicator,
--   Power Shot indicator with live 20s cooldown timer, contextual Volley /
--   Bicycle badge, and compact Slide Tackle / Poke cooldown pills)
-- - Auto-hides cleanly in the Lobby, during Goal Replays, and during Halftime/Fulltime screens
-- - Collapsible Controls Guide (toggleable via H or click)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local InputConfig = require(ReplicatedStorage.Shared.InputConfig)

local HUDController = {}
HUDController.__index = HUDController

local THEME = {
	Bg = Color3.fromRGB(16, 20, 28),
	Panel = Color3.fromRGB(22, 27, 38),
	Stroke = Color3.fromRGB(54, 64, 82),
	Text = Color3.fromRGB(240, 245, 252),
	Muted = Color3.fromRGB(142, 156, 180),
	Accent = Color3.fromRGB(88, 178, 255),
	Stamina = Color3.fromRGB(66, 214, 148),
	StaminaLow = Color3.fromRGB(238, 152, 54),
	StaminaExhaust = Color3.fromRGB(224, 68, 76),
	ChargeLow = Color3.fromRGB(72, 224, 255),
	ChargeMid = Color3.fromRGB(255, 208, 56),
	ChargeHigh = Color3.fromRGB(255, 76, 54),
	Curve = Color3.fromRGB(116, 178, 255),
	Power = Color3.fromRGB(255, 148, 52),
	CooldownBg = Color3.fromRGB(40, 24, 28),
	CooldownText = Color3.fromRGB(238, 134, 124),
	Volley = Color3.fromRGB(250, 204, 72),
	Bicycle = Color3.fromRGB(248, 118, 62),
	Goal = Color3.fromRGB(255, 214, 78),
	ExitLobbyBg = Color3.fromRGB(36, 42, 56),
	ExitLobbyStroke = Color3.fromRGB(120, 136, 166),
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

	-- Top-center Broadcast Scoreboard (RED 0 - 0 BLUE | 1ST 2:30)
	local scoreFrame = Instance.new("Frame")
	scoreFrame.Name = "Scoreboard"
	scoreFrame.Size = UDim2.new(0, 344, 0, 46)
	scoreFrame.Position = UDim2.new(0.5, -172, 0, 12)
	scoreFrame.BackgroundColor3 = THEME.Bg
	scoreFrame.BackgroundTransparency = 0.14
	scoreFrame.BorderSizePixel = 0
	scoreFrame.Parent = gui

	local scoreCorner = Instance.new("UICorner")
	scoreCorner.CornerRadius = UDim.new(0, 12)
	scoreCorner.Parent = scoreFrame

	local scoreStroke = Instance.new("UIStroke")
	scoreStroke.Color = THEME.Stroke
	scoreStroke.Thickness = 1.5
	scoreStroke.Parent = scoreFrame

	local redBadge = Instance.new("TextLabel")
	redBadge.Name = "RedBadge"
	redBadge.Size = UDim2.new(0, 52, 0, 28)
	redBadge.Position = UDim2.new(0, 10, 0.5, -14)
	redBadge.BackgroundColor3 = Config.Lobby.RedColor
	redBadge.BorderSizePixel = 0
	redBadge.Font = Enum.Font.GothamBlack
	redBadge.Text = "RED"
	redBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
	redBadge.TextSize = 13
	redBadge.Parent = scoreFrame
	Instance.new("UICorner", redBadge).CornerRadius = UDim.new(0, 6)

	local redScoreLbl = Instance.new("TextLabel")
	redScoreLbl.Name = "RedScore"
	redScoreLbl.Size = UDim2.new(0, 28, 1, 0)
	redScoreLbl.Position = UDim2.new(0, 66, 0, 0)
	redScoreLbl.BackgroundTransparency = 1
	redScoreLbl.Font = Enum.Font.GothamBlack
	redScoreLbl.Text = "0"
	redScoreLbl.TextColor3 = THEME.Text
	redScoreLbl.TextSize = 20
	redScoreLbl.Parent = scoreFrame

	local dashLbl = Instance.new("TextLabel")
	dashLbl.Size = UDim2.new(0, 14, 1, 0)
	dashLbl.Position = UDim2.new(0, 94, 0, 0)
	dashLbl.BackgroundTransparency = 1
	dashLbl.Font = Enum.Font.GothamBold
	dashLbl.Text = "-"
	dashLbl.TextColor3 = THEME.Muted
	dashLbl.TextSize = 18
	dashLbl.Parent = scoreFrame

	local blueScoreLbl = Instance.new("TextLabel")
	blueScoreLbl.Name = "BlueScore"
	blueScoreLbl.Size = UDim2.new(0, 28, 1, 0)
	blueScoreLbl.Position = UDim2.new(0, 108, 0, 0)
	blueScoreLbl.BackgroundTransparency = 1
	blueScoreLbl.Font = Enum.Font.GothamBlack
	blueScoreLbl.Text = "0"
	blueScoreLbl.TextColor3 = THEME.Text
	blueScoreLbl.TextSize = 20
	blueScoreLbl.Parent = scoreFrame

	local blueBadge = Instance.new("TextLabel")
	blueBadge.Name = "BlueBadge"
	blueBadge.Size = UDim2.new(0, 56, 0, 28)
	blueBadge.Position = UDim2.new(0, 140, 0.5, -14)
	blueBadge.BackgroundColor3 = Config.Lobby.BlueColor
	blueBadge.BorderSizePixel = 0
	blueBadge.Font = Enum.Font.GothamBlack
	blueBadge.Text = "BLUE"
	blueBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
	blueBadge.TextSize = 13
	blueBadge.Parent = scoreFrame
	Instance.new("UICorner", blueBadge).CornerRadius = UDim.new(0, 6)

	local divider = Instance.new("Frame")
	divider.Size = UDim2.new(0, 1, 0, 26)
	divider.Position = UDim2.new(0, 206, 0.5, -13)
	divider.BackgroundColor3 = THEME.Stroke
	divider.BorderSizePixel = 0
	divider.Parent = scoreFrame

	local halfBadge = Instance.new("TextLabel")
	halfBadge.Name = "HalfBadge"
	halfBadge.Size = UDim2.new(0, 48, 0, 24)
	halfBadge.Position = UDim2.new(0, 216, 0.5, -12)
	halfBadge.BackgroundColor3 = THEME.Panel
	halfBadge.BorderSizePixel = 0
	halfBadge.Font = Enum.Font.GothamBlack
	halfBadge.Text = "1ST"
	halfBadge.TextColor3 = THEME.Goal
	halfBadge.TextSize = 12
	halfBadge.Parent = scoreFrame
	Instance.new("UICorner", halfBadge).CornerRadius = UDim.new(0, 6)

	local timerText = Instance.new("TextLabel")
	timerText.Name = "TimerText"
	timerText.Size = UDim2.new(0, 68, 1, 0)
	timerText.Position = UDim2.new(0, 268, 0, 0)
	timerText.BackgroundTransparency = 1
	timerText.Font = Enum.Font.GothamBlack
	timerText.Text = "2:30"
	timerText.TextColor3 = THEME.Text
	timerText.TextSize = 17
	timerText.TextXAlignment = Enum.TextXAlignment.Center
	timerText.Parent = scoreFrame

	-- Top-right Exit to Lobby button (shown while playing a match)
	local exitBtn = Instance.new("TextButton")
	exitBtn.Name = "ExitToLobbyButton"
	exitBtn.Size = UDim2.new(0, 138, 0, 36)
	exitBtn.Position = UDim2.new(1, -154, 0, 16)
	exitBtn.BackgroundColor3 = THEME.ExitLobbyBg
	exitBtn.BackgroundTransparency = 0.12
	exitBtn.BorderSizePixel = 0
	exitBtn.AutoButtonColor = true
	exitBtn.Font = Enum.Font.GothamBold
	exitBtn.Text = "EXIT TO LOBBY"
	exitBtn.TextColor3 = THEME.Text
	exitBtn.TextSize = 13
	exitBtn.Visible = false
	exitBtn.Parent = gui

	local exitCorner = Instance.new("UICorner")
	exitCorner.CornerRadius = UDim.new(0, 10)
	exitCorner.Parent = exitBtn

	local exitStroke = Instance.new("UIStroke")
	exitStroke.Color = THEME.ExitLobbyStroke
	exitStroke.Thickness = 1.5
	exitStroke.Parent = exitBtn

	exitBtn.MouseButton1Click:Connect(function()
		if self.OnExitToLobby then
			self.OnExitToLobby()
		end
	end)

	-- Goal celebration banner (only shown on GOAL!)
	local bannerFrame = Instance.new("Frame")
	bannerFrame.Name = "Banner"
	bannerFrame.Size = UDim2.new(0, 340, 0, 50)
	bannerFrame.Position = UDim2.new(0.5, -170, 0, 68)
	bannerFrame.BackgroundColor3 = THEME.Bg
	bannerFrame.BackgroundTransparency = 0.12
	bannerFrame.BorderSizePixel = 0
	bannerFrame.Visible = false
	bannerFrame.Parent = gui

	local bannerCorner = Instance.new("UICorner")
	bannerCorner.CornerRadius = UDim.new(0, 12)
	bannerCorner.Parent = bannerFrame

	local bannerStroke = Instance.new("UIStroke")
	bannerStroke.Color = THEME.Goal
	bannerStroke.Thickness = 2
	bannerStroke.Parent = bannerFrame

	local bannerLabel = Instance.new("TextLabel")
	bannerLabel.Name = "BannerLabel"
	bannerLabel.Size = UDim2.fromScale(1, 1)
	bannerLabel.BackgroundTransparency = 1
	bannerLabel.Font = Enum.Font.GothamBlack
	bannerLabel.Text = "GOAL!"
	bannerLabel.TextColor3 = THEME.Goal
	bannerLabel.TextSize = 22
	bannerLabel.Parent = bannerFrame

	-- Bottom-center Stamina, Power & Mode cluster
	local meterCluster = Instance.new("Frame")
	meterCluster.Name = "MeterCluster"
	meterCluster.Size = UDim2.new(0, 300, 0, 58)
	meterCluster.Position = UDim2.new(0.5, -150, 1, -74)
	meterCluster.BackgroundColor3 = THEME.Bg
	meterCluster.BackgroundTransparency = 0.18
	meterCluster.BorderSizePixel = 0
	meterCluster.Parent = gui

	local meterCorner = Instance.new("UICorner")
	meterCorner.CornerRadius = UDim.new(0, 14)
	meterCorner.Parent = meterCluster

	local meterStroke = Instance.new("UIStroke")
	meterStroke.Color = THEME.Stroke
	meterStroke.Thickness = 1.5
	meterStroke.Parent = meterCluster

	local stamLabel = Instance.new("TextLabel")
	stamLabel.Size = UDim2.new(0, 74, 0, 16)
	stamLabel.Position = UDim2.new(0, 12, 0, 8)
	stamLabel.BackgroundTransparency = 1
	stamLabel.Font = Enum.Font.GothamBold
	stamLabel.Text = "STAMINA"
	stamLabel.TextColor3 = THEME.Muted
	stamLabel.TextSize = 10
	stamLabel.TextXAlignment = Enum.TextXAlignment.Left
	stamLabel.Parent = meterCluster

	local stamTrack = Instance.new("Frame")
	stamTrack.Size = UDim2.new(1, -24, 0, 8)
	stamTrack.Position = UDim2.new(0, 12, 0, 24)
	stamTrack.BackgroundColor3 = THEME.Panel
	stamTrack.BorderSizePixel = 0
	stamTrack.Parent = meterCluster
	Instance.new("UICorner", stamTrack).CornerRadius = UDim.new(1, 0)

	local stamFill = Instance.new("Frame")
	stamFill.Size = UDim2.new(1, 0, 1, 0)
	stamFill.BackgroundColor3 = THEME.Stamina
	stamFill.BorderSizePixel = 0
	stamFill.Parent = stamTrack
	Instance.new("UICorner", stamFill).CornerRadius = UDim.new(1, 0)

	local chargeTrack = Instance.new("Frame")
	chargeTrack.Size = UDim2.new(1, -24, 0, 7)
	chargeTrack.Position = UDim2.new(0, 12, 0, 38)
	chargeTrack.BackgroundColor3 = THEME.Panel
	chargeTrack.BorderSizePixel = 0
	chargeTrack.Parent = meterCluster
	Instance.new("UICorner", chargeTrack).CornerRadius = UDim.new(1, 0)

	local chargeFill = Instance.new("Frame")
	chargeFill.Size = UDim2.new(0, 0, 1, 0)
	chargeFill.BackgroundColor3 = THEME.ChargeLow
	chargeFill.BorderSizePixel = 0
	chargeFill.Parent = chargeTrack
	Instance.new("UICorner", chargeFill).CornerRadius = UDim.new(1, 0)

	local curveBadge = Instance.new("TextLabel")
	curveBadge.Name = "CurveBadge"
	curveBadge.Size = UDim2.new(0, 92, 0, 16)
	curveBadge.Position = UDim2.new(0, 92, 0, 8)
	curveBadge.BackgroundColor3 = THEME.Panel
	curveBadge.BorderSizePixel = 0
	curveBadge.Font = Enum.Font.GothamBold
	curveBadge.Text = "CURVE: OFF"
	curveBadge.TextColor3 = THEME.Muted
	curveBadge.TextSize = 10
	curveBadge.Parent = meterCluster
	Instance.new("UICorner", curveBadge).CornerRadius = UDim.new(0, 5)

	local powerBadge = Instance.new("TextLabel")
	powerBadge.Name = "PowerBadge"
	powerBadge.Size = UDim2.new(0, 96, 0, 16)
	powerBadge.Position = UDim2.new(1, -108, 0, 8)
	powerBadge.BackgroundColor3 = THEME.Panel
	powerBadge.BorderSizePixel = 0
	powerBadge.Font = Enum.Font.GothamBold
	powerBadge.Text = "POWER SHOT"
	powerBadge.TextColor3 = THEME.Muted
	powerBadge.TextSize = 10
	powerBadge.Parent = meterCluster
	Instance.new("UICorner", powerBadge).CornerRadius = UDim.new(0, 5)

	-- Compact cooldown pills for Slide Tackle (3s) & Poke (1.5s), visible only while cooling down
	local tackleCooldownRow = Instance.new("Frame")
	tackleCooldownRow.Name = "TackleCooldownRow"
	tackleCooldownRow.Size = UDim2.new(0, 220, 0, 22)
	tackleCooldownRow.Position = UDim2.new(0.5, -110, 1, -100)
	tackleCooldownRow.BackgroundTransparency = 1
	tackleCooldownRow.Parent = gui

	local cdLayout = Instance.new("UIListLayout")
	cdLayout.FillDirection = Enum.FillDirection.Horizontal
	cdLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cdLayout.Padding = UDim.new(0, 8)
	cdLayout.Parent = tackleCooldownRow

	local function makeCooldownPill(name: string): TextLabel
		local pill = Instance.new("TextLabel")
		pill.Name = name
		pill.Size = UDim2.new(0, 98, 0, 20)
		pill.BackgroundColor3 = THEME.Bg
		pill.BackgroundTransparency = 0.12
		pill.BorderSizePixel = 0
		pill.Font = Enum.Font.GothamBold
		pill.Text = ""
		pill.TextColor3 = THEME.CooldownText
		pill.TextSize = 10
		pill.Visible = false
		pill.Parent = tackleCooldownRow
		Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 6)
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(98, 56, 62)
		st.Thickness = 1.2
		st.Parent = pill
		return pill
	end

	local slideCooldownPill = makeCooldownPill("SlideCooldownPill")
	local pokeCooldownPill = makeCooldownPill("PokeCooldownPill")

	local airBadge = Instance.new("TextLabel")
	airBadge.Name = "AirBadge"
	airBadge.Size = UDim2.new(0, 180, 0, 24)
	airBadge.Position = UDim2.new(0.5, -90, 1, -126)
	airBadge.BackgroundColor3 = THEME.Bg
	airBadge.BackgroundTransparency = 0.12
	airBadge.BorderSizePixel = 0
	airBadge.Font = Enum.Font.GothamBlack
	airBadge.Text = ""
	airBadge.TextColor3 = THEME.Volley
	airBadge.TextSize = 11
	airBadge.Visible = false
	airBadge.Parent = gui
	Instance.new("UICorner", airBadge).CornerRadius = UDim.new(0, 8)
	local airStroke = Instance.new("UIStroke")
	airStroke.Color = THEME.Volley
	airStroke.Thickness = 1.5
	airStroke.Parent = airBadge

	-- Collapsible Controls Guide (left side, toggled with H or click)
	local helpContainer = Instance.new("Frame")
	helpContainer.Name = "ControlsGuide"
	helpContainer.Size = UDim2.new(0, 232, 0, 24)
	helpContainer.Position = UDim2.new(0, 14, 0, 16)
	helpContainer.BackgroundColor3 = THEME.Bg
	helpContainer.BackgroundTransparency = 0.20
	helpContainer.BorderSizePixel = 0
	helpContainer.ClipsDescendants = true
	helpContainer.Parent = gui
	Instance.new("UICorner", helpContainer).CornerRadius = UDim.new(0, 10)
	local helpStroke = Instance.new("UIStroke")
	helpStroke.Color = THEME.Stroke
	helpStroke.Thickness = 1.2
	helpStroke.Parent = helpContainer

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Name = "ToggleHeader"
	toggleBtn.Size = UDim2.new(1, 0, 0, 24)
	toggleBtn.BackgroundTransparency = 1
	toggleBtn.Font = Enum.Font.GothamBold
	toggleBtn.Text = "CONTROLS  [H]"
	toggleBtn.TextColor3 = THEME.Muted
	toggleBtn.TextSize = 11
	toggleBtn.Parent = helpContainer

	local listHolder = Instance.new("Frame")
	listHolder.Name = "Rows"
	listHolder.Size = UDim2.new(1, -14, 0, 320)
	listHolder.Position = UDim2.new(0, 7, 0, 26)
	listHolder.BackgroundTransparency = 1
	listHolder.Parent = helpContainer

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 2)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = listHolder

	local rowHeight = 19
	local orderCount = #InputConfig.DisplayOrder
	for idx, actionName in InputConfig.DisplayOrder do
		local binding = InputConfig.getBinding(actionName)
		if binding then
			local row = Instance.new("Frame")
			row.Name = actionName
			row.Size = UDim2.new(1, 0, 0, rowHeight)
			row.BackgroundTransparency = 1
			row.LayoutOrder = idx
			row.Parent = listHolder

			local keyLbl = Instance.new("TextLabel")
			keyLbl.Size = UDim2.new(0.42, 0, 1, 0)
			keyLbl.BackgroundTransparency = 1
			keyLbl.Font = Enum.Font.GothamBold
			keyLbl.Text = binding.DisplayKey
			keyLbl.TextColor3 = THEME.Accent
			keyLbl.TextSize = 10
			keyLbl.TextXAlignment = Enum.TextXAlignment.Left
			keyLbl.TextTruncate = Enum.TextTruncate.AtEnd
			keyLbl.Parent = row

			local descLbl = Instance.new("TextLabel")
			descLbl.Size = UDim2.new(0.58, 0, 1, 0)
			descLbl.Position = UDim2.new(0.42, 0, 0, 0)
			descLbl.BackgroundTransparency = 1
			descLbl.Font = Enum.Font.Gotham
			descLbl.Text = binding.Description
			descLbl.TextColor3 = THEME.Text
			descLbl.TextSize = 10
			descLbl.TextXAlignment = Enum.TextXAlignment.Right
			descLbl.TextTruncate = Enum.TextTruncate.AtEnd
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
	self.PowerBadge = powerBadge
	self.SlideCooldownPill = slideCooldownPill
	self.PokeCooldownPill = pokeCooldownPill
	self.AirBadge = airBadge
	self.AirStroke = airStroke
	self.HelpContainer = helpContainer
	self.ToggleBtn = toggleBtn
	self.ExpandedHeight = 32 + orderCount * (rowHeight + 2)
	self.HelpOpen = false
	self.BannerHideAt = 0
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
		then UDim2.new(0, 232, 0, self.ExpandedHeight)
		else UDim2.new(0, 232, 0, 24)
	self.ToggleBtn.Text = if self.HelpOpen then "HIDE CONTROLS  [H]" else "CONTROLS  [H]"
	self.ToggleBtn.TextColor3 = if self.HelpOpen then THEME.Text else THEME.Muted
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
	self.BannerLabel.Text = text
	self.BannerLabel.TextColor3 = THEME.Goal
	self.BannerFrame.Visible = true
	self.BannerHideAt = os.clock() + 2.4
end

function HUDController:updateCurveMode(mode: string)
	if mode == "Left" then
		self.CurveBadge.Text = "CURVE: LEFT"
		self.CurveBadge.TextColor3 = THEME.Curve
	elseif mode == "Right" then
		self.CurveBadge.Text = "CURVE: RIGHT"
		self.CurveBadge.TextColor3 = THEME.Curve
	else
		self.CurveBadge.Text = "CURVE: OFF"
		self.CurveBadge.TextColor3 = THEME.Muted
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
		self.CurveBadge.BackgroundColor3 = Color3.fromRGB(28, 44, 72)
	else
		self.CurveBadge.BackgroundColor3 = THEME.Panel
	end

	local pRemain = powerCooldownRemain or 0
	if pRemain > 0.05 then
		self.PowerBadge.BackgroundColor3 = THEME.CooldownBg
		self.PowerBadge.TextColor3 = THEME.CooldownText
		self.PowerBadge.Text = string.format("POWER: %ds", math.ceil(pRemain))
	elseif powerActive then
		self.PowerBadge.BackgroundColor3 = Color3.fromRGB(68, 38, 18)
		self.PowerBadge.TextColor3 = THEME.Power
		self.PowerBadge.Text = "POWER SHOT"
	else
		self.PowerBadge.BackgroundColor3 = THEME.Panel
		self.PowerBadge.TextColor3 = THEME.Muted
		self.PowerBadge.Text = "POWER READY"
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
		self.AirBadge.Text = "BICYCLE KICK READY"
		self.AirBadge.TextColor3 = THEME.Bicycle
		self.AirStroke.Color = THEME.Bicycle
		self.AirBadge.Visible = true
	elseif aerialOption == "Volley" then
		self.AirBadge.Text = "VOLLEY READY"
		self.AirBadge.TextColor3 = THEME.Volley
		self.AirStroke.Color = THEME.Volley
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
	if self.BannerFrame.Visible and os.clock() >= self.BannerHideAt then
		self.BannerFrame.Visible = false
	end
end

return HUDController
