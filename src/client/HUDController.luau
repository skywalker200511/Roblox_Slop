--!strict
-- Client 2D HUD, Hovering Vertical Player Meters & Controls Guide:
-- - Crisp, razor-sharp FIFA/Broadcast-style Scoreboard & Time Card
--   (RED [score] - [score] BLUE | 1ST/2ND + smooth 60 FPS accelerated 90-min clock)
-- - Dedicated top-center PRACTICE FIELD • [T] RESET badge + top-right
--   "+ DEFENDER: OFF/ON" toggle button in Practice Mode
-- - Compact top-right "EXIT TO LOBBY" button during active match & practice play
-- - Compact right-side Live Player Rating + Goals & Assists card with live
--   GREEN / RED color wave sweep + floating delta popup whenever rating updates
-- - Hovering vertical world-space Stamina & Shot Power bars floating cleanly beside the player
-- - Streams live shot-charge telemetry to ShotArcSync so teammates see your shot/pass arc in real time
-- - Clean bottom-center pill strip: Curve badge ONLY shown when Left/Right curve is active (no CURVE: OFF),
--   Power Shot status/cooldown pill, Slide Tackle / Poke / Skill Immunity & Cooldown pills,
--   and Volley/Bicycle aerial badge
-- - Collapsible Controls Guide positioned on the LEFT side (top-anchored below Item Shop [B] in Lobby)
-- - Auto-hides match HUD cleanly in the Lobby, during Goal Replays, and during Halftime/Fulltime screens.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local InputConfig = require(ReplicatedStorage.Shared.InputConfig)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)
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
	SkillImmuneBg = Color3.fromRGB(18, 66, 94),
	SkillImmuneText = Color3.fromRGB(142, 246, 255),
	Volley = P.Gold,
	Bicycle = P.Pink,
	Goal = P.Gold,
	WaveUp = Color3.fromRGB(64, 244, 134),
	WaveDown = Color3.fromRGB(255, 72, 92),
	ExitLobbyBg = Color3.fromRGB(224, 64, 114),
	ExitLobbyBgDark = Color3.fromRGB(164, 38, 86),
	ExitLobbyStroke = Color3.fromRGB(255, 186, 212),
}

local RATING_WAVE_DURATION = 0.78
local RATING_DELTA_DURATION = 1.25

type VerticalMeterSet = {
	StamGroup: Frame,
	StamTrack: Frame,
	StamStroke: UIStroke,
	StamFill: Frame,
	StamTag: TextLabel,
	PowerGroup: Frame,
	PowerTrack: Frame,
	PowerStroke: UIStroke,
	PowerFill: Frame,
	PowerTag: TextLabel,
}

local function getRatingColor(rating: number): Color3
	if rating >= 8.5 then
		return P.Gold
	elseif rating >= 7.2 then
		return P.Lime
	elseif rating >= 6.0 then
		return P.Cyan
	elseif rating >= 5.0 then
		return P.Orange
	end
	return P.CoralRed
end

local function evaluateLiveClockText(): (string, boolean)
	local baseSec = Workspace:GetAttribute("MatchClockBaseSeconds")
	local baseTime = Workspace:GetAttribute("MatchClockBaseTime")
	local speed = Workspace:GetAttribute("MatchClockSpeed")
	local maxSec = Workspace:GetAttribute("MatchClockMaxSeconds")

	if typeof(baseSec) == "number" and typeof(baseTime) == "number" and typeof(speed) == "number" then
		local dt = math.max(0, Workspace:GetServerTimeNow() - baseTime)
		local cap = if typeof(maxSec) == "number" then maxSec else 5400
		local cur = math.clamp(baseSec + dt * speed, 0, cap)
		local whole = math.floor(cur)
		local m = math.floor(whole / 60)
		local s = whole % 60
		return string.format("%02d:%02d", m, s), speed > 0.1
	end

	local fallback = Workspace:GetAttribute("MatchClockText")
	if typeof(fallback) == "string" and fallback ~= "" then
		return fallback, false
	end
	return "00:00", false
end

local function buildVerticalMeterPair(parent: Instance): VerticalMeterSet
	local stamGroup = Instance.new("Frame")
	stamGroup.Name = "StaminaBarGroup"
	stamGroup.Size = UDim2.new(0, 18, 0, 108)
	stamGroup.Position = UDim2.new(0, 0, 0, 0)
	stamGroup.BackgroundTransparency = 1
	stamGroup.BorderSizePixel = 0
	stamGroup.Visible = false
	stamGroup.ZIndex = 4
	stamGroup.Parent = parent

	local stamTrack = Instance.new("Frame")
	stamTrack.Name = "StaminaTrack"
	stamTrack.AnchorPoint = Vector2.new(0.5, 0)
	stamTrack.Size = UDim2.new(0, 9, 0, 88)
	stamTrack.Position = UDim2.new(0.5, 0, 0, 14)
	stamTrack.BackgroundColor3 = Color3.fromRGB(14, 12, 30)
	stamTrack.BackgroundTransparency = 0.14
	stamTrack.BorderSizePixel = 0
	stamTrack.ClipsDescendants = true
	stamTrack.ZIndex = 5
	stamTrack.Parent = stamGroup
	UIStyle.addCorner(stamTrack, 5)
	local stamStroke = UIStyle.addBorder(stamTrack, Color3.fromRGB(116, 245, 146), 1.5, 0.15)

	local stamFill = Instance.new("Frame")
	stamFill.Name = "Fill"
	stamFill.AnchorPoint = Vector2.new(0.5, 1)
	stamFill.Size = UDim2.new(1, 0, 1, 0)
	stamFill.Position = UDim2.new(0.5, 0, 1, 0)
	stamFill.BackgroundColor3 = THEME.Stamina
	stamFill.BorderSizePixel = 0
	stamFill.ZIndex = 6
	stamFill.Parent = stamTrack
	UIStyle.addCorner(stamFill, 4)
	UIStyle.addGradient(stamFill, Color3.fromRGB(255, 255, 255), Color3.fromRGB(186, 206, 224), 90)

	for _, frac in { 0.25, 0.5, 0.75 } do
		local tick = Instance.new("Frame")
		tick.Name = "Tick"
		tick.Size = UDim2.new(1, 0, 0, 1)
		tick.Position = UDim2.new(0, 0, frac, 0)
		tick.BackgroundColor3 = P.InkDark
		tick.BackgroundTransparency = 0.45
		tick.BorderSizePixel = 0
		tick.ZIndex = 7
		tick.Parent = stamTrack
	end

	local stamTag = Instance.new("TextLabel")
	stamTag.Name = "Tag"
	stamTag.Size = UDim2.new(1, 0, 0, 13)
	stamTag.Position = UDim2.new(0, 0, 0, 0)
	stamTag.BackgroundTransparency = 1
	stamTag.Font = Enum.Font.GothamBlack
	stamTag.Text = "S"
	stamTag.TextColor3 = THEME.Stamina
	stamTag.TextSize = 10
	stamTag.ZIndex = 7
	stamTag.Parent = stamGroup
	UIStyle.addTextOutline(stamTag, P.InkDark, 1.3)

	local powerGroup = Instance.new("Frame")
	powerGroup.Name = "PowerBarGroup"
	powerGroup.Size = UDim2.new(0, 22, 0, 108)
	powerGroup.Position = UDim2.new(0, 20, 0, 0)
	powerGroup.BackgroundTransparency = 1
	powerGroup.BorderSizePixel = 0
	powerGroup.Visible = false
	powerGroup.ZIndex = 4
	powerGroup.Parent = parent

	local powerTrack = Instance.new("Frame")
	powerTrack.Name = "PowerTrack"
	powerTrack.AnchorPoint = Vector2.new(0.5, 0)
	powerTrack.Size = UDim2.new(0, 12, 0, 88)
	powerTrack.Position = UDim2.new(0.5, 0, 0, 14)
	powerTrack.BackgroundColor3 = Color3.fromRGB(14, 12, 30)
	powerTrack.BackgroundTransparency = 0.10
	powerTrack.BorderSizePixel = 0
	powerTrack.ClipsDescendants = true
	powerTrack.ZIndex = 5
	powerTrack.Parent = powerGroup
	UIStyle.addCorner(powerTrack, 6)
	local powerStroke = UIStyle.addBorder(powerTrack, P.Cyan, 1.8, 0.08)

	local powerFill = Instance.new("Frame")
	powerFill.Name = "Fill"
	powerFill.AnchorPoint = Vector2.new(0.5, 1)
	powerFill.Size = UDim2.new(1, 0, 0, 0)
	powerFill.Position = UDim2.new(0.5, 0, 1, 0)
	powerFill.BackgroundColor3 = THEME.ChargeLow
	powerFill.BorderSizePixel = 0
	powerFill.ZIndex = 6
	powerFill.Parent = powerTrack
	UIStyle.addCorner(powerFill, 5)
	UIStyle.addGradient(powerFill, Color3.fromRGB(255, 255, 255), Color3.fromRGB(198, 206, 228), 90)

	for _, frac in { 0.25, 0.5, 0.75 } do
		local tick = Instance.new("Frame")
		tick.Name = "Tick"
		tick.Size = UDim2.new(1, 0, 0, 1)
		tick.Position = UDim2.new(0, 0, frac, 0)
		tick.BackgroundColor3 = P.InkDark
		tick.BackgroundTransparency = 0.42
		tick.BorderSizePixel = 0
		tick.ZIndex = 7
		tick.Parent = powerTrack
	end

	local powerTag = Instance.new("TextLabel")
	powerTag.Name = "Tag"
	powerTag.Size = UDim2.new(1, 0, 0, 13)
	powerTag.Position = UDim2.new(0, 0, 0, 0)
	powerTag.BackgroundTransparency = 1
	powerTag.Font = Enum.Font.GothamBlack
	powerTag.Text = "P"
	powerTag.TextColor3 = P.Cyan
	powerTag.TextSize = 10
	powerTag.ZIndex = 7
	powerTag.Parent = powerGroup
	UIStyle.addTextOutline(powerTag, P.InkDark, 1.3)

	return {
		StamGroup = stamGroup,
		StamTrack = stamTrack,
		StamStroke = stamStroke,
		StamFill = stamFill,
		StamTag = stamTag,
		PowerGroup = powerGroup,
		PowerTrack = powerTrack,
		PowerStroke = powerStroke,
		PowerFill = powerFill,
		PowerTag = powerTag,
	}
