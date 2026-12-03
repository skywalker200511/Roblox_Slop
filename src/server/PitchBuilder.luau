--!strict
-- Clears legacy/clutter scene objects and builds a high-FPS textured daylight
-- football stadium:
-- - PBR Grass turf stripes, Concrete stands & skyline, Metal goalposts & trim
-- - Replaces 60 heavy SurfaceGui fan panels (~2,400 UICorner UI nodes) with
--   ultra-cheap instanced static 3D crowd blocks for massive GPU/FPS savings
-- - Disables unnecessary shadow casting on distant static stadium geometry
-- - Drops heavy SunRays full-screen pass while keeping crisp daylight lighting

local Lighting = game:GetService("Lighting")
local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Terrain = game:GetService("Workspace"):FindFirstChildOfClass("Terrain")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

export type PitchRefs = {
	Root: Model,
	AwayGoalAnchor: BasePart,
	HomeGoalAnchor: BasePart,
	ScoreTextLabel: TextLabel?,
	TimerTextLabel: TextLabel?,
	BannerTextLabel: TextLabel?,
	AwayGoalLights: { SpotLight },
	HomeGoalLights: { SpotLight },
	AwayGoalEmitters: { ParticleEmitter },
	HomeGoalEmitters: { ParticleEmitter },
	StadiumFloodlightLamps: { BasePart },
	StadiumFloodlightLights: { SpotLight },
	ScoreboardModel: Model?,
}

local PitchBuilder = {}

local function clearPreviousScene()
	local removeNames = {
		"FootballStadium",
		"FootballPitch",
		"Football",
		"Goalkeeper",
		"GoalkeeperNorth",
		"GoalkeeperSouth",
		"OpponentDummy",
		"ClientIndicators",
		"SpawnLocation",
		"Baseplate",
	}
	for _, name in removeNames do
		local obj = Workspace:FindFirstChild(name)
		if obj then
			obj:Destroy()
		end
	end
end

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
	p.Reflectance = 0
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

local function configureLighting()
	for _, child in Lighting:GetChildren() do
		if child:IsA("Sky") or child:IsA("Atmosphere") or child:IsA("ColorCorrectionEffect") or child:IsA("SunRaysEffect") or child:IsA("BloomEffect") or child:IsA("DepthOfFieldEffect") then
			child:Destroy()
		end
	end

	pcall(function()
		Lighting.Technology = Enum.Technology.Compatibility
	end)
	Lighting.ClockTime = 14.2
	Lighting.GeographicLatitude = 35
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(118, 134, 152)
	Lighting.OutdoorAmbient = Color3.fromRGB(136, 154, 174)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 245, 226)
	Lighting.ColorShift_Bottom = Color3.fromRGB(108, 130, 116)
	Lighting.EnvironmentDiffuseScale = 0.80
	Lighting.EnvironmentSpecularScale = 0.38
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.34
	Lighting.ExposureCompensation = 0.04

	local sky = Instance.new("Sky")
	sky.Name = "StadiumSky"
	sky.SunAngularSize = 11
	sky.MoonAngularSize = 11
	sky.Parent = Lighting

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "StadiumAtmosphere"
	atmosphere.Density = 0.14
	atmosphere.Offset = 0.25
	atmosphere.Color = Color3.fromRGB(224, 236, 248)
	atmosphere.Decay = Color3.fromRGB(154, 176, 198)
	atmosphere.Glare = 0.06
	atmosphere.Haze = 0.05
	atmosphere.Parent = Lighting

	-- Single lightweight color correction pass (dropped full-screen SunRays & Bloom passes for smooth FPS)
	local colorCorrection = Instance.new("ColorCorrectionEffect")
	colorCorrection.Name = "StadiumColorGrade"
	colorCorrection.Brightness = 0.02
	colorCorrection.Contrast = 0.07
	colorCorrection.Saturation = 0.12
	colorCorrection.TintColor = Color3.fromRGB(255, 252, 246)
	colorCorrection.Parent = Lighting

	pcall(function()
		MaterialService.Use2022Materials = true
	end)

	if Terrain then
		local existingClouds = Terrain:FindFirstChild("StadiumClouds")
		if existingClouds then
			existingClouds:Destroy()
		end
		local clouds = Instance.new("Clouds")
		clouds.Name = "StadiumClouds"
		clouds.Cover = 0.32
		clouds.Density = 0.45
		clouds.Color = Color3.fromRGB(252, 250, 246)
		clouds.Parent = Terrain
	end
end

local function makeLine(parent: Instance, name: string, p0: Vector3, p1: Vector3, thickness: number): Part
	local delta = p1 - p0
	local len = math.max(delta.Magnitude, 0.05)
	local mid = (p0 + p1) * 0.5
	local part = makePart({
		Name = name,
		Size = Vector3.new(len, 0.06, thickness),
		CFrame = CFrame.lookAt(mid, p1) * CFrame.Angles(0, math.rad(90), 0),
		Color = Color3.fromRGB(246, 248, 252),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = parent,
	})
	return part
end

local function makeArc(
	parent: Instance,
	name: string,
	center: Vector3,
	radius: number,
	startAngle: number,
	endAngle: number,
	segments: number,
	thickness: number
)
	local prevPt: Vector3? = nil
	for i = 0, segments do
		local t = i / segments
		local a = startAngle + (endAngle - startAngle) * t
		local pt = Vector3.new(center.X + math.cos(a) * radius, center.Y, center.Z + math.sin(a) * radius)
		if prevPt then
			makeLine(parent, name .. "_" .. tostring(i), prevPt, pt, thickness)
		end
		prevPt = pt
	end
end

