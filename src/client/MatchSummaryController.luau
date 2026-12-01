--!strict
-- Client Halftime (5s) & Fulltime Match Stats / Goals / Player Ratings Screen.
-- Displays:
-- - Halftime (5s): Halftime score, Changing Sides notice, countdown to 2nd half,
--   team stats comparison, goal scorers log (with shot distance in yds), and
--   live 1.0–10.0 player ratings
-- - Fulltime (after 5:00): Winner banner, MVP highlight card, full goal scorers
--   log, team stats, player ratings table, cursor unlock, and prominent
--   "GO TO LOBBY" button (plus countdown to next match for players staying)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local MatchSummaryController = {}
MatchSummaryController.__index = MatchSummaryController

local MAX_RATING_ROWS = 8
local MAX_GOAL_ROWS = 6

type RatingRowUI = {
	Frame: Frame,
	RankLabel: TextLabel,
	NameLabel: TextLabel,
	TeamBadge: TextLabel,
	GoalsLabel: TextLabel,
	AssistsLabel: TextLabel,
	ShotsLabel: TextLabel,
	TacklesLabel: TextLabel,
	RatingBadge: TextLabel,
}

local function ratingColor(rating: number): Color3
	if rating >= 8.5 then
		return Color3.fromRGB(246, 198, 48)
	elseif rating >= 7.2 then
		return Color3.fromRGB(66, 206, 134)
	elseif rating >= 6.0 then
		return Color3.fromRGB(78, 152, 246)
	end
	return Color3.fromRGB(142, 154, 176)
end

function MatchSummaryController.new(
	matchStateRemote: RemoteEvent,
	lobbyActionRemote: RemoteEvent,
	cameraController: any
)
	local self = setmetatable({}, MatchSummaryController)

	self.MatchStateRemote = matchStateRemote
	self.LobbyActionRemote = lobbyActionRemote
	self.CameraController = cameraController
	self.LocalPlayer = Players.LocalPlayer

	self.IsVisible = false
	self.CurrentPhase = ""
	self.UnlockedCursorForFulltime = false

	self:_buildUI()

	matchStateRemote.OnClientEvent:Connect(function(kind: any, payload: any)
		if kind == "Overlay" and typeof(payload) == "table" then
			self:showOverlay(payload)
		elseif kind == "HideOverlay" then
			self:hideOverlay()
		end
	end)

	return self
end

function MatchSummaryController:_isInLobby(): boolean
	return self.LocalPlayer:GetAttribute("InLobby") == true
end

