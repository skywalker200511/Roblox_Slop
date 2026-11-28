--!strict
-- Clean, non-obstructive Arcade Football HUD:
-- - Center subtle aiming reticle dot (works identically in 3rd & 1st person)
-- - Top Scoreboard (Home 0 - 0 Away + Match Timer)
-- - Center Event Banner (GOAL!, SAVE!, VOLLEY!, BICYCLE KICK!, MISS, etc.)
-- - Bottom Stamina + Shot Power + Possession / Aerial Strike indicator
-- - Off-screen Ball Locator arrow & toggleable Control Guide from InputConfig

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local InputConfig = require(ReplicatedStorage.Shared.InputConfig)

local HUDController = {}
HUDController.__index = HUDController

local STYLE_COLORS: { [string]: Color3 } = {
	Goal = Color3.fromRGB(250, 204, 21),
	Save = Color3.fromRGB(56, 189, 248),
	Accent = Color3.fromRGB(251, 146, 60),
	Miss = Color3.fromRGB(239, 68, 68),
	Info = Color3.fromRGB(240, 246, 255),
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

	-- 0. Crisp, minimal center aiming reticle (readable on both grass and sky)
	local reticle = Instance.new("Frame")
	reticle.Name = "AimReticle"
	reticle.Size = UDim2.new(0, 8, 0, 8)
	reticle.Position = UDim2.new(0.5, -4, 0.5, -4)
	reticle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	reticle.BorderSizePixel = 0
	reticle.Parent = gui
	addCorner(reticle, 4)
	addStroke(reticle, Color3.fromRGB(15, 23, 42), 0.15, 1.5)

	-- 1. Top Scoreboard
	local scoreBar = Instance.new("Frame")
	scoreBar.Name = "Scoreboard"
	scoreBar.Size = UDim2.new(0, 356, 0, 50)
	scoreBar.Position = UDim2.new(0.5, -178, 0, 14)
	scoreBar.BackgroundColor3 = Color3.fromRGB(16, 24, 38)
	scoreBar.BackgroundTransparency = 0.12
	scoreBar.BorderSizePixel = 0
	scoreBar.Parent = gui
	addCorner(scoreBar, 12)
	addStroke(scoreBar, Color3.fromRGB(100, 145, 210), 0.35)

	local scoreLabel = Instance.new("TextLabel")
	scoreLabel.Name = "ScoreText"
	scoreLabel.Size = UDim2.new(0.68, 0, 1, 0)
	scoreLabel.Position = UDim2.new(0.03, 0, 0, 0)
	scoreLabel.BackgroundTransparency = 1
	scoreLabel.Font = Enum.Font.GothamBlack
	scoreLabel.TextSize = 20
	scoreLabel.TextColor3 = Color3.fromRGB(252, 254, 255)
	scoreLabel.Text = "HOME  0  -  0  AWAY"
	scoreLabel.Parent = scoreBar

	local timerBadge = Instance.new("TextLabel")
	timerBadge.Name = "TimerText"
	timerBadge.Size = UDim2.new(0.24, 0, 0.68, 0)
	timerBadge.Position = UDim2.new(0.73, 0, 0.16, 0)
	timerBadge.BackgroundColor3 = Color3.fromRGB(36, 118, 246)
	timerBadge.Font = Enum.Font.GothamBold
	timerBadge.TextSize = 16
	timerBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
	timerBadge.Text = "00:00"
	timerBadge.Parent = scoreBar
	addCorner(timerBadge, 8)

	-- 2. Event Feedback Banner
	local banner = Instance.new("TextLabel")
	banner.Name = "FeedbackBanner"
	banner.Size = UDim2.new(0, 360, 0, 54)
	banner.Position = UDim2.new(0.5, -180, 0, 76)
	banner.BackgroundColor3 = Color3.fromRGB(16, 24, 38)
	banner.BackgroundTransparency = 0.18
	banner.Font = Enum.Font.GothamBlack
	banner.TextSize = 28
	banner.TextColor3 = Color3.fromRGB(250, 204, 21)
	banner.Text = ""
	banner.Visible = false
	banner.Parent = gui
	addCorner(banner, 12)
	addStroke(banner, Color3.fromRGB(255, 255, 255), 0.65)

	-- 3. Bottom-Center Meters (Possession / Aerial pill + Power + Stamina)
	local bottomPanel = Instance.new("Frame")
	bottomPanel.Name = "BottomMeters"
	bottomPanel.Size = UDim2.new(0, 276, 0, 76)
	bottomPanel.Position = UDim2.new(0.5, -138, 1, -94)
	bottomPanel.BackgroundTransparency = 1
	bottomPanel.Parent = gui

	local statusPill = Instance.new("TextLabel")
	statusPill.Name = "StatusPill"
	statusPill.Size = UDim2.new(1, 0, 0, 22)
	statusPill.Position = UDim2.new(0, 0, 0, 0)
	statusPill.BackgroundColor3 = Color3.fromRGB(14, 165, 233)
	statusPill.BackgroundTransparency = 0.15
	statusPill.Font = Enum.Font.GothamBold
	statusPill.TextSize = 12
	statusPill.TextColor3 = Color3.fromRGB(255, 255, 255)
	statusPill.Text = "BALL CONTROLLED"
	statusPill.Visible = false
	statusPill.Parent = bottomPanel
	addCorner(statusPill, 8)

	local powerTrack = Instance.new("Frame")
	powerTrack.Name = "PowerTrack"
	powerTrack.Size = UDim2.new(1, 0, 0, 15)
	powerTrack.Position = UDim2.new(0, 0, 0, 28)
	powerTrack.BackgroundColor3 = Color3.fromRGB(16, 24, 38)
	powerTrack.BackgroundTransparency = 0.22
	powerTrack.Visible = false
	powerTrack.Parent = bottomPanel
	addCorner(powerTrack, 7)

	local powerFill = Instance.new("Frame")
	powerFill.Name = "Fill"
	powerFill.Size = UDim2.new(0, 0, 1, 0)
	powerFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	powerFill.BorderSizePixel = 0
	powerFill.Parent = powerTrack
	addCorner(powerFill, 7)

	local powerLabel = Instance.new("TextLabel")
	powerLabel.Size = UDim2.fromScale(1, 1)
	powerLabel.BackgroundTransparency = 1
	powerLabel.Font = Enum.Font.GothamBold
	powerLabel.TextSize = 11
	powerLabel.TextColor3 = Color3.fromRGB(16, 24, 38)
	powerLabel.Text = "SHOT POWER"
	powerLabel.ZIndex = 3
	powerLabel.Parent = powerTrack

	local staminaTrack = Instance.new("Frame")
	staminaTrack.Name = "StaminaTrack"
	staminaTrack.Size = UDim2.new(1, 0, 0, 16)
	staminaTrack.Position = UDim2.new(0, 0, 0, 50)
	staminaTrack.BackgroundColor3 = Color3.fromRGB(16, 24, 38)
	staminaTrack.BackgroundTransparency = 0.22
	staminaTrack.Parent = bottomPanel
	addCorner(staminaTrack, 8)
	addStroke(staminaTrack, Color3.fromRGB(148, 163, 184), 0.45)

	local staminaFill = Instance.new("Frame")
	staminaFill.Name = "Fill"
	staminaFill.Size = UDim2.fromScale(1, 1)
	staminaFill.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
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

	-- 4. Off-Screen Ball Finder
	local ballFinder = Instance.new("TextLabel")
	ballFinder.Name = "BallFinder"
	ballFinder.Size = UDim2.new(0, 148, 0, 28)
	ballFinder.AnchorPoint = Vector2.new(0.5, 0.5)
	ballFinder.BackgroundColor3 = Color3.fromRGB(16, 24, 38)
	ballFinder.BackgroundTransparency = 0.16
	ballFinder.Font = Enum.Font.GothamBold
	ballFinder.TextSize = 12
	ballFinder.TextColor3 = Color3.fromRGB(250, 204, 21)
	ballFinder.Text = "BALL"
	ballFinder.Visible = false
	ballFinder.Parent = gui
	addCorner(ballFinder, 14)
	addStroke(ballFinder, Color3.fromRGB(250, 204, 21), 0.25)

	-- 5. Compact Toggleable Control Guide (mirrors InputConfig)
	local guidePanel = Instance.new("Frame")
	guidePanel.Name = "ControlGuide"
	guidePanel.Size = UDim2.new(0, 264, 0, 366)
	guidePanel.Position = UDim2.new(1, -278, 0, 74)
	guidePanel.BackgroundColor3 = Color3.fromRGB(14, 22, 36)
	guidePanel.BackgroundTransparency = 0.20
	guidePanel.BorderSizePixel = 0
	guidePanel.Parent = gui
	addCorner(guidePanel, 12)
	addStroke(guidePanel, Color3.fromRGB(100, 145, 210), 0.42)

	local guideHeader = Instance.new("TextLabel")
	guideHeader.Size = UDim2.new(1, -16, 0, 24)
	guideHeader.Position = UDim2.new(0, 8, 0, 6)
	guideHeader.BackgroundTransparency = 1
	guideHeader.Font = Enum.Font.GothamBlack
	guideHeader.TextSize = 13
	guideHeader.TextXAlignment = Enum.TextXAlignment.Left
	guideHeader.TextColor3 = Color3.fromRGB(147, 197, 253)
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
		keyPill.Size = UDim2.new(0, 100, 1, 0)
		keyPill.BackgroundColor3 = Color3.fromRGB(32, 46, 68)
		keyPill.Font = Enum.Font.GothamBold
		keyPill.TextSize = 11
		keyPill.TextColor3 = Color3.fromRGB(252, 254, 255)
		keyPill.Text = binding.DisplayKey
		keyPill.Parent = row
		addCorner(keyPill, 5)

		local desc = Instance.new("TextLabel")
		desc.Size = UDim2.new(1, -106, 1, 0)
		desc.Position = UDim2.new(0, 106, 0, 0)
		desc.BackgroundTransparency = 1
		desc.Font = Enum.Font.GothamMedium
		desc.TextSize = 11
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.TextColor3 = Color3.fromRGB(220, 230, 242)
		desc.Text = binding.Description
		desc.Parent = row
	end

	self.Gui = gui
	self.Reticle = reticle
	self.ScoreLabel = scoreLabel
	self.TimerBadge = timerBadge
	self.Banner = banner
	self.BannerHideTime = 0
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
	isCurveCharge: boolean,
	aerialMode: string?,
	hasPossession: boolean
)
	local sRatio = math.clamp(staminaRatio, 0, 1)
	self.StaminaFill.Size = UDim2.fromScale(sRatio, 1)
	if isExhausted then
		self.StaminaFill.BackgroundColor3 = Color3.fromRGB(239, 68, 68)
		self.StaminaText.Text = "RECOVERING..."
	elseif sRatio < 0.3 then
		self.StaminaFill.BackgroundColor3 = Color3.fromRGB(245, 158, 11)
		self.StaminaText.Text = "STAMINA"
	else
		self.StaminaFill.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
		self.StaminaText.Text = "STAMINA"
	end

	if chargeAlpha > 0.01 then
		self.PowerTrack.Visible = true
		self.PowerFill.Size = UDim2.fromScale(math.clamp(chargeAlpha, 0.05, 1), 1)
		if isCurveCharge then
			self.PowerFill.BackgroundColor3 = Color3.fromRGB(56, 214, 255)
			self.PowerLabel.Text = "CURVE POWER"
		else
			self.PowerFill.BackgroundColor3 = Color3.fromRGB(250, 204, 21)
			self.PowerLabel.Text = "SHOT POWER"
		end
	else
		self.PowerTrack.Visible = false
	end

	if aerialMode == "BicycleKick" then
		self.StatusPill.Visible = true
		self.StatusPill.BackgroundColor3 = Color3.fromRGB(234, 88, 12)
		self.StatusPill.Text = "BICYCLE KICK READY — LMB"
	elseif aerialMode == "Volley" then
		self.StatusPill.Visible = true
		self.StatusPill.BackgroundColor3 = Color3.fromRGB(217, 119, 6)
		self.StatusPill.Text = "VOLLEY READY — LMB"
	elseif hasPossession then
		self.StatusPill.Visible = true
		self.StatusPill.BackgroundColor3 = Color3.fromRGB(14, 165, 233)
		self.StatusPill.Text = "POSSESSION — AIM & SHOOT (LMB / RMB)"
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
