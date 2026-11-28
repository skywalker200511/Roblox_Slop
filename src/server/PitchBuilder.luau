--!strict
-- Clears legacy/clutter scene objects and builds a mellow, natural daylight
-- football stadium: fresh natural turf stripes, regulation markings, goals,
-- enclosed stands with corner sections and lightweight 2D fan silhouettes,
-- outside trees & distant skyline, and a 3D stadium scoreboard.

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
		Color = Color3.fromRGB(244, 246, 248),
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

-- Mellow, natural afternoon daylight with gentle shadows (no neon, bloom, or glare)
local function configureLighting()
	Lighting.ClockTime = 14.4
	Lighting.GeographicLatitude = 34
	Lighting.Brightness = 1.95
	Lighting.Ambient = Color3.fromRGB(114, 124, 134)
	Lighting.OutdoorAmbient = Color3.fromRGB(134, 148, 160)
	Lighting.ColorShift_Top = Color3.fromRGB(244, 240, 228)
	Lighting.ColorShift_Bottom = Color3.fromRGB(110, 126, 110)
	Lighting.EnvironmentDiffuseScale = 0.65
	Lighting.EnvironmentSpecularScale = 0.22
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.45
	Lighting.ExposureCompensation = -0.05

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
	sky.Name = "NaturalDaySky"
	sky.CelestialBodiesShown = true
	sky.SunAngularSize = 14
	sky.StarCount = 0
	sky.Parent = Lighting

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.20
	atmosphere.Offset = 0.25
	atmosphere.Color = Color3.fromRGB(196, 214, 232)
	atmosphere.Decay = Color3.fromRGB(148, 170, 194)
	atmosphere.Glare = 0
	atmosphere.Haze = 0.35
	atmosphere.Parent = Lighting

	local colorCorrection = Instance.new("ColorCorrectionEffect")
	colorCorrection.Brightness = 0
	colorCorrection.Contrast = 0.03
	colorCorrection.Saturation = 0.04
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
	local postColor = Color3.fromRGB(244, 246, 248)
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

	local frameColor = Color3.fromRGB(204, 212, 220)
	local barThick = 0.40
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

	local netProps = PhysicalProperties.new(0.5, 0.9, 0.08, 1, 1)
	local netColor = Color3.fromRGB(238, 242, 246)
	local midZ = goalZ + outwardDir * (depth / 2)

	local backNet = makePart({
		Name = "BackNet",
		Size = Vector3.new(Config.Goal.Width, height, 0.25),
		Position = Vector3.new(0, height / 2, backZ),
		Color = netColor,
		Material = Enum.Material.Fabric,
		Transparency = 0.78,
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
		Transparency = 0.78,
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
			Transparency = 0.78,
			CastShadow = false,
			Parent = model,
		})
		sideNet.CustomPhysicalProperties = netProps
	end

	local meshFolder = Instance.new("Folder")
	meshFolder.Name = "NetMesh"
	meshFolder.Parent = model

	local strandColor = Color3.fromRGB(240, 244, 248)
	for x = -halfW + 1.7, halfW - 1.7, 2.2 do
		makePart({
			Name = "BackV",
			Size = Vector3.new(0.08, height, 0.08),
			Position = Vector3.new(x, height / 2, backZ),
			Color = strandColor,
			Transparency = 0.28,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = meshFolder,
		})
		makePart({
			Name = "TopV",
			Size = Vector3.new(0.08, 0.08, depth),
			Position = Vector3.new(x, height, midZ),
			Color = strandColor,
			Transparency = 0.28,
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
			Size = Vector3.new(Config.Goal.Width, 0.08, 0.08),
			Position = Vector3.new(0, y, backZ),
			Color = strandColor,
			Transparency = 0.28,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = meshFolder,
		})
		for _, sideX in { -halfW, halfW } do
			makePart({
				Name = "SideH",
				Size = Vector3.new(0.08, 0.08, depth),
				Position = Vector3.new(sideX, y, midZ),
				Color = strandColor,
				Transparency = 0.28,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
				Parent = meshFolder,
			})
		end
	end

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
		ColorSequenceKeypoint.new(0, Color3.fromRGB(238, 192, 48)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(64, 152, 224)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(246, 248, 252)),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.75),
		NumberSequenceKeypoint.new(1, 0.12),
	})
	emitter.Lifetime = NumberRange.new(0.85, 1.45)
	emitter.Speed = NumberRange.new(20, 40)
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
			Color = Color3.fromRGB(245, 206, 72),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = model,
		})
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(245, 206, 72)
		light.Brightness = 0
		light.Range = 30
		light.Parent = lightPart
		table.insert(lights, light)
	end

	return lights, emitter
