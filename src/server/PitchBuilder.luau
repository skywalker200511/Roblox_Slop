--!strict
-- Clears legacy/clutter scene objects and builds a bright, colorful,
-- cartoon-sports stadium with smooth rounded props, vibrant mowed grass,
-- substantial regulation goals, sunny daylight lighting, and a 3D scoreboard.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local PitchBuilder = {}

export type PitchRefs = {
	Root: Folder,
	AwayGoalLights: { PointLight },
	AwayGoalEmitter: ParticleEmitter?,
	HomeGoalLights: { PointLight },
	HomeGoalEmitter: ParticleEmitter?,
	ScoreTextLabel: TextLabel?,
	TimerTextLabel: TextLabel?,
	BannerTextLabel: TextLabel?,
}

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame?,
	Position: Vector3?,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	CanQuery: boolean?,
	CanTouch: boolean?,
	CastShadow: boolean?,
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
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	p.CanQuery = if props.CanQuery ~= nil then props.CanQuery else true
	p.CanTouch = if props.CanTouch ~= nil then props.CanTouch else true
	p.CastShadow = if props.CastShadow ~= nil then props.CastShadow else true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then
		p.Shape = props.Shape
	end
	if props.CFrame then
		p.CFrame = props.CFrame
	elseif props.Position then
		p.Position = props.Position
	end
	p.Parent = props.Parent
	return p
end

local function makeLine(parent: Instance, name: string, a: Vector3, b: Vector3, width: number)
	local delta = b - a
	local length = delta.Magnitude
	if length < 0.05 then
		return
	end
	local mid = (a + b) * 0.5
	local cf = CFrame.lookAt(mid, b)
	makePart({
		Name = name,
		Size = Vector3.new(width, 0.06, length + width * 0.45),
		CFrame = cf,
		Color = Color3.fromRGB(252, 254, 255),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = parent,
	})
end

local function makeArc(
	parent: Instance,
	prefix: string,
	center: Vector3,
	radius: number,
	startAngle: number,
	endAngle: number,
	segments: number,
	width: number
)
	local step = (endAngle - startAngle) / segments
	for i = 0, segments - 1 do
		local a0 = startAngle + i * step
		local a1 = startAngle + (i + 1) * step
		local p0 = Vector3.new(center.X + math.cos(a0) * radius, center.Y, center.Z + math.sin(a0) * radius)
		local p1 = Vector3.new(center.X + math.cos(a1) * radius, center.Y, center.Z + math.sin(a1) * radius)
		makeLine(parent, prefix .. "_" .. tostring(i + 1), p0, p1, width)
	end
end

-- Bright, crisp sunny cartoon-sports stadium lighting using native Roblox Lighting
local function configureLighting()
	Lighting.ClockTime = 11.4 -- Bright clear sun high enough for crisp visibility & soft shadows
	Lighting.GeographicLatitude = 28
	Lighting.Brightness = 3.2
	Lighting.Ambient = Color3.fromRGB(142, 162, 182)
	Lighting.OutdoorAmbient = Color3.fromRGB(168, 190, 212)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 250, 236)
	Lighting.ColorShift_Bottom = Color3.fromRGB(130, 168, 126)
	Lighting.EnvironmentDiffuseScale = 0.85
	Lighting.EnvironmentSpecularScale = 0.45
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.48
	Lighting.ExposureCompensation = 0.15

	for _, child in Lighting:GetChildren() do
		if
			child:IsA("Atmosphere")
			or child:IsA("BloomEffect")
			or child:IsA("ColorCorrectionEffect")
			or child:IsA("SunRaysEffect")
			or child:IsA("Sky")
		then
			child:Destroy()
		end
	end

	local sky = Instance.new("Sky")
	sky.Name = "StadiumDaySky"
	sky.CelestialBodiesShown = true
	sky.SunAngularSize = 20
	sky.StarCount = 0
	sky.Parent = Lighting

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.14
	atmosphere.Offset = 0.2
	atmosphere.Color = Color3.fromRGB(192, 228, 255)
	atmosphere.Decay = Color3.fromRGB(142, 186, 235)
	atmosphere.Glare = 0.12
	atmosphere.Haze = 0.25
	atmosphere.Parent = Lighting

	local sunRays = Instance.new("SunRaysEffect")
	sunRays.Intensity = 0.08
	sunRays.Spread = 0.65
	sunRays.Parent = Lighting

	local colorCorrection = Instance.new("ColorCorrectionEffect")
	colorCorrection.Brightness = 0.04
	colorCorrection.Contrast = 0.06
	colorCorrection.Saturation = 0.18
	colorCorrection.Parent = Lighting
