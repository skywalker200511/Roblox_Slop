--!strict
-- Section 5: Minimal Cozy "Animal Crossing" Client HUD & Controls Guide:
-- - Warm cream/ivory rounded pill Scoreboard & live Time Pill (cocoa typography,
--   pastel Coral Red & Sky Blue badges, zero neon clutter)
-- - Cozy rounded Practice Field pill (`PRACTICE FIELD • [T] RESET`) + pastel
--   `+ DEFENDER: OFF / ON` and `EXIT TO LOBBY` pill buttons
-- - Clean minimal Live Rating + Goals & Assists cream card with gentle sage/coral
--   highlight tint and simple rounded pop-up delta toast
-- - Simple rounded Animal Crossing dialogue-style Goal pop-up banner
-- - Clean hovering vertical Stamina & Shot Power pills beside the player
-- - Minimal bottom area: NO cooldown pills (only active Curve pill & Aerial ready)
-- - Cozy cream collapsible Controls Guide `[H]` on the left side.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local InputConfig = require(ReplicatedStorage.Shared.InputConfig)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)
local UIStyle = require(script.Parent.UIStyle)

local HUDController = {}
HUDController.__index = HUDController

local C = UIStyle.Cozy

local THEME = {
	Cream = C.Cream,
	CreamAlt = C.CreamAlt,
	CreamDeep = C.CreamDeep,
	Border = C.Border,
	Cocoa = C.Cocoa,
	CocoaSoft = C.CocoaSoft,
	White = C.White,
	Stamina = C.Sage,
	StaminaLow = C.Peach,
	StaminaExhaust = C.Coral,
	ChargeLow = C.Sky,
	ChargeMid = C.Butter,
	ChargeHigh = C.Coral,
	WaveUp = C.Sage,
	WaveDown = C.Coral,
}

