--!strict
-- Clean, mellow, non-obstructive Arcade Football HUD:
-- - Minimal center aiming reticle dot
-- - Top Scoreboard (Home 0 - 0 Away + Match Timer)
-- - Center Event Banner (GOAL!, POWER SHOT!, SAVE!, TACKLE HIT!, etc.)
-- - Persistent Curve Direction badge (Curve: Off | Curve: Left | Curve: Right)
-- - Bottom Stamina + Shot / Power Shot meter + Possession / Aerial indicator
-- - Off-screen Ball Locator & dynamically sized toggleable Control Guide from InputConfig

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local InputConfig = require(ReplicatedStorage.Shared.InputConfig)

local HUDController = {}
HUDController.__index = HUDController

local STYLE_COLORS: { [string]: Color3 } = {
	Goal = Color3.fromRGB(242, 198, 48),
	Save = Color3.fromRGB(96, 186, 238),
	Accent = Color3.fromRGB(238, 142, 62),
	Miss = Color3.fromRGB(224, 84, 84),
	Info = Color3.fromRGB(238, 244, 250),
}

local function addCorner(inst: Instance, px: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = inst
end

local function addStroke(inst: Instance, color: Color3, transparency: number, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1.5
	s.Transparency = transparency
	s.Parent = inst
end

function HUDController.new()
	local self = setmetatable({}, HUDController)
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild("ArcadeFootballHUD")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "ArcadeFootballHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui

	local reticle = Instance.new("Frame")
	reticle.Name = "AimReticle"
	reticle.Size = UDim2.new(0, 7, 0, 7)
	reticle.Position = UDim2.new(0.5, -3.5, 0.5, -3.5)
	reticle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	reticle.BackgroundTransparency = 0.15
	reticle.BorderSizePixel = 0
	reticle.Parent = gui
	addCorner(reticle, 4)
	addStroke(reticle, Color3.fromRGB(20, 26, 36), 0.25, 1.2)

	local scoreBar = Instance.new("Frame")
	scoreBar.Name = "Scoreboard"
	scoreBar.Size = UDim2.new(0, 356, 0, 50)
	scoreBar.Position = UDim2.new(0.5, -178, 0, 14)
	scoreBar.BackgroundColor3 = Color3.fromRGB(18, 24, 36)
	scoreBar.BackgroundTransparency = 0.14
	scoreBar.BorderSizePixel = 0
	scoreBar.Parent = gui
	addCorner(scoreBar, 12)
	addStroke(scoreBar, Color3.fromRGB(92, 126, 174), 0.42)

	local scoreLabel = Instance.new("TextLabel")
	scoreLabel.Name = "ScoreText"
	scoreLabel.Size = UDim2.new(0.68, 0, 1, 0)
	scoreLabel.Position = UDim2.new(0.03, 0, 0, 0)
	scoreLabel.BackgroundTransparency = 1
	scoreLabel.Font = Enum.Font.GothamBlack
	scoreLabel.TextSize = 20
	scoreLabel.TextColor3 = Color3.fromRGB(246, 248, 252)
	scoreLabel.Text = "HOME  0  -  0  AWAY"
	scoreLabel.Parent = scoreBar

	local timerBadge = Instance.new("TextLabel")
	timerBadge.Name = "TimerText"
	timerBadge.Size = UDim2.new(0.24, 0, 0.68, 0)
	timerBadge.Position = UDim2.new(0.73, 0, 0.16, 0)
	timerBadge.BackgroundColor3 = Color3.fromRGB(40, 102, 204)
	timerBadge.Font = Enum.Font.GothamBold
	timerBadge.TextSize = 16
	timerBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
	timerBadge.Text = "00:00"
	timerBadge.Parent = scoreBar
	addCorner(timerBadge, 8)

	local banner = Instance.new("TextLabel")
	banner.Name = "FeedbackBanner"
	banner.Size = UDim2.new(0, 360, 0, 52)
	banner.Position = UDim2.new(0.5, -180, 0, 76)
	banner.BackgroundColor3 = Color3.fromRGB(18, 24, 36)
	banner.BackgroundTransparency = 0.20
	banner.Font = Enum.Font.GothamBlack
	banner.TextSize = 26
	banner.TextColor3 = Color3.fromRGB(242, 198, 48)
	banner.Text = ""
	banner.Visible = false
	banner.Parent = gui
	addCorner(banner, 12)
	addStroke(banner, Color3.fromRGB(255, 255, 255), 0.7)

	local bottomPanel = Instance.new("Frame")
	bottomPanel.Name = "BottomMeters"
	bottomPanel.Size = UDim2.new(0, 304, 0, 104)
	bottomPanel.Position = UDim2.new(0.5, -152, 1, -118)
	bottomPanel.BackgroundTransparency = 1
	bottomPanel.Parent = gui

	local curvePill = Instance.new("TextLabel")
	curvePill.Name = "CurveIndicator"
	curvePill.Size = UDim2.new(0, 166, 0, 24)
	curvePill.Position = UDim2.new(0.5, -83, 0, 0)
	curvePill.BackgroundColor3 = Color3.fromRGB(24, 32, 46)
	curvePill.BackgroundTransparency = 0.16
	curvePill.Font = Enum.Font.GothamBold
	curvePill.TextSize = 13
	curvePill.TextColor3 = Color3.fromRGB(214, 224, 236)
	curvePill.Text = "Curve: Off"
	curvePill.Parent = bottomPanel
	addCorner(curvePill, 8)
	addStroke(curvePill, Color3.fromRGB(110, 134, 164), 0.45, 1.2)

	local statusPill = Instance.new("TextLabel")
	statusPill.Name = "StatusPill"
	statusPill.Size = UDim2.new(1, 0, 0, 22)
	statusPill.Position = UDim2.new(0, 0, 0, 29)
	statusPill.BackgroundColor3 = Color3.fromRGB(40, 108, 196)
	statusPill.BackgroundTransparency = 0.18
	statusPill.Font = Enum.Font.GothamBold
	statusPill.TextSize = 11
	statusPill.TextColor3 = Color3.fromRGB(255, 255, 255)
	statusPill.Text = "POSSESSION"
	statusPill.Visible = false
	statusPill.Parent = bottomPanel
	addCorner(statusPill, 8)

	local powerTrack = Instance.new("Frame")
	powerTrack.Name = "PowerTrack"
	powerTrack.Size = UDim2.new(1, 0, 0, 16)
	powerTrack.Position = UDim2.new(0, 0, 0, 56)
	powerTrack.BackgroundColor3 = Color3.fromRGB(18, 24, 36)
	powerTrack.BackgroundTransparency = 0.22
	powerTrack.Visible = false
	powerTrack.Parent = bottomPanel
	addCorner(powerTrack, 7)

	local powerFill = Instance.new("Frame")
	powerFill.Name = "Fill"
	powerFill.Size = UDim2.new(0, 0, 1, 0)
	powerFill.BackgroundColor3 = Color3.fromRGB(242, 198, 56)
	powerFill.BorderSizePixel = 0
	powerFill.Parent = powerTrack
	addCorner(powerFill, 7)

	local powerLabel = Instance.new("TextLabel")
	powerLabel.Size = UDim2.fromScale(1, 1)
	powerLabel.BackgroundTransparency = 1
	powerLabel.Font = Enum.Font.GothamBold
	powerLabel.TextSize = 11
	powerLabel.TextColor3 = Color3.fromRGB(18, 24, 36)
	powerLabel.Text = "SHOT POWER"
	powerLabel.ZIndex = 3
	powerLabel.Parent = powerTrack

	local staminaTrack = Instance.new("Frame")
	staminaTrack.Name = "StaminaTrack"
	staminaTrack.Size = UDim2.new(1, 0, 0, 16)
	staminaTrack.Position = UDim2.new(0, 0, 0, 78)
	staminaTrack.BackgroundColor3 = Color3.fromRGB(18, 24, 36)
	staminaTrack.BackgroundTransparency = 0.22
	staminaTrack.Parent = bottomPanel
	addCorner(staminaTrack, 8)
	addStroke(staminaTrack, Color3.fromRGB(132, 148, 168), 0.45)

	local staminaFill = Instance.new("Frame")
	staminaFill.Name = "Fill"
	staminaFill.Size = UDim2.fromScale(1, 1)
	staminaFill.BackgroundColor3 = Color3.fromRGB(54, 178, 96)
	staminaFill.BorderSizePixel = 0
	staminaFill.Parent = staminaTrack
	addCorner(staminaFill, 8)

	local staminaText = Instance.new("TextLabel")
	staminaText.Size = UDim2.fromScale(1, 1)
	staminaText.BackgroundTransparency = 1
	staminaText.Font = Enum.Font.GothamBold
	staminaText.TextSize = 11
	staminaText.TextColor3 = Color3.fromRGB(255, 255, 255)
	staminaText.Text = "STAMINA"
	staminaText.ZIndex = 3
	staminaText.Parent = staminaTrack

	local ballFinder = Instance.new("TextLabel")
	ballFinder.Name = "BallFinder"
	ballFinder.Size = UDim2.new(0, 148, 0, 28)
	ballFinder.AnchorPoint = Vector2.new(0.5, 0.5)
	ballFinder.BackgroundColor3 = Color3.fromRGB(18, 24, 36)
	ballFinder.BackgroundTransparency = 0.16
	ballFinder.Font = Enum.Font.GothamBold
	ballFinder.TextSize = 12
	ballFinder.TextColor3 = Color3.fromRGB(242, 198, 56)
	ballFinder.Text = "BALL"
	ballFinder.Visible = false
	ballFinder.Parent = gui
	addCorner(ballFinder, 14)
	addStroke(ballFinder, Color3.fromRGB(242, 198, 56), 0.30)

	local rowCount = 0
	for _, actionKey in InputConfig.DisplayOrder do
		if (InputConfig.Bindings :: any)[actionKey] then
			rowCount += 1
		end
	end
	local guideHeight = 38 + rowCount * 22

	local guidePanel = Instance.new("Frame")
	guidePanel.Name = "ControlGuide"
	guidePanel.Size = UDim2.new(0, 272, 0, guideHeight)
	guidePanel.Position = UDim2.new(1, -286, 0, 74)
	guidePanel.BackgroundColor3 = Color3.fromRGB(16, 22, 34)
	guidePanel.BackgroundTransparency = 0.20
	guidePanel.BorderSizePixel = 0
	guidePanel.Parent = gui
	addCorner(guidePanel, 12)
	addStroke(guidePanel, Color3.fromRGB(92, 126, 174), 0.45)

	local guideHeader = Instance.new("TextLabel")
	guideHeader.Size = UDim2.new(1, -16, 0, 24)
	guideHeader.Position = UDim2.new(0, 8, 0, 6)
	guideHeader.BackgroundTransparency = 1
	guideHeader.Font = Enum.Font.GothamBlack
	guideHeader.TextSize = 13
	guideHeader.TextXAlignment = Enum.TextXAlignment.Left
	guideHeader.TextColor3 = Color3.fromRGB(148, 194, 246)
	guideHeader.Text = "CONTROLS  (Press H to Hide)"
	guideHeader.Parent = guidePanel

	local listFrame = Instance.new("Frame")
	listFrame.Size = UDim2.new(1, -16, 1, -36)
	listFrame.Position = UDim2.new(0, 8, 0, 32)
	listFrame.BackgroundTransparency = 1
	listFrame.Parent = guidePanel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 3)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = listFrame

	for orderIdx, actionKey in InputConfig.DisplayOrder do
		local binding = (InputConfig.Bindings :: any)[actionKey]
		if not binding then
			continue
		end

		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 19)
		row.BackgroundTransparency = 1
		row.LayoutOrder = orderIdx
		row.Parent = listFrame

		local keyPill = Instance.new("TextLabel")
		keyPill.Size = UDim2.new(0, 102, 1, 0)
		keyPill.BackgroundColor3 = Color3.fromRGB(34, 46, 66)
		keyPill.Font = Enum.Font.GothamBold
		keyPill.TextSize = 11
		keyPill.TextColor3 = Color3.fromRGB(246, 248, 252)
		keyPill.Text = binding.DisplayKey
		keyPill.Parent = row
		addCorner(keyPill, 5)

		local desc = Instance.new("TextLabel")
		desc.Size = UDim2.new(1, -108, 1, 0)
		desc.Position = UDim2.new(0, 108, 0, 0)
		desc.BackgroundTransparency = 1
		desc.Font = Enum.Font.GothamMedium
		desc.TextSize = 11
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.TextColor3 = Color3.fromRGB(218, 228, 240)
		desc.Text = binding.Description
		desc.Parent = row
	end

	self.Gui = gui
	self.Reticle = reticle
	self.ScoreLabel = scoreLabel
	self.TimerBadge = timerBadge
	self.Banner = banner
	self.BannerHideTime = 0
	self.CurvePill = curvePill
	self.StatusPill = statusPill
	self.PowerTrack = powerTrack
	self.PowerFill = powerFill
	self.PowerLabel = powerLabel
	self.StaminaFill = staminaFill
	self.StaminaText = staminaText
	self.BallFinder = ballFinder
	self.GuidePanel = guidePanel

	return self
