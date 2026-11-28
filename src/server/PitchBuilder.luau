--!strict
-- Clears legacy/clutter scene objects and builds a high-clarity, broadcast-grade
-- football stadium:
-- - Zero blur / ultra-clear long render distance (opposite goal & net crisp from 380+ studs)
-- - Golden-afternoon sunlight, soft shadows, volumetric 3D sky clouds, Roblox 2022 PBR materials
-- - Detailed stadium architecture: structural roof trusses, concrete stand stairways,
--   glass safety railings, pitchside ad-boards, covered team dugouts, and scenic hills/skyline.

local Lighting = game:GetService("Lighting")
local MaterialService = game:GetService("MaterialService")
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
		Size = Vector3.new(width, 0.08, length + width * 0.45),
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

-- Crisp golden-afternoon broadcast stadium lighting with ultra-clean long-distance visibility
local function configureLighting()
	pcall(function()
		MaterialService.Use2022Materials = true
	end)

	-- Golden-afternoon angle casts clean architectural shadows across the grass and stands
	Lighting.ClockTime = 15.6
	Lighting.GeographicLatitude = 36
	Lighting.Brightness = 2.65
	Lighting.Ambient = Color3.fromRGB(108, 122, 138)
	Lighting.OutdoorAmbient = Color3.fromRGB(134, 152, 174)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 244, 224)
	Lighting.ColorShift_Bottom = Color3.fromRGB(104, 126, 114)
	Lighting.EnvironmentDiffuseScale = 0.85
	Lighting.EnvironmentSpecularScale = 0.55
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.32
	Lighting.ExposureCompensation = 0.05
	Lighting.FogStart = 100000
	Lighting.FogEnd = 100000

	for _, child in Lighting:GetChildren() do
		if
			child:IsA("Atmosphere")
			or child:IsA("BloomEffect")
			or child:IsA("ColorCorrectionEffect")
			or child:IsA("DepthOfFieldEffect")
			or child:IsA("SunRaysEffect")
			or child:IsA("Sky")
		then
			child:Destroy()
		end
	end

	local sky = Instance.new("Sky")
	sky.Name = "BroadcastDaySky"
	sky.CelestialBodiesShown = true
	sky.SunAngularSize = 16
	sky.StarCount = 0
	sky.Parent = Lighting

	-- Ultra-clean low-density atmosphere: ZERO fog veil over the far goal at 380 studs!
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.035
	atmosphere.Offset = 0.65
	atmosphere.Color = Color3.fromRGB(196, 222, 248)
	atmosphere.Decay = Color3.fromRGB(130, 166, 212)
	atmosphere.Glare = 0.05
	atmosphere.Haze = 0.06
	atmosphere.Parent = Lighting

	local sunRays = Instance.new("SunRaysEffect")
	sunRays.Intensity = 0.04
	sunRays.Spread = 0.55
	sunRays.Parent = Lighting

	-- Restrained specular sheen only on bright sunlight highlights (no neon washout)
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.12
	bloom.Size = 18
	bloom.Threshold = 1.35
	bloom.Parent = Lighting

	local colorCorrection = Instance.new("ColorCorrectionEffect")
	colorCorrection.Brightness = 0.02
	colorCorrection.Contrast = 0.09
	colorCorrection.Saturation = 0.10
	colorCorrection.Parent = Lighting

	-- Add crisp volumetric 3D clouds to Terrain sky
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		for _, child in terrain:GetChildren() do
			if child:IsA("Clouds") then
				child:Destroy()
			end
		end
		local clouds = Instance.new("Clouds")
		clouds.Name = "StadiumClouds"
		clouds.Cover = 0.42
		clouds.Density = 0.55
		clouds.Color = Color3.fromRGB(252, 250, 246)
		clouds.Parent = terrain
	end
end