end

local function buildGoal(parent: Instance, name: string, goalZ: number, outwardDir: number): ({ PointLight }, ParticleEmitter?)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local halfW = Config.Goal.Width / 2
	local height = Config.Goal.Height
	local depth = Config.Goal.Depth
	local thick = Config.Goal.PostThickness
	local backZ = goalZ + outwardDir * depth
	local postColor = Color3.fromRGB(252, 254, 255)

	-- Smooth cylindrical posts + rounded sphere corner joints
	local postProps = PhysicalProperties.new(1, 0.2, 0.72, 1, 1)

	local leftPost = makePart({
		Name = "LeftPost",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, thick, thick),
		CFrame = CFrame.new(-halfW, height / 2, goalZ) * CFrame.Angles(0, 0, math.rad(90)),
		Color = postColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	leftPost.CustomPhysicalProperties = postProps

	local rightPost = makePart({
		Name = "RightPost",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, thick, thick),
		CFrame = CFrame.new(halfW, height / 2, goalZ) * CFrame.Angles(0, 0, math.rad(90)),
		Color = postColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	rightPost.CustomPhysicalProperties = postProps

	local crossbar = makePart({
		Name = "Crossbar",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(Config.Goal.Width, thick, thick),
		CFrame = CFrame.new(0, height, goalZ),
		Color = postColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	crossbar.CustomPhysicalProperties = postProps

	-- Rounded post-to-crossbar corner caps
	for _, sideX in { -halfW, halfW } do
		makePart({
			Name = "CornerJoint",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(thick * 1.05, thick * 1.05, thick * 1.05),
			Position = Vector3.new(sideX, height, goalZ),
			Color = postColor,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			Parent = model,
		})
	end

	-- Smooth cylindrical rear net stanchions
	local frameColor = Color3.fromRGB(224, 232, 242)
	local barThick = 0.42
	makePart({
		Name = "BackBarTop",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(Config.Goal.Width, barThick, barThick),
		CFrame = CFrame.new(0, height - 0.8, backZ),
		Color = frameColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "BackBarBottom",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(Config.Goal.Width, barThick, barThick),
		CFrame = CFrame.new(0, 0.25, backZ),
		Color = frameColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	for _, sideX in { -halfW, halfW } do
		makePart({
			Name = "BackPost",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(height - 0.8, barThick, barThick),
			CFrame = CFrame.new(sideX, (height - 0.8) / 2, backZ) * CFrame.Angles(0, 0, math.rad(90)),
			Color = frameColor,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
		makePart({
			Name = "TopSideBar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(depth, barThick, barThick),
			CFrame = CFrame.new(sideX, height - 0.4, goalZ + outwardDir * (depth / 2)) * CFrame.Angles(0, math.rad(90), 0),
			Color = frameColor,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
		makePart({
			Name = "BottomSideBar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(depth, barThick, barThick),
			CFrame = CFrame.new(sideX, 0.25, goalZ + outwardDir * (depth / 2)) * CFrame.Angles(0, math.rad(90), 0),
			Color = frameColor,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end

	-- Soft-catch physical net panels
	local netProps = PhysicalProperties.new(0.5, 0.9, 0.08, 1, 1)
	local netColor = Color3.fromRGB(246, 250, 255)
	local midZ = goalZ + outwardDir * (depth / 2)

	local backNet = makePart({
		Name = "BackNet",
		Size = Vector3.new(Config.Goal.Width, height, 0.25),
		Position = Vector3.new(0, height / 2, backZ),
		Color = netColor,
		Material = Enum.Material.Fabric,
		Transparency = 0.76,
		CastShadow = false,
		Parent = model,
	})
	backNet.CustomPhysicalProperties = netProps

	local topNet = makePart({
		Name = "TopNet",
		Size = Vector3.new(Config.Goal.Width, 0.25, depth),
		Position = Vector3.new(0, height, midZ),
		Color = netColor,
		Material = Enum.Material.Fabric,
		Transparency = 0.76,
		CastShadow = false,
		Parent = model,
	})
	topNet.CustomPhysicalProperties = netProps

	for _, sideX in { -halfW, halfW } do
		local sideNet = makePart({
			Name = "SideNet",
			Size = Vector3.new(0.25, height, depth),
			Position = Vector3.new(sideX, height / 2, midZ),
			Color = netColor,
			Material = Enum.Material.Fabric,
			Transparency = 0.76,
			CastShadow = false,
			Parent = model,
		})
		sideNet.CustomPhysicalProperties = netProps
	end

	-- Crisp visible white net mesh strands
	local meshFolder = Instance.new("Folder")
	meshFolder.Name = "NetMesh"
	meshFolder.Parent = model

	local strandColor = Color3.fromRGB(248, 250, 255)
	for x = -halfW + 1.7, halfW - 1.7, 2.2 do
		makePart({
			Name = "BackV",
			Size = Vector3.new(0.09, height, 0.09),
			Position = Vector3.new(x, height / 2, backZ),
			Color = strandColor,
			Transparency = 0.22,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = meshFolder,
		})
		makePart({
			Name = "TopV",
			Size = Vector3.new(0.09, 0.09, depth),
			Position = Vector3.new(x, height, midZ),
			Color = strandColor,
			Transparency = 0.22,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = meshFolder,
		})
	end

	for y = 1.6, height - 1.0, 2.2 do
		makePart({
			Name = "BackH",
			Size = Vector3.new(Config.Goal.Width, 0.09, 0.09),
			Position = Vector3.new(0, y, backZ),
			Color = strandColor,
			Transparency = 0.22,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = meshFolder,
		})
		for _, sideX in { -halfW, halfW } do
			makePart({
				Name = "SideH",
				Size = Vector3.new(0.09, 0.09, depth),
				Position = Vector3.new(sideX, y, midZ),
				Color = strandColor,
				Transparency = 0.22,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
				Parent = meshFolder,
			})
		end
	end

	-- Goal celebration VFX anchor
	local vfxAnchor = makePart({
		Name = "GoalVFXAnchor",
		Size = Vector3.new(1, 1, 1),
		Position = Vector3.new(0, height * 0.65, goalZ + outwardDir * 3.0),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = model,
	})

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "GoalBurst"
	emitter.Enabled = false
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 214, 51)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(56, 189, 248)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.85),
		NumberSequenceKeypoint.new(1, 0.12),
	})
	emitter.Lifetime = NumberRange.new(0.85, 1.45)
	emitter.Speed = NumberRange.new(22, 44)
	emitter.SpreadAngle = Vector2.new(80, 80)
	emitter.Acceleration = Vector3.new(0, -30, 0)
	emitter.Drag = 1.1
	emitter.Parent = vfxAnchor

	local lights: { PointLight } = {}
	for _, lx in { -halfW, halfW } do
		local lightPart = makePart({
			Name = "GoalFlashAnchor",
			Size = Vector3.new(0.5, 0.5, 0.5),
			Position = Vector3.new(lx, height, goalZ),
			Color = Color3.fromRGB(255, 224, 90),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = model,
		})
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 220, 72)
		light.Brightness = 0
		light.Range = 36
		light.Parent = lightPart
		table.insert(lights, light)
	end

	return lights, emitter
end

-- Restrained stylized low-poly grass tuft accents along the outer pitch apron
local function addPerimeterGrassAccents(parent: Instance, halfW: number, halfL: number)
	local grassFolder = Instance.new("Folder")
	grassFolder.Name = "GrassAccents"
	grassFolder.Parent = parent

	local rng = Random.new(108)
	local tuftColors = {
		Color3.fromRGB(84, 194, 78),
		Color3.fromRGB(102, 208, 86),
		Color3.fromRGB(72, 178, 70),
	}

	local function spawnTuft(x: number, z: number)
		local col = tuftColors[rng:NextInteger(1, #tuftColors)]
		for b = 1, 2 do
			local h = rng:NextNumber(0.65, 1.05)
			local tilt = math.rad(rng:NextNumber(-20, 20))
			local yaw = math.rad(rng:NextNumber(0, 180))
			local blade = makePart({
				Name = "GrassTuft",
				Size = Vector3.new(0.32, h, 0.14),
				CFrame = CFrame.new(x + rng:NextNumber(-0.3, 0.3), h * 0.42, z + rng:NextNumber(-0.3, 0.3))
					* CFrame.Angles(0, yaw, tilt),
				Color = col,
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
				Parent = grassFolder,
			})
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Scale = Vector3.new(1, 1.15, 1)
			mesh.Parent = blade
		end
	end

	-- Scatter lightly along the apron outside the touchlines (never obstructing the pitch)
	for z = -halfL + 10, halfL - 10, 22 do
		spawnTuft(-(halfW + rng:NextNumber(7, 13)), z + rng:NextNumber(-4, 4))
		spawnTuft(halfW + rng:NextNumber(7, 13), z + rng:NextNumber(-4, 4))
	end
end

local function buildStadiumSurroundings(parent: Instance): (TextLabel?, TextLabel?, TextLabel?)
	local stadiumFolder = Instance.new("Folder")
	stadiumFolder.Name = "Stadium"
	stadiumFolder.Parent = parent

	local halfL = Config.Pitch.Length / 2
	local halfW = Config.Pitch.Width / 2
	local pad = Config.Pitch.ApronPadding

	local boardHeight = 3.6
	local boardY = boardHeight / 2
	local boardOffsetX = halfW + 17
	local boardOffsetZ = halfL + 19

	-- Bright colorful cartoon-sports perimeter boards with crisp white rounded top rails
	local boardBlue = Color3.fromRGB(32, 118, 232)
	local boardTeal = Color3.fromRGB(18, 166, 214)
	local railWhite = Color3.fromRGB(246, 250, 255)

	for _, sideX in { -boardOffsetX, boardOffsetX } do
		makePart({
			Name = "SideBoard",
			Size = Vector3.new(1.3, boardHeight, boardOffsetZ * 2),
			Position = Vector3.new(sideX, boardY, 0),
			Color = boardBlue,
			Material = Enum.Material.SmoothPlastic,
			Parent = stadiumFolder,
		})
		makePart({
			Name = "SideBoardRail",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(boardOffsetZ * 2, 0.7, 0.7),
			CFrame = CFrame.new(sideX, boardHeight, 0) * CFrame.Angles(0, math.rad(90), 0),
			Color = railWhite,
			Material = Enum.Material.SmoothPlastic,
			CanQuery = false,
			Parent = stadiumFolder,
		})
	end

	for _, sideZ in { -boardOffsetZ, boardOffsetZ } do
		makePart({
			Name = "EndBoard",
			Size = Vector3.new(boardOffsetX * 2, boardHeight, 1.3),
			Position = Vector3.new(0, boardY, sideZ),
			Color = boardTeal,
			Material = Enum.Material.SmoothPlastic,
			Parent = stadiumFolder,
		})
		makePart({
			Name = "EndBoardRail",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(boardOffsetX * 2, 0.7, 0.7),
			CFrame = CFrame.new(0, boardHeight, sideZ),
			Color = railWhite,
			Material = Enum.Material.SmoothPlastic,
			CanQuery = false,
			Parent = stadiumFolder,
		})
	end

	-- Rounded corner bollards joining the perimeter boards smoothly
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			makePart({
				Name = "CornerBoardCap",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(boardHeight + 0.4, 1.8, 1.8),
				CFrame = CFrame.new(sx * boardOffsetX, boardY, sz * boardOffsetZ) * CFrame.Angles(0, 0, math.rad(90)),
				Color = railWhite,
				Material = Enum.Material.SmoothPlastic,
				CanQuery = false,
				Parent = stadiumFolder,
			})
		end
	end

	-- Invisible safety containment walls behind boards so ball stays in stadium
	local wallHeight = 68
	for _, sideX in { -(boardOffsetX + 2), boardOffsetX + 2 } do
		makePart({
			Name = "SafetyWallX",
			Size = Vector3.new(2, wallHeight, (boardOffsetZ + 4) * 2),
			Position = Vector3.new(sideX, wallHeight / 2, 0),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
			Parent = stadiumFolder,
		})
	end
	for _, sideZ in { -(boardOffsetZ + 2), boardOffsetZ + 2 } do
		makePart({
			Name = "SafetyWallZ",
			Size = Vector3.new((boardOffsetX + 4) * 2, wallHeight, 2),
			Position = Vector3.new(0, wallHeight / 2, sideZ),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
			Parent = stadiumFolder,
		})
	end

	-- Bright colorful tiered spectator stands (clean cartoon-sports palette)
	local tierCount = 5
	local lightConcrete = Color3.fromRGB(224, 232, 242)
	local seatColors = {
		Color3.fromRGB(48, 132, 245),
		Color3.fromRGB(72, 158, 255),
		Color3.fromRGB(34, 114, 224),
	}

	for tier = 1, tierCount do
		local tierY = 3.0 + tier * 3.1
		local tierOffset = 7 + tier * 5.0
		local seatCol = seatColors[((tier - 1) % #seatColors) + 1]

		for _, sign in { -1, 1 } do
			makePart({
				Name = "SideStandTier",
				Size = Vector3.new(4.6, 2.8, halfL * 1.92),
				Position = Vector3.new(sign * (boardOffsetX + tierOffset), tierY, 0),
				Color = seatCol,
				Material = Enum.Material.SmoothPlastic,
				CanQuery = false,
				Parent = stadiumFolder,
			})
			makePart({
				Name = "EndStandTier",
				Size = Vector3.new(halfW * 1.78, 2.8, 4.6),
				Position = Vector3.new(0, tierY, sign * (boardOffsetZ + tierOffset)),
				Color = seatCol,
				Material = Enum.Material.SmoothPlastic,
				CanQuery = false,
				Parent = stadiumFolder,
			})
		end
	end

	-- Sleek white stadium canopy roofs with rounded leading edges
	for _, sign in { -1, 1 } do
		local roofX = sign * (boardOffsetX + 21)
		makePart({
			Name = "StandRoof",
			Size = Vector3.new(30, 1.5, halfL * 1.96),
			Position = Vector3.new(roofX, 28, 0),
			Color = lightConcrete,
			Material = Enum.Material.SmoothPlastic,
			CanQuery = false,
			Parent = stadiumFolder,
		})
		makePart({
			Name = "StandRoofTrim",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(halfL * 1.96, 1.6, 1.6),
			CFrame = CFrame.new(roofX - sign * 15, 28, 0) * CFrame.Angles(0, math.rad(90), 0),
			Color = Color3.fromRGB(56, 152, 255),
			Material = Enum.Material.SmoothPlastic,
			CanQuery = false,
			Parent = stadiumFolder,
		})
	end

	-- Rounded corner floodlight towers
	local towerDistX = boardOffsetX + pad - 2
	local towerDistZ = boardOffsetZ + pad - 2
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local tx = sx * towerDistX
			local tz = sz * towerDistZ
			makePart({
				Name = "FloodlightPole",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(64, 2.4, 2.4),
				CFrame = CFrame.new(tx, 32, tz) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(206, 216, 228),
				Material = Enum.Material.SmoothPlastic,
				CanQuery = false,
				Parent = stadiumFolder,
			})
			makePart({
				Name = "FloodlightHead",
				Size = Vector3.new(12, 5.2, 2.2),
				CFrame = CFrame.lookAt(Vector3.new(tx, 64, tz), Vector3.new(0, 0, 0)),
				Color = Color3.fromRGB(255, 252, 240),
				Material = Enum.Material.Neon,
				CanQuery = false,
				CastShadow = false,
				Parent = stadiumFolder,
			})
		end
	end

	-- 3D Stadium Scoreboard behind Away/Target Goal (cleanly framed from close camera)
	local boardPos = Vector3.new(0, 32, -(boardOffsetZ + 24))
	local boardFrame = makePart({
		Name = "StadiumScoreboard",
		Size = Vector3.new(54, 16, 2.4),
		Position = boardPos,
		Color = Color3.fromRGB(24, 34, 52),
		Material = Enum.Material.SmoothPlastic,
		CanQuery = false,
		Parent = stadiumFolder,
	})
	for _, px in { -19, 19 } do
		makePart({
			Name = "ScoreboardPillar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(26, 2.2, 2.2),
			CFrame = CFrame.new(px, 13, boardPos.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = lightConcrete,
			Material = Enum.Material.SmoothPlastic,
			CanQuery = false,
			Parent = stadiumFolder,
		})
	end

	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Name = "ScoreboardDisplay"
	surfaceGui.Face = Enum.NormalId.Back -- Faces +Z toward attacking player
	surfaceGui.CanvasSize = Vector2.new(960, 280)
	surfaceGui.AlwaysOnTop = false
	surfaceGui.Parent = boardFrame

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(16, 24, 38)
	bg.BorderSizePixel = 0
	bg.Parent = surfaceGui

	local scoreLabel = Instance.new("TextLabel")
	scoreLabel.Name = "ScoreLabel"
	scoreLabel.Size = UDim2.new(1, 0, 0.55, 0)
	scoreLabel.Position = UDim2.new(0, 0, 0.06, 0)
	scoreLabel.BackgroundTransparency = 1
	scoreLabel.Font = Enum.Font.GothamBlack
	scoreLabel.TextColor3 = Color3.fromRGB(252, 254, 255)
	scoreLabel.TextScaled = true
	scoreLabel.Text = "HOME  0  -  0  AWAY"
	scoreLabel.Parent = bg

	local timerLabel = Instance.new("TextLabel")
	timerLabel.Name = "TimerLabel"
	timerLabel.Size = UDim2.new(0.4, 0, 0.28, 0)
	timerLabel.Position = UDim2.new(0.3, 0, 0.64, 0)
	timerLabel.BackgroundColor3 = Color3.fromRGB(36, 122, 248)
	timerLabel.Font = Enum.Font.GothamBold
	timerLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	timerLabel.TextScaled = true
	timerLabel.Text = "00:00"
	timerLabel.Parent = bg

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = timerLabel

	local bannerLabel = Instance.new("TextLabel")
	bannerLabel.Name = "BannerLabel"
	bannerLabel.Size = UDim2.new(1, 0, 0.9, 0)
	bannerLabel.Position = UDim2.new(0, 0, 0.05, 0)
	bannerLabel.BackgroundColor3 = Color3.fromRGB(250, 198, 24)
	bannerLabel.BackgroundTransparency = 0.04
	bannerLabel.Font = Enum.Font.GothamBlack
	bannerLabel.TextColor3 = Color3.fromRGB(18, 24, 36)
	bannerLabel.TextScaled = true
	bannerLabel.Text = "GOAL!"
	bannerLabel.Visible = false
	bannerLabel.ZIndex = 5
	bannerLabel.Parent = bg

	return scoreLabel, timerLabel, bannerLabel
end

function PitchBuilder.clearExistingScene()
	local namesToRemove = {
		"Baseplate",
		"World",
		"Trees",
		"FootballStadium",
		"Football",
		"Goalkeeper",
		"SpawnLocation",
	}
	for _, name in namesToRemove do
		local existing = Workspace:FindFirstChild(name)
		if existing then
			existing:Destroy()
		end
	end

	for _, child in Workspace:GetChildren() do
		if child:IsA("Terrain") or child:IsA("Camera") then
			continue
		end
		if child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") then
			continue
		end
		if child.Name == "GroundPlane" or child.Name:match("^Tree_") then
			child:Destroy()
		end
	end
end

function PitchBuilder.build(): PitchRefs
	PitchBuilder.clearExistingScene()
	configureLighting()

	local root = Instance.new("Folder")
	root.Name = "FootballStadium"
	root.Parent = Workspace

	local pitchLength = Config.Pitch.Length
	local pitchWidth = Config.Pitch.Width
	local halfL = pitchLength / 2
	local halfW = pitchWidth / 2
	local pad = Config.Pitch.ApronPadding
	local lineW = Config.Pitch.LineWidth

	-- Outer bright stadium surround turf (fresh green apron beneath mowed pitch)
	local baseGround = makePart({
		Name = "StadiumApron",
		Size = Vector3.new(pitchWidth + pad * 2 + 56, 4, pitchLength + pad * 2 + 56),
		Position = Vector3.new(0, -2.02, 0),
		Color = Color3.fromRGB(68, 174, 68),
		Material = Enum.Material.SmoothPlastic,
		CastShadow = false,
		Parent = root,
	})
	baseGround.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.52, 0.22, 1, 1)

	-- Vibrant mowed grass stripes (clean cartoon-sports emerald & spring green)
	local stripesFolder = Instance.new("Folder")
	stripesFolder.Name = "PitchTurf"
	stripesFolder.Parent = root

	local stripeCount = 18
	local stripeLength = pitchLength / stripeCount
	local lightGrass = Color3.fromRGB(96, 204, 86)
	local darkGrass = Color3.fromRGB(80, 188, 74)

	for i = 0, stripeCount - 1 do
		local zCenter = -halfL + (i + 0.5) * stripeLength
		local stripe = makePart({
			Name = "TurfStripe_" .. tostring(i + 1),
			Size = Vector3.new(pitchWidth + 14, 1.0, stripeLength),
			Position = Vector3.new(0, -0.5, zCenter),
			Color = if i % 2 == 0 then lightGrass else darkGrass,
			Material = Enum.Material.SmoothPlastic,
			CastShadow = false,
			Parent = stripesFolder,
		})
		stripe.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.52, 0.24, 1, 1)
	end

	-- Restrained stylized grass tuft accents around perimeter
	addPerimeterGrassAccents(root, halfW, halfL)

	-- Crisp regulation pitch markings
	local linesFolder = Instance.new("Folder")
	linesFolder.Name = "PitchMarkings"
	linesFolder.Parent = root
	local yLine = 0.03

	makeLine(linesFolder, "TouchlineLeft", Vector3.new(-halfW, yLine, -halfL), Vector3.new(-halfW, yLine, halfL), lineW)
	makeLine(linesFolder, "TouchlineRight", Vector3.new(halfW, yLine, -halfL), Vector3.new(halfW, yLine, halfL), lineW)
	makeLine(linesFolder, "GoalLineAway", Vector3.new(-halfW, yLine, -halfL), Vector3.new(halfW, yLine, -halfL), lineW)
	makeLine(linesFolder, "GoalLineHome", Vector3.new(-halfW, yLine, halfL), Vector3.new(halfW, yLine, halfL), lineW)

	makeLine(linesFolder, "HalfwayLine", Vector3.new(-halfW, yLine, 0), Vector3.new(halfW, yLine, 0), lineW)
	makeArc(linesFolder, "CenterCircle", Vector3.new(0, yLine, 0), Config.Pitch.CenterCircleRadius, 0, math.pi * 2, 48, lineW)
	makePart({
		Name = "CenterSpot",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.08, 2.2, 2.2),
		CFrame = CFrame.new(0, yLine, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(252, 254, 255),
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = linesFolder,
	})

	local penHalfW = Config.Pitch.PenaltyBoxWidth / 2
	local penDepth = Config.Pitch.PenaltyBoxDepth
	local goalBoxHalfW = Config.Pitch.GoalBoxWidth / 2
	local goalBoxDepth = Config.Pitch.GoalBoxDepth
	local penSpotDist = Config.Pitch.PenaltySpotDistance
	local penArcR = Config.Pitch.PenaltyArcRadius

	for _, endSign in { -1, 1 } do
		local goalZ = endSign * halfL
		local inward = -endSign
		local penFrontZ = goalZ + inward * penDepth
		local goalBoxFrontZ = goalZ + inward * goalBoxDepth
		local penSpotZ = goalZ + inward * penSpotDist
		local tag = if endSign == -1 then "Away" else "Home"

		makeLine(linesFolder, tag .. "PenLeft", Vector3.new(-penHalfW, yLine, goalZ), Vector3.new(-penHalfW, yLine, penFrontZ), lineW)
		makeLine(linesFolder, tag .. "PenRight", Vector3.new(penHalfW, yLine, goalZ), Vector3.new(penHalfW, yLine, penFrontZ), lineW)
		makeLine(linesFolder, tag .. "PenFront", Vector3.new(-penHalfW, yLine, penFrontZ), Vector3.new(penHalfW, yLine, penFrontZ), lineW)

		makeLine(linesFolder, tag .. "GoalBoxLeft", Vector3.new(-goalBoxHalfW, yLine, goalZ), Vector3.new(-goalBoxHalfW, yLine, goalBoxFrontZ), lineW)
		makeLine(linesFolder, tag .. "GoalBoxRight", Vector3.new(goalBoxHalfW, yLine, goalZ), Vector3.new(goalBoxHalfW, yLine, goalBoxFrontZ), lineW)
		makeLine(linesFolder, tag .. "GoalBoxFront", Vector3.new(-goalBoxHalfW, yLine, goalBoxFrontZ), Vector3.new(goalBoxHalfW, yLine, goalBoxFrontZ), lineW)

		makePart({
			Name = tag .. "PenaltySpot",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.08, 1.8, 1.8),
			CFrame = CFrame.new(0, yLine, penSpotZ) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(252, 254, 255),
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = linesFolder,
		})

		local distToBoxEdge = math.abs(penFrontZ - penSpotZ)
		if penArcR > distToBoxEdge then
			local halfSpan = math.acos(distToBoxEdge / penArcR)
			local centerAngle = if inward > 0 then math.pi / 2 else -math.pi / 2
			makeArc(
				linesFolder,
				tag .. "PenaltyArc",
				Vector3.new(0, yLine, penSpotZ),
				penArcR,
				centerAngle - halfSpan,
				centerAngle + halfSpan,
				20,
				lineW
			)
		end
	end

	-- Corner arcs + smooth cylindrical corner flag poles
	local cornerR = Config.Pitch.CornerArcRadius
	local corners = {
		{ x = -halfW, z = -halfL, a0 = 0, a1 = math.pi / 2 },
		{ x = halfW, z = -halfL, a0 = math.pi / 2, a1 = math.pi },
		{ x = halfW, z = halfL, a0 = math.pi, a1 = math.pi * 1.5 },
		{ x = -halfW, z = halfL, a0 = math.pi * 1.5, a1 = math.pi * 2 },
	}
	for idx, c in corners do
		makeArc(linesFolder, "CornerArc" .. tostring(idx), Vector3.new(c.x, yLine, c.z), cornerR, c.a0, c.a1, 12, lineW)
		makePart({
			Name = "CornerFlagPole_" .. tostring(idx),
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(5.2, 0.22, 0.22),
			CFrame = CFrame.new(c.x, 2.6, c.z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(250, 252, 255),
			CanCollide = false,
			CanQuery = false,
			Parent = root,
		})
		makePart({
			Name = "CornerFlag_" .. tostring(idx),
			Size = Vector3.new(1.5, 0.95, 0.08),
			Position = Vector3.new(c.x + (if c.x < 0 then 0.75 else -0.75), 4.65, c.z),
			Color = Color3.fromRGB(251, 146, 20),
			CanCollide = false,
			CanQuery = false,
			Parent = root,
		})
	end

	local awayLights, awayEmitter = buildGoal(root, "AwayGoal", Config.Goal.AwayGoalZ, -1)
	local homeLights, homeEmitter = buildGoal(root, "HomeGoal", Config.Goal.HomeGoalZ, 1)
	local scoreLabel, timerLabel, bannerLabel = buildStadiumSurroundings(root)

	return {
		Root = root,
		AwayGoalLights = awayLights,
		AwayGoalEmitter = awayEmitter,
		HomeGoalLights = homeLights,
		HomeGoalEmitter = homeEmitter,
		ScoreTextLabel = scoreLabel,
		TimerTextLabel = timerLabel,
		BannerTextLabel = bannerLabel,
	}
end

return PitchBuilder
