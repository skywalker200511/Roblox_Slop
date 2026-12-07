--!strict
-- Client 2D HUD, Hovering World-Space Vertical Stamina/Power Bars & Controls Guide:
-- - Broadcast Scoreboard (RED [score] - [score] BLUE | 1ST/2ND clock)
-- - Compact top-right chunky "EXIT TO LOBBY" button during active match play
-- - Compact right-side Live Player Rating + Goals & Assists card (click or press TAB for full FIFA Match Stats)
-- - Sleek vertical Stamina & Shot Power bars hovering beside the player in 3rd-person
--   (with automatic clean fade when full & idle, and automatic side-of-screen fallback in 1st-person)
-- - Clean bottom-center active-only pill strip (NO "CURVE: OFF" clutter — Curve pill only appears
--   when Left/Right curve is toggled on; alongside Power Shot timer, Volley/Bicycle & Tackle cooldown pills)
-- - Collapsible Controls Guide positioned on the LEFT side (top-anchored below Item Shop [B] in the Lobby
--   so expanding downward NEVER touches or hides behind the Shop button; middle-left on Pitch)
-- - Auto-hides match HUD cleanly in the Lobby, during Goal Celebrations, Goal Replays, and Halftime/Fulltime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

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

type VerticalBarPair = {
	Root: Frame,
	StamTrack: Frame,
	StamStroke: UIStroke,
	StamFill: Frame,
	ChargeTrack: Frame,
	ChargeStroke: UIStroke,
	ChargeFill: Frame,
}

local function getRatingColor(rating: number): Color3
	if rating >= 8.5 then
		return P.Gold
	elseif rating >= 7.2 then
		return P.Lime
	elseif rating >= 6.0 then
		return P.Cyan
	end
	return P.Orange
end

