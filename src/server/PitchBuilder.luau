--!strict
-- Clears legacy/clutter scene objects and builds a high-FPS textured daylight
-- football stadium:
-- - PBR Grass turf stripes, Concrete side stands & skyline, Metal goalposts & trim
-- - Side stands & lightweight 3D crowd ONLY on the left/right sidelines (open behind both goals)
-- - Pitch borders & invisible rebound containment walls aligned directly to the actual
--   pitch lines (with clean cutouts for both goal mouths) so the ball never goes out
-- - Goal confetti cannons, goal flash lights, corner floodlight strobes, and 3D scoreboard

local Lighting = game:GetService("Lighting")
local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local PitchBuilder = {}

export type PitchRefs = {
	Root: Folder,
	AwayGoalLights: { PointLight },
	AwayGoalEmitters: { ParticleEmitter },
	HomeGoalLights: { PointLight },
	HomeGoalEmitters: { ParticleEmitter },
	StadiumFloodlightLamps: { Part },
	StadiumFloodlightLights: { PointLight },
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
	p.CastShadow = if props.CastShadow ~= nil then props.CastShadow else false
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
		Size = Vector3.new(width, 0.14, length + width * 0.5),
		CFrame = cf,
		Color = Color3.fromRGB(246, 250, 252),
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

local function configureLighting()
	pcall(function()
		MaterialService.Use2022Materials = true
	end)

	Lighting.ClockTime = 15.6
	Lighting.GeographicLatitude = 36
	Lighting.Brightness = 2.55
	Lighting.Ambient = Color3.fromRGB(110, 124, 140)
	Lighting.OutdoorAmbient = Color3.fromRGB(136, 154, 174)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 245, 226)
	Lighting.ColorShift_Bottom = Color3.fromRGB(108, 130, 116)
	Lighting.EnvironmentDiffuseScale = 0.80
	Lighting.EnvironmentSpecularScale = 0.38
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.34
	Lighting.ExposureCompensation = 0.04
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

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.032
	atmosphere.Offset = 0.68
	atmosphere.Color = Color3.fromRGB(196, 222, 248)
	atmosphere.Decay = Color3.fromRGB(130, 166, 212)
	atmosphere.Glare = 0.04
	atmosphere.Haze = 0.05
	atmosphere.Parent = Lighting

	local colorCorrection = Instance.new("ColorCorrectionEffect")
	colorCorrection.Brightness = 0.02
	colorCorrection.Contrast = 0.07
	colorCorrection.Saturation = 0.08
	colorCorrection.Parent = Lighting

	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		for _, child in terrain:GetChildren() do
			if child:IsA("Clouds") then
				child:Destroy()
			end
		end
		local clouds = Instance.new("Clouds")
		clouds.Name = "StadiumClouds"
		clouds.Cover = 0.32
		clouds.Density = 0.45
		clouds.Color = Color3.fromRGB(252, 250, 246)
		clouds.Parent = terrain
	end
end

local function buildGoal(parent: Instance, name: string, goalZ: number, outwardDir: number): ({ PointLight }, { ParticleEmitter })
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
	local postColor = Color3.fromRGB(250, 252, 255)
	local postProps = PhysicalProperties.new(1, 0.2, 0.72, 1, 1)

	local leftPost = makePart({
		Name = "LeftPost",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, thick, thick),
		CFrame = CFrame.new(-halfW, height / 2, goalZ) * CFrame.Angles(0, 0, math.rad(90)),
		Color = postColor,
		Material = Enum.Material.Metal,
		CastShadow = true,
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
		CastShadow = true,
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
		CastShadow = true,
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

	local frameColor = Color3.fromRGB(214, 222, 232)
	local barThick = 0.52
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

	-- Three celebration confetti cannons across the goal mouth (left, center, right)
	local emitters: { ParticleEmitter } = {}
	local confettiPalettes = {
		ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 212, 42)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(56, 178, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
		}),
		ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 86, 86)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 218, 56)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(76, 224, 148)),
		}),
		ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(72, 186, 255)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 168, 48)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 252, 240)),
		}),
	}
	local cannonOffsets = { -halfW * 0.72, 0, halfW * 0.72 }
	for idx, cx in cannonOffsets do
		local vfxAnchor = makePart({
			Name = "GoalConfettiAnchor_" .. tostring(idx),
			Size = Vector3.new(1, 1, 1),
			Position = Vector3.new(cx, height * 0.85, goalZ + outwardDir * 2.2),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = model,
		})

		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "GoalConfetti"
		emitter.Enabled = false
		emitter.Color = confettiPalettes[idx]
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.58),
			NumberSequenceKeypoint.new(0.7, 0.46),
			NumberSequenceKeypoint.new(1, 0.16),
		})
		emitter.Lifetime = NumberRange.new(1.3, 2.3)
		emitter.Speed = NumberRange.new(18, 36)
		emitter.SpreadAngle = Vector2.new(85, 85)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-260, 260)
		emitter.Acceleration = Vector3.new(0, -18, 0)
		emitter.Drag = 1.6
		emitter.LightEmission = 0.25
		emitter.Parent = vfxAnchor
		table.insert(emitters, emitter)
	end

	-- Goal celebration flash lights along posts & center crossbar
	local lights: { PointLight } = {}
	for _, lx in { -halfW, 0, halfW } do
		local lightPart = makePart({
			Name = "GoalFlashAnchor",
			Size = Vector3.new(0.5, 0.5, 0.5),
			Position = Vector3.new(lx, height, goalZ),
			Color = Color3.fromRGB(255, 218, 72),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = model,
		})
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 218, 72)
		light.Brightness = 0
		light.Range = 55
		light.Parent = lightPart
		table.insert(lights, light)
	end

	return lights, emitters