local function buildGoal(parent: Instance, name: string, goalZ: number, outwardDir: number): ({ PointLight }, ParticleEmitter?)
	local model = Instance.new("Model")
	model.Name = name
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end)
	model.Parent = parent

	local halfW = Config.Goal.Width / 2
	local height = Config.Goal.Height
	local depth = Config.Goal.Depth
	local thick = Config.Goal.PostThickness
	local backZ = goalZ + outwardDir * depth
	local postColor = Color3.fromRGB(254, 255, 255)
	local postProps = PhysicalProperties.new(1, 0.2, 0.72, 1, 1)

	local leftPost = makePart({
		Name = "LeftPost",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, thick, thick),
		CFrame = CFrame.new(-halfW, height / 2, goalZ) * CFrame.Angles(0, 0, math.rad(90)),
		Color = postColor,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	leftPost.CustomPhysicalProperties = postProps

	local rightPost = makePart({
		Name = "RightPost",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, thick, thick),
		CFrame = CFrame.new(halfW, height / 2, goalZ) * CFrame.Angles(0, 0, math.rad(90)),
		Color = postColor,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	rightPost.CustomPhysicalProperties = postProps

	local crossbar = makePart({
		Name = "Crossbar",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(Config.Goal.Width, thick, thick),
		CFrame = CFrame.new(0, height, goalZ),
		Color = postColor,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	crossbar.CustomPhysicalProperties = postProps

	for _, sideX in { -halfW, halfW } do
		makePart({
			Name = "CornerJoint",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(thick * 1.06, thick * 1.06, thick * 1.06),
			Position = Vector3.new(sideX, height, goalZ),
			Color = postColor,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CanQuery = false,
			Parent = model,
		})
	end

	-- Bold rear support stanchions
	local frameColor = Color3.fromRGB(218, 224, 232)
	local barThick = 0.50
	makePart({
		Name = "BackBarTop",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(Config.Goal.Width, barThick, barThick),
		CFrame = CFrame.new(0, height - 0.8, backZ),
		Color = frameColor,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	makePart({
		Name = "BackBarBottom",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(Config.Goal.Width, barThick, barThick),
		CFrame = CFrame.new(0, 0.25, backZ),
		Color = frameColor,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	for _, sideX in { -halfW, halfW } do
		makePart({
			Name = "BackPost",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(height - 0.8, barThick, barThick),
			CFrame = CFrame.new(sideX, (height - 0.8) / 2, backZ) * CFrame.Angles(0, 0, math.rad(90)),
			Color = frameColor,
			Material = Enum.Material.Metal,
			Parent = model,
		})
		makePart({
			Name = "TopSideBar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(depth, barThick, barThick),
			CFrame = CFrame.new(sideX, height - 0.4, goalZ + outwardDir * (depth / 2)) * CFrame.Angles(0, math.rad(90), 0),
			Color = frameColor,
			Material = Enum.Material.Metal,
			Parent = model,
		})
		makePart({
			Name = "BottomSideBar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(depth, barThick, barThick),
			CFrame = CFrame.new(sideX, 0.25, goalZ + outwardDir * (depth / 2)) * CFrame.Angles(0, math.rad(90), 0),
			Color = frameColor,
			Material = Enum.Material.Metal,
			Parent = model,
		})
	end

	-- Recessed soft-catch invisible colliders so shots pocket deep into the hanging rope net
	local netProps = PhysicalProperties.new(0.5, 1.0, 0.02, 1, 1)
	local backBulgeAllowance = 2.6
	local sideBulgeAllowance = 1.6
	local topBulgeAllowance = 1.4
	local catchBackZ = backZ + outwardDir * backBulgeAllowance
	local catchDepth = depth + backBulgeAllowance
	local catchMidZ = goalZ + outwardDir * (catchDepth / 2)

	local backNet = makePart({
		Name = "BackNet",
		Size = Vector3.new(Config.Goal.Width + sideBulgeAllowance * 2, height + topBulgeAllowance, 0.6),
		Position = Vector3.new(0, (height + topBulgeAllowance) / 2, catchBackZ),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanQuery = false,
		CastShadow = false,
		Parent = model,
	})
	backNet.CustomPhysicalProperties = netProps

	local topNet = makePart({
		Name = "TopNet",
		Size = Vector3.new(Config.Goal.Width + sideBulgeAllowance * 2, 0.6, catchDepth),
		Position = Vector3.new(0, height + topBulgeAllowance, catchMidZ),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanQuery = false,
		CastShadow = false,
		Parent = model,
	})
	topNet.CustomPhysicalProperties = netProps

	for _, sideX in { -(halfW + sideBulgeAllowance), halfW + sideBulgeAllowance } do
		local sideNet = makePart({
			Name = "SideNet",
			Size = Vector3.new(0.6, height + topBulgeAllowance, catchDepth),
			Position = Vector3.new(sideX, (height + topBulgeAllowance) / 2, catchMidZ),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
			Parent = model,
		})
		sideNet.CustomPhysicalProperties = netProps
	end

	-- Anchor for 60Hz Verlet hanging rope net simulation (NetSimulator.luau)
	local netAnchor = makePart({
		Name = "NetAnchor",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(0, 0, goalZ),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = model,
	})
	netAnchor:SetAttribute("GoalZ", goalZ)
	netAnchor:SetAttribute("OutwardDir", outwardDir)
	netAnchor:SetAttribute("Width", Config.Goal.Width)
	netAnchor:SetAttribute("Height", height)
	netAnchor:SetAttribute("Depth", depth)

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
		ColorSequenceKeypoint.new(0, Color3.fromRGB(250, 204, 42)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(64, 168, 245)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(250, 252, 255)),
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
			Color = Color3.fromRGB(250, 212, 72),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = model,
		})
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(250, 212, 72)
		light.Brightness = 0
		light.Range = 32
		light.Parent = lightPart
		table.insert(lights, light)
	end

	return lights, emitter
end

-- Crisp high-res pitchside advertising banner strip on perimeter boards
local function addAdBoardBanner(boardPart: Part, face: Enum.NormalId, text: string, bgColor: Color3, accentColor: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "AdBoardBanner"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.LightInfluence = 0.65
	gui.AlwaysOnTop = false
	gui.Parent = boardPart

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = bgColor
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local accentBar = Instance.new("Frame")
	accentBar.Size = UDim2.new(1, 0, 0.16, 0)
	accentBar.Position = UDim2.new(0, 0, 0.84, 0)
	accentBar.BackgroundColor3 = accentColor
	accentBar.BorderSizePixel = 0
	accentBar.Parent = bg

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0.78, 0)
	label.Position = UDim2.new(0, 0, 0.04, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = Color3.fromRGB(246, 250, 255)
	label.TextScaled = true
	label.Text = text
	label.Parent = bg
end

-- Covered glass-roof sideline team dugouts for authentic stadium atmosphere
local function buildTeamDugout(parent: Instance, xPos: number, zCenter: number, facingSign: number)
	local dugoutW = 24
	local dugoutD = 5.4
	local dugoutH = 5.6
	local frameCol = Color3.fromRGB(36, 44, 58)

	-- Base platform
	makePart({
		Name = "DugoutFloor",
		Size = Vector3.new(dugoutD, 0.4, dugoutW),
		Position = Vector3.new(xPos, 0.2, zCenter),
		Color = Color3.fromRGB(168, 174, 184),
		Material = Enum.Material.Concrete,
		CanQuery = false,
		Parent = parent,
	})

	-- Bench seat
	makePart({
		Name = "DugoutBench",
		Size = Vector3.new(1.8, 1.3, dugoutW - 2.4),
		Position = Vector3.new(xPos - facingSign * 0.9, 1.1, zCenter),
		Color = Color3.fromRGB(32, 92, 196),
		Material = Enum.Material.Fabric,
		CanQuery = false,
		Parent = parent,
	})

	-- Clear architectural glass rear wall & curved shelter roof
	makePart({
		Name = "DugoutGlassBack",
		Size = Vector3.new(0.25, dugoutH, dugoutW),
		Position = Vector3.new(xPos - facingSign * (dugoutD / 2 - 0.2), dugoutH / 2 + 0.3, zCenter),
		Color = Color3.fromRGB(210, 232, 248),
		Material = Enum.Material.Glass,
		Transparency = 0.42,
		CanQuery = false,
		Parent = parent,
	})
	makePart({
		Name = "DugoutGlassRoof",
		Size = Vector3.new(dugoutD + 0.4, 0.25, dugoutW + 0.4),
		CFrame = CFrame.new(xPos, dugoutH + 0.4, zCenter) * CFrame.Angles(0, 0, math.rad(-facingSign * 8)),
		Color = Color3.fromRGB(210, 232, 248),
		Material = Enum.Material.Glass,
		Transparency = 0.36,
		CanQuery = false,
		Parent = parent,
	})

	-- Steel end ribs
	for _, zOff in { -(dugoutW / 2), 0, dugoutW / 2 } do
		makePart({
			Name = "DugoutRib",
			Size = Vector3.new(0.35, dugoutH, 0.35),
			Position = Vector3.new(xPos - facingSign * (dugoutD / 2 - 0.2), dugoutH / 2 + 0.3, zCenter + zOff),
			Color = frameCol,
			Material = Enum.Material.Metal,
			CanQuery = false,
			Parent = parent,
		})
	end
end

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
		Size = Vector3.new(width, 2.8, 0.2),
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
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0.85
	gui.AlwaysOnTop = false
	gui.ClipsDescendants = true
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
	local count = math.clamp(math.floor(width / 5.2), 10, 44)
	local slotW = 1 / count

	for i = 0, count - 1 do
		if rng:NextNumber() < 0.20 then
			continue
		end

		local shirtCol = fanColors[rng:NextInteger(1, #fanColors)]
		local skinCol = skinColors[rng:NextInteger(1, #skinColors)]
		local jitterX = (rng:NextNumber() - 0.5) * slotW * 0.26
		local heightScale = rng:NextNumber(0.86, 1.04)

		local body = Instance.new("Frame")
		body.Size = UDim2.new(slotW * 0.56, 0, 0.50 * heightScale, 0)
		body.Position = UDim2.new(i * slotW + slotW * 0.22 + jitterX, 0, 1 - 0.50 * heightScale, 0)
		body.BackgroundColor3 = shirtCol
		body.BorderSizePixel = 0
		body.Parent = container
		local bodyCorner = Instance.new("UICorner")
		bodyCorner.CornerRadius = UDim.new(0.35, 0)
		bodyCorner.Parent = body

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

local function buildOutsideEnvironment(parent: Instance, boardOffsetX: number, boardOffsetZ: number)
	local envFolder = Instance.new("Folder")
	envFolder.Name = "OutsideEnvironment"
	envFolder.Parent = parent

	makePart({
		Name = "HorizonGround",
		Size = Vector3.new(1900, 4, 1900),
		Position = Vector3.new(0, -2.5, 0),
		Color = Color3.fromRGB(86, 134, 74),
		Material = Enum.Material.Grass,
		CanCollide = true,
		CanQuery = false,
		CastShadow = false,
		Parent = envFolder,
	})

	local rng = Random.new(2026)

	-- Soft distant green rolling hills framing the outer skyline
	for hIdx = 1, 14 do
		local angle = (hIdx / 14) * math.pi * 2
		local rx = boardOffsetX + 360 + rng:NextNumber(0, 110)
		local rz = boardOffsetZ + 360 + rng:NextNumber(0, 110)
		local hillW = rng:NextNumber(190, 280)
		local hillH = rng:NextNumber(42, 82)
		makePart({
			Name = "DistantHill_" .. tostring(hIdx),
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(hillW, hillH, hillW),
			Position = Vector3.new(math.cos(angle) * rx, -hillH * 0.2, math.sin(angle) * rz),
			Color = Color3.fromRGB(88, 132, 84),
			Material = Enum.Material.Grass,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})
	end

	-- Multi-cluster scenic trees outside the stadium
	local foliageColors = {
		Color3.fromRGB(64, 124, 62),
		Color3.fromRGB(78, 138, 70),
		Color3.fromRGB(56, 112, 56),
	}
	local trunkColor = Color3.fromRGB(108, 82, 62)

	local function spawnTree(x: number, z: number)
		local trunkH = rng:NextNumber(10, 16)
		local canopyD = rng:NextNumber(13, 19)
		makePart({
			Name = "BgTreeTrunk",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(trunkH, 2.2, 2.2),
			CFrame = CFrame.new(x, trunkH / 2 - 0.5, z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = trunkColor,
			Material = Enum.Material.Wood,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})
		local col = foliageColors[rng:NextInteger(1, #foliageColors)]
		makePart({
			Name = "BgTreeCanopyMain",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(canopyD, canopyD * 0.88, canopyD),
			Position = Vector3.new(x, trunkH + canopyD * 0.28, z),
			Color = col,
			Material = Enum.Material.LeafyGrass,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})
		makePart({
			Name = "BgTreeCanopySide",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(canopyD * 0.72, canopyD * 0.7, canopyD * 0.72),
			Position = Vector3.new(x + canopyD * 0.26, trunkH + canopyD * 0.14, z - canopyD * 0.18),
			Color = foliageColors[rng:NextInteger(1, #foliageColors)],
			Material = Enum.Material.LeafyGrass,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})
	end

	for angleIdx = 1, 36 do
		local angle = (angleIdx / 36) * math.pi * 2
		local rx = (boardOffsetX + 86) + rng:NextNumber(0, 60)
		local rz = (boardOffsetZ + 86) + rng:NextNumber(0, 60)
		spawnTree(math.cos(angle) * rx, math.sin(angle) * rz)
	end

	-- Varied distant skyline towers
	local buildingColors = {
		Color3.fromRGB(168, 178, 194),
		Color3.fromRGB(152, 166, 184),
		Color3.fromRGB(182, 188, 198),
		Color3.fromRGB(140, 156, 176),
	}

	for b = 1, 38 do
		local angle = (b / 38) * math.pi * 2 + rng:NextNumber(-0.04, 0.04)
		local distX = (boardOffsetX + 205) + rng:NextNumber(0, 105)
		local distZ = (boardOffsetZ + 205) + rng:NextNumber(0, 105)
		local w = rng:NextNumber(24, 48)
		local d = rng:NextNumber(24, 44)
		local h = rng:NextNumber(30, 92)
		makePart({
			Name = "SkylineBuilding_" .. tostring(b),
			Size = Vector3.new(w, h, d),
			Position = Vector3.new(math.cos(angle) * distX, h / 2 - 1, math.sin(angle) * distZ),
			Color = buildingColors[rng:NextInteger(1, #buildingColors)],
			Material = Enum.Material.Concrete,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})
	end
end

local function buildStadiumSurroundings(parent: Instance): (TextLabel?, TextLabel?, TextLabel?)
	local stadiumModel = Instance.new("Model")
	stadiumModel.Name = "Stadium"
	pcall(function()
		stadiumModel.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end)
	stadiumModel.Parent = parent

	local halfL = Config.Pitch.Length / 2
	local halfW = Config.Pitch.Width / 2

	local boardHeight = 3.8
	local boardY = boardHeight / 2
	local boardOffsetX = halfW + 19
	local boardOffsetZ = halfL + 21

	local boardBlue = Color3.fromRGB(26, 68, 140)
	local boardTeal = Color3.fromRGB(22, 92, 126)
	local railWhite = Color3.fromRGB(240, 244, 248)

	-- Pitchside advertising boards with crisp SurfaceGui banners & metallic rails
	for _, sideX in { -boardOffsetX, boardOffsetX } do
		local board = makePart({
			Name = "SideBoard",
			Size = Vector3.new(1.4, boardHeight, boardOffsetZ * 2),
			Position = Vector3.new(sideX, boardY, 0),
			Color = boardBlue,
			Parent = stadiumModel,
		})
		addAdBoardBanner(
			board,
			if sideX > 0 then Enum.NormalId.Left else Enum.NormalId.Right,
			"   ROBLOX SLOP ARENA   •   MATCHDAY LIVE   •   CHAMPIONS CUP   •   ROBLOX SLOP ARENA   ",
			boardBlue,
			Color3.fromRGB(246, 198, 42)
		)
		makePart({
			Name = "SideBoardRail",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(boardOffsetZ * 2, 0.72, 0.72),
			CFrame = CFrame.new(sideX, boardHeight, 0) * CFrame.Angles(0, math.rad(90), 0),
			Color = railWhite,
			Material = Enum.Material.Metal,
			CanQuery = false,
			Parent = stadiumModel,
		})
	end

	for _, sideZ in { -boardOffsetZ, boardOffsetZ } do
		local board = makePart({
			Name = "EndBoard",
			Size = Vector3.new(boardOffsetX * 2, boardHeight, 1.4),
			Position = Vector3.new(0, boardY, sideZ),
			Color = boardTeal,
			Parent = stadiumModel,
		})
		addAdBoardBanner(
			board,
			if sideZ > 0 then Enum.NormalId.Front else Enum.NormalId.Back,
			"   ARCADE FOOTBALL   •   POWER SHOT ARENA   •   MATCHDAY   ",
			boardTeal,
			Color3.fromRGB(86, 198, 250)
		)
		makePart({
			Name = "EndBoardRail",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(boardOffsetX * 2, 0.72, 0.72),
			CFrame = CFrame.new(0, boardHeight, sideZ),
			Color = railWhite,
			Material = Enum.Material.Metal,
			CanQuery = false,
			Parent = stadiumModel,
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
				Material = Enum.Material.Metal,
				CanQuery = false,
				Parent = stadiumModel,
			})
		end
	end

	-- Covered glass-roof team dugouts on left technical sideline
	buildTeamDugout(stadiumModel, -(boardOffsetX - 3.6), -36, 1)
	buildTeamDugout(stadiumModel, -(boardOffsetX - 3.6), 36, 1)

	-- Invisible safety containment walls behind boards
	local wallHeight = 76
	for _, sideX in { -(boardOffsetX + 2), boardOffsetX + 2 } do
		makePart({
			Name = "SafetyWallX",
			Size = Vector3.new(2, wallHeight, (boardOffsetZ + 4) * 2),
			Position = Vector3.new(sideX, wallHeight / 2, 0),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
			Parent = stadiumModel,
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
			Parent = stadiumModel,
		})
	end

	local tierCount = 5
	local concreteColor = Color3.fromRGB(198, 204, 214)
	local stairColor = Color3.fromRGB(218, 222, 228)
	local exteriorWallColor = Color3.fromRGB(168, 178, 192)
	local seatColors = {
		Color3.fromRGB(42, 90, 168),
		Color3.fromRGB(56, 108, 186),
		Color3.fromRGB(36, 78, 150),
	}

	local sideStandLen = boardOffsetZ * 2 + 12
	local endStandLen = boardOffsetX * 2 + 12

	for tier = 1, tierCount do
		local tierY = 2.8 + tier * 3.1
		local tierOffset = 6 + tier * 5.0
		local seatCol = seatColors[((tier - 1) % #seatColors) + 1]

		for _, sign in { -1, 1 } do
			local sx = sign * (boardOffsetX + tierOffset)
			makePart({
				Name = "SideStandTier",
				Size = Vector3.new(4.8, 2.9, sideStandLen + tier * 6),
				Position = Vector3.new(sx, tierY, 0),
				Color = seatCol,
				Material = Enum.Material.Concrete,
				CanQuery = false,
				Parent = stadiumModel,
			})

			local sz = sign * (boardOffsetZ + tierOffset)
			makePart({
				Name = "EndStandTier",
				Size = Vector3.new(endStandLen + tier * 6, 2.9, 4.8),
				Position = Vector3.new(0, tierY, sz),
				Color = seatCol,
				Material = Enum.Material.Concrete,
				CanQuery = false,
				Parent = stadiumModel,
			})

			if tier == 1 or tier == 3 or tier == 5 then
				local sideFanX = sx - sign * 2.25
				local sideCF = CFrame.new(sideFanX, tierY + 2.65, 0) * CFrame.Angles(0, math.rad(90), 0)
				local sideFace = if sign > 0 then Enum.NormalId.Back else Enum.NormalId.Front
				add2DFanRow(stadiumModel, "SideFans_" .. tostring(tier), sideCF, sideStandLen * 0.9, sideFace, tier * 100 + (if sign > 0 then 1 else 2))

				local endFanZ = sz - sign * 2.25
				local endCF = CFrame.new(0, tierY + 2.65, endFanZ)
				local endFace = if sign > 0 then Enum.NormalId.Front else Enum.NormalId.Back
				add2DFanRow(stadiumModel, "EndFans_" .. tostring(tier), endCF, endStandLen * 0.88, endFace, tier * 200 + (if sign > 0 then 3 else 4))
			end
		end
	end

	-- Concrete aisle stairways breaking up the seating bowl for realistic stadium depth
	for _, sign in { -1, 1 } do
		for zAisle = -150, 150, 75 do
			makePart({
				Name = "SideStairAisle",
				Size = Vector3.new(27, 1.2, 4.2),
				CFrame = CFrame.new(sign * (boardOffsetX + 20), 12.2, zAisle) * CFrame.Angles(0, 0, math.rad(sign * 31)),
				Color = stairColor,
				Material = Enum.Material.Concrete,
				CanQuery = false,
				Parent = stadiumModel,
			})
		end
		for xAisle = -90, 90, 60 do
			makePart({
				Name = "EndStairAisle",
				Size = Vector3.new(4.2, 1.2, 27),
				CFrame = CFrame.new(xAisle, 12.2, sign * (boardOffsetZ + 20)) * CFrame.Angles(math.rad(-sign * 31), 0, 0),
				Color = stairColor,
				Material = Enum.Material.Concrete,
				CanQuery = false,
				Parent = stadiumModel,
			})
		end
	end

	local outerX = boardOffsetX + 33.5
	local outerZ = boardOffsetZ + 33.5
	for _, sign in { -1, 1 } do
		makePart({
			Name = "OuterWallSide",
			Size = Vector3.new(2.4, 26, outerZ * 2 + 2),
			Position = Vector3.new(sign * outerX, 13, 0),
			Color = exteriorWallColor,
			Material = Enum.Material.Concrete,
			CanQuery = false,
			Parent = stadiumModel,
		})
		makePart({
			Name = "OuterWallEnd",
			Size = Vector3.new(outerX * 2 + 2, 26, 2.4),
			Position = Vector3.new(0, 13, sign * outerZ),
			Color = exteriorWallColor,
			Material = Enum.Material.Concrete,
			CanQuery = false,
			Parent = stadiumModel,
		})
	end

	-- Architectural roof canopies with white steel roof trusses & support columns
	for _, sign in { -1, 1 } do
		local roofX = sign * (boardOffsetX + 19.5)
		makePart({
			Name = "StandRoof",
			Size = Vector3.new(29, 1.4, outerZ * 2),
			Position = Vector3.new(roofX, 27.5, 0),
			Color = concreteColor,
			Material = Enum.Material.Concrete,
			CanQuery = false,
			Parent = stadiumModel,
		})
		makePart({
			Name = "StandRoofTrim",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(outerZ * 2, 1.7, 1.7),
			CFrame = CFrame.new(roofX - sign * 14.5, 27.5, 0) * CFrame.Angles(0, math.rad(90), 0),
			Color = Color3.fromRGB(42, 98, 178),
			Material = Enum.Material.Metal,
			CanQuery = false,
			Parent = stadiumModel,
		})

		-- Steel roof structural ribs spanning each side canopy
		for zRib = -180, 180, 60 do
			makePart({
				Name = "RoofTrussSide",
				Size = Vector3.new(30, 1.6, 1.2),
				Position = Vector3.new(roofX, 28.6, zRib),
				Color = railWhite,
				Material = Enum.Material.Metal,
				CanQuery = false,
				Parent = stadiumModel,
			})
		end

		local roofZ = sign * (boardOffsetZ + 22.5)
		makePart({
			Name = "EndStandRoof",
			Size = Vector3.new(outerX * 2, 1.4, 23),
			Position = Vector3.new(0, 27.5, roofZ),
			Color = concreteColor,
			Material = Enum.Material.Concrete,
			CanQuery = false,
			Parent = stadiumModel,
		})
		makePart({
			Name = "EndRoofTrim",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(outerX * 2, 1.7, 1.7),
			CFrame = CFrame.new(0, 27.5, roofZ - sign * 11.5),
			Color = Color3.fromRGB(42, 98, 178),
			Material = Enum.Material.Metal,
			CanQuery = false,
			Parent = stadiumModel,
		})

		for xRib = -120, 120, 60 do
			makePart({
				Name = "RoofTrussEnd",
				Size = Vector3.new(1.2, 1.6, 24),
				Position = Vector3.new(xRib, 28.6, roofZ),
				Color = railWhite,
				Material = Enum.Material.Metal,
				CanQuery = false,
				Parent = stadiumModel,
			})
		end
	end

	-- Detailed corner floodlight towers with dark backing frames & clean lamp rows
	local towerDistX = outerX + 4
	local towerDistZ = outerZ + 4
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local tx = sx * towerDistX
			local tz = sz * towerDistZ
			makePart({
				Name = "FloodlightPole",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(68, 2.8, 2.8),
				CFrame = CFrame.new(tx, 34, tz) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(186, 194, 206),
				Material = Enum.Material.Metal,
				CanQuery = false,
				Parent = stadiumModel,
			})
			local headCF = CFrame.lookAt(Vector3.new(tx, 68, tz), Vector3.new(0, 0, 0))
			makePart({
				Name = "FloodlightFrame",
				Size = Vector3.new(15, 6.2, 2.2),
				CFrame = headCF,
				Color = Color3.fromRGB(42, 50, 62),
				Material = Enum.Material.Metal,
				CanQuery = false,
				CastShadow = false,
				Parent = stadiumModel,
			})
			makePart({
				Name = "FloodlightLamps",
				Size = Vector3.new(13.6, 4.8, 0.4),
				CFrame = headCF * CFrame.new(0, 0, -1.1),
				Color = Color3.fromRGB(252, 250, 240),
				Material = Enum.Material.SmoothPlastic,
				CanQuery = false,
				CastShadow = false,
				Parent = stadiumModel,
			})
		end
	end

	-- High-resolution 3D Stadium Scoreboard above Away-End roof
	local boardPos = Vector3.new(0, 37.5, -(boardOffsetZ + 20))
	local boardFrame = makePart({
		Name = "StadiumScoreboard",
		Size = Vector3.new(58, 16.5, 2.4),
		Position = boardPos,
		Color = Color3.fromRGB(26, 34, 46),
		Material = Enum.Material.Metal,
		CanQuery = false,
		Parent = stadiumModel,
	})
	for _, px in { -20, 20 } do
		makePart({
			Name = "ScoreboardPillar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(12, 2.2, 2.2),
			CFrame = CFrame.new(px, 31.5, boardPos.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = concreteColor,
			Material = Enum.Material.Metal,
			CanQuery = false,
			Parent = stadiumModel,
		})
	end

	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Name = "ScoreboardDisplay"
	surfaceGui.Face = Enum.NormalId.Back
	surfaceGui.CanvasSize = Vector2.new(1920, 560)
	surfaceGui.LightInfluence = 0.20
	surfaceGui.AlwaysOnTop = false
	surfaceGui.Parent = boardFrame

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(16, 22, 32)
	bg.BorderSizePixel = 0
	bg.Parent = surfaceGui

	local scoreLabel = Instance.new("TextLabel")
	scoreLabel.Name = "ScoreLabel"
	scoreLabel.Size = UDim2.new(1, 0, 0.55, 0)
	scoreLabel.Position = UDim2.new(0, 0, 0.06, 0)
	scoreLabel.BackgroundTransparency = 1
	scoreLabel.Font = Enum.Font.GothamBlack
	scoreLabel.TextColor3 = Color3.fromRGB(250, 252, 255)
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
	corner.CornerRadius = UDim.new(0, 28)
	corner.Parent = timerLabel

	local bannerLabel = Instance.new("TextLabel")
	bannerLabel.Name = "BannerLabel"
	bannerLabel.Size = UDim2.new(1, 0, 0.9, 0)
	bannerLabel.Position = UDim2.new(0, 0, 0.05, 0)
	bannerLabel.BackgroundColor3 = Color3.fromRGB(244, 198, 36)
	bannerLabel.BackgroundTransparency = 0.04
	bannerLabel.Font = Enum.Font.GothamBlack
	bannerLabel.TextColor3 = Color3.fromRGB(16, 22, 32)
	bannerLabel.TextScaled = true
	bannerLabel.Text = "GOAL!"
	bannerLabel.Visible = false
	bannerLabel.ZIndex = 5
	bannerLabel.Parent = bg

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

	-- Deep stadium turf apron
	local baseGround = makePart({
		Name = "StadiumApron",
		Size = Vector3.new(pitchWidth + pad * 2 + 56, 4, pitchLength + pad * 2 + 56),
		Position = Vector3.new(0, -2.02, 0),
		Color = Color3.fromRGB(56, 118, 52),
		Material = Enum.Material.Grass,
		CastShadow = false,
		Parent = root,
	})
	baseGround.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.50, 0.24, 1, 1)

	-- Rich broadcast-contrast mowed grass stripes
	local stripesFolder = Instance.new("Folder")
	stripesFolder.Name = "PitchTurf"
	stripesFolder.Parent = root

	local stripeCount = 18
	local stripeLength = pitchLength / stripeCount
	local lightGrass = Color3.fromRGB(78, 148, 68)
	local darkGrass = Color3.fromRGB(64, 130, 56)

	for i = 0, stripeCount - 1 do
		local zCenter = -halfL + (i + 0.5) * stripeLength
		local stripe = makePart({
			Name = "TurfStripe_" .. tostring(i + 1),
			Size = Vector3.new(pitchWidth + 14, 1.0, stripeLength),
			Position = Vector3.new(0, -0.5, zCenter),
			Color = if i % 2 == 0 then lightGrass else darkGrass,
			Material = Enum.Material.Grass,
			CastShadow = false,
			Parent = stripesFolder,
		})
		stripe.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.50, 0.26, 1, 1)
	end

	-- Subtle worn goalkeeper turf patches right in front of both goals for grounded realism
	for _, endSign in { -1, 1 } do
		makePart({
			Name = "GoalMouthWear_" .. (if endSign < 0 then "Away" else "Home"),
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.04, 16, 12),
			CFrame = CFrame.new(0, 0.015, endSign * (halfL - 5.5)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(96, 126, 68),
			Material = Enum.Material.Grass,
			Transparency = 0.55,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = stripesFolder,
		})
	end

	-- Crisp regulation pitch markings
	local linesFolder = Instance.new("Folder")
	linesFolder.Name = "PitchMarkings"
	linesFolder.Parent = root
	local yLine = 0.04

	makeLine(linesFolder, "TouchlineLeft", Vector3.new(-halfW, yLine, -halfL), Vector3.new(-halfW, yLine, halfL), lineW)
	makeLine(linesFolder, "TouchlineRight", Vector3.new(halfW, yLine, -halfL), Vector3.new(halfW, yLine, halfL), lineW)
	makeLine(linesFolder, "GoalLineAway", Vector3.new(-halfW, yLine, -halfL), Vector3.new(halfW, yLine, -halfL), lineW)
	makeLine(linesFolder, "GoalLineHome", Vector3.new(-halfW, yLine, halfL), Vector3.new(halfW, yLine, halfL), lineW)

	makeLine(linesFolder, "HalfwayLine", Vector3.new(-halfW, yLine, 0), Vector3.new(halfW, yLine, 0), lineW)
	makeArc(linesFolder, "CenterCircle", Vector3.new(0, yLine, 0), Config.Pitch.CenterCircleRadius, 0, math.pi * 2, 56, lineW)
	makePart({
		Name = "CenterSpot",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.08, 2.5, 2.5),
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
			Size = Vector3.new(0.08, 2.1, 2.1),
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
				24,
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
		makeArc(linesFolder, "CornerArc" .. tostring(idx), Vector3.new(c.x, yLine, c.z), cornerR, c.a0, c.a1, 14, lineW)
		makePart({
			Name = "CornerFlagPole_" .. tostring(idx),
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(5.4, 0.24, 0.24),
			CFrame = CFrame.new(c.x, 2.7, c.z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(246, 248, 252),
			Material = Enum.Material.Metal,
			CanCollide = false,
			CanQuery = false,
			Parent = root,
		})
		makePart({
			Name = "CornerFlag_" .. tostring(idx),
			Size = Vector3.new(1.6, 1.0, 0.08),
			Position = Vector3.new(c.x + (if c.x < 0 then 0.8 else -0.8), 4.75, c.z),
			Color = Color3.fromRGB(236, 128, 32),
			Material = Enum.Material.Fabric,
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
