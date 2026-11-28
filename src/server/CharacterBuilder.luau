--!strict
-- Builds a lean, smooth, cartoon-sports ~7.0-stud footballer rig using
-- rounded capsule limbs, sphere joint caps, beveled torso meshes, cleats,
-- and lightweight slide/landing particle emitters.

local PhysicsService = game:GetService("PhysicsService")

local CharacterBuilder = {}

export type KitColors = {
	Jersey: Color3,
	JerseyAccent: Color3,
	Shorts: Color3,
	Socks: Color3,
	Skin: Color3,
	Hair: Color3,
	Boots: Color3,
	Gloves: Color3?,
	NumberText: string,
}

local PLAYER_KIT: KitColors = {
	Jersey = Color3.fromRGB(36, 118, 246),
	JerseyAccent = Color3.fromRGB(250, 252, 255),
	Shorts = Color3.fromRGB(22, 36, 68),
	Socks = Color3.fromRGB(250, 252, 255),
	Skin = Color3.fromRGB(232, 186, 148),
	Hair = Color3.fromRGB(42, 34, 28),
	Boots = Color3.fromRGB(255, 116, 32),
	Gloves = nil,
	NumberText = "10",
}

local GK_KIT: KitColors = {
	Jersey = Color3.fromRGB(234, 244, 42),
	JerseyAccent = Color3.fromRGB(24, 30, 40),
	Shorts = Color3.fromRGB(24, 30, 40),
	Socks = Color3.fromRGB(234, 244, 42),
	Skin = Color3.fromRGB(208, 160, 122),
	Hair = Color3.fromRGB(32, 26, 22),
	Boots = Color3.fromRGB(32, 206, 250),
	Gloves = Color3.fromRGB(252, 254, 255),
	NumberText = "1",
}

local function ensureCollisionGroups()
	pcall(function()
		PhysicsService:RegisterCollisionGroup("Ball")
	end)
	pcall(function()
		PhysicsService:RegisterCollisionGroup("Character")
	end)
	pcall(function()
		PhysicsService:CollisionGroupSetCollidable("Ball", "Character", false)
	end)
end

local function makeBodyPart(
	name: string,
	size: Vector3,
	color: Color3,
	parent: Instance,
	canCollide: boolean?,
	meshType: Enum.MeshType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = if canCollide ~= nil then canCollide else false
	p.Massless = (name ~= "HumanoidRootPart")
	p.CollisionGroup = "Character"
	if meshType then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = meshType
		mesh.Parent = p
	end
	p.Parent = parent
	return p
end

local function weldVisual(
	part0: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	shape: Enum.PartType?,
	meshType: Enum.MeshType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CollisionGroup = "Character"
	if shape then
		p.Shape = shape
	end
	if meshType then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = meshType
		mesh.Parent = p
	end
	p.CFrame = part0.CFrame * offset
	p.Parent = part0

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = part0
	weld.Part1 = p
	weld.Parent = p
	return p
end

local function createMotor(name: string, part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame): Motor6D
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = c0
	m.C1 = c1
	m.Parent = part0
	return m
end

-- Helper to attach lightweight slide grass-flecks and hard-landing dust emitters
local function attachMovementVFX(root: BasePart)
	local footAttachment = Instance.new("Attachment")
	footAttachment.Name = "FootVFXAttachment"
	footAttachment.Position = Vector3.new(0, -3.2, 0)
	footAttachment.Parent = root

	local grassFlecks = Instance.new("ParticleEmitter")
	grassFlecks.Name = "GrassFlecks"
	grassFlecks.Enabled = false
	grassFlecks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(96, 212, 84)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(64, 168, 58)),
	})
	grassFlecks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(1, 0.08),
	})
	grassFlecks.Lifetime = NumberRange.new(0.35, 0.65)
	grassFlecks.Speed = NumberRange.new(8, 18)
	grassFlecks.SpreadAngle = Vector2.new(65, 50)
	grassFlecks.Acceleration = Vector3.new(0, -38, 0)
	grassFlecks.Drag = 1.5
	grassFlecks.Parent = footAttachment

	local dustPuff = Instance.new("ParticleEmitter")
	dustPuff.Name = "DustPuff"
	dustPuff.Enabled = false
	dustPuff.Color = ColorSequence.new(Color3.fromRGB(242, 240, 230))
	dustPuff.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	dustPuff.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1.35),
	})
	dustPuff.Lifetime = NumberRange.new(0.3, 0.55)
	dustPuff.Speed = NumberRange.new(4, 11)
	dustPuff.SpreadAngle = Vector2.new(80, 35)
	dustPuff.Acceleration = Vector3.new(0, 4, 0)
	dustPuff.Drag = 3.0
	dustPuff.Parent = footAttachment
