--!strict
-- Task 2: Traditional Numbered Lockers (1–11 per side), Hanging Numbered Jerseys,
-- Football Boots, Folded Kits/Towels, Warm Cubby Accent Lights, and Sideline
-- Dressing Room Props (Tactical Whiteboards, Ball Racks, and Hydration Coolers).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local LobbyPropsBuilder = {}

local SQUAD_ROLES: { { Number: number, Role: string } } = {
	{ Number = 1, Role = "GOALKEEPER" },
	{ Number = 2, Role = "RIGHT BACK" },
	{ Number = 3, Role = "LEFT BACK" },
	{ Number = 4, Role = "CENTER BACK" },
	{ Number = 5, Role = "SWEEPER" },
	{ Number = 6, Role = "HOLDING MID" },
	{ Number = 7, Role = "RIGHT WING" },
	{ Number = 8, Role = "BOX TO BOX" },
	{ Number = 9, Role = "STRIKER" },
	{ Number = 10, Role = "PLAYMAKER" },
	{ Number = 11, Role = "LEFT WING" },
}

local BOOT_PALETTES: { { Upper: Color3, Accent: Color3, Sole: Color3 } } = {
	{ Upper = Color3.fromRGB(242, 244, 248), Accent = Color3.fromRGB(238, 192, 48), Sole = Color3.fromRGB(28, 32, 38) },
	{ Upper = Color3.fromRGB(24, 28, 36), Accent = Color3.fromRGB(240, 244, 250), Sole = Color3.fromRGB(16, 18, 22) },
	{ Upper = Color3.fromRGB(210, 232, 46), Accent = Color3.fromRGB(22, 26, 32), Sole = Color3.fromRGB(20, 24, 30) },
	{ Upper = Color3.fromRGB(218, 48, 56), Accent = Color3.fromRGB(246, 248, 252), Sole = Color3.fromRGB(26, 28, 34) },
	{ Upper = Color3.fromRGB(48, 158, 246), Accent = Color3.fromRGB(246, 248, 252), Sole = Color3.fromRGB(22, 26, 34) },
	{ Upper = Color3.fromRGB(244, 132, 38), Accent = Color3.fromRGB(22, 26, 34), Sole = Color3.fromRGB(20, 22, 28) },
}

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

local function makeBayCFrame(center: Vector3, radius: number, segments: number, segIdx: number, radialInset: number): CFrame
	local dTheta = (2 * math.pi) / segments
	local theta = (segIdx + 0.5) * dTheta
	local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
	local r = radius - radialInset
	local origin = Vector3.new(center.X + radial.X * r, center.Y, center.Z + radial.Z * r)
	-- LookVector (-Z) points cleanly INWARD toward room center; Front SurfaceGuis face inward.
	return CFrame.lookAt(origin, Vector3.new(center.X, center.Y, center.Z))
end

local function addNumberPlateGui(
	parent: BasePart,
	squadNum: number,
	roleText: string,
	bgColor: Color3,
	accentColor: Color3
)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "LockerNumberPlate"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(420, 110)
	gui.LightInfluence = 0.18
	gui.Parent = parent

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = bgColor
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local accentBar = Instance.new("Frame")
	accentBar.Size = UDim2.new(0, 10, 1, 0)
	accentBar.Position = UDim2.new(0, 0, 0, 0)
	accentBar.BackgroundColor3 = accentColor
	accentBar.BorderSizePixel = 0
	accentBar.Parent = bg

	local numBadge = Instance.new("TextLabel")
	numBadge.Size = UDim2.new(0.28, 0, 0.86, 0)
	numBadge.Position = UDim2.new(0.05, 0, 0.07, 0)
	numBadge.BackgroundColor3 = accentColor
	numBadge.Font = Enum.Font.GothamBlack
	numBadge.Text = tostring(squadNum)
	numBadge.TextColor3 = Color3.fromRGB(16, 20, 28)
	numBadge.TextScaled = true
	numBadge.Parent = bg

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = numBadge

	local roleLabel = Instance.new("TextLabel")
	roleLabel.Size = UDim2.new(0.60, 0, 0.46, 0)
	roleLabel.Position = UDim2.new(0.36, 0, 0.14, 0)
	roleLabel.BackgroundTransparency = 1
	roleLabel.Font = Enum.Font.GothamBlack
	roleLabel.TextXAlignment = Enum.TextXAlignment.Left
	roleLabel.Text = roleText
	roleLabel.TextColor3 = Color3.fromRGB(246, 248, 252)
	roleLabel.TextScaled = true
	roleLabel.Parent = bg

	local subLabel = Instance.new("TextLabel")
	subLabel.Size = UDim2.new(0.60, 0, 0.28, 0)
	subLabel.Position = UDim2.new(0.36, 0, 0.62, 0)
	subLabel.BackgroundTransparency = 1
	subLabel.Font = Enum.Font.GothamBold
	subLabel.TextXAlignment = Enum.TextXAlignment.Left
	subLabel.Text = string.format("NO. %02d  •  MATCHDAY KIT", squadNum)
	subLabel.TextColor3 = Color3.fromRGB(184, 194, 210)
	subLabel.TextScaled = true
	subLabel.Parent = bg