end

function HUDController:toggleHelp()
	self.GuidePanel.Visible = not self.GuidePanel.Visible
end

function HUDController:updateCurveMode(mode: string)
	if mode == "Left" then
		self.CurvePill.Text = "Curve: Left  (Q)"
		self.CurvePill.BackgroundColor3 = Color3.fromRGB(34, 114, 198)
		self.CurvePill.TextColor3 = Color3.fromRGB(255, 255, 255)
	elseif mode == "Right" then
		self.CurvePill.Text = "Curve: Right  (E)"
		self.CurvePill.BackgroundColor3 = Color3.fromRGB(34, 114, 198)
		self.CurvePill.TextColor3 = Color3.fromRGB(255, 255, 255)
	else
		self.CurvePill.Text = "Curve: Off"
		self.CurvePill.BackgroundColor3 = Color3.fromRGB(24, 32, 46)
		self.CurvePill.TextColor3 = Color3.fromRGB(204, 214, 228)
	end
end

function HUDController:updateScore(homeScore: number, awayScore: number, timerText: string)
	self.ScoreLabel.Text = string.format("HOME  %d  -  %d  AWAY", homeScore, awayScore)
	self.TimerBadge.Text = timerText
end

function HUDController:showBanner(text: string, style: string?)
	local color = STYLE_COLORS[style or "Info"] or STYLE_COLORS.Info
	self.Banner.Text = text
	self.Banner.TextColor3 = color
	self.Banner.TextSize = if style == "Goal" then 34 else 24
	self.Banner.Visible = true
	self.BannerHideTime = os.clock() + (if style == "Goal" then 2.4 else 1.35)
