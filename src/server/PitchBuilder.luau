--!strict
-- Clears legacy/clutter scene objects and builds a clean, readable arcade
-- football stadium: striped pitch, full regulation markings, goals with nets,
-- simple stadium stands, floodlights, lighting, and a 3D stadium scoreboard.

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
		Size = Vector3.new(width, 0.06, length + width * 0.5),
		CFrame = cf,
		Color = Color3.fromRGB(246, 248, 250),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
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
	Lighting.ClockTime = 16.2 -- Crisp late-afternoon stadium sun
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(85, 96, 112)
	Lighting.OutdoorAmbient = Color3.fromRGB(110, 122, 138)
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.25
	Lighting.GeographicLatitude = 32

	-- Clean out old atmospheres/skies if any
	for _, child in Lighting:GetChildren() do
		if child:IsA("Atmosphere") or child:IsA("BloomEffect") or child:IsA("ColorCorrectionEffect") then
			child:Destroy()
		end
	end

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.22
	atmosphere.Offset = 0.25
	atmosphere.Color = Color3.fromRGB(206, 224, 244)
	atmosphere.Decay = Color3.fromRGB(130, 156, 186)
	atmosphere.Glare = 0.1
	atmosphere.Haze = 0.5
	atmosphere.Parent = Lighting

	local colorCorrection = Instance.new("ColorCorrectionEffect")
	colorCorrection.Saturation = 0.10
	colorCorrection.Contrast = 0.06
	colorCorrection.Parent = Lighting
end

