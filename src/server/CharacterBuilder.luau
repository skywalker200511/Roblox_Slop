--!strict
-- Builds a coherent, lean ~6.8-stud athletic footballer rig with securely
-- seated shoulder, hip, elbow, knee, and neck joints plus paired
-- BallSocketConstraints so individual limbs and head can ragdoll physically
-- while keeping motor joints active during normal locomotion & action poses.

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

local KITS: { [string]: KitColors } = {
	Player = {
		Jersey = Color3.fromRGB(34, 98, 214),
		JerseyAccent = Color3.fromRGB(244, 247, 252),
		Shorts = Color3.fromRGB(24, 34, 58),
		Socks = Color3.fromRGB(244, 247, 252),
		Skin = Color3.fromRGB(224, 178, 142),
		Hair = Color3.fromRGB(44, 34, 28),
		Boots = Color3.fromRGB(232, 102, 34),
		Gloves = nil,
		NumberText = "10",
	},
	Goalkeeper = {
		Jersey = Color3.fromRGB(204, 216, 46),
		JerseyAccent = Color3.fromRGB(26, 32, 42),
		Shorts = Color3.fromRGB(26, 32, 42),
		Socks = Color3.fromRGB(204, 216, 46),
		Skin = Color3.fromRGB(204, 158, 122),
		Hair = Color3.fromRGB(32, 26, 22),
		Boots = Color3.fromRGB(36, 178, 216),
		Gloves = Color3.fromRGB(244, 246, 250),
		NumberText = "1",
	},
	Opponent = {
		Jersey = Color3.fromRGB(206, 46, 54),
		JerseyAccent = Color3.fromRGB(246, 248, 252),
		Shorts = Color3.fromRGB(242, 244, 248),
		Socks = Color3.fromRGB(206, 46, 54),
		Skin = Color3.fromRGB(214, 168, 134),
		Hair = Color3.fromRGB(36, 28, 24),
		Boots = Color3.fromRGB(28, 32, 40),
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
	socket.Enabled = false -- Turned on dynamically during ragdoll states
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

	local model = Instance.new("Model")
	model.Name = name

	local root = makeBodyPart("HumanoidRootPart", Vector3.new(1.65, 1.95, 0.95), Color3.fromRGB(255, 255, 255), model, true)
	root.Transparency = 1
	root.CFrame = spawnCF
	root.CustomPhysicalProperties = PhysicalProperties.new(1.0, 0.3, 0.0, 1.0, 1.0)
	attachMovementVFX(root)

	local lowerTorso = makeBodyPart("LowerTorso", Vector3.new(1.48, 0.78, 0.84), kit.Shorts, model, false, nil, nil, Enum.Material.Fabric)
	local upperTorso = makeBodyPart("UpperTorso", Vector3.new(1.64, 1.48, 0.88), kit.Jersey, model, false, nil, nil, Enum.Material.Fabric)
	local head = makeBodyPart("Head", Vector3.new(1.10, 1.20, 1.12), kit.Skin, model, false, Enum.MeshType.Sphere)

	local leftUpperArm = makeBodyPart("LeftUpperArm", Vector3.new(0.44, 1.28, 0.44), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local leftLowerArm = makeBodyPart("LeftLowerArm", Vector3.new(0.39, 1.22, 0.39), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local rightUpperArm = makeBodyPart("RightUpperArm", Vector3.new(0.44, 1.28, 0.44), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local rightLowerArm = makeBodyPart("RightLowerArm", Vector3.new(0.39, 1.22, 0.39), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))

	local leftUpperLeg = makeBodyPart("LeftUpperLeg", Vector3.new(0.55, 1.64, 0.55), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local leftLowerLeg = makeBodyPart("LeftLowerLeg", Vector3.new(0.46, 1.58, 0.46), kit.Socks, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1), Enum.Material.Fabric)
	local rightUpperLeg = makeBodyPart("RightUpperLeg", Vector3.new(0.55, 1.64, 0.55), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local rightLowerLeg = makeBodyPart("RightLowerLeg", Vector3.new(0.46, 1.58, 0.46), kit.Socks, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1), Enum.Material.Fabric)

	weldVisual(upperTorso, "NeckColumn", Vector3.new(0.48, 0.42, 0.48), CFrame.new(0, 0.80, 0), kit.Skin, nil, Enum.MeshType.Head)
	weldVisual(upperTorso, "Collar", Vector3.new(0.74, 0.18, 0.74), CFrame.new(0, 0.74, 0), kit.JerseyAccent, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	weldVisual(lowerTorso, "WaistBridge", Vector3.new(1.52, 0.36, 0.86), CFrame.new(0, 0.36, 0), kit.Jersey, nil, nil, Enum.Material.Fabric)

	weldVisual(upperTorso, "ShoulderSocketL", Vector3.new(0.54, 0.54, 0.54), CFrame.new(-0.82, 0.52, 0), kit.Jersey, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(upperTorso, "ShoulderSocketR", Vector3.new(0.54, 0.54, 0.54), CFrame.new(0.82, 0.52, 0), kit.Jersey, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(leftUpperArm, "ShoulderCapL", Vector3.new(0.52, 0.52, 0.52), CFrame.new(0, 0.54, 0), kit.Jersey, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(rightUpperArm, "ShoulderCapR", Vector3.new(0.52, 0.52, 0.52), CFrame.new(0, 0.54, 0), kit.Jersey, Enum.PartType.Ball, nil, Enum.Material.Fabric)

	weldVisual(lowerTorso, "HipSocketL", Vector3.new(0.62, 0.62, 0.62), CFrame.new(-0.38, -0.22, 0), kit.Shorts, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(lowerTorso, "HipSocketR", Vector3.new(0.62, 0.62, 0.62), CFrame.new(0.38, -0.22, 0), kit.Shorts, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(leftUpperLeg, "HipCapL", Vector3.new(0.60, 0.60, 0.60), CFrame.new(0, 0.68, 0), kit.Shorts, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(rightUpperLeg, "HipCapR", Vector3.new(0.60, 0.60, 0.60), CFrame.new(0, 0.68, 0), kit.Shorts, Enum.PartType.Ball, nil, Enum.Material.Fabric)

	weldVisual(leftUpperArm, "ElbowCapL", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, -0.56, 0), if isGoalkeeper then kit.Jersey else kit.Skin, Enum.PartType.Ball)
	weldVisual(rightUpperArm, "ElbowCapR", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, -0.56, 0), if isGoalkeeper then kit.Jersey else kit.Skin, Enum.PartType.Ball)
	weldVisual(leftUpperLeg, "KneeCapL", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, -0.74, 0), kit.Skin, Enum.PartType.Ball)
	weldVisual(rightUpperLeg, "KneeCapR", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, -0.74, 0), kit.Skin, Enum.PartType.Ball)

	weldVisual(upperTorso, "JerseyStripeFront", Vector3.new(0.34, 1.44, 0.08), CFrame.new(0, 0, -0.43), kit.JerseyAccent, nil, nil, Enum.Material.Fabric)
	local numPlate = weldVisual(upperTorso, "NumberPlate", Vector3.new(0.95, 0.95, 0.04), CFrame.new(0, 0.06, 0.45), kit.Jersey)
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

	if isGoalkeeper then
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.48, 1.24, 0.48), CFrame.new(0, 0, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.48, 1.24, 0.48), CFrame.new(0, 0, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(leftLowerArm, "LongSleeveL", Vector3.new(0.43, 0.90, 0.43), CFrame.new(0, 0.14, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(rightLowerArm, "LongSleeveR", Vector3.new(0.43, 0.90, 0.43), CFrame.new(0, 0.14, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	else
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.49, 0.62, 0.49), CFrame.new(0, 0.30, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.49, 0.62, 0.49), CFrame.new(0, 0.30, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	end

	local handSize = if kit.Gloves then Vector3.new(0.48, 0.50, 0.50) else Vector3.new(0.35, 0.37, 0.37)
	local handColor = kit.Gloves or kit.Skin
	local handMat = if kit.Gloves then Enum.Material.Leather else Enum.Material.SmoothPlastic
	weldVisual(leftLowerArm, "LeftHand", handSize, CFrame.new(0, -0.62, 0), handColor, Enum.PartType.Ball, nil, handMat)
	weldVisual(rightLowerArm, "RightHand", handSize, CFrame.new(0, -0.62, 0), handColor, Enum.PartType.Ball, nil, handMat)

	weldVisual(leftUpperLeg, "ShortLegL", Vector3.new(0.62, 0.94, 0.62), CFrame.new(0, 0.34, 0), kit.Shorts, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	weldVisual(rightUpperLeg, "ShortLegR", Vector3.new(0.62, 0.94, 0.62), CFrame.new(0, 0.34, 0), kit.Shorts, nil, Enum.MeshType.Head, Enum.Material.Fabric)

	weldVisual(leftLowerLeg, "SockTrimL", Vector3.new(0.49, 0.18, 0.49), CFrame.new(0, 0.62, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	weldVisual(rightLowerLeg, "SockTrimR", Vector3.new(0.49, 0.18, 0.49), CFrame.new(0, 0.62, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	weldVisual(leftLowerLeg, "LeftBoot", Vector3.new(0.48, 0.36, 0.92), CFrame.new(0, -0.68, -0.18), kit.Boots, nil, Enum.MeshType.Sphere, Enum.Material.Leather)
	weldVisual(rightLowerLeg, "RightBoot", Vector3.new(0.48, 0.36, 0.92), CFrame.new(0, -0.68, -0.18), kit.Boots, nil, Enum.MeshType.Sphere, Enum.Material.Leather)

	weldVisual(head, "HairCap", Vector3.new(1.18, 0.70, 1.20), CFrame.new(0, 0.34, 0.07), kit.Hair, nil, Enum.MeshType.Sphere)
	weldVisual(head, "HairTuft", Vector3.new(0.64, 0.34, 0.70), CFrame.new(0, 0.58, -0.24), kit.Hair, nil, Enum.MeshType.Sphere)
	weldVisual(head, "LeftEye", Vector3.new(0.15, 0.19, 0.11), CFrame.new(-0.23, 0.06, -0.52), Color3.fromRGB(22, 26, 34), Enum.PartType.Ball)
	weldVisual(head, "RightEye", Vector3.new(0.15, 0.19, 0.11), CFrame.new(0.23, 0.06, -0.52), Color3.fromRGB(22, 26, 34), Enum.PartType.Ball)

	-- Active Motor6Ds for normal animation + matching BallSocketConstraints for ragdoll
	createMotor("RootJoint", root, lowerTorso, CFrame.new(0, -0.22, 0), CFrame.new(0, 0, 0))
	local mWaist = createMotor("Waist", lowerTorso, upperTorso, CFrame.new(0, 0.34, 0), CFrame.new(0, -0.70, 0))
	local mNeck = createMotor("Neck", upperTorso, head, CFrame.new(0, 0.78, 0), CFrame.new(0, -0.54, 0))

	local mLShoulder = createMotor("LeftShoulder", upperTorso, leftUpperArm, CFrame.new(-0.88, 0.52, 0), CFrame.new(0, 0.54, 0))
	local mLElbow = createMotor("LeftElbow", leftUpperArm, leftLowerArm, CFrame.new(0, -0.56, 0), CFrame.new(0, 0.52, 0))
	local mRShoulder = createMotor("RightShoulder", upperTorso, rightUpperArm, CFrame.new(0.88, 0.52, 0), CFrame.new(0, 0.54, 0))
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