function MatchSummaryController:_buildUI()
	local cfg = Config.Lobby
	local playerGui = self.LocalPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild("MatchSummaryGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "MatchSummaryGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 40
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(8, 12, 18)
	backdrop.BackgroundTransparency = 0.26
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = gui

	local card = Instance.new("Frame")
	card.Name = "SummaryCard"
	card.Size = UDim2.new(0, 780, 0, 560)
	card.Position = UDim2.new(0.5, -390, 0.5, -280)
	card.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	card.BorderSizePixel = 0
	card.Parent = backdrop
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 16)
	local cardStroke = Instance.new("UIStroke")
	cardStroke.Color = Color3.fromRGB(68, 80, 102)
	cardStroke.Thickness = 2
	cardStroke.Parent = card

	-- Top Header Band
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 96)
	header.BackgroundColor3 = Color3.fromRGB(22, 27, 38)
	header.BorderSizePixel = 0
	header.Parent = card
	Instance.new("UICorner", header).CornerRadius = UDim.new(0, 16)

	local phaseTag = Instance.new("TextLabel")
	phaseTag.Name = "PhaseTag"
	phaseTag.Size = UDim2.new(0.55, 0, 0, 24)
	phaseTag.Position = UDim2.new(0, 24, 0, 12)
	phaseTag.BackgroundTransparency = 1
	phaseTag.Font = Enum.Font.GothamBlack
	phaseTag.TextXAlignment = Enum.TextXAlignment.Left
	phaseTag.Text = "HALFTIME  •  CHANGING SIDES"
	phaseTag.TextColor3 = Color3.fromRGB(246, 206, 74)
	phaseTag.TextSize = 15
	phaseTag.Parent = header

	local countdownPill = Instance.new("TextLabel")
	countdownPill.Name = "CountdownPill"
	countdownPill.Size = UDim2.new(0, 210, 0, 28)
	countdownPill.Position = UDim2.new(1, -234, 0, 12)
	countdownPill.BackgroundColor3 = Color3.fromRGB(14, 18, 26)
	countdownPill.BorderSizePixel = 0
	countdownPill.Font = Enum.Font.GothamBold
	countdownPill.Text = "2ND HALF IN 5s"
	countdownPill.TextColor3 = Color3.fromRGB(224, 234, 248)
	countdownPill.TextSize = 13
	countdownPill.Parent = header
	Instance.new("UICorner", countdownPill).CornerRadius = UDim.new(0, 8)

	-- Big Centered Score Row inside Header
	local scoreRow = Instance.new("Frame")
	scoreRow.Size = UDim2.new(1, -48, 0, 44)
	scoreRow.Position = UDim2.new(0, 24, 0, 44)
	scoreRow.BackgroundTransparency = 1
	scoreRow.Parent = header

	local redPill = Instance.new("TextLabel")
	redPill.Size = UDim2.new(0, 120, 0, 36)
	redPill.Position = UDim2.new(0.5, -220, 0.5, -18)
	redPill.BackgroundColor3 = cfg.RedColor
	redPill.BorderSizePixel = 0
	redPill.Font = Enum.Font.GothamBlack
	redPill.Text = "RED SQUAD"
	redPill.TextColor3 = Color3.fromRGB(255, 255, 255)
	redPill.TextSize = 15
	redPill.Parent = scoreRow
	Instance.new("UICorner", redPill).CornerRadius = UDim.new(0, 8)

	local scoreMain = Instance.new("TextLabel")
	scoreMain.Name = "ScoreMain"
	scoreMain.Size = UDim2.new(0, 180, 1, 0)
	scoreMain.Position = UDim2.new(0.5, -90, 0, 0)
	scoreMain.BackgroundTransparency = 1
	scoreMain.Font = Enum.Font.GothamBlack
	scoreMain.Text = "0  -  0"
	scoreMain.TextColor3 = Color3.fromRGB(250, 252, 255)
	scoreMain.TextSize = 34
	scoreMain.Parent = scoreRow

	local bluePill = Instance.new("TextLabel")
	bluePill.Size = UDim2.new(0, 120, 0, 36)
	bluePill.Position = UDim2.new(0.5, 100, 0.5, -18)
	bluePill.BackgroundColor3 = cfg.BlueColor
	bluePill.BorderSizePixel = 0
	bluePill.Font = Enum.Font.GothamBlack
	bluePill.Text = "BLUE SQUAD"
	bluePill.TextColor3 = Color3.fromRGB(255, 255, 255)
	bluePill.TextSize = 15
	bluePill.Parent = scoreRow
	Instance.new("UICorner", bluePill).CornerRadius = UDim.new(0, 8)

	-- Middle Split: Left = Goals & Team Stats | Right = Player Ratings
	local leftCol = Instance.new("Frame")
	leftCol.Size = UDim2.new(0, 260, 0, 382)
	leftCol.Position = UDim2.new(0, 20, 0, 108)
	leftCol.BackgroundColor3 = Color3.fromRGB(20, 25, 35)
	leftCol.BorderSizePixel = 0
	leftCol.Parent = card
	Instance.new("UICorner", leftCol).CornerRadius = UDim.new(0, 12)

	-- MVP Card (visible on Fulltime, or top performer at Halftime)
	local mvpBox = Instance.new("Frame")
	mvpBox.Name = "MVPBox"
	mvpBox.Size = UDim2.new(1, -20, 0, 62)
	mvpBox.Position = UDim2.new(0, 10, 0, 10)
	mvpBox.BackgroundColor3 = Color3.fromRGB(34, 30, 22)
	mvpBox.BorderSizePixel = 0
	mvpBox.Parent = leftCol
	Instance.new("UICorner", mvpBox).CornerRadius = UDim.new(0, 10)
	local mvpStroke = Instance.new("UIStroke")
	mvpStroke.Color = Color3.fromRGB(246, 198, 48)
	mvpStroke.Thickness = 1.5
	mvpStroke.Parent = mvpBox

	local mvpTitle = Instance.new("TextLabel")
	mvpTitle.Size = UDim2.new(1, -16, 0, 18)
	mvpTitle.Position = UDim2.new(0, 10, 0, 6)
	mvpTitle.BackgroundTransparency = 1
	mvpTitle.Font = Enum.Font.GothamBlack
	mvpTitle.TextXAlignment = Enum.TextXAlignment.Left
	mvpTitle.Text = "★  MATCH MVP"
	mvpTitle.TextColor3 = Color3.fromRGB(246, 206, 74)
	mvpTitle.TextSize = 11
	mvpTitle.Parent = mvpBox

	local mvpName = Instance.new("TextLabel")
	mvpName.Size = UDim2.new(1, -76, 0, 28)
	mvpName.Position = UDim2.new(0, 10, 0, 26)
	mvpName.BackgroundTransparency = 1
	mvpName.Font = Enum.Font.GothamBlack
	mvpName.TextXAlignment = Enum.TextXAlignment.Left
	mvpName.TextTruncate = Enum.TextTruncate.AtEnd
	mvpName.Text = "-"
	mvpName.TextColor3 = Color3.fromRGB(248, 250, 254)
	mvpName.TextSize = 17
	mvpName.Parent = mvpBox

	local mvpRating = Instance.new("TextLabel")
	mvpRating.Size = UDim2.new(0, 52, 0, 30)
	mvpRating.Position = UDim2.new(1, -62, 0, 22)
	mvpRating.BackgroundColor3 = Color3.fromRGB(246, 198, 48)
	mvpRating.BorderSizePixel = 0
	mvpRating.Font = Enum.Font.GothamBlack
	mvpRating.Text = "6.0"
	mvpRating.TextColor3 = Color3.fromRGB(16, 20, 28)
	mvpRating.TextSize = 16
	mvpRating.Parent = mvpBox
	Instance.new("UICorner", mvpRating).CornerRadius = UDim.new(0, 7)

	-- Team Stats Strip
	local statsHeader = Instance.new("TextLabel")
	statsHeader.Size = UDim2.new(1, -20, 0, 20)
	statsHeader.Position = UDim2.new(0, 10, 0, 82)
	statsHeader.BackgroundTransparency = 1
	statsHeader.Font = Enum.Font.GothamBlack
	statsHeader.TextXAlignment = Enum.TextXAlignment.Left
	statsHeader.Text = "TEAM STATS"
	statsHeader.TextColor3 = Color3.fromRGB(164, 178, 202)
	statsHeader.TextSize = 12
	statsHeader.Parent = leftCol

	local function makeStatRow(yPos: number, labelStr: string): (TextLabel, TextLabel)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -20, 0, 24)
		row.Position = UDim2.new(0, 10, 0, yPos)
		row.BackgroundColor3 = Color3.fromRGB(26, 32, 44)
		row.BorderSizePixel = 0
		row.Parent = leftCol
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

		local leftVal = Instance.new("TextLabel")
		leftVal.Size = UDim2.new(0.28, 0, 1, 0)
		leftVal.BackgroundTransparency = 1
		leftVal.Font = Enum.Font.GothamBlack
		leftVal.Text = "0"
		leftVal.TextColor3 = cfg.RedAccent
		leftVal.TextSize = 14
		leftVal.Parent = row

		local midLbl = Instance.new("TextLabel")
		midLbl.Size = UDim2.new(0.44, 0, 1, 0)
		midLbl.Position = UDim2.new(0.28, 0, 0, 0)
		midLbl.BackgroundTransparency = 1
		midLbl.Font = Enum.Font.GothamBold
		midLbl.Text = labelStr
		midLbl.TextColor3 = Color3.fromRGB(186, 198, 218)
		midLbl.TextSize = 11
		midLbl.Parent = row

		local rightVal = Instance.new("TextLabel")
		rightVal.Size = UDim2.new(0.28, 0, 1, 0)
		rightVal.Position = UDim2.new(0.72, 0, 0, 0)
		rightVal.BackgroundTransparency = 1
		rightVal.Font = Enum.Font.GothamBlack
		rightVal.Text = "0"
		rightVal.TextColor3 = cfg.BlueAccent
		rightVal.TextSize = 14
		rightVal.Parent = row

		return leftVal, rightVal
	end

	local redShotsLbl, blueShotsLbl = makeStatRow(106, "SHOTS")
	local redTacklesLbl, blueTacklesLbl = makeStatRow(134, "TACKLES")
	local redTouchesLbl, blueTouchesLbl = makeStatRow(162, "TOUCHES")

	-- Goals Log
	local goalsHeader = Instance.new("TextLabel")
	goalsHeader.Size = UDim2.new(1, -20, 0, 20)
	goalsHeader.Position = UDim2.new(0, 10, 0, 198)
	goalsHeader.BackgroundTransparency = 1
	goalsHeader.Font = Enum.Font.GothamBlack
	goalsHeader.TextXAlignment = Enum.TextXAlignment.Left
	goalsHeader.Text = "GOALS"
	goalsHeader.TextColor3 = Color3.fromRGB(164, 178, 202)
	goalsHeader.TextSize = 12
	goalsHeader.Parent = leftCol

	local noGoalsLbl = Instance.new("TextLabel")
	noGoalsLbl.Size = UDim2.new(1, -20, 0, 28)
	noGoalsLbl.Position = UDim2.new(0, 10, 0, 224)
	noGoalsLbl.BackgroundTransparency = 1
	noGoalsLbl.Font = Enum.Font.GothamBold
	noGoalsLbl.Text = "NO GOALS SCORED YET"
	noGoalsLbl.TextColor3 = Color3.fromRGB(118, 132, 154)
	noGoalsLbl.TextSize = 12
	noGoalsLbl.Parent = leftCol

	local goalRows: { TextLabel } = table.create(MAX_GOAL_ROWS)
	for i = 1, MAX_GOAL_ROWS do
		local gl = Instance.new("TextLabel")
		gl.Size = UDim2.new(1, -20, 0, 22)
		gl.Position = UDim2.new(0, 10, 0, 222 + (i - 1) * 25)
		gl.BackgroundColor3 = Color3.fromRGB(26, 32, 44)
		gl.BorderSizePixel = 0
		gl.Font = Enum.Font.GothamBold
		gl.TextXAlignment = Enum.TextXAlignment.Left
		gl.TextTruncate = Enum.TextTruncate.AtEnd
		gl.Text = ""
		gl.TextColor3 = Color3.fromRGB(238, 244, 252)
		gl.TextSize = 11
		gl.Visible = false
		gl.Parent = leftCol
		Instance.new("UICorner", gl).CornerRadius = UDim.new(0, 5)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.Parent = gl
		goalRows[i] = gl
	end

	-- Right Column: Player Ratings Table
	local rightCol = Instance.new("Frame")
	rightCol.Size = UDim2.new(0, 466, 0, 382)
	rightCol.Position = UDim2.new(0, 294, 0, 108)
	rightCol.BackgroundColor3 = Color3.fromRGB(20, 25, 35)
	rightCol.BorderSizePixel = 0
	rightCol.Parent = card
	Instance.new("UICorner", rightCol).CornerRadius = UDim.new(0, 12)

	local ratingsTitle = Instance.new("TextLabel")
	ratingsTitle.Size = UDim2.new(1, -20, 0, 22)
	ratingsTitle.Position = UDim2.new(0, 12, 0, 10)
	ratingsTitle.BackgroundTransparency = 1
	ratingsTitle.Font = Enum.Font.GothamBlack
	ratingsTitle.TextXAlignment = Enum.TextXAlignment.Left
	ratingsTitle.Text = "PLAYER RATINGS"
	ratingsTitle.TextColor3 = Color3.fromRGB(164, 178, 202)
	ratingsTitle.TextSize = 12
	ratingsTitle.Parent = rightCol

	local tblHeader = Instance.new("Frame")
	tblHeader.Size = UDim2.new(1, -20, 0, 24)
	tblHeader.Position = UDim2.new(0, 10, 0, 34)
	tblHeader.BackgroundColor3 = Color3.fromRGB(26, 32, 44)
	tblHeader.BorderSizePixel = 0
	tblHeader.Parent = rightCol
	Instance.new("UICorner", tblHeader).CornerRadius = UDim.new(0, 6)

	local function addColHeader(txt: string, xPos: number, width: number, align: Enum.TextXAlignment)
		local h = Instance.new("TextLabel")
		h.Size = UDim2.new(0, width, 1, 0)
		h.Position = UDim2.new(0, xPos, 0, 0)
		h.BackgroundTransparency = 1
		h.Font = Enum.Font.GothamBold
		h.TextXAlignment = align
		h.Text = txt
		h.TextColor3 = Color3.fromRGB(148, 162, 186)
		h.TextSize = 11
		h.Parent = tblHeader
	end

	addColHeader("#", 6, 24, Enum.TextXAlignment.Center)
	addColHeader("PLAYER", 34, 152, Enum.TextXAlignment.Left)
	addColHeader("SIDE", 188, 56, Enum.TextXAlignment.Center)
	addColHeader("G", 248, 32, Enum.TextXAlignment.Center)
	addColHeader("A", 282, 32, Enum.TextXAlignment.Center)
	addColHeader("SH", 316, 32, Enum.TextXAlignment.Center)
	addColHeader("TK", 350, 32, Enum.TextXAlignment.Center)
	addColHeader("RTG", 386, 54, Enum.TextXAlignment.Center)

	local ratingRows: { RatingRowUI } = table.create(MAX_RATING_ROWS)
	for i = 1, MAX_RATING_ROWS do
		local rf = Instance.new("Frame")
		rf.Size = UDim2.new(1, -20, 0, 34)
		rf.Position = UDim2.new(0, 10, 0, 64 + (i - 1) * 38)
		rf.BackgroundColor3 = if i % 2 == 1 then Color3.fromRGB(24, 30, 42) else Color3.fromRGB(20, 25, 36)
		rf.BorderSizePixel = 0
		rf.Visible = false
		rf.Parent = rightCol
		Instance.new("UICorner", rf).CornerRadius = UDim.new(0, 7)

		local rankLbl = Instance.new("TextLabel")
		rankLbl.Size = UDim2.new(0, 24, 1, 0)
		rankLbl.Position = UDim2.new(0, 6, 0, 0)
		rankLbl.BackgroundTransparency = 1
		rankLbl.Font = Enum.Font.GothamBold
		rankLbl.Text = tostring(i)
		rankLbl.TextColor3 = Color3.fromRGB(142, 156, 180)
		rankLbl.TextSize = 13
		rankLbl.Parent = rf

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(0, 152, 1, 0)
		nameLbl.Position = UDim2.new(0, 34, 0, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Text = ""
		nameLbl.TextColor3 = Color3.fromRGB(244, 248, 254)
		nameLbl.TextSize = 13
		nameLbl.Parent = rf

		local teamBadge = Instance.new("TextLabel")
		teamBadge.Size = UDim2.new(0, 52, 0, 20)
		teamBadge.Position = UDim2.new(0, 190, 0.5, -10)
		teamBadge.BackgroundColor3 = cfg.BlueColor
		teamBadge.BorderSizePixel = 0
		teamBadge.Font = Enum.Font.GothamBlack
		teamBadge.Text = "BLUE"
		teamBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
		teamBadge.TextSize = 10
		teamBadge.Parent = rf
		Instance.new("UICorner", teamBadge).CornerRadius = UDim.new(0, 5)

		local function makeNumCol(xPos: number): TextLabel
			local l = Instance.new("TextLabel")
			l.Size = UDim2.new(0, 32, 1, 0)
			l.Position = UDim2.new(0, xPos, 0, 0)
			l.BackgroundTransparency = 1
			l.Font = Enum.Font.GothamBold
			l.Text = "0"
			l.TextColor3 = Color3.fromRGB(216, 226, 242)
			l.TextSize = 13
			l.Parent = rf
			return l
		end

		local gLbl = makeNumCol(248)
		local aLbl = makeNumCol(282)
		local shLbl = makeNumCol(316)
		local tkLbl = makeNumCol(350)

		local rtgBadge = Instance.new("TextLabel")
		rtgBadge.Size = UDim2.new(0, 48, 0, 24)
		rtgBadge.Position = UDim2.new(0, 389, 0.5, -12)
		rtgBadge.BackgroundColor3 = Color3.fromRGB(78, 152, 246)
		rtgBadge.BorderSizePixel = 0
		rtgBadge.Font = Enum.Font.GothamBlack
		rtgBadge.Text = "6.0"
		rtgBadge.TextColor3 = Color3.fromRGB(16, 20, 28)
		rtgBadge.TextSize = 13
		rtgBadge.Parent = rf
		Instance.new("UICorner", rtgBadge).CornerRadius = UDim.new(0, 6)

		ratingRows[i] = {
			Frame = rf,
			RankLabel = rankLbl,
			NameLabel = nameLbl,
			TeamBadge = teamBadge,
			GoalsLabel = gLbl,
			AssistsLabel = aLbl,
			ShotsLabel = shLbl,
			TacklesLabel = tkLbl,
			RatingBadge = rtgBadge,
		}
	end

	-- Footer Bar: Status hint + prominent "GO TO LOBBY" button on Fulltime
	local footer = Instance.new("Frame")
	footer.Size = UDim2.new(1, -40, 0, 48)
	footer.Position = UDim2.new(0, 20, 1, -60)
	footer.BackgroundTransparency = 1
	footer.Parent = card

	local footerHint = Instance.new("TextLabel")
	footerHint.Name = "FooterHint"
	footerHint.Size = UDim2.new(0.62, 0, 1, 0)
	footerHint.BackgroundTransparency = 1
	footerHint.Font = Enum.Font.GothamBold
	footerHint.TextXAlignment = Enum.TextXAlignment.Left
	footerHint.Text = "SIDES SWAP AUTOMATICALLY FOR THE SECOND HALF"
	footerHint.TextColor3 = Color3.fromRGB(156, 170, 194)
	footerHint.TextSize = 13
	footerHint.Parent = footer

	local goToLobbyBtn = Instance.new("TextButton")
	goToLobbyBtn.Name = "GoToLobbyButton"
	goToLobbyBtn.Size = UDim2.new(0, 210, 0, 42)
	goToLobbyBtn.Position = UDim2.new(1, -210, 0.5, -21)
	goToLobbyBtn.BackgroundColor3 = Color3.fromRGB(52, 168, 102)
	goToLobbyBtn.BorderSizePixel = 0
	goToLobbyBtn.AutoButtonColor = true
	goToLobbyBtn.Font = Enum.Font.GothamBlack
	goToLobbyBtn.Text = "GO TO LOBBY"
	goToLobbyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	goToLobbyBtn.TextSize = 16
	goToLobbyBtn.Visible = false
	goToLobbyBtn.Parent = footer
	Instance.new("UICorner", goToLobbyBtn).CornerRadius = UDim.new(0, 10)

	goToLobbyBtn.MouseButton1Click:Connect(function()
		self.LobbyActionRemote:FireServer("ExitToLobby", {})
		self:hideOverlay()
	end)

	self.Gui = gui
	self.Backdrop = backdrop
	self.PhaseTag = phaseTag
	self.CountdownPill = countdownPill
	self.ScoreMain = scoreMain
	self.MVPTitle = mvpTitle
	self.MVPName = mvpName
	self.MVPRating = mvpRating
	self.RedShots = redShotsLbl
	self.BlueShots = blueShotsLbl
	self.RedTackles = redTacklesLbl
	self.BlueTackles = blueTacklesLbl
	self.RedTouches = redTouchesLbl
	self.BlueTouches = blueTouchesLbl
	self.NoGoalsLabel = noGoalsLbl
	self.GoalRows = goalRows
	self.RatingRows = ratingRows
	self.FooterHint = footerHint
	self.GoToLobbyButton = goToLobbyBtn
end

function MatchSummaryController:showOverlay(payload: { [string]: any })
	if self:_isInLobby() then
		self:hideOverlay()
		return
	end

	local cfg = Config.Lobby
	local phase = (payload.phase :: string?) or "Halftime"
	local isFulltime = (phase == "Fulltime")
	local redScore = (payload.redScore :: number?) or 0
	local blueScore = (payload.blueScore :: number?) or 0
	local countdown = (payload.countdown :: number?) or 0
	local winnerText = (payload.winnerText :: string?) or "DRAW"

	self.CurrentPhase = phase
	self.IsVisible = true
	self.Backdrop.Visible = true

	self.ScoreMain.Text = string.format("%d  -  %d", redScore, blueScore)

	if isFulltime then
		self.PhaseTag.Text = string.format("FULLTIME  •  %s", winnerText)
		self.CountdownPill.Text = string.format("NEXT MATCH IN %ds", countdown)
		self.MVPTitle.Text = "★  MATCH MVP"
		self.FooterHint.Text = "STAY ON PITCH FOR NEXT MATCH OR RETURN TO DRESSING ROOM"
		self.GoToLobbyButton.Visible = true

		if not self.UnlockedCursorForFulltime and self.CameraController then
			self.UnlockedCursorForFulltime = true
			self.CameraController:setMouseLocked(false)
		end
	else
		self.PhaseTag.Text = "HALFTIME  •  CHANGING SIDES"
		self.CountdownPill.Text = string.format("2ND HALF IN %ds", countdown)
		self.MVPTitle.Text = "★  1ST HALF LEADER"
		self.FooterHint.Text = "TEAMS & GOALKEEPERS SWAP ENDS FOR THE SECOND HALF"
		self.GoToLobbyButton.Visible = false
	end

	local mvp = payload.mvp
	if typeof(mvp) == "table" then
		local rVal = (mvp.Rating :: number?) or 6.0
		self.MVPName.Text = (mvp.Name :: string?) or "-"
		self.MVPRating.Text = string.format("%.1f", rVal)
		self.MVPRating.BackgroundColor3 = ratingColor(rVal)
	else
		self.MVPName.Text = "NO PLAYERS"
		self.MVPRating.Text = "-"
		self.MVPRating.BackgroundColor3 = Color3.fromRGB(92, 104, 126)
	end

	local ts = payload.teamStats
	if typeof(ts) == "table" then
		self.RedShots.Text = tostring(ts.redShots or 0)
		self.BlueShots.Text = tostring(ts.blueShots or 0)
		self.RedTackles.Text = tostring(ts.redTackles or 0)
		self.BlueTackles.Text = tostring(ts.blueTackles or 0)
		self.RedTouches.Text = tostring(ts.redTouches or 0)
		self.BlueTouches.Text = tostring(ts.blueTouches or 0)
	end

	local goals = if typeof(payload.goals) == "table" then payload.goals else {}
	self.NoGoalsLabel.Visible = (#goals == 0)
	local startGoalIdx = math.max(1, #goals - MAX_GOAL_ROWS + 1)
	for i = 1, MAX_GOAL_ROWS do
		local gRow = self.GoalRows[i]
		local gData = goals[startGoalIdx + i - 1]
		if gData then
			local teamTag = if gData.ScoringTeam == "Red" then "[RED]" else "[BLUE]"
			local ogTag = if gData.IsOwnGoal then " (OG)" else ""
			local ydsTag = if typeof(gData.ShotYards) == "number"
				then string.format(" • %.1f yds", gData.ShotYards)
				else ""
			local astTag = if gData.AssistName then (" • A: " .. tostring(gData.AssistName)) else ""
			gRow.Text = string.format(
				"%s %s%s (%s %s%s)%s",
				teamTag,
				tostring(gData.ScorerName or ""),
				ogTag,
				tostring(gData.HalfLabel or ""),
				tostring(gData.ClockText or ""),
				ydsTag,
				astTag
			)
			gRow.TextColor3 = if gData.ScoringTeam == "Red"
				then Color3.fromRGB(255, 194, 198)
				else Color3.fromRGB(190, 220, 255)
			gRow.Visible = true
		else
			gRow.Visible = false
		end
	end

	local ratings = if typeof(payload.ratings) == "table" then payload.ratings else {}
	for i = 1, MAX_RATING_ROWS do
		local ui = self.RatingRows[i]
		local row = ratings[i]
		if row then
			ui.Frame.Visible = true
			ui.RankLabel.Text = tostring(i)
			ui.NameLabel.Text = tostring(row.Name or "")
			local tSide = tostring(row.Team or "Lobby")
			ui.TeamBadge.Text = string.upper(tSide)
			if tSide == "Red" then
				ui.TeamBadge.BackgroundColor3 = cfg.RedColor
			elseif tSide == "Blue" then
				ui.TeamBadge.BackgroundColor3 = cfg.BlueColor
			else
				ui.TeamBadge.BackgroundColor3 = Color3.fromRGB(64, 74, 92)
			end
			ui.GoalsLabel.Text = tostring(row.Goals or 0)
			ui.AssistsLabel.Text = tostring(row.Assists or 0)
			ui.ShotsLabel.Text = tostring(row.Shots or 0)
			ui.TacklesLabel.Text = tostring(row.Tackles or 0)
			local rNum = (row.Rating :: number?) or 6.0
			ui.RatingBadge.Text = string.format("%.1f", rNum)
			ui.RatingBadge.BackgroundColor3 = ratingColor(rNum)
		else
			ui.Frame.Visible = false
		end
	end
end

function MatchSummaryController:hideOverlay()
	if not self.IsVisible then
		return
	end
	self.IsVisible = false
	self.CurrentPhase = ""
	self.Backdrop.Visible = false

	if self.UnlockedCursorForFulltime and self.CameraController then
		self.UnlockedCursorForFulltime = false
		self.CameraController:setMouseLocked(true)
	end
end

return MatchSummaryController