local RATING_WAVE_DURATION = 0.65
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
		return C.ButterDark
	elseif rating >= 7.2 then
		return C.SageDark
	elseif rating >= 6.0 then
		return C.SkyDark
	elseif rating >= 5.0 then
		return C.Peach
	end
	return C.CoralDark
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
	stamGroup.Size = UDim2.new(0, 18, 0, 106)
	stamGroup.Position = UDim2.new(0, 0, 0, 0)
	stamGroup.BackgroundTransparency = 1
	stamGroup.BorderSizePixel = 0
	stamGroup.Visible = false
	stamGroup.ZIndex = 4
	stamGroup.Parent = parent

	local stamTrack = Instance.new("Frame")
	stamTrack.Name = "StaminaTrack"
	stamTrack.AnchorPoint = Vector2.new(0.5, 0)
	stamTrack.Size = UDim2.new(0, 10, 0, 86)
	stamTrack.Position = UDim2.new(0.5, 0, 0, 14)
	stamTrack.BackgroundColor3 = C.Cream
	stamTrack.BackgroundTransparency = 0.08
	stamTrack.BorderSizePixel = 0
	stamTrack.ClipsDescendants = true
	stamTrack.ZIndex = 5
	stamTrack.Parent = stamGroup
	UIStyle.addCorner(stamTrack, 6)
	local stamStroke = UIStyle.addBorder(stamTrack, C.Border, 1.6, 0.08)

	local stamFill = Instance.new("Frame")
	stamFill.Name = "Fill"
	stamFill.AnchorPoint = Vector2.new(0.5, 1)
	stamFill.Size = UDim2.new(1, 0, 1, 0)
	stamFill.Position = UDim2.new(0.5, 0, 1, 0)
	stamFill.BackgroundColor3 = THEME.Stamina
	stamFill.BorderSizePixel = 0
	stamFill.ZIndex = 6
	stamFill.Parent = stamTrack
	UIStyle.addCorner(stamFill, 5)

	local stamTag = Instance.new("TextLabel")
	stamTag.Name = "Tag"
	stamTag.Size = UDim2.new(1, 0, 0, 13)
	stamTag.Position = UDim2.new(0, 0, 0, 0)
	stamTag.BackgroundTransparency = 1
	stamTag.Font = Enum.Font.FredokaOne
	stamTag.Text = "S"
	stamTag.TextColor3 = C.Cream
	stamTag.TextSize = 11
	stamTag.ZIndex = 7
	stamTag.Parent = stamGroup
	UIStyle.addTextOutline(stamTag, C.Cocoa, 1.4, 0.15)

	local powerGroup = Instance.new("Frame")
	powerGroup.Name = "PowerBarGroup"
	powerGroup.Size = UDim2.new(0, 22, 0, 106)
	powerGroup.Position = UDim2.new(0, 20, 0, 0)
	powerGroup.BackgroundTransparency = 1
	powerGroup.BorderSizePixel = 0
	powerGroup.Visible = false
	powerGroup.ZIndex = 4
	powerGroup.Parent = parent

	local powerTrack = Instance.new("Frame")
	powerTrack.Name = "PowerTrack"
	powerTrack.AnchorPoint = Vector2.new(0.5, 0)
	powerTrack.Size = UDim2.new(0, 12, 0, 86)
	powerTrack.Position = UDim2.new(0.5, 0, 0, 14)
	powerTrack.BackgroundColor3 = C.Cream
	powerTrack.BackgroundTransparency = 0.06
	powerTrack.BorderSizePixel = 0
	powerTrack.ClipsDescendants = true
	powerTrack.ZIndex = 5
	powerTrack.Parent = powerGroup
	UIStyle.addCorner(powerTrack, 7)
	local powerStroke = UIStyle.addBorder(powerTrack, C.Border, 1.8, 0.06)

	local powerFill = Instance.new("Frame")
	powerFill.Name = "Fill"
	powerFill.AnchorPoint = Vector2.new(0.5, 1)
	powerFill.Size = UDim2.new(1, 0, 0, 0)
	powerFill.Position = UDim2.new(0.5, 0, 1, 0)
	powerFill.BackgroundColor3 = THEME.ChargeLow
	powerFill.BorderSizePixel = 0
	powerFill.ZIndex = 6
	powerFill.Parent = powerTrack
	UIStyle.addCorner(powerFill, 6)

	local powerTag = Instance.new("TextLabel")
	powerTag.Name = "Tag"
	powerTag.Size = UDim2.new(1, 0, 0, 13)
	powerTag.Position = UDim2.new(0, 0, 0, 0)
	powerTag.BackgroundTransparency = 1
	powerTag.Font = Enum.Font.FredokaOne
	powerTag.Text = "P"
	powerTag.TextColor3 = C.Cream
	powerTag.TextSize = 11
	powerTag.ZIndex = 7
	powerTag.Parent = powerGroup
	UIStyle.addTextOutline(powerTag, C.Cocoa, 1.4, 0.15)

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
	-- 1. MINIMAL COZY SCOREBOARD & ATTACHED TIME PILL
	-- =========================================================================
	local scoreFrame = Instance.new("Frame")
	scoreFrame.Name = "Scoreboard"
	scoreFrame.AnchorPoint = Vector2.new(0.5, 0)
	scoreFrame.Size = UDim2.new(0, 384, 0, 44)
	scoreFrame.Position = UDim2.new(0.5, 0, 0, 14)
	scoreFrame.BackgroundTransparency = 1
	scoreFrame.BorderSizePixel = 0
	scoreFrame.ZIndex = 4
	scoreFrame.Parent = gui

	local scoreBug = Instance.new("Frame")
	scoreBug.Name = "ScoreBug"
	scoreBug.Size = UDim2.new(0, 250, 1, 0)
	scoreBug.Position = UDim2.new(0, 0, 0, 0)
	scoreBug.BackgroundColor3 = C.Cream
	scoreBug.BorderSizePixel = 0
	scoreBug.ZIndex = 5
	scoreBug.Parent = scoreFrame
	UIStyle.addCorner(scoreBug, 22)
	UIStyle.addBorder(scoreBug, C.Border, 2.0, 0.05)
	UIStyle.addCozyShadow(scoreBug, 22, 3, 0.80)

	local redBadge = Instance.new("TextLabel")
	redBadge.Name = "RedBadge"
	redBadge.Size = UDim2.new(0, 62, 0, 28)
	redBadge.Position = UDim2.new(0, 8, 0.5, -14)
	redBadge.BackgroundColor3 = C.Coral
	redBadge.BorderSizePixel = 0
	redBadge.Font = Enum.Font.FredokaOne
	redBadge.Text = "RED"
	redBadge.TextColor3 = C.White
	redBadge.TextSize = 14
	redBadge.ZIndex = 7
	redBadge.Parent = scoreBug
	UIStyle.addCorner(redBadge, 14)

	local redScoreLbl = Instance.new("TextLabel")
	redScoreLbl.Name = "RedScore"
	redScoreLbl.Size = UDim2.new(0, 38, 1, 0)
	redScoreLbl.Position = UDim2.new(0, 74, 0, 0)
	redScoreLbl.BackgroundTransparency = 1
	redScoreLbl.Font = Enum.Font.FredokaOne
	redScoreLbl.Text = "0"
	redScoreLbl.TextColor3 = C.Cocoa
	redScoreLbl.TextSize = 24
	redScoreLbl.ZIndex = 7
	redScoreLbl.Parent = scoreBug

	local dashLbl = Instance.new("TextLabel")
	dashLbl.Size = UDim2.new(0, 18, 1, 0)
	dashLbl.Position = UDim2.new(0.5, -9, 0, -1)
	dashLbl.BackgroundTransparency = 1
	dashLbl.Font = Enum.Font.GothamBold
	dashLbl.Text = "–"
	dashLbl.TextColor3 = C.CocoaSoft
	dashLbl.TextSize = 18
	dashLbl.ZIndex = 7
	dashLbl.Parent = scoreBug

	local blueScoreLbl = Instance.new("TextLabel")
	blueScoreLbl.Name = "BlueScore"
	blueScoreLbl.Size = UDim2.new(0, 38, 1, 0)
	blueScoreLbl.Position = UDim2.new(1, -112, 0, 0)
	blueScoreLbl.BackgroundTransparency = 1
	blueScoreLbl.Font = Enum.Font.FredokaOne
	blueScoreLbl.Text = "0"
	blueScoreLbl.TextColor3 = C.Cocoa
	blueScoreLbl.TextSize = 24
	blueScoreLbl.ZIndex = 7
	blueScoreLbl.Parent = scoreBug

	local blueBadge = Instance.new("TextLabel")
	blueBadge.Name = "BlueBadge"
	blueBadge.Size = UDim2.new(0, 62, 0, 28)
	blueBadge.Position = UDim2.new(1, -70, 0.5, -14)
	blueBadge.BackgroundColor3 = C.Sky
	blueBadge.BorderSizePixel = 0
	blueBadge.Font = Enum.Font.FredokaOne
	blueBadge.Text = "BLUE"
	blueBadge.TextColor3 = C.White
	blueBadge.TextSize = 14
	blueBadge.ZIndex = 7
	blueBadge.Parent = scoreBug
	UIStyle.addCorner(blueBadge, 14)

	local timeCard = Instance.new("Frame")
	timeCard.Name = "TimeCard"
	timeCard.Size = UDim2.new(0, 126, 1, 0)
	timeCard.Position = UDim2.new(0, 258, 0, 0)
	timeCard.BackgroundColor3 = C.Cream
	timeCard.BorderSizePixel = 0
	timeCard.ZIndex = 5
	timeCard.Parent = scoreFrame
	UIStyle.addCorner(timeCard, 22)
	UIStyle.addBorder(timeCard, C.Border, 2.0, 0.05)
	UIStyle.addCozyShadow(timeCard, 22, 3, 0.80)

	local liveDot = Instance.new("Frame")
	liveDot.Name = "LiveDot"
	liveDot.AnchorPoint = Vector2.new(0.5, 0.5)
	liveDot.Size = UDim2.new(0, 7, 0, 7)
	liveDot.Position = UDim2.new(0, 14, 0.5, 0)
	liveDot.BackgroundColor3 = C.Sage
	liveDot.BorderSizePixel = 0
	liveDot.ZIndex = 7
	liveDot.Parent = timeCard
	UIStyle.addCorner(liveDot, 4)

	local halfBadge = Instance.new("TextLabel")
	halfBadge.Name = "HalfBadge"
	halfBadge.Size = UDim2.new(0, 34, 0, 22)
	halfBadge.Position = UDim2.new(0, 22, 0.5, -11)
	halfBadge.BackgroundColor3 = C.CreamAlt
	halfBadge.BorderSizePixel = 0
	halfBadge.Font = Enum.Font.GothamBlack
	halfBadge.Text = "1ST"
	halfBadge.TextColor3 = C.CocoaSoft
	halfBadge.TextSize = 10
	halfBadge.ZIndex = 7
	halfBadge.Parent = timeCard
	UIStyle.addCorner(halfBadge, 11)

	local timerText = Instance.new("TextLabel")
	timerText.Name = "TimerText"
	timerText.Size = UDim2.new(0, 62, 1, 0)
	timerText.Position = UDim2.new(1, -68, 0, 0)
	timerText.BackgroundTransparency = 1
	timerText.Font = Enum.Font.FredokaOne
	timerText.Text = "00:00"
	timerText.TextColor3 = C.Cocoa
	timerText.TextSize = 18
	timerText.TextXAlignment = Enum.TextXAlignment.Center
	timerText.ZIndex = 7
	timerText.Parent = timeCard

	-- 1B. Cozy Practice Field Pill
	local practiceBanner = Instance.new("Frame")
	practiceBanner.Name = "PracticeBanner"
	practiceBanner.AnchorPoint = Vector2.new(0.5, 0)
	practiceBanner.Size = UDim2.new(0, 310, 0, 40)
	practiceBanner.Position = UDim2.new(0.5, 0, 0, 14)
	practiceBanner.BackgroundColor3 = C.Cream
	practiceBanner.BorderSizePixel = 0
	practiceBanner.Visible = false
	practiceBanner.ZIndex = 5
	practiceBanner.Parent = gui
	UIStyle.addCorner(practiceBanner, 20)
	UIStyle.addBorder(practiceBanner, C.Sage, 2.0, 0.15)
	UIStyle.addCozyShadow(practiceBanner, 20, 3, 0.80)

	local practiceDot = Instance.new("Frame")
	practiceDot.Size = UDim2.new(0, 9, 0, 9)
	practiceDot.Position = UDim2.new(0, 16, 0.5, -4)
	practiceDot.BackgroundColor3 = C.Sage
	practiceDot.BorderSizePixel = 0
	practiceDot.ZIndex = 7
	practiceDot.Parent = practiceBanner
	UIStyle.addCorner(practiceDot, 5)

	local practiceText = Instance.new("TextLabel")
	practiceText.Size = UDim2.new(1, -28, 1, 0)
	practiceText.Position = UDim2.new(0, 22, 0, 0)
	practiceText.BackgroundTransparency = 1
	practiceText.Font = Enum.Font.FredokaOne
	practiceText.Text = "Practice Field  •  [T] Reset"
	practiceText.TextColor3 = C.Cocoa
	practiceText.TextSize = 15
	practiceText.ZIndex = 7
	practiceText.Parent = practiceBanner

	-- =========================================================================
	-- 2. TOP-RIGHT PRACTICE DEFENDER & EXIT TO LOBBY PILLS
	-- =========================================================================
	local defenderBtn = Instance.new("TextButton")
	defenderBtn.Name = "TogglePracticeDefenderButton"
	defenderBtn.Size = UDim2.new(0, 146, 0, 38)
	defenderBtn.Position = UDim2.new(1, -314, 0, 16)
	defenderBtn.BackgroundColor3 = C.Cream
	defenderBtn.BorderSizePixel = 0
	defenderBtn.AutoButtonColor = true
	defenderBtn.Font = Enum.Font.FredokaOne
	defenderBtn.Text = "+ Defender: Off"
	defenderBtn.TextColor3 = C.Cocoa
	defenderBtn.TextSize = 14
	defenderBtn.Visible = false
	defenderBtn.ZIndex = 5
	defenderBtn.Parent = gui
	UIStyle.addCorner(defenderBtn, 19)
	local defenderBtnStroke = UIStyle.addBorder(defenderBtn, C.Border, 2.0, 0.05)
	UIStyle.addCozyShadow(defenderBtn, 19, 3, 0.80)

	defenderBtn.MouseButton1Click:Connect(function()
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local lobbyAction = if remotes then remotes:FindFirstChild("LobbyAction") else nil
		if lobbyAction and lobbyAction:IsA("RemoteEvent") then
			lobbyAction:FireServer("TogglePracticeDefender")
		end
	end)

	local exitBtn = Instance.new("TextButton")
	exitBtn.Name = "ExitToLobbyButton"
	exitBtn.Size = UDim2.new(0, 142, 0, 38)
	exitBtn.Position = UDim2.new(1, -158, 0, 16)
	exitBtn.BackgroundColor3 = C.Coral
	exitBtn.BorderSizePixel = 0
	exitBtn.AutoButtonColor = true
	exitBtn.Font = Enum.Font.FredokaOne
	exitBtn.Text = "Exit to Lobby"
	exitBtn.TextColor3 = C.White
	exitBtn.TextSize = 14
	exitBtn.Visible = false
	exitBtn.ZIndex = 5
	exitBtn.Parent = gui
	UIStyle.addCorner(exitBtn, 19)
	UIStyle.addBorder(exitBtn, C.CoralDark, 1.8, 0.25)
	UIStyle.addCozyShadow(exitBtn, 19, 3, 0.80)

	exitBtn.MouseButton1Click:Connect(function()
		if self.OnExitToLobby then
			self.OnExitToLobby()
		end
	end)

	-- =========================================================================
	-- 2B. MINIMAL RIGHT-SIDE LIVE RATING + GOALS & ASSISTS CARD
	-- =========================================================================
	local ratingCard = Instance.new("TextButton")
	ratingCard.Name = "LivePlayerRatingCard"
	ratingCard.AnchorPoint = Vector2.new(1, 0)
	ratingCard.Size = UDim2.new(0, 194, 0, 82)
	ratingCard.Position = UDim2.new(1, -16, 0, 64)
	ratingCard.BackgroundColor3 = C.Cream
	ratingCard.BorderSizePixel = 0
	ratingCard.AutoButtonColor = false
	ratingCard.Text = ""
	ratingCard.Visible = false
	ratingCard.ZIndex = 5
	ratingCard.Parent = gui
	UIStyle.addCorner(ratingCard, 18)
	local ratingCardStroke = UIStyle.addBorder(ratingCard, C.Border, 2.0, 0.05)
	UIStyle.addCozyShadow(ratingCard, 18, 3, 0.80)

	local cardWaveClip = Instance.new("Frame")
	cardWaveClip.Name = "RatingCardWaveClip"
	cardWaveClip.Size = UDim2.fromScale(1, 1)
	cardWaveClip.BackgroundTransparency = 1
	cardWaveClip.BorderSizePixel = 0
	cardWaveClip.ClipsDescendants = true
	cardWaveClip.Active = false
	cardWaveClip.ZIndex = 6
	cardWaveClip.Parent = ratingCard
	UIStyle.addCorner(cardWaveClip, 18)

	local cardWaveFill = Instance.new("Frame")
	cardWaveFill.Name = "CardWaveFill"
	cardWaveFill.Size = UDim2.fromScale(1, 1)
	cardWaveFill.BackgroundColor3 = THEME.WaveUp
	cardWaveFill.BackgroundTransparency = 1
	cardWaveFill.BorderSizePixel = 0
	cardWaveFill.Active = false
	cardWaveFill.ZIndex = 6
	cardWaveFill.Parent = cardWaveClip

	local ratingBadge = Instance.new("Frame")
	ratingBadge.Name = "RatingBadge"
	ratingBadge.Size = UDim2.new(0, 64, 0, 48)
	ratingBadge.Position = UDim2.new(0, 9, 0, 8)
	ratingBadge.BackgroundColor3 = C.CreamAlt
	ratingBadge.BorderSizePixel = 0
	ratingBadge.Active = false
	ratingBadge.ZIndex = 7
	ratingBadge.Parent = ratingCard
	UIStyle.addCorner(ratingBadge, 12)
	local ratingBadgeStroke = UIStyle.addBorder(ratingBadge, C.Sky, 1.6, 0.25)

	local ratingHeader = Instance.new("TextLabel")
	ratingHeader.Size = UDim2.new(1, 0, 0, 14)
	ratingHeader.Position = UDim2.new(0, 0, 0, 4)
	ratingHeader.BackgroundTransparency = 1
	ratingHeader.Font = Enum.Font.GothamBold
	ratingHeader.Text = "RATING"
	ratingHeader.TextColor3 = C.CocoaSoft
	ratingHeader.TextSize = 8
	ratingHeader.Active = false
	ratingHeader.ZIndex = 9
	ratingHeader.Parent = ratingBadge

	local ratingValueLbl = Instance.new("TextLabel")
	ratingValueLbl.Name = "RatingValue"
	ratingValueLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	ratingValueLbl.Size = UDim2.new(1, 0, 0, 28)
	ratingValueLbl.Position = UDim2.new(0.5, 0, 0, 31)
	ratingValueLbl.BackgroundTransparency = 1
	ratingValueLbl.Font = Enum.Font.FredokaOne
	ratingValueLbl.Text = "6.0"
	ratingValueLbl.TextColor3 = C.SkyDark
	ratingValueLbl.TextSize = 22
	ratingValueLbl.Active = false
	ratingValueLbl.ZIndex = 9
	ratingValueLbl.Parent = ratingBadge

	local ratingValueScale = Instance.new("UIScale")
	ratingValueScale.Scale = 1
	ratingValueScale.Parent = ratingValueLbl

	local ratingDeltaToast = Instance.new("TextLabel")
	ratingDeltaToast.Name = "RatingDeltaToast"
	ratingDeltaToast.AnchorPoint = Vector2.new(1, 0)
	ratingDeltaToast.Size = UDim2.new(0, 194, 0, 24)
	ratingDeltaToast.Position = UDim2.new(1, -16, 0, 152)
	ratingDeltaToast.BackgroundColor3 = C.Cream
	ratingDeltaToast.BackgroundTransparency = 0.04
	ratingDeltaToast.BorderSizePixel = 0
	ratingDeltaToast.Font = Enum.Font.GothamBlack
	ratingDeltaToast.Text = "+0.2  ON TARGET"
	ratingDeltaToast.TextColor3 = C.SageDark
	ratingDeltaToast.TextSize = 10
	ratingDeltaToast.Visible = false
	ratingDeltaToast.ZIndex = 9
	ratingDeltaToast.Parent = gui
	UIStyle.addCorner(ratingDeltaToast, 12)
	local ratingDeltaStroke = UIStyle.addBorder(ratingDeltaToast, C.Sage, 1.6, 0.15)

	local function makeMiniStatBox(name: string, xPos: number, labelTxt: string, accentCol: Color3): TextLabel
		local box = Instance.new("Frame")
		box.Name = name
		box.Size = UDim2.new(0, 52, 0, 48)
		box.Position = UDim2.new(0, xPos, 0, 8)
		box.BackgroundColor3 = C.CreamAlt
		box.BorderSizePixel = 0
		box.Active = false
		box.ZIndex = 7
		box.Parent = ratingCard
		UIStyle.addCorner(box, 12)
		UIStyle.addBorder(box, C.BorderSoft, 1.3, 0.15)

		local topLbl = Instance.new("TextLabel")
		topLbl.Size = UDim2.new(1, 0, 0, 14)
		topLbl.Position = UDim2.new(0, 0, 0, 4)
		topLbl.BackgroundTransparency = 1
		topLbl.Font = Enum.Font.GothamBold
		topLbl.Text = labelTxt
		topLbl.TextColor3 = accentCol
		topLbl.TextSize = 8
		topLbl.Active = false
		topLbl.ZIndex = 8
		topLbl.Parent = box

		local valLbl = Instance.new("TextLabel")
		valLbl.Name = "Value"
		valLbl.Size = UDim2.new(1, 0, 0, 26)
		valLbl.Position = UDim2.new(0, 0, 0, 18)
		valLbl.BackgroundTransparency = 1
		valLbl.Font = Enum.Font.FredokaOne
		valLbl.Text = "0"
		valLbl.TextColor3 = C.Cocoa
		valLbl.TextSize = 20
		valLbl.Active = false
		valLbl.ZIndex = 8
		valLbl.Parent = box
		return valLbl
	end

	local goalsValueLbl = makeMiniStatBox("GoalsBox", 79, "GOALS", C.ButterDark)
	local assistsValueLbl = makeMiniStatBox("AssistsBox", 135, "ASSISTS", C.SkyDark)

	local tabHintLbl = Instance.new("TextLabel")
	tabHintLbl.Name = "TabHint"
	tabHintLbl.Size = UDim2.new(1, -16, 0, 16)
	tabHintLbl.Position = UDim2.new(0, 8, 1, -20)
	tabHintLbl.BackgroundTransparency = 1
	tabHintLbl.Font = Enum.Font.GothamBold
	tabHintLbl.Text = "[TAB] Match Stats"
	tabHintLbl.TextColor3 = C.CocoaSoft
	tabHintLbl.TextSize = 10
	tabHintLbl.Active = false
	tabHintLbl.ZIndex = 8
	tabHintLbl.Parent = ratingCard

	ratingCard.MouseButton1Click:Connect(function()
		local curOpen = player:GetAttribute("MatchStatsOpen") == true
		player:SetAttribute("MatchStatsOpen", not curOpen)
	end)

	-- =========================================================================
	-- 3. SIMPLE COZY GOAL POP-UP BANNER (Animal Crossing Dialogue Bubble Style)
	-- =========================================================================
	local bannerFrame = Instance.new("Frame")
	bannerFrame.Name = "Banner"
	bannerFrame.AnchorPoint = Vector2.new(0.5, 0)
	bannerFrame.Size = UDim2.new(0, 290, 0, 52)
	bannerFrame.Position = UDim2.new(0.5, 0, 0, 72)
	bannerFrame.BackgroundColor3 = C.Cream
	bannerFrame.BorderSizePixel = 0
	bannerFrame.Visible = false
	bannerFrame.ZIndex = 8
	bannerFrame.Parent = gui
	UIStyle.addCorner(bannerFrame, 26)
	UIStyle.addBorder(bannerFrame, C.Butter, 2.6, 0.05)
	UIStyle.addCozyShadow(bannerFrame, 26, 4, 0.78)

	local bannerScale = Instance.new("UIScale")
	bannerScale.Scale = 1
	bannerScale.Parent = bannerFrame

	local bannerLabel = Instance.new("TextLabel")
	bannerLabel.Name = "BannerLabel"
	bannerLabel.Size = UDim2.fromScale(1, 1)
	bannerLabel.BackgroundTransparency = 1
	bannerLabel.Font = Enum.Font.FredokaOne
	bannerLabel.Text = "GOAL!"
	bannerLabel.TextColor3 = C.Cocoa
	bannerLabel.TextSize = 24
	bannerLabel.ZIndex = 10
	bannerLabel.Parent = bannerFrame

	-- =========================================================================
	-- 4A. HOVERING VERTICAL STAMINA & SHOT POWER PILLS BESIDE PLAYER
	-- =========================================================================
	local worldMetersBillboard = Instance.new("BillboardGui")
	worldMetersBillboard.Name = "PlayerSideMeters"
	worldMetersBillboard.Size = UDim2.new(0, 44, 0, 106)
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
	fpMetersHolder.Size = UDim2.new(0, 44, 0, 106)
	fpMetersHolder.Position = UDim2.new(0.5, 118, 0.52, 0)
	fpMetersHolder.BackgroundTransparency = 1
	fpMetersHolder.BorderSizePixel = 0
	fpMetersHolder.Visible = false
	fpMetersHolder.ZIndex = 6
	fpMetersHolder.Parent = gui

	local fpMeters = buildVerticalMeterPair(fpMetersHolder)

	-- =========================================================================
	-- 4B. MINIMAL BOTTOM INDICATOR (Curve only when active + Aerial ready)
	-- =========================================================================
	local meterCluster = Instance.new("Frame")
	meterCluster.Name = "ActionStatusStrip"
	meterCluster.AnchorPoint = Vector2.new(0.5, 1)
	meterCluster.Size = UDim2.new(0, 160, 0, 28)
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
	curveBadge.Size = UDim2.new(0, 118, 0, 26)
	curveBadge.BackgroundColor3 = C.Cream
	curveBadge.BorderSizePixel = 0
	curveBadge.Font = Enum.Font.FredokaOne
	curveBadge.Text = "↺ Curve Left"
	curveBadge.TextColor3 = C.SkyDark
	curveBadge.TextSize = 13
	curveBadge.Visible = false
	curveBadge.ZIndex = 6
	curveBadge.Parent = meterCluster
	UIStyle.addCorner(curveBadge, 13)
	local curveStroke = UIStyle.addBorder(curveBadge, C.Sky, 1.8, 0.12)

	local airBadge = Instance.new("TextLabel")
	airBadge.Name = "AirBadge"
	airBadge.AnchorPoint = Vector2.new(0.5, 1)
	airBadge.Size = UDim2.new(0, 168, 0, 28)
	airBadge.Position = UDim2.new(0.5, 0, 1, -54)
	airBadge.BackgroundColor3 = C.ButterSoft
	airBadge.BorderSizePixel = 0
	airBadge.Font = Enum.Font.FredokaOne
	airBadge.Text = ""
	airBadge.TextColor3 = C.Cocoa
	airBadge.TextSize = 13
	airBadge.Visible = false
	airBadge.ZIndex = 7
	airBadge.Parent = gui
	UIStyle.addCorner(airBadge, 14)
	local airStroke = UIStyle.addBorder(airBadge, C.Butter, 1.8, 0.10)
	UIStyle.addCozyShadow(airBadge, 14, 2, 0.82)

	-- =========================================================================
	-- 5. COZY CREAM COLLAPSIBLE CONTROLS GUIDE [H]
	-- =========================================================================
	local helpWidth = 256
	local helpContainer = Instance.new("Frame")
	helpContainer.Name = "ControlsGuide"
	helpContainer.AnchorPoint = Vector2.new(0, 0)
	helpContainer.Size = UDim2.new(0, helpWidth, 0, 32)
	helpContainer.Position = UDim2.new(0, 14, 0.52, -16)
	helpContainer.BackgroundColor3 = C.Cream
	helpContainer.BackgroundTransparency = 0.04
	helpContainer.BorderSizePixel = 0
	helpContainer.ClipsDescendants = true
	helpContainer.ZIndex = 4
	helpContainer.Parent = gui
	UIStyle.addCorner(helpContainer, 16)
	UIStyle.addBorder(helpContainer, C.Border, 1.8, 0.08)
	UIStyle.addCozyShadow(helpContainer, 16, 3, 0.82)

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Name = "ToggleHeader"
	toggleBtn.Size = UDim2.new(1, 0, 0, 32)
	toggleBtn.BackgroundTransparency = 1
	toggleBtn.Font = Enum.Font.FredokaOne
	toggleBtn.Text = "Controls  [H]"
	toggleBtn.TextColor3 = C.Cocoa
	toggleBtn.TextSize = 13
	toggleBtn.ZIndex = 6
	toggleBtn.Parent = helpContainer

	local listHolder = Instance.new("Frame")
	listHolder.Name = "Rows"
	listHolder.Size = UDim2.new(1, -18, 0, 380)
	listHolder.Position = UDim2.new(0, 9, 0, 34)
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
			keyLbl.TextColor3 = if orderCount % 2 == 1 then C.SageDark else C.SkyDark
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
			descLbl.TextColor3 = C.Cocoa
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
	self.RatingDeltaToast = ratingDeltaToast
	self.RatingDeltaStroke = ratingDeltaStroke
	self.GoalsValueLabel = goalsValueLbl
	self.AssistsValueLabel = assistsValueLbl
	self.BannerFrame = bannerFrame
	self.BannerScale = bannerScale
	self.BannerLabel = bannerLabel
	self.WorldMetersBillboard = worldMetersBillboard
	self.WorldMeters = worldMeters
	self.FirstPersonMetersHolder = fpMetersHolder
	self.FirstPersonMeters = fpMeters
	self.MeterCluster = meterCluster
	self.CurveBadge = curveBadge
	self.CurveStroke = curveStroke
	self.AirBadge = airBadge
	self.AirStroke = airStroke
	self.HelpContainer = helpContainer
	self.HelpWidth = helpWidth
	self.ToggleBtn = toggleBtn
	self.ExpandedHeight = 42 + orderCount * (rowHeight + 2)
	self.HelpOpen = false
	self.BannerHideAt = 0
	self.BannerShownAt = 0
	self.LastSentCharge = -1
	self.LastDisplayedRating = -1
	self.LastDisplayedGoals = -1
	self.LastDisplayedAssists = -1
	self.LastRatingSeq = -1
	self.BaseRatingColor = C.SkyDark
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
		self.DefenderButton.Text = "✓ Defender: On"
		self.DefenderButton.BackgroundColor3 = C.Sage
		self.DefenderButton.TextColor3 = C.White
		self.DefenderButtonStroke.Color = C.SageDark
	else
		self.DefenderButton.Text = "+ Defender: Off"
		self.DefenderButton.BackgroundColor3 = C.Cream
		self.DefenderButton.TextColor3 = C.Cocoa
		self.DefenderButtonStroke.Color = C.Border
	end