-- Builds a sleek side-by-side vertical Stamina + Power Charge bar pair (used for
-- both the 3rd-person hovering BillboardGui beside the player and the 1st-person fallback)
local function buildVerticalBarPair(parent: Instance, name: string, barHeight: number): VerticalBarPair
	local root = Instance.new("Frame")
	root.Name = name
	root.Size = UDim2.new(0, 34, 0, barHeight + 6)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.ZIndex = 6
	root.Parent = parent

	local function makeVerticalTrack(trackName: string, xPos: number, width: number, borderCol: Color3): (Frame, UIStroke, Frame)
		local track = Instance.new("Frame")
		track.Name = trackName
		track.Size = UDim2.new(0, width, 0, barHeight)
		track.Position = UDim2.new(0, xPos, 0, 3)
		track.BackgroundColor3 = Color3.fromRGB(14, 12, 30)
		track.BackgroundTransparency = 0.14
		track.BorderSizePixel = 0
		track.ClipsDescendants = true
		track.ZIndex = 7
		track.Parent = root
		UIStyle.addCorner(track, math.floor(width * 0.5))
		local stroke = UIStyle.addBorder(track, borderCol, 1.5, 0.12)

		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.AnchorPoint = Vector2.new(0.5, 1)
		fill.Position = UDim2.new(0.5, 0, 1, 0)
		fill.Size = UDim2.new(1, 0, 1, 0)
		fill.BackgroundColor3 = borderCol
		fill.BorderSizePixel = 0
		fill.ZIndex = 8
		fill.Parent = track
		UIStyle.addCorner(fill, math.floor(width * 0.5))
		UIStyle.addGradient(fill, Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 206, 224), 0)

		-- Subtle horizontal calibration notches at 25%, 50%, 75%
		for _, frac in { 0.25, 0.50, 0.75 } do
			local tick = Instance.new("Frame")
			tick.Name = "Tick_" .. tostring(math.floor(frac * 100))
			tick.AnchorPoint = Vector2.new(0.5, 0.5)
			tick.Position = UDim2.fromScale(0.5, 1 - frac)
			tick.Size = UDim2.new(1, -2, 0, 1)
			tick.BackgroundColor3 = Color3.fromRGB(10, 8, 22)
			tick.BackgroundTransparency = 0.45
			tick.BorderSizePixel = 0
			tick.ZIndex = 9
			tick.Parent = track
		end

		return track, stroke, fill
	end

	local stamTrack, stamStroke, stamFill = makeVerticalTrack("StaminaTrack", 2, 11, THEME.Stamina)
	local chargeTrack, chargeStroke, chargeFill = makeVerticalTrack("PowerTrack", 18, 13, THEME.ChargeLow)
	chargeFill.Size = UDim2.new(1, 0, 0, 0)
	chargeTrack.Visible = false

	return {
		Root = root,
		StamTrack = stamTrack,
		StamStroke = stamStroke,
		StamFill = stamFill,
		ChargeTrack = chargeTrack,
		ChargeStroke = chargeStroke,
		ChargeFill = chargeFill,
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
	-- 1. TOP-CENTER BROADCAST SCOREBOARD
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
	-- 2. TOP-RIGHT EXIT TO LOBBY BUTTON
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
	-- 2B. RIGHT-SIDE LIVE PLAYER RATING + GOALS & ASSISTS CARD (FIFA-Style)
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

	local ratingBadge = Instance.new("Frame")
	ratingBadge.Name = "RatingBadge"
	ratingBadge.Size = UDim2.new(0, 66, 0, 50)
	ratingBadge.Position = UDim2.new(0, 9, 0, 8)
	ratingBadge.BackgroundColor3 = Color3.fromRGB(24, 20, 48)
	ratingBadge.BorderSizePixel = 0
	ratingBadge.Active = false
	ratingBadge.ZIndex = 6
	ratingBadge.Parent = ratingCard
	UIStyle.addCorner(ratingBadge, 10)
	local ratingBadgeStroke = UIStyle.addBorder(ratingBadge, P.Cyan, 1.8, 0.05)

	local ratingHeader = Instance.new("TextLabel")
	ratingHeader.Size = UDim2.new(1, 0, 0, 14)
	ratingHeader.Position = UDim2.new(0, 0, 0, 4)
	ratingHeader.BackgroundTransparency = 1
	ratingHeader.Font = Enum.Font.GothamBlack
	ratingHeader.Text = "RATING"
	ratingHeader.TextColor3 = THEME.Muted
	ratingHeader.TextSize = 9
	ratingHeader.Active = false
	ratingHeader.ZIndex = 7
	ratingHeader.Parent = ratingBadge

	local ratingValueLbl = Instance.new("TextLabel")
	ratingValueLbl.Name = "RatingValue"
	ratingValueLbl.Size = UDim2.new(1, 0, 0, 30)
	ratingValueLbl.Position = UDim2.new(0, 0, 0, 17)
	ratingValueLbl.BackgroundTransparency = 1
	ratingValueLbl.Font = Enum.Font.GothamBlack
	ratingValueLbl.Text = "6.0"
	ratingValueLbl.TextColor3 = P.Cyan
	ratingValueLbl.TextSize = 23
	ratingValueLbl.Active = false
	ratingValueLbl.ZIndex = 7
	ratingValueLbl.Parent = ratingBadge
	UIStyle.addTextOutline(ratingValueLbl, P.InkDark, 1.8)

	local function makeMiniStatBox(name: string, xPos: number, labelTxt: string, accentCol: Color3): TextLabel
		local box = Instance.new("Frame")
		box.Name = name
		box.Size = UDim2.new(0, 53, 0, 50)
		box.Position = UDim2.new(0, xPos, 0, 8)
		box.BackgroundColor3 = Color3.fromRGB(28, 22, 56)
		box.BorderSizePixel = 0
		box.Active = false
		box.ZIndex = 6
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
		topLbl.ZIndex = 7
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
		valLbl.ZIndex = 7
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
	tabHintLbl.ZIndex = 7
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
	-- 4A. WORLD-SPACE VERTICAL STAMINA & POWER BARS (Hovering Beside Player)
	-- =========================================================================
	local hoverBillboard = Instance.new("BillboardGui")
	hoverBillboard.Name = "PlayerHoverBars"
	hoverBillboard.Size = UDim2.new(0, 36, 0, 96)
	hoverBillboard.StudsOffset = Vector3.new(2.15, 0.45, 0) -- Always hovers cleanly to player's right in camera space
	hoverBillboard.AlwaysOnTop = true
	hoverBillboard.MaxDistance = 65
	hoverBillboard.LightInfluence = 0
	hoverBillboard.ResetOnSpawn = false
	hoverBillboard.Enabled = false
	hoverBillboard.Parent = gui

	local hoverBars = buildVerticalBarPair(hoverBillboard, "HoverBarPair", 88)
	hoverBars.Root.AnchorPoint = Vector2.new(0.5, 0.5)
	hoverBars.Root.Position = UDim2.fromScale(0.5, 0.5)

	-- First-person compact vertical fallback (shown only when camera is inside head in 1st-person)
	local fpBarHolder = Instance.new("Frame")
	fpBarHolder.Name = "FirstPersonVerticalBars"
	fpBarHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	fpBarHolder.Size = UDim2.new(0, 36, 0, 96)
	fpBarHolder.Position = UDim2.new(0.5, 132, 0.54, 0)
	fpBarHolder.BackgroundTransparency = 1
	fpBarHolder.Visible = false
	fpBarHolder.ZIndex = 6
	fpBarHolder.Parent = gui

	local fpBars = buildVerticalBarPair(fpBarHolder, "FPBarPair", 88)
	fpBars.Root.AnchorPoint = Vector2.new(0.5, 0.5)
	fpBars.Root.Position = UDim2.fromScale(0.5, 0.5)

	-- =========================================================================
	-- 4B. CLEAN BOTTOM-CENTER ACTIVE PILL ROW (NO "CURVE: OFF" CLUTTER)
	-- =========================================================================
	local actionStatusRow = Instance.new("Frame")
	actionStatusRow.Name = "ActionStatusRow"
	actionStatusRow.Size = UDim2.new(0, 320, 0, 28)
	actionStatusRow.Position = UDim2.new(0.5, -160, 1, -44)
	actionStatusRow.BackgroundTransparency = 1
	actionStatusRow.Visible = false
	actionStatusRow.ZIndex = 5
	actionStatusRow.Parent = gui

	local actionRowLayout = Instance.new("UIListLayout")
	actionRowLayout.FillDirection = Enum.FillDirection.Horizontal
	actionRowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	actionRowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actionRowLayout.Padding = UDim.new(0, 8)
	actionRowLayout.Parent = actionStatusRow

	-- Curve badge ONLY shows when Left or Right curve is actively toggled ON
	local curveBadge = Instance.new("TextLabel")
	curveBadge.Name = "CurveBadge"
	curveBadge.Size = UDim2.new(0, 118, 0, 26)
	curveBadge.BackgroundColor3 = Color3.fromRGB(24, 58, 106)
	curveBadge.BorderSizePixel = 0
	curveBadge.Font = Enum.Font.GothamBlack
	curveBadge.Text = "◀ CURVE LEFT"
	curveBadge.TextColor3 = THEME.Curve
	curveBadge.TextSize = 11
	curveBadge.Visible = false
	curveBadge.LayoutOrder = 1
	curveBadge.ZIndex = 6
	curveBadge.Parent = actionStatusRow
	UIStyle.addCorner(curveBadge, 8)
	local curveStroke = UIStyle.addBorder(curveBadge, P.Cyan, 1.8)
	UIStyle.addTextOutline(curveBadge, P.InkDark, 1.3)

	-- Power Shot readiness / cooldown pill
	local powerBadge = Instance.new("TextLabel")
	powerBadge.Name = "PowerBadge"
	powerBadge.Size = UDim2.new(0, 128, 0, 26)
	powerBadge.BackgroundColor3 = Color3.fromRGB(52, 32, 88)
	powerBadge.BorderSizePixel = 0
	powerBadge.Font = Enum.Font.GothamBlack
	powerBadge.Text = "⚡ POWER READY"
	powerBadge.TextColor3 = P.Gold
	powerBadge.TextSize = 11
	powerBadge.LayoutOrder = 2
	powerBadge.ZIndex = 6
	powerBadge.Parent = actionStatusRow
	UIStyle.addCorner(powerBadge, 8)
	local powerStroke = UIStyle.addBorder(powerBadge, P.Orange, 1.6, 0.20)
	UIStyle.addTextOutline(powerBadge, P.InkDark, 1.3)

	local tackleCooldownRow = Instance.new("Frame")
	tackleCooldownRow.Name = "TackleCooldownRow"
	tackleCooldownRow.Size = UDim2.new(0, 232, 0, 24)
	tackleCooldownRow.Position = UDim2.new(0.5, -116, 1, -74)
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

	local airBadge = Instance.new("TextLabel")
	airBadge.Name = "AirBadge"
	airBadge.Size = UDim2.new(0, 200, 0, 28)
	airBadge.Position = UDim2.new(0.5, -100, 1, -108)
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
	-- 5. COLLAPSIBLE CONTROLS GUIDE (Left Side, Top-Anchored below Shop [B])
	-- =========================================================================
	local helpContainer = Instance.new("Frame")
	helpContainer.Name = "ControlsGuide"
	helpContainer.AnchorPoint = Vector2.new(0, 0)
	helpContainer.Size = UDim2.new(0, 236, 0, 28)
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
	listHolder.Size = UDim2.new(1, -14, 0, 340)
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
	self.RatingCard = ratingCard
	self.RatingCardStroke = ratingCardStroke
	self.RatingBadgeStroke = ratingBadgeStroke
	self.RatingValueLabel = ratingValueLbl
	self.GoalsValueLabel = goalsValueLbl
	self.AssistsValueLabel = assistsValueLbl
	self.BannerFrame = bannerFrame
	self.BannerLabel = bannerLabel
	self.HoverBillboard = hoverBillboard
	self.HoverBars = hoverBars
	self.FPBarHolder = fpBarHolder
	self.FPBars = fpBars
	self.ActionStatusRow = actionStatusRow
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
	self.LastDisplayedRating = -1
	self.LastDisplayedGoals = -1
	self.LastDisplayedAssists = -1
	self.LastStaminaActiveAt = 0
	self.StaminaRatio = 1
	self.ChargeRatio = 0
	self.IsExhausted = false
	self.IsPowerCharging = false
	self.StamFadeAlpha = 0
	self.LastFrameTime = os.clock()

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
	return Workspace:GetAttribute("ReplayPlaying") == true
		or Workspace:GetAttribute("MatchFrozen") == true
		or Workspace:GetAttribute("GoalCelebrationActive") == true
end

function HUDController:_syncLiveRatingCard()
	if not self.Player then
		return
	end
	local rating = (self.Player:GetAttribute("MatchRating") :: number?) or 6.0
	local goals = (self.Player:GetAttribute("Goals") :: number?) or 0
	local assists = (self.Player:GetAttribute("Assists") :: number?) or 0

	if rating ~= self.LastDisplayedRating then
		self.LastDisplayedRating = rating
		local rCol = getRatingColor(rating)
		self.RatingValueLabel.Text = string.format("%.1f", rating)
		self.RatingValueLabel.TextColor3 = rCol
		self.RatingBadgeStroke.Color = rCol
		self.RatingCardStroke.Color = rCol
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

function HUDController:_applyVerticalBarVisuals(pair: VerticalBarPair, now: number)
	local s = self.StaminaRatio
	local c = self.ChargeRatio
	local showCharge = c > 0.015

	-- Stamina fill color
	local stamCol: Color3
	if self.IsExhausted or s <= 0.15 then
		stamCol = THEME.StaminaExhaust
	elseif s <= 0.40 then
		stamCol = THEME.StaminaLow
	else
		stamCol = THEME.Stamina
	end

	local stamAlpha = self.StamFadeAlpha
	local showStam = stamAlpha > 0.02 or showCharge
	pair.StamTrack.Visible = showStam
	if showStam then
		local vis = math.max(stamAlpha, if showCharge then 0.88 else 0)
		local pulse = if self.IsExhausted then (0.12 * math.sin(now * 14)) else 0
		pair.StamFill.Size = UDim2.new(1, 0, s, 0)
		pair.StamFill.BackgroundColor3 = stamCol
		pair.StamFill.BackgroundTransparency = math.clamp(1 - vis + pulse, 0, 1)
		pair.StamTrack.BackgroundTransparency = math.clamp(1 - vis * 0.86, 0.14, 1)
		pair.StamStroke.Color = stamCol
		pair.StamStroke.Transparency = math.clamp(1 - vis * 0.88, 0.12, 1)
	end

	-- Power charge vertical fill (pops right beside stamina while charging)
	pair.ChargeTrack.Visible = showCharge
	if showCharge then
		local chargeCol: Color3
		if self.IsPowerCharging then
			local glow = 0.5 + 0.5 * math.sin(now * 16)
			chargeCol = P.Orange:Lerp(P.Gold, glow)
		elseif c < 0.45 then
			chargeCol = THEME.ChargeLow
		elseif c < 0.78 then
			chargeCol = THEME.ChargeMid
		else
			chargeCol = THEME.ChargeHigh
		end

		pair.ChargeFill.Size = UDim2.new(1, 0, c, 0)
		pair.ChargeFill.BackgroundColor3 = chargeCol
		pair.ChargeStroke.Color = if self.IsPowerCharging then P.Gold else chargeCol
		pair.ChargeStroke.Thickness = if self.IsPowerCharging then 2.0 else 1.5
	end
end

function HUDController:_syncVisibility()
	local inLobby = self:_isInLobby()
	local hideHUD = self:_shouldHideMatchHUD()
	self.ScoreFrame.Visible = not hideHUD
	self.ExitButton.Visible = not hideHUD
	self.RatingCard.Visible = not hideHUD
	self.ActionStatusRow.Visible = not hideHUD

	-- ControlsGuide on left side: below ITEM SHOP [B] in Lobby, comfortable middle-left on Pitch
	self.HelpContainer.Position = if inLobby
		then UDim2.new(0, 14, 0.52, -14)
		else UDim2.new(0, 14, 0.36, 0)

	local modalOpen = self.Player ~= nil
		and (self.Player:GetAttribute("LockerRoomOpen") == true or self.Player:GetAttribute("ShowpieceModalOpen") == true)
	self.HelpContainer.Visible = not modalOpen

	if hideHUD then
		self.HoverBillboard.Enabled = false
		self.FPBarHolder.Visible = false
		self.AirBadge.Visible = false
		self.SlideCooldownPill.Visible = false
		self.PokeCooldownPill.Visible = false
		if inLobby or Workspace:GetAttribute("ReplayPlaying") == true then
			self.BannerFrame.Visible = false
		end
	else
		self:_syncLiveRatingCard()
	end
end

function HUDController:toggleHelp()
	self.HelpOpen = not self.HelpOpen
	self.HelpContainer.Size = if self.HelpOpen
		then UDim2.new(0, 236, 0, self.ExpandedHeight)
		else UDim2.new(0, 236, 0, 28)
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
		self.CurveBadge.Text = "◀ CURVE LEFT"
		self.CurveBadge.TextColor3 = THEME.Curve
		self.CurveStroke.Color = P.Cyan
		self.CurveBadge.Visible = true
	elseif mode == "Right" then
		self.CurveBadge.Text = "CURVE RIGHT ▶"
		self.CurveBadge.TextColor3 = THEME.Curve
		self.CurveStroke.Color = P.Cyan
		self.CurveBadge.Visible = true
	else
		-- Hide completely when Curve is Off (no "CURVE: OFF" clutter)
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
	_hasBall: boolean,
	powerCooldownRemain: number?,
	slideCooldownRemain: number?,
	pokeCooldownRemain: number?
)
	local now = os.clock()
	local s = math.clamp(staminaRatio, 0, 1)
	local c = math.clamp(chargeRatio, 0, 1)

	self.StaminaRatio = s
	self.ChargeRatio = c
	self.IsExhausted = exhausted
	self.IsPowerCharging = powerActive and (c > 0.015)

	if s < 0.992 or exhausted then
		self.LastStaminaActiveAt = now
	end

	if self:_shouldHideMatchHUD() then
		self.ActionStatusRow.Visible = false
		self.HoverBillboard.Enabled = false
		self.FPBarHolder.Visible = false
		self.AirBadge.Visible = false
		self.SlideCooldownPill.Visible = false
		self.PokeCooldownPill.Visible = false
		return
	end

	self.ActionStatusRow.Visible = true

	if not curveActive and self.CurveBadge.Visible then
		self.CurveBadge.Visible = false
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
		self.PowerBadge.BackgroundColor3 = Color3.fromRGB(52, 32, 88)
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