local function buildGoal(parent: Instance, name: string, goalZ: number, outwardDir: number): (BasePart, { SpotLight }, { ParticleEmitter })
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local width = Config.Goal.Width
	local height = Config.Goal.Height
	local depth = Config.Goal.Depth
	local postT = Config.Goal.PostThickness
	local halfW = width / 2
	local backZ = goalZ + outwardDir * depth
	local postColor = Color3.fromRGB(248, 250, 252)
	local postProps = PhysicalProperties.new(0.8, 0.35, 0.65, 1.0, 0.6)

	local leftPost = makePart({
		Name = "LeftPost",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, postT, postT),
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
		Size = Vector3.new(height, postT, postT),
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
		Size = Vector3.new(width + postT, postT, postT),
		CFrame = CFrame.new(0, height, goalZ) * CFrame.Angles(0, 0, math.rad(90)),
		Color = postColor,
		Material = Enum.Material.Metal,
		CastShadow = true,
		Parent = model,
	})
	crossbar.CustomPhysicalProperties = postProps

	local backTopY = height - 0.8
	for _, xSign in { -1, 1 } do
		local x = xSign * halfW
		local topStrutDelta = Vector3.new(0, backTopY - height, backZ - goalZ)
		local topStrutMid = Vector3.new(x, (height + backTopY) / 2, (goalZ + backZ) / 2)
		makePart({
			Name = if xSign < 0 then "TopStrutL" else "TopStrutR",
			Size = Vector3.new(postT * 0.72, postT * 0.72, topStrutDelta.Magnitude),
			CFrame = CFrame.lookAt(topStrutMid, topStrutMid + topStrutDelta),
			Color = Color3.fromRGB(228, 234, 242),
			Material = Enum.Material.Metal,
			CanQuery = false,
			Parent = model,
		})

		makePart({
			Name = if xSign < 0 then "BackPostL" else "BackPostR",
			Size = Vector3.new(postT * 0.72, backTopY, postT * 0.72),
			Position = Vector3.new(x, backTopY / 2, backZ),
			Color = Color3.fromRGB(228, 234, 242),
			Material = Enum.Material.Metal,
			CanQuery = false,
			Parent = model,
		})

		makePart({
			Name = if xSign < 0 then "BaseBarL" else "BaseBarR",
			Size = Vector3.new(postT * 0.65, postT * 0.65, depth),
			Position = Vector3.new(x, 0.2, (goalZ + backZ) / 2),
			Color = Color3.fromRGB(214, 222, 232),
			Material = Enum.Material.Metal,
			CanQuery = false,
			Parent = model,
		})
	end

	makePart({
		Name = "BackTopBar",
		Size = Vector3.new(width, postT * 0.72, postT * 0.72),
		Position = Vector3.new(0, backTopY, backZ),
		Color = Color3.fromRGB(228, 234, 242),
		Material = Enum.Material.Metal,
		CanQuery = false,
		Parent = model,
	})

	makePart({
		Name = "BackBaseBar",
		Size = Vector3.new(width, postT * 0.65, postT * 0.65),
		Position = Vector3.new(0, 0.2, backZ),
		Color = Color3.fromRGB(214, 222, 232),
		Material = Enum.Material.Metal,
		CanQuery = false,
		Parent = model,
	})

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
	netAnchor:SetAttribute("Width", width)
	netAnchor:SetAttribute("Height", height)
	netAnchor:SetAttribute("Depth", depth)

	local backCatcher = makePart({
		Name = "BackNetCatcher",
		Size = Vector3.new(width + 1.6, height + 1.0, 1.2),
		Position = Vector3.new(0, height / 2, backZ + outwardDir * 0.5),
		Color = Color3.fromRGB(245, 248, 252),
		Transparency = 1,
		CanQuery = false,
		Parent = model,
	})
	backCatcher.CustomPhysicalProperties = PhysicalProperties.new(1.0, 0.12, 0.9, 1.0, 0.8)

	local sideCatcherSize = Vector3.new(1.2, height + 1.0, depth + 1.0)
	for _, xSign in { -1, 1 } do
		local sideC = makePart({
			Name = if xSign < 0 then "SideNetCatcherL" else "SideNetCatcherR",
			Size = sideCatcherSize,
			Position = Vector3.new(xSign * (halfW + 0.5), height / 2, (goalZ + backZ) / 2),
			Color = Color3.fromRGB(245, 248, 252),
			Transparency = 1,
			CanQuery = false,
			Parent = model,
		})
		sideC.CustomPhysicalProperties = PhysicalProperties.new(1.0, 0.15, 0.9, 1.0, 0.8)
	end

	local topCatcher = makePart({
		Name = "TopNetCatcher",
		Size = Vector3.new(width + 1.2, 1.0, depth + 0.8),
		Position = Vector3.new(0, height + 0.45, (goalZ + backZ) / 2),
		Color = Color3.fromRGB(245, 248, 252),
		Transparency = 1,
		CanQuery = false,
		Parent = model,
	})
	topCatcher.CustomPhysicalProperties = PhysicalProperties.new(1.0, 0.15, 0.9, 1.0, 0.8)

	local lights: { SpotLight } = {}
	local emitters: { ParticleEmitter } = {}
	local lightColors = {
		Color3.fromRGB(255, 214, 92),
		Color3.fromRGB(115, 210, 255),
		Color3.fromRGB(255, 214, 92),
	}
	local confettiPalette = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, Color3.fromRGB(255, 215, 72)),
		ColorSequenceKeypoint.new(0.35, Color3.fromRGB(76, 198, 255)),
		ColorSequenceKeypoint.new(0.7, Color3.fromRGB(255, 108, 128)),
		ColorSequenceKeypoint.new(1.0, Color3.fromRGB(112, 232, 148)),
	})

	for idx, xOff in { -halfW * 0.7, 0, halfW * 0.7 } do
		local cannon = makePart({
			Name = "ConfettiCannon_" .. tostring(idx),
			Size = Vector3.new(0.7, 0.7, 0.7),
			Position = Vector3.new(xOff, height + 1.6, goalZ + outwardDir * 1.4),
			Color = Color3.fromRGB(255, 224, 110),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = model,
		})

		local spot = Instance.new("SpotLight")
		spot.Color = lightColors[idx]
		spot.Brightness = 4.5
		spot.Range = 36
		spot.Angle = 78
		spot.Face = Enum.NormalId.Bottom
		spot.Enabled = false
		spot.Parent = cannon
		table.insert(lights, spot)

		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "GoalConfetti"
		emitter.Enabled = false
		emitter.Color = confettiPalette
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0.0, 0.42),
			NumberSequenceKeypoint.new(0.7, 0.34),
			NumberSequenceKeypoint.new(1.0, 0.08),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0.0, 0.05),
			NumberSequenceKeypoint.new(0.8, 0.25),
			NumberSequenceKeypoint.new(1.0, 1.0),
		})
		emitter.Lifetime = NumberRange.new(1.6, 2.8)
		emitter.Rate = 90
		emitter.Speed = NumberRange.new(18, 34)
		emitter.SpreadAngle = Vector2.new(52, 52)
		emitter.Acceleration = Vector3.new(0, -16, 0)
		emitter.RotSpeed = NumberRange.new(-240, 240)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.Drag = 1.6
		emitter.Parent = cannon
		table.insert(emitters, emitter)
	end

	return netAnchor, lights, emitters