end

function HUDController:_triggerRatingWave(delta: number, reason: string, now: number)
	local isPos = delta >= 0
	local waveCol = if isPos then C.Sage else C.Coral
	local textCol = if isPos then C.SageDark else C.CoralDark

	self.RatingWaveStart = now
	self.RatingWavePositive = isPos
	self.RatingDeltaStart = now

	self.CardWaveFill.BackgroundColor3 = waveCol

	local signStr = if isPos then "+" else ""
	local labelTxt = if reason ~= ""
		then string.format("%s%.1f  %s", signStr, delta, string.upper(reason))
		else string.format("%s%.1f", signStr, delta)

	self.RatingDeltaToast.Text = labelTxt
	self.RatingDeltaToast.TextColor3 = textCol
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
		local waveCol = if self.RatingWavePositive then C.Sage else C.Coral
		local softFade = math.sin(u * math.pi)

		self.CardWaveFill.BackgroundTransparency = 1 - (0.16 * softFade)
		self.RatingCardStroke.Color = C.Border:Lerp(waveCol, softFade)
		self.RatingBadgeStroke.Color = self.BaseRatingColor:Lerp(waveCol, softFade)
		self.RatingValueScale.Scale = 1 + 0.12 * math.sin(math.min(1, u * 1.6) * math.pi)
	elseif self.RatingWaveStart > 0 then
		self.RatingWaveStart = 0
		self.CardWaveFill.BackgroundTransparency = 1
		self.RatingCardStroke.Color = C.Border
		self.RatingBadgeStroke.Color = self.BaseRatingColor
		self.RatingValueScale.Scale = 1
	end

	local deltaElapsed = now - self.RatingDeltaStart
	if self.RatingDeltaStart > 0 and deltaElapsed <= RATING_DELTA_DURATION then
		local t = math.clamp(deltaElapsed / RATING_DELTA_DURATION, 0, 1)
		local fade = if t > 0.65 then math.clamp(1 - ((t - 0.65) / 0.35), 0, 1) else 1
		local slideY = 152 + math.round((1 - math.min(1, t * 5)) * 5)
		self.RatingDeltaToast.Visible = true
		self.RatingDeltaToast.Position = UDim2.new(1, -16, 0, slideY)
		self.RatingDeltaToast.TextTransparency = 1 - fade
		self.RatingDeltaToast.BackgroundTransparency = 1 - (0.96 * fade)
		self.RatingDeltaStroke.Transparency = 1 - (0.85 * fade)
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
		self.LiveDot.BackgroundColor3 = C.Sage
		self.LiveDot.BackgroundTransparency = if math.sin(now * 4.0) > -0.25 then 0 else 0.50
		self.HalfBadge.TextColor3 = C.SageDark
	elseif halfLabel == "HT" or halfLabel == "FT" then
		self.LiveDot.BackgroundColor3 = C.Butter
		self.LiveDot.BackgroundTransparency = 0
		self.HalfBadge.TextColor3 = C.ButterDark
	else
		self.LiveDot.BackgroundColor3 = C.Border
		self.LiveDot.BackgroundTransparency = 0.2
		self.HalfBadge.TextColor3 = C.CocoaSoft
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
			set.StamFill.Size = UDim2.new(1, 0, s, 0)
			set.StamFill.BackgroundColor3 = stamCol
			set.StamFill.BackgroundTransparency = 1 - fadeAlpha
			set.StamTrack.BackgroundTransparency = 1 - (0.92 * fadeAlpha)
			set.StamStroke.Color = C.Border
			set.StamStroke.Transparency = math.clamp(1 - (0.92 * fadeAlpha), 0, 1)
			set.StamTag.TextTransparency = 1 - fadeAlpha
		end
	end

	set.PowerGroup.Visible = showPower
	if showPower then
		local c = self.ChargeRatio
		local pCol: Color3
		if self.PowerShotActive then
			pCol = C.Coral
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
		set.PowerStroke.Color = if self.PowerShotActive then C.Coral else C.Border
		set.PowerTag.Text = if self.PowerShotActive then "★" else "P"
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
		then UDim2.new(0, 14, 0.52, -16)
		else UDim2.new(0, 14, 0.36, 0)

	local modalOpen = self.Player ~= nil
		and (self.Player:GetAttribute("LockerRoomOpen") == true or self.Player:GetAttribute("ShowpieceModalOpen") == true)
	self.HelpContainer.Visible = not modalOpen

	if hideHUD then
		self.AirBadge.Visible = false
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
		else UDim2.new(0, self.HelpWidth, 0, 32)
	self.ToggleBtn.Text = if self.HelpOpen then "Hide Controls  [H]" else "Controls  [H]"
	self.ToggleBtn.TextColor3 = if self.HelpOpen then C.SageDark else C.Cocoa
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
	self.BannerLabel.Text = text
	self.BannerLabel.TextColor3 = C.Cocoa
	self.BannerFrame.Visible = true
	self.BannerShownAt = os.clock()
	self.BannerHideAt = self.BannerShownAt + 2.4