function HUDController:updateFrame(_ball: BasePart?, character: Model?)
	local now = os.clock()
	local dt = math.clamp(now - self.LastFrameTime, 1 / 240, 0.05)
	self.LastFrameTime = now

	self:_syncVisibility()

	-- Smoothly fade hovering vertical Stamina bar in when draining/charging, out when full & idle
	local staminaRecentlyUsed = (self.StaminaRatio < 0.992)
		or self.IsExhausted
		or ((now - self.LastStaminaActiveAt) < 1.25)
	local targetStamAlpha = if staminaRecentlyUsed then 1 else 0
	local fadeRate = if targetStamAlpha > self.StamFadeAlpha then 16 else 5.5
	self.StamFadeAlpha += (targetStamAlpha - self.StamFadeAlpha) * (1 - math.exp(-fadeRate * dt))

	if not self:_shouldHideMatchHUD() then
		local root = if character then (character:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		local head = if character then (character:FindFirstChild("Head") :: BasePart?) else nil
		local cam = Workspace.CurrentCamera
		local inFirstPerson = false
		if cam and head then
			inFirstPerson = (cam.CFrame.Position - head.Position).Magnitude < 2.2
		elseif cam and root then
			inFirstPerson = (cam.CFrame.Position - root.Position).Magnitude < 3.0
		end

		local anyBarVisible = (self.StamFadeAlpha > 0.02) or (self.ChargeRatio > 0.015)

		if root and not inFirstPerson then
			if self.HoverBillboard.Adornee ~= root then
				self.HoverBillboard.Adornee = root
			end
			self.HoverBillboard.Enabled = anyBarVisible
			self.FPBarHolder.Visible = false
			if anyBarVisible then
				self:_applyVerticalBarVisuals(self.HoverBars, now)
			end
		elseif inFirstPerson then
			self.HoverBillboard.Enabled = false
			self.FPBarHolder.Visible = anyBarVisible
			if anyBarVisible then
				self:_applyVerticalBarVisuals(self.FPBars, now)
			end
		else
			self.HoverBillboard.Enabled = false
			self.FPBarHolder.Visible = false
		end
	end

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