end

local function buildScoreboard(parent: Instance, boardPos: Vector3): (Model, TextLabel, TextLabel, TextLabel)
	local model = Instance.new("Model")
	model.Name = "StadiumScoreboard"
	model.Parent = parent

	local screenPart = makePart({
		Name = "ScoreScreen",
		Size = Vector3.new(44, 13.5, 1.2),
		Position = boardPos,
		Color = Color3.fromRGB(20, 28, 42),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})

	makePart({
		Name = "ScoreTopTrim",
		Size = Vector3.new(45.2, 0.7, 1.6),
		Position = boardPos + Vector3.new(0, 7.0, 0),
		Color = Color3.fromRGB(224, 178, 56),
		Material = Enum.Material.Metal,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})

	makePart({
		Name = "ScoreBottomTrim",
		Size = Vector3.new(45.2, 0.7, 1.6),
		Position = boardPos + Vector3.new(0, -7.0, 0),
		Color = Color3.fromRGB(54, 126, 214),
		Material = Enum.Material.Metal,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Name = "ScoreboardGui"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(880, 270)
	gui.LightInfluence = 0.25
	gui.Brightness = 1.05
	gui.Parent = screenPart

	local scoreLbl = Instance.new("TextLabel")
	scoreLbl.Name = "ScoreLabel"
	scoreLbl.Size = UDim2.new(0.68, 0, 0.56, 0)
	scoreLbl.Position = UDim2.new(0.02, 0, 0.06, 0)
	scoreLbl.BackgroundTransparency = 1
	scoreLbl.Font = Enum.Font.GothamBlack
	scoreLbl.Text = "RED 0  -  0 BLUE"
	scoreLbl.TextColor3 = Color3.fromRGB(252, 254, 255)
	scoreLbl.TextScaled = true
	scoreLbl.Parent = gui

	local timerLbl = Instance.new("TextLabel")
	timerLbl.Name = "TimerLabel"
	timerLbl.Size = UDim2.new(0.25, 0, 0.42, 0)
	timerLbl.Position = UDim2.new(0.72, 0, 0.13, 0)
	timerLbl.BackgroundColor3 = Color3.fromRGB(36, 114, 224)
	timerLbl.Font = Enum.Font.GothamBlack
	timerLbl.Text = "00:00"
	timerLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	timerLbl.TextScaled = true
	timerLbl.Parent = gui
	Instance.new("UICorner", timerLbl).CornerRadius = UDim.new(0, 14)

	local bannerLbl = Instance.new("TextLabel")
	bannerLbl.Name = "GoalBanner"
	bannerLbl.Size = UDim2.new(0.94, 0, 0.28, 0)
	bannerLbl.Position = UDim2.new(0.03, 0, 0.66, 0)
	bannerLbl.BackgroundTransparency = 1
	bannerLbl.Font = Enum.Font.GothamBlack
	bannerLbl.Text = "ROBLOX_SLOP STADIUM"
	bannerLbl.TextColor3 = Color3.fromRGB(246, 202, 62)
	bannerLbl.TextScaled = true
	bannerLbl.Visible = true
	bannerLbl.Parent = gui

	return model, scoreLbl, timerLbl, bannerLbl
end

local function buildSegmentedBoards(
	parent: Instance,
	isSideWall: boolean,
	wallCenter: Vector3,
	totalSpan: number,
	height: number,
	thickness: number,
	inwardSign: number
)
	local palette = {
		{ main = Color3.fromRGB(34, 98, 196), trim = Color3.fromRGB(246, 204, 64) },
		{ main = Color3.fromRGB(28, 128, 108), trim = Color3.fromRGB(242, 246, 250) },
		{ main = Color3.fromRGB(196, 68, 56), trim = Color3.fromRGB(248, 222, 92) },
		{ main = Color3.fromRGB(22, 92, 134), trim = Color3.fromRGB(92, 202, 248) },
		{ main = Color3.fromRGB(32, 54, 108), trim = Color3.fromRGB(238, 244, 250) },
	}
	local segCount = if isSideWall then 10 else 6
	local segLen = totalSpan / segCount
	local startPos = -totalSpan / 2

	for i = 0, segCount - 1 do
		local colors = palette[(i % #palette) + 1]
		local offset = startPos + (i + 0.5) * segLen
		local segPos = if isSideWall
			then Vector3.new(wallCenter.X, height / 2, wallCenter.Z + offset)
			else Vector3.new(wallCenter.X + offset, height / 2, wallCenter.Z)
		local segSize = if isSideWall
			then Vector3.new(thickness, height, segLen - 0.35)
			else Vector3.new(segLen - 0.35, height, thickness)

		makePart({
			Name = "AdBoard_" .. tostring(i + 1),
			Size = segSize,
			Position = segPos,
			Color = colors.main,
			Material = Enum.Material.Fabric,
			CanQuery = false,
			Parent = parent,
		})

		local trimPos = if isSideWall
			then Vector3.new(wallCenter.X + inwardSign * (thickness / 2 + 0.04), height - 0.32, wallCenter.Z + offset)
			else Vector3.new(wallCenter.X + offset, height - 0.32, wallCenter.Z + inwardSign * (thickness / 2 + 0.04))
		local trimSize = if isSideWall
			then Vector3.new(0.12, 0.42, segLen - 0.5)
			else Vector3.new(segLen - 0.5, 0.42, 0.12)

		makePart({
			Name = "AdTrim_" .. tostring(i + 1),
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

local function buildTeamDugout(parent: Instance, xPos: number, zCenter: number, facingSign: number, teamColor: Color3)
	local dugoutW = 28
	local dugoutD = 6.5
	local dugoutH = 5.4

	makePart({
		Name = "DugoutBench",
		Size = Vector3.new(1.4, 1.0, dugoutW - 2),
		Position = Vector3.new(xPos + facingSign * 1.4, 1.1, zCenter),
		Color = teamColor,
		Material = Enum.Material.Fabric,
		CanQuery = false,
		Parent = parent,
	})

	makePart({
		Name = "DugoutBackWall",
		Size = Vector3.new(0.6, dugoutH, dugoutW),
		Position = Vector3.new(xPos + facingSign * (dugoutD / 2), dugoutH / 2, zCenter),
		Color = Color3.fromRGB(228, 234, 242),
		Material = Enum.Material.SmoothPlastic,
		CanQuery = false,
		Parent = parent,
	})

	makePart({
		Name = "DugoutGlassFront",
		Size = Vector3.new(0.25, dugoutH, dugoutW),
		Position = Vector3.new(xPos - facingSign * (dugoutD / 2 - 0.2), dugoutH / 2 + 0.3, zCenter),
		Color = Color3.fromRGB(210, 232, 248),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.55,
		CanQuery = false,
		Parent = parent,
	})

	makePart({
		Name = "DugoutRoof",
		Size = Vector3.new(dugoutD + 0.4, 0.25, dugoutW + 0.4),
		CFrame = CFrame.new(xPos, dugoutH + 0.4, zCenter) * CFrame.Angles(0, 0, math.rad(-facingSign * 8)),
		Color = Color3.fromRGB(210, 232, 248),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.50,
		CanQuery = false,
		Parent = parent,
	})

	for _, zOff in { -dugoutW / 2 + 0.3, dugoutW / 2 - 0.3 } do
		makePart({
			Name = "DugoutSide",
			Size = Vector3.new(dugoutD, dugoutH, 0.5),
			Position = Vector3.new(xPos, dugoutH / 2, zCenter + zOff),
			Color = Color3.fromRGB(216, 224, 234),
			Material = Enum.Material.SmoothPlastic,
			CanQuery = false,
			Parent = parent,
		})
	end
end

-- Ultra-lightweight static 3D stylized crowd blocks (replaces 60 SurfaceGuis & ~2,400 UICorner UI elements)
-- Batched natively on the GPU with zero offscreen UI render-target overhead!
local function addLightweightCrowdRow(
	parent: Instance,
	centerCF: CFrame,
	totalWidth: number,
	seed: number
)
	local fanColors = {
		Color3.fromRGB(48, 102, 196),
		Color3.fromRGB(192, 58, 66),
		Color3.fromRGB(236, 192, 58),
		Color3.fromRGB(236, 240, 246),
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

local function buildStadiumFlag(parent: Instance, polePos: Vector3, flagColor: Color3)
	makePart({
		Name = "FlagPole",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(11, 0.22, 0.22),
		CFrame = CFrame.new(polePos + Vector3.new(0, 5.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(228, 234, 242),
		Material = Enum.Material.Metal,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = parent,
	})
	makePart({
		Name = "FlagBanner",
		Size = Vector3.new(4.2, 2.3, 0.16),
		Position = polePos + Vector3.new(2.15, 9.5, 0),
		Color = flagColor,
		Material = Enum.Material.Fabric,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = parent,
	})
end

local function buildOutsideEnvironment(parent: Instance, boardOffsetX: number, boardOffsetZ: number)
	local envFolder = Instance.new("Folder")
	envFolder.Name = "OutsideEnvironment"
	envFolder.Parent = parent

	makePart({
		Name = "OuterGroundPlane",
		Size = Vector3.new(2600, 12, 2600),
		Position = Vector3.new(0, -6.4, 0),
		Color = Color3.fromRGB(92, 148, 76),
		Material = Enum.Material.Grass,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = envFolder,
	})

	local rng = Random.new(2026)

	for hIdx = 1, 12 do
		local angle = (hIdx / 12) * math.pi * 2
		local rx = boardOffsetX + 360 + rng:NextNumber(0, 110)
		local rz = boardOffsetZ + 360 + rng:NextNumber(0, 110)
		local hillW = rng:NextNumber(190, 280)
		local hillH = rng:NextNumber(46, 86)
		makePart({
			Name = "DistantHill_" .. tostring(hIdx),
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(hillW, hillH, hillW),
			Position = Vector3.new(math.cos(angle) * rx, -hillH * 0.34, math.sin(angle) * rz),
			Color = if hIdx % 2 == 0 then Color3.fromRGB(82, 136, 74) else Color3.fromRGB(96, 148, 82),
			Material = Enum.Material.Grass,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = envFolder,
		})
	end

	local foliageColors = {
		Color3.fromRGB(76, 144, 66),
		Color3.fromRGB(92, 158, 74),
		Color3.fromRGB(64, 128, 62),
		Color3.fromRGB(106, 166, 78),
	}

	local function spawnTree(x: number, z: number)
		local trunkH = rng:NextNumber(8, 13)
		local canopyD = rng:NextNumber(12, 18)
		makePart({
			Name = "BgTreeTrunk",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(trunkH, 1.5, 1.5),
			CFrame = CFrame.new(x, trunkH * 0.5, z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(116, 82, 56),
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
		local rx = (boardOffsetX + 86) + rng:NextNumber(0, 60)
		local rz = (boardOffsetZ + 86) + rng:NextNumber(0, 60)
		spawnTree(math.cos(angle) * rx, math.sin(angle) * rz)
	end

	local buildingColors = {
		Color3.fromRGB(178, 190, 204),
		Color3.fromRGB(154, 172, 192),
		Color3.fromRGB(196, 188, 174),
		Color3.fromRGB(140, 156, 176),
	}

	for b = 1, 28 do
		local angle = (b / 28) * math.pi * 2 + rng:NextNumber(-0.04, 0.04)
		local distX = (boardOffsetX + 205) + rng:NextNumber(0, 105)
		local distZ = (boardOffsetZ + 205) + rng:NextNumber(0, 105)
		local w = rng:NextNumber(24, 48)
		local d = rng:NextNumber(24, 48)
		local h = rng:NextNumber(34, 96)
		local bx = math.cos(angle) * distX
		local bz = math.sin(angle) * distZ
		makePart({
			Name = "CityTower_" .. tostring(b),
			Size = Vector3.new(w, h, d),
			Position = Vector3.new(bx, h * 0.5 - 1, bz),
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

local function buildStadiumSurroundings(parent: Instance): (TextLabel?, TextLabel?, TextLabel?, { BasePart }, { SpotLight }, Model?)
	local stadiumModel = Instance.new("Model")
	stadiumModel.Name = "StadiumBowl"
	stadiumModel.Parent = parent

	local halfW = Config.Pitch.Width / 2
	local halfL = Config.Pitch.Length / 2
	local pad = Config.Pitch.ApronPadding
	local wallH = 5.4

	local boardOffsetX = halfW + pad * 0.45
	local boardOffsetZ = halfL + pad * 0.45
	local sideSpan = boardOffsetZ * 2
	local endSpan = boardOffsetX * 2

	buildSegmentedBoards(stadiumModel, true, Vector3.new(-boardOffsetX, 0, 0), sideSpan, wallH, 1.4, 1)
	buildSegmentedBoards(stadiumModel, true, Vector3.new(boardOffsetX, 0, 0), sideSpan, wallH, 1.4, -1)
	buildSegmentedBoards(stadiumModel, false, Vector3.new(0, 0, -boardOffsetZ), endSpan, wallH, 1.4, 1)
	buildSegmentedBoards(stadiumModel, false, Vector3.new(0, 0, boardOffsetZ), endSpan, wallH, 1.4, -1)

	local railWhite = Color3.fromRGB(242, 246, 250)
	for _, xSign in { -1, 1 } do
		makePart({
			Name = "SideRail",
			Size = Vector3.new(0.45, 0.35, sideSpan),
			Position = Vector3.new(xSign * boardOffsetX, wallH + 0.2, 0),
			Color = railWhite,
			Material = Enum.Material.Metal,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})
	end
	for _, zSign in { -1, 1 } do
		makePart({
			Name = "EndRail",
			Size = Vector3.new(endSpan, 0.35, 0.45),
			Position = Vector3.new(0, wallH + 0.2, zSign * boardOffsetZ),
			Color = railWhite,
			Material = Enum.Material.Metal,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})
	end

	for _, xSign in { -1, 1 } do
		for _, zSign in { -1, 1 } do
			makePart({
				Name = "CornerPillar",
				Size = Vector3.new(2.2, wallH + 1.2, 2.2),
				Position = Vector3.new(xSign * boardOffsetX, (wallH + 1.2) / 2, zSign * boardOffsetZ),
				Color = Color3.fromRGB(224, 230, 238),
				Material = Enum.Material.SmoothPlastic,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
		end
	end

	buildTeamDugout(stadiumModel, -(halfW + 11.5), -38, -1, Color3.fromRGB(214, 72, 62))
	buildTeamDugout(stadiumModel, -(halfW + 11.5), 38, -1, Color3.fromRGB(42, 114, 214))

	local tiers = 6
	local tierStepX = 7.4
	local tierStepY = 4.5
	local standStartX = boardOffsetX + 7.5
	local standStartZ = boardOffsetZ + 7.5
	local concreteColor = Color3.fromRGB(168, 178, 192)
	local standAccentA = Color3.fromRGB(58, 118, 206)
	local standAccentB = Color3.fromRGB(204, 78, 66)

	for tier = 1, tiers do
		local tierY = tier * tierStepY
		local seatCol = if tier % 2 == 1 then standAccentA else standAccentB
		local sideStandLen = (standStartZ + (tier - 1) * tierStepX) * 2
		local endStandLen = (standStartX + (tier - 1) * tierStepX) * 2

		for _, sign in { -1, 1 } do
			local sx = sign * (standStartX + (tier - 1) * tierStepX)
			makePart({
				Name = "SideTier_" .. tostring(tier),
				Size = Vector3.new(tierStepX + 0.6, tierY, sideStandLen),
				Position = Vector3.new(sx, tierY / 2 - 0.5, 0),
				Color = concreteColor,
				Material = Enum.Material.Concrete,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
			makePart({
				Name = "SideSeats_" .. tostring(tier),
				Size = Vector3.new(tierStepX * 0.72, 0.55, sideStandLen - 2),
				Position = Vector3.new(sx, tierY - 0.25, 0),
				Color = seatCol,
				Material = Enum.Material.Concrete,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})

			local sz = sign * (standStartZ + (tier - 1) * tierStepX)
			makePart({
				Name = "EndTier_" .. tostring(tier),
				Size = Vector3.new(endStandLen, tierY, tierStepX + 0.6),
				Position = Vector3.new(0, tierY / 2 - 0.5, sz),
				Color = concreteColor,
				Material = Enum.Material.Concrete,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
			makePart({
				Name = "EndSeats_" .. tostring(tier),
				Size = Vector3.new(endStandLen - 2, 0.55, tierStepX * 0.72),
				Position = Vector3.new(0, tierY - 0.25, sz),
				Color = seatCol,
				Material = Enum.Material.Concrete,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})

			if tier == 1 or tier == 3 or tier == 5 then
				local sideFanX = sx - sign * 1.4
				local sideCF = CFrame.new(sideFanX, tierY + 2.55, 0) * CFrame.Angles(0, math.rad(90), 0)
				addLightweightCrowdRow(stadiumModel, sideCF, sideStandLen * 0.88, tier * 100 + (if sign > 0 then 1 else 2))

				local endFanZ = sz - sign * 1.4
				local endCF = CFrame.new(0, tierY + 2.55, endFanZ)
				addLightweightCrowdRow(stadiumModel, endCF, endStandLen * 0.86, tier * 200 + (if sign > 0 then 3 else 4))
			end
		end
	end

	local stairColor = Color3.fromRGB(118, 130, 146)
	for _, sign in { -1, 1 } do
		for _, zAisle in { -55, 0, 55 } do
			makePart({
				Name = "SideStairs",
				Size = Vector3.new(3.2, 0.5, tiers * tierStepY + 4),
				CFrame = CFrame.new(sign * (boardOffsetX + 20), 12.2, zAisle) * CFrame.Angles(0, 0, math.rad(sign * 31)),
				Color = stairColor,
				Material = Enum.Material.Concrete,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
		end
		for _, xAisle in { -55, 0, 55 } do
			makePart({
				Name = "EndStairs",
				Size = Vector3.new(3.2, 0.5, tiers * tierStepY + 4),
				CFrame = CFrame.new(xAisle, 12.2, sign * (boardOffsetZ + 20)) * CFrame.Angles(math.rad(-sign * 31), 0, 0),
				Color = stairColor,
				Material = Enum.Material.Concrete,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
		end
	end

	local outerRimX = boardOffsetX + tiers * tierStepX + 5.5
	local outerRimZ = boardOffsetZ + tiers * tierStepX + 5.5
	local exteriorWallColor = Color3.fromRGB(186, 196, 208)
	for _, sign in { -1, 1 } do
		makePart({
			Name = "OuterSideWall",
			Size = Vector3.new(2.2, 29, outerRimZ * 2 + 4.4),
			Position = Vector3.new(sign * outerRimX, 14, 0),
			Color = exteriorWallColor,
			Material = Enum.Material.Concrete,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})
		makePart({
			Name = "OuterEndWall",
			Size = Vector3.new(outerRimX * 2 + 4.4, 29, 2.2),
			Position = Vector3.new(0, 14, sign * outerRimZ),
			Color = exteriorWallColor,
			Material = Enum.Material.Concrete,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})
	end

	local roofSpanX = (outerRimX - boardOffsetX) + 5
	local roofSpanZ = (outerRimZ - boardOffsetZ) + 5
	for _, sign in { -1, 1 } do
		local roofX = sign * (boardOffsetX + roofSpanX / 2 - 1)
		makePart({
			Name = "SideRoofCanopy",
			Size = Vector3.new(roofSpanX, 1.3, outerRimZ * 2 + 2),
			CFrame = CFrame.new(roofX, 29.5, 0) * CFrame.Angles(0, 0, math.rad(-sign * 6)),
			Color = concreteColor,
			Material = Enum.Material.Concrete,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})
		makePart({
			Name = "SideRoofStripe",
			Size = Vector3.new(1.5, 1.45, outerRimZ * 2 + 2),
			CFrame = CFrame.new(sign * (boardOffsetX + 2.5), 30.0, 0) * CFrame.Angles(0, 0, math.rad(-sign * 6)),
			Color = Color3.fromRGB(42, 98, 178),
			Material = Enum.Material.Metal,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})

		for r = -120, 120, 24 do
			makePart({
				Name = "SideRoofRib",
				Size = Vector3.new(roofSpanX, 0.7, 1.2),
				Position = Vector3.new(roofX, 28.6, r),
				Color = railWhite,
				Material = Enum.Material.Metal,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
		end

		local roofZ = sign * (boardOffsetZ + roofSpanZ / 2 - 1)
		makePart({
			Name = "EndRoofCanopy",
			Size = Vector3.new(outerRimX * 2 + 2, 1.3, roofSpanZ),
			CFrame = CFrame.new(0, 29.5, roofZ) * CFrame.Angles(math.rad(sign * 6), 0, 0),
			Color = concreteColor,
			Material = Enum.Material.Concrete,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})
		makePart({
			Name = "EndRoofStripe",
			Size = Vector3.new(outerRimX * 2 + 2, 1.45, 1.5),
			CFrame = CFrame.new(0, 30.0, sign * (boardOffsetZ + 2.5)) * CFrame.Angles(math.rad(sign * 6), 0, 0),
			Color = Color3.fromRGB(42, 98, 178),
			Material = Enum.Material.Metal,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})

		for r = -140, 140, 24 do
			makePart({
				Name = "EndRoofRib",
				Size = Vector3.new(1.2, 0.7, roofSpanZ),
				Position = Vector3.new(r, 28.6, roofZ),
				Color = railWhite,
				Material = Enum.Material.Metal,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
		end
	end

	local floodlightLamps: { BasePart } = {}
	local floodlightLights: { SpotLight } = {}
	local towerX = boardOffsetX + 26
	local towerZ = boardOffsetZ + 26
	for _, xSign in { -1, 1 } do
		for _, zSign in { -1, 1 } do
			local tx = xSign * towerX
			local tz = zSign * towerZ
			makePart({
				Name = "FloodlightMast",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(68, 2.2, 2.2),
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
				Name = "FloodlightHousing",
				Size = Vector3.new(15, 5.5, 2.2),
				CFrame = headCF,
				Color = Color3.fromRGB(42, 50, 62),
				Material = Enum.Material.Metal,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
			local lamp = makePart({
				Name = "FloodlightLamp",
				Size = Vector3.new(13.6, 4.2, 0.4),
				CFrame = headCF * CFrame.new(0, 0, -1.1),
				Color = Color3.fromRGB(252, 250, 240),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = stadiumModel,
			})
			table.insert(floodlightLamps, lamp)

			local fSpot = Instance.new("SpotLight")
			fSpot.Color = Color3.fromRGB(255, 248, 232)
			fSpot.Brightness = 2.6
			fSpot.Range = 140
			fSpot.Angle = 82
			fSpot.Face = Enum.NormalId.Front
			fSpot.Enabled = false
			fSpot.Parent = lamp
			table.insert(floodlightLights, fSpot)
		end
	end

	local boardPos = Vector3.new(0, 38.5, -(boardOffsetZ + 12))
	local scoreboardModel, scoreLbl, timerLbl, bannerLbl = buildScoreboard(stadiumModel, boardPos)
	for _, px in { -22, 22 } do
		makePart({
			Name = "ScoreboardPylon",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(39, 1.8, 1.8),
			CFrame = CFrame.new(px, 31.5, boardPos.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = concreteColor,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = stadiumModel,
		})
	end

	buildStadiumFlag(stadiumModel, Vector3.new(-boardOffsetX - 6, 0, -boardOffsetZ - 6), Color3.fromRGB(42, 110, 214))
	buildStadiumFlag(stadiumModel, Vector3.new(boardOffsetX + 6, 0, -boardOffsetZ - 6), Color3.fromRGB(214, 68, 56))
	buildStadiumFlag(stadiumModel, Vector3.new(-boardOffsetX - 6, 0, boardOffsetZ + 6), Color3.fromRGB(238, 186, 48))
	buildStadiumFlag(stadiumModel, Vector3.new(boardOffsetX + 6, 0, boardOffsetZ + 6), Color3.fromRGB(56, 174, 112))

	buildOutsideEnvironment(stadiumModel, boardOffsetX, boardOffsetZ)

	return scoreLbl, timerLbl, bannerLbl, floodlightLamps, floodlightLights, scoreboardModel
end

function PitchBuilder.build(): PitchRefs
	clearPreviousScene()
	configureLighting()

	local root = Instance.new("Model")
	root.Name = "FootballStadium"
	root.Parent = Workspace

	local pitchLength = Config.Pitch.Length
	local pitchWidth = Config.Pitch.Width
	local pad = Config.Pitch.ApronPadding
	local lineW = Config.Pitch.LineWidth

	local baseGround = makePart({
		Name = "StadiumApron",
		Size = Vector3.new(pitchWidth + pad * 2 + 56, 4, pitchLength + pad * 2 + 56),
		Position = Vector3.new(0, -2.06, 0),
		Color = Color3.fromRGB(102, 162, 74),
		Material = Enum.Material.Grass,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = root,
	})
	baseGround.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.68, 0.35, 1.0, 0.7)

	local stripeCount = 16
	local stripeLength = pitchLength / stripeCount
	local lightTurf = Color3.fromRGB(118, 184, 72)
	local darkTurf = Color3.fromRGB(98, 162, 62)

	for i = 0, stripeCount - 1 do
		local zCenter = -pitchLength / 2 + (i + 0.5) * stripeLength
		local stripe = makePart({
			Name = "PitchStripe_" .. tostring(i + 1),
			Size = Vector3.new(pitchWidth + 14, 0.12, stripeLength),
			Position = Vector3.new(0, -0.06, zCenter),
			Color = if i % 2 == 0 then lightTurf else darkTurf,
			Material = Enum.Material.Grass,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = root,
		})
		stripe.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.65, 0.38, 1.0, 0.7)
	end

	local linesFolder = Instance.new("Folder")
	linesFolder.Name = "PitchLines"
	linesFolder.Parent = root

	local halfW = pitchWidth / 2
	local halfL = pitchLength / 2
	local yLine = 0.02

	makeLine(linesFolder, "TouchlineLeft", Vector3.new(-halfW, yLine, -halfL), Vector3.new(-halfW, yLine, halfL), lineW)
	makeLine(linesFolder, "TouchlineRight", Vector3.new(halfW, yLine, -halfL), Vector3.new(halfW, yLine, halfL), lineW)
	makeLine(linesFolder, "GoalLineAway", Vector3.new(-halfW, yLine, -halfL), Vector3.new(halfW, yLine, -halfL), lineW)
	makeLine(linesFolder, "GoalLineHome", Vector3.new(-halfW, yLine, halfL), Vector3.new(halfW, yLine, halfL), lineW)

	makeLine(linesFolder, "HalfwayLine", Vector3.new(-halfW, yLine, 0), Vector3.new(halfW, yLine, 0), lineW)
	makeArc(linesFolder, "CenterCircle", Vector3.new(0, yLine, 0), Config.Pitch.CenterCircleRadius, 0, math.pi * 2, 48, lineW)
	makePart({
		Name = "CenterSpot",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.06, 2.2, 2.2),
		CFrame = CFrame.new(0, yLine, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(246, 248, 252),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = linesFolder,
	})

	local penHalfW = Config.Pitch.PenaltyBoxWidth / 2
	local penDepth = Config.Pitch.PenaltyBoxDepth
	local gbHalfW = Config.Pitch.GoalBoxWidth / 2
	local gbDepth = Config.Pitch.GoalBoxDepth
	local spotOff = Config.Pitch.PenaltySpotOffset
	local penArcR = Config.Pitch.CenterCircleRadius

	for _, zSign in { -1, 1 } do
		local goalLineZ = zSign * halfL
		local penFrontZ = goalLineZ - zSign * penDepth
		local gbFrontZ = goalLineZ - zSign * gbDepth
		local spotZ = goalLineZ - zSign * spotOff

		makeLine(linesFolder, "PenBoxFront", Vector3.new(-penHalfW, yLine, penFrontZ), Vector3.new(penHalfW, yLine, penFrontZ), lineW)
		makeLine(linesFolder, "PenBoxLeft", Vector3.new(-penHalfW, yLine, goalLineZ), Vector3.new(-penHalfW, yLine, penFrontZ), lineW)
		makeLine(linesFolder, "PenBoxRight", Vector3.new(penHalfW, yLine, goalLineZ), Vector3.new(penHalfW, yLine, penFrontZ), lineW)

		makeLine(linesFolder, "GoalBoxFront", Vector3.new(-gbHalfW, yLine, gbFrontZ), Vector3.new(gbHalfW, yLine, gbFrontZ), lineW)
		makeLine(linesFolder, "GoalBoxLeft", Vector3.new(-gbHalfW, yLine, goalLineZ), Vector3.new(-gbHalfW, yLine, gbFrontZ), lineW)
		makeLine(linesFolder, "GoalBoxRight", Vector3.new(gbHalfW, yLine, goalLineZ), Vector3.new(gbHalfW, yLine, gbFrontZ), lineW)

		makePart({
			Name = "PenaltySpot",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.06, 1.7, 1.7),
			CFrame = CFrame.new(0, yLine, spotZ) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(246, 248, 252),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = linesFolder,
		})

		local dzFromSpot = math.abs(penFrontZ - spotZ)
		if dzFromSpot < penArcR then
			local halfSpan = math.acos(dzFromSpot / penArcR)
			local centerAngle = if zSign < 0 then math.pi / 2 else -math.pi / 2
			makeArc(
				linesFolder,
				"PenaltyArc",
				Vector3.new(0, yLine, spotZ),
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
			Size = Vector3.new(4.2, 0.22, 0.22),
			CFrame = CFrame.new(c.x, 2.1, c.z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(245, 247, 250),
			Material = Enum.Material.Metal,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = root,
		})
		makePart({
			Name = "CornerFlagPennant_" .. tostring(idx),
			Size = Vector3.new(1.5, 0.95, 0.14),
			Position = Vector3.new(c.x + (if c.x < 0 then 0.75 else -0.75), 3.7, c.z),
			Color = if idx % 2 == 1 then Color3.fromRGB(245, 196, 48) else Color3.fromRGB(238, 72, 62),
			Material = Enum.Material.Fabric,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = root,
		})
	end

	local awayAnchor, awayLights, awayEmitters = buildGoal(root, "AwayGoal", Config.Goal.AwayGoalZ, -1)
	local homeAnchor, homeLights, homeEmitters = buildGoal(root, "HomeGoal", Config.Goal.HomeGoalZ, 1)

	local scoreLbl, timerLbl, bannerLbl, floodLamps, floodLights, scoreboardModel = buildStadiumSurroundings(root)

	return {
		Root = root,
		AwayGoalAnchor = awayAnchor,
		HomeGoalAnchor = homeAnchor,
		ScoreTextLabel = scoreLbl,
		TimerTextLabel = timerLbl,
		BannerTextLabel = bannerLbl,
		AwayGoalLights = awayLights,
		HomeGoalLights = homeLights,
		AwayGoalEmitters = awayEmitters,
		HomeGoalEmitters = homeEmitters,
		StadiumFloodlightLamps = floodLamps,
		StadiumFloodlightLights = floodLights,
		ScoreboardModel = scoreboardModel,
	}
end

return PitchBuilder
