--!strict
-- Grey & Wood Circular Center Table with Single Large Angled Player Info Screen:
-- Builds the centerpiece table on the central dais with Slate/Concrete/Wood
-- textures, soft Red/Blue base trims, one large widescreen angled tactical
-- display facing the spawn area (+Z), and full solid collisions across the
-- pedestal, tabletop, and console assembly (Lobby Polish Task 6).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local LobbyCenterTable = {}
LobbyCenterTable.__index = LobbyCenterTable

export type PlayerInfoEntry = {
	Name: string,
	Team: string, -- "Red" | "Blue" | "Lobby"
	Goals: number,
	Touches: number,
}

type RowWidgets = {
	Container: Frame,
	NameLabel: TextLabel,
	StatusBadge: TextLabel,
	GoalsLabel: TextLabel,
	TouchesLabel: TextLabel,
}

type ScreenHandle = {
	ScoreLabel: TextLabel,
	TimerLabel: TextLabel,
	OnlineLabel: TextLabel,
	RedCountLabel: TextLabel,
	LobbyCountLabel: TextLabel,
	BlueCountLabel: TextLabel,
	EmptyLabel: TextLabel,
	Rows: { RowWidgets },
}

local MAX_DISPLAY_ROWS = 8

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	CanQuery: boolean?,
	Shape: Enum.PartType?,
	Parent: Instance,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Size = props.Size
	p.Anchored = true
	p.Color = props.Color
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Reflectance = 0
	p.Transparency = props.Transparency or 0
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	p.CanQuery = if props.CanQuery ~= nil then props.CanQuery else true
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then
		p.Shape = props.Shape
	end
	p.CFrame = props.CFrame
	p.Parent = props.Parent
	return p
end

