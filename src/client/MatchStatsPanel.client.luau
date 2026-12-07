--!strict
-- FIFA-Style Match Performance & Live Player Stats Panel (Toggled via TAB):
-- - Disables default Roblox PlayerList so TAB cleanly opens/closes this panel
-- - Displays smooth live FIFA 90-min clock (00:00 -> 45:00 -> 90:00) in header
-- - Top Section ("YOUR MATCH PERFORMANCE"): Hero Rating badge + 8-tile FIFA stat
--   breakdown (Goals, Assists, Passes, Shots (SOT), Tackles, Bad Passes,
--   Possession Lost, Pitch Rank)
-- - Bottom Section ("LIVE SQUAD RATINGS"): Full 4v4 Red & Blue squad leaderboard
--   including both human players and active AI bots sorted by Match Rating
-- - Auto-closes cleanly if Locker Room, Item Shop, Showpiece modal, Goal Replay,
--   or Halftime/Fulltime screens open.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local UIStyle = require(script.Parent.UIStyle)

local P = UIStyle.Palette
local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

task.spawn(function()
	for _ = 1, 8 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
		end)
		if ok then
			break
		end
		task.wait(0.4)
	end
end)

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

local function evaluateLiveClockText(): string
	local baseSec = Workspace:GetAttribute("MatchClockBaseSeconds")
	local baseTime = Workspace:GetAttribute("MatchClockBaseTime")
	local speed = Workspace:GetAttribute("MatchClockSpeed")
	local maxSec = Workspace:GetAttribute("MatchClockMaxSeconds")

	if typeof(baseSec) == "number" and typeof(baseTime) == "number" and typeof(speed) == "number" then
		local dt = math.max(0, Workspace:GetServerTimeNow() - baseTime)
		local cap = if typeof(maxSec) == "number" then maxSec else 5400
		local cur = math.clamp(baseSec + dt * speed, 0, cap)
		local whole = math.floor(cur)
		return string.format("%02d:%02d", math.floor(whole / 60), whole % 60)
	end

	local fallback = Workspace:GetAttribute("MatchClockText")
	if typeof(fallback) == "string" and fallback ~= "" then
		return fallback
	end
	return "00:00"
end

local existing = playerGui:FindFirstChild("MatchStatsTabGui")
if existing then
	existing:Destroy()
end

local gui = Instance.new("ScreenGui")
gui.Name = "MatchStatsTabGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 22
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Name = "FIFAMatchStatsPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Size = UDim2.new(0, 748, 0, 492)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.BackgroundColor3 = P.BgDark
panel.BackgroundTransparency = 0.03
panel.BorderSizePixel = 0
panel.Visible = false
panel.ZIndex = 6
panel.Parent = gui

UIStyle.addCorner(panel, 18)
UIStyle.addTriGradient(
	panel,
	Color3.fromRGB(38, 24, 82),
	Color3.fromRGB(24, 18, 54),
	Color3.fromRGB(16, 14, 38),
	130
)
UIStyle.addBorder(panel, P.Cyan, 2.6, 0.05)
UIStyle.addSoftGlow(panel, P.Purple, 18, 8, 0.76)
UIStyle.addSlopShadow(panel, 18, 6)
UIStyle.addDiagonalStripes(panel, 18, P.Purple, 0.92, 8, 26, 7)