end

function HUDController:updateMeters(
	staminaRatio: number,
	isExhausted: boolean,
	chargeAlpha: number,
	isCurveActive: boolean,
	isPowerShot: boolean,
	aerialMode: string?,
	hasPossession: boolean
)
	local sRatio = math.clamp(staminaRatio, 0, 1)
	self.StaminaFill.Size = UDim2.fromScale(sRatio, 1)
	if isExhausted then
		self.StaminaFill.BackgroundColor3 = Color3.fromRGB(224, 78, 78)
		self.StaminaText.Text = "RECOVERING..."
	elseif sRatio < 0.3 then
		self.StaminaFill.BackgroundColor3 = Color3.fromRGB(232, 152, 34)
		self.StaminaText.Text = "STAMINA"
	else
		self.StaminaFill.BackgroundColor3 = Color3.fromRGB(54, 178, 96)
		self.StaminaText.Text = "STAMINA"
	end

	if chargeAlpha > 0.01 then
		self.PowerTrack.Visible = true
		self.PowerFill.Size = UDim2.fromScale(math.clamp(chargeAlpha, 0.05, 1), 1)
		if isPowerShot then
			self.PowerFill.BackgroundColor3 = Color3.fromRGB(242, 126, 44)
			self.PowerLabel.Text = "POWER SHOT"
		elseif isCurveActive then
			self.PowerFill.BackgroundColor3 = Color3.fromRGB(86, 186, 240)
			self.PowerLabel.Text = "CURVE SHOT"
		else
			self.PowerFill.BackgroundColor3 = Color3.fromRGB(242, 198, 56)
			self.PowerLabel.Text = "SHOT POWER"
		end
	else
		self.PowerTrack.Visible = false
	end

	if aerialMode == "BicycleKick" then
		self.StatusPill.Visible = true
		self.StatusPill.BackgroundColor3 = Color3.fromRGB(216, 94, 34)
		self.StatusPill.Text = "BICYCLE KICK READY — LMB"
	elseif aerialMode == "Volley" then
		self.StatusPill.Visible = true
		self.StatusPill.BackgroundColor3 = Color3.fromRGB(204, 126, 24)
		self.StatusPill.Text = "VOLLEY READY — LMB"
	elseif hasPossession then
		self.StatusPill.Visible = true
		self.StatusPill.BackgroundColor3 = Color3.fromRGB(40, 108, 196)
		self.StatusPill.Text = "POSSESSION — LMB SHOOT | LMB+RMB POWER"
	else
		self.StatusPill.Visible = false
	end