end

-- Lightweight 2D fan silhouettes along a stadium tier using a single SurfaceGui strip
local function add2DFanRow(
	parent: Instance,
	name: string,
	cf: CFrame,
	width: number,
	faceNormal: Enum.NormalId,
	seed: number
)
	local strip = makePart({
		Name = name,
		Size = Vector3.new(width, 2.7, 0.2),
		CFrame = cf,
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = parent,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Name = "FanSprites"
	gui.Face = faceNormal
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 12
	gui.LightInfluence = 0.85
	gui.AlwaysOnTop = false
	gui.Parent = strip

	local container = Instance.new("Frame")
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundTransparency = 1
	container.Parent = gui

	local fanColors = {
		Color3.fromRGB(48, 102, 196),
		Color3.fromRGB(192, 58, 66),
		Color3.fromRGB(224, 178, 54),
		Color3.fromRGB(232, 236, 242),
		Color3.fromRGB(64, 148, 128),
		Color3.fromRGB(72, 84, 106),
	}
	local skinColors = {
		Color3.fromRGB(218, 176, 144),
		Color3.fromRGB(186, 140, 108),
		Color3.fromRGB(136, 98, 72),
	}

	local rng = Random.new(seed)
	local count = math.clamp(math.floor(width / 4.8), 10, 42)
	local slotW = 1 / count

	for i = 0, count - 1 do
		-- Leave natural empty seat gaps so the crowd reads organically
		if rng:NextNumber() < 0.22 then
			continue
		end

		local shirtCol = fanColors[rng:NextInteger(1, #fanColors)]
		local skinCol = skinColors[rng:NextInteger(1, #skinColors)]
		local jitterX = (rng:NextNumber() - 0.5) * slotW * 0.28
		local heightScale = rng:NextNumber(0.85, 1.05)

		-- Torso silhouette
		local body = Instance.new("Frame")
		body.Size = UDim2.new(slotW * 0.56, 0, 0.50 * heightScale, 0)
		body.Position = UDim2.new(i * slotW + slotW * 0.22 + jitterX, 0, 1 - 0.50 * heightScale, 0)
		body.BackgroundColor3 = shirtCol
		body.BorderSizePixel = 0
		body.Parent = container
		local bodyCorner = Instance.new("UICorner")
		bodyCorner.CornerRadius = UDim.new(0.35, 0)
		bodyCorner.Parent = body

		-- Head silhouette
		local head = Instance.new("Frame")
		head.Size = UDim2.new(slotW * 0.30, 0, 0.28 * heightScale, 0)
		head.Position = UDim2.new(i * slotW + slotW * 0.35 + jitterX, 0, 1 - 0.80 * heightScale, 0)
		head.BackgroundColor3 = skinCol
		head.BorderSizePixel = 0
		head.Parent = container
		local headCorner = Instance.new("UICorner")
		headCorner.CornerRadius = UDim.new(0.5, 0)
		headCorner.Parent = head
	end
end

-- Simple background scenery outside the stadium: outer grass skirt, trees, and distant low skyline
local function buildOutsideEnvironment(parent: Instance, boardOffsetX: number, boardOffsetZ: number)
	local envFolder = Instance.new("Folder")
	envFolder.Name = "OutsideEnvironment"
	envFolder.Parent = parent

	-- Broad natural meadow skirt extending cleanly to the horizon
	makePart({
		Name = "HorizonGround",
		Size = Vector3.new(1500, 4, 1500),
		Position = Vector3.new(0, -2.5, 0),
		Color = Color3.fromRGB(98, 146, 86),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = true,
		CanQuery = false,
		CastShadow = false,
		Parent = envFolder,
	})

	local rng = Random.new(2026)

	-- Perimeter stylized trees outside the stadium walls
	local foliageColors = {
		Color3.fromRGB(68, 128, 66),
		Color3.fromRGB(80, 140, 74),
		Color3.fromRGB(60, 116, 60),
	}
	local trunkColor = Color3.fromRGB(108, 82, 62)

	local function spawnTree(x: number, z: number)
		local trunkH = rng:NextNumber(8, 14)
		local canopyD = rng:NextNumber(11, 17)
		makePart({
			Name = "BgTreeTrunk",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(trunkH, 1.8, 1.8),
			CFrame = CFrame.new(x, trunkH / 2 - 0.5, z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = trunkColor,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})
		makePart({
			Name = "BgTreeCanopy",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(canopyD, canopyD * 0.9, canopyD),
			Position = Vector3.new(x, trunkH + canopyD * 0.3, z),
			Color = foliageColors[rng:NextInteger(1, #foliageColors)],
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})
	end

	-- Ring of trees outside the stadium perimeter
	for angleIdx = 1, 34 do
		local angle = (angleIdx / 34) * math.pi * 2
		local rx = (boardOffsetX + 78) + rng:NextNumber(0, 55)
		local rz = (boardOffsetZ + 78) + rng:NextNumber(0, 55)
		spawnTree(math.cos(angle) * rx, math.sin(angle) * rz)
	end

	-- Distant low-rise skyline blocks on the horizon (muted soft tones so pitch stays the focal point)
	local buildingColors = {
		Color3.fromRGB(168, 178, 192),
		Color3.fromRGB(154, 166, 182),
		Color3.fromRGB(182, 186, 194),
		Color3.fromRGB(142, 156, 174),
	}

	for b = 1, 36 do
		local angle = (b / 36) * math.pi * 2 + rng:NextNumber(-0.04, 0.04)
		local distX = (boardOffsetX + 185) + rng:NextNumber(0, 95)
		local distZ = (boardOffsetZ + 185) + rng:NextNumber(0, 95)
		local w = rng:NextNumber(22, 46)
		local d = rng:NextNumber(22, 42)
		local h = rng:NextNumber(26, 78)
		makePart({
			Name = "SkylineBuilding_" .. tostring(b),
			Size = Vector3.new(w, h, d),
			Position = Vector3.new(math.cos(angle) * distX, h / 2 - 1, math.sin(angle) * distZ),
			Color = buildingColors[rng:NextInteger(1, #buildingColors)],
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})
	end
end

local function buildStadiumSurroundings(parent: Instance): (TextLabel?, TextLabel?, TextLabel?)
	local stadiumFolder = Instance.new("Folder")
	stadiumFolder.Name = "Stadium"
	stadiumFolder.Parent = parent

	local halfL = Config.Pitch.Length / 2
	local halfW = Config.Pitch.Width / 2
	local pad = Config.Pitch.ApronPadding

	local boardHeight = 3.5
	local boardY = boardHeight / 2
	local boardOffsetX = halfW + 17
	local boardOffsetZ = halfL + 19

	-- Clean, balanced non-neon perimeter boards with rounded top rails
	local boardBlue = Color3.fromRGB(36, 88, 166)
	local boardTeal = Color3.fromRGB(32, 118, 146)
	local railWhite = Color3.fromRGB(236, 240, 244)

	for _, sideX in { -boardOffsetX, boardOffsetX } do
		makePart({
			Name = "SideBoard",
			Size = Vector3.new(1.3, boardHeight, boardOffsetZ * 2),
			Position = Vector3.new(sideX, boardY, 0),
			Color = boardBlue,
			Parent = stadiumFolder,
		})
		makePart({
			Name = "SideBoardRail",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(boardOffsetZ * 2, 0.65, 0.65),
			CFrame = CFrame.new(sideX, boardHeight, 0) * CFrame.Angles(0, math.rad(90), 0),
			Color = railWhite,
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
			Parent = stadiumFolder,
		})
		makePart({
			Name = "EndBoardRail",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(boardOffsetX * 2, 0.65, 0.65),
			CFrame = CFrame.new(0, boardHeight, sideZ),
			Color = railWhite,
			CanQuery = false,
			Parent = stadiumFolder,
		})
	end

	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			makePart({
				Name = "CornerBoardCap",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(boardHeight + 0.4, 1.8, 1.8),
				CFrame = CFrame.new(sx * boardOffsetX, boardY, sz * boardOffsetZ) * CFrame.Angles(0, 0, math.rad(90)),
				Color = railWhite,
				CanQuery = false,
				Parent = stadiumFolder,
			})
		end
	end

	-- Invisible safety containment walls behind boards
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

	-- Complete, intentional tiered spectator stands surrounding all four sides + closed corners
	local tierCount = 5
	local concreteColor = Color3.fromRGB(198, 204, 212)
	local exteriorWallColor = Color3.fromRGB(168, 176, 188)
	local seatColors = {
		Color3.fromRGB(48, 96, 172),
		Color3.fromRGB(62, 114, 188),
		Color3.fromRGB(42, 84, 154),
	}

	local sideStandLen = boardOffsetZ * 2 + 12
	local endStandLen = boardOffsetX * 2 + 12

	for tier = 1, tierCount do
		local tierY = 2.8 + tier * 3.0
		local tierOffset = 6 + tier * 4.8
		local seatCol = seatColors[((tier - 1) % #seatColors) + 1]

		for _, sign in { -1, 1 } do
			local sx = sign * (boardOffsetX + tierOffset)
			makePart({
				Name = "SideStandTier",
				Size = Vector3.new(4.6, 2.8, sideStandLen + tier * 6),
				Position = Vector3.new(sx, tierY, 0),
				Color = seatCol,
				CanQuery = false,
				Parent = stadiumFolder,
			})

			local sz = sign * (boardOffsetZ + tierOffset)
			makePart({
				Name = "EndStandTier",
				Size = Vector3.new(endStandLen + tier * 6, 2.8, 4.6),
				Position = Vector3.new(0, tierY, sz),
				Color = seatCol,
				CanQuery = false,
				Parent = stadiumFolder,
			})

			-- Add lightweight 2D fan silhouettes on tiers 1, 3, and 5 (secondary, non-distracting)
			if tier == 1 or tier == 3 or tier == 5 then
				local sideFanX = sx - sign * 2.15
				local sideCF = CFrame.new(sideFanX, tierY + 2.6, 0) * CFrame.Angles(0, math.rad(90), 0)
				local sideFace = if sign > 0 then Enum.NormalId.Back else Enum.NormalId.Front
				add2DFanRow(stadiumFolder, "SideFans_" .. tostring(tier), sideCF, sideStandLen * 0.9, sideFace, tier * 100 + (if sign > 0 then 1 else 2))

				local endFanZ = sz - sign * 2.15
				local endCF = CFrame.new(0, tierY + 2.6, endFanZ)
				local endFace = if sign > 0 then Enum.NormalId.Front else Enum.NormalId.Back
				add2DFanRow(stadiumFolder, "EndFans_" .. tostring(tier), endCF, endStandLen * 0.88, endFace, tier * 200 + (if sign > 0 then 3 else 4))
			end
		end
	end

	-- Outer stadium concourse backing walls closing the entire bowl cleanly
	local outerX = boardOffsetX + 32.5
	local outerZ = boardOffsetZ + 32.5
	for _, sign in { -1, 1 } do
		makePart({
			Name = "OuterWallSide",
			Size = Vector3.new(2.4, 24, outerZ * 2 + 2),
			Position = Vector3.new(sign * outerX, 12, 0),
			Color = exteriorWallColor,
			CanQuery = false,
			Parent = stadiumFolder,
		})
		makePart({
			Name = "OuterWallEnd",
			Size = Vector3.new(outerX * 2 + 2, 24, 2.4),
			Position = Vector3.new(0, 12, sign * outerZ),
			Color = exteriorWallColor,
			CanQuery = false,
			Parent = stadiumFolder,
		})
	end

	-- Clean stadium roof canopies on both sides + end fascia trim
	for _, sign in { -1, 1 } do
		local roofX = sign * (boardOffsetX + 19)
		makePart({
			Name = "StandRoof",
			Size = Vector3.new(28, 1.5, outerZ * 2),
			Position = Vector3.new(roofX, 26, 0),
			Color = concreteColor,
			CanQuery = false,
			Parent = stadiumFolder,
		})
		makePart({
			Name = "StandRoofTrim",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(outerZ * 2, 1.5, 1.5),
			CFrame = CFrame.new(roofX - sign * 14, 26, 0) * CFrame.Angles(0, math.rad(90), 0),
			Color = Color3.fromRGB(48, 102, 178),
			CanQuery = false,
			Parent = stadiumFolder,
		})

		-- End-stand overhang canopy
		local roofZ = sign * (boardOffsetZ + 22)
		makePart({
			Name = "EndStandRoof",
			Size = Vector3.new(outerX * 2, 1.5, 22),
			Position = Vector3.new(0, 26, roofZ),
			Color = concreteColor,
			CanQuery = false,
			Parent = stadiumFolder,
		})
	end

	-- Non-neon corner floodlight towers
	local towerDistX = outerX + 4
	local towerDistZ = outerZ + 4
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local tx = sx * towerDistX
			local tz = sz * towerDistZ
			makePart({
				Name = "FloodlightPole",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(62, 2.4, 2.4),
				CFrame = CFrame.new(tx, 31, tz) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(186, 194, 204),
				CanQuery = false,
				Parent = stadiumFolder,
			})
			makePart({
				Name = "FloodlightHead",
				Size = Vector3.new(12, 5.0, 2.2),
				CFrame = CFrame.lookAt(Vector3.new(tx, 62, tz), Vector3.new(0, 0, 0)),
				Color = Color3.fromRGB(238, 240, 236),
				Material = Enum.Material.SmoothPlastic,
				CanQuery = false,
				CastShadow = false,
				Parent = stadiumFolder,
			})
		end
	end

	-- 3D Stadium Scoreboard mounted cleanly above Away-End roof
	local boardPos = Vector3.new(0, 35, -(boardOffsetZ + 20))
	local boardFrame = makePart({
		Name = "StadiumScoreboard",
		Size = Vector3.new(52, 15, 2.2),
		Position = boardPos,
		Color = Color3.fromRGB(28, 36, 48),
		CanQuery = false,
		Parent = stadiumFolder,
	})
	for _, px in { -18, 18 } do
		makePart({
			Name = "ScoreboardPillar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(11, 2.0, 2.0),
			CFrame = CFrame.new(px, 29.5, boardPos.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = concreteColor,
			CanQuery = false,
			Parent = stadiumFolder,
		})
	end

	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Name = "ScoreboardDisplay"
	surfaceGui.Face = Enum.NormalId.Back
	surfaceGui.CanvasSize = Vector2.new(960, 280)
	surfaceGui.LightInfluence = 0.25
	surfaceGui.AlwaysOnTop = false
	surfaceGui.Parent = boardFrame

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
	bg.BorderSizePixel = 0
	bg.Parent = surfaceGui

	local scoreLabel = Instance.new("TextLabel")
	scoreLabel.Name = "ScoreLabel"
	scoreLabel.Size = UDim2.new(1, 0, 0.55, 0)
	scoreLabel.Position = UDim2.new(0, 0, 0.06, 0)
	scoreLabel.BackgroundTransparency = 1
	scoreLabel.Font = Enum.Font.GothamBlack
	scoreLabel.TextColor3 = Color3.fromRGB(246, 248, 252)
	scoreLabel.TextScaled = true
	scoreLabel.Text = "HOME  0  -  0  AWAY"
	scoreLabel.Parent = bg

	local timerLabel = Instance.new("TextLabel")
	timerLabel.Name = "TimerLabel"
	timerLabel.Size = UDim2.new(0.4, 0, 0.28, 0)
	timerLabel.Position = UDim2.new(0.3, 0, 0.64, 0)
	timerLabel.BackgroundColor3 = Color3.fromRGB(40, 102, 204)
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
	bannerLabel.BackgroundColor3 = Color3.fromRGB(238, 192, 36)
	bannerLabel.BackgroundTransparency = 0.05
	bannerLabel.Font = Enum.Font.GothamBlack
	bannerLabel.TextColor3 = Color3.fromRGB(18, 24, 36)
	bannerLabel.TextScaled = true
	bannerLabel.Text = "GOAL!"
	bannerLabel.Visible = false
	bannerLabel.ZIndex = 5
	bannerLabel.Parent = bg

	-- Build outside trees and distant skyline
	buildOutsideEnvironment(parent, boardOffsetX, boardOffsetZ)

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
		"OpponentDummy",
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

	-- Natural stadium apron turf
	local baseGround = makePart({
		Name = "StadiumApron",
		Size = Vector3.new(pitchWidth + pad * 2 + 56, 4, pitchLength + pad * 2 + 56),
		Position = Vector3.new(0, -2.02, 0),
		Color = Color3.fromRGB(64, 128, 60),
		Material = Enum.Material.SmoothPlastic,
		CastShadow = false,
		Parent = root,
	})
	baseGround.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.50, 0.24, 1, 1)

	-- Fresh natural green mowed turf stripes (non-neon, comfortable contrast for ball & lines)
	local stripesFolder = Instance.new("Folder")
	stripesFolder.Name = "PitchTurf"
	stripesFolder.Parent = root

	local stripeCount = 18
	local stripeLength = pitchLength / stripeCount
	local lightGrass = Color3.fromRGB(82, 152, 74)
	local darkGrass = Color3.fromRGB(72, 140, 66)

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
		stripe.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.50, 0.26, 1, 1)
	end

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
		Color = Color3.fromRGB(244, 246, 248),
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
			Color = Color3.fromRGB(244, 246, 248),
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
			Size = Vector3.new(5.0, 0.20, 0.20),
			CFrame = CFrame.new(c.x, 2.5, c.z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(242, 244, 248),
			CanCollide = false,
			CanQuery = false,
			Parent = root,
		})
		makePart({
			Name = "CornerFlag_" .. tostring(idx),
			Size = Vector3.new(1.4, 0.90, 0.08),
			Position = Vector3.new(c.x + (if c.x < 0 then 0.7 else -0.7), 4.45, c.z),
			Color = Color3.fromRGB(228, 124, 34),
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