end

local function buildHangingJersey(
	parent: Instance,
	bayCF: CFrame,
	squadNum: number,
	jerseyColor: Color3,
	trimColor: Color3,
	numColor: Color3,
	isGoalkeeper: boolean
)
	local zHang = -1.80
	local chrome = Color3.fromRGB(196, 204, 216)

	-- Hanger hook & shoulders
	makePart({
		Name = "HangerHook",
		Size = Vector3.new(0.10, 0.44, 0.10),
		CFrame = bayCF * CFrame.new(0, 8.22, zHang),
		Color = chrome,
		Material = Enum.Material.Metal,
		Parent = parent,
	})
	makePart({
		Name = "HangerBar",
		Size = Vector3.new(2.25, 0.12, 0.14),
		CFrame = bayCF * CFrame.new(0, 7.96, zHang),
		Color = Color3.fromRGB(48, 52, 60),
		Material = Enum.Material.Wood,
		Parent = parent,
	})

	-- Sculpted jersey torso hanging vertically
	local torso = makePart({
		Name = "JerseyTorso",
		Size = Vector3.new(2.25, 3.05, 0.46),
		CFrame = bayCF * CFrame.new(0, 6.32, zHang),
		Color = jerseyColor,
		Material = Enum.Material.Fabric,
		Parent = parent,
	})

	-- Collar band & bottom hem trim
	makePart({
		Name = "JerseyCollar",
		Size = Vector3.new(0.95, 0.22, 0.50),
		CFrame = bayCF * CFrame.new(0, 7.82, zHang),
		Color = trimColor,
		Material = Enum.Material.Fabric,
		Parent = parent,
	})
	makePart({
		Name = "JerseyHemTrim",
		Size = Vector3.new(2.27, 0.16, 0.48),
		CFrame = bayCF * CFrame.new(0, 4.86, zHang),
		Color = trimColor,
		Material = Enum.Material.Fabric,
		Parent = parent,
	})

	-- Left & right sleeves (long sleeves for #1 Goalkeeper, short sleeves for outfield 2–11)
	local sleeveLen = if isGoalkeeper then 2.15 else 1.22
	local sleeveDropY = if isGoalkeeper then 6.62 else 7.04
	local sleeveOutX = if isGoalkeeper then 1.48 else 1.40
	local sleeveAngle = if isGoalkeeper then math.rad(14) else math.rad(24)

	for _, side in { -1, 1 } do
		makePart({
			Name = if side < 0 then "JerseySleeveL" else "JerseySleeveR",
			Size = Vector3.new(0.68, sleeveLen, 0.44),
			CFrame = bayCF * CFrame.new(side * sleeveOutX, sleeveDropY, zHang) * CFrame.Angles(0, 0, side * sleeveAngle),
			Color = jerseyColor,
			Material = Enum.Material.Fabric,
			Parent = parent,
		})
	end

	-- Bold traditional squad number printed on the visible front/back face of the hanging shirt
	local numGui = Instance.new("SurfaceGui")
	numGui.Name = "JerseyNumberGui"
	numGui.Face = Enum.NormalId.Front
	numGui.CanvasSize = Vector2.new(256, 320)
	numGui.LightInfluence = 0.25
	numGui.Parent = torso

	local numText = Instance.new("TextLabel")
	numText.Size = UDim2.new(0.84, 0, 0.56, 0)
	numText.Position = UDim2.new(0.08, 0, 0.24, 0)
	numText.BackgroundTransparency = 1
	numText.Font = Enum.Font.GothamBlack
	numText.Text = tostring(squadNum)
	numText.TextColor3 = numColor
	numText.TextScaled = true
	numText.Parent = numGui

	-- Subtle crest / manufacturer stripe near collar
	local stripe = Instance.new("Frame")
	stripe.Size = UDim2.new(0.64, 0, 0.05, 0)
	stripe.Position = UDim2.new(0.18, 0, 0.14, 0)
	stripe.BackgroundColor3 = trimColor
	stripe.BorderSizePixel = 0
	stripe.Parent = numGui
end

local function buildBootPair(
	parent: Instance,
	bayCF: CFrame,
	localX: number,
	localY: number,
	localZ: number,
	palette: { Upper: Color3, Accent: Color3, Sole: Color3 }
)
	for _, side in { -1, 1 } do
		local bootCF = bayCF
			* CFrame.new(localX + side * 0.46, localY, localZ)
			* CFrame.Angles(0, math.rad(side * -7), 0)

		-- Cleat soleplate
		makePart({
			Name = "BootSole",
			Size = Vector3.new(0.54, 0.14, 1.44),
			CFrame = bootCF * CFrame.new(0, 0.07, 0),
			Color = palette.Sole,
			Material = Enum.Material.SmoothPlastic,
			Parent = parent,
		})
		-- Boot upper body (toe toward -Z)
		makePart({
			Name = "BootUpper",
			Size = Vector3.new(0.50, 0.34, 1.32),
			CFrame = bootCF * CFrame.new(0, 0.28, -0.02),
			Color = palette.Upper,
			Material = Enum.Material.Leather,
			Parent = parent,
		})
		-- Sculpted ankle collar at heel (+Z)
		makePart({
			Name = "BootCollar",
			Size = Vector3.new(0.46, 0.34, 0.48),
			CFrame = bootCF * CFrame.new(0, 0.50, 0.38),
			Color = palette.Accent,
			Material = Enum.Material.Fabric,
			Parent = parent,
		})
		-- Side accent flash
		makePart({
			Name = "BootStripe",
			Size = Vector3.new(0.53, 0.11, 0.62),
			CFrame = bootCF * CFrame.new(0, 0.30, -0.10),
			Color = palette.Accent,
			Material = Enum.Material.SmoothPlastic,
			Parent = parent,
		})
	end
end

local function buildLockerBay(
	parent: Instance,
	bayCF: CFrame,
	teamName: string,
	squadNum: number,
	roleText: string,
	teamColor: Color3,
	teamAccent: Color3,
	isBlue: boolean
)
	local model = Instance.new("Model")
	model.Name = string.format("%sLocker_%02d", teamName, squadNum)
	model.Parent = parent

	local woodDark = Color3.fromRGB(76, 54, 38)
	local woodMid = Color3.fromRGB(102, 74, 52)
	local slateFrame = Color3.fromRGB(30, 34, 42)
	local leatherCushion = if isBlue then Color3.fromRGB(24, 36, 58) else Color3.fromRGB(54, 24, 28)
	local chrome = Color3.fromRGB(196, 204, 216)

	-- 1. Locker Cabinet Back & Side Dividers
	makePart({
		Name = "CabinetBack",
		Size = Vector3.new(8.2, 11.8, 0.35),
		CFrame = bayCF * CFrame.new(0, 5.9, -0.18),
		Color = woodDark,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	for _, side in { -1, 1 } do
		makePart({
			Name = if side < 0 then "DividerLeft" else "DividerRight",
			Size = Vector3.new(0.42, 11.8, 3.85),
			CFrame = bayCF * CFrame.new(side * 4.10, 5.9, -1.92),
			Color = slateFrame,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = true,
			CanQuery = true,
			Parent = model,
		})
	end

	-- 2. Canopy Roof, Traditional Squad Number Fascia & Warm/Team Accent Lighting
	makePart({
		Name = "CabinetCanopy",
		Size = Vector3.new(8.64, 0.52, 4.15),
		CFrame = bayCF * CFrame.new(0, 12.06, -2.02),
		Color = slateFrame,
		Material = Enum.Material.Metal,
		Parent = model,
	})

	local headerPlate = makePart({
		Name = "NumberHeader",
		Size = Vector3.new(8.10, 1.95, 0.32),
		CFrame = bayCF * CFrame.new(0, 11.05, -3.95),
		Color = slateFrame,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	addNumberPlateGui(
		headerPlate,
		squadNum,
		roleText,
		if isBlue then Color3.fromRGB(18, 30, 50) else Color3.fromRGB(46, 18, 22),
		teamAccent
	)

	-- Recessed cubby LED accent strip under upper shelf
	local ledStrip = makePart({
		Name = "CubbyLightStrip",
		Size = Vector3.new(7.4, 0.14, 0.22),
		CFrame = bayCF * CFrame.new(0, 9.22, -3.45),
		Color = Color3.fromRGB(255, 242, 214),
		Material = Enum.Material.Neon,
		Parent = model,
	})
	-- Subtle warm PointLight on alternating lockers to illuminate jerseys & boots cleanly
	if squadNum % 2 == 1 then
		local cubbyLight = Instance.new("PointLight")
		cubbyLight.Color = Color3.fromRGB(255, 240, 212)
		cubbyLight.Brightness = 0.65
		cubbyLight.Range = 13
		cubbyLight.Shadows = false
		cubbyLight.Parent = ledStrip
	end

	-- Vertical subtle team-colored side accent strips on the back panel
	for _, side in { -1, 1 } do
		makePart({
			Name = "BackTeamStripe",
			Size = Vector3.new(0.18, 6.8, 0.08),
			CFrame = bayCF * CFrame.new(side * 3.45, 5.8, -0.38),
			Color = teamColor,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end

	-- 3. Upper Shelf & Top Cubby Props (folded kit/towels, or GK gloves on #1)
	makePart({
		Name = "UpperShelf",
		Size = Vector3.new(7.85, 0.28, 3.35),
		CFrame = bayCF * CFrame.new(0, 9.42, -1.85),
		Color = woodMid,
		Material = Enum.Material.Wood,
		Parent = model,
	})

	-- Folded spare kit stack on left side of upper shelf
	makePart({
		Name = "FoldedKitBase",
		Size = Vector3.new(1.85, 0.36, 1.35),
		CFrame = bayCF * CFrame.new(-2.1, 9.74, -2.05) * CFrame.Angles(0, math.rad(4), 0),
		Color = teamColor,
		Material = Enum.Material.Fabric,
		Parent = model,
	})
	makePart({
		Name = "FoldedTowelTop",
		Size = Vector3.new(1.55, 0.28, 1.15),
		CFrame = bayCF * CFrame.new(-2.05, 10.06, -2.02) * CFrame.Angles(0, math.rad(-5), 0),
		Color = Color3.fromRGB(242, 244, 248),
		Material = Enum.Material.Fabric,
		Parent = model,
	})

	if squadNum == 1 then
		-- Padded Goalkeeper gloves resting on the right side of the upper shelf
		local gloveCol = if isBlue then Color3.fromRGB(210, 232, 46) else Color3.fromRGB(244, 200, 48)
		for _, gSide in { -1, 1 } do
			makePart({
				Name = "GKGlove",
				Size = Vector3.new(0.62, 0.24, 1.10),
				CFrame = bayCF * CFrame.new(1.95 + gSide * 0.42, 9.68, -2.10) * CFrame.Angles(0, math.rad(gSide * 10), 0),
				Color = gloveCol,
				Material = Enum.Material.Leather,
				Parent = model,
			})
		end
	else
		-- Rolled match socks / shin guard bundle on right side of upper shelf
		makePart({
			Name = "RolledSocks",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1.15, 0.44, 0.44),
			CFrame = bayCF * CFrame.new(2.1, 9.78, -2.05) * CFrame.Angles(0, math.rad(12), 0),
			Color = Color3.fromRGB(240, 244, 248),
			Material = Enum.Material.Fabric,
			Parent = model,
		})
	end

	-- 4. Chrome Hanging Rail & Hanging Numbered Jersey
	makePart({
		Name = "HangingRail",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(7.8, 0.16, 0.16),
		CFrame = bayCF * CFrame.new(0, 8.48, -1.80),
		Color = chrome,
		Material = Enum.Material.Metal,
		Parent = model,
	})

	local isGK = (squadNum == 1)
	local jerseyColor = if isGK
		then (if isBlue then Color3.fromRGB(208, 224, 42) else Color3.fromRGB(36, 40, 48))
		else teamColor
	local trimColor = if isGK
		then (if isBlue then Color3.fromRGB(24, 30, 40) else Color3.fromRGB(242, 198, 46))
		else Color3.fromRGB(246, 248, 252)
	local numColor = if isGK and isBlue
		then Color3.fromRGB(22, 26, 34)
		else Color3.fromRGB(248, 250, 254)

	buildHangingJersey(model, bayCF, squadNum, jerseyColor, trimColor, numColor, isGK)

	-- 5. Built-In Cushioned Locker Bench (collidable) & Lower Shoe Rack
	makePart({
		Name = "BenchSeat",
		Size = Vector3.new(8.2, 0.42, 4.4),
		CFrame = bayCF * CFrame.new(0, 2.02, -2.35),
		Color = woodMid,
		Material = Enum.Material.Wood,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})
	makePart({
		Name = "BenchCushion",
		Size = Vector3.new(7.75, 0.26, 3.65),
		CFrame = bayCF * CFrame.new(0, 2.36, -2.55),
		Color = leatherCushion,
		Material = Enum.Material.Leather,
		Parent = model,
	})
	for _, side in { -1, 1 } do
		makePart({
			Name = if side < 0 then "BenchLegL" else "BenchLegR",
			Size = Vector3.new(0.42, 1.82, 4.15),
			CFrame = bayCF * CFrame.new(side * 3.88, 0.91, -2.35),
			Color = slateFrame,
			Material = Enum.Material.Metal,
			CanCollide = true,
			CanQuery = true,
			Parent = model,
		})
	end

	-- Lower slatted boot rack beneath the bench
	makePart({
		Name = "BootRackShelf",
		Size = Vector3.new(7.35, 0.14, 2.2),
		CFrame = bayCF * CFrame.new(0, 0.28, -2.25),
		Color = Color3.fromRGB(56, 62, 74),
		Material = Enum.Material.Metal,
		Parent = model,
	})

	-- 6. Pair of Sculpted Football Boots on the Lower Rack
	local paletteIndex = ((squadNum + (if isBlue then 2 else 0) - 1) % #BOOT_PALETTES) + 1
	buildBootPair(model, bayCF, -1.25, 0.35, -2.42, BOOT_PALETTES[paletteIndex])

	-- Secondary sports gear under bench right side (shin guards / kit bag)
	makePart({
		Name = "KitDuffelBag",
		Size = Vector3.new(1.85, 0.88, 1.20),
		CFrame = bayCF * CFrame.new(1.85, 0.78, -2.28) * CFrame.Angles(0, math.rad(-8), 0),
		Color = if squadNum % 2 == 0 then slateFrame else teamColor,
		Material = Enum.Material.Fabric,
		Parent = model,
	})

	-- 7. Benchtop Details: Sports Water Bottle + Folded Towel (varied subtly per stall)
	local bottleX = if squadNum % 2 == 0 then 2.85 else -2.85
	makePart({
		Name = "WaterBottleBody",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.88, 0.38, 0.38),
		CFrame = bayCF * CFrame.new(bottleX, 2.92, -3.15) * CFrame.Angles(0, 0, math.rad(90)),
		Color = teamAccent,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "WaterBottleCap",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.20, 0.30, 0.30),
		CFrame = bayCF * CFrame.new(bottleX, 3.45, -3.15) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(26, 30, 38),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	if squadNum % 3 ~= 0 then
		local towelX = -bottleX
		makePart({
			Name = "BenchTowel",
			Size = Vector3.new(1.45, 0.16, 1.15),
			CFrame = bayCF * CFrame.new(towelX, 2.56, -2.75) * CFrame.Angles(0, math.rad(if isBlue then 6 else -6), 0),
			Color = Color3.fromRGB(242, 244, 248),
			Material = Enum.Material.Fabric,
			Parent = model,
		})
	end
end

local function buildSidelineFlankProps(
	parent: Instance,
	bayCF: CFrame,
	teamName: string,
	teamColor: Color3,
	teamAccent: Color3
)
	local flankFolder = Instance.new("Folder")
	flankFolder.Name = teamName .. "FlankProps"
	flankFolder.Parent = parent

	local steel = Color3.fromRGB(32, 36, 44)

	-- 1. Tactical Strategy Whiteboard on Easel (left side of bay)
	local boardCF = bayCF * CFrame.new(-1.85, 0, -2.65) * CFrame.Angles(0, math.rad(10), 0)
	for _, legX in { -2.1, 2.1 } do
		makePart({
			Name = "BoardLeg",
			Size = Vector3.new(0.24, 6.2, 0.24),
			CFrame = boardCF * CFrame.new(legX, 3.1, 0),
			Color = steel,
			Material = Enum.Material.Metal,
			CanCollide = true,
			Parent = flankFolder,
		})
		makePart({
			Name = "BoardFoot",
			Size = Vector3.new(0.28, 0.22, 1.8),
			CFrame = boardCF * CFrame.new(legX, 0.11, 0),
			Color = steel,
			Material = Enum.Material.Metal,
			Parent = flankFolder,
		})
	end

	local boardPanel = makePart({
		Name = "TacticalBoard",
		Size = Vector3.new(4.6, 3.1, 0.24),
		CFrame = boardCF * CFrame.new(0, 5.15, 0),
		Color = Color3.fromRGB(232, 238, 246),
		Material = Enum.Material.Metal,
		CanCollide = true,
		Parent = flankFolder,
	})

	local boardGui = Instance.new("SurfaceGui")
	boardGui.Name = "TacticalPitchGui"
	boardGui.Face = Enum.NormalId.Front
	boardGui.CanvasSize = Vector2.new(460, 310)
	boardGui.LightInfluence = 0.20
	boardGui.Parent = boardPanel

	local pitchBg = Instance.new("Frame")
	pitchBg.Size = UDim2.new(0.92, 0, 0.88, 0)
	pitchBg.Position = UDim2.new(0.04, 0, 0.06, 0)
	pitchBg.BackgroundColor3 = Color3.fromRGB(46, 114, 60)
	pitchBg.BorderSizePixel = 0
	pitchBg.Parent = boardGui

	local boardStroke = Instance.new("UIStroke")
	boardStroke.Color = Color3.fromRGB(246, 248, 252)
	boardStroke.Thickness = 3
	boardStroke.Parent = pitchBg

	-- Halfway line & tactical header
	local halfLine = Instance.new("Frame")
	halfLine.Size = UDim2.new(0, 3, 1, 0)
	halfLine.Position = UDim2.new(0.5, -1, 0, 0)
	halfLine.BackgroundColor3 = Color3.fromRGB(242, 246, 250)
	halfLine.BorderSizePixel = 0
	halfLine.Parent = pitchBg

	local formLabel = Instance.new("TextLabel")
	formLabel.Size = UDim2.new(1, 0, 0, 26)
	formLabel.Position = UDim2.new(0, 0, 0, 4)
	formLabel.BackgroundTransparency = 1
	formLabel.Font = Enum.Font.GothamBlack
	formLabel.Text = string.upper(teamName) .. "  4-3-3  GAMEPLAN"
	formLabel.TextColor3 = Color3.fromRGB(248, 250, 254)
	formLabel.TextSize = 16
	formLabel.Parent = pitchBg

	-- Formation dots (1 GK + 4 DEF + 3 MID + 3 FWD)
	local dots = {
		{ 0.10, 0.50 },
		{ 0.28, 0.20 }, { 0.25, 0.40 }, { 0.25, 0.60 }, { 0.28, 0.80 },
		{ 0.52, 0.28 }, { 0.48, 0.50 }, { 0.52, 0.72 },
		{ 0.76, 0.24 }, { 0.82, 0.50 }, { 0.76, 0.76 },
	}
	for idx, pos in dots do
		local dot = Instance.new("TextLabel")
		dot.Size = UDim2.new(0, 24, 0, 24)
		dot.Position = UDim2.new(pos[1], -12, pos[2], -12)
		dot.BackgroundColor3 = teamAccent
		dot.Font = Enum.Font.GothamBlack
		dot.Text = tostring(idx)
		dot.TextColor3 = Color3.fromRGB(16, 20, 28)
		dot.TextSize = 13
		dot.Parent = pitchBg
		local dc = Instance.new("UICorner")
		dc.CornerRadius = UDim.new(1, 0)
		dc.Parent = dot
	end

	-- 2. Matchday Football Rack holding 3 display balls (right side of bay)
	local rackCF = bayCF * CFrame.new(2.2, 0, -2.2) * CFrame.Angles(0, math.rad(-8), 0)
	for _, railX in { -0.82, 0.82 } do
		makePart({
			Name = "BallRackPost",
			Size = Vector3.new(0.18, 5.4, 0.18),
			CFrame = rackCF * CFrame.new(railX, 2.7, 0),
			Color = steel,
			Material = Enum.Material.Metal,
			CanCollide = true,
			Parent = flankFolder,
		})
	end
	makePart({
		Name = "BallRackBase",
		Size = Vector3.new(2.0, 0.20, 1.6),
		CFrame = rackCF * CFrame.new(0, 0.10, 0),
		Color = steel,
		Material = Enum.Material.Metal,
		Parent = flankFolder,
	})
	for tier = 1, 3 do
		local yBall = 1.15 + (tier - 1) * 1.82
		makePart({
			Name = "BallRackRing",
			Size = Vector3.new(1.75, 0.12, 1.1),
			CFrame = rackCF * CFrame.new(0, yBall - 0.65, 0),
			Color = steel,
			Material = Enum.Material.Metal,
			Parent = flankFolder,
		})
		makePart({
			Name = "DisplayFootball_" .. tostring(tier),
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.68, 1.68, 1.68),
			CFrame = rackCF * CFrame.new(0, yBall, 0),
			Color = Color3.fromRGB(246, 248, 252),
			Material = Enum.Material.Leather,
			Parent = flankFolder,
		})
	end

	-- 3. Team Hydration Cooler & Stand (center-right)
	local coolerCF = bayCF * CFrame.new(0.45, 0, -4.35)
	makePart({
		Name = "CoolerStand",
		Size = Vector3.new(1.85, 2.1, 1.85),
		CFrame = coolerCF * CFrame.new(0, 1.05, 0),
		Color = steel,
		Material = Enum.Material.Metal,
		CanCollide = true,
		Parent = flankFolder,
	})
	makePart({
		Name = "CoolerJug",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2.2, 1.68, 1.68),
		CFrame = coolerCF * CFrame.new(0, 3.20, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = teamColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = flankFolder,
	})
	makePart({
		Name = "CoolerLid",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.26, 1.76, 1.76),
		CFrame = coolerCF * CFrame.new(0, 4.40, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(242, 245, 250),
		Material = Enum.Material.SmoothPlastic,
		Parent = flankFolder,
	})
end

function LobbyPropsBuilder.build(
	lobbyRoot: Folder,
	center: Vector3,
	radius: number,
	segments: number,
	redLockerIndices: { number },
	blueLockerIndices: { number }
)
	local cfg = Config.Lobby

	local lockersFolder = Instance.new("Folder")
	lockersFolder.Name = "LockersAndProps"
	lockersFolder.Parent = lobbyRoot

	-- Build Blue side numbered lockers 1–11 (curving cleanly from TV bay toward rear along +X)
	local blueFolder = Instance.new("Folder")
	blueFolder.Name = "BlueLockers"
	blueFolder.Parent = lockersFolder
	for idx, segIdx in blueLockerIndices do
		local info = SQUAD_ROLES[idx]
		if not info then
			break
		end
		local bayCF = makeBayCFrame(center, radius, segments, segIdx, 0.55)
		buildLockerBay(blueFolder, bayCF, "Blue", info.Number, info.Role, cfg.BlueColor, cfg.BlueAccent, true)
	end

	-- Build Red side numbered lockers 1–11 (mirror-symmetrical from TV bay toward rear along -X)
	local redFolder = Instance.new("Folder")
	redFolder.Name = "RedLockers"
	redFolder.Parent = lockersFolder
	local redCount = #redLockerIndices
	for orderIdx = 1, redCount do
		-- Walk from segment 28 down to 18 so #1 starts closest to the TV/Door bay on both halves
		local segIdx = redLockerIndices[redCount - orderIdx + 1]
		local info = SQUAD_ROLES[orderIdx]
		if not info then
			break
		end
		local bayCF = makeBayCFrame(center, radius, segments, segIdx, 0.55)
		buildLockerBay(redFolder, bayCF, "Red", info.Number, info.Role, cfg.RedColor, cfg.RedAccent, false)
	end

	-- Build sideline tactical boards, football racks & hydration coolers in the open transition bays (2 = Blue, 29 = Red)
	local blueFlankCF = makeBayCFrame(center, radius, segments, 2, 0.55)
	buildSidelineFlankProps(lockersFolder, blueFlankCF, "Blue", cfg.BlueColor, cfg.BlueAccent)

	local redFlankCF = makeBayCFrame(center, radius, segments, segments - 3, 0.55)
	buildSidelineFlankProps(lockersFolder, redFlankCF, "Red", cfg.RedColor, cfg.RedAccent)
end

return LobbyPropsBuilder
