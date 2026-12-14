--!strict
-- Section 5: Minimal Cozy "Animal Crossing" Halftime & Fulltime Match Summary Pop-Up:
-- Warm cream rounded summary card with cocoa text, pastel Coral Red & Sky Blue
-- pills, soft honey-butter MVP highlight, clean team stats & goal log, player
-- ratings table, and a cozy sage "Go to Lobby" button at fulltime.

local Players = game:GetService("Players")

local UIStyle = require(script.Parent.UIStyle)

local MatchSummaryController = {}
MatchSummaryController.__index = MatchSummaryController

local C = UIStyle.Cozy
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
		return C.Butter
	elseif rating >= 7.2 then
		return C.Sage
	elseif rating >= 6.0 then
		return C.Sky
	end
	return C.CreamDeep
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

function MatchSummaryController:_buildUI()
	local playerGui = self.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("MatchSummaryGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "MatchSummaryGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 25
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(58, 48, 38)
	backdrop.BackgroundTransparency = 0.48
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = gui

	local card = Instance.new("Frame")
	card.Name = "SummaryCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Size = UDim2.new(0, 784, 0, 566)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.BackgroundColor3 = C.Cream
	card.BorderSizePixel = 0
	card.ZIndex = 4
	card.Parent = backdrop
	UIStyle.styleCozyCard(card, 24, C.Border, 6)

	-- Header
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, -24, 0, 96)
	header.Position = UDim2.new(0, 12, 0, 12)
	header.BackgroundColor3 = C.CreamAlt
	header.BorderSizePixel = 0
	header.ZIndex = 5
	header.Parent = card
	UIStyle.addCorner(header, 18)
	UIStyle.addBorder(header, C.BorderSoft, 1.5, 0.12)

	local phaseTag = Instance.new("TextLabel")
	phaseTag.Name = "PhaseTag"
	phaseTag.Size = UDim2.new(0.60, 0, 0, 24)
	phaseTag.Position = UDim2.new(0, 18, 0, 10)
	phaseTag.BackgroundTransparency = 1
	phaseTag.Font = Enum.Font.FredokaOne
	phaseTag.TextXAlignment = Enum.TextXAlignment.Left
	phaseTag.Text = "Halftime • Changing Sides"
	phaseTag.TextColor3 = C.Cocoa
	phaseTag.TextSize = 18
	phaseTag.ZIndex = 6
	phaseTag.Parent = header

	local countdownPill = Instance.new("TextLabel")
	countdownPill.Name = "CountdownPill"
	countdownPill.Size = UDim2.new(0, 196, 0, 28)
	countdownPill.Position = UDim2.new(1, -210, 0, 10)
	countdownPill.BackgroundColor3 = C.Cream
	countdownPill.BorderSizePixel = 0
	countdownPill.Font = Enum.Font.GothamBlack
	countdownPill.Text = "2ND HALF IN 5s"
	countdownPill.TextColor3 = C.SkyDark
	countdownPill.TextSize = 12
	countdownPill.ZIndex = 6
	countdownPill.Parent = header
	UIStyle.addCorner(countdownPill, 14)
	UIStyle.addBorder(countdownPill, C.Border, 1.4, 0.12)

	local scoreRow = Instance.new("Frame")
	scoreRow.Size = UDim2.new(1, -36, 0, 44)
	scoreRow.Position = UDim2.new(0, 18, 0, 44)
	scoreRow.BackgroundTransparency = 1
	scoreRow.ZIndex = 6
	scoreRow.Parent = header

	local redPill = Instance.new("TextLabel")
	redPill.Size = UDim2.new(0, 124, 0, 34)
	redPill.Position = UDim2.new(0.5, -222, 0.5, -17)
	redPill.BackgroundColor3 = C.Coral
	redPill.BorderSizePixel = 0
	redPill.Font = Enum.Font.FredokaOne
	redPill.Text = "Red Squad"
	redPill.TextColor3 = C.White
	redPill.TextSize = 16
	redPill.ZIndex = 7
	redPill.Parent = scoreRow
	UIStyle.addCorner(redPill, 17)

	local scoreMain = Instance.new("TextLabel")
	scoreMain.Name = "ScoreMain"
	scoreMain.Size = UDim2.new(0, 176, 1, 0)
	scoreMain.Position = UDim2.new(0.5, -88, 0, 0)
	scoreMain.BackgroundTransparency = 1
	scoreMain.Font = Enum.Font.FredokaOne
	scoreMain.Text = "0  –  0"
	scoreMain.TextColor3 = C.Cocoa
	scoreMain.TextSize = 34
	scoreMain.ZIndex = 7
	scoreMain.Parent = scoreRow

	local bluePill = Instance.new("TextLabel")
	bluePill.Size = UDim2.new(0, 124, 0, 34)
	bluePill.Position = UDim2.new(0.5, 98, 0.5, -17)
	bluePill.BackgroundColor3 = C.Sky
	bluePill.BorderSizePixel = 0
	bluePill.Font = Enum.Font.FredokaOne
	bluePill.Text = "Blue Squad"
	bluePill.TextColor3 = C.White
	bluePill.TextSize = 16
	bluePill.ZIndex = 7
	bluePill.Parent = scoreRow
	UIStyle.addCorner(bluePill, 17)

	-- Left Column (MVP + Team Stats + Goals)
	local leftCol = Instance.new("Frame")
	leftCol.Size = UDim2.new(0, 264, 0, 382)
	leftCol.Position = UDim2.new(0, 16, 0, 118)
	leftCol.BackgroundColor3 = C.CreamAlt
	leftCol.BorderSizePixel = 0
	leftCol.ZIndex = 5
	leftCol.Parent = card
	UIStyle.addCorner(leftCol, 16)
	UIStyle.addBorder(leftCol, C.BorderSoft, 1.5, 0.12)

	local mvpBox = Instance.new("Frame")
	mvpBox.Name = "MVPBox"
	mvpBox.Size = UDim2.new(1, -20, 0, 62)
	mvpBox.Position = UDim2.new(0, 10, 0, 10)
	mvpBox.BackgroundColor3 = C.ButterSoft
	mvpBox.BorderSizePixel = 0
	mvpBox.ZIndex = 6
	mvpBox.Parent = leftCol
	UIStyle.addCorner(mvpBox, 14)
	UIStyle.addBorder(mvpBox, C.Butter, 1.8, 0.12)

	local mvpTitle = Instance.new("TextLabel")
	mvpTitle.Size = UDim2.new(1, -16, 0, 16)
	mvpTitle.Position = UDim2.new(0, 10, 0, 6)
	mvpTitle.BackgroundTransparency = 1
	mvpTitle.Font = Enum.Font.GothamBlack
	mvpTitle.TextXAlignment = Enum.TextXAlignment.Left
	mvpTitle.Text = "MATCH MVP"
	mvpTitle.TextColor3 = C.ButterDark
	mvpTitle.TextSize = 10
	mvpTitle.ZIndex = 7
	mvpTitle.Parent = mvpBox

	local mvpName = Instance.new("TextLabel")
	mvpName.Size = UDim2.new(1, -74, 0, 26)
	mvpName.Position = UDim2.new(0, 10, 0, 26)
	mvpName.BackgroundTransparency = 1
	mvpName.Font = Enum.Font.FredokaOne
	mvpName.TextXAlignment = Enum.TextXAlignment.Left
	mvpName.TextTruncate = Enum.TextTruncate.AtEnd
	mvpName.Text = "-"
	mvpName.TextColor3 = C.Cocoa
	mvpName.TextSize = 18
	mvpName.ZIndex = 7
	mvpName.Parent = mvpBox

	local mvpRating = Instance.new("TextLabel")
	mvpRating.Size = UDim2.new(0, 52, 0, 30)
	mvpRating.Position = UDim2.new(1, -60, 0, 20)
	mvpRating.BackgroundColor3 = C.Butter
	mvpRating.BorderSizePixel = 0
	mvpRating.Font = Enum.Font.FredokaOne
	mvpRating.Text = "6.0"
	mvpRating.TextColor3 = C.Cocoa
	mvpRating.TextSize = 16
	mvpRating.ZIndex = 7
	mvpRating.Parent = mvpBox
	UIStyle.addCorner(mvpRating, 12)

	local statsHeader = Instance.new("TextLabel")
	statsHeader.Size = UDim2.new(1, -20, 0, 18)
	statsHeader.Position = UDim2.new(0, 12, 0, 82)
	statsHeader.BackgroundTransparency = 1
	statsHeader.Font = Enum.Font.GothamBlack
	statsHeader.TextXAlignment = Enum.TextXAlignment.Left
	statsHeader.Text = "TEAM STATS"
	statsHeader.TextColor3 = C.CocoaSoft
	statsHeader.TextSize = 11
	statsHeader.ZIndex = 6
	statsHeader.Parent = leftCol

	local function makeStatRow(yPos: number, labelStr: string): (TextLabel, TextLabel)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -20, 0, 25)
		row.Position = UDim2.new(0, 10, 0, yPos)
		row.BackgroundColor3 = C.Cream
		row.BorderSizePixel = 0
		row.ZIndex = 6
		row.Parent = leftCol
		UIStyle.addCorner(row, 10)

		local leftVal = Instance.new("TextLabel")
		leftVal.Size = UDim2.new(0.28, 0, 1, 0)
		leftVal.BackgroundTransparency = 1
		leftVal.Font = Enum.Font.FredokaOne
		leftVal.Text = "0"
		leftVal.TextColor3 = C.CoralDark
		leftVal.TextSize = 15
		leftVal.ZIndex = 7
		leftVal.Parent = row

		local midLbl = Instance.new("TextLabel")
		midLbl.Size = UDim2.new(0.44, 0, 1, 0)
		midLbl.Position = UDim2.new(0.28, 0, 0, 0)
		midLbl.BackgroundTransparency = 1
		midLbl.Font = Enum.Font.GothamBold
		midLbl.Text = labelStr
		midLbl.TextColor3 = C.CocoaSoft
		midLbl.TextSize = 10
		midLbl.ZIndex = 7
		midLbl.Parent = row

		local rightVal = Instance.new("TextLabel")
		rightVal.Size = UDim2.new(0.28, 0, 1, 0)
		rightVal.Position = UDim2.new(0.72, 0, 0, 0)
		rightVal.BackgroundTransparency = 1
		rightVal.Font = Enum.Font.FredokaOne
		rightVal.Text = "0"
		rightVal.TextColor3 = C.SkyDark
		rightVal.TextSize = 15
		rightVal.ZIndex = 7
		rightVal.Parent = row

		return leftVal, rightVal
	end

	local redShotsLbl, blueShotsLbl = makeStatRow(104, "SHOTS")
	local redTacklesLbl, blueTacklesLbl = makeStatRow(133, "TACKLES")
	local redTouchesLbl, blueTouchesLbl = makeStatRow(162, "TOUCHES")

	local goalsHeader = Instance.new("TextLabel")
	goalsHeader.Size = UDim2.new(1, -20, 0, 18)
	goalsHeader.Position = UDim2.new(0, 12, 0, 198)
	goalsHeader.BackgroundTransparency = 1
	goalsHeader.Font = Enum.Font.GothamBlack
	goalsHeader.TextXAlignment = Enum.TextXAlignment.Left
	goalsHeader.Text = "GOALS"
	goalsHeader.TextColor3 = C.CocoaSoft
	goalsHeader.TextSize = 11
	goalsHeader.ZIndex = 6
	goalsHeader.Parent = leftCol

	local noGoalsLbl = Instance.new("TextLabel")
	noGoalsLbl.Size = UDim2.new(1, -20, 0, 28)
	noGoalsLbl.Position = UDim2.new(0, 10, 0, 222)
	noGoalsLbl.BackgroundTransparency = 1
	noGoalsLbl.Font = Enum.Font.GothamBold
	noGoalsLbl.Text = "No goals scored yet"
	noGoalsLbl.TextColor3 = C.CocoaSoft
	noGoalsLbl.TextSize = 12
	noGoalsLbl.ZIndex = 6
	noGoalsLbl.Parent = leftCol

	local goalRows: { TextLabel } = table.create(MAX_GOAL_ROWS)
	for i = 1, MAX_GOAL_ROWS do
		local gl = Instance.new("TextLabel")
		gl.Size = UDim2.new(1, -20, 0, 22)
		gl.Position = UDim2.new(0, 10, 0, 220 + (i - 1) * 25)
		gl.BackgroundColor3 = C.Cream
		gl.BorderSizePixel = 0
		gl.Font = Enum.Font.GothamBold
		gl.TextXAlignment = Enum.TextXAlignment.Left
		gl.TextTruncate = Enum.TextTruncate.AtEnd
		gl.Text = ""
		gl.TextColor3 = C.Cocoa
		gl.TextSize = 11
		gl.Visible = false
		gl.ZIndex = 6
		gl.Parent = leftCol
		UIStyle.addCorner(gl, 8)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.Parent = gl
		goalRows[i] = gl
	end

	-- Right Column (Player Ratings Table)
	local rightCol = Instance.new("Frame")
	rightCol.Size = UDim2.new(0, 476, 0, 382)
	rightCol.Position = UDim2.new(0, 292, 0, 118)
	rightCol.BackgroundColor3 = C.CreamAlt
	rightCol.BorderSizePixel = 0
	rightCol.ZIndex = 5
	rightCol.Parent = card
	UIStyle.addCorner(rightCol, 16)
	UIStyle.addBorder(rightCol, C.BorderSoft, 1.5, 0.12)

	local ratingsTitle = Instance.new("TextLabel")
	ratingsTitle.Size = UDim2.new(1, -20, 0, 20)
	ratingsTitle.Position = UDim2.new(0, 12, 0, 10)
	ratingsTitle.BackgroundTransparency = 1
	ratingsTitle.Font = Enum.Font.GothamBlack
	ratingsTitle.TextXAlignment = Enum.TextXAlignment.Left
	ratingsTitle.Text = "PLAYER RATINGS"
	ratingsTitle.TextColor3 = C.CocoaSoft
	ratingsTitle.TextSize = 11
	ratingsTitle.ZIndex = 6
	ratingsTitle.Parent = rightCol

	local tblHeader = Instance.new("Frame")
	tblHeader.Size = UDim2.new(1, -20, 0, 24)
	tblHeader.Position = UDim2.new(0, 10, 0, 34)
	tblHeader.BackgroundColor3 = C.CreamDeep
	tblHeader.BorderSizePixel = 0
	tblHeader.ZIndex = 6
	tblHeader.Parent = rightCol
	UIStyle.addCorner(tblHeader, 10)

	local function addColHeader(txt: string, xPos: number, width: number, align: Enum.TextXAlignment)
		local h = Instance.new("TextLabel")
		h.Size = UDim2.new(0, width, 1, 0)
		h.Position = UDim2.new(0, xPos, 0, 0)
		h.BackgroundTransparency = 1
		h.Font = Enum.Font.GothamBlack
		h.TextXAlignment = align
		h.Text = txt
		h.TextColor3 = C.CocoaSoft
		h.TextSize = 10
		h.ZIndex = 7
		h.Parent = tblHeader
	end

	addColHeader("#", 6, 24, Enum.TextXAlignment.Center)
	addColHeader("PLAYER", 34, 154, Enum.TextXAlignment.Left)
	addColHeader("SIDE", 190, 56, Enum.TextXAlignment.Center)
	addColHeader("G", 250, 32, Enum.TextXAlignment.Center)
	addColHeader("A", 284, 32, Enum.TextXAlignment.Center)
	addColHeader("SH", 318, 32, Enum.TextXAlignment.Center)
	addColHeader("TK", 352, 32, Enum.TextXAlignment.Center)
	addColHeader("RTG", 390, 54, Enum.TextXAlignment.Center)

	local ratingRows: { RatingRowUI } = table.create(MAX_RATING_ROWS)
	for i = 1, MAX_RATING_ROWS do
		local rf = Instance.new("Frame")
		rf.Size = UDim2.new(1, -20, 0, 34)
		rf.Position = UDim2.new(0, 10, 0, 64 + (i - 1) * 38)
		rf.BackgroundColor3 = if i % 2 == 1 then C.Cream else Color3.fromRGB(251, 245, 232)
		rf.BorderSizePixel = 0
		rf.Visible = false
		rf.ZIndex = 6
		rf.Parent = rightCol
		UIStyle.addCorner(rf, 10)

		local rankLbl = Instance.new("TextLabel")
		rankLbl.Size = UDim2.new(0, 24, 1, 0)
		rankLbl.Position = UDim2.new(0, 6, 0, 0)
		rankLbl.BackgroundTransparency = 1
		rankLbl.Font = Enum.Font.GothamBlack
		rankLbl.Text = tostring(i)
		rankLbl.TextColor3 = if i == 1 then C.ButterDark else C.CocoaSoft
		rankLbl.TextSize = 12
		rankLbl.ZIndex = 7
		rankLbl.Parent = rf

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(0, 154, 1, 0)
		nameLbl.Position = UDim2.new(0, 34, 0, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Text = ""
		nameLbl.TextColor3 = C.Cocoa
		nameLbl.TextSize = 12
		nameLbl.ZIndex = 7
		nameLbl.Parent = rf

		local teamBadge = Instance.new("TextLabel")
		teamBadge.Size = UDim2.new(0, 52, 0, 20)
		teamBadge.Position = UDim2.new(0, 192, 0.5, -10)
		teamBadge.BackgroundColor3 = C.Sky
		teamBadge.BorderSizePixel = 0
		teamBadge.Font = Enum.Font.GothamBlack
		teamBadge.Text = "BLUE"
		teamBadge.TextColor3 = C.White
		teamBadge.TextSize = 9
		teamBadge.ZIndex = 7
		teamBadge.Parent = rf
		UIStyle.addCorner(teamBadge, 10)

		local function makeNumCol(xPos: number): TextLabel
			local l = Instance.new("TextLabel")
			l.Size = UDim2.new(0, 32, 1, 0)
			l.Position = UDim2.new(0, xPos, 0, 0)
			l.BackgroundTransparency = 1
			l.Font = Enum.Font.GothamBold
			l.Text = "0"
			l.TextColor3 = C.Cocoa
			l.TextSize = 12
			l.ZIndex = 7
			l.Parent = rf
			return l
		end

		local gLbl = makeNumCol(250)
		local aLbl = makeNumCol(284)
		local shLbl = makeNumCol(318)
		local tkLbl = makeNumCol(352)

		local rtgBadge = Instance.new("TextLabel")
		rtgBadge.Size = UDim2.new(0, 48, 0, 22)
		rtgBadge.Position = UDim2.new(0, 393, 0.5, -11)
		rtgBadge.BackgroundColor3 = C.Sky
		rtgBadge.BorderSizePixel = 0
		rtgBadge.Font = Enum.Font.FredokaOne
		rtgBadge.Text = "6.0"
		rtgBadge.TextColor3 = C.Cocoa
		rtgBadge.TextSize = 13
		rtgBadge.ZIndex = 7
		rtgBadge.Parent = rf
		UIStyle.addCorner(rtgBadge, 11)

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

	-- Footer
	local footer = Instance.new("Frame")
	footer.Size = UDim2.new(1, -36, 0, 48)
	footer.Position = UDim2.new(0, 18, 1, -56)
	footer.BackgroundTransparency = 1
	footer.ZIndex = 5
	footer.Parent = card

	local footerHint = Instance.new("TextLabel")
	footerHint.Size = UDim2.new(0.62, 0, 1, 0)
	footerHint.BackgroundTransparency = 1
	footerHint.Font = Enum.Font.GothamBold
	footerHint.TextXAlignment = Enum.TextXAlignment.Left
	footerHint.Text = "Sides swap automatically for the second half"
	footerHint.TextColor3 = C.CocoaSoft
	footerHint.TextSize = 12
	footerHint.ZIndex = 6
	footerHint.Parent = footer

	local goToLobbyBtn = Instance.new("TextButton")
	goToLobbyBtn.Name = "GoToLobbyButton"
	goToLobbyBtn.Size = UDim2.new(0, 196, 0, 40)
	goToLobbyBtn.Position = UDim2.new(1, -196, 0.5, -20)
	goToLobbyBtn.BackgroundColor3 = C.Sage
	goToLobbyBtn.BorderSizePixel = 0
	goToLobbyBtn.AutoButtonColor = true
	goToLobbyBtn.Font = Enum.Font.FredokaOne
	goToLobbyBtn.Text = "Go to Lobby"
	goToLobbyBtn.TextColor3 = C.White
	goToLobbyBtn.TextSize = 16
	goToLobbyBtn.Visible = false
	goToLobbyBtn.ZIndex = 7
	goToLobbyBtn.Parent = footer
	UIStyle.addCorner(goToLobbyBtn, 20)
	UIStyle.addBorder(goToLobbyBtn, C.SageDark, 1.6, 0.25)
	UIStyle.addCozyShadow(goToLobbyBtn, 20, 3, 0.82)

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
	local isFulltime = (payload.phase == "Fulltime")
	local redScore = tonumber(payload.redScore) or 0
	local blueScore = tonumber(payload.blueScore) or 0
	local countdown = math.max(0, tonumber(payload.countdown) or 0)
	local winnerText = if typeof(payload.winnerText) == "string" then payload.winnerText else "DRAW"

	self.ScoreMain.Text = string.format("%d  –  %d", redScore, blueScore)

	if isFulltime then
		self.PhaseTag.Text = string.format("Fulltime • %s", winnerText)
		self.CountdownPill.Text = string.format("NEXT MATCH IN %ds", countdown)
		self.MVPTitle.Text = "MATCH MVP"
		self.FooterHint.Text = "Stay on the pitch for the next match or head back to the lobby"
		self.GoToLobbyButton.Visible = true
		if self.CameraController then
			if self.CameraController.setCursorUnlocked then
				self.CameraController:setCursorUnlocked(true)
			elseif self.CameraController.setMouseLock then
				self.CameraController:setMouseLock(false)
			end
		end
	else
		self.PhaseTag.Text = "Halftime • Changing Sides"
		self.CountdownPill.Text = string.format("2ND HALF IN %ds", countdown)
		self.MVPTitle.Text = "1ST HALF LEADER"
		self.FooterHint.Text = "Teams & goalkeepers swap ends for the second half"
		self.GoToLobbyButton.Visible = false
	end

	local mvp = payload.mvp
	if typeof(mvp) == "table" then
		self.MVPName.Text = tostring(mvp.Name or "-")
		self.MVPRating.Text = string.format("%.1f", tonumber(mvp.Rating) or 6.0)
	else
		self.MVPName.Text = "-"
		self.MVPRating.Text = "6.0"
	end

	local tStats = payload.teamStats
	if typeof(tStats) == "table" then
		self.RedShots.Text = tostring(tStats.redShots or 0)
		self.BlueShots.Text = tostring(tStats.blueShots or 0)
		self.RedTackles.Text = tostring(tStats.redTackles or 0)
		self.BlueTackles.Text = tostring(tStats.blueTackles or 0)
		self.RedTouches.Text = tostring(tStats.redTouches or 0)
		self.BlueTouches.Text = tostring(tStats.blueTouches or 0)
	end

	local goalLog = if typeof(payload.goalLog) == "table" then payload.goalLog else {}
	self.NoGoalsLabel.Visible = (#goalLog == 0)
	for i = 1, MAX_GOAL_ROWS do
		local gRow = self.GoalRows[i]
		local gData = goalLog[i]
		if typeof(gData) == "table" then
			local ogTag = if gData.IsOwnGoal then " (OG)" else ""
			local astTag = if typeof(gData.AssistName) == "string" and gData.AssistName ~= ""
				then ("  [A: " .. gData.AssistName .. "]")
				else ""
			local ydTag = if typeof(gData.ShotYards) == "number" and gData.ShotYards > 0
				then string.format(" (%dyd)", gData.ShotYards)
				else ""
			gRow.Text = string.format(
				"%s  %s%s%s%s",
				tostring(gData.ClockText or ""),
				tostring(gData.ScorerName or ""),
				ogTag,
				ydTag,
				astTag
			)
			gRow.TextColor3 = if gData.ScoringTeam == "Red" then C.CoralDark else C.SkyDark
			gRow.Visible = true
		else
			gRow.Visible = false
		end
	end

	local ratings = if typeof(payload.ratings) == "table" then payload.ratings else {}
	for i = 1, MAX_RATING_ROWS do
		local ui = self.RatingRows[i]
		local row = ratings[i]
		if typeof(row) == "table" then
			ui.NameLabel.Text = tostring(row.Name or "")
			local tSide = tostring(row.Team or "Lobby")
			ui.TeamBadge.Text = string.upper(tSide)
			if tSide == "Red" then
				ui.TeamBadge.BackgroundColor3 = C.Coral
				ui.TeamBadge.TextColor3 = C.White
			elseif tSide == "Blue" then
				ui.TeamBadge.BackgroundColor3 = C.Sky
				ui.TeamBadge.TextColor3 = C.White
			else
				ui.TeamBadge.BackgroundColor3 = C.CreamDeep
				ui.TeamBadge.TextColor3 = C.Cocoa
			end
			ui.GoalsLabel.Text = tostring(row.Goals or 0)
			ui.AssistsLabel.Text = tostring(row.Assists or 0)
			ui.ShotsLabel.Text = tostring(row.Shots or 0)
			ui.TacklesLabel.Text = tostring(row.Tackles or 0)
			local rVal = tonumber(row.Rating) or 6.0
			ui.RatingBadge.Text = string.format("%.1f", rVal)
			ui.RatingBadge.BackgroundColor3 = ratingColor(rVal)
			ui.Frame.Visible = true
		else
			ui.Frame.Visible = false
		end
	end

	self.IsVisible = true
	self.Backdrop.Visible = true
end

function MatchSummaryController:hideOverlay()
	if not self.IsVisible then
		return
	end
	self.IsVisible = false
	self.Backdrop.Visible = false
	if self.CameraController and self.CameraController.setCursorUnlocked then
		self.CameraController:setCursorUnlocked(false)
	end
end

return MatchSummaryController