local function createScreenGui(screenPart: BasePart): ScreenHandle
	local cfg = Config.Lobby

	local gui = Instance.new("SurfaceGui")
	gui.Name = "PlayerInfoGui_Main"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(1024, 576)
	gui.LightInfluence = 0.65
	gui.Brightness = 0.90
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.Parent = screenPart

	local root = Instance.new("Frame")
	root.Name = "Root"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(54, 60, 72)
	root.BorderSizePixel = 0
	root.Parent = gui

	local rootStroke = Instance.new("UIStroke")
	rootStroke.Color = Color3.fromRGB(142, 150, 166)
	rootStroke.Thickness = 4
	rootStroke.Parent = root

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 76)
	header.BackgroundColor3 = Color3.fromRGB(42, 48, 58)
	header.BorderSizePixel = 0
	header.Parent = root

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.30, 0, 1, 0)
	title.Position = UDim2.new(0, 26, 0, 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "MATCHDAY HUB"
	title.TextColor3 = Color3.fromRGB(236, 240, 248)
	title.TextSize = 30
	title.Parent = header

	local matchPill = Instance.new("Frame")
	matchPill.Size = UDim2.new(0, 380, 0, 50)
	matchPill.Position = UDim2.new(0.5, -190, 0.5, -25)
	matchPill.BackgroundColor3 = Color3.fromRGB(32, 37, 46)
	matchPill.BorderSizePixel = 0
	matchPill.Parent = header
	local mpCorner = Instance.new("UICorner")
	mpCorner.CornerRadius = UDim.new(0, 12)
	mpCorner.Parent = matchPill
	local mpStroke = Instance.new("UIStroke")
	mpStroke.Color = Color3.fromRGB(122, 130, 144)
	mpStroke.Thickness = 2
	mpStroke.Parent = matchPill

	local scoreLabel = Instance.new("TextLabel")
	scoreLabel.Size = UDim2.new(0.64, 0, 1, 0)
	scoreLabel.Position = UDim2.new(0.03, 0, 0, 0)
	scoreLabel.BackgroundTransparency = 1
	scoreLabel.Font = Enum.Font.GothamBlack
	scoreLabel.Text = "RED 0  -  0 BLUE"
	scoreLabel.TextColor3 = Color3.fromRGB(240, 244, 250)
	scoreLabel.TextSize = 23
	scoreLabel.Parent = matchPill

	local timerLabel = Instance.new("TextLabel")
	timerLabel.Size = UDim2.new(0.30, 0, 1, 0)
	timerLabel.Position = UDim2.new(0.68, 0, 0, 0)
	timerLabel.BackgroundTransparency = 1
	timerLabel.Font = Enum.Font.GothamBold
	timerLabel.Text = "00:00"
	timerLabel.TextColor3 = Color3.fromRGB(232, 196, 76)
	timerLabel.TextSize = 22
	timerLabel.Parent = matchPill

	local onlineLabel = Instance.new("TextLabel")
	onlineLabel.Size = UDim2.new(0.24, 0, 1, 0)
	onlineLabel.Position = UDim2.new(0.76, -26, 0, 0)
	onlineLabel.BackgroundTransparency = 1
	onlineLabel.Font = Enum.Font.GothamBold
	onlineLabel.TextXAlignment = Enum.TextXAlignment.Right
	onlineLabel.Text = "0 ONLINE"
	onlineLabel.TextColor3 = Color3.fromRGB(134, 214, 168)
	onlineLabel.TextSize = 22
	onlineLabel.Parent = header

	local summaryRow = Instance.new("Frame")
	summaryRow.Size = UDim2.new(1, -48, 0, 52)
	summaryRow.Position = UDim2.new(0, 24, 0, 90)
	summaryRow.BackgroundTransparency = 1
	summaryRow.Parent = root

	local function makeCountPill(xScale: number, bg: Color3, border: Color3, textCol: Color3, initialText: string): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(0.315, 0, 1, 0)
		lbl.Position = UDim2.new(xScale, 0, 0, 0)
		lbl.BackgroundColor3 = bg
		lbl.BorderSizePixel = 0
		lbl.Font = Enum.Font.GothamBlack
		lbl.Text = initialText
		lbl.TextColor3 = textCol
		lbl.TextSize = 22
		lbl.Parent = summaryRow

		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 10)
		c.Parent = lbl

		local st = Instance.new("UIStroke")
		st.Color = border
		st.Thickness = 2
		st.Parent = lbl

		return lbl
	end

	local redCount = makeCountPill(0.0, Color3.fromRGB(92, 58, 62), cfg.RedAccent, Color3.fromRGB(246, 188, 192), "RED SQUAD: 0")
	local lobbyCount = makeCountPill(0.3425, Color3.fromRGB(68, 74, 86), Color3.fromRGB(152, 160, 174), Color3.fromRGB(232, 236, 244), "IN LOBBY: 0")
	local blueCount = makeCountPill(0.685, Color3.fromRGB(56, 72, 96), cfg.BlueAccent, Color3.fromRGB(184, 214, 246), "BLUE SQUAD: 0")

	local colHeader = Instance.new("Frame")
	colHeader.Size = UDim2.new(1, -48, 0, 38)
	colHeader.Position = UDim2.new(0, 24, 0, 156)
	colHeader.BackgroundColor3 = Color3.fromRGB(44, 50, 62)
	colHeader.BorderSizePixel = 0
	colHeader.Parent = root
	local chCorner = Instance.new("UICorner")
	chCorner.CornerRadius = UDim.new(0, 8)
	chCorner.Parent = colHeader

	local function makeHeaderCol(text: string, xScale: number, wScale: number, align: Enum.TextXAlignment)
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(wScale, 0, 1, 0)
		lbl.Position = UDim2.new(xScale, if align == Enum.TextXAlignment.Left then 16 else 0, 0, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBold
		lbl.TextXAlignment = align
		lbl.Text = text
		lbl.TextColor3 = Color3.fromRGB(182, 190, 206)
		lbl.TextSize = 18
		lbl.Parent = colHeader
	end

	makeHeaderCol("PLAYER", 0.0, 0.44, Enum.TextXAlignment.Left)
	makeHeaderCol("SIDE", 0.44, 0.22, Enum.TextXAlignment.Center)
	makeHeaderCol("GOALS", 0.66, 0.16, Enum.TextXAlignment.Center)
	makeHeaderCol("TOUCHES", 0.82, 0.18, Enum.TextXAlignment.Center)

	local listFrame = Instance.new("Frame")
	listFrame.Size = UDim2.new(1, -48, 0, 356)
	listFrame.Position = UDim2.new(0, 24, 0, 202)
	listFrame.BackgroundTransparency = 1
	listFrame.Parent = root

	local emptyLabel = Instance.new("TextLabel")
	emptyLabel.Size = UDim2.fromScale(1, 0.5)
	emptyLabel.Position = UDim2.fromScale(0, 0.2)
	emptyLabel.BackgroundTransparency = 1
	emptyLabel.Font = Enum.Font.GothamBold
	emptyLabel.Text = "WAITING FOR PLAYERS..."
	emptyLabel.TextColor3 = Color3.fromRGB(174, 182, 198)
	emptyLabel.TextSize = 26
	emptyLabel.Visible = true
	emptyLabel.Parent = listFrame

	local rows: { RowWidgets } = table.create(MAX_DISPLAY_ROWS)
	local rowH = 39
	local rowGap = 5

	for i = 1, MAX_DISPLAY_ROWS do
		local row = Instance.new("Frame")
		row.Name = "PlayerRow_" .. tostring(i)
		row.Size = UDim2.new(1, 0, 0, rowH)
		row.Position = UDim2.new(0, 0, 0, (i - 1) * (rowH + rowGap))
		row.BackgroundColor3 = if i % 2 == 1 then Color3.fromRGB(68, 74, 86) else Color3.fromRGB(60, 66, 78)
		row.BorderSizePixel = 0
		row.Visible = false
		row.Parent = listFrame

		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(0, 8)
		rc.Parent = row

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(0.42, 0, 1, 0)
		nameLbl.Position = UDim2.new(0, 16, 0, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Text = ""
		nameLbl.TextColor3 = Color3.fromRGB(236, 240, 248)
		nameLbl.TextSize = 21
		nameLbl.Parent = row

		local statusBadge = Instance.new("TextLabel")
		statusBadge.Size = UDim2.new(0.16, 0, 0, 28)
		statusBadge.Position = UDim2.new(0.47, 0, 0.5, -14)
		statusBadge.BackgroundColor3 = Color3.fromRGB(108, 116, 130)
		statusBadge.BorderSizePixel = 0
		statusBadge.Font = Enum.Font.GothamBlack
		statusBadge.Text = "LOBBY"
		statusBadge.TextColor3 = Color3.fromRGB(242, 246, 252)
		statusBadge.TextSize = 16
		statusBadge.Parent = row
		local sbCorner = Instance.new("UICorner")
		sbCorner.CornerRadius = UDim.new(0, 7)
		sbCorner.Parent = statusBadge

		local goalsLbl = Instance.new("TextLabel")
		goalsLbl.Size = UDim2.new(0.16, 0, 1, 0)
		goalsLbl.Position = UDim2.new(0.66, 0, 0, 0)
		goalsLbl.BackgroundTransparency = 1
		goalsLbl.Font = Enum.Font.GothamBlack
		goalsLbl.Text = "0"
		goalsLbl.TextColor3 = Color3.fromRGB(232, 196, 76)
		goalsLbl.TextSize = 22
		goalsLbl.Parent = row

		local touchesLbl = Instance.new("TextLabel")
		touchesLbl.Size = UDim2.new(0.18, 0, 1, 0)
		touchesLbl.Position = UDim2.new(0.82, 0, 0, 0)
		touchesLbl.BackgroundTransparency = 1
		touchesLbl.Font = Enum.Font.GothamBold
		touchesLbl.Text = "0"
		touchesLbl.TextColor3 = Color3.fromRGB(204, 212, 226)
		touchesLbl.TextSize = 21
		touchesLbl.Parent = row

		rows[i] = {
			Container = row,
			NameLabel = nameLbl,
			StatusBadge = statusBadge,
			GoalsLabel = goalsLbl,
			TouchesLabel = touchesLbl,
		}
	end

	return {
		ScoreLabel = scoreLabel,
		TimerLabel = timerLabel,
		OnlineLabel = onlineLabel,
		RedCountLabel = redCount,
		LobbyCountLabel = lobbyCount,
		BlueCountLabel = blueCount,
		EmptyLabel = emptyLabel,
		Rows = rows,
	}
end

function LobbyCenterTable.build(lobbyRoot: Folder, basePos: Vector3)
	local self = setmetatable({}, LobbyCenterTable)
	local cfg = Config.Lobby

	local model = Instance.new("Model")
	model.Name = "CenterInfoTable"
	model:SetAttribute("CollisionRadius", 7.4)
	model.Parent = lobbyRoot

	local slateBase = Color3.fromRGB(96, 102, 114)
	local darkSlate = Color3.fromRGB(68, 74, 86)
	local silverTrim = Color3.fromRGB(148, 154, 166)
	local woodRim = Color3.fromRGB(154, 122, 92)
	local flutedWood = Color3.fromRGB(134, 106, 80)
	local concreteTop = Color3.fromRGB(132, 138, 148)

	-- Task 6: Invisible full-height physics collider covering the full 14.8-stud table footprint
	-- (CanQuery = false so camera raycasts still trace cleanly against visible table parts)
	makePart({
		Name = "TableCollisionCore",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(8.2, 14.8, 14.8),
		CFrame = CFrame.new(basePos.X, basePos.Y + 4.1, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = slateBase,
		Transparency = 1,
		CanCollide = true,
		CanQuery = false,
		Parent = model,
	})

	-- 1. Pedestal plinth & fluted wood column (all solid)
	makePart({
		Name = "PedestalPlinth",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.32, 8.6, 8.6),
		CFrame = CFrame.new(basePos.X, basePos.Y + 0.16, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = slateBase,
		Material = Enum.Material.Slate,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	makePart({
		Name = "PedestalTrimRed",
		Size = Vector3.new(0.30, 0.16, 6.2),
		CFrame = CFrame.new(basePos.X - 4.35, basePos.Y + 0.16, basePos.Z),
		Color = cfg.RedColor,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})
	makePart({
		Name = "PedestalTrimBlue",
		Size = Vector3.new(0.30, 0.16, 6.2),
		CFrame = CFrame.new(basePos.X + 4.35, basePos.Y + 0.16, basePos.Z),
		Color = cfg.BlueColor,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	makePart({
		Name = "PedestalCore",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2.55, 6.4, 6.4),
		CFrame = CFrame.new(basePos.X, basePos.Y + 1.56, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = slateBase,
		Material = Enum.Material.Concrete,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	local slatCount = 16
	for i = 0, slatCount - 1 do
		local angle = (i / slatCount) * math.pi * 2
		local radial = Vector3.new(math.sin(angle), 0, -math.cos(angle))
		local right = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local pos = Vector3.new(basePos.X, basePos.Y + 1.56, basePos.Z) + radial * 3.32
		makePart({
			Name = "PedestalSlat_" .. tostring(i + 1),
			Size = Vector3.new(0.54, 2.42, 0.34),
			CFrame = CFrame.fromMatrix(pos, right, Vector3.yAxis, -radial),
			Color = flutedWood,
			Material = Enum.Material.Wood,
			CanCollide = true,
			CanQuery = true,
			Parent = model,
		})
	end

	-- 2. Circular tabletop (all layers solid)
	local topY = basePos.Y + 3.00
	makePart({
		Name = "TabletopWoodRim",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.46, 14.8, 14.8),
		CFrame = CFrame.new(basePos.X, topY, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = woodRim,
		Material = Enum.Material.Wood,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})
	makePart({
		Name = "TabletopBezel",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.50, 13.7, 13.7),
		CFrame = CFrame.new(basePos.X, topY + 0.02, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = slateBase,
		Material = Enum.Material.Slate,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})
	makePart({
		Name = "TabletopSurface",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.52, 13.1, 13.1),
		CFrame = CFrame.new(basePos.X, topY + 0.04, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = concreteTop,
		Material = Enum.Material.Concrete,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	-- 3. Single large angled widescreen display facing +Z (all solid)
	-- Keep stands tucked behind/beneath the tilted chassis so no stand tops poke
	-- through the screen or above the top trim.
	local faceDir = Vector3.new(0, 0, 1)
	local tiltAngle = math.rad(46)
	local screenPos = Vector3.new(basePos.X, topY + 2.50, basePos.Z - 0.15)
	local baseLookCF = CFrame.lookAt(screenPos, screenPos + faceDir)
	local tiltedCF = baseLookCF * CFrame.Angles(tiltAngle, 0, 0)

	makePart({
		Name = "MainConsoleBase",
		Size = Vector3.new(7.4, 0.28, 4.2),
		CFrame = CFrame.new(basePos.X, topY + 0.42, basePos.Z - 0.30),
		Color = darkSlate,
		Material = Enum.Material.Slate,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	for _, xOff in { -2.6, 2.6 } do
		makePart({
			Name = if xOff < 0 then "MainConsoleStandLeft" else "MainConsoleStandRight",
			Size = Vector3.new(0.80, 1.55, 1.9),
			CFrame = CFrame.new(basePos.X + xOff, topY + 1.25, basePos.Z - 1.15),
			Color = slateBase,
			Material = Enum.Material.Slate,
			CanCollide = true,
			CanQuery = true,
			Parent = model,
		})
	end

	makePart({
		Name = "MainConsoleFrame",
		Size = Vector3.new(10.75, 6.05, 0.34),
		CFrame = tiltedCF * CFrame.new(0, 0, 0.14),
		Color = darkSlate,
		Material = Enum.Material.Slate,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	makePart({
		Name = "MainConsoleTopTrim",
		Size = Vector3.new(10.85, 0.14, 0.38),
		CFrame = tiltedCF * CFrame.new(0, 3.04, 0.12),
		Color = silverTrim,
		Material = Enum.Material.Slate,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	makePart({
		Name = "MainConsoleAccentRed",
		Size = Vector3.new(5.15, 0.14, 0.18),
		CFrame = tiltedCF * CFrame.new(2.58, -2.96, -0.04),
		Color = cfg.RedColor,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})
	makePart({
		Name = "MainConsoleAccentBlue",
		Size = Vector3.new(5.15, 0.14, 0.18),
		CFrame = tiltedCF * CFrame.new(-2.58, -2.96, -0.04),
		Color = cfg.BlueColor,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	local screenPart = makePart({
		Name = "MainConsoleScreen",
		Size = Vector3.new(10.2, 5.55, 0.08),
		CFrame = tiltedCF * CFrame.new(0, 0, -0.06),
		Color = Color3.fromRGB(54, 60, 72),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	local mainScreen = createScreenGui(screenPart)

	self.Model = model
	self.Screens = { mainScreen }
	return self
end

local function teamSortWeight(team: string): number
	if team == "Red" then
		return 1
	elseif team == "Blue" then
		return 2
	end
	return 3
end

function LobbyCenterTable:update(
	entries: { PlayerInfoEntry },
	redScore: number,
	blueScore: number,
	timerText: string
)
	local cfg = Config.Lobby

	local redCount = 0
	local blueCount = 0
	local lobbyCount = 0

	local sorted: { PlayerInfoEntry } = table.create(#entries)
	for i, entry in entries do
		sorted[i] = entry
		if entry.Team == "Red" then
			redCount += 1
		elseif entry.Team == "Blue" then
			blueCount += 1
		else
			lobbyCount += 1
		end
	end

	table.sort(sorted, function(a: PlayerInfoEntry, b: PlayerInfoEntry): boolean
		local wa = teamSortWeight(a.Team)
		local wb = teamSortWeight(b.Team)
		if wa ~= wb then
			return wa < wb
		end
		if a.Goals ~= b.Goals then
			return a.Goals > b.Goals
		end
		if a.Touches ~= b.Touches then
			return a.Touches > b.Touches
		end
		return a.Name < b.Name
	end)

	local totalOnline = #sorted
	local scoreStr = string.format("RED %d  -  %d BLUE", redScore, blueScore)
	local onlineStr = string.format("%d ONLINE", totalOnline)
	local redStr = string.format("RED SQUAD: %d", redCount)
	local lobbyStr = string.format("IN LOBBY: %d", lobbyCount)
	local blueStr = string.format("BLUE SQUAD: %d", blueCount)

	for _, screen in self.Screens do
		screen.ScoreLabel.Text = scoreStr
		screen.TimerLabel.Text = timerText
		screen.OnlineLabel.Text = onlineStr
		screen.RedCountLabel.Text = redStr
		screen.LobbyCountLabel.Text = lobbyStr
		screen.BlueCountLabel.Text = blueStr
		screen.EmptyLabel.Visible = (totalOnline == 0)

		for rowIdx = 1, MAX_DISPLAY_ROWS do
			local row = screen.Rows[rowIdx]
			if rowIdx == MAX_DISPLAY_ROWS and totalOnline > MAX_DISPLAY_ROWS then
				local extra = totalOnline - (MAX_DISPLAY_ROWS - 1)
				row.Container.Visible = true
				row.NameLabel.Text = string.format("+%d MORE PLAYERS IN SERVER", extra)
				row.NameLabel.TextColor3 = Color3.fromRGB(182, 190, 206)
				row.StatusBadge.Text = "SERVER"
				row.StatusBadge.BackgroundColor3 = Color3.fromRGB(108, 116, 130)
				row.GoalsLabel.Text = "-"
				row.TouchesLabel.Text = "-"
			elseif rowIdx <= totalOnline then
				local info = sorted[rowIdx]
				row.Container.Visible = true
				row.NameLabel.Text = info.Name
				row.NameLabel.TextColor3 = Color3.fromRGB(236, 240, 248)

				if info.Team == "Red" then
					row.StatusBadge.Text = "RED"
					row.StatusBadge.BackgroundColor3 = cfg.RedColor
				elseif info.Team == "Blue" then
					row.StatusBadge.Text = "BLUE"
					row.StatusBadge.BackgroundColor3 = cfg.BlueColor
				else
					row.StatusBadge.Text = "LOBBY"
					row.StatusBadge.BackgroundColor3 = Color3.fromRGB(108, 116, 130)
				end

				row.GoalsLabel.Text = tostring(info.Goals)
				row.GoalsLabel.TextColor3 = if info.Goals > 0
					then Color3.fromRGB(232, 196, 76)
					else Color3.fromRGB(174, 182, 198)
				row.TouchesLabel.Text = tostring(info.Touches)
			else
				row.Container.Visible = false
			end
		end
	end
end

return LobbyCenterTable
