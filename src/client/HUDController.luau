--!strict
-- Client 2D HUD & Controls Guide:
-- - Compact top-center Scoreboard ("HOME - AWAY" + match clock) when in match
-- - Compact top-right "EXIT TO LOBBY" button during active match play so
--   players can return to the dressing room lobby anytime
-- - Sleek bottom-center meters (Stamina, Shot Charge, Curve active indicator,
--   Power Shot indicator, and contextual Volley / Bicycle indicator)
-- - Collapsible Controls Guide (toggleable via H or click)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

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

	-- Top-center Scoreboard
	local scoreFrame = Instance.new("Frame")
	scoreFrame.Name = "Scoreboard"
	scoreFrame.Size = UDim2.new(0, 236, 0, 44)
	scoreFrame.Position = UDim2.new(0.5, -118, 0, 12)
	scoreFrame.BackgroundColor3 = THEME.Bg
	scoreFrame.BackgroundTransparency = 0.16
	scoreFrame.BorderSizePixel = 0
	scoreFrame.Parent = gui

	local scoreCorner = Instance.new("UICorner")
	scoreCorner.CornerRadius = UDim.new(0, 12)
	scoreCorner.Parent = scoreFrame

	local scoreStroke = Instance.new("UIStroke")
	scoreStroke.Color = THEME.Stroke
	scoreStroke.Thickness = 1.5
	scoreStroke.Parent = scoreFrame

	local scoreText = Instance.new("TextLabel")
	scoreText.Name = "ScoreText"
	scoreText.Size = UDim2.new(0.62, 0, 1, 0)
	scoreText.Position = UDim2.new(0, 10, 0, 0)
	scoreText.BackgroundTransparency = 1
	scoreText.Font = Enum.Font.GothamBlack
	scoreText.Text = "0  -  0"
	scoreText.TextColor3 = THEME.Text
	scoreText.TextSize = 18
	scoreText.TextXAlignment = Enum.TextXAlignment.Left
	scoreText.Parent = scoreFrame

	local timerText = Instance.new("TextLabel")
	timerText.Name = "TimerText"
	timerText.Size = UDim2.new(0.32, 0, 1, 0)
	timerText.Position = UDim2.new(0.66, 0, 0, 0)
	timerText.BackgroundTransparency = 1
	timerText.Font = Enum.Font.GothamBold
	timerText.Text = "00:00"
	timerText.TextColor3 = THEME.Muted
	timerText.TextSize = 14
	timerText.TextXAlignment = Enum.TextXAlignment.Right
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
	bannerFrame.Size = UDim2.new(0, 310, 0, 46)
	bannerFrame.Position = UDim2.new(0.5, -155, 0, 66)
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
	bannerLabel.TextSize = 17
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
	powerBadge.Size = UDim2.new(0, 94, 0, 16)
	powerBadge.Position = UDim2.new(1, -106, 0, 8)
	powerBadge.BackgroundColor3 = THEME.Panel
	powerBadge.BorderSizePixel = 0
	powerBadge.Font = Enum.Font.GothamBold
	powerBadge.Text = "POWER SHOT"
	powerBadge.TextColor3 = THEME.Muted
	powerBadge.TextSize = 10
	powerBadge.Parent = meterCluster
	Instance.new("UICorner", powerBadge).CornerRadius = UDim.new(0, 5)

	-- Contextual Volley / Bicycle badge just above the bottom meter cluster
	local airBadge = Instance.new("TextLabel")
	airBadge.Name = "AirBadge"
	airBadge.Size = UDim2.new(0, 180, 0, 24)
	airBadge.Position = UDim2.new(0.5, -90, 1, -104)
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

	-- Collapsible Controls Guide (left side, toggled with H or header button)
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
	self.ScoreText = scoreText
	self.TimerText = timerText
	self.ExitButton = exitBtn
	self.BannerFrame = bannerFrame
	self.BannerLabel = bannerLabel
	self.MeterCluster = meterCluster
	self.StamFill = stamFill
	self.ChargeFill = chargeFill
	self.CurveBadge = curveBadge
	self.PowerBadge = powerBadge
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

	self:_syncLobbyVisibility()
	return self
end

function HUDController:_isInLobby(): boolean
	if self.Player and self.Player:GetAttribute("InLobby") == true then
		return true
	end
	return false
end

function HUDController:_syncLobbyVisibility()
	local inLobby = self:_isInLobby()
	self.ScoreFrame.Visible = not inLobby
	self.ExitButton.Visible = not inLobby
	self.MeterCluster.Visible = not inLobby
	if inLobby then
		self.AirBadge.Visible = false
		self.BannerFrame.Visible = false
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

function HUDController:updateScore(home: number, away: number, timerStr: string)
	self.ScoreText.Text = string.format("%d  -  %d", home, away)
	self.TimerText.Text = timerStr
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
	self.BannerHideAt = os.clock() + 2.6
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
	_hasBall: boolean
)
	if self:_isInLobby() then
		self.MeterCluster.Visible = false
		self.AirBadge.Visible = false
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

	if powerActive then
		self.PowerBadge.BackgroundColor3 = Color3.fromRGB(68, 38, 18)
		self.PowerBadge.TextColor3 = THEME.Power
	else
		self.PowerBadge.BackgroundColor3 = THEME.Panel
		self.PowerBadge.TextColor3 = THEME.Muted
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
	self:_syncLobbyVisibility()
	if self.BannerFrame.Visible and os.clock() >= self.BannerHideAt then
		self.BannerFrame.Visible = false
	end
	local _ = UserInputService
end

return HUDController