end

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
	-- 1. SHARP, CLEAN BROADCAST SCOREBOARD & ATTACHED FIFA TIME CARD
	-- =========================================================================
	local scoreFrame = Instance.new("Frame")
	scoreFrame.Name = "Scoreboard"
	scoreFrame.AnchorPoint = Vector2.new(0.5, 0)
	scoreFrame.Size = UDim2.new(0, 396, 0, 42)
	scoreFrame.Position = UDim2.new(0.5, 0, 0, 12)
	scoreFrame.BackgroundTransparency = 1
	scoreFrame.BorderSizePixel = 0
	scoreFrame.ZIndex = 4
	scoreFrame.Parent = gui

	local scoreDrop = Instance.new("Frame")
	scoreDrop.Name = "BroadcastShadow"
	scoreDrop.Size = UDim2.new(1, 0, 1, 0)
	scoreDrop.Position = UDim2.new(0, 0, 0, 3)
	scoreDrop.BackgroundColor3 = Color3.fromRGB(4, 6, 12)
	scoreDrop.BackgroundTransparency = 0.55
	scoreDrop.BorderSizePixel = 0
	scoreDrop.ZIndex = 3
	scoreDrop.Parent = scoreFrame
	UIStyle.addCorner(scoreDrop, 4)

	local scoreBug = Instance.new("Frame")
	scoreBug.Name = "ScoreBug"
	scoreBug.Size = UDim2.new(0, 266, 1, 0)
	scoreBug.Position = UDim2.new(0, 0, 0, 0)
	scoreBug.BackgroundColor3 = Color3.fromRGB(13, 16, 24)
	scoreBug.BackgroundTransparency = 0.04
	scoreBug.BorderSizePixel = 0
	scoreBug.ClipsDescendants = true
	scoreBug.ZIndex = 5
	scoreBug.Parent = scoreFrame
	UIStyle.addCorner(scoreBug, 4)
	UIStyle.addGradient(scoreBug, Color3.fromRGB(20, 24, 36), Color3.fromRGB(11, 14, 22), 90)
	UIStyle.addBorder(scoreBug, Color3.fromRGB(68, 78, 102), 1.2, 0.15)

	local redStrip = Instance.new("Frame")
	redStrip.Name = "RedStrip"
	redStrip.Size = UDim2.new(0, 5, 1, 0)
	redStrip.Position = UDim2.new(0, 0, 0, 0)
	redStrip.BackgroundColor3 = Config.Lobby.RedColor
	redStrip.BorderSizePixel = 0
	redStrip.ZIndex = 7
	redStrip.Parent = scoreBug

	local redPlate = Instance.new("Frame")
	redPlate.Name = "RedPlate"
	redPlate.Size = UDim2.new(0, 82, 1, 0)
	redPlate.Position = UDim2.new(0, 5, 0, 0)
	redPlate.BackgroundColor3 = Color3.fromRGB(44, 18, 24)
	redPlate.BackgroundTransparency = 0.25
	redPlate.BorderSizePixel = 0
	redPlate.ZIndex = 6
	redPlate.Parent = scoreBug
	UIStyle.addGradient(redPlate, Color3.fromRGB(64, 22, 30), Color3.fromRGB(24, 14, 22), 0)

	local redBadge = Instance.new("TextLabel")
	redBadge.Name = "RedBadge"
	redBadge.Size = UDim2.new(1, -8, 1, 0)
	redBadge.Position = UDim2.new(0, 8, 0, 0)
	redBadge.BackgroundTransparency = 1
	redBadge.Font = Enum.Font.GothamBlack
	redBadge.Text = "RED"
	redBadge.TextColor3 = Color3.fromRGB(248, 250, 255)
	redBadge.TextSize = 15
	redBadge.TextXAlignment = Enum.TextXAlignment.Left
	redBadge.ZIndex = 7
	redBadge.Parent = redPlate

	local scoreWell = Instance.new("Frame")
	scoreWell.Name = "ScoreWell"
	scoreWell.Size = UDim2.new(0, 92, 1, 0)
	scoreWell.Position = UDim2.new(0, 87, 0, 0)
	scoreWell.BackgroundColor3 = Color3.fromRGB(8, 10, 16)
	scoreWell.BorderSizePixel = 0
	scoreWell.ZIndex = 6
	scoreWell.Parent = scoreBug

	for _, xOff in { 0, 91 } do
		local sep = Instance.new("Frame")
		sep.Size = UDim2.new(0, 1, 1, 0)
		sep.Position = UDim2.new(0, xOff, 0, 0)
		sep.BackgroundColor3 = Color3.fromRGB(54, 64, 86)
		sep.BackgroundTransparency = 0.35
		sep.BorderSizePixel = 0
		sep.ZIndex = 7
		sep.Parent = scoreWell
	end

	local redScoreLbl = Instance.new("TextLabel")
	redScoreLbl.Name = "RedScore"
	redScoreLbl.Size = UDim2.new(0, 38, 1, 0)
	redScoreLbl.Position = UDim2.new(0, 4, 0, 0)
	redScoreLbl.BackgroundTransparency = 1
	redScoreLbl.Font = Enum.Font.GothamBlack
	redScoreLbl.Text = "0"
	redScoreLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	redScoreLbl.TextSize = 24
	redScoreLbl.ZIndex = 7
	redScoreLbl.Parent = scoreWell

	local dashLbl = Instance.new("TextLabel")
	dashLbl.Size = UDim2.new(0, 12, 1, 0)
	dashLbl.Position = UDim2.new(0.5, -6, 0, -1)
	dashLbl.BackgroundTransparency = 1
	dashLbl.Font = Enum.Font.GothamBold
	dashLbl.Text = "–"
	dashLbl.TextColor3 = Color3.fromRGB(116, 128, 156)
	dashLbl.TextSize = 18
	dashLbl.ZIndex = 7
	dashLbl.Parent = scoreWell

	local blueScoreLbl = Instance.new("TextLabel")
	blueScoreLbl.Name = "BlueScore"
	blueScoreLbl.Size = UDim2.new(0, 38, 1, 0)
	blueScoreLbl.Position = UDim2.new(1, -42, 0, 0)
	blueScoreLbl.BackgroundTransparency = 1
	blueScoreLbl.Font = Enum.Font.GothamBlack
	blueScoreLbl.Text = "0"
	blueScoreLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	blueScoreLbl.TextSize = 24
	blueScoreLbl.ZIndex = 7
	blueScoreLbl.Parent = scoreWell

	local bluePlate = Instance.new("Frame")
	bluePlate.Name = "BluePlate"
	bluePlate.Size = UDim2.new(0, 82, 1, 0)
	bluePlate.Position = UDim2.new(0, 179, 0, 0)
	bluePlate.BackgroundColor3 = Color3.fromRGB(16, 28, 52)
	bluePlate.BackgroundTransparency = 0.25
	bluePlate.BorderSizePixel = 0
	bluePlate.ZIndex = 6
	bluePlate.Parent = scoreBug
	UIStyle.addGradient(bluePlate, Color3.fromRGB(20, 26, 42), Color3.fromRGB(22, 48, 92), 0)

	local blueBadge = Instance.new("TextLabel")
	blueBadge.Name = "BlueBadge"
	blueBadge.Size = UDim2.new(1, -8, 1, 0)
	blueBadge.Position = UDim2.new(0, 0, 0, 0)
	blueBadge.BackgroundTransparency = 1
	blueBadge.Font = Enum.Font.GothamBlack
	blueBadge.Text = "BLUE"
	blueBadge.TextColor3 = Color3.fromRGB(248, 250, 255)
	blueBadge.TextSize = 15
	blueBadge.TextXAlignment = Enum.TextXAlignment.Right
	blueBadge.ZIndex = 7
	blueBadge.Parent = bluePlate

	local blueStrip = Instance.new("Frame")
	blueStrip.Name = "BlueStrip"
	blueStrip.Size = UDim2.new(0, 5, 1, 0)
	blueStrip.Position = UDim2.new(1, -5, 0, 0)
	blueStrip.BackgroundColor3 = Config.Lobby.BlueColor
	blueStrip.BorderSizePixel = 0
	blueStrip.ZIndex = 7
	blueStrip.Parent = scoreBug

	local timeCard = Instance.new("Frame")
	timeCard.Name = "TimeCard"
	timeCard.Size = UDim2.new(0, 126, 1, 0)
	timeCard.Position = UDim2.new(0, 270, 0, 0)
	timeCard.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
	timeCard.BackgroundTransparency = 0.04
	timeCard.BorderSizePixel = 0
	timeCard.ClipsDescendants = true
	timeCard.ZIndex = 5
	timeCard.Parent = scoreFrame
	UIStyle.addCorner(timeCard, 4)
	UIStyle.addGradient(timeCard, Color3.fromRGB(24, 30, 44), Color3.fromRGB(13, 16, 26), 90)
	UIStyle.addBorder(timeCard, Color3.fromRGB(68, 78, 102), 1.2, 0.15)

	local timeAccentBar = Instance.new("Frame")
	timeAccentBar.Name = "TimeAccentBar"
	timeAccentBar.Size = UDim2.new(1, 0, 0, 2)
	timeAccentBar.Position = UDim2.new(0, 0, 0, 0)
	timeAccentBar.BackgroundColor3 = Color3.fromRGB(78, 228, 126)
	timeAccentBar.BorderSizePixel = 0
	timeAccentBar.ZIndex = 7
	timeAccentBar.Parent = timeCard

	local liveDot = Instance.new("Frame")
	liveDot.Name = "LiveDot"
	liveDot.AnchorPoint = Vector2.new(0.5, 0.5)
	liveDot.Size = UDim2.new(0, 6, 0, 6)
	liveDot.Position = UDim2.new(0, 12, 0.5, 1)
	liveDot.BackgroundColor3 = Color3.fromRGB(78, 228, 126)
	liveDot.BorderSizePixel = 0
	liveDot.ZIndex = 7
	liveDot.Parent = timeCard
	UIStyle.addCorner(liveDot, 3)

	local halfBadge = Instance.new("TextLabel")
	halfBadge.Name = "HalfBadge"
	halfBadge.Size = UDim2.new(0, 34, 0, 20)
	halfBadge.Position = UDim2.new(0, 20, 0.5, -9)
	halfBadge.BackgroundColor3 = Color3.fromRGB(28, 34, 52)
	halfBadge.BorderSizePixel = 0
	halfBadge.Font = Enum.Font.GothamBlack
	halfBadge.Text = "1ST"
	halfBadge.TextColor3 = Color3.fromRGB(214, 224, 242)
	halfBadge.TextSize = 11
	halfBadge.ZIndex = 7
	halfBadge.Parent = timeCard
	UIStyle.addCorner(halfBadge, 3)

	local timerText = Instance.new("TextLabel")
	timerText.Name = "TimerText"
	timerText.Size = UDim2.new(0, 66, 1, -2)
	timerText.Position = UDim2.new(1, -68, 0, 2)
	timerText.BackgroundTransparency = 1
	timerText.Font = Enum.Font.GothamBlack
	timerText.Text = "00:00"
	timerText.TextColor3 = Color3.fromRGB(252, 254, 255)
	timerText.TextSize = 18
	timerText.TextXAlignment = Enum.TextXAlignment.Center
	timerText.ZIndex = 7
	timerText.Parent = timeCard

	-- 1B. Crisp Practice Field Banner (replaces Scoreboard when in Practice Mode)
	local practiceBanner = Instance.new("Frame")
	practiceBanner.Name = "PracticeBanner"
	practiceBanner.AnchorPoint = Vector2.new(0.5, 0)
	practiceBanner.Size = UDim2.new(0, 336, 0, 38)
	practiceBanner.Position = UDim2.new(0.5, 0, 0, 12)
	practiceBanner.BackgroundColor3 = Color3.fromRGB(14, 24, 24)
	practiceBanner.BackgroundTransparency = 0.05
	practiceBanner.BorderSizePixel = 0
	practiceBanner.Visible = false
	practiceBanner.ZIndex = 5
	practiceBanner.Parent = gui
	UIStyle.addCorner(practiceBanner, 4)
	UIStyle.addGradient(practiceBanner, Color3.fromRGB(20, 42, 38), Color3.fromRGB(12, 22, 22), 90)
	UIStyle.addBorder(practiceBanner, Color3.fromRGB(78, 228, 152), 1.4, 0.10)

	local practiceAccent = Instance.new("Frame")
	practiceAccent.Size = UDim2.new(1, 0, 0, 2)
	practiceAccent.BackgroundColor3 = P.Lime
	practiceAccent.BorderSizePixel = 0
	practiceAccent.ZIndex = 7
	practiceAccent.Parent = practiceBanner

	local practiceText = Instance.new("TextLabel")
	practiceText.Size = UDim2.fromScale(1, 1)
	practiceText.BackgroundTransparency = 1
	practiceText.Font = Enum.Font.GothamBlack
	practiceText.Text = "PRACTICE FIELD  •  PRESS [T] TO RESET"
	practiceText.TextColor3 = Color3.fromRGB(236, 255, 244)
	practiceText.TextSize = 13
	practiceText.ZIndex = 7
	practiceText.Parent = practiceBanner

	-- =========================================================================
	-- 2. TOP-RIGHT PRACTICE DEFENDER TOGGLE + EXIT TO LOBBY BUTTONS
	-- =========================================================================
	local defenderBtn = Instance.new("TextButton")
	defenderBtn.Name = "TogglePracticeDefenderButton"
	defenderBtn.Size = UDim2.new(0, 148, 0, 38)
	defenderBtn.Position = UDim2.new(1, -318, 0, 16)
	defenderBtn.BackgroundColor3 = Color3.fromRGB(34, 28, 66)
	defenderBtn.BorderSizePixel = 0
	defenderBtn.AutoButtonColor = true
	defenderBtn.Font = Enum.Font.GothamBlack
	defenderBtn.Text = "+ DEFENDER: OFF"
	defenderBtn.TextColor3 = Color3.fromRGB(220, 228, 248)
	defenderBtn.TextSize = 12
	defenderBtn.Visible = false
	defenderBtn.ZIndex = 5
	defenderBtn.Parent = gui
	UIStyle.addCorner(defenderBtn, 11)
	local defenderBtnStroke = UIStyle.addBorder(defenderBtn, P.Purple, 2.0)
	UIStyle.addSlopShadow(defenderBtn, 11, 3)
	UIStyle.addTextOutline(defenderBtn, P.InkDark, 1.4)

	defenderBtn.MouseButton1Click:Connect(function()
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local lobbyAction = if remotes then remotes:FindFirstChild("LobbyAction") else nil
		if lobbyAction and lobbyAction:IsA("RemoteEvent") then
			lobbyAction:FireServer("TogglePracticeDefender")
		end
	end)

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
	-- 2B. RIGHT-SIDE LIVE PLAYER RATING + GOALS & ASSISTS CARD + GREEN/RED WAVE
	-- =========================================================================
	local ratingCard = Instance.new("TextButton")
	ratingCard.Name = "LivePlayerRatingCard"
	ratingCard.AnchorPoint = Vector2.new(1, 0)
	ratingCard.Size = UDim2.new(0, 198, 0, 82)
	ratingCard.Position = UDim2.new(1, -16, 0, 66)
	ratingCard.BackgroundColor3 = THEME.Bg
	ratingCard.BackgroundTransparency = 0.06
	ratingCard.BorderSizePixel = 0
	ratingCard.AutoButtonColor = false
	ratingCard.Text = ""
	ratingCard.Visible = false
	ratingCard.ZIndex = 5
	ratingCard.Parent = gui

	UIStyle.addCorner(ratingCard, 13)
	UIStyle.addGradient(ratingCard, Color3.fromRGB(38, 26, 78), Color3.fromRGB(20, 16, 46), 90)
	local ratingCardStroke = UIStyle.addBorder(ratingCard, P.Cyan, 2.0, 0.08)
	UIStyle.addSoftGlow(ratingCard, P.Purple, 13, 4, 0.82)
	UIStyle.addSlopShadow(ratingCard, 13, 3)
	UIStyle.addTopGloss(ratingCard, 13, 3)

	local cardWaveClip = Instance.new("Frame")
	cardWaveClip.Name = "RatingCardWaveClip"
	cardWaveClip.Size = UDim2.fromScale(1, 1)
	cardWaveClip.BackgroundTransparency = 1
	cardWaveClip.BorderSizePixel = 0
	cardWaveClip.ClipsDescendants = true
	cardWaveClip.Active = false
	cardWaveClip.ZIndex = 6
	cardWaveClip.Parent = ratingCard
	UIStyle.addCorner(cardWaveClip, 13)

	local cardWaveFill = Instance.new("Frame")
	cardWaveFill.Name = "CardWaveFill"
	cardWaveFill.Size = UDim2.fromScale(1, 1)
	cardWaveFill.BackgroundColor3 = THEME.WaveUp
	cardWaveFill.BackgroundTransparency = 1
	cardWaveFill.BorderSizePixel = 0
	cardWaveFill.Active = false
	cardWaveFill.ZIndex = 6
	cardWaveFill.Parent = cardWaveClip

	local cardWaveBar = Instance.new("Frame")
	cardWaveBar.Name = "CardWaveSweep"
	cardWaveBar.AnchorPoint = Vector2.new(0.5, 0.5)
	cardWaveBar.Size = UDim2.new(0, 74, 2.0, 0)
	cardWaveBar.Position = UDim2.new(-0.4, 0, 0.5, 0)
	cardWaveBar.Rotation = 18
	cardWaveBar.BackgroundColor3 = THEME.WaveUp
	cardWaveBar.BackgroundTransparency = 1
	cardWaveBar.BorderSizePixel = 0
	cardWaveBar.Active = false
	cardWaveBar.ZIndex = 6
	cardWaveBar.Parent = cardWaveClip
	local cardWaveGrad = Instance.new("UIGradient")
	cardWaveGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 1),
		NumberSequenceKeypoint.new(0.35, 0.25),
		NumberSequenceKeypoint.new(0.5, 0.05),
		NumberSequenceKeypoint.new(0.65, 0.25),
		NumberSequenceKeypoint.new(1.0, 1),
	})
	cardWaveGrad.Parent = cardWaveBar

	local ratingBadge = Instance.new("Frame")
	ratingBadge.Name = "RatingBadge"
	ratingBadge.Size = UDim2.new(0, 66, 0, 50)
	ratingBadge.Position = UDim2.new(0, 9, 0, 8)
	ratingBadge.BackgroundColor3 = Color3.fromRGB(24, 20, 48)
	ratingBadge.BorderSizePixel = 0
	ratingBadge.ClipsDescendants = true
	ratingBadge.Active = false
	ratingBadge.ZIndex = 7
	ratingBadge.Parent = ratingCard
	UIStyle.addCorner(ratingBadge, 10)
	local ratingBadgeStroke = UIStyle.addBorder(ratingBadge, P.Cyan, 1.8, 0.05)

	local badgeWaveFill = Instance.new("Frame")
	badgeWaveFill.Name = "BadgeWaveFill"
	badgeWaveFill.AnchorPoint = Vector2.new(0.5, 1)
	badgeWaveFill.Size = UDim2.fromScale(1, 1)
	badgeWaveFill.Position = UDim2.fromScale(0.5, 1)
	badgeWaveFill.BackgroundColor3 = THEME.WaveUp
	badgeWaveFill.BackgroundTransparency = 1
	badgeWaveFill.BorderSizePixel = 0
	badgeWaveFill.Active = false
	badgeWaveFill.ZIndex = 7
	badgeWaveFill.Parent = ratingBadge
	UIStyle.addCorner(badgeWaveFill, 10)

	local badgeWaveSweep = Instance.new("Frame")
	badgeWaveSweep.Name = "BadgeWaveSweep"
	badgeWaveSweep.AnchorPoint = Vector2.new(0.5, 0.5)
	badgeWaveSweep.Size = UDim2.new(1.8, 0, 0, 26)
	badgeWaveSweep.Position = UDim2.new(0.5, 0, 1.35, 0)
	badgeWaveSweep.Rotation = -12
	badgeWaveSweep.BackgroundColor3 = THEME.WaveUp
	badgeWaveSweep.BackgroundTransparency = 1
	badgeWaveSweep.BorderSizePixel = 0
	badgeWaveSweep.Active = false
	badgeWaveSweep.ZIndex = 8
	badgeWaveSweep.Parent = ratingBadge
	local badgeWaveGrad = Instance.new("UIGradient")
	badgeWaveGrad.Rotation = 90
	badgeWaveGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 1),
		NumberSequenceKeypoint.new(0.45, 0.12),
		NumberSequenceKeypoint.new(0.55, 0.12),
		NumberSequenceKeypoint.new(1.0, 1),
	})
	badgeWaveGrad.Parent = badgeWaveSweep

	local ratingHeader = Instance.new("TextLabel")
	ratingHeader.Size = UDim2.new(1, 0, 0, 14)
	ratingHeader.Position = UDim2.new(0, 0, 0, 4)
	ratingHeader.BackgroundTransparency = 1
	ratingHeader.Font = Enum.Font.GothamBlack
	ratingHeader.Text = "RATING"
	ratingHeader.TextColor3 = THEME.Muted
	ratingHeader.TextSize = 9
	ratingHeader.Active = false
	ratingHeader.ZIndex = 9
	ratingHeader.Parent = ratingBadge

	local ratingValueLbl = Instance.new("TextLabel")
	ratingValueLbl.Name = "RatingValue"
	ratingValueLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	ratingValueLbl.Size = UDim2.new(1, 0, 0, 30)
	ratingValueLbl.Position = UDim2.new(0.5, 0, 0, 32)
	ratingValueLbl.BackgroundTransparency = 1
	ratingValueLbl.Font = Enum.Font.GothamBlack
	ratingValueLbl.Text = "6.0"
	ratingValueLbl.TextColor3 = P.Cyan
	ratingValueLbl.TextSize = 23
	ratingValueLbl.Active = false
	ratingValueLbl.ZIndex = 9
	ratingValueLbl.Parent = ratingBadge
	UIStyle.addTextOutline(ratingValueLbl, P.InkDark, 1.8)

	local ratingValueScale = Instance.new("UIScale")
	ratingValueScale.Scale = 1
	ratingValueScale.Parent = ratingValueLbl

	local ratingDeltaToast = Instance.new("TextLabel")
	ratingDeltaToast.Name = "RatingDeltaToast"
	ratingDeltaToast.AnchorPoint = Vector2.new(1, 0)
	ratingDeltaToast.Size = UDim2.new(0, 198, 0, 22)
	ratingDeltaToast.Position = UDim2.new(1, -16, 0, 152)
	ratingDeltaToast.BackgroundColor3 = Color3.fromRGB(16, 22, 34)
	ratingDeltaToast.BackgroundTransparency = 0.14
	ratingDeltaToast.BorderSizePixel = 0
	ratingDeltaToast.Font = Enum.Font.GothamBlack
	ratingDeltaToast.Text = "+0.2  ON TARGET"
	ratingDeltaToast.TextColor3 = THEME.WaveUp
	ratingDeltaToast.TextSize = 11
	ratingDeltaToast.Visible = false
	ratingDeltaToast.ZIndex = 9
	ratingDeltaToast.Parent = gui
	UIStyle.addCorner(ratingDeltaToast, 7)
	local ratingDeltaStroke = UIStyle.addBorder(ratingDeltaToast, THEME.WaveUp, 1.5, 0.10)
	UIStyle.addTextOutline(ratingDeltaToast, P.InkDark, 1.4)

	local function makeMiniStatBox(name: string, xPos: number, labelTxt: string, accentCol: Color3): TextLabel
		local box = Instance.new("Frame")
		box.Name = name
		box.Size = UDim2.new(0, 53, 0, 50)
		box.Position = UDim2.new(0, xPos, 0, 8)
		box.BackgroundColor3 = Color3.fromRGB(28, 22, 56)
		box.BorderSizePixel = 0
		box.Active = false
		box.ZIndex = 7
		box.Parent = ratingCard
		UIStyle.addCorner(box, 9)
		UIStyle.addBorder(box, accentCol, 1.4, 0.32)

		local topLbl = Instance.new("TextLabel")
		topLbl.Size = UDim2.new(1, 0, 0, 14)
		topLbl.Position = UDim2.new(0, 0, 0, 4)
		topLbl.BackgroundTransparency = 1
		topLbl.Font = Enum.Font.GothamBlack
		topLbl.Text = labelTxt
		topLbl.TextColor3 = accentCol
		topLbl.TextSize = 9
		topLbl.Active = false
		topLbl.ZIndex = 8
		topLbl.Parent = box

		local valLbl = Instance.new("TextLabel")
		valLbl.Name = "Value"
		valLbl.Size = UDim2.new(1, 0, 0, 28)
		valLbl.Position = UDim2.new(0, 0, 0, 18)
		valLbl.BackgroundTransparency = 1
		valLbl.Font = Enum.Font.GothamBlack
		valLbl.Text = "0"
		valLbl.TextColor3 = THEME.Text
		valLbl.TextSize = 20
		valLbl.Active = false
		valLbl.ZIndex = 8
		valLbl.Parent = box
		UIStyle.addTextOutline(valLbl, P.InkDark, 1.6)
		return valLbl
	end

	local goalsValueLbl = makeMiniStatBox("GoalsBox", 81, "GOALS", P.Gold)
	local assistsValueLbl = makeMiniStatBox("AssistsBox", 138, "ASSISTS", P.Cyan)

	local tabHintLbl = Instance.new("TextLabel")
	tabHintLbl.Name = "TabHint"
	tabHintLbl.Size = UDim2.new(1, -16, 0, 16)
	tabHintLbl.Position = UDim2.new(0, 8, 1, -19)
	tabHintLbl.BackgroundTransparency = 1
	tabHintLbl.Font = Enum.Font.GothamBlack
	tabHintLbl.Text = "★ [TAB] FULL MATCH STATS"
	tabHintLbl.TextColor3 = P.Gold
	tabHintLbl.TextSize = 9
	tabHintLbl.Active = false
	tabHintLbl.ZIndex = 8
	tabHintLbl.Parent = ratingCard
	UIStyle.addTextOutline(tabHintLbl, P.InkDark, 1.1)

	ratingCard.MouseButton1Click:Connect(function()
		local curOpen = player:GetAttribute("MatchStatsOpen") == true
		player:SetAttribute("MatchStatsOpen", not curOpen)
	end)

	-- =========================================================================
	-- 3. GOAL CELEBRATION BANNER
	-- =========================================================================
	local bannerFrame = Instance.new("Frame")
	bannerFrame.Name = "Banner"
	bannerFrame.Size = UDim2.new(0, 360, 0, 56)
	bannerFrame.Position = UDim2.new(0.5, -180, 0, 66)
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
	-- 4A. HOVERING VERTICAL STAMINA & SHOT POWER BARS BESIDE PLAYER
	-- =========================================================================
	local worldMetersBillboard = Instance.new("BillboardGui")
	worldMetersBillboard.Name = "PlayerSideMeters"
	worldMetersBillboard.Size = UDim2.new(0, 44, 0, 108)
	worldMetersBillboard.StudsOffset = Vector3.new(2.20, 0.55, 0)
	worldMetersBillboard.AlwaysOnTop = true
	worldMetersBillboard.LightInfluence = 0
	worldMetersBillboard.MaxDistance = 70
	worldMetersBillboard.ResetOnSpawn = false
	worldMetersBillboard.Enabled = false
	worldMetersBillboard.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	worldMetersBillboard.Parent = gui

	local worldMeters = buildVerticalMeterPair(worldMetersBillboard)

	local fpMetersHolder = Instance.new("Frame")
	fpMetersHolder.Name = "FirstPersonSideMeters"
	fpMetersHolder.AnchorPoint = Vector2.new(0, 0.5)
	fpMetersHolder.Size = UDim2.new(0, 44, 0, 108)
	fpMetersHolder.Position = UDim2.new(0.5, 118, 0.52, 0)
	fpMetersHolder.BackgroundTransparency = 1
	fpMetersHolder.BorderSizePixel = 0
	fpMetersHolder.Visible = false
	fpMetersHolder.ZIndex = 6
	fpMetersHolder.Parent = gui

	local fpMeters = buildVerticalMeterPair(fpMetersHolder)

	-- =========================================================================
	-- 4B. CLEAN BOTTOM-CENTER ACTION PILL STRIP
	-- =========================================================================
	local meterCluster = Instance.new("Frame")
	meterCluster.Name = "ActionStatusStrip"
	meterCluster.AnchorPoint = Vector2.new(0.5, 1)
	meterCluster.Size = UDim2.new(0, 340, 0, 28)
	meterCluster.Position = UDim2.new(0.5, 0, 1, -20)
	meterCluster.BackgroundTransparency = 1
	meterCluster.BorderSizePixel = 0
	meterCluster.ZIndex = 5
	meterCluster.Parent = gui

	local stripLayout = Instance.new("UIListLayout")
	stripLayout.FillDirection = Enum.FillDirection.Horizontal
	stripLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	stripLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	stripLayout.Padding = UDim.new(0, 8)
	stripLayout.Parent = meterCluster

	local curveBadge = Instance.new("TextLabel")
	curveBadge.Name = "CurveBadge"
	curveBadge.Size = UDim2.new(0, 106, 0, 24)
	curveBadge.BackgroundColor3 = Color3.fromRGB(24, 58, 104)
	curveBadge.BackgroundTransparency = 0.06
	curveBadge.BorderSizePixel = 0
	curveBadge.Font = Enum.Font.GothamBlack
	curveBadge.Text = "CURVE: LEFT"
	curveBadge.TextColor3 = THEME.Curve
	curveBadge.TextSize = 10
	curveBadge.Visible = false
	curveBadge.ZIndex = 6
	curveBadge.Parent = meterCluster
	UIStyle.addCorner(curveBadge, 8)
	local curveStroke = UIStyle.addBorder(curveBadge, P.Cyan, 1.6, 0.08)
	UIStyle.addTextOutline(curveBadge, P.InkDark, 1.2)

	local powerBadge = Instance.new("TextLabel")
	powerBadge.Name = "PowerBadge"
	powerBadge.Size = UDim2.new(0, 122, 0, 24)
	powerBadge.BackgroundColor3 = Color3.fromRGB(50, 32, 86)
	powerBadge.BackgroundTransparency = 0.06
	powerBadge.BorderSizePixel = 0
	powerBadge.Font = Enum.Font.GothamBlack
	powerBadge.Text = "⚡ POWER READY"
	powerBadge.TextColor3 = P.Gold
	powerBadge.TextSize = 10
	powerBadge.ZIndex = 6
	powerBadge.Parent = meterCluster
	UIStyle.addCorner(powerBadge, 8)
	local powerStroke = UIStyle.addBorder(powerBadge, P.Orange, 1.5, 0.18)
	UIStyle.addTextOutline(powerBadge, P.InkDark, 1.2)

	local tackleCooldownRow = Instance.new("Frame")
	tackleCooldownRow.Name = "TackleCooldownRow"
	tackleCooldownRow.AnchorPoint = Vector2.new(0.5, 1)
	tackleCooldownRow.Size = UDim2.new(0, 380, 0, 24)
	tackleCooldownRow.Position = UDim2.new(0.5, 0, 1, -54)
	tackleCooldownRow.BackgroundTransparency = 1
	tackleCooldownRow.ZIndex = 5
	tackleCooldownRow.Parent = gui

	local cdLayout = Instance.new("UIListLayout")
	cdLayout.FillDirection = Enum.FillDirection.Horizontal
	cdLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cdLayout.Padding = UDim.new(0, 8)
	cdLayout.Parent = tackleCooldownRow

	local function makeCooldownPill(name: string, width: number?): (TextLabel, UIStroke)
		local pill = Instance.new("TextLabel")
		pill.Name = name
		pill.Size = UDim2.new(0, width or 104, 0, 22)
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
		local stroke = UIStyle.addBorder(pill, P.Pink, 1.5, 0.15)
		UIStyle.addTextOutline(pill, P.InkDark, 1.2)
		return pill, stroke
	end

	local slideCooldownPill = makeCooldownPill("SlideCooldownPill", 104)
	local pokeCooldownPill = makeCooldownPill("PokeCooldownPill", 100)
	local skillStatusPill, skillStatusStroke = makeCooldownPill("SkillStatusPill", 136)

	local airBadge = Instance.new("TextLabel")
	airBadge.Name = "AirBadge"
	airBadge.Size = UDim2.new(0, 200, 0, 28)
	airBadge.Position = UDim2.new(0.5, -100, 1, -88)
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
	-- 5. COLLAPSIBLE CONTROLS GUIDE
	-- =========================================================================
	local helpWidth = 264
	local helpContainer = Instance.new("Frame")
	helpContainer.Name = "ControlsGuide"
	helpContainer.AnchorPoint = Vector2.new(0, 0)
	helpContainer.Size = UDim2.new(0, helpWidth, 0, 28)
	helpContainer.Position = UDim2.new(0, 14, 0.52, -14)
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
	listHolder.Size = UDim2.new(1, -14, 0, 380)
	listHolder.Position = UDim2.new(0, 7, 0, 30)
	listHolder.BackgroundTransparency = 1
	listHolder.ZIndex = 5
	listHolder.Parent = helpContainer

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 2)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = listHolder

	local rowHeight = 18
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
			keyLbl.Size = UDim2.new(0.45, 0, 1, 0)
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
			descLbl.Size = UDim2.new(0.55, 0, 1, 0)
			descLbl.Position = UDim2.new(0.45, 0, 0, 0)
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
	self.PracticeBanner = practiceBanner
	self.RedScoreLabel = redScoreLbl
	self.BlueScoreLabel = blueScoreLbl
	self.HalfBadge = halfBadge
	self.TimerText = timerText
	self.TimeAccentBar = timeAccentBar
	self.LiveDot = liveDot
	self.DefenderButton = defenderBtn
	self.DefenderButtonStroke = defenderBtnStroke
	self.LastDefenderEnabled = nil :: boolean?
	self.ExitButton = exitBtn
	self.RatingCard = ratingCard
	self.RatingCardStroke = ratingCardStroke
	self.RatingBadgeStroke = ratingBadgeStroke
	self.RatingValueLabel = ratingValueLbl
	self.RatingValueScale = ratingValueScale
	self.CardWaveFill = cardWaveFill
	self.CardWaveBar = cardWaveBar
	self.BadgeWaveFill = badgeWaveFill
	self.BadgeWaveSweep = badgeWaveSweep
	self.RatingDeltaToast = ratingDeltaToast
	self.RatingDeltaStroke = ratingDeltaStroke
	self.GoalsValueLabel = goalsValueLbl
	self.AssistsValueLabel = assistsValueLbl
	self.BannerFrame = bannerFrame
	self.BannerLabel = bannerLabel
	self.WorldMetersBillboard = worldMetersBillboard
	self.WorldMeters = worldMeters
	self.FirstPersonMetersHolder = fpMetersHolder
	self.FirstPersonMeters = fpMeters
	self.MeterCluster = meterCluster
	self.CurveBadge = curveBadge
	self.CurveStroke = curveStroke
	self.PowerBadge = powerBadge
	self.PowerStroke = powerStroke
	self.SlideCooldownPill = slideCooldownPill
	self.PokeCooldownPill = pokeCooldownPill
	self.SkillStatusPill = skillStatusPill
	self.SkillStatusStroke = skillStatusStroke
	self.AirBadge = airBadge
	self.AirStroke = airStroke
	self.AirGlow = airGlow
	self.HelpContainer = helpContainer
	self.HelpWidth = helpWidth
	self.ToggleBtn = toggleBtn
	self.ExpandedHeight = 36 + orderCount * (rowHeight + 2)
	self.HelpOpen = false
	self.BannerHideAt = 0
	self.BannerShownAt = 0
	self.LastSentCharge = -1
	self.LastDisplayedRating = -1
	self.LastDisplayedGoals = -1
	self.LastDisplayedAssists = -1
	self.LastRatingSeq = -1
	self.BaseRatingColor = P.Cyan
	self.CurveMode = "Off"

	self.RatingWaveStart = 0
	self.RatingWavePositive = true
	self.RatingDeltaStart = 0

	self.StaminaRatio = 1.0
	self.StaminaExhausted = false
	self.StaminaFullSince = os.clock() - 5.0
	self.ChargeRatio = 0.0
	self.PowerShotActive = false

	self.ShotArcRemote = nil :: RemoteEvent?
	self.WasPublishingArc = false
	self.LastArcSendTime = 0

	task.spawn(function()
		local remotesFolder = ReplicatedStorage:WaitForChild("Remotes", 12)
		if remotesFolder then
			local re = remotesFolder:WaitForChild("ShotArcSync", 12)
			if re and re:IsA("RemoteEvent") then
				self.ShotArcRemote = re
			end
		end
	end)

	toggleBtn.MouseButton1Click:Connect(function()
		self:toggleHelp()
	end)

	self:_syncVisibility()
	return self
