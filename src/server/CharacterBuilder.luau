--!strict
-- Builds the white articulated artist-mannequin footballer rig (~6.8 studs tall)
-- with sculpted head, chest/abdomen torso, pelvis, tapered upper/lower arms,
-- tapered upper/lower legs, sculpted feet, spherical joint caps, paired Motor6D
-- joints for locomotion/action animations, and BallSocketConstraints for
-- full-body ragdoll physics.

local PhysicsService = game:GetService("PhysicsService")

local CharacterBuilder = {}

export type KitColors = {
	Primary: Color3,
	Accent: Color3,
	Joint: Color3,
	Foot: Color3,
	Material: Enum.Material,
}

local KITS: { [string]: KitColors } = {
	Player = {
		Primary = Color3.fromRGB(246, 248, 252),
		Accent = Color3.fromRGB(224, 229, 236),
		Joint = Color3.fromRGB(214, 220, 228),
		Foot = Color3.fromRGB(242, 245, 249),
		Material = Enum.Material.SmoothPlastic,
	},
	Goalkeeper = {
		Primary = Color3.fromRGB(238, 244, 210),
		Accent = Color3.fromRGB(210, 218, 178),
		Joint = Color3.fromRGB(196, 204, 168),
		Foot = Color3.fromRGB(232, 238, 208),
		Material = Enum.Material.SmoothPlastic,
	},
	Opponent = {
		Primary = Color3.fromRGB(248, 236, 236),
		Accent = Color3.fromRGB(228, 208, 208),
		Joint = Color3.fromRGB(214, 194, 194),
		Foot = Color3.fromRGB(244, 232, 232),
		Material = Enum.Material.SmoothPlastic,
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
	socket.Restitution = 0.08
	socket.Enabled = false
	socket.Parent = part0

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
	local mat = kit.Material

	local model = Instance.new("Model")
	model.Name = name

	local root = makeBodyPart("HumanoidRootPart", Vector3.new(1.56, 1.95, 0.90), kit.Primary, model, true, nil, nil, mat)
	root.Transparency = 1
	root.CFrame = spawnCF
	root.CustomPhysicalProperties = PhysicalProperties.new(1.0, 0.3, 0.0, 1.0, 1.0)
	attachMovementVFX(root)

	-- Sculpted mannequin pelvis & chest/torso (~6.8-stud total rig height)
	local lowerTorso = makeBodyPart("LowerTorso", Vector3.new(1.40, 0.76, 0.84), kit.Primary, model, false, nil, nil, mat)
	weldVisual(lowerTorso, "PelvisSculpt", Vector3.new(1.36, 0.72, 0.82), CFrame.new(0, 0, 0), kit.Primary, nil, Enum.MeshType.Sphere, Vector3.new(1.04, 0.96, 1.02), mat)
	weldVisual(lowerTorso, "WaistPinch", Vector3.new(1.02, 0.34, 0.66), CFrame.new(0, 0.36, 0), kit.Accent, nil, Enum.MeshType.Sphere, Vector3.new(1.0, 1.0, 1.0), mat)

	local upperTorso = makeBodyPart("UpperTorso", Vector3.new(1.62, 1.48, 0.88), kit.Primary, model, false, nil, nil, mat)
	weldVisual(upperTorso, "ChestSculpt", Vector3.new(1.58, 1.26, 0.88), CFrame.new(0, 0.14, -0.02), kit.Primary, nil, Enum.MeshType.Sphere, Vector3.new(1.04, 1.05, 1.02), mat)
	weldVisual(upperTorso, "RibTaper", Vector3.new(1.18, 0.68, 0.70), CFrame.new(0, -0.44, 0), kit.Accent, nil, Enum.MeshType.Sphere, Vector3.new(1.0, 1.0, 1.0), mat)
	weldVisual(upperTorso, "CollarNeckStem", Vector3.new(0.42, 0.36, 0.42), CFrame.new(0, 0.82, 0), kit.Joint, Enum.PartType.Cylinder, nil, nil, mat)

	-- Smooth elongated mannequin head with subtle brow/chin sculpting
	local head = makeBodyPart("Head", Vector3.new(0.96, 1.34, 1.08), kit.Primary, model, false, Enum.MeshType.Sphere, Vector3.new(0.92, 1.18, 1.04), mat)
	weldVisual(head, "BrowRidge", Vector3.new(0.84, 0.24, 0.92), CFrame.new(0, 0.12, -0.08), kit.Primary, nil, Enum.MeshType.Sphere, Vector3.new(1.0, 0.85, 1.04), mat)
	weldVisual(head, "ChinContour", Vector3.new(0.68, 0.34, 0.78), CFrame.new(0, -0.34, -0.06), kit.Accent, nil, Enum.MeshType.Sphere, Vector3.new(0.94, 0.95, 1.0), mat)

	-- Articulated arms with spherical shoulder & elbow joint caps and tapered mannequin hands
	local leftUpperArm = makeBodyPart("LeftUpperArm", Vector3.new(0.42, 1.24, 0.42), kit.Primary, model, false, Enum.MeshType.Sphere, Vector3.new(0.94, 1.18, 0.94), mat)
	weldVisual(leftUpperArm, "ShoulderCapL", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, 0.54, 0), kit.Joint, Enum.PartType.Ball, nil, nil, mat)
	weldVisual(leftUpperArm, "ElbowCapL", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, -0.56, 0), kit.Joint, Enum.PartType.Ball, nil, nil, mat)

	local leftLowerArm = makeBodyPart("LeftLowerArm", Vector3.new(0.38, 1.20, 0.38), kit.Primary, model, false, Enum.MeshType.Sphere, Vector3.new(0.88, 1.18, 0.88), mat)
	weldVisual(leftLowerArm, "WristCapL", Vector3.new(0.32, 0.32, 0.32), CFrame.new(0, -0.54, 0), kit.Joint, Enum.PartType.Ball, nil, nil, mat)
	weldVisual(leftLowerArm, "LeftHand", Vector3.new(0.30, 0.54, 0.42), CFrame.new(0, -0.76, -0.03), kit.Foot, nil, Enum.MeshType.Sphere, Vector3.new(0.82, 1.22, 1.05), mat)

	local rightUpperArm = makeBodyPart("RightUpperArm", Vector3.new(0.42, 1.24, 0.42), kit.Primary, model, false, Enum.MeshType.Sphere, Vector3.new(0.94, 1.18, 0.94), mat)
	weldVisual(rightUpperArm, "ShoulderCapR", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, 0.54, 0), kit.Joint, Enum.PartType.Ball, nil, nil, mat)
	weldVisual(rightUpperArm, "ElbowCapR", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, -0.56, 0), kit.Joint, Enum.PartType.Ball, nil, nil, mat)

	local rightLowerArm = makeBodyPart("RightLowerArm", Vector3.new(0.38, 1.20, 0.38), kit.Primary, model, false, Enum.MeshType.Sphere, Vector3.new(0.88, 1.18, 0.88), mat)
	weldVisual(rightLowerArm, "WristCapR", Vector3.new(0.32, 0.32, 0.32), CFrame.new(0, -0.54, 0), kit.Joint, Enum.PartType.Ball, nil, nil, mat)
	weldVisual(rightLowerArm, "RightHand", Vector3.new(0.30, 0.54, 0.42), CFrame.new(0, -0.76, -0.03), kit.Foot, nil, Enum.MeshType.Sphere, Vector3.new(0.82, 1.22, 1.05), mat)

	-- Articulated legs with spherical hip & knee joints and contoured mannequin feet
	local leftUpperLeg = makeBodyPart("LeftUpperLeg", Vector3.new(0.56, 1.62, 0.58), kit.Primary, model, false, Enum.MeshType.Sphere, Vector3.new(0.96, 1.16, 1.02), mat)
	weldVisual(leftUpperLeg, "HipCapL", Vector3.new(0.56, 0.56, 0.56), CFrame.new(0, 0.68, 0), kit.Joint, Enum.PartType.Ball, nil, nil, mat)
	weldVisual(leftUpperLeg, "KneeCapL", Vector3.new(0.48, 0.48, 0.48), CFrame.new(0, -0.74, 0), kit.Joint, Enum.PartType.Ball, nil, nil, mat)

	local leftLowerLeg = makeBodyPart("LeftLowerLeg", Vector3.new(0.46, 1.56, 0.48), kit.Primary, model, false, Enum.MeshType.Sphere, Vector3.new(0.90, 1.16, 0.96), mat)
	weldVisual(leftLowerLeg, "AnkleCapL", Vector3.new(0.38, 0.38, 0.38), CFrame.new(0, -0.70, 0), kit.Joint, Enum.PartType.Ball, nil, nil, mat)
	weldVisual(leftLowerLeg, "LeftFoot", Vector3.new(0.48, 0.34, 1.06), CFrame.new(0, -0.82, -0.24), kit.Foot, nil, Enum.MeshType.Sphere, Vector3.new(0.96, 0.88, 1.24), mat)

	local rightUpperLeg = makeBodyPart("RightUpperLeg", Vector3.new(0.56, 1.62, 0.58), kit.Primary, model, false, Enum.MeshType.Sphere, Vector3.new(0.96, 1.16, 1.02), mat)
	weldVisual(rightUpperLeg, "HipCapR", Vector3.new(0.56, 0.56, 0.56), CFrame.new(0, 0.68, 0), kit.Joint, Enum.PartType.Ball, nil, nil, mat)
	weldVisual(rightUpperLeg, "KneeCapR", Vector3.new(0.48, 0.48, 0.48), CFrame.new(0, -0.74, 0), kit.Joint, Enum.PartType.Ball, nil, nil, mat)

	local rightLowerLeg = makeBodyPart("RightLowerLeg", Vector3.new(0.46, 1.56, 0.48), kit.Primary, model, false, Enum.MeshType.Sphere, Vector3.new(0.90, 1.16, 0.96), mat)
	weldVisual(rightLowerLeg, "AnkleCapR", Vector3.new(0.38, 0.38, 0.38), CFrame.new(0, -0.70, 0), kit.Joint, Enum.PartType.Ball, nil, nil, mat)
	weldVisual(rightLowerLeg, "RightFoot", Vector3.new(0.48, 0.34, 1.06), CFrame.new(0, -0.82, -0.24), kit.Foot, nil, Enum.MeshType.Sphere, Vector3.new(0.96, 0.88, 1.24), mat)

	-- Active Motor6Ds for normal animation + matching BallSocketConstraints for ragdoll
	createMotor("RootJoint", root, lowerTorso, CFrame.new(0, -0.22, 0), CFrame.new(0, 0, 0))
	local mWaist = createMotor("Waist", lowerTorso, upperTorso, CFrame.new(0, 0.34, 0), CFrame.new(0, -0.70, 0))
	local mNeck = createMotor("Neck", upperTorso, head, CFrame.new(0, 0.82, 0), CFrame.new(0, -0.58, 0))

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
	model:SetAttribute("ChargeAlpha", 0)
	model:SetAttribute("CurveBias", 0)
	model:SetAttribute("MoveSpeed", 0)

	return model
end

return CharacterBuilder
