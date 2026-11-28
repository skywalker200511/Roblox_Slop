--!strict
-- Builds the white articulated mannequin footballer rig (~6.8 studs tall) wearing
-- a colored football jersey with back number, sculpted V-tapered athletic torso
-- (no boxy square block), properly proportioned head with layered hair, spherical
-- mannequin joint caps, Motor6D locomotion joints, BallSocketConstraint ragdoll
-- sockets, and NoCollisionConstraints for jitter-free ragdoll physics.

local PhysicsService = game:GetService("PhysicsService")

local CharacterBuilder = {}

export type KitColors = {
	Mannequin: Color3,
	Joint: Color3,
	Jersey: Color3,
	JerseyAccent: Color3,
	Hair: Color3,
	Boots: Color3,
	Gloves: Color3?,
	NumberText: string,
}

local KITS: { [string]: KitColors } = {
	Player = {
		Mannequin = Color3.fromRGB(246, 248, 252),
		Joint = Color3.fromRGB(210, 216, 224),
		Jersey = Color3.fromRGB(30, 96, 214),
		JerseyAccent = Color3.fromRGB(246, 249, 255),
		Hair = Color3.fromRGB(36, 30, 26),
		Boots = Color3.fromRGB(238, 242, 248),
		Gloves = nil,
		NumberText = "10",
	},
	Goalkeeper = {
		Mannequin = Color3.fromRGB(246, 248, 252),
		Joint = Color3.fromRGB(210, 216, 224),
		Jersey = Color3.fromRGB(208, 222, 42),
		JerseyAccent = Color3.fromRGB(24, 30, 40),
		Hair = Color3.fromRGB(30, 25, 22),
		Boots = Color3.fromRGB(238, 242, 248),
		Gloves = Color3.fromRGB(246, 249, 255),
		NumberText = "1",
	},
	Opponent = {
		Mannequin = Color3.fromRGB(246, 248, 252),
		Joint = Color3.fromRGB(210, 216, 224),
		Jersey = Color3.fromRGB(208, 44, 52),
		JerseyAccent = Color3.fromRGB(248, 250, 252),
		Hair = Color3.fromRGB(48, 34, 24),
		Boots = Color3.fromRGB(238, 242, 248),
		Gloves = nil,
		NumberText = "9",
	},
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
	meshType: Enum.MeshType?,
	meshScale: Vector3?,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = if canCollide ~= nil then canCollide else false
	p.Massless = (name ~= "HumanoidRootPart")
	p.CollisionGroup = "Character"
	p.CustomPhysicalProperties = PhysicalProperties.new(0.85, 0.42, 0.10, 1.0, 1.0)
	if meshType then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = meshType
		if meshScale then
			mesh.Scale = meshScale
		end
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
	meshType: Enum.MeshType?,
	meshScale: Vector3?,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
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
		if meshScale then
			mesh.Scale = meshScale
		end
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

local function createNoCollision(part0: BasePart, part1: BasePart)
	local nc = Instance.new("NoCollisionConstraint")
	nc.Part0 = part0
	nc.Part1 = part1
	nc.Parent = part0
end

local function createRagdollJoint(
	name: string,
	part0: BasePart,
	part1: BasePart,
	c0: CFrame,
	c1: CFrame,
	upperAngleDeg: number,
	twistAngleDeg: number
): BallSocketConstraint
	local att0 = Instance.new("Attachment")
	att0.Name = name .. "Att0"
	att0.CFrame = c0
	att0.Parent = part0

	local att1 = Instance.new("Attachment")
	att1.Name = name .. "Att1"
	att1.CFrame = c1
	att1.Parent = part1

	local socket = Instance.new("BallSocketConstraint")
	socket.Name = "Ragdoll_" .. name
	socket.Attachment0 = att0
	socket.Attachment1 = att1
	socket.LimitsEnabled = true
	socket.UpperAngle = upperAngleDeg
	socket.TwistLimitsEnabled = true
	socket.TwistLowerAngle = -twistAngleDeg
	socket.TwistUpperAngle = twistAngleDeg
	socket.Restitution = 0.06
	socket.Enabled = false
	socket.Parent = part0

	createNoCollision(part0, part1)
	return socket
end

local function attachMovementVFX(root: BasePart)
	local footAttachment = Instance.new("Attachment")
	footAttachment.Name = "FootVFXAttachment"
	footAttachment.Position = Vector3.new(0, -3.1, 0)
	footAttachment.Parent = root

	local grassFlecks = Instance.new("ParticleEmitter")
	grassFlecks.Name = "GrassFlecks"
	grassFlecks.Enabled = false
	grassFlecks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(88, 166, 76)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(64, 134, 58)),
	})
	grassFlecks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.24),
		NumberSequenceKeypoint.new(1, 0.06),
	})
	grassFlecks.Lifetime = NumberRange.new(0.32, 0.58)
	grassFlecks.Speed = NumberRange.new(7, 16)
	grassFlecks.SpreadAngle = Vector2.new(65, 50)
	grassFlecks.Acceleration = Vector3.new(0, -38, 0)
	grassFlecks.Drag = 1.6
	grassFlecks.Parent = footAttachment

	local dustPuff = Instance.new("ParticleEmitter")
	dustPuff.Name = "DustPuff"
	dustPuff.Enabled = false
	dustPuff.Color = ColorSequence.new(Color3.fromRGB(230, 228, 218))
	dustPuff.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.42),
		NumberSequenceKeypoint.new(1, 1),
	})
	dustPuff.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.40),
		NumberSequenceKeypoint.new(1, 1.25),
	})
	dustPuff.Lifetime = NumberRange.new(0.28, 0.52)
	dustPuff.Speed = NumberRange.new(4, 10)
	dustPuff.SpreadAngle = Vector2.new(80, 35)
	dustPuff.Acceleration = Vector3.new(0, 4, 0)
	dustPuff.Drag = 3.0
	dustPuff.Parent = footAttachment