end

function HUDController:_isPracticeMode(): boolean
	return self.Player ~= nil and self.Player:GetAttribute("PracticeMode") == true
end

function HUDController:_isInLobby(): boolean
	if self:_isPracticeMode() then
		return false
	end
	if self.Player and self.Player:GetAttribute("InLobby") == true then
		return true
	end
	return false
end

function HUDController:_shouldHideMatchHUD(): boolean
	if self:_isInLobby() then
		return true
	end
	if self:_isPracticeMode() then
		return false
	end
	return workspace:GetAttribute("ReplayPlaying") == true or workspace:GetAttribute("MatchFrozen") == true
end

function HUDController:_syncDefenderButtonStyle()
	local enabled = Workspace:GetAttribute("PracticeDefenderEnabled") == true
	if enabled == self.LastDefenderEnabled then
		return
	end
	self.LastDefenderEnabled = enabled
	if enabled then
		self.DefenderButton.Text = "✓ DEFENDER: ON"
		self.DefenderButton.BackgroundColor3 = Color3.fromRGB(28, 132, 82)
		self.DefenderButton.TextColor3 = Color3.fromRGB(246, 255, 248)
		self.DefenderButtonStroke.Color = P.Lime
	else
		self.DefenderButton.Text = "+ DEFENDER: OFF"
		self.DefenderButton.BackgroundColor3 = Color3.fromRGB(34, 28, 66)
		self.DefenderButton.TextColor3 = Color3.fromRGB(220, 228, 248)
		self.DefenderButtonStroke.Color = P.Purple
	end
