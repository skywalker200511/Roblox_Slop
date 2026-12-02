--!strict
-- Client Halftime (5s) & Fulltime Match Stats / Goals / Player Ratings Screen
-- Upgraded with vibrant arcade borders, soft glow halos, and playful "slop" styling (Tasks 7–9).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local UIStyle = require(script.Parent.UIStyle)

local MatchSummaryController = {}
MatchSummaryController.__index = MatchSummaryController

local P = UIStyle.Palette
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
		return P.Gold
	elseif rating >= 7.2 then
		return P.Lime
	elseif rating >= 6.0 then
		return P.SkyBlue
	end
	return Color3.fromRGB(162, 174, 204)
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
	backdrop.BackgroundColor3 = Color3.fromRGB(12, 8, 28)
	backdrop.BackgroundTransparency = 0.24
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = gui

	local card = Instance.new("Frame")
	card.Name = "SummaryCard"
	card.Size = UDim2.new(0, 796, 0, 574)
	card.Position = UDim2.new(0.5, -398, 0.5, -287)
	card.BackgroundColor3 = P.BgDark
	card.BorderSizePixel = 0
	card.ZIndex = 4
	card.Parent = backdrop
	UIStyle.addCorner(card, 18)
	UIStyle.addGradient(card, Color3.fromRGB(36, 24, 78), Color3.fromRGB(18, 14, 42), 115)
	UIStyle.addBorder(card, P.Cyan, 2.8)
	UIStyle.addSoftGlow(card, P.Purple, 18, 8, 0.76)
	UIStyle.addSlopShadow(card, 18, 7)

	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 98)
	header.BackgroundColor3 = Color3.fromRGB(48, 30, 98)
	header.BorderSizePixel = 0
	header.ZIndex = 5
	header.Parent = card
	UIStyle.addCorner(header, 18)
	UIStyle.addGradient(header, Color3.fromRGB(64, 38, 128), Color3.fromRGB(34, 22, 74), 90)
	UIStyle.addTopGloss(header, 18, 4)

	local phaseTag = Instance.new("TextLabel")
	phaseTag.Name = "PhaseTag"
	phaseTag.Size = UDim2.new(0.58, 0, 0, 26)
	phaseTag.Position = UDim2.new(0, 24, 0, 12)
	phaseTag.BackgroundTransparency = 1
	phaseTag.Font = Enum.Font.GothamBlack
	phaseTag.TextXAlignment = Enum.TextXAlignment.Left
	phaseTag.Text = "★ HALFTIME  •  CHANGING SIDES"
	phaseTag.TextColor3 = P.Gold
	phaseTag.TextSize = 16
	phaseTag.ZIndex = 6
	phaseTag.Parent = header
	UIStyle.addTextOutline(phaseTag, P.InkDark, 1.8)

	local countdownPill = Instance.new("TextLabel")
	countdownPill.Name = "CountdownPill"
	countdownPill.Size = UDim2.new(0, 214, 0, 28)
	countdownPill.Position = UDim2.new(1, -238, 0, 12)
	countdownPill.BackgroundColor3 = P.BgDark
	countdownPill.BorderSizePixel = 0
	countdownPill.Font = Enum.Font.GothamBlack
	countdownPill.Text = "2ND HALF IN 5s"
	countdownPill.TextColor3 = P.Cyan
	countdownPill.TextSize = 13
	countdownPill.ZIndex = 6
	countdownPill.Parent = header
	UIStyle.addCorner(countdownPill, 9)
	UIStyle.addBorder(countdownPill, P.Cyan, 1.6, 0.15)

	local scoreRow = Instance.new("Frame")
	scoreRow.Size = UDim2.new(1, -48, 0, 46)
	scoreRow.Position = UDim2.new(0, 24, 0, 44)
	scoreRow.BackgroundTransparency = 1
	scoreRow.ZIndex = 6
	scoreRow.Parent = header

	local redPill = Instance.new("TextLabel")
	redPill.Size = UDim2.new(0, 126, 0, 38)
	redPill.Position = UDim2.new(0.5, -228, 0.5, -19)
	redPill.BackgroundColor3 = Color3.fromRGB(244, 78, 102)
	redPill.BorderSizePixel = 0
	redPill.Font = Enum.Font.GothamBlack
	redPill.Text = "RED SQUAD"
	redPill.TextColor3 = Color3.fromRGB(255, 255, 255)
	redPill.TextSize = 15
	redPill.Rotation = -1.2
	redPill.ZIndex = 7
	redPill.Parent = scoreRow
	UIStyle.addCorner(redPill, 10)
	UIStyle.addBorder(redPill, Color3.fromRGB(255, 178, 190), 1.8)
	UIStyle.addTextOutline(redPill, Color3.fromRGB(92, 16, 30), 1.6)

	local scoreMain = Instance.new("TextLabel")
	scoreMain.Name = "ScoreMain"
	scoreMain.Size = UDim2.new(0, 184, 1, 0)
	scoreMain.Position = UDim2.new(0.5, -92, 0, 0)
	scoreMain.BackgroundTransparency = 1
	scoreMain.Font = Enum.Font.GothamBlack
	scoreMain.Text = "0  -  0"
	scoreMain.TextColor3 = P.Text
	scoreMain.TextSize = 36
	scoreMain.ZIndex = 7
	scoreMain.Parent = scoreRow
	UIStyle.addTextOutline(scoreMain, P.InkDark, 2.6)

	local bluePill = Instance.new("TextLabel")
	bluePill.Size = UDim2.new(0, 126, 0, 38)
	bluePill.Position = UDim2.new(0.5, 102, 0.5, -19)
	bluePill.BackgroundColor3 = Color3.fromRGB(68, 162, 255)
	bluePill.BorderSizePixel = 0
	bluePill.Font = Enum.Font.GothamBlack
	bluePill.Text = "BLUE SQUAD"
	bluePill.TextColor3 = Color3.fromRGB(255, 255, 255)
	bluePill.TextSize = 15
	bluePill.Rotation = 1.2
	bluePill.ZIndex = 7
	bluePill.Parent = scoreRow
	UIStyle.addCorner(bluePill, 10)
	UIStyle.addBorder(bluePill, Color3.fromRGB(168, 224, 255), 1.8)
	UIStyle.addTextOutline(bluePill, Color3.fromRGB(14, 44, 96), 1.6)

	local leftCol = Instance.new("Frame")
	leftCol.Size = UDim2.new(0, 268, 0, 392)
	leftCol.Position = UDim2.new(0, 20, 0, 110)
	leftCol.BackgroundColor3 = Color3.fromRGB(30, 22, 62)
	leftCol.BorderSizePixel = 0
	leftCol.ZIndex = 5
	leftCol.Parent = card
	UIStyle.addCorner(leftCol, 13)
	UIStyle.addBorder(leftCol, P.Purple, 1.8, 0.18)

	local mvpBox = Instance.new("Frame")
	mvpBox.Name = "MVPBox"
	mvpBox.Size = UDim2.new(1, -20, 0, 64)
	mvpBox.Position = UDim2.new(0, 10, 0, 10)
	mvpBox.BackgroundColor3 = Color3.fromRGB(66, 44, 24)
	mvpBox.BorderSizePixel = 0
	mvpBox.Rotation = -0.8
	mvpBox.ZIndex = 6
	mvpBox.Parent = leftCol
	UIStyle.addCorner(mvpBox, 11)
	UIStyle.addGradient(mvpBox, Color3.fromRGB(86, 56, 22), Color3.fromRGB(48, 30, 24), 90)
	UIStyle.addBorder(mvpBox, P.Gold, 2.2)
	UIStyle.addSoftGlow(mvpBox, P.Gold, 11, 4, 0.80)

	local mvpTitle = Instance.new("TextLabel")
	mvpTitle.Size = UDim2.new(1, -16, 0, 18)
	mvpTitle.Position = UDim2.new(0, 10, 0, 6)
	mvpTitle.BackgroundTransparency = 1
	mvpTitle.Font = Enum.Font.GothamBlack
	mvpTitle.TextXAlignment = Enum.TextXAlignment.Left
	mvpTitle.Text = "★  MATCH MVP"
	mvpTitle.TextColor3 = P.Gold
	mvpTitle.TextSize = 11
	mvpTitle.ZIndex = 7
	mvpTitle.Parent = mvpBox

	local mvpName = Instance.new("TextLabel")
	mvpName.Size = UDim2.new(1, -76, 0, 28)
	mvpName.Position = UDim2.new(0, 10, 0, 28)
	mvpName.BackgroundTransparency = 1
	mvpName.Font = Enum.Font.GothamBlack
	mvpName.TextXAlignment = Enum.TextXAlignment.Left
	mvpName.TextTruncate = Enum.TextTruncate.AtEnd
	mvpName.Text = "-"
	mvpName.TextColor3 = P.Text
	mvpName.TextSize = 17
	mvpName.ZIndex = 7
	mvpName.Parent = mvpBox
	UIStyle.addTextOutline(mvpName, P.InkDark, 1.5)

	local mvpRating = Instance.new("TextLabel")
	mvpRating.Size = UDim2.new(0, 54, 0, 32)
	mvpRating.Position = UDim2.new(1, -64, 0, 22)
	mvpRating.BackgroundColor3 = P.Gold
	mvpRating.BorderSizePixel = 0
	mvpRating.Font = Enum.Font.GothamBlack
	mvpRating.Text = "6.0"
	mvpRating.TextColor3 = P.InkDark
	mvpRating.TextSize = 16
	mvpRating.ZIndex = 7
	mvpRating.Parent = mvpBox
	UIStyle.addCorner(mvpRating, 8)
	UIStyle.addBorder(mvpRating, Color3.fromRGB(255, 246, 198), 1.5)

	local statsHeader = Instance.new("TextLabel")
	statsHeader.Size = UDim2.new(1, -20, 0, 20)
	statsHeader.Position = UDim2.new(0, 10, 0, 84)
	statsHeader.BackgroundTransparency = 1
	statsHeader.Font = Enum.Font.GothamBlack
	statsHeader.TextXAlignment = Enum.TextXAlignment.Left
	statsHeader.Text = "TEAM STATS"
	statsHeader.TextColor3 = P.Cyan
	statsHeader.TextSize = 12
	statsHeader.ZIndex = 6
	statsHeader.Parent = leftCol

	local function makeStatRow(yPos: number, labelStr: string): (TextLabel, TextLabel)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -20, 0, 25)
		row.Position = UDim2.new(0, 10, 0, yPos)
		row.BackgroundColor3 = P.Panel
		row.BorderSizePixel = 0
		row.ZIndex = 6
		row.Parent = leftCol
		UIStyle.addCorner(row, 7)
		UIStyle.addBorder(row, Color3.fromRGB(82, 68, 134), 1.0, 0.35)

		local leftVal = Instance.new("TextLabel")
		leftVal.Size = UDim2.new(0.28, 0, 1, 0)
		leftVal.BackgroundTransparency = 1
		leftVal.Font = Enum.Font.GothamBlack
		leftVal.Text = "0"
		leftVal.TextColor3 = Color3.fromRGB(255, 146, 162)
		leftVal.TextSize = 14
		leftVal.ZIndex = 7
		leftVal.Parent = row

		local midLbl = Instance.new("TextLabel")
		midLbl.Size = UDim2.new(0.44, 0, 1, 0)
		midLbl.Position = UDim2.new(0.28, 0, 0, 0)
		midLbl.BackgroundTransparency = 1
		midLbl.Font = Enum.Font.GothamBold
		midLbl.Text = labelStr
		midLbl.TextColor3 = P.Muted
		midLbl.TextSize = 11
		midLbl.ZIndex = 7
		midLbl.Parent = row

		local rightVal = Instance.new("TextLabel")
		rightVal.Size = UDim2.new(0.28, 0, 1, 0)
		rightVal.Position = UDim2.new(0.72, 0, 0, 0)
		rightVal.BackgroundTransparency = 1
		rightVal.Font = Enum.Font.GothamBlack
		rightVal.Text = "0"
		rightVal.TextColor3 = Color3.fromRGB(132, 206, 255)
		rightVal.TextSize = 14
		rightVal.ZIndex = 7
		rightVal.Parent = row

		return leftVal, rightVal
	end

	local redShotsLbl, blueShotsLbl = makeStatRow(108, "SHOTS")
	local redTacklesLbl, blueTacklesLbl = makeStatRow(137, "TACKLES")
	local redTouchesLbl, blueTouchesLbl = makeStatRow(166, "TOUCHES")

	local goalsHeader = Instance.new("TextLabel")
	goalsHeader.Size = UDim2.new(1, -20, 0, 20)
	goalsHeader.Position = UDim2.new(0, 10, 0, 202)
	goalsHeader.BackgroundTransparency = 1
	goalsHeader.Font = Enum.Font.GothamBlack
	goalsHeader.TextXAlignment = Enum.TextXAlignment.Left
	goalsHeader.Text = "GOALS"
	goalsHeader.TextColor3 = P.Pink
	goalsHeader.TextSize = 12
	goalsHeader.ZIndex = 6
	goalsHeader.Parent = leftCol

	local noGoalsLbl = Instance.new("TextLabel")
	noGoalsLbl.Size = UDim2.new(1, -20, 0, 28)
	noGoalsLbl.Position = UDim2.new(0, 10, 0, 228)
	noGoalsLbl.BackgroundTransparency = 1
	noGoalsLbl.Font = Enum.Font.GothamBold
	noGoalsLbl.Text = "NO GOALS SCORED YET"
	noGoalsLbl.TextColor3 = P.Muted
	noGoalsLbl.TextSize = 12
	noGoalsLbl.ZIndex = 6
	noGoalsLbl.Parent = leftCol

	local goalRows: { TextLabel } = table.create(MAX_GOAL_ROWS)
	for i = 1, MAX_GOAL_ROWS do
		local gl = Instance.new("TextLabel")
		gl.Size = UDim2.new(1, -20, 0, 22)
		gl.Position = UDim2.new(0, 10, 0, 226 + (i - 1) * 25)
		gl.BackgroundColor3 = P.Panel
		gl.BorderSizePixel = 0
		gl.Font = Enum.Font.GothamBold
		gl.TextXAlignment = Enum.TextXAlignment.Left
		gl.TextTruncate = Enum.TextTruncate.AtEnd
		gl.Text = ""
		gl.TextColor3 = P.Text
		gl.TextSize = 11
		gl.Visible = false
		gl.ZIndex = 6
		gl.Parent = leftCol
		UIStyle.addCorner(gl, 6)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.Parent = gl
		goalRows[i] = gl
	end

	local rightCol = Instance.new("Frame")
	rightCol.Size = UDim2.new(0, 474, 0, 392)
	rightCol.Position = UDim2.new(0, 302, 0, 110)
	rightCol.BackgroundColor3 = Color3.fromRGB(30, 22, 62)
	rightCol.BorderSizePixel = 0
	rightCol.ZIndex = 5
	rightCol.Parent = card
	UIStyle.addCorner(rightCol, 13)
	UIStyle.addBorder(rightCol, P.Purple, 1.8, 0.18)

	local ratingsTitle = Instance.new("TextLabel")
	ratingsTitle.Size = UDim2.new(1, -20, 0, 22)
	ratingsTitle.Position = UDim2.new(0, 12, 0, 10)
	ratingsTitle.BackgroundTransparency = 1
	ratingsTitle.Font = Enum.Font.GothamBlack
	ratingsTitle.TextXAlignment = Enum.TextXAlignment.Left
	ratingsTitle.Text = "PLAYER RATINGS"
	ratingsTitle.TextColor3 = P.Gold
	ratingsTitle.TextSize = 12
	ratingsTitle.ZIndex = 6
	ratingsTitle.Parent = rightCol

	local tblHeader = Instance.new("Frame")
	tblHeader.Size = UDim2.new(1, -20, 0, 24)
	tblHeader.Position = UDim2.new(0, 10, 0, 34)
	tblHeader.BackgroundColor3 = P.PanelBright
	tblHeader.BorderSizePixel = 0
	tblHeader.ZIndex = 6
	tblHeader.Parent = rightCol
	UIStyle.addCorner(tblHeader, 7)

	local function addColHeader(txt: string, xPos: number, width: number, align: Enum.TextXAlignment)
		local h = Instance.new("TextLabel")
		h.Size = UDim2.new(0, width, 1, 0)
		h.Position = UDim2.new(0, xPos, 0, 0)
		h.BackgroundTransparency = 1
		h.Font = Enum.Font.GothamBlack
		h.TextXAlignment = align
		h.Text = txt
		h.TextColor3 = P.Cyan
		h.TextSize = 11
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
		rf.Size = UDim2.new(1, -20, 0, 35)
		rf.Position = UDim2.new(0, 10, 0, 64 + (i - 1) * 39)
		rf.BackgroundColor3 = if i % 2 == 1 then P.Panel else Color3.fromRGB(36, 28, 72)
		rf.BorderSizePixel = 0
		rf.Visible = false
		rf.ZIndex = 6
		rf.Parent = rightCol
		UIStyle.addCorner(rf, 8)
		UIStyle.addBorder(rf, Color3.fromRGB(84, 68, 138), 1.0, 0.45)

		local rankLbl = Instance.new("TextLabel")
		rankLbl.Size = UDim2.new(0, 24, 1, 0)
		rankLbl.Position = UDim2.new(0, 6, 0, 0)
		rankLbl.BackgroundTransparency = 1
		rankLbl.Font = Enum.Font.GothamBlack
		rankLbl.Text = tostring(i)
		rankLbl.TextColor3 = if i == 1 then P.Gold else P.Muted
		rankLbl.TextSize = 13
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
		nameLbl.TextColor3 = P.Text
		nameLbl.TextSize = 13
		nameLbl.ZIndex = 7
		nameLbl.Parent = rf

		local teamBadge = Instance.new("TextLabel")
		teamBadge.Size = UDim2.new(0, 52, 0, 21)
		teamBadge.Position = UDim2.new(0, 192, 0.5, -10)
		teamBadge.BackgroundColor3 = cfg.BlueColor
		teamBadge.BorderSizePixel = 0
		teamBadge.Font = Enum.Font.GothamBlack
		teamBadge.Text = "BLUE"
		teamBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
		teamBadge.TextSize = 10
		teamBadge.ZIndex = 7
		teamBadge.Parent = rf
		UIStyle.addCorner(teamBadge, 6)

		local function makeNumCol(xPos: number): TextLabel
			local l = Instance.new("TextLabel")
			l.Size = UDim2.new(0, 32, 1, 0)
			l.Position = UDim2.new(0, xPos, 0, 0)
			l.BackgroundTransparency = 1
			l.Font = Enum.Font.GothamBold
			l.Text = "0"
			l.TextColor3 = P.Text
			l.TextSize = 13
			l.ZIndex = 7
			l.Parent = rf
			return l
		end

		local gLbl = makeNumCol(250)
		local aLbl = makeNumCol(284)
		local shLbl = makeNumCol(318)
		local tkLbl = makeNumCol(352)

		local rtgBadge = Instance.new("TextLabel")
		rtgBadge.Size = UDim2.new(0, 50, 0, 24)
		rtgBadge.Position = UDim2.new(0, 392, 0.5, -12)
		rtgBadge.BackgroundColor3 = cfg.BlueColor
		rtgBadge.BorderSizePixel = 0
		rtgBadge.Font = Enum.Font.GothamBlack
		rtgBadge.Text = "6.0"
		rtgBadge.TextColor3 = P.InkDark
		rtgBadge.TextSize = 13
		rtgBadge.ZIndex = 7
		rtgBadge.Parent = rf
		UIStyle.addCorner(rtgBadge, 7)
		UIStyle.addBorder(rtgBadge, Color3.fromRGB(255, 255, 255), 1.2, 0.45)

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

	local footer = Instance.new("Frame")
	footer.Size = UDim2.new(1, -40, 0, 50)
	footer.Position = UDim2.new(0, 20, 1, -60)
	footer.BackgroundTransparency = 1
	footer.ZIndex = 5
	footer.Parent = card

	local footerHint = Instance.new("TextLabel")
	footerHint.Name = "FooterHint"
	footerHint.Size = UDim2.new(0.62, 0, 1, 0)
	footerHint.BackgroundTransparency = 1
	footerHint.Font = Enum.Font.GothamBold
	footerHint.TextXAlignment = Enum.TextXAlignment.Left
	footerHint.Text = "SIDES SWAP AUTOMATICALLY FOR THE SECOND HALF"
	footerHint.TextColor3 = P.Muted
	footerHint.TextSize = 13
	footerHint.ZIndex = 6
	footerHint.Parent = footer

	local goToLobbyBtn = Instance.new("TextButton")
	goToLobbyBtn.Name = "GoToLobbyButton"
	goToLobbyBtn.Size = UDim2.new(0, 220, 0, 44)
	goToLobbyBtn.Position = UDim2.new(1, -220, 0.5, -22)
	goToLobbyBtn.BackgroundColor3 = Color3.fromRGB(64, 214, 128)
	goToLobbyBtn.BorderSizePixel = 0
	goToLobbyBtn.AutoButtonColor = true
	goToLobbyBtn.Font = Enum.Font.GothamBlack
	goToLobbyBtn.Text = "GO TO LOBBY ▶"
	goToLobbyBtn.TextColor3 = P.InkDark
	goToLobbyBtn.TextSize = 16
	goToLobbyBtn.Visible = false
	goToLobbyBtn.ZIndex = 7
	goToLobbyBtn.Parent = footer
	UIStyle.addCorner(goToLobbyBtn, 12)
	UIStyle.addGradient(goToLobbyBtn, P.Lime, Color3.fromRGB(48, 184, 112), 90)
	UIStyle.addBorder(goToLobbyBtn, Color3.fromRGB(214, 255, 228), 2.0)
	UIStyle.addSoftGlow(goToLobbyBtn, P.Lime, 12, 4, 0.80)
	UIStyle.addSlopShadow(goToLobbyBtn, 12, 3)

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
		self.PhaseTag.Text = string.format("★ FULLTIME  •  %s", winnerText)
		self.CountdownPill.Text = string.format("NEXT MATCH IN %ds", countdown)
		self.MVPTitle.Text = "★  MATCH MVP"
		self.FooterHint.Text = "STAY ON PITCH FOR NEXT MATCH OR RETURN TO DRESSING ROOM"
		self.GoToLobbyButton.Visible = true

		if not self.UnlockedCursorForFulltime and self.CameraController then
			self.UnlockedCursorForFulltime = true
			self.CameraController:setMouseLocked(false)
		end
	else
		self.PhaseTag.Text = "★ HALFTIME  •  CHANGING SIDES"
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
				then Color3.fromRGB(255, 166, 180)
				else Color3.fromRGB(152, 214, 255)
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
				ui.TeamBadge.BackgroundColor3 = Color3.fromRGB(76, 66, 118)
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