-- =============================================================================
-- 1. HEADER BAR (Title + Live Score Pill + Close Hint)
-- =============================================================================
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, -16, 0, 56)
header.Position = UDim2.new(0, 8, 0, 8)
header.BackgroundColor3 = Color3.fromRGB(54, 32, 114)
header.BorderSizePixel = 0
header.ZIndex = 8
header.Parent = panel
UIStyle.addCorner(header, 13)
UIStyle.addTriGradient(
	header,
	Color3.fromRGB(98, 42, 160),
	Color3.fromRGB(54, 36, 132),
	Color3.fromRGB(30, 82, 162),
	18
)
UIStyle.addBorder(header, Color3.fromRGB(196, 224, 255), 1.6, 0.16)
UIStyle.addTopGloss(header, 13, 3)

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(0, 270, 1, 0)
titleLbl.Position = UDim2.new(0, 16, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.GothamBlack
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Text = "★ MATCH PERFORMANCE"
titleLbl.TextColor3 = P.Gold
titleLbl.TextSize = 20
titleLbl.ZIndex = 10
titleLbl.Parent = header
UIStyle.addTextOutline(titleLbl, P.InkDark, 2.0)

local scorePill = Instance.new("Frame")
scorePill.Name = "ScorePill"
scorePill.AnchorPoint = Vector2.new(0.5, 0.5)
scorePill.Size = UDim2.new(0, 232, 0, 34)
scorePill.Position = UDim2.new(0.57, 0, 0.5, 0)
scorePill.BackgroundColor3 = Color3.fromRGB(22, 16, 46)
scorePill.BorderSizePixel = 0
scorePill.ZIndex = 9
scorePill.Parent = header
UIStyle.addCorner(scorePill, 9)
UIStyle.addBorder(scorePill, P.Cyan, 1.5, 0.18)

local scoreLbl = Instance.new("TextLabel")
scoreLbl.Name = "ScoreText"
scoreLbl.Size = UDim2.fromScale(1, 1)
scoreLbl.BackgroundTransparency = 1
scoreLbl.Font = Enum.Font.GothamBlack
scoreLbl.Text = "RED 0 - 0 BLUE  •  WAIT 00:00"
scoreLbl.TextColor3 = P.Text
scoreLbl.TextSize = 12
scoreLbl.ZIndex = 10
scoreLbl.Parent = scorePill
UIStyle.addTextOutline(scoreLbl, P.InkDark, 1.4)

local closeBtn = Instance.new("TextButton")
closeBtn.Name = "CloseBtn"
closeBtn.Size = UDim2.new(0, 118, 0, 32)
closeBtn.Position = UDim2.new(1, -128, 0.5, -16)
closeBtn.BackgroundColor3 = Color3.fromRGB(48, 28, 76)
closeBtn.BorderSizePixel = 0
closeBtn.AutoButtonColor = true
closeBtn.Font = Enum.Font.GothamBlack
closeBtn.Text = "CLOSE  [TAB]"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.TextSize = 11
closeBtn.ZIndex = 10
closeBtn.Parent = header
UIStyle.addCorner(closeBtn, 9)
UIStyle.addGradient(closeBtn, P.CoralRed, Color3.fromRGB(168, 38, 74), 90)
UIStyle.addBorder(closeBtn, Color3.fromRGB(255, 194, 212), 1.5)
UIStyle.addTextOutline(closeBtn, P.InkDark, 1.4)

closeBtn.MouseButton1Click:Connect(function()
	localPlayer:SetAttribute("MatchStatsOpen", false)
end)

-- =============================================================================
-- 2. YOUR PERSONAL PERFORMANCE SECTION (Hero FIFA Rating + 8 Stat Tiles)
-- =============================================================================
local personalCard = Instance.new("Frame")
personalCard.Name = "PersonalStatsCard"
personalCard.Size = UDim2.new(1, -24, 0, 134)
personalCard.Position = UDim2.new(0, 12, 0, 74)
personalCard.BackgroundColor3 = Color3.fromRGB(30, 22, 66)
personalCard.BackgroundTransparency = 0.06
personalCard.BorderSizePixel = 0
personalCard.ZIndex = 8
personalCard.Parent = panel
UIStyle.addCorner(personalCard, 13)
UIStyle.addGradient(personalCard, Color3.fromRGB(44, 30, 92), Color3.fromRGB(24, 18, 56), 90)
UIStyle.addBorder(personalCard, P.Purple, 1.8, 0.14)

local heroRatingBox = Instance.new("Frame")
heroRatingBox.Name = "HeroRatingBox"
heroRatingBox.Size = UDim2.new(0, 154, 1, -16)
heroRatingBox.Position = UDim2.new(0, 8, 0, 8)
heroRatingBox.BackgroundColor3 = Color3.fromRGB(22, 16, 48)
heroRatingBox.BorderSizePixel = 0
heroRatingBox.ZIndex = 9
heroRatingBox.Parent = personalCard
UIStyle.addCorner(heroRatingBox, 11)
local heroRatingStroke = UIStyle.addBorder(heroRatingBox, P.Cyan, 2.2, 0.06)

local heroTag = Instance.new("TextLabel")
heroTag.Size = UDim2.new(1, -12, 0, 16)
heroTag.Position = UDim2.new(0, 6, 0, 8)
heroTag.BackgroundTransparency = 1
heroTag.Font = Enum.Font.GothamBlack
heroTag.Text = "MATCH RATING"
heroTag.TextColor3 = P.Muted
heroTag.TextSize = 10
heroTag.ZIndex = 10
heroTag.Parent = heroRatingBox

local heroRatingVal = Instance.new("TextLabel")
heroRatingVal.Name = "HeroRatingValue"
heroRatingVal.Size = UDim2.new(1, -12, 0, 48)
heroRatingVal.Position = UDim2.new(0, 6, 0, 26)
heroRatingVal.BackgroundTransparency = 1
heroRatingVal.Font = Enum.Font.GothamBlack
heroRatingVal.Text = "6.0"
heroRatingVal.TextColor3 = P.Cyan
heroRatingVal.TextSize = 40
heroRatingVal.ZIndex = 10
heroRatingVal.Parent = heroRatingBox
UIStyle.addTextOutline(heroRatingVal, P.InkDark, 2.4)

local heroNameLbl = Instance.new("TextLabel")
heroNameLbl.Size = UDim2.new(1, -12, 0, 16)
heroNameLbl.Position = UDim2.new(0, 6, 1, -36)
heroNameLbl.BackgroundTransparency = 1
heroNameLbl.Font = Enum.Font.GothamBlack
heroNameLbl.Text = if localPlayer.DisplayName ~= "" then localPlayer.DisplayName else localPlayer.Name
heroNameLbl.TextColor3 = P.Text
heroNameLbl.TextSize = 11
heroNameLbl.TextTruncate = Enum.TextTruncate.AtEnd
heroNameLbl.ZIndex = 10
heroNameLbl.Parent = heroRatingBox

local heroTeamPill = Instance.new("TextLabel")
heroTeamPill.Size = UDim2.new(0, 96, 0, 16)
heroTeamPill.AnchorPoint = Vector2.new(0.5, 1)
heroTeamPill.Position = UDim2.new(0.5, 0, 1, -6)
heroTeamPill.BackgroundColor3 = Color3.fromRGB(58, 66, 86)
heroTeamPill.BorderSizePixel = 0
heroTeamPill.Font = Enum.Font.GothamBlack
heroTeamPill.Text = "LOBBY"
heroTeamPill.TextColor3 = Color3.fromRGB(255, 255, 255)
heroTeamPill.TextSize = 9
heroTeamPill.ZIndex = 10
heroTeamPill.Parent = heroRatingBox
UIStyle.addCorner(heroTeamPill, 6)

local statTileSpecs = {
	{ Key = "Goals", Label = "GOALS (+1.0)", Color = P.Gold, Col = 0, Row = 0 },
	{ Key = "Assists", Label = "ASSISTS (+0.5)", Color = P.Cyan, Col = 1, Row = 0 },
	{ Key = "Passes", Label = "PASSES (+0.1)", Color = P.Lime, Col = 2, Row = 0 },
	{ Key = "Shots", Label = "SHOTS (SOT)", Color = P.Orange, Col = 3, Row = 0 },
	{ Key = "Tackles", Label = "TACKLES (+0.2)", Color = P.Pink, Col = 0, Row = 1 },
	{ Key = "BadPasses", Label = "BAD PASS (-0.2)", Color = P.CoralRed, Col = 1, Row = 1 },
	{ Key = "PossLost", Label = "POSS LOST (-0.2)", Color = Color3.fromRGB(255, 118, 126), Col = 2, Row = 1 },
	{ Key = "Rank", Label = "PITCH RANK", Color = P.Gold, Col = 3, Row = 1 },
}

local personalStatLabels: { [string]: TextLabel } = {}
local gridStartX = 172
local tileW = 130
local tileH = 55
local gapX = 8
local gapY = 8

for _, spec in statTileSpecs do
	local tile = Instance.new("Frame")
	tile.Name = "StatTile_" .. spec.Key
	tile.Size = UDim2.new(0, tileW, 0, tileH)
	tile.Position = UDim2.new(0, gridStartX + spec.Col * (tileW + gapX), 0, 8 + spec.Row * (tileH + gapY))
	tile.BackgroundColor3 = Color3.fromRGB(24, 18, 52)
	tile.BorderSizePixel = 0
	tile.ZIndex = 9
	tile.Parent = personalCard
	UIStyle.addCorner(tile, 9)
	UIStyle.addBorder(tile, spec.Color, 1.4, 0.35)

	local sLbl = Instance.new("TextLabel")
	sLbl.Size = UDim2.new(1, -8, 0, 15)
	sLbl.Position = UDim2.new(0, 4, 0, 5)
	sLbl.BackgroundTransparency = 1
	sLbl.Font = Enum.Font.GothamBlack
	sLbl.Text = spec.Label
	sLbl.TextColor3 = spec.Color
	sLbl.TextSize = 9
	sLbl.ZIndex = 10
	sLbl.Parent = tile

	local vLbl = Instance.new("TextLabel")
	vLbl.Name = "Val"
	vLbl.Size = UDim2.new(1, -10, 0, 30)
	vLbl.Position = UDim2.new(0, 5, 0, 21)
	vLbl.BackgroundTransparency = 1
	vLbl.Font = Enum.Font.GothamBlack
	vLbl.Text = if spec.Key == "Rank" then "-" else "0"
	vLbl.TextColor3 = P.Text
	vLbl.TextSize = 21
	vLbl.ZIndex = 10
	vLbl.Parent = tile
	UIStyle.addTextOutline(vLbl, P.InkDark, 1.6)

	personalStatLabels[spec.Key] = vLbl
end

-- =============================================================================
-- 3. FULL LIVE MATCH PLAYER TABLE (Humans + 4v4 AI Bots)
-- =============================================================================
local tableBox = Instance.new("Frame")
tableBox.Name = "SquadTableBox"
tableBox.Size = UDim2.new(1, -24, 1, -228)
tableBox.Position = UDim2.new(0, 12, 0, 218)
tableBox.BackgroundColor3 = Color3.fromRGB(22, 18, 48)
tableBox.BackgroundTransparency = 0.06
tableBox.BorderSizePixel = 0
tableBox.ZIndex = 8
tableBox.Parent = panel
UIStyle.addCorner(tableBox, 13)
UIStyle.addBorder(tableBox, P.Purple, 1.6, 0.20)

local colHeader = Instance.new("Frame")
colHeader.Name = "ColHeader"
colHeader.Size = UDim2.new(1, -16, 0, 28)
colHeader.Position = UDim2.new(0, 8, 0, 6)
colHeader.BackgroundColor3 = Color3.fromRGB(40, 28, 84)
colHeader.BorderSizePixel = 0
colHeader.ZIndex = 9
colHeader.Parent = tableBox
UIStyle.addCorner(colHeader, 7)

local COLUMNS = {
	{ Key = "Player", Title = "PLAYER", X = 10, W = 194, Align = Enum.TextXAlignment.Left },
	{ Key = "Team", Title = "TEAM", X = 208, W = 68, Align = Enum.TextXAlignment.Center },
	{ Key = "Goals", Title = "G", X = 282, W = 42, Align = Enum.TextXAlignment.Center },
	{ Key = "Assists", Title = "A", X = 328, W = 42, Align = Enum.TextXAlignment.Center },
	{ Key = "Passes", Title = "PAS", X = 374, W = 48, Align = Enum.TextXAlignment.Center },
	{ Key = "Shots", Title = "SHT", X = 426, W = 48, Align = Enum.TextXAlignment.Center },
	{ Key = "SOT", Title = "SOT", X = 478, W = 48, Align = Enum.TextXAlignment.Center },
	{ Key = "Tackles", Title = "TCK", X = 530, W = 48, Align = Enum.TextXAlignment.Center },
	{ Key = "Errors", Title = "ERR", X = 582, W = 52, Align = Enum.TextXAlignment.Center },
	{ Key = "Rating", Title = "RTG", X = 642, W = 60, Align = Enum.TextXAlignment.Center },
}

for _, col in COLUMNS do
	local hLbl = Instance.new("TextLabel")
	hLbl.Size = UDim2.new(0, col.W, 1, 0)
	hLbl.Position = UDim2.new(0, col.X, 0, 0)
	hLbl.BackgroundTransparency = 1
	hLbl.Font = Enum.Font.GothamBlack
	hLbl.Text = col.Title
	hLbl.TextColor3 = if col.Key == "Rating"
		then P.Gold
		elseif col.Key == "Player" then P.Cyan
		elseif col.Key == "Errors" then P.CoralRed
		else P.Muted
	hLbl.TextSize = 11
	hLbl.TextXAlignment = col.Align
	hLbl.ZIndex = 10
	hLbl.Parent = colHeader
end

local rowsScroll = Instance.new("ScrollingFrame")
rowsScroll.Name = "PlayerRows"
rowsScroll.Size = UDim2.new(1, -16, 1, -44)
rowsScroll.Position = UDim2.new(0, 8, 0, 38)
rowsScroll.BackgroundTransparency = 1
rowsScroll.BorderSizePixel = 0
rowsScroll.ScrollBarThickness = 5
rowsScroll.ScrollBarImageColor3 = P.Cyan
rowsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
rowsScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
rowsScroll.ZIndex = 9
rowsScroll.Parent = tableBox

local rowsLayout = Instance.new("UIListLayout")
rowsLayout.Padding = UDim.new(0, 5)
rowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
rowsLayout.Parent = rowsScroll

local emptyNotice = Instance.new("TextLabel")
emptyNotice.Name = "EmptyNotice"
emptyNotice.Size = UDim2.new(1, 0, 0, 60)
emptyNotice.BackgroundTransparency = 1
emptyNotice.Font = Enum.Font.GothamBold
emptyNotice.Text = "STEP ONTO THE PITCH TO TRACK LIVE MATCH PERFORMANCE!"
emptyNotice.TextColor3 = P.Muted
emptyNotice.TextSize = 13
emptyNotice.Visible = false
emptyNotice.ZIndex = 10
emptyNotice.Parent = rowsScroll

local function isBlockedByOtherModal(): boolean
	if localPlayer:GetAttribute("LockerRoomOpen") == true then
		return true
	end
	if localPlayer:GetAttribute("ShowpieceModalOpen") == true then
		return true
	end
	if Workspace:GetAttribute("ReplayPlaying") == true or Workspace:GetAttribute("MatchFrozen") == true then
		return true
	end
	return false
end

local function setPanelOpen(open: boolean)
	if open and isBlockedByOtherModal() then
		open = false
	end
	localPlayer:SetAttribute("MatchStatsOpen", open)
end

local function refreshStatsUI()
	local redScore = (Workspace:GetAttribute("RedScore") :: number?) or 0
	local blueScore = (Workspace:GetAttribute("BlueScore") :: number?) or 0
	local halfLabel = (Workspace:GetAttribute("MatchHalfLabel") :: string?) or "WAIT"
	local clockText = evaluateLiveClockText()
	scoreLbl.Text = string.format("RED %d - %d BLUE  •  %s %s", redScore, blueScore, halfLabel, clockText)

	type RowEntry = {
		Player: Player?,
		IsBot: boolean,
		Name: string,
		Team: string,
		Goals: number,
		Assists: number,
		Passes: number,
		BadPasses: number,
		Shots: number,
		ShotsOnTarget: number,
		Tackles: number,
		PossessionLost: number,
		OwnGoals: number,
		ErrorsLeadingToGoal: number,
		Rating: number,
		OnPitch: boolean,
	}

	local entries: { RowEntry } = {}
	for _, p in Players:GetPlayers() do
		local team = (p:GetAttribute("TeamSide") :: string?) or "Lobby"
		local onPitch = (team == "Red" or team == "Blue")
		table.insert(entries, {
			Player = p,
			IsBot = false,
			Name = if p.DisplayName ~= "" then p.DisplayName else p.Name,
			Team = team,
			Goals = (p:GetAttribute("Goals") :: number?) or 0,
			Assists = (p:GetAttribute("Assists") :: number?) or 0,
			Passes = (p:GetAttribute("Passes") :: number?) or 0,
			BadPasses = (p:GetAttribute("BadPasses") :: number?) or 0,
			Shots = (p:GetAttribute("Shots") :: number?) or 0,
			ShotsOnTarget = (p:GetAttribute("ShotsOnTarget") :: number?) or 0,
			Tackles = (p:GetAttribute("Tackles") :: number?) or 0,
			PossessionLost = (p:GetAttribute("PossessionLost") :: number?) or 0,
			OwnGoals = (p:GetAttribute("OwnGoals") :: number?) or 0,
			ErrorsLeadingToGoal = (p:GetAttribute("ErrorsLeadingToGoal") :: number?) or 0,
			Rating = (p:GetAttribute("MatchRating") :: number?) or 6.0,
			OnPitch = onPitch,
		})
	end

	-- Include active 4v4 AI bots from Workspace.MatchBots
	local botsFolder = Workspace:FindFirstChild("MatchBots")
	if botsFolder then
		for _, botModel in botsFolder:GetChildren() do
			if botModel:IsA("Model") then
				local bTeam = (botModel:GetAttribute("TeamSide") :: string?) or "Red"
				local bName = (botModel:GetAttribute("BotDisplayName") :: string?) or botModel.Name
				table.insert(entries, {
					Player = nil,
					IsBot = true,
					Name = bName,
					Team = bTeam,
					Goals = (botModel:GetAttribute("Goals") :: number?) or 0,
					Assists = (botModel:GetAttribute("Assists") :: number?) or 0,
					Passes = (botModel:GetAttribute("Passes") :: number?) or 0,
					BadPasses = 0,
					Shots = (botModel:GetAttribute("Shots") :: number?) or 0,
					ShotsOnTarget = (botModel:GetAttribute("ShotsOnTarget") :: number?) or 0,
					Tackles = (botModel:GetAttribute("Tackles") :: number?) or 0,
					PossessionLost = 0,
					OwnGoals = 0,
					ErrorsLeadingToGoal = 0,
					Rating = (botModel:GetAttribute("MatchRating") :: number?) or 6.0,
					OnPitch = true,
				})
			end
		end
	end

	table.sort(entries, function(a: RowEntry, b: RowEntry): boolean
		if a.OnPitch ~= b.OnPitch then
			return a.OnPitch
		end
		if a.Rating ~= b.Rating then
			return a.Rating > b.Rating
		end
		if a.Goals ~= b.Goals then
			return a.Goals > b.Goals
		end
		return a.Name < b.Name
	end)

	local pitchCount = 0
	local localPitchRank = 0
	local localEntry: RowEntry? = nil
	for _, e in entries do
		if e.OnPitch then
			pitchCount += 1
			if e.Player == localPlayer then
				localPitchRank = pitchCount
			end
		end
		if e.Player == localPlayer then
			localEntry = e
		end
	end

	if localEntry then
		local rCol = getRatingColor(localEntry.Rating)
		heroRatingVal.Text = string.format("%.1f", localEntry.Rating)
		heroRatingVal.TextColor3 = rCol
		heroRatingStroke.Color = rCol

		if localEntry.Team == "Red" then
			heroTeamPill.Text = "RED SQUAD"
			heroTeamPill.BackgroundColor3 = Config.Lobby.RedColor
		elseif localEntry.Team == "Blue" then
			heroTeamPill.Text = "BLUE SQUAD"
			heroTeamPill.BackgroundColor3 = Config.Lobby.BlueColor
		else
			heroTeamPill.Text = "IN LOBBY"
			heroTeamPill.BackgroundColor3 = Color3.fromRGB(68, 76, 98)
		end

		personalStatLabels.Goals.Text = tostring(localEntry.Goals)
		personalStatLabels.Assists.Text = tostring(localEntry.Assists)
		personalStatLabels.Passes.Text = tostring(localEntry.Passes)
		personalStatLabels.Shots.Text = string.format("%d (%d)", localEntry.Shots, localEntry.ShotsOnTarget)
		personalStatLabels.Tackles.Text = tostring(localEntry.Tackles)
		personalStatLabels.BadPasses.Text = tostring(localEntry.BadPasses)
		personalStatLabels.PossLost.Text = tostring(localEntry.PossessionLost)
		personalStatLabels.Rank.Text = if localPitchRank > 0
			then string.format("#%d / %d", localPitchRank, pitchCount)
			else "LOBBY"
	end

	for _, child in rowsScroll:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	emptyNotice.Visible = (#entries == 0)

	for idx, e in entries do
		local isLocal = (e.Player == localPlayer)
		local row = Instance.new("Frame")
		row.Name = "Row_" .. tostring(idx)
		row.Size = UDim2.new(1, -6, 0, 34)
		row.BackgroundColor3 = if isLocal
			then Color3.fromRGB(46, 36, 98)
			elseif idx % 2 == 1 then Color3.fromRGB(30, 24, 62)
			else Color3.fromRGB(26, 20, 54)
		row.BorderSizePixel = 0
		row.LayoutOrder = idx
		row.ZIndex = 10
		row.Parent = rowsScroll
		UIStyle.addCorner(row, 8)
		if isLocal then
			UIStyle.addBorder(row, P.Cyan, 1.6, 0.12)
		end

		local function addCell(colIndex: number, text: string, color: Color3, bold: boolean?)
			local col = COLUMNS[colIndex]
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(0, col.W, 1, 0)
			lbl.Position = UDim2.new(0, col.X, 0, 0)
			lbl.BackgroundTransparency = 1
			lbl.Font = if bold then Enum.Font.GothamBlack else Enum.Font.GothamBold
			lbl.Text = text
			lbl.TextColor3 = color
			lbl.TextSize = 12
			lbl.TextXAlignment = col.Align
			lbl.TextTruncate = Enum.TextTruncate.AtEnd
			lbl.ZIndex = 11
			lbl.Parent = row
		end

		local nameColor = if isLocal then P.Gold elseif e.IsBot then Color3.fromRGB(196, 208, 230) else P.Text
		addCell(1, if isLocal then ("★ " .. e.Name) else e.Name, nameColor, isLocal)

		local tCol = COLUMNS[2]
		local teamBadge = Instance.new("TextLabel")
		teamBadge.Size = UDim2.new(0, 56, 0, 20)
		teamBadge.Position = UDim2.new(0, tCol.X + 6, 0.5, -10)
		teamBadge.BackgroundColor3 = if e.Team == "Red"
			then Config.Lobby.RedColor
			elseif e.Team == "Blue" then Config.Lobby.BlueColor
			else Color3.fromRGB(64, 72, 92)
		teamBadge.BorderSizePixel = 0
		teamBadge.Font = Enum.Font.GothamBlack
		teamBadge.Text = if e.Team == "Red" then "RED" elseif e.Team == "Blue" then "BLUE" else "LOBBY"
		teamBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
		teamBadge.TextSize = 10
		teamBadge.ZIndex = 11
		teamBadge.Parent = row
		UIStyle.addCorner(teamBadge, 6)

		local errTotal = e.BadPasses + e.PossessionLost + e.OwnGoals + e.ErrorsLeadingToGoal

		addCell(3, tostring(e.Goals), if e.Goals > 0 then P.Gold else P.Text, e.Goals > 0)
		addCell(4, tostring(e.Assists), if e.Assists > 0 then P.Cyan else P.Text, e.Assists > 0)
		addCell(5, tostring(e.Passes), if e.Passes > 0 then P.Lime else P.Text, false)
		addCell(6, tostring(e.Shots), P.Text, false)
		addCell(7, tostring(e.ShotsOnTarget), if e.ShotsOnTarget > 0 then P.Orange else P.Muted, false)
		addCell(8, tostring(e.Tackles), P.Text, false)
		addCell(9, tostring(errTotal), if errTotal > 0 then P.CoralRed else P.Muted, errTotal > 0)

		local rColDef = COLUMNS[10]
		local rColor = getRatingColor(e.Rating)
		local rPill = Instance.new("TextLabel")
		rPill.Size = UDim2.new(0, 48, 0, 22)
		rPill.Position = UDim2.new(0, rColDef.X + 6, 0.5, -11)
		rPill.BackgroundColor3 = Color3.fromRGB(20, 16, 44)
		rPill.BorderSizePixel = 0
		rPill.Font = Enum.Font.GothamBlack
		rPill.Text = string.format("%.1f", e.Rating)
		rPill.TextColor3 = rColor
		rPill.TextSize = 12
		rPill.ZIndex = 11
		rPill.Parent = row
		UIStyle.addCorner(rPill, 6)
		UIStyle.addBorder(rPill, rColor, 1.5, 0.15)
	end
end

localPlayer:SetAttribute("MatchStatsOpen", false)

localPlayer:GetAttributeChangedSignal("MatchStatsOpen"):Connect(function()
	local isOpen = localPlayer:GetAttribute("MatchStatsOpen") == true
	if isOpen and isBlockedByOtherModal() then
		localPlayer:SetAttribute("MatchStatsOpen", false)
		panel.Visible = false
		return
	end
	panel.Visible = isOpen
	if isOpen then
		refreshStatsUI()
	end
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.Tab then
		local cur = localPlayer:GetAttribute("MatchStatsOpen") == true
		setPanelOpen(not cur)
	elseif input.KeyCode == Enum.KeyCode.Escape then
		if localPlayer:GetAttribute("MatchStatsOpen") == true then
			setPanelOpen(false)
		end
	end
end)

local lastRefresh = 0
RunService.Heartbeat:Connect(function()
	if not panel.Visible then
		return
	end
	if isBlockedByOtherModal() then
		setPanelOpen(false)
		return
	end
	local now = os.clock()
	if (now - lastRefresh) >= 0.15 then
		lastRefresh = now
		refreshStatsUI()
	end
end)