end

function HUDController:updateFrame(ball: BasePart?, character: Model?)
	if self.Banner.Visible and os.clock() >= self.BannerHideTime then
		self.Banner.Visible = false
	end

	local cam = Workspace.CurrentCamera
	if not cam or not ball then
		self.BallFinder.Visible = false
		return
	end

	local screenPos, onScreen = cam:WorldToViewportPoint(ball.Position)
	local vp = cam.ViewportSize
	local margin = 58
	local outside = (not onScreen)
		or screenPos.X < margin
		or screenPos.X > (vp.X - margin)
		or screenPos.Y < margin
		or screenPos.Y > (vp.Y - margin)

	if outside then
		local dirX = screenPos.X - vp.X * 0.5
		local dirY = screenPos.Y - vp.Y * 0.5
		if not onScreen then
			dirX = -dirX
			dirY = -dirY
		end
		local dir = Vector2.new(dirX, dirY)
		if dir.Magnitude < 0.01 then
			dir = Vector2.new(0, -1)
		else
			dir = dir.Unit
		end

		local px = math.clamp(vp.X * 0.5 + dir.X * (vp.X * 0.44), margin + 35, vp.X - margin - 35)
		local py = math.clamp(vp.Y * 0.5 + dir.Y * (vp.Y * 0.42), margin + 25, vp.Y - margin - 25)

		local dist = 0
		local root = if character then (character:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		if root then
			dist = math.floor((ball.Position - root.Position).Magnitude)
		end

		self.BallFinder.Position = UDim2.fromOffset(px, py)
		self.BallFinder.Text = string.format("BALL (%dm) [T Reset]", dist)
		self.BallFinder.Visible = true
	else
		self.BallFinder.Visible = false
	end
end

return HUDController