end

function HUDController:_triggerRatingWave(delta: number, reason: string, now: number)
	local isPos = delta >= 0
	local waveCol = if isPos then THEME.WaveUp else THEME.WaveDown

	self.RatingWaveStart = now
	self.RatingWavePositive = isPos
	self.RatingDeltaStart = now

	self.CardWaveFill.BackgroundColor3 = waveCol
	self.CardWaveBar.BackgroundColor3 = waveCol
	self.BadgeWaveFill.BackgroundColor3 = waveCol
	self.BadgeWaveSweep.BackgroundColor3 = waveCol

	local signStr = if isPos then "+" else ""
	local labelTxt = if reason ~= ""
		then string.format("%s%.1f  %s", signStr, delta, string.upper(reason))
		else string.format("%s%.1f", signStr, delta)

	self.RatingDeltaToast.Text = labelTxt
	self.RatingDeltaToast.TextColor3 = waveCol
	self.RatingDeltaStroke.Color = waveCol
	self.RatingDeltaToast.Visible = true
end

function HUDController:_updateRatingWaveVFX(now: number)
	if not self.RatingCard.Visible then
		self.RatingDeltaToast.Visible = false
		return
	end

	local waveElapsed = now - self.RatingWaveStart
	if self.RatingWaveStart > 0 and waveElapsed <= RATING_WAVE_DURATION then
		local u = math.clamp(waveElapsed / RATING_WAVE_DURATION, 0, 1)
		local ease = 1 - (1 - u) * (1 - u)
		local waveCol = if self.RatingWavePositive then THEME.WaveUp else THEME.WaveDown
		local glowFade = math.sin(u * math.pi)

		self.CardWaveBar.Position = UDim2.new(-0.35 + ease * 1.70, 0, 0.5, 0)
		self.CardWaveBar.BackgroundTransparency = 1 - (0.52 * glowFade)
		self.CardWaveFill.BackgroundTransparency = 1 - (0.20 * glowFade)

		local badgeY = if self.RatingWavePositive
			then (1.35 - ease * 1.70)
			else (-0.35 + ease * 1.70)
		self.BadgeWaveSweep.Position = UDim2.new(0.5, 0, badgeY, 0)
		self.BadgeWaveSweep.BackgroundTransparency = 1 - (0.78 * glowFade)
		self.BadgeWaveFill.BackgroundTransparency = 1 - (0.34 * glowFade)

		local borderTint = self.BaseRatingColor:Lerp(waveCol, glowFade)
		self.RatingBadgeStroke.Color = borderTint
		self.RatingCardStroke.Color = borderTint
		self.RatingValueScale.Scale = 1 + 0.16 * math.sin(math.min(1, u * 1.8) * math.pi)
	elseif self.RatingWaveStart > 0 then
		self.RatingWaveStart = 0
		self.CardWaveBar.BackgroundTransparency = 1
		self.CardWaveFill.BackgroundTransparency = 1
		self.BadgeWaveSweep.BackgroundTransparency = 1
		self.BadgeWaveFill.BackgroundTransparency = 1
		self.RatingBadgeStroke.Color = self.BaseRatingColor
		self.RatingCardStroke.Color = self.BaseRatingColor
		self.RatingValueScale.Scale = 1
	end

	local deltaElapsed = now - self.RatingDeltaStart
	if self.RatingDeltaStart > 0 and deltaElapsed <= RATING_DELTA_DURATION then
		local t = math.clamp(deltaElapsed / RATING_DELTA_DURATION, 0, 1)
		local fade = if t > 0.65 then math.clamp(1 - ((t - 0.65) / 0.35), 0, 1) else 1
		local slideY = 152 + math.round((1 - math.min(1, t * 5)) * 6)
		self.RatingDeltaToast.Visible = true
		self.RatingDeltaToast.Position = UDim2.new(1, -16, 0, slideY)
		self.RatingDeltaToast.TextTransparency = 1 - fade
		self.RatingDeltaToast.BackgroundTransparency = 1 - (0.86 * fade)
		self.RatingDeltaStroke.Transparency = 1 - (0.90 * fade)
	elseif self.RatingDeltaStart > 0 then
		self.RatingDeltaStart = 0
		self.RatingDeltaToast.Visible = false
	end