end

function HUDController:updateCurveMode(mode: string)
	self.CurveMode = mode
	if mode == "Left" then
		self.CurveBadge.Text = "↺ Curve Left"
		self.CurveBadge.TextColor3 = C.SkyDark
		self.CurveStroke.Color = C.Sky
		self.CurveBadge.Visible = true
	elseif mode == "Right" then
		self.CurveBadge.Text = "↻ Curve Right"
		self.CurveBadge.TextColor3 = C.SkyDark
		self.CurveStroke.Color = C.Sky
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
	_powerCooldownRemain: number?,
	_slideCooldownRemain: number?,
	_pokeCooldownRemain: number?,
	_skillCooldownRemain: number?,
	_skillImmuneRemain: number?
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
		self.WorldMetersBillboard.Enabled = false
		self.FirstPersonMetersHolder.Visible = false
		self:_publishTeammateShotArc(false, 0, false, false, false, now)
		return
	end

	local celebActive = (not self:_isPracticeMode()) and (workspace:GetAttribute("GoalCelebrationActive") == true)
	self:_publishTeammateShotArc(c > 0.01 and not celebActive, c, curveActive, powerActive, hasBall == true, now)

	self.MeterCluster.Visible = true
	self.CurveBadge.Visible = curveActive and (self.CurveMode == "Left" or self.CurveMode == "Right")

	if aerialOption == "BicycleKick" then
		self.AirBadge.Text = "Bicycle Kick Ready"
		self.AirBadge.BackgroundColor3 = C.CoralSoft
		self.AirBadge.TextColor3 = C.CoralDark
		self.AirStroke.Color = C.Coral
		self.AirBadge.Visible = true
	elseif aerialOption == "Volley" then
		self.AirBadge.Text = "Volley Ready"
		self.AirBadge.BackgroundColor3 = C.ButterSoft
		self.AirBadge.TextColor3 = C.ButterDark
		self.AirStroke.Color = C.Butter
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
			-- Gentle cozy bounce pop-in (no loud arcade wobble)
			local t = now - self.BannerShownAt
			if t < 0.22 then
				local u = t / 0.22
				self.BannerScale.Scale = 0.86 + 0.14 * math.sin(u * math.pi * 0.65) / math.sin(math.pi * 0.65)
			else
				self.BannerScale.Scale = 1.0
			end
		end
	end
end

return HUDController