local function buildGoal(parent: Instance, name: string, goalZ: number, outwardDir: number): ({ PointLight }, ParticleEmitter?)
	-- outwardDir = -1 for Away Goal (extends toward -Z), +1 for Home Goal (extends toward +Z)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local halfW = Config.Goal.Width / 2
	local height = Config.Goal.Height
	local depth = Config.Goal.Depth
	local thick = Config.Goal.PostThickness
	local backZ = goalZ + outwardDir * depth
	local postColor = Color3.fromRGB(248, 250, 252)

	-- Cylindrical posts (remember Roblox Cylinder length is along local X)
	local leftPost = makePart({
		Name = "LeftPost",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, thick, thick),
		CFrame = CFrame.new(-halfW, height / 2, goalZ) * CFrame.Angles(0, 0, math.rad(90)),
		Color = postColor,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	leftPost.CustomPhysicalProperties = PhysicalProperties.new(1, 0.2, 0.72, 1, 1)

	local rightPost = makePart({
		Name = "RightPost",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, thick, thick),
		CFrame = CFrame.new(halfW, height / 2, goalZ) * CFrame.Angles(0, 0, math.rad(90)),
		Color = postColor,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	rightPost.CustomPhysicalProperties = PhysicalProperties.new(1, 0.2, 0.72, 1, 1)

	local crossbar = makePart({
		Name = "Crossbar",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(Config.Goal.Width + thick, thick, thick),
		CFrame = CFrame.new(0, height, goalZ),
		Color = postColor,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	crossbar.CustomPhysicalProperties = PhysicalProperties.new(1, 0.2, 0.72, 1, 1)

	-- Rear support frame
	local frameColor = Color3.fromRGB(210, 216, 224)
	makePart({
		Name = "BackBarTop",
		Size = Vector3.new(Config.Goal.Width, 0.35, 0.35),
		Position = Vector3.new(0, height - 0.5, backZ),
		Color = frameColor,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	makePart({
		Name = "BackBarBottom",
		Size = Vector3.new(Config.Goal.Width, 0.35, 0.35),
		Position = Vector3.new(0, 0.2, backZ),
		Color = frameColor,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	for _, sideX in { -halfW, halfW } do
		makePart({
			Name = "BackPost",
			Size = Vector3.new(0.35, height - 0.5, 0.35),
			Position = Vector3.new(sideX, (height - 0.5) / 2, backZ),
			Color = frameColor,
			Material = Enum.Material.Metal,
			Parent = model,
		})
		makePart({
			Name = "TopSideBar",
			Size = Vector3.new(0.35, 0.35, depth),
			Position = Vector3.new(sideX, height - 0.25, goalZ + outwardDir * (depth / 2)),
			Color = frameColor,
			Material = Enum.Material.Metal,
			Parent = model,
		})
		makePart({
			Name = "BottomSideBar",
			Size = Vector3.new(0.35, 0.35, depth),
			Position = Vector3.new(sideX, 0.2, goalZ + outwardDir * (depth / 2)),
			Color = frameColor,
			Material = Enum.Material.Metal,
			Parent = model,
		})
	end

	-- Soft-catch physical net panels (low elasticity so ball settles cleanly in the net)
	local netProps = PhysicalProperties.new(0.5, 0.9, 0.08, 1, 1)
	local netColor = Color3.fromRGB(235, 240, 246)
	local midZ = goalZ + outwardDir * (depth / 2)

	local backNet = makePart({
		Name = "BackNet",
		Size = Vector3.new(Config.Goal.Width, height, 0.25),
		Position = Vector3.new(0, height / 2, backZ),
		Color = netColor,
		Material = Enum.Material.Fabric,
		Transparency = 0.72,
		Parent = model,
	})
	backNet.CustomPhysicalProperties = netProps

	local topNet = makePart({
		Name = "TopNet",
		Size = Vector3.new(Config.Goal.Width, 0.25, depth),
		Position = Vector3.new(0, height, midZ),
		Color = netColor,
		Material = Enum.Material.Fabric,
		Transparency = 0.72,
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
			Transparency = 0.72,
			Parent = model,
		})
		sideNet.CustomPhysicalProperties = netProps
	end

	-- Crisp visible net mesh strands (non-colliding visual weave)
	local meshFolder = Instance.new("Folder")
	meshFolder.Name = "NetMesh"
	meshFolder.Parent = model

	local strandColor = Color3.fromRGB(240, 244, 248)
	for x = -halfW + 1.5, halfW - 1.5, 2.0 do
		makePart({
			Name = "BackV",
			Size = Vector3.new(0.08, height, 0.08),
			Position = Vector3.new(x, height / 2, backZ),
			Color = strandColor,
			Transparency = 0.25,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = meshFolder,
		})
		makePart({
			Name = "TopV",
			Size = Vector3.new(0.08, 0.08, depth),
			Position = Vector3.new(x, height, midZ),
			Color = strandColor,
			Transparency = 0.25,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = meshFolder,
		})
	end

	for y = 1.5, height - 1.0, 2.0 do
		makePart({
			Name = "BackH",
			Size = Vector3.new(Config.Goal.Width, 0.08, 0.08),
			Position = Vector3.new(0, y, backZ),
			Color = strandColor,
			Transparency = 0.25,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = meshFolder,
		})
		for _, sideX in { -halfW, halfW } do
			makePart({
				Name = "SideH",
				Size = Vector3.new(0.08, 0.08, depth),
				Position = Vector3.new(sideX, y, midZ),
				Color = strandColor,
				Transparency = 0.25,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = meshFolder,
			})
		end
	end

	-- Goal celebration VFX anchor (flash lights + confetti/spark burst)
	local vfxAnchor = makePart({
		Name = "GoalVFXAnchor",
		Size = Vector3.new(1, 1, 1),
		Position = Vector3.new(0, height * 0.65, goalZ + outwardDir * 2.5),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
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
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	emitter.Lifetime = NumberRange.new(0.8, 1.4)
	emitter.Speed = NumberRange.new(18, 38)
	emitter.SpreadAngle = Vector2.new(75, 75)
	emitter.Acceleration = Vector3.new(0, -28, 0)
	emitter.Drag = 1.2
	emitter.Parent = vfxAnchor

	local lights: { PointLight } = {}
	for _, lx in { -halfW, halfW } do
		local lightPart = makePart({
			Name = "GoalFlashAnchor",
			Size = Vector3.new(0.5, 0.5, 0.5),
			Position = Vector3.new(lx, height, goalZ),
			Color = Color3.fromRGB(255, 220, 80),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = model,
		})
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 215, 64)
		light.Brightness = 0
		light.Range = 28
		light.Parent = lightPart
		table.insert(lights, light)
	end

	return lights, emitter
end

local function buildStadiumSurroundings(parent: Instance): (TextLabel?, TextLabel?, TextLabel?)
	local stadiumFolder = Instance.new("Folder")
	stadiumFolder.Name = "Stadium"
	stadiumFolder.Parent = parent

	local halfL = Config.Pitch.Length / 2
	local halfW = Config.Pitch.Width / 2
	local pad = Config.Pitch.ApronPadding

	-- Perimeter advertising boards (keeps ball inside playable stadium bowl)
	local boardHeight = 3.2
	local boardY = boardHeight / 2
	local boardOffsetX = halfW + 14
	local boardOffsetZ = halfL + 16

	local boardColors = {
		Color3.fromRGB(24, 58, 118),
		Color3.fromRGB(16, 108, 168),
		Color3.fromRGB(22, 42, 74),
	}

	-- Left and right touchline boards
	for _, sideX in { -boardOffsetX, boardOffsetX } do
		makePart({
			Name = "SideBoard",
			Size = Vector3.new(1.2, boardHeight, boardOffsetZ * 2),
			Position = Vector3.new(sideX, boardY, 0),
			Color = boardColors[1],
			Material = Enum.Material.SmoothPlastic,
			Parent = stadiumFolder,
		})
	end

	-- Endline boards (behind both goals)
	for _, sideZ in { -boardOffsetZ, boardOffsetZ } do
		makePart({
			Name = "EndBoard",
			Size = Vector3.new(boardOffsetX * 2, boardHeight, 1.2),
			Position = Vector3.new(0, boardY, sideZ),
			Color = boardColors[2],
			Material = Enum.Material.SmoothPlastic,
			Parent = stadiumFolder,
		})
	end

	-- High invisible safety walls well behind the boards so the ball never falls into the void
	local wallHeight = 56
	for _, sideX in { -(boardOffsetX + 2), boardOffsetX + 2 } do
		makePart({
			Name = "SafetyWallX",
			Size = Vector3.new(2, wallHeight, (boardOffsetZ + 4) * 2),
			Position = Vector3.new(sideX, wallHeight / 2, 0),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanQuery = false,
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
			Parent = stadiumFolder,
		})
	end

	-- Clean geometric tiered spectator stands (secondary visual framing)
	local tierCount = 5
	local concreteColor = Color3.fromRGB(68, 76, 88)
	local seatColors = {
		Color3.fromRGB(36, 99, 204),
		Color3.fromRGB(48, 114, 218),
		Color3.fromRGB(30, 82, 178),
	}

	for tier = 1, tierCount do
		local tierY = 2.5 + tier * 2.8
		local tierOffset = 6 + tier * 4.5
		local seatCol = seatColors[((tier - 1) % #seatColors) + 1]

		-- Side stands
		for _, sign in { -1, 1 } do
			makePart({
				Name = "SideStandTier",
				Size = Vector3.new(4.2, 2.6, halfL * 1.9),
				Position = Vector3.new(sign * (boardOffsetX + tierOffset), tierY, 0),
				Color = seatCol,
				Material = Enum.Material.SmoothPlastic,
				CanQuery = false,
				Parent = stadiumFolder,
			})
		end

		-- End stands
		for _, sign in { -1, 1 } do
			makePart({
				Name = "EndStandTier",
				Size = Vector3.new(halfW * 1.75, 2.6, 4.2),
				Position = Vector3.new(0, tierY, sign * (boardOffsetZ + tierOffset)),
				Color = seatCol,
				Material = Enum.Material.SmoothPlastic,
				CanQuery = false,
				Parent = stadiumFolder,
			})
		end
	end

	-- Subtle roof canopy beams above side stands
	for _, sign in { -1, 1 } do
		makePart({
			Name = "StandRoof",
			Size = Vector3.new(26, 1.4, halfL * 1.95),
			Position = Vector3.new(sign * (boardOffsetX + 18), 24, 0),
			Color = concreteColor,
			Material = Enum.Material.Metal,
			CanQuery = false,
			Parent = stadiumFolder,
		})
	end

	-- Four corner floodlight towers
	local towerDistX = boardOffsetX + pad - 4
	local towerDistZ = boardOffsetZ + pad - 4
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local tx = sx * towerDistX
			local tz = sz * towerDistZ
			makePart({
				Name = "FloodlightPole",
				Size = Vector3.new(2.2, 54, 2.2),
				Position = Vector3.new(tx, 27, tz),
				Color = Color3.fromRGB(92, 100, 112),
				Material = Enum.Material.Metal,
				CanQuery = false,
				Parent = stadiumFolder,
			})
			local head = makePart({
				Name = "FloodlightHead",
				Size = Vector3.new(10, 4.5, 2.2),
				CFrame = CFrame.lookAt(Vector3.new(tx, 54, tz), Vector3.new(0, 0, 0)),
				Color = Color3.fromRGB(255, 250, 232),
				Material = Enum.Material.Neon,
				CanQuery = false,
				Parent = stadiumFolder,
			})
			local spot = Instance.new("SpotLight")
			spot.Face = Enum.NormalId.Front
			spot.Brightness = 1.6
			spot.Range = 60
			spot.Angle = 75
			spot.Color = Color3.fromRGB(255, 248, 230)
			spot.Parent = head
		end
	end

	-- 3D Stadium Scoreboard behind the Away/Target Goal so it is visible while attacking!
	local boardPos = Vector3.new(0, 27, -(boardOffsetZ + 22))
	local boardFrame = makePart({
		Name = "StadiumScoreboard",
		Size = Vector3.new(44, 13, 2),
		Position = boardPos,
		Color = Color3.fromRGB(16, 20, 28),
		Material = Enum.Material.Metal,
		CanQuery = false,
		Parent = stadiumFolder,
	})
	-- Support pillars
	for _, px in { -16, 16 } do
		makePart({
			Name = "ScoreboardPillar",
			Size = Vector3.new(1.8, 22, 1.8),
			Position = Vector3.new(px, 11, boardPos.Z),
			Color = concreteColor,
			Material = Enum.Material.Metal,
			CanQuery = false,
			Parent = stadiumFolder,
		})
	end

	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Name = "ScoreboardDisplay"
	surfaceGui.Face = Enum.NormalId.Back -- Faces +Z (down the pitch toward player)
	surfaceGui.CanvasSize = Vector2.new(880, 260)
	surfaceGui.AlwaysOnTop = false
	surfaceGui.Parent = boardFrame

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(12, 17, 26)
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
	timerLabel.BackgroundColor3 = Color3.fromRGB(28, 100, 242)
	timerLabel.Font = Enum.Font.GothamBold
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
	bannerLabel.BackgroundColor3 = Color3.fromRGB(245, 180, 20)
	bannerLabel.BackgroundTransparency = 0.05
	bannerLabel.Font = Enum.Font.GothamBlack
	bannerLabel.TextColor3 = Color3.fromRGB(15, 20, 30)
	bannerLabel.TextScaled = true
	bannerLabel.Text = "GOAL!"
	bannerLabel.Visible = false
	bannerLabel.ZIndex = 5
	bannerLabel.Parent = bg

	return scoreLabel, timerLabel, bannerLabel
end

function PitchBuilder.clearExistingScene()
	-- Remove legacy/test objects while preserving core Roblox services (Camera, Terrain)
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

	-- Remove any stray non-character, non-essential top-level parts or folders from old tests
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

	-- Outer grass apron base (top surface at Y = -0.02 so mowed stripes sit cleanly flush at Y = 0)
	local baseGround = makePart({
		Name = "StadiumApron",
		Size = Vector3.new(pitchWidth + pad * 2 + 40, 4, pitchLength + pad * 2 + 40),
		Position = Vector3.new(0, -2.02, 0),
		Color = Color3.fromRGB(48, 114, 52),
		Material = Enum.Material.Grass,
		Parent = root,
	})
	baseGround.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.55, 0.2, 1, 1)

	-- Playable pitch surface with alternating mowed grass stripes for crisp speed/depth cues
	local stripesFolder = Instance.new("Folder")
	stripesFolder.Name = "PitchTurf"
	stripesFolder.Parent = root

	local stripeCount = 16
	local stripeLength = pitchLength / stripeCount
	local lightGrass = Color3.fromRGB(68, 152, 70)
	local darkGrass = Color3.fromRGB(58, 138, 62)

	for i = 0, stripeCount - 1 do
		local zCenter = -halfL + (i + 0.5) * stripeLength
		local stripe = makePart({
			Name = "TurfStripe_" .. tostring(i + 1),
			Size = Vector3.new(pitchWidth + 16, 1.0, stripeLength),
			Position = Vector3.new(0, -0.5, zCenter),
			Color = if i % 2 == 0 then lightGrass else darkGrass,
			Material = Enum.Material.Grass,
			Parent = stripesFolder,
		})
		stripe.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.55, 0.25, 1, 1)
	end

	-- Crisp regulation pitch markings
	local linesFolder = Instance.new("Folder")
	linesFolder.Name = "PitchMarkings"
	linesFolder.Parent = root
	local yLine = 0.03

	-- Touchlines and Goal lines
	makeLine(linesFolder, "TouchlineLeft", Vector3.new(-halfW, yLine, -halfL), Vector3.new(-halfW, yLine, halfL), lineW)
	makeLine(linesFolder, "TouchlineRight", Vector3.new(halfW, yLine, -halfL), Vector3.new(halfW, yLine, halfL), lineW)
	makeLine(linesFolder, "GoalLineAway", Vector3.new(-halfW, yLine, -halfL), Vector3.new(halfW, yLine, -halfL), lineW)
	makeLine(linesFolder, "GoalLineHome", Vector3.new(-halfW, yLine, halfL), Vector3.new(halfW, yLine, halfL), lineW)

	-- Halfway line, center circle, and center spot
	makeLine(linesFolder, "HalfwayLine", Vector3.new(-halfW, yLine, 0), Vector3.new(halfW, yLine, 0), lineW)
	makeArc(linesFolder, "CenterCircle", Vector3.new(0, yLine, 0), Config.Pitch.CenterCircleRadius, 0, math.pi * 2, 44, lineW)
	makePart({
		Name = "CenterSpot",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.08, 1.8, 1.8),
		CFrame = CFrame.new(0, yLine, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(246, 248, 250),
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = linesFolder,
	})

	-- Penalty boxes, goal areas, penalty spots, and penalty arcs at both ends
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

		-- Penalty box
		makeLine(linesFolder, tag .. "PenLeft", Vector3.new(-penHalfW, yLine, goalZ), Vector3.new(-penHalfW, yLine, penFrontZ), lineW)
		makeLine(linesFolder, tag .. "PenRight", Vector3.new(penHalfW, yLine, goalZ), Vector3.new(penHalfW, yLine, penFrontZ), lineW)
		makeLine(linesFolder, tag .. "PenFront", Vector3.new(-penHalfW, yLine, penFrontZ), Vector3.new(penHalfW, yLine, penFrontZ), lineW)

		-- Goal area (6-yard box)
		makeLine(linesFolder, tag .. "GoalBoxLeft", Vector3.new(-goalBoxHalfW, yLine, goalZ), Vector3.new(-goalBoxHalfW, yLine, goalBoxFrontZ), lineW)
		makeLine(linesFolder, tag .. "GoalBoxRight", Vector3.new(goalBoxHalfW, yLine, goalZ), Vector3.new(goalBoxHalfW, yLine, goalBoxFrontZ), lineW)
		makeLine(linesFolder, tag .. "GoalBoxFront", Vector3.new(-goalBoxHalfW, yLine, goalBoxFrontZ), Vector3.new(goalBoxHalfW, yLine, goalBoxFrontZ), lineW)

		-- Penalty spot
		makePart({
			Name = tag .. "PenaltySpot",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.08, 1.5, 1.5),
			CFrame = CFrame.new(0, yLine, penSpotZ) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(246, 248, 250),
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = linesFolder,
		})

		-- Penalty arc outside the penalty box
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
				18,
				lineW
			)
		end
	end

	-- Corner arcs + corner flags
	local cornerR = Config.Pitch.CornerArcRadius
	local corners = {
		{ x = -halfW, z = -halfL, a0 = 0, a1 = math.pi / 2 },
		{ x = halfW, z = -halfL, a0 = math.pi / 2, a1 = math.pi },
		{ x = halfW, z = halfL, a0 = math.pi, a1 = math.pi * 1.5 },
		{ x = -halfW, z = halfL, a0 = math.pi * 1.5, a1 = math.pi * 2 },
	}
	for idx, c in corners do
		makeArc(linesFolder, "CornerArc" .. tostring(idx), Vector3.new(c.x, yLine, c.z), cornerR, c.a0, c.a1, 10, lineW)
		makePart({
			Name = "CornerFlagPole_" .. tostring(idx),
			Size = Vector3.new(0.18, 4.5, 0.18),
			Position = Vector3.new(c.x, 2.25, c.z),
			Color = Color3.fromRGB(245, 245, 245),
			CanCollide = false,
			CanQuery = false,
			Parent = root,
		})
		makePart({
			Name = "CornerFlag_" .. tostring(idx),
			Size = Vector3.new(1.3, 0.85, 0.08),
			Position = Vector3.new(c.x + (if c.x < 0 then 0.65 else -0.65), 4.05, c.z),
			Color = Color3.fromRGB(245, 158, 11),
			CanCollide = false,
			CanQuery = false,
			Parent = root,
		})
	end

	-- Goals at both ends
	local awayLights, awayEmitter = buildGoal(root, "AwayGoal", Config.Goal.AwayGoalZ, -1)
	local homeLights, homeEmitter = buildGoal(root, "HomeGoal", Config.Goal.HomeGoalZ, 1)

	-- Stadium surroundings & 3D scoreboard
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