end

function HUDController:_syncBroadcastClock(now: number)
	if not self.ScoreFrame.Visible then
		return
	end

	local clockStr, isLive = evaluateLiveClockText()
	self.TimerText.Text = clockStr

	local halfLabel = Workspace:GetAttribute("MatchHalfLabel")
	if typeof(halfLabel) == "string" and halfLabel ~= "" then
		self.HalfBadge.Text = halfLabel
	end

	if isLive then
		local accent = Color3.fromRGB(78, 228, 126)
		self.TimeAccentBar.BackgroundColor3 = accent
		self.LiveDot.BackgroundColor3 = accent
		self.LiveDot.BackgroundTransparency = if math.sin(now * 5.0) > -0.25 then 0 else 0.55
		self.HalfBadge.TextColor3 = Color3.fromRGB(224, 234, 248)
	elseif halfLabel == "HT" or halfLabel == "FT" then
		local amber = Color3.fromRGB(244, 186, 56)
		self.TimeAccentBar.BackgroundColor3 = amber
		self.LiveDot.BackgroundColor3 = amber
		self.LiveDot.BackgroundTransparency = 0
		self.HalfBadge.TextColor3 = amber
	else
		local slate = Color3.fromRGB(116, 130, 160)
		self.TimeAccentBar.BackgroundColor3 = slate
		self.LiveDot.BackgroundColor3 = slate
		self.LiveDot.BackgroundTransparency = 0.25
		self.HalfBadge.TextColor3 = Color3.fromRGB(178, 190, 214)
	end