end

local function buildBoardSegmentSpan(
	parent: Instance,
	isSideWall: boolean,
	fixedCoord: number,
	spanStart: number,
	spanEnd: number,
	segCount: number,
	height: number,
	wallProps: PhysicalProperties
)
	local palette = {
		{ main = Color3.fromRGB(26, 68, 146), trim = Color3.fromRGB(244, 196, 46) },
		{ main = Color3.fromRGB(22, 92, 134), trim = Color3.fromRGB(92, 202, 248) },
		{ main = Color3.fromRGB(32, 54, 108), trim = Color3.fromRGB(238, 244, 250) },
	}
	local totalSpan = spanEnd - spanStart
	local segLen = totalSpan / segCount

	for i = 0, segCount - 1 do
		local colors = palette[(i % #palette) + 1]
		local center = spanStart + (i + 0.5) * segLen
		local mainSize = if isSideWall
			then Vector3.new(1.4, height - 0.55, segLen - 0.15)
			else Vector3.new(segLen - 0.15, height - 0.55, 1.4)
		local mainPos = if isSideWall
			then Vector3.new(fixedCoord, (height - 0.55) / 2 + 0.55, center)
			else Vector3.new(center, (height - 0.55) / 2 + 0.55, fixedCoord)

		local panel = makePart({
			Name = "PitchBorderPanel_" .. tostring(i + 1),
			Size = mainSize,
			Position = mainPos,
			Color = colors.main,
			Material = Enum.Material.SmoothPlastic,
			Parent = parent,
		})
		panel.CustomPhysicalProperties = wallProps

		local trimSize = if isSideWall
			then Vector3.new(1.46, 0.55, segLen - 0.15)
			else Vector3.new(segLen - 0.15, 0.55, 1.46)
		local trimPos = if isSideWall
			then Vector3.new(fixedCoord, 0.275, center)
			else Vector3.new(center, 0.275, fixedCoord)

		makePart({
			Name = "PitchBorderTrim_" .. tostring(i + 1),
			Size = trimSize,
			Position = trimPos,
			Color = colors.trim,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = parent,
		})
	end
end

local function buildTeamDugout(parent: Instance, xPos: number, zCenter: number, facingSign: number)
	local dugoutW = 24
	local dugoutD = 5.4
	local dugoutH = 5.6
	local frameCol = Color3.fromRGB(36, 44, 58)

	makePart({
		Name = "DugoutFloor",
		Size = Vector3.new(dugoutD, 0.4, dugoutW),
		Position = Vector3.new(xPos, 0.2, zCenter),
		Color = Color3.fromRGB(168, 174, 184),
		Material = Enum.Material.Concrete,
		CanQuery = false,
		Parent = parent,
	})

	makePart({
		Name = "DugoutBench",
		Size = Vector3.new(1.8, 1.3, dugoutW - 2.4),
		Position = Vector3.new(xPos - facingSign * 0.9, 1.1, zCenter),
		Color = Color3.fromRGB(32, 92, 196),
		Material = Enum.Material.Fabric,
		CanQuery = false,
		Parent = parent,
	})

	makePart({
		Name = "DugoutGlassBack",
		Size = Vector3.new(0.25, dugoutH, dugoutW),
		Position = Vector3.new(xPos - facingSign * (dugoutD / 2 - 0.2), dugoutH / 2 + 0.3, zCenter),
		Color = Color3.fromRGB(210, 232, 248),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.55,
		CanQuery = false,
		Parent = parent,
	})
	makePart({
		Name = "DugoutGlassRoof",
		Size = Vector3.new(dugoutD + 0.4, 0.25, dugoutW + 0.4),
		CFrame = CFrame.new(xPos, dugoutH + 0.4, zCenter) * CFrame.Angles(0, 0, math.rad(-facingSign * 8)),
		Color = Color3.fromRGB(210, 232, 248),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.50,
		CanQuery = false,
		Parent = parent,
	})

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

local function addLightweightCrowdRow(
	parent: Instance,
	centerCF: CFrame,
	totalWidth: number,
	seed: number
)
	local fanColors = {
		Color3.fromRGB(48, 102, 196),
		Color3.fromRGB(192, 58, 66),
		Color3.fromRGB(224, 178, 54),
		Color3.fromRGB(232, 236, 242),
		Color3.fromRGB(64, 148, 128),
		Color3.fromRGB(72, 84, 106),
	}

	local rng = Random.new(seed)
	local blockCount = math.clamp(math.floor(totalWidth / 18), 10, 20)
	local slotW = totalWidth / blockCount

	for i = 0, blockCount - 1 do
		if rng:NextNumber() < 0.22 then
			continue
		end
		local xOff = -totalWidth * 0.5 + (i + 0.5) * slotW + (rng:NextNumber() - 0.5) * 4.5
		local clusterW = rng:NextNumber(4.5, 9.5)
		local clusterH = rng:NextNumber(2.0, 2.7)
		makePart({
			Name = "CrowdCluster",
			Size = Vector3.new(clusterW, clusterH, 1.4),
			CFrame = centerCF * CFrame.new(xOff, (clusterH - 2.3) * 0.5, 0),
			Color = fanColors[rng:NextInteger(1, #fanColors)],
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = parent,
		})
	end
end

local function buildOutsideEnvironment(parent: Instance, refOffsetX: number, refOffsetZ: number)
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

	for hIdx = 1, 12 do
		local angle = (hIdx / 12) * math.pi * 2
		local rx = refOffsetX + 360 + rng:NextNumber(0, 110)
		local rz = refOffsetZ + 360 + rng:NextNumber(0, 110)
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
			CanTouch = false,
			CastShadow = false,
			Parent = envFolder,
		})
	end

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
			CanTouch = false,
			CastShadow = false,
			Parent = envFolder,
		})
		makePart({
			Name = "BgTreeCanopyMain",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(canopyD, canopyD * 0.88, canopyD),
			Position = Vector3.new(x, trunkH + canopyD * 0.28, z),
			Color = foliageColors[rng:NextInteger(1, #foliageColors)],
			Material = Enum.Material.LeafyGrass,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = envFolder,
		})
	end

	for angleIdx = 1, 24 do
		local angle = (angleIdx / 24) * math.pi * 2
		local rx = (refOffsetX + 86) + rng:NextNumber(0, 60)
		local rz = (refOffsetZ + 86) + rng:NextNumber(0, 60)
		spawnTree(math.cos(angle) * rx, math.sin(angle) * rz)
	end

	local buildingColors = {
		Color3.fromRGB(168, 178, 194),
		Color3.fromRGB(152, 166, 184),
		Color3.fromRGB(182, 188, 198),
		Color3.fromRGB(140, 156, 176),
	}

	for b = 1, 28 do
		local angle = (b / 28) * math.pi * 2 + rng:NextNumber(-0.04, 0.04)
		local distX = (refOffsetX + 205) + rng:NextNumber(0, 105)
		local distZ = (refOffsetZ + 205) + rng:NextNumber(0, 105)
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
			CanTouch = false,
			CastShadow = false,
			Parent = envFolder,
		})
	end