end

function CharacterBuilder.createRig(name: string, isGoalkeeper: boolean, spawnCF: CFrame): Model
	ensureCollisionGroups()
	local kit = if isGoalkeeper then GK_KIT else PLAYER_KIT

	local model = Instance.new("Model")
	model.Name = name

	-- Root Part (~7.0-stud tall athletic footballer; stands with boot soles flush at Y = 0)
	local root = makeBodyPart("HumanoidRootPart", Vector3.new(1.75, 2.05, 1.05), Color3.fromRGB(255, 255, 255), model, true)
	root.Transparency = 1
	root.CFrame = spawnCF
	root.CustomPhysicalProperties = PhysicalProperties.new(1.0, 0.3, 0.0, 1.0, 1.0)
	attachMovementVFX(root)

	-- Smooth beveled torso & rounded head
	local lowerTorso = makeBodyPart("LowerTorso", Vector3.new(1.56, 0.78, 0.92), kit.Shorts, model, false, Enum.MeshType.Head)
	local upperTorso = makeBodyPart("UpperTorso", Vector3.new(1.78, 1.58, 0.98), kit.Jersey, model, false, Enum.MeshType.Head)
	local head = makeBodyPart("Head", Vector3.new(1.14, 1.24, 1.16), kit.Skin, model, false, Enum.MeshType.Sphere)

	-- Rounded capsule arms (using smooth Cylinder mesh)
	local leftUpperArm = makeBodyPart("LeftUpperArm", Vector3.new(0.45, 1.35, 0.45), kit.Skin, model, false, Enum.MeshType.Cylinder)
	local leftLowerArm = makeBodyPart("LeftLowerArm", Vector3.new(0.40, 1.28, 0.40), kit.Skin, model, false, Enum.MeshType.Cylinder)
	local rightUpperArm = makeBodyPart("RightUpperArm", Vector3.new(0.45, 1.35, 0.45), kit.Skin, model, false, Enum.MeshType.Cylinder)
	local rightLowerArm = makeBodyPart("RightLowerArm", Vector3.new(0.40, 1.28, 0.40), kit.Skin, model, false, Enum.MeshType.Cylinder)

	-- Longer athletic rounded legs
	local leftUpperLeg = makeBodyPart("LeftUpperLeg", Vector3.new(0.56, 1.72, 0.56), kit.Skin, model, false, Enum.MeshType.Cylinder)
	local leftLowerLeg = makeBodyPart("LeftLowerLeg", Vector3.new(0.47, 1.68, 0.47), kit.Socks, model, false, Enum.MeshType.Cylinder)
	local rightUpperLeg = makeBodyPart("RightUpperLeg", Vector3.new(0.56, 1.72, 0.56), kit.Skin, model, false, Enum.MeshType.Cylinder)
	local rightLowerLeg = makeBodyPart("RightLowerLeg", Vector3.new(0.47, 1.68, 0.47), kit.Socks, model, false, Enum.MeshType.Cylinder)

	-- Rotate Cylinder meshes cleanly vertically? Note: SpecialMesh Cylinder aligns with X-axis;
	-- using Head meshType aligns vertically along Y with smoothly beveled ends!
	for _, limb in {
		leftUpperArm,
		leftLowerArm,
		rightUpperArm,
		rightLowerArm,
		leftUpperLeg,
		leftLowerLeg,
		rightUpperLeg,
		rightLowerLeg,
	} do
		local sm = limb:FindFirstChildOfClass("SpecialMesh")
		if sm then
			sm.MeshType = Enum.MeshType.Head
			sm.Scale = Vector3.new(1, 1.04, 1)
		end
	end

	-- Smooth spherical joint caps so bends never expose hard corners
	weldVisual(leftUpperArm, "ShoulderCapL", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, 0.62, 0), kit.Jersey, Enum.PartType.Ball)
	weldVisual(rightUpperArm, "ShoulderCapR", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, 0.62, 0), kit.Jersey, Enum.PartType.Ball)
	weldVisual(leftUpperArm, "ElbowCapL", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, -0.64, 0), if isGoalkeeper then kit.Jersey else kit.Skin, Enum.PartType.Ball)
	weldVisual(rightUpperArm, "ElbowCapR", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, -0.64, 0), if isGoalkeeper then kit.Jersey else kit.Skin, Enum.PartType.Ball)
	weldVisual(leftUpperLeg, "KneeCapL", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, -0.82, 0), kit.Skin, Enum.PartType.Ball)
	weldVisual(rightUpperLeg, "KneeCapR", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, -0.82, 0), kit.Skin, Enum.PartType.Ball)

	-- Jersey chest accent & rounded collar
	weldVisual(upperTorso, "JerseyStripeFront", Vector3.new(0.36, 1.48, 0.14), CFrame.new(0, 0, -0.45), kit.JerseyAccent, nil, Enum.MeshType.Head)
	weldVisual(upperTorso, "Collar", Vector3.new(0.76, 0.22, 0.76), CFrame.new(0, 0.78, 0), kit.JerseyAccent, nil, Enum.MeshType.Head)

	-- Back number display (using small flat plate welded cleanly on back of jersey)
	local numPlate = weldVisual(upperTorso, "NumberPlate", Vector3.new(0.95, 0.95, 0.04), CFrame.new(0, 0.08, 0.48), kit.Jersey)
	numPlate.Transparency = 1
	local backGui = Instance.new("SurfaceGui")
	backGui.Name = "JerseyNumber"
	backGui.Face = Enum.NormalId.Back
	backGui.CanvasSize = Vector2.new(128, 128)
	backGui.Parent = numPlate
	local numLabel = Instance.new("TextLabel")
	numLabel.Size = UDim2.fromScale(1, 1)
	numLabel.BackgroundTransparency = 1
	numLabel.Font = Enum.Font.GothamBlack
	numLabel.Text = kit.NumberText
	numLabel.TextColor3 = kit.JerseyAccent
	numLabel.TextScaled = true
	numLabel.Parent = backGui

	-- Smooth sleeves
	if isGoalkeeper then
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.49, 1.32, 0.49), CFrame.new(0, 0, 0), kit.Jersey, nil, Enum.MeshType.Head)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.49, 1.32, 0.49), CFrame.new(0, 0, 0), kit.Jersey, nil, Enum.MeshType.Head)
		weldVisual(leftLowerArm, "LongSleeveL", Vector3.new(0.44, 0.96, 0.44), CFrame.new(0, 0.16, 0), kit.Jersey, nil, Enum.MeshType.Head)
		weldVisual(rightLowerArm, "LongSleeveR", Vector3.new(0.44, 0.96, 0.44), CFrame.new(0, 0.16, 0), kit.Jersey, nil, Enum.MeshType.Head)
	else
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.50, 0.64, 0.50), CFrame.new(0, 0.34, 0), kit.Jersey, nil, Enum.MeshType.Head)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.50, 0.64, 0.50), CFrame.new(0, 0.34, 0), kit.Jersey, nil, Enum.MeshType.Head)
	end

	-- Rounded hands or padded goalkeeper gloves
	local handSize = if kit.Gloves then Vector3.new(0.50, 0.52, 0.52) else Vector3.new(0.36, 0.38, 0.38)
	local handColor = kit.Gloves or kit.Skin
	weldVisual(leftLowerArm, "LeftHand", handSize, CFrame.new(0, -0.68, 0), handColor, Enum.PartType.Ball)
	weldVisual(rightLowerArm, "RightHand", handSize, CFrame.new(0, -0.68, 0), handColor, Enum.PartType.Ball)

	-- Smooth shorts thighs
	weldVisual(leftUpperLeg, "ShortLegL", Vector3.new(0.64, 0.96, 0.64), CFrame.new(0, 0.38, 0), kit.Shorts, nil, Enum.MeshType.Head)
	weldVisual(rightUpperLeg, "ShortLegR", Vector3.new(0.64, 0.96, 0.64), CFrame.new(0, 0.38, 0), kit.Shorts, nil, Enum.MeshType.Head)

	-- Sock trim bands & rounded cartoon-sports cleats
	weldVisual(leftLowerLeg, "SockTrimL", Vector3.new(0.50, 0.18, 0.50), CFrame.new(0, 0.66, 0), kit.Jersey, nil, Enum.MeshType.Head)
	weldVisual(rightLowerLeg, "SockTrimR", Vector3.new(0.50, 0.18, 0.50), CFrame.new(0, 0.66, 0), kit.Jersey, nil, Enum.MeshType.Head)
	weldVisual(leftLowerLeg, "LeftBoot", Vector3.new(0.50, 0.38, 0.96), CFrame.new(0, -0.72, -0.20), kit.Boots, nil, Enum.MeshType.Sphere)
	weldVisual(rightLowerLeg, "RightBoot", Vector3.new(0.50, 0.38, 0.96), CFrame.new(0, -0.72, -0.20), kit.Boots, nil, Enum.MeshType.Sphere)

	-- Rounded stylized hair + crisp expressive eyes
	weldVisual(head, "HairCap", Vector3.new(1.22, 0.72, 1.24), CFrame.new(0, 0.36, 0.08), kit.Hair, nil, Enum.MeshType.Sphere)
	weldVisual(head, "HairTuft", Vector3.new(0.68, 0.36, 0.74), CFrame.new(0, 0.62, -0.26), kit.Hair, nil, Enum.MeshType.Sphere)
	weldVisual(head, "LeftEye", Vector3.new(0.16, 0.20, 0.12), CFrame.new(-0.24, 0.06, -0.54), Color3.fromRGB(22, 26, 34), Enum.PartType.Ball)
	weldVisual(head, "RightEye", Vector3.new(0.16, 0.20, 0.12), CFrame.new(0.24, 0.06, -0.54), Color3.fromRGB(22, 26, 34), Enum.PartType.Ball)

	-- Articulated Motor6D skeleton (scaled cleanly to ~7.0 studs)
	createMotor("RootJoint", root, lowerTorso, CFrame.new(0, -0.24, 0), CFrame.new(0, 0, 0))
	createMotor("Waist", lowerTorso, upperTorso, CFrame.new(0, 0.36, 0), CFrame.new(0, -0.78, 0))
	createMotor("Neck", upperTorso, head, CFrame.new(0, 0.84, 0), CFrame.new(0, -0.64, 0))

	createMotor("LeftShoulder", upperTorso, leftUpperArm, CFrame.new(-1.10, 0.56, 0), CFrame.new(0, 0.60, 0))
	createMotor("LeftElbow", leftUpperArm, leftLowerArm, CFrame.new(0, -0.62, 0), CFrame.new(0, 0.60, 0))
	createMotor("RightShoulder", upperTorso, rightUpperArm, CFrame.new(1.10, 0.56, 0), CFrame.new(0, 0.60, 0))
	createMotor("RightElbow", rightUpperArm, rightLowerArm, CFrame.new(0, -0.62, 0), CFrame.new(0, 0.60, 0))

	createMotor("LeftHip", lowerTorso, leftUpperLeg, CFrame.new(-0.44, -0.12, 0), CFrame.new(0, 0.84, 0))
	createMotor("LeftKnee", leftUpperLeg, leftLowerLeg, CFrame.new(0, -0.86, 0), CFrame.new(0, 0.80, 0))
	createMotor("RightHip", lowerTorso, rightUpperLeg, CFrame.new(0.44, -0.12, 0), CFrame.new(0, 0.84, 0))
	createMotor("RightKnee", rightUpperLeg, rightLowerLeg, CFrame.new(0, -0.86, 0), CFrame.new(0, 0.80, 0))

	local humanoid = Instance.new("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 2.75 -- Places rounded boot soles cleanly flush on Y = 0
	humanoid.WalkSpeed = 24
	humanoid.JumpPower = 48
	humanoid.UseJumpPower = true
	humanoid.AutoRotate = false
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = math.huge
	humanoid.Health = math.huge
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = model

	model.PrimaryPart = root
	model:SetAttribute("AnimState", "Idle")
	model:SetAttribute("AnimStartTime", 0)
	model:SetAttribute("AnimDir", 0)
	model:SetAttribute("IsSprinting", false)
	model:SetAttribute("IsGoalkeeper", isGoalkeeper)
	model:SetAttribute("ChargeAlpha", 0)
	model:SetAttribute("CurveBias", 0)
	model:SetAttribute("MoveSpeed", 0)

	return model
end

return CharacterBuilder