end

function HUDController:_publishTeammateShotArc(
	active: boolean,
	chargeRatio: number,
	curveActive: boolean,
	powerActive: boolean,
	hasBall: boolean,
	now: number
)
	local remote = self.ShotArcRemote
	if not remote then
		local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
		local found = if remotesFolder then remotesFolder:FindFirstChild("ShotArcSync") else nil
		if found and found:IsA("RemoteEvent") then
			remote = found
			self.ShotArcRemote = found
		else
			return
		end
	end

	if not active or self:_isPracticeMode() then
		if self.WasPublishingArc then
			self.WasPublishingArc = false
			remote:FireServer({ active = false })
		end
		return
	end

	if self.WasPublishingArc and (now - self.LastArcSendTime) < 0.05 then
		return
	end

	local char = if self.Player then self.Player.Character else nil
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	local cam = Workspace.CurrentCamera
	if not root or not cam then
		if self.WasPublishingArc then
			self.WasPublishingArc = false
			remote:FireServer({ active = false })
		end
		return
	end

	local aimDir = cam.CFrame.LookVector
	if aimDir.Magnitude < 0.001 then
		aimDir = root.CFrame.LookVector
	else
		aimDir = aimDir.Unit
	end

	local curveSign = 0
	if curveActive then
		if self.CurveMode == "Left" then
			curveSign = -1
		elseif self.CurveMode == "Right" then
			curveSign = 1
		end
	end

	local origin: Vector3
	if hasBall then
		origin = ShotPhysics.computeLaunchOrigin(root.Position, aimDir)
	else
		local ball = Workspace:FindFirstChild("Football") :: BasePart?
		origin = if ball then ball.Position else ShotPhysics.computeLaunchOrigin(root.Position, aimDir)
	end

	local rootVel = root.AssemblyLinearVelocity
	local flatSpeed = Vector3.new(rootVel.X, 0, rootVel.Z).Magnitude

	self.WasPublishingArc = true
	self.LastArcSendTime = now
	remote:FireServer({
		active = true,
		origin = origin,
		aimDir = aimDir,
		charge = chargeRatio,
		curveSign = curveSign,
		isPower = powerActive,
		speed = flatSpeed,
	})