end

local function buildStadiumSurroundings(parent: Instance): (TextLabel?, TextLabel?, TextLabel?, { Part }, { PointLight })
	local stadiumModel = Instance.new("Model")
	stadiumModel.Name = "Stadium"
	pcall(function()
		stadiumModel.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end)
	stadiumModel.Parent = parent

	local halfL = Config.Pitch.Length / 2
	local halfW = Config.Pitch.Width / 2
	local goalHalfW = Config.Goal.Width / 2
	local goalH = Config.Goal.Height
	local postHalfThick = Config.Goal.PostThickness * 0.5
	local lineHalfW = Config.Pitch.LineWidth * 0.5

	local boardHeight = 3.2
	local boardY = boardHeight / 2
	local boardThick = 1.4
	local borderX = halfW + lineHalfW + (boardThick * 0.5)
	local borderZ = halfL + lineHalfW + (boardThick * 0.5)
	local railWhite = Color3.fromRGB(240, 244, 248)
	local wallProps = PhysicalProperties.new(1.0, 0.25, 0.72, 1.0, 1.0)
	local wallHeight = 96

	-- 1. Left & Right Touchline Borders
	for _, sideSign in { -1, 1 } do
		local sx = sideSign * borderX
		buildBoardSegmentSpan(stadiumModel, true, sx, -borderZ, borderZ, 10, boardHeight, wallProps)
		makePart({
			Name = "SideBoardRail",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(borderZ * 2, 0.58, 0.58),
			CFrame = CFrame.new(sx, boardHeight, 0) * CFrame.Angles(0, math.rad(90), 0),
			Color = railWhite,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})

		local sideWall = makePart({
			Name = "TouchlineContainmentWall",
			Size = Vector3.new(boardThick, wallHeight, borderZ * 2 + 2),
			Position = Vector3.new(sx, wallHeight / 2, 0),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
			Parent = stadiumModel,
		})
		sideWall.CustomPhysicalProperties = wallProps
	end

	-- 2. Away & Home Goal-Line Borders
	local wingInnerEdge = goalHalfW + postHalfThick - 0.15
	local wingSpan = borderX - wingInnerEdge
	local wingCenterAbs = (borderX + wingInnerEdge) * 0.5

	for _, endSign in { -1, 1 } do
		local sz = endSign * borderZ

		buildBoardSegmentSpan(stadiumModel, false, sz, -borderX, -wingInnerEdge, 4, boardHeight, wallProps)
		buildBoardSegmentSpan(stadiumModel, false, sz, wingInnerEdge, borderX, 4, boardHeight, wallProps)

		for _, xSign in { -1, 1 } do
			makePart({
				Name = "GoalLineRail",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(wingSpan, 0.58, 0.58),
				CFrame = CFrame.new(xSign * wingCenterAbs, boardHeight, sz),
				Color = railWhite,
				Material = Enum.Material.Metal,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})

			local wingWall = makePart({
				Name = "GoalLineWingWall",
				Size = Vector3.new(wingSpan + 0.6, wallHeight, boardThick),
				Position = Vector3.new(xSign * wingCenterAbs, wallHeight / 2, sz),
				Color = Color3.fromRGB(255, 255, 255),
				Transparency = 1,
				CanQuery = false,
				CastShadow = false,
				Parent = stadiumModel,
			})
			wingWall.CustomPhysicalProperties = wallProps
		end

		local overBottomY = goalH + postHalfThick + 0.05
		local overHeight = wallHeight - overBottomY
		local overBarWall = makePart({
			Name = "OverCrossbarWall",
			Size = Vector3.new(Config.Goal.Width + Config.Goal.PostThickness, overHeight, boardThick),
			Position = Vector3.new(0, overBottomY + overHeight * 0.5, sz),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
			Parent = stadiumModel,
		})
		overBarWall.CustomPhysicalProperties = wallProps
	end

	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			makePart({
				Name = "CornerBoardCap",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(boardHeight + 0.4, 1.7, 1.7),
				CFrame = CFrame.new(sx * borderX, boardY, sz * borderZ) * CFrame.Angles(0, 0, math.rad(90)),
				Color = railWhite,
				Material = Enum.Material.Metal,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
		end
	end

	buildTeamDugout(stadiumModel, -(borderX + 4.2), -36, 1)
	buildTeamDugout(stadiumModel, -(borderX + 4.2), 36, 1)

	-- 3. Side Stands & Fans ONLY on Left & Right Sidelines
	local standBaseX = borderX + 8.5
	local tierCount = 5
	local concreteColor = Color3.fromRGB(198, 204, 214)
	local stairColor = Color3.fromRGB(218, 222, 228)
	local exteriorWallColor = Color3.fromRGB(168, 178, 192)
	local seatColors = {
		Color3.fromRGB(42, 90, 168),
		Color3.fromRGB(56, 108, 186),
		Color3.fromRGB(36, 78, 150),
	}

	local sideStandLen = halfL * 2 - 12

	for tier = 1, tierCount do
		local tierY = 2.8 + tier * 3.1
		local tierOffset = (tier - 1) * 5.0
		local seatCol = seatColors[((tier - 1) % #seatColors) + 1]

		for _, sign in { -1, 1 } do
			local sx = sign * (standBaseX + tierOffset)
			makePart({
				Name = "SideStandTier",
				Size = Vector3.new(4.8, 2.9, sideStandLen),
				Position = Vector3.new(sx, tierY, 0),
				Color = seatCol,
				Material = Enum.Material.Concrete,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})

			if tier == 1 or tier == 3 or tier == 5 then
				local sideFanX = sx - sign * 1.4
				local sideCF = CFrame.new(sideFanX, tierY + 2.55, 0) * CFrame.Angles(0, math.rad(90), 0)
				addLightweightCrowdRow(stadiumModel, sideCF, sideStandLen * 0.90, tier * 100 + (if sign > 0 then 1 else 2))
			end
		end
	end

	local outerX = standBaseX + (tierCount * 5.0) + 1.5
	for _, sign in { -1, 1 } do
		for zAisle = -150, 150, 75 do
			makePart({
				Name = "SideStairAisle",
				Size = Vector3.new(27, 1.2, 4.2),
				CFrame = CFrame.new(sign * (standBaseX + 10.5), 12.2, zAisle) * CFrame.Angles(0, 0, math.rad(sign * 31)),
				Color = stairColor,
				Material = Enum.Material.Concrete,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
		end

		makePart({
			Name = "OuterWallSide",
			Size = Vector3.new(2.4, 26, sideStandLen + 4),
			Position = Vector3.new(sign * outerX, 13, 0),
			Color = exteriorWallColor,
			Material = Enum.Material.Concrete,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})

		local roofX = sign * (standBaseX + 11.5)
		makePart({
			Name = "StandRoof",
			Size = Vector3.new(29, 1.4, sideStandLen + 4),
			Position = Vector3.new(roofX, 27.5, 0),
			Color = concreteColor,
			Material = Enum.Material.Concrete,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})
		makePart({
			Name = "StandRoofTrim",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(sideStandLen + 4, 1.7, 1.7),
			CFrame = CFrame.new(roofX - sign * 14.5, 27.5, 0) * CFrame.Angles(0, math.rad(90), 0),
			Color = Color3.fromRGB(42, 98, 178),
			Material = Enum.Material.Metal,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})

		for zRib = -150, 150, 60 do
			makePart({
				Name = "RoofTrussSide",
				Size = Vector3.new(30, 1.6, 1.2),
				Position = Vector3.new(roofX, 28.6, zRib),
				Color = railWhite,
				Material = Enum.Material.Metal,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
		end
	end

	-- 4. Corner Floodlight Towers (strobe on Goal celebration)
	local floodlightLamps: { Part } = {}
	local floodlightLights: { PointLight } = {}
	local towerDistX = outerX + 4
	local towerDistZ = halfL + 22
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
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
			local headCF = CFrame.lookAt(Vector3.new(tx, 68, tz), Vector3.new(0, 0, 0))
			makePart({
				Name = "FloodlightFrame",
				Size = Vector3.new(15, 6.2, 2.2),
				CFrame = headCF,
				Color = Color3.fromRGB(42, 50, 62),
				Material = Enum.Material.Metal,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
			local lamps = makePart({
				Name = "FloodlightLamps",
				Size = Vector3.new(13.6, 4.8, 0.4),
				CFrame = headCF * CFrame.new(0, 0, -1.1),
				Color = Color3.fromRGB(252, 250, 240),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
			table.insert(floodlightLamps, lamps)

			local towerLight = Instance.new("PointLight")
			towerLight.Name = "GoalCelebrationFlash"
			towerLight.Color = Color3.fromRGB(255, 232, 128)
			towerLight.Brightness = 0
			towerLight.Range = 60
			towerLight.Parent = lamps
			table.insert(floodlightLights, towerLight)
		end
	end

	-- 5. Standalone Pylon 3D Scoreboard behind the open Away Goal end
	local boardPos = Vector3.new(0, 34.5, -(halfL + 28))
	local boardFrame = makePart({
		Name = "StadiumScoreboard",
		Size = Vector3.new(64, 18.5, 2.4),
		Position = boardPos,
		Color = Color3.fromRGB(26, 34, 46),
		Material = Enum.Material.Metal,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = stadiumModel,
	})
	for _, px in { -20, 20 } do
		makePart({
			Name = "ScoreboardPillar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(27, 2.4, 2.4),
			CFrame = CFrame.new(px, 13.5, boardPos.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = concreteColor,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})
	end

	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Name = "ScoreboardDisplay"
	surfaceGui.Face = Enum.NormalId.Back
	surfaceGui.CanvasSize = Vector2.new(768, 224)
	surfaceGui.LightInfluence = 0.10
	surfaceGui.AlwaysOnTop = false
	surfaceGui.Parent = boardFrame

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(16, 22, 34)
	bg.BorderSizePixel = 0
	bg.Parent = surfaceGui

	local scoreLabel = Instance.new("TextLabel")
	scoreLabel.Name = "ScoreLabel"
	scoreLabel.Size = UDim2.new(0.94, 0, 0.56, 0)
	scoreLabel.Position = UDim2.new(0.03, 0, 0.04, 0)
	scoreLabel.BackgroundTransparency = 1
	scoreLabel.Font = Enum.Font.GothamBlack
	scoreLabel.TextColor3 = Color3.fromRGB(252, 254, 255)
	scoreLabel.TextScaled = true
	scoreLabel.Text = "HOME  0  -  0  AWAY"
	scoreLabel.Parent = bg

	local timerLabel = Instance.new("TextLabel")
	timerLabel.Name = "TimerLabel"
	timerLabel.Size = UDim2.new(0.36, 0, 0.30, 0)
	timerLabel.Position = UDim2.new(0.32, 0, 0.64, 0)
	timerLabel.BackgroundColor3 = Color3.fromRGB(40, 106, 212)
	timerLabel.Font = Enum.Font.GothamBlack
	timerLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	timerLabel.TextScaled = true
	timerLabel.Text = "00:00"
	timerLabel.Parent = bg

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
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

	buildOutsideEnvironment(parent, outerX, halfL + 22)

	return scoreLabel, timerLabel, bannerLabel, floodlightLamps, floodlightLights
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

	local baseGround = makePart({
		Name = "StadiumApron",
		Size = Vector3.new(pitchWidth + pad * 2 + 56, 4, pitchLength + pad * 2 + 56),
		Position = Vector3.new(0, -2.04, 0),
		Color = Color3.fromRGB(56, 118, 52),
		Material = Enum.Material.Grass,
		CastShadow = false,
		Parent = root,
	})
	baseGround.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.50, 0.24, 1, 1)

	local stripesFolder = Instance.new("Folder")
	stripesFolder.Name = "PitchTurf"
	stripesFolder.Parent = root

	local stripeCount = 18
	local stripeLength = pitchLength / stripeCount
	local lightGrass = Color3.fromRGB(80, 152, 70)
	local darkGrass = Color3.fromRGB(66, 134, 58)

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
		Size = Vector3.new(0.14, 2.6, 2.6),
		CFrame = CFrame.new(0, yLine, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(246, 250, 252),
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
			Size = Vector3.new(0.14, 2.2, 2.2),
			CFrame = CFrame.new(0, yLine, penSpotZ) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(246, 250, 252),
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
			Size = Vector3.new(5.4, 0.24, 0.24),
			CFrame = CFrame.new(c.x, 2.7, c.z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(246, 248, 252),
			Material = Enum.Material.Metal,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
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
			CanTouch = false,
			Parent = root,
		})
	end

	local awayLights, awayEmitters = buildGoal(root, "AwayGoal", Config.Goal.AwayGoalZ, -1)
	local homeLights, homeEmitters = buildGoal(root, "HomeGoal", Config.Goal.HomeGoalZ, 1)
	local scoreLabel, timerLabel, bannerLabel, floodlightLamps, floodlightLights = buildStadiumSurroundings(root)

	return {
		Root = root,
		AwayGoalLights = awayLights,
		AwayGoalEmitters = awayEmitters,
		HomeGoalLights = homeLights,
		HomeGoalEmitters = homeEmitters,
		StadiumFloodlightLamps = floodlightLamps,
		StadiumFloodlightLights = floodlightLights,
		ScoreTextLabel = scoreLabel,
		TimerTextLabel = timerLabel,
		BannerTextLabel = bannerLabel,
	}
end

return PitchBuilder
