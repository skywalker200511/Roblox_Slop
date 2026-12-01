--!strict
-- Circular Center Table with Live Player Info (100% Matte Finish):
-- Builds a circular stadium war-room centerpiece table on the central dais
-- with a fluted wood pedestal, matte Red/Blue base trims, matte slate tabletop,
-- central club crest medallion, and 4 angled 360-degree console displays.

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

local MAX_DISPLAY_ROWS = 7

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
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else false
	p.CanQuery = if props.CanQuery ~= nil then props.CanQuery else false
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

local function createScreenGui(screenPart: BasePart, nameSuffix: string): ScreenHandle
	local cfg = Config.Lobby

	local gui = Instance.new("SurfaceGui")
	gui.Name = "PlayerInfoGui_" .. nameSuffix
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(720, 420)
	gui.LightInfluence = 0.72
	gui.Brightness = 0.85
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.Parent = screenPart

	local root = Instance.new("Frame")
	root.Name = "Root"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
	root.BorderSizePixel = 0
	root.Parent = gui

	local rootStroke = Instance.new("UIStroke")
	rootStroke.Color = Color3.fromRGB(64, 74, 92)
	rootStroke.Thickness = 3
	rootStroke.Parent = root

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 58)
	header.BackgroundColor3 = Color3.fromRGB(26, 31, 42)
	header.BorderSizePixel = 0
	header.Parent = root

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.32, 0, 1, 0)
	title.Position = UDim2.new(0, 18, 0, 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "PLAYER HUB"
	title.TextColor3 = Color3.fromRGB(232, 236, 242)
	title.TextSize = 24
	title.Parent = header

	local matchPill = Instance.new("Frame")
	matchPill.Size = UDim2.new(0, 260, 0, 38)
	matchPill.Position = UDim2.new(0.5, -130, 0.5, -19)
	matchPill.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	matchPill.BorderSizePixel = 0
	matchPill.Parent = header
	local mpCorner = Instance.new("UICorner")
	mpCorner.CornerRadius = UDim.new(0, 10)
	mpCorner.Parent = matchPill
	local mpStroke = Instance.new("UIStroke")
	mpStroke.Color = Color3.fromRGB(56, 66, 84)
	mpStroke.Thickness = 2
	mpStroke.Parent = matchPill

	local scoreLabel = Instance.new("TextLabel")
	scoreLabel.Size = UDim2.new(0.64, 0, 1, 0)
	scoreLabel.Position = UDim2.new(0.03, 0, 0, 0)
	scoreLabel.BackgroundTransparency = 1
	scoreLabel.Font = Enum.Font.GothamBlack
	scoreLabel.Text = "RED 0  -  0 BLUE"
	scoreLabel.TextColor3 = Color3.fromRGB(236, 240, 246)
	scoreLabel.TextSize = 17
	scoreLabel.Parent = matchPill

	local timerLabel = Instance.new("TextLabel")
	timerLabel.Size = UDim2.new(0.30, 0, 1, 0)
	timerLabel.Position = UDim2.new(0.68, 0, 0, 0)
	timerLabel.BackgroundTransparency = 1
	timerLabel.Font = Enum.Font.GothamBold
	timerLabel.Text = "00:00"
	timerLabel.TextColor3 = Color3.fromRGB(214, 180, 72)
	timerLabel.TextSize = 17
	timerLabel.Parent = matchPill

	local onlineLabel = Instance.new("TextLabel")
	onlineLabel.Size = UDim2.new(0.24, 0, 1, 0)
	onlineLabel.Position = UDim2.new(0.76, -18, 0, 0)
	onlineLabel.BackgroundTransparency = 1
	onlineLabel.Font = Enum.Font.GothamBold
	onlineLabel.TextXAlignment = Enum.TextXAlignment.Right
	onlineLabel.Text = "0 ONLINE"
	onlineLabel.TextColor3 = Color3.fromRGB(134, 204, 164)
	onlineLabel.TextSize = 17
	onlineLabel.Parent = header

	local summaryRow = Instance.new("Frame")
	summaryRow.Size = UDim2.new(1, -32, 0, 40)
	summaryRow.Position = UDim2.new(0, 16, 0, 68)
	summaryRow.BackgroundTransparency = 1
	summaryRow.Parent = root

	local function makeCountPill(xScale: number, bg: Color3, border: Color3, initialText: string): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(0.315, 0, 1, 0)
		lbl.Position = UDim2.new(xScale, 0, 0, 0)
		lbl.BackgroundColor3 = bg
		lbl.BorderSizePixel = 0
		lbl.Font = Enum.Font.GothamBlack
		lbl.Text = initialText
		lbl.TextColor3 = Color3.fromRGB(234, 238, 244)
		lbl.TextSize = 17
		lbl.Parent = summaryRow

		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 8)
		c.Parent = lbl

		local st = Instance.new("UIStroke")
		st.Color = border
		st.Thickness = 2
		st.Parent = lbl

		return lbl
	end

	local redCount = makeCountPill(0.0, Color3.fromRGB(62, 22, 28), Color3.fromRGB(196, 66, 72), "RED SQUAD: 0")
	local lobbyCount = makeCountPill(0.3425, Color3.fromRGB(30, 36, 48), Color3.fromRGB(112, 124, 144), "IN LOBBY: 0")
	local blueCount = makeCountPill(0.685, Color3.fromRGB(20, 38, 68), Color3.fromRGB(68, 130, 210), "BLUE SQUAD: 0")

	local colHeader = Instance.new("Frame")
	colHeader.Size = UDim2.new(1, -32, 0, 30)
	colHeader.Position = UDim2.new(0, 16, 0, 118)
	colHeader.BackgroundColor3 = Color3.fromRGB(28, 34, 46)
	colHeader.BorderSizePixel = 0
	colHeader.Parent = root
	local chCorner = Instance.new("UICorner")
	chCorner.CornerRadius = UDim.new(0, 6)
	chCorner.Parent = colHeader

	local function makeHeaderCol(text: string, xScale: number, wScale: number, align: Enum.TextXAlignment)
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(wScale, 0, 1, 0)
		lbl.Position = UDim2.new(xScale, if align == Enum.TextXAlignment.Left then 12 else 0, 0, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBold
		lbl.TextXAlignment = align
		lbl.Text = text
		lbl.TextColor3 = Color3.fromRGB(156, 168, 190)
		lbl.TextSize = 14
		lbl.Parent = colHeader
	end

	makeHeaderCol("PLAYER", 0.0, 0.44, Enum.TextXAlignment.Left)
	makeHeaderCol("SIDE", 0.44, 0.22, Enum.TextXAlignment.Center)
	makeHeaderCol("GOALS", 0.66, 0.16, Enum.TextXAlignment.Center)
	makeHeaderCol("TOUCHES", 0.82, 0.18, Enum.TextXAlignment.Center)

	local listFrame = Instance.new("Frame")
	listFrame.Size = UDim2.new(1, -32, 0, 254)
	listFrame.Position = UDim2.new(0, 16, 0, 154)
	listFrame.BackgroundTransparency = 1
	listFrame.Parent = root

	local emptyLabel = Instance.new("TextLabel")
	emptyLabel.Size = UDim2.fromScale(1, 0.5)
	emptyLabel.Position = UDim2.fromScale(0, 0.2)
	emptyLabel.BackgroundTransparency = 1
	emptyLabel.Font = Enum.Font.GothamBold
	emptyLabel.Text = "WAITING FOR PLAYERS..."
	emptyLabel.TextColor3 = Color3.fromRGB(132, 144, 166)
	emptyLabel.TextSize = 20
	emptyLabel.Visible = true
	emptyLabel.Parent = listFrame

	local rows: { RowWidgets } = table.create(MAX_DISPLAY_ROWS)
	local rowH = 32
	local rowGap = 4

	for i = 1, MAX_DISPLAY_ROWS do
		local row = Instance.new("Frame")
		row.Name = "PlayerRow_" .. tostring(i)
		row.Size = UDim2.new(1, 0, 0, rowH)
		row.Position = UDim2.new(0, 0, 0, (i - 1) * (rowH + rowGap))
		row.BackgroundColor3 = if i % 2 == 1 then Color3.fromRGB(24, 28, 38) else Color3.fromRGB(21, 25, 34)
		row.BorderSizePixel = 0
		row.Visible = false
		row.Parent = listFrame

		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(0, 6)
		rc.Parent = row

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(0.42, 0, 1, 0)
		nameLbl.Position = UDim2.new(0, 12, 0, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Text = ""
		nameLbl.TextColor3 = Color3.fromRGB(230, 234, 240)
		nameLbl.TextSize = 16
		nameLbl.Parent = row

		local statusBadge = Instance.new("TextLabel")
		statusBadge.Size = UDim2.new(0.16, 0, 0, 22)
		statusBadge.Position = UDim2.new(0.47, 0, 0.5, -11)
		statusBadge.BackgroundColor3 = Color3.fromRGB(48, 56, 72)
		statusBadge.BorderSizePixel = 0
		statusBadge.Font = Enum.Font.GothamBlack
		statusBadge.Text = "LOBBY"
		statusBadge.TextColor3 = Color3.fromRGB(236, 240, 246)
		statusBadge.TextSize = 13
		statusBadge.Parent = row
		local sbCorner = Instance.new("UICorner")
		sbCorner.CornerRadius = UDim.new(0, 6)
		sbCorner.Parent = statusBadge

		local goalsLbl = Instance.new("TextLabel")
		goalsLbl.Size = UDim2.new(0.16, 0, 1, 0)
		goalsLbl.Position = UDim2.new(0.66, 0, 0, 0)
		goalsLbl.BackgroundTransparency = 1
		goalsLbl.Font = Enum.Font.GothamBlack
		goalsLbl.Text = "0"
		goalsLbl.TextColor3 = Color3.fromRGB(214, 180, 72)
		goalsLbl.TextSize = 17
		goalsLbl.Parent = row

		local touchesLbl = Instance.new("TextLabel")
		touchesLbl.Size = UDim2.new(0.18, 0, 1, 0)
		touchesLbl.Position = UDim2.new(0.82, 0, 0, 0)
		touchesLbl.BackgroundTransparency = 1
		touchesLbl.Font = Enum.Font.GothamBold
		touchesLbl.Text = "0"
		touchesLbl.TextColor3 = Color3.fromRGB(184, 196, 214)
		touchesLbl.TextSize = 16
		touchesLbl.Parent = row

		rows[i] = {
			Container = row,
			NameLabel = nameLbl,
			StatusBadge = statusBadge,
			GoalsLabel = goalsLbl,
			TouchesLabel = touchesLbl,
		}
	end

	local _ = cfg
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
	model.Parent = lobbyRoot

	local matteBlack = Color3.fromRGB(24, 28, 36)
	local matteTrim = Color3.fromRGB(148, 156, 168)
	local walnutWood = Color3.fromRGB(98, 70, 48)
	local flutedWood = Color3.fromRGB(118, 86, 62)
	local slateTop = Color3.fromRGB(28, 33, 42)

	makePart({
		Name = "PedestalPlinth",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.32, 8.6, 8.6),
		CFrame = CFrame.new(basePos.X, basePos.Y + 0.16, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = matteBlack,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	-- Matte team accent strips at pedestal base (no Neon glow)
	makePart({
		Name = "PedestalTrimRed",
		Size = Vector3.new(0.30, 0.16, 6.2),
		CFrame = CFrame.new(basePos.X - 4.35, basePos.Y + 0.16, basePos.Z),
		Color = cfg.RedColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "PedestalTrimBlue",
		Size = Vector3.new(0.30, 0.16, 6.2),
		CFrame = CFrame.new(basePos.X + 4.35, basePos.Y + 0.16, basePos.Z),
		Color = cfg.BlueColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	makePart({
		Name = "PedestalCore",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2.55, 6.4, 6.4),
		CFrame = CFrame.new(basePos.X, basePos.Y + 1.56, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = matteBlack,
		Material = Enum.Material.SmoothPlastic,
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
			CFrame = CFrame.fromMatrix(pos, right, Vector3.yAxis, radial),
			Color = flutedWood,
			Material = Enum.Material.Wood,
			Parent = model,
		})
	end

	-- 2. Circular Tabletop (14.8-stud diameter walnut rim, matte bezel & matte slate top)
	local topY = basePos.Y + 3.00
	makePart({
		Name = "TabletopWoodRim",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.46, 14.8, 14.8),
		CFrame = CFrame.new(basePos.X, topY, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = walnutWood,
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
		Color = matteBlack,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "TabletopSurface",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.52, 13.1, 13.1),
		CFrame = CFrame.new(basePos.X, topY + 0.04, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = slateTop,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	-- 3. Center Matte Medallion Hub
	makePart({
		Name = "CenterMedallionRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.24, 5.1, 5.1),
		CFrame = CFrame.new(basePos.X, topY + 0.36, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = matteTrim,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "CenterMedallionDisc",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.28, 4.5, 4.5),
		CFrame = CFrame.new(basePos.X, topY + 0.38, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(26, 31, 42),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "CenterSplitRedArc",
		Size = Vector3.new(0.26, 0.30, 4.1),
		CFrame = CFrame.new(basePos.X - 0.18, topY + 0.40, basePos.Z),
		Color = cfg.RedColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "CenterSplitBlueArc",
		Size = Vector3.new(0.26, 0.30, 4.1),
		CFrame = CFrame.new(basePos.X + 0.18, topY + 0.40, basePos.Z),
		Color = cfg.BlueColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	makePart({
		Name = "DisplayBallStand",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.32, 1.35, 1.35),
		CFrame = CFrame.new(basePos.X, topY + 0.62, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = matteTrim,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "CenterDisplayBall",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.76, 1.76, 1.76),
		CFrame = CFrame.new(basePos.X, topY + 1.56, basePos.Z),
		Color = Color3.fromRGB(224, 228, 234),
		Material = Enum.Material.Leather,
		Parent = model,
	})

	-- 4. Four 360-degree Angled Console Displays
	local screens: { ScreenHandle } = {}
	local consoleSpecs = {
		{ Name = "South", Dir = Vector3.new(0, 0, 1), Accent = Color3.fromRGB(196, 164, 68) },
		{ Name = "North", Dir = Vector3.new(0, 0, -1), Accent = Color3.fromRGB(196, 164, 68) },
		{ Name = "Red", Dir = Vector3.new(-1, 0, 0), Accent = cfg.RedColor },
		{ Name = "Blue", Dir = Vector3.new(1, 0, 0), Accent = cfg.BlueColor },
	}

	local rCenter = 4.65
	local screenY = topY + 1.18
	local tiltAngle = math.rad(52)

	for _, spec in consoleSpecs do
		local pos = Vector3.new(
			basePos.X + spec.Dir.X * rCenter,
			screenY,
			basePos.Z + spec.Dir.Z * rCenter
		)
		local baseLookCF = CFrame.lookAt(pos, pos + spec.Dir)
		local tiltedCF = baseLookCF * CFrame.Angles(tiltAngle, 0, 0)

		makePart({
			Name = "ConsoleStand_" .. spec.Name,
			Size = Vector3.new(4.4, 0.92, 1.4),
			CFrame = CFrame.lookAt(
				Vector3.new(basePos.X + spec.Dir.X * (rCenter - 0.35), topY + 0.68, basePos.Z + spec.Dir.Z * (rCenter - 0.35)),
				Vector3.new(basePos.X + spec.Dir.X * (rCenter + 2), topY + 0.68, basePos.Z + spec.Dir.Z * (rCenter + 2))
			),
			Color = matteBlack,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})

		makePart({
			Name = "ConsoleFrame_" .. spec.Name,
			Size = Vector3.new(5.55, 3.25, 0.24),
			CFrame = tiltedCF * CFrame.new(0, 0, 0.08),
			Color = matteBlack,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = true,
			Parent = model,
		})

		makePart({
			Name = "ConsoleAccent_" .. spec.Name,
			Size = Vector3.new(5.2, 0.10, 0.14),
			CFrame = tiltedCF * CFrame.new(0, -1.60, -0.05),
			Color = spec.Accent,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})

		local screenPart = makePart({
			Name = "ConsoleScreen_" .. spec.Name,
			Size = Vector3.new(5.25, 2.98, 0.08),
			CFrame = tiltedCF * CFrame.new(0, 0, -0.05),
			Color = Color3.fromRGB(20, 24, 32),
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})

		table.insert(screens, createScreenGui(screenPart, spec.Name))
	end

	self.Model = model
	self.Screens = screens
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
				row.NameLabel.TextColor3 = Color3.fromRGB(162, 174, 196)
				row.StatusBadge.Text = "SERVER"
				row.StatusBadge.BackgroundColor3 = Color3.fromRGB(48, 56, 72)
				row.GoalsLabel.Text = "-"
				row.TouchesLabel.Text = "-"
			elseif rowIdx <= totalOnline then
				local info = sorted[rowIdx]
				row.Container.Visible = true
				row.NameLabel.Text = info.Name
				row.NameLabel.TextColor3 = Color3.fromRGB(230, 234, 240)

				if info.Team == "Red" then
					row.StatusBadge.Text = "RED"
					row.StatusBadge.BackgroundColor3 = cfg.RedColor
				elseif info.Team == "Blue" then
					row.StatusBadge.Text = "BLUE"
					row.StatusBadge.BackgroundColor3 = cfg.BlueColor
				else
					row.StatusBadge.Text = "LOBBY"
					row.StatusBadge.BackgroundColor3 = Color3.fromRGB(58, 66, 82)
				end

				row.GoalsLabel.Text = tostring(info.Goals)
				row.GoalsLabel.TextColor3 = if info.Goals > 0
					then Color3.fromRGB(214, 180, 72)
					else Color3.fromRGB(154, 166, 188)
				row.TouchesLabel.Text = tostring(info.Touches)
			else
				row.Container.Visible = false
			end
		end
	end
end

return LobbyCenterTable
