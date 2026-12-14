--!strict
-- Section 5: Minimal Cozy "Animal Crossing" Match Performance & Stats Panel [TAB]:
-- - Disables default Roblox PlayerList so TAB cleanly opens/closes this pop-up
-- - Warm cream rounded pop-up card with cocoa text and soft pastel accents
-- - Top Section: Hero Rating card + 8-tile FIFA stat breakdown
--   (Goals, Assists, Passes, Shots (SOT), Tackles, Bad Passes, Poss Lost, Rank)
-- - Bottom Section: Clean Red & Blue squad leaderboard sorted by Match Rating
-- - Auto-closes cleanly if Locker Room, Showpiece, Goal Replay, or Halftime/Fulltime open.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UIStyle = require(script.Parent.UIStyle)

local C = UIStyle.Cozy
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
panel.Size = UDim2.new(0, 742, 0, 488)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.BackgroundColor3 = C.Cream
panel.BorderSizePixel = 0
panel.Visible = false
panel.ZIndex = 6
panel.Parent = gui
UIStyle.styleCozyCard(panel, 24, C.Border, 5)

-- =============================================================================
-- 1. HEADER BAR
-- =============================================================================
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, -20, 0, 52)
header.Position = UDim2.new(0, 10, 0, 10)
header.BackgroundColor3 = C.CreamAlt
header.BorderSizePixel = 0
header.ZIndex = 8
header.Parent = panel
UIStyle.addCorner(header, 16)
UIStyle.addBorder(header, C.BorderSoft, 1.5, 0.10)

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(0, 250, 1, 0)
titleLbl.Position = UDim2.new(0, 16, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.FredokaOne
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Text = "Match Performance"
titleLbl.TextColor3 = C.Cocoa
titleLbl.TextSize = 22
titleLbl.ZIndex = 10
titleLbl.Parent = header

local scorePill = Instance.new("Frame")
scorePill.Name = "ScorePill"
scorePill.AnchorPoint = Vector2.new(0.5, 0.5)
scorePill.Size = UDim2.new(0, 220, 0, 32)
scorePill.Position = UDim2.new(0.57, 0, 0.5, 0)
scorePill.BackgroundColor3 = C.Cream
scorePill.BorderSizePixel = 0
scorePill.ZIndex = 9
scorePill.Parent = header
UIStyle.addCorner(scorePill, 16)
UIStyle.addBorder(scorePill, C.Border, 1.5, 0.15)

local scoreLbl = Instance.new("TextLabel")
scoreLbl.Name = "ScoreText"
scoreLbl.Size = UDim2.fromScale(1, 1)
scoreLbl.BackgroundTransparency = 1
scoreLbl.Font = Enum.Font.GothamBlack
scoreLbl.Text = "RED 0 - 0 BLUE  •  00:00"
scoreLbl.TextColor3 = C.Cocoa
scoreLbl.TextSize = 11
scoreLbl.ZIndex = 10
scoreLbl.Parent = scorePill

local closeBtn = Instance.new("TextButton")
closeBtn.Name = "CloseBtn"
closeBtn.Size = UDim2.new(0, 110, 0, 32)
closeBtn.Position = UDim2.new(1, -120, 0.5, -16)
closeBtn.BackgroundColor3 = C.Coral
closeBtn.BorderSizePixel = 0
closeBtn.AutoButtonColor = true
closeBtn.Font = Enum.Font.FredokaOne
closeBtn.Text = "Close [TAB]"
closeBtn.TextColor3 = C.White
closeBtn.TextSize = 13
closeBtn.ZIndex = 10
closeBtn.Parent = header
UIStyle.addCorner(closeBtn, 16)
UIStyle.addBorder(closeBtn, C.CoralDark, 1.4, 0.25)

closeBtn.MouseButton1Click:Connect(function()
	localPlayer:SetAttribute("MatchStatsOpen", false)
end)

-- =============================================================================
-- 2. YOUR PERSONAL PERFORMANCE SECTION
-- =============================================================================
local personalCard = Instance.new("Frame")
personalCard.Name = "PersonalStatsCard"
personalCard.Size = UDim2.new(1, -24, 0, 134)
personalCard.Position = UDim2.new(0, 12, 0, 72)
personalCard.BackgroundColor3 = C.CreamAlt
personalCard.BorderSizePixel = 0
personalCard.ZIndex = 8
personalCard.Parent = panel
UIStyle.addCorner(personalCard, 16)
UIStyle.addBorder(personalCard, C.BorderSoft, 1.5, 0.12)

local heroRatingBox = Instance.new("Frame")
heroRatingBox.Name = "HeroRatingBox"
heroRatingBox.Size = UDim2.new(0, 152, 1, -16)
heroRatingBox.Position = UDim2.new(0, 8, 0, 8)
heroRatingBox.BackgroundColor3 = C.Cream
heroRatingBox.BorderSizePixel = 0
heroRatingBox.ZIndex = 9
heroRatingBox.Parent = personalCard
UIStyle.addCorner(heroRatingBox, 13)
local heroRatingStroke = UIStyle.addBorder(heroRatingBox, C.Sky, 2.0, 0.20)

local heroTag = Instance.new("TextLabel")
heroTag.Size = UDim2.new(1, -12, 0, 15)
heroTag.Position = UDim2.new(0, 6, 0, 8)
heroTag.BackgroundTransparency = 1
heroTag.Font = Enum.Font.GothamBold
heroTag.Text = "MATCH RATING"
heroTag.TextColor3 = C.CocoaSoft
heroTag.TextSize = 9
heroTag.ZIndex = 10
heroTag.Parent = heroRatingBox

local heroRatingVal = Instance.new("TextLabel")
heroRatingVal.Name = "HeroRatingValue"
heroRatingVal.Size = UDim2.new(1, -12, 0, 44)
heroRatingVal.Position = UDim2.new(0, 6, 0, 24)
heroRatingVal.BackgroundTransparency = 1
heroRatingVal.Font = Enum.Font.FredokaOne
heroRatingVal.Text = "6.0"
heroRatingVal.TextColor3 = C.SkyDark
heroRatingVal.TextSize = 38
heroRatingVal.ZIndex = 10
heroRatingVal.Parent = heroRatingBox

local heroNameLbl = Instance.new("TextLabel")
heroNameLbl.Size = UDim2.new(1, -12, 0, 16)
heroNameLbl.Position = UDim2.new(0, 6, 1, -38)
heroNameLbl.BackgroundTransparency = 1
heroNameLbl.Font = Enum.Font.GothamBlack
heroNameLbl.Text = if localPlayer.DisplayName ~= "" then localPlayer.DisplayName else localPlayer.Name
heroNameLbl.TextColor3 = C.Cocoa
heroNameLbl.TextSize = 11
heroNameLbl.TextTruncate = Enum.TextTruncate.AtEnd
heroNameLbl.ZIndex = 10
heroNameLbl.Parent = heroRatingBox

local heroTeamPill = Instance.new("TextLabel")
heroTeamPill.Size = UDim2.new(0, 96, 0, 18)
heroTeamPill.AnchorPoint = Vector2.new(0.5, 1)
heroTeamPill.Position = UDim2.new(0.5, 0, 1, -6)
heroTeamPill.BackgroundColor3 = C.CreamDeep
heroTeamPill.BorderSizePixel = 0
heroTeamPill.Font = Enum.Font.GothamBlack
heroTeamPill.Text = "LOBBY"
heroTeamPill.TextColor3 = C.Cocoa
heroTeamPill.TextSize = 9
heroTeamPill.ZIndex = 10
heroTeamPill.Parent = heroRatingBox
UIStyle.addCorner(heroTeamPill, 9)

local statTileSpecs = {
	{ Key = "Goals", Label = "GOALS", Color = C.ButterDark, Col = 0, Row = 0 },
	{ Key = "Assists", Label = "ASSISTS", Color = C.SkyDark, Col = 1, Row = 0 },
	{ Key = "Passes", Label = "PASSES", Color = C.SageDark, Col = 2, Row = 0 },
	{ Key = "Shots", Label = "SHOTS (SOT)", Color = C.Peach, Col = 3, Row = 0 },
	{ Key = "Tackles", Label = "TACKLES", Color = C.SageDark, Col = 0, Row = 1 },
	{ Key = "BadPasses", Label = "BAD PASS", Color = C.CoralDark, Col = 1, Row = 1 },
	{ Key = "PossLost", Label = "POSS LOST", Color = C.CoralDark, Col = 2, Row = 1 },
	{ Key = "Rank", Label = "PITCH RANK", Color = C.ButterDark, Col = 3, Row = 1 },
}

local personalStatLabels: { [string]: TextLabel } = {}
local gridStartX = 168
local tileW = 130
local tileH = 55
local gapX = 8
local gapY = 8

for _, spec in statTileSpecs do
	local tile = Instance.new("Frame")
	tile.Name = "StatTile_" .. spec.Key
	tile.Size = UDim2.new(0, tileW, 0, tileH)
	tile.Position = UDim2.new(0, gridStartX + spec.Col * (tileW + gapX), 0, 8 + spec.Row * (tileH + gapY))
	tile.BackgroundColor3 = C.Cream
	tile.BorderSizePixel = 0
	tile.ZIndex = 9
	tile.Parent = personalCard
	UIStyle.addCorner(tile, 12)
	UIStyle.addBorder(tile, C.BorderSoft, 1.3, 0.12)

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
	vLbl.Size = UDim2.new(1, -10, 0, 28)
	vLbl.Position = UDim2.new(0, 5, 0, 21)
	vLbl.BackgroundTransparency = 1
	vLbl.Font = Enum.Font.FredokaOne
	vLbl.Text = if spec.Key == "Rank" then "-" else "0"
	vLbl.TextColor3 = C.Cocoa
	vLbl.TextSize = 21
	vLbl.ZIndex = 10
	vLbl.Parent = tile

	personalStatLabels[spec.Key] = vLbl
end

-- =============================================================================
-- 3. FULL LIVE MATCH PLAYER TABLE
-- =============================================================================
local tableBox = Instance.new("Frame")
tableBox.Name = "SquadTableBox"
tableBox.Size = UDim2.new(1, -24, 1, -228)
tableBox.Position = UDim2.new(0, 12, 0, 216)
tableBox.BackgroundColor3 = C.CreamAlt
tableBox.BorderSizePixel = 0
tableBox.ZIndex = 8
tableBox.Parent = panel
UIStyle.addCorner(tableBox, 16)
UIStyle.addBorder(tableBox, C.BorderSoft, 1.5, 0.12)

local colHeader = Instance.new("Frame")
colHeader.Name = "ColHeader"
colHeader.Size = UDim2.new(1, -16, 0, 28)
colHeader.Position = UDim2.new(0, 8, 0, 8)
colHeader.BackgroundColor3 = C.CreamDeep
colHeader.BorderSizePixel = 0
colHeader.ZIndex = 9
colHeader.Parent = tableBox
UIStyle.addCorner(colHeader, 10)

local COLUMNS = {
	{ Key = "Player", Title = "PLAYER", X = 10, W = 190, Align = Enum.TextXAlignment.Left },
	{ Key = "Team", Title = "TEAM", X = 204, W = 68, Align = Enum.TextXAlignment.Center },
	{ Key = "Goals", Title = "G", X = 278, W = 42, Align = Enum.TextXAlignment.Center },
	{ Key = "Assists", Title = "A", X = 324, W = 42, Align = Enum.TextXAlignment.Center },
	{ Key = "Passes", Title = "PAS", X = 370, W = 48, Align = Enum.TextXAlignment.Center },
	{ Key = "Shots", Title = "SHT", X = 422, W = 48, Align = Enum.TextXAlignment.Center },
	{ Key = "SOT", Title = "SOT", X = 474, W = 48, Align = Enum.TextXAlignment.Center },
	{ Key = "Tackles", Title = "TCK", X = 526, W = 48, Align = Enum.TextXAlignment.Center },
	{ Key = "Errors", Title = "ERR", X = 578, W = 52, Align = Enum.TextXAlignment.Center },
	{ Key = "Rating", Title = "RTG", X = 636, W = 60, Align = Enum.TextXAlignment.Center },
}

for _, col in COLUMNS do
	local hLbl = Instance.new("TextLabel")
	hLbl.Size = UDim2.new(0, col.W, 1, 0)
	hLbl.Position = UDim2.new(0, col.X, 0, 0)
	hLbl.BackgroundTransparency = 1
	hLbl.Font = Enum.Font.GothamBlack
	hLbl.Text = col.Title
	hLbl.TextColor3 = if col.Key == "Rating"
		then C.ButterDark
		elseif col.Key == "Errors" then C.CoralDark
		else C.CocoaSoft
	hLbl.TextSize = 10
	hLbl.TextXAlignment = col.Align
	hLbl.ZIndex = 10
	hLbl.Parent = colHeader
end

local rowsScroll = Instance.new("ScrollingFrame")
rowsScroll.Name = "PlayerRows"
rowsScroll.Size = UDim2.new(1, -16, 1, -46)
rowsScroll.Position = UDim2.new(0, 8, 0, 40)
rowsScroll.BackgroundTransparency = 1
rowsScroll.BorderSizePixel = 0
rowsScroll.ScrollBarThickness = 5
rowsScroll.ScrollBarImageColor3 = C.Border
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
emptyNotice.Font = Enum.Font.FredokaOne
emptyNotice.Text = "Step onto the pitch to track match stats!"
emptyNotice.TextColor3 = C.CocoaSoft
emptyNotice.TextSize = 15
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
		Player: Player,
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
		local inPractice = p:GetAttribute("PracticeMode") == true
		local team = if inPractice then "Practice" else ((p:GetAttribute("TeamSide") :: string?) or "Lobby")
		local onPitch = (not inPractice) and (team == "Red" or team == "Blue")
		table.insert(entries, {
			Player = p,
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
			heroTeamPill.BackgroundColor3 = C.Coral
			heroTeamPill.TextColor3 = C.White
		elseif localEntry.Team == "Blue" then
			heroTeamPill.Text = "BLUE SQUAD"
			heroTeamPill.BackgroundColor3 = C.Sky
			heroTeamPill.TextColor3 = C.White
		elseif localEntry.Team == "Practice" then
			heroTeamPill.Text = "PRACTICE"
			heroTeamPill.BackgroundColor3 = C.Sage
			heroTeamPill.TextColor3 = C.White
		else
			heroTeamPill.Text = "IN LOBBY"
			heroTeamPill.BackgroundColor3 = C.CreamDeep
			heroTeamPill.TextColor3 = C.Cocoa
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
			elseif localEntry.Team == "Practice" then "PRAC"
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
			then C.ButterSoft
			elseif idx % 2 == 1 then C.Cream
			else Color3.fromRGB(250, 244, 230)
		row.BorderSizePixel = 0
		row.LayoutOrder = idx
		row.ZIndex = 10
		row.Parent = rowsScroll
		UIStyle.addCorner(row, 10)
		if isLocal then
			UIStyle.addBorder(row, C.Butter, 1.5, 0.15)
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

		addCell(1, if isLocal then ("• " .. e.Name) else e.Name, C.Cocoa, isLocal)

		local tCol = COLUMNS[2]
		local teamBadge = Instance.new("TextLabel")
		teamBadge.Size = UDim2.new(0, 56, 0, 20)
		teamBadge.Position = UDim2.new(0, tCol.X + 6, 0.5, -10)
		teamBadge.BackgroundColor3 = if e.Team == "Red"
			then C.Coral
			elseif e.Team == "Blue" then C.Sky
			elseif e.Team == "Practice" then C.Sage
			else C.CreamDeep
		teamBadge.BorderSizePixel = 0
		teamBadge.Font = Enum.Font.GothamBlack
		teamBadge.Text = if e.Team == "Red"
			then "RED"
			elseif e.Team == "Blue" then "BLUE"
			elseif e.Team == "Practice" then "PRAC"
			else "LOBBY"
		teamBadge.TextColor3 = if (e.Team == "Red" or e.Team == "Blue" or e.Team == "Practice") then C.White else C.Cocoa
		teamBadge.TextSize = 10
		teamBadge.ZIndex = 11
		teamBadge.Parent = row
		UIStyle.addCorner(teamBadge, 10)

		local errTotal = e.BadPasses + e.PossessionLost + e.OwnGoals + e.ErrorsLeadingToGoal

		addCell(3, tostring(e.Goals), if e.Goals > 0 then C.ButterDark else C.Cocoa, e.Goals > 0)
		addCell(4, tostring(e.Assists), if e.Assists > 0 then C.SkyDark else C.Cocoa, e.Assists > 0)
		addCell(5, tostring(e.Passes), if e.Passes > 0 then C.SageDark else C.Cocoa, false)
		addCell(6, tostring(e.Shots), C.Cocoa, false)
		addCell(7, tostring(e.ShotsOnTarget), if e.ShotsOnTarget > 0 then C.Peach else C.CocoaSoft, false)
		addCell(8, tostring(e.Tackles), C.Cocoa, false)
		addCell(9, tostring(errTotal), if errTotal > 0 then C.CoralDark else C.CocoaSoft, errTotal > 0)

		local rColDef = COLUMNS[10]
		local rColor = getRatingColor(e.Rating)
		local rPill = Instance.new("TextLabel")
		rPill.Size = UDim2.new(0, 48, 0, 22)
		rPill.Position = UDim2.new(0, rColDef.X + 6, 0.5, -11)
		rPill.BackgroundColor3 = C.Cream
		rPill.BorderSizePixel = 0
		rPill.Font = Enum.Font.FredokaOne
		rPill.Text = string.format("%.1f", e.Rating)
		rPill.TextColor3 = rColor
		rPill.TextSize = 13
		rPill.ZIndex = 11
		rPill.Parent = row
		UIStyle.addCorner(rPill, 11)
		UIStyle.addBorder(rPill, rColor, 1.4, 0.28)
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
	if (now - lastRefresh) >= 0.25 then
		lastRefresh = now
		refreshStatsUI()
	end
end)