end

function HUDController:_applyVerticalMeterVisuals(set: VerticalMeterSet, showStam: boolean, showPower: boolean, now: number)
	set.StamGroup.Visible = showStam
	if showStam then
		local s = self.StaminaRatio
		local stamCol = if self.StaminaExhausted or s <= 0.15
			then THEME.StaminaExhaust
			elseif s <= 0.40 then THEME.StaminaLow
			else THEME.Stamina

		local fadeAlpha = 1.0
		if s >= 0.995 and not self.StaminaExhausted then
			local fullAge = now - self.StaminaFullSince
			if fullAge > 0.65 then
				fadeAlpha = math.clamp(1 - ((fullAge - 0.65) / 0.35), 0, 1)
			end
		end

		if fadeAlpha <= 0.02 then
			set.StamGroup.Visible = false
		else
			local pulse = if self.StaminaExhausted then (0.5 + 0.5 * math.sin(now * 14)) else 0
			set.StamFill.Size = UDim2.new(1, 0, s, 0)
			set.StamFill.BackgroundColor3 = stamCol
			set.StamFill.BackgroundTransparency = 1 - fadeAlpha
			set.StamTrack.BackgroundTransparency = 1 - (0.86 * fadeAlpha)
			set.StamStroke.Color = stamCol
			set.StamStroke.Transparency = math.clamp(1 - ((0.85 + 0.15 * pulse) * fadeAlpha), 0, 1)
			set.StamTag.TextColor3 = stamCol
			set.StamTag.TextTransparency = 1 - fadeAlpha
		end
	end

	set.PowerGroup.Visible = showPower
	if showPower then
		local c = self.ChargeRatio
		local pCol: Color3
		if self.PowerShotActive then
			local pulse = 0.5 + 0.5 * math.sin(now * 14)
			pCol = P.Orange:Lerp(P.Gold, pulse)
		elseif c < 0.45 then
			pCol = THEME.ChargeLow
		elseif c < 0.78 then
			pCol = THEME.ChargeMid
		else
			pCol = THEME.ChargeHigh
		end

		set.PowerGroup.Position = if set.StamGroup.Visible then UDim2.new(0, 20, 0, 0) else UDim2.new(0, 0, 0, 0)
		set.PowerFill.Size = UDim2.new(1, 0, c, 0)
		set.PowerFill.BackgroundColor3 = pCol
		set.PowerStroke.Color = if self.PowerShotActive then P.Gold else pCol
		set.PowerTag.Text = if self.PowerShotActive then "⚡" else "P"
		set.PowerTag.TextColor3 = if self.PowerShotActive then P.Gold else pCol
	end
end

function HUDController:_syncHoveringMeters(character: Model?, now: number)
	local modalOpen = self.Player ~= nil
		and (self.Player:GetAttribute("LockerRoomOpen") == true or self.Player:GetAttribute("ShowpieceModalOpen") == true)
	local celebActive = (not self:_isPracticeMode()) and (workspace:GetAttribute("GoalCelebrationActive") == true)
	local hideAll = self:_shouldHideMatchHUD() or modalOpen or celebActive

	local root = if character and character.Parent
		then (character:FindFirstChild("HumanoidRootPart") :: BasePart?)
		else nil

	if hideAll or not root then
		self.WorldMetersBillboard.Enabled = false
		self.FirstPersonMetersHolder.Visible = false
		return
	end

	local showStam = (self.StaminaRatio < 0.995)
		or self.StaminaExhausted
		or ((now - self.StaminaFullSince) < 1.05)
	local showPower = self.ChargeRatio > 0.01

	if not showStam and not showPower then
		self.WorldMetersBillboard.Enabled = false
		self.FirstPersonMetersHolder.Visible = false
		return
	end

	local cam = Workspace.CurrentCamera
	local isFirstPerson = false
	if cam then
		local camDist = (cam.CFrame.Position - root.Position).Magnitude
		isFirstPerson = camDist < 3.8
	end

	if isFirstPerson then
		self.WorldMetersBillboard.Enabled = false
		self.FirstPersonMetersHolder.Visible = true
		self:_applyVerticalMeterVisuals(self.FirstPersonMeters, showStam, showPower, now)
	else
		self.FirstPersonMetersHolder.Visible = false
		if self.WorldMetersBillboard.Adornee ~= root then
			self.WorldMetersBillboard.Adornee = root
		end
		self.WorldMetersBillboard.Enabled = true
		self:_applyVerticalMeterVisuals(self.WorldMeters, showStam, showPower, now)
	end