end

function CharacterBuilder.createRig(name: string, isGoalkeeper: boolean, spawnCF: CFrame, kitOverride: string?): Model
	ensureCollisionGroups()
	local kitKey = kitOverride or (if isGoalkeeper then "Goalkeeper" else "Player")
	local kit = KITS[kitKey] or KITS.Player
	local bodyMat = Enum.Material.SmoothPlastic
	local jerseyMat = Enum.Material.Fabric

	local model = Instance.new("Model")
	model.Name = name

	local root = makeBodyPart("HumanoidRootPart", Vector3.new(1.56, 1.95, 0.90), kit.Mannequin, model, true, nil, nil, bodyMat)
	root.Transparency = 1
	root.CFrame = spawnCF
	root.CustomPhysicalProperties = PhysicalProperties.new(1.0, 0.3, 0.0, 1.0, 1.0)
	attachMovementVFX(root)

	-- Invisible physics cores for LowerTorso & UpperTorso (eliminates the boxy square silhouette!)
	local lowerTorso = makeBodyPart("LowerTorso", Vector3.new(1.36, 0.76, 0.80), kit.Mannequin, model, false, nil, nil, bodyMat)
	lowerTorso.Transparency = 1

	-- White articulated mannequin pelvis & narrow waist joint ball
	weldVisual(lowerTorso, "PelvisSculpt", Vector3.new(1.38, 0.76, 0.82), CFrame.new(0, -0.02, 0), kit.Mannequin, nil, Enum.MeshType.Sphere, Vector3.new(1.02, 0.98, 0.98), bodyMat)
	weldVisual(lowerTorso, "WaistJointBall", Vector3.new(0.96, 0.40, 0.66), CFrame.new(0, 0.36, 0), kit.Joint, nil, Enum.MeshType.Sphere, Vector3.new(1.0, 1.0, 1.0), bodyMat)

	local upperTorso = makeBodyPart("UpperTorso", Vector3.new(1.52, 1.44, 0.84), kit.Jersey, model, false, nil, nil, jerseyMat)
	upperTorso.Transparency = 1

	-- Sculpted V-tapered athletic jersey torso (broad rounded chest tapering cleanly to waist)
	weldVisual(upperTorso, "JerseyChestUpper", Vector3.new(1.66, 0.90, 0.90), CFrame.new(0, 0.28, -0.02), kit.Jersey, nil, Enum.MeshType.Sphere, Vector3.new(1.02, 1.04, 0.96), jerseyMat)
	weldVisual(upperTorso, "JerseyShoulderL", Vector3.new(0.68, 0.56, 0.72), CFrame.new(-0.56, 0.44, 0), kit.Jersey, nil, Enum.MeshType.Sphere, Vector3.new(1.0, 1.0, 1.0), jerseyMat)
	weldVisual(upperTorso, "JerseyShoulderR", Vector3.new(0.68, 0.56, 0.72), CFrame.new(0.56, 0.44, 0), kit.Jersey, nil, Enum.MeshType.Sphere, Vector3.new(1.0, 1.0, 1.0), jerseyMat)
	weldVisual(upperTorso, "JerseyTorsoMid", Vector3.new(1.36, 0.92, 0.80), CFrame.new(0, -0.12, 0), kit.Jersey, nil, Enum.MeshType.Head, Vector3.new(1.0, 1.0, 1.0), jerseyMat)
	weldVisual(upperTorso, "JerseyWaistHem", Vector3.new(1.24, 0.38, 0.74), CFrame.new(0, -0.54, 0), kit.Jersey, nil, Enum.MeshType.Head, Vector3.new(1.0, 1.0, 1.0), jerseyMat)

	-- Clean athletic jersey collar & subtle center accent stripe
	weldVisual(upperTorso, "JerseyCollar", Vector3.new(0.76, 0.18, 0.76), CFrame.new(0, 0.70, 0), kit.JerseyAccent, nil, Enum.MeshType.Head, Vector3.new(1.0, 1.0, 1.0), jerseyMat)
	weldVisual(upperTorso, "JerseyStripeFront", Vector3.new(0.28, 1.24, 0.10), CFrame.new(0, 0.04, -0.40), kit.JerseyAccent, nil, Enum.MeshType.Head, Vector3.new(1.0, 1.0, 1.0), jerseyMat)

	-- White mannequin neck stem
	weldVisual(upperTorso, "NeckStem", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, 0.82, 0), kit.Mannequin, nil, Enum.MeshType.Head, Vector3.new(1.0, 1.0, 1.0), bodyMat)

	-- Crisp 512x512 back jersey number
	local numPlate = weldVisual(upperTorso, "NumberPlate", Vector3.new(0.92, 0.92, 0.04), CFrame.new(0, 0.06, 0.44), kit.Jersey, nil, nil, nil, bodyMat)
	numPlate.Transparency = 1
	local backGui = Instance.new("SurfaceGui")
	backGui.Name = "JerseyNumber"
	backGui.Face = Enum.NormalId.Back
	backGui.CanvasSize = Vector2.new(512, 512)
	backGui.Parent = numPlate
	local numLabel = Instance.new("TextLabel")
	numLabel.Size = UDim2.fromScale(1, 1)
	numLabel.BackgroundTransparency = 1
	numLabel.Font = Enum.Font.GothamBlack
	numLabel.Text = kit.NumberText
	numLabel.TextColor3 = kit.JerseyAccent
	numLabel.TextScaled = true
	numLabel.Parent = backGui

	-- Properly proportioned human-mannequin head (no stretched egg shape!) with layered hair
	local head = makeBodyPart("Head", Vector3.new(1.06, 1.12, 1.08), kit.Mannequin, model, false, Enum.MeshType.Sphere, Vector3.new(1.0, 1.02, 1.0), bodyMat)
	weldVisual(head, "JawContour", Vector3.new(0.84, 0.46, 0.88), CFrame.new(0, -0.26, -0.05), kit.Mannequin, nil, Enum.MeshType.Sphere, Vector3.new(0.98, 0.96, 1.0), bodyMat)

	-- Sculpted layered athletic hair
	weldVisual(head, "HairCrown", Vector3.new(1.14, 0.66, 1.18), CFrame.new(0, 0.28, 0.05), kit.Hair, nil, Enum.MeshType.Sphere, Vector3.new(1.0, 1.0, 1.0), bodyMat)
	weldVisual(head, "HairBack", Vector3.new(1.10, 0.80, 0.72), CFrame.new(0, 0.02, 0.28), kit.Hair, nil, Enum.MeshType.Sphere, Vector3.new(1.0, 1.0, 1.0), bodyMat)
	weldVisual(head, "HairSideL", Vector3.new(0.32, 0.62, 0.78), CFrame.new(-0.44, 0.14, 0.08), kit.Hair, nil, Enum.MeshType.Sphere, Vector3.new(1.0, 1.0, 1.0), bodyMat)
	weldVisual(head, "HairSideR", Vector3.new(0.32, 0.62, 0.78), CFrame.new(0.44, 0.14, 0.08), kit.Hair, nil, Enum.MeshType.Sphere, Vector3.new(1.0, 1.0, 1.0), bodyMat)
	weldVisual(head, "HairFrontSweep", Vector3.new(0.94, 0.36, 0.62), CFrame.new(0.04, 0.42, -0.26) * CFrame.Angles(math.rad(-14), math.rad(8), math.rad(-6)), kit.Hair, nil, Enum.MeshType.Sphere, Vector3.new(1.0, 1.0, 1.0), bodyMat)
	weldVisual(head, "HairQuiff", Vector3.new(0.66, 0.28, 0.54), CFrame.new(-0.08, 0.52, -0.10) * CFrame.Angles(math.rad(-10), math.rad(-6), math.rad(8)), kit.Hair, nil, Enum.MeshType.Sphere, Vector3.new(1.0, 1.0, 1.0), bodyMat)

	-- Articulated white mannequin arms with jersey sleeves & spherical joint caps
	local leftUpperArm = makeBodyPart("LeftUpperArm", Vector3.new(0.42, 1.24, 0.42), kit.Mannequin, model, false, Enum.MeshType.Sphere, Vector3.new(0.94, 1.16, 0.94), bodyMat)
	weldVisual(leftUpperArm, "ShoulderCapL", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, 0.54, 0), kit.Joint, Enum.PartType.Ball, nil, nil, bodyMat)
	weldVisual(leftUpperArm, "ElbowCapL", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, -0.56, 0), kit.Joint, Enum.PartType.Ball, nil, nil, bodyMat)

	local leftLowerArm = makeBodyPart("LeftLowerArm", Vector3.new(0.38, 1.20, 0.38), kit.Mannequin, model, false, Enum.MeshType.Sphere, Vector3.new(0.88, 1.16, 0.88), bodyMat)
	weldVisual(leftLowerArm, "WristCapL", Vector3.new(0.32, 0.32, 0.32), CFrame.new(0, -0.54, 0), kit.Joint, Enum.PartType.Ball, nil, nil, bodyMat)

	local rightUpperArm = makeBodyPart("RightUpperArm", Vector3.new(0.42, 1.24, 0.42), kit.Mannequin, model, false, Enum.MeshType.Sphere, Vector3.new(0.94, 1.16, 0.94), bodyMat)
	weldVisual(rightUpperArm, "ShoulderCapR", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, 0.54, 0), kit.Joint, Enum.PartType.Ball, nil, nil, bodyMat)
	weldVisual(rightUpperArm, "ElbowCapR", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, -0.56, 0), kit.Joint, Enum.PartType.Ball, nil, nil, bodyMat)

	local rightLowerArm = makeBodyPart("RightLowerArm", Vector3.new(0.38, 1.20, 0.38), kit.Mannequin, model, false, Enum.MeshType.Sphere, Vector3.new(0.88, 1.16, 0.88), bodyMat)
	weldVisual(rightLowerArm, "WristCapR", Vector3.new(0.32, 0.32, 0.32), CFrame.new(0, -0.54, 0), kit.Joint, Enum.PartType.Ball, nil, nil, bodyMat)

	if isGoalkeeper then
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.49, 1.18, 0.49), CFrame.new(0, 0.04, 0), kit.Jersey, nil, Enum.MeshType.Head, Vector3.new(1.0, 1.0, 1.0), jerseyMat)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.49, 1.18, 0.49), CFrame.new(0, 0.04, 0), kit.Jersey, nil, Enum.MeshType.Head, Vector3.new(1.0, 1.0, 1.0), jerseyMat)
		weldVisual(leftLowerArm, "LongSleeveL", Vector3.new(0.44, 0.88, 0.44), CFrame.new(0, 0.14, 0), kit.Jersey, nil, Enum.MeshType.Head, Vector3.new(1.0, 1.0, 1.0), jerseyMat)
		weldVisual(rightLowerArm, "LongSleeveR", Vector3.new(0.44, 0.88, 0.44), CFrame.new(0, 0.14, 0), kit.Jersey, nil, Enum.MeshType.Head, Vector3.new(1.0, 1.0, 1.0), jerseyMat)
	else
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.50, 0.62, 0.50), CFrame.new(0, 0.28, 0), kit.Jersey, nil, Enum.MeshType.Head, Vector3.new(1.0, 1.0, 1.0), jerseyMat)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.50, 0.62, 0.50), CFrame.new(0, 0.28, 0), kit.Jersey, nil, Enum.MeshType.Head, Vector3.new(1.0, 1.0, 1.0), jerseyMat)
	end

	local handSize = if kit.Gloves then Vector3.new(0.44, 0.56, 0.46) else Vector3.new(0.30, 0.54, 0.42)
	local handCol = kit.Gloves or kit.Mannequin
	local handMat = if kit.Gloves then Enum.Material.Leather else bodyMat
	weldVisual(leftLowerArm, "LeftHand", handSize, CFrame.new(0, -0.76, -0.03), handCol, nil, Enum.MeshType.Sphere, Vector3.new(0.86, 1.18, 1.04), handMat)
	weldVisual(rightLowerArm, "RightHand", handSize, CFrame.new(0, -0.76, -0.03), handCol, nil, Enum.MeshType.Sphere, Vector3.new(0.86, 1.18, 1.04), handMat)

	-- Articulated white mannequin legs with spherical hip/knee/ankle caps & contoured feet
	local leftUpperLeg = makeBodyPart("LeftUpperLeg", Vector3.new(0.56, 1.62, 0.58), kit.Mannequin, model, false, Enum.MeshType.Sphere, Vector3.new(0.96, 1.16, 1.02), bodyMat)
	weldVisual(leftUpperLeg, "HipCapL", Vector3.new(0.56, 0.56, 0.56), CFrame.new(0, 0.68, 0), kit.Joint, Enum.PartType.Ball, nil, nil, bodyMat)
	weldVisual(leftUpperLeg, "KneeCapL", Vector3.new(0.48, 0.48, 0.48), CFrame.new(0, -0.74, 0), kit.Joint, Enum.PartType.Ball, nil, nil, bodyMat)

	local leftLowerLeg = makeBodyPart("LeftLowerLeg", Vector3.new(0.46, 1.56, 0.48), kit.Mannequin, model, false, Enum.MeshType.Sphere, Vector3.new(0.90, 1.16, 0.96), bodyMat)
	weldVisual(leftLowerLeg, "AnkleCapL", Vector3.new(0.38, 0.38, 0.38), CFrame.new(0, -0.70, 0), kit.Joint, Enum.PartType.Ball, nil, nil, bodyMat)
	weldVisual(leftLowerLeg, "LeftFoot", Vector3.new(0.48, 0.34, 1.06), CFrame.new(0, -0.82, -0.24), kit.Boots, nil, Enum.MeshType.Sphere, Vector3.new(0.96, 0.88, 1.24), bodyMat)

	local rightUpperLeg = makeBodyPart("RightUpperLeg", Vector3.new(0.56, 1.62, 0.58), kit.Mannequin, model, false, Enum.MeshType.Sphere, Vector3.new(0.96, 1.16, 1.02), bodyMat)
	weldVisual(rightUpperLeg, "HipCapR", Vector3.new(0.56, 0.56, 0.56), CFrame.new(0, 0.68, 0), kit.Joint, Enum.PartType.Ball, nil, nil, bodyMat)
	weldVisual(rightUpperLeg, "KneeCapR", Vector3.new(0.48, 0.48, 0.48), CFrame.new(0, -0.74, 0), kit.Joint, Enum.PartType.Ball, nil, nil, bodyMat)

	local rightLowerLeg = makeBodyPart("RightLowerLeg", Vector3.new(0.46, 1.56, 0.48), kit.Mannequin, model, false, Enum.MeshType.Sphere, Vector3.new(0.90, 1.16, 0.96), bodyMat)
	weldVisual(rightLowerLeg, "AnkleCapR", Vector3.new(0.38, 0.38, 0.38), CFrame.new(0, -0.70, 0), kit.Joint, Enum.PartType.Ball, nil, nil, bodyMat)
	weldVisual(rightLowerLeg, "RightFoot", Vector3.new(0.48, 0.34, 1.06), CFrame.new(0, -0.82, -0.24), kit.Boots, nil, Enum.MeshType.Sphere, Vector3.new(0.96, 0.88, 1.24), bodyMat)

	-- Active Motor6Ds for normal animation + matching BallSocketConstraints for ragdoll
	createMotor("RootJoint", root, lowerTorso, CFrame.new(0, -0.22, 0), CFrame.new(0, 0, 0))
	local mWaist = createMotor("Waist", lowerTorso, upperTorso, CFrame.new(0, 0.34, 0), CFrame.new(0, -0.70, 0))
	local mNeck = createMotor("Neck", upperTorso, head, CFrame.new(0, 0.84, 0), CFrame.new(0, -0.54, 0))

	local mLShoulder = createMotor("LeftShoulder", upperTorso, leftUpperArm, CFrame.new(-0.88, 0.54, 0), CFrame.new(0, 0.54, 0))
	local mLElbow = createMotor("LeftElbow", leftUpperArm, leftLowerArm, CFrame.new(0, -0.56, 0), CFrame.new(0, 0.52, 0))
	local mRShoulder = createMotor("RightShoulder", upperTorso, rightUpperArm, CFrame.new(0.88, 0.54, 0), CFrame.new(0, 0.54, 0))
	local mRElbow = createMotor("RightElbow", rightUpperArm, rightLowerArm, CFrame.new(0, -0.56, 0), CFrame.new(0, 0.52, 0))

	local mLHip = createMotor("LeftHip", lowerTorso, leftUpperLeg, CFrame.new(-0.38, -0.22, 0), CFrame.new(0, 0.68, 0))
	local mLKnee = createMotor("LeftKnee", leftUpperLeg, leftLowerLeg, CFrame.new(0, -0.74, 0), CFrame.new(0, 0.68, 0))
	local mRHip = createMotor("RightHip", lowerTorso, rightUpperLeg, CFrame.new(0.38, -0.22, 0), CFrame.new(0, 0.68, 0))
	local mRKnee = createMotor("RightKnee", rightUpperLeg, rightLowerLeg, CFrame.new(0, -0.74, 0), CFrame.new(0, 0.68, 0))

	createRagdollJoint("Waist", mWaist.Part0 :: BasePart, mWaist.Part1 :: BasePart, mWaist.C0, mWaist.C1, 35, 25)
	createRagdollJoint("Neck", mNeck.Part0 :: BasePart, mNeck.Part1 :: BasePart, mNeck.C0, mNeck.C1, 45, 35)
	createRagdollJoint("LeftShoulder", mLShoulder.Part0 :: BasePart, mLShoulder.Part1 :: BasePart, mLShoulder.C0, mLShoulder.C1, 85, 55)
	createRagdollJoint("LeftElbow", mLElbow.Part0 :: BasePart, mLElbow.Part1 :: BasePart, mLElbow.C0, mLElbow.C1, 75, 20)
	createRagdollJoint("RightShoulder", mRShoulder.Part0 :: BasePart, mRShoulder.Part1 :: BasePart, mRShoulder.C0, mRShoulder.C1, 85, 55)
	createRagdollJoint("RightElbow", mRElbow.Part0 :: BasePart, mRElbow.Part1 :: BasePart, mRElbow.C0, mRElbow.C1, 75, 20)
	createRagdollJoint("LeftHip", mLHip.Part0 :: BasePart, mLHip.Part1 :: BasePart, mLHip.C0, mLHip.C1, 75, 35)
	createRagdollJoint("LeftKnee", mLKnee.Part0 :: BasePart, mLKnee.Part1 :: BasePart, mLKnee.C0, mLKnee.C1, 85, 15)
	createRagdollJoint("RightHip", mRHip.Part0 :: BasePart, mRHip.Part1 :: BasePart, mRHip.C0, mRHip.C1, 75, 35)
	createRagdollJoint("RightKnee", mRKnee.Part0 :: BasePart, mRKnee.Part1 :: BasePart, mRKnee.C0, mRKnee.C1, 85, 15)

	-- Extra NoCollision pairs prevent self-intersection jitter during ragdoll physics
	createNoCollision(root, lowerTorso)
	createNoCollision(root, upperTorso)
	createNoCollision(root, leftUpperLeg)
	createNoCollision(root, rightUpperLeg)
	createNoCollision(leftUpperLeg, rightUpperLeg)
	createNoCollision(upperTorso, leftUpperLeg)
	createNoCollision(upperTorso, rightUpperLeg)

	local humanoid = Instance.new("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 2.65
	humanoid.WalkSpeed = 26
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
	model:SetAttribute("IsRagdolled", false)
	model:SetAttribute("ChargeAlpha", 0)
	model:SetAttribute("CurveBias", 0)
	model:SetAttribute("MoveSpeed", 0)

	return model
end

return CharacterBuilder