end

function HUDController:_syncLiveRatingCard(now: number)
	if not self.Player then
		return
	end
	local rating = (self.Player:GetAttribute("MatchRating") :: number?) or 6.0
	local goals = (self.Player:GetAttribute("Goals") :: number?) or 0
	local assists = (self.Player:GetAttribute("Assists") :: number?) or 0
	local seq = (self.Player:GetAttribute("RatingEventSeq") :: number?) or 0

	if self.LastRatingSeq == -1 then
		self.LastRatingSeq = seq
	elseif seq == 0 and self.LastRatingSeq > 0 then
		self.LastRatingSeq = 0
	elseif seq > self.LastRatingSeq then
		self.LastRatingSeq = seq
		local delta = (self.Player:GetAttribute("RatingEventDelta") :: number?) or 0
		local reason = (self.Player:GetAttribute("RatingEventReason") :: string?) or ""
		if math.abs(delta) >= 0.01 then
			self:_triggerRatingWave(delta, reason, now)
		end
	end

	if rating ~= self.LastDisplayedRating then
		self.LastDisplayedRating = rating
		local rCol = getRatingColor(rating)
		self.BaseRatingColor = rCol
		self.RatingValueLabel.Text = string.format("%.1f", rating)
		self.RatingValueLabel.TextColor3 = rCol
		if self.RatingWaveStart == 0 then
			self.RatingBadgeStroke.Color = rCol
			self.RatingCardStroke.Color = rCol
		end
	end
	if goals ~= self.LastDisplayedGoals then
		self.LastDisplayedGoals = goals
		self.GoalsValueLabel.Text = tostring(goals)
	end
	if assists ~= self.LastDisplayedAssists then
		self.LastDisplayedAssists = assists
		self.AssistsValueLabel.Text = tostring(assists)
	end
end

function HUDController:_syncVisibility()
	local isPractice = self:_isPracticeMode()
	local inLobby = self:_isInLobby()
	local hideHUD = self:_shouldHideMatchHUD()

	self.ScoreFrame.Visible = (not hideHUD) and (not isPractice)
	self.PracticeBanner.Visible = isPractice and (not hideHUD)
	self.DefenderButton.Visible = isPractice and (not hideHUD)
	self.ExitButton.Visible = not hideHUD
	self.RatingCard.Visible = (not hideHUD) and (not isPractice)
	self.MeterCluster.Visible = not hideHUD

	self.HelpContainer.Position = if inLobby
		then UDim2.new(0, 14, 0.52, -14)
		else UDim2.new(0, 14, 0.36, 0)

	local modalOpen = self.Player ~= nil
		and (self.Player:GetAttribute("LockerRoomOpen") == true or self.Player:GetAttribute("ShowpieceModalOpen") == true)
	self.HelpContainer.Visible = not modalOpen

	if hideHUD then
		self.AirBadge.Visible = false
		self.SlideCooldownPill.Visible = false
		self.PokeCooldownPill.Visible = false
		self.SkillStatusPill.Visible = false
		self.RatingDeltaToast.Visible = false
		self.WorldMetersBillboard.Enabled = false
		self.FirstPersonMetersHolder.Visible = false
		self:_publishTeammateShotArc(false, 0, false, false, false, os.clock())
		if inLobby or workspace:GetAttribute("ReplayPlaying") == true then
			self.BannerFrame.Visible = false
		end
	elseif not isPractice then
		self:_syncLiveRatingCard(os.clock())
	else
		self.RatingDeltaToast.Visible = false
		self:_syncDefenderButtonStyle()
	end
end

function HUDController:toggleHelp()
	self.HelpOpen = not self.HelpOpen
	self.HelpContainer.Size = if self.HelpOpen
		then UDim2.new(0, self.HelpWidth, 0, self.ExpandedHeight)
		else UDim2.new(0, self.HelpWidth, 0, 28)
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
	if self:_isInLobby() or self:_isPracticeMode() then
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
	self.CurveMode = mode
	if mode == "Left" then
		self.CurveBadge.Text = "↺ CURVE: LEFT"
		self.CurveBadge.TextColor3 = THEME.Curve
		self.CurveStroke.Color = P.Cyan
		self.CurveBadge.Visible = true
	elseif mode == "Right" then
		self.CurveBadge.Text = "↻ CURVE: RIGHT"
		self.CurveBadge.TextColor3 = THEME.Curve
		self.CurveStroke.Color = P.Cyan
		self.CurveBadge.Visible = true
	else
		self.CurveBadge.Visible = false
	end
end

function HUDController:updateMeters(
	staminaRatio: number,
	exhausted: boolean,
	chargeRatio: number,
	curveActive: boolean,
	powerActive: boolean,
	aerialOption: string?,
	hasBall: boolean,
	powerCooldownRemain: number?,
	slideCooldownRemain: number?,
	pokeCooldownRemain: number?,
	skillCooldownRemain: number?,
	skillImmuneRemain: number?
)
	local s = math.clamp(staminaRatio, 0, 1)
	local c = math.clamp(chargeRatio, 0, 1)
	local now = os.clock()

	if s < 0.995 or exhausted then
		self.StaminaFullSince = now
	elseif self.StaminaRatio < 0.995 then
		self.StaminaFullSince = now
	end

	self.StaminaRatio = s
	self.StaminaExhausted = exhausted
	self.ChargeRatio = c
	self.PowerShotActive = powerActive

	if self:_shouldHideMatchHUD() then
		self.MeterCluster.Visible = false
		self.AirBadge.Visible = false
		self.SlideCooldownPill.Visible = false
		self.PokeCooldownPill.Visible = false
		self.SkillStatusPill.Visible = false
		self.WorldMetersBillboard.Enabled = false
		self.FirstPersonMetersHolder.Visible = false
		self:_publishTeammateShotArc(false, 0, false, false, false, now)
		return
	end

	local celebActive = (not self:_isPracticeMode()) and (workspace:GetAttribute("GoalCelebrationActive") == true)
	self:_publishTeammateShotArc(c > 0.01 and not celebActive, c, curveActive, powerActive, hasBall == true, now)

	self.MeterCluster.Visible = true
	self.CurveBadge.Visible = curveActive and (self.CurveMode == "Left" or self.CurveMode == "Right")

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
		self.PowerBadge.BackgroundColor3 = Color3.fromRGB(50, 32, 86)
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

	local immRemain = skillImmuneRemain or 0
	local skRemain = skillCooldownRemain or 0
	if immRemain > 0.04 then
		self.SkillStatusPill.Size = UDim2.new(0, 146, 0, 22)
		self.SkillStatusPill.BackgroundColor3 = THEME.SkillImmuneBg
		self.SkillStatusPill.TextColor3 = THEME.SkillImmuneText
		self.SkillStatusStroke.Color = P.Cyan
		self.SkillStatusPill.Text = string.format("✦ IMMUNE %.1fs", immRemain)
		self.SkillStatusPill.Visible = true
	elseif skRemain > 0.05 then
		self.SkillStatusPill.Size = UDim2.new(0, 102, 0, 22)
		self.SkillStatusPill.BackgroundColor3 = THEME.CooldownBg
		self.SkillStatusPill.TextColor3 = THEME.CooldownText
		self.SkillStatusStroke.Color = P.Pink
		self.SkillStatusPill.Text = string.format("SKILL %.1fs", skRemain)
		self.SkillStatusPill.Visible = true
	else
		self.SkillStatusPill.Visible = false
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

function HUDController:updateFrame(_ball: BasePart?, character: Model?)
	self:_syncVisibility()
	local now = os.clock()
	self:_syncBroadcastClock(now)
	self:_updateRatingWaveVFX(now)
	self:_syncHoveringMeters(character or (if self.Player then self.Player.Character else nil), now)

	if self.BannerFrame.Visible then
		if now >= self.BannerHideAt then
			self.BannerFrame.Visible = false
		else
			local t = now - self.BannerShownAt
			self.BannerFrame.Rotation = -1.6 + math.sin(t * 10) * 1.4
		end
	end
	if self.AirBadge.Visible then
		self.AirBadge.Rotation = math.sin(now * 8) * 2.0
	end
end

return HUDController
