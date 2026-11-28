--!strict
-- Builds a coherent, lean ~9.1-stud athletic footballer rig (1.42x scale) with
-- securely seated shoulder, hip, elbow, knee, and neck joints and clean SmoothPlastic kits.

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
	meshScale: Vector3?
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

local function attachMovementVFX(root: BasePart)
	local footAttachment = Instance.new("Attachment")
	footAttachment.Name = "FootVFXAttachment"
	footAttachment.Position = Vector3.new(0, -4.45, 0)
	footAttachment.Parent = root

	local grassFlecks = Instance.new("ParticleEmitter")
	grassFlecks.Name = "GrassFlecks"
	grassFlecks.Enabled = false
	grassFlecks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(88, 166, 76)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(64, 134, 58)),
	})
	grassFlecks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.30),
		NumberSequenceKeypoint.new(1, 0.08),
	})
	grassFlecks.Lifetime = NumberRange.new(0.32, 0.58)
	grassFlecks.Speed = NumberRange.new(8, 18)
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
		NumberSequenceKeypoint.new(0, 0.50),
		NumberSequenceKeypoint.new(1, 1.55),
	})
	dustPuff.Lifetime = NumberRange.new(0.28, 0.52)
	dustPuff.Speed = NumberRange.new(5, 12)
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

	local root = makeBodyPart("HumanoidRootPart", Vector3.new(2.35, 2.76, 1.35), Color3.fromRGB(255, 255, 255), model, true)
	root.Transparency = 1
	root.CFrame = spawnCF
	root.CustomPhysicalProperties = PhysicalProperties.new(1.0, 0.3, 0.0, 1.0, 1.0)
	attachMovementVFX(root)

	local lowerTorso = makeBodyPart("LowerTorso", Vector3.new(2.10, 1.10, 1.20), kit.Shorts, model)
	local upperTorso = makeBodyPart("UpperTorso", Vector3.new(2.34, 2.10, 1.26), kit.Jersey, model)
	local head = makeBodyPart("Head", Vector3.new(1.56, 1.70, 1.58), kit.Skin, model, false, Enum.MeshType.Sphere)

	local leftUpperArm = makeBodyPart("LeftUpperArm", Vector3.new(0.62, 1.82, 0.62), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local leftLowerArm = makeBodyPart("LeftLowerArm", Vector3.new(0.56, 1.74, 0.56), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local rightUpperArm = makeBodyPart("RightUpperArm", Vector3.new(0.62, 1.82, 0.62), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local rightLowerArm = makeBodyPart("RightLowerArm", Vector3.new(0.56, 1.74, 0.56), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))

	local leftUpperLeg = makeBodyPart("LeftUpperLeg", Vector3.new(0.78, 2.34, 0.78), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local leftLowerLeg = makeBodyPart("LeftLowerLeg", Vector3.new(0.66, 2.24, 0.66), kit.Socks, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local rightUpperLeg = makeBodyPart("RightUpperLeg", Vector3.new(0.78, 2.34, 0.78), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local rightLowerLeg = makeBodyPart("RightLowerLeg", Vector3.new(0.66, 2.24, 0.66), kit.Socks, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))

	weldVisual(upperTorso, "NeckColumn", Vector3.new(0.68, 0.60, 0.68), CFrame.new(0, 1.14, 0), kit.Skin, nil, Enum.MeshType.Head)
	weldVisual(upperTorso, "Collar", Vector3.new(1.06, 0.26, 1.06), CFrame.new(0, 1.05, 0), kit.JerseyAccent, nil, Enum.MeshType.Head)
	weldVisual(lowerTorso, "WaistBridge", Vector3.new(2.16, 0.52, 1.22), CFrame.new(0, 0.50, 0), kit.Jersey)

	weldVisual(upperTorso, "ShoulderSocketL", Vector3.new(0.76, 0.76, 0.76), CFrame.new(-1.16, 0.74, 0), kit.Jersey, Enum.PartType.Ball)
	weldVisual(upperTorso, "ShoulderSocketR", Vector3.new(0.76, 0.76, 0.76), CFrame.new(1.16, 0.74, 0), kit.Jersey, Enum.PartType.Ball)
	weldVisual(leftUpperArm, "ShoulderCapL", Vector3.new(0.74, 0.74, 0.74), CFrame.new(0, 0.76, 0), kit.Jersey, Enum.PartType.Ball)
	weldVisual(rightUpperArm, "ShoulderCapR", Vector3.new(0.74, 0.74, 0.74), CFrame.new(0, 0.76, 0), kit.Jersey, Enum.PartType.Ball)

	weldVisual(lowerTorso, "HipSocketL", Vector3.new(0.88, 0.88, 0.88), CFrame.new(-0.54, -0.31, 0), kit.Shorts, Enum.PartType.Ball)
	weldVisual(lowerTorso, "HipSocketR", Vector3.new(0.88, 0.88, 0.88), CFrame.new(0.54, -0.31, 0), kit.Shorts, Enum.PartType.Ball)
	weldVisual(leftUpperLeg, "HipCapL", Vector3.new(0.86, 0.86, 0.86), CFrame.new(0, 0.96, 0), kit.Shorts, Enum.PartType.Ball)
	weldVisual(rightUpperLeg, "HipCapR", Vector3.new(0.86, 0.86, 0.86), CFrame.new(0, 0.96, 0), kit.Shorts, Enum.PartType.Ball)

	weldVisual(leftUpperArm, "ElbowCapL", Vector3.new(0.60, 0.60, 0.60), CFrame.new(0, -0.80, 0), if isGoalkeeper then kit.Jersey else kit.Skin, Enum.PartType.Ball)
	weldVisual(rightUpperArm, "ElbowCapR", Vector3.new(0.60, 0.60, 0.60), CFrame.new(0, -0.80, 0), if isGoalkeeper then kit.Jersey else kit.Skin, Enum.PartType.Ball)
	weldVisual(leftUpperLeg, "KneeCapL", Vector3.new(0.72, 0.72, 0.72), CFrame.new(0, -1.05, 0), kit.Skin, Enum.PartType.Ball)
	weldVisual(rightUpperLeg, "KneeCapR", Vector3.new(0.72, 0.72, 0.72), CFrame.new(0, -1.05, 0), kit.Skin, Enum.PartType.Ball)

	weldVisual(upperTorso, "JerseyStripeFront", Vector3.new(0.48, 2.04, 0.12), CFrame.new(0, 0, -0.61), kit.JerseyAccent)
	local numPlate = weldVisual(upperTorso, "NumberPlate", Vector3.new(1.35, 1.35, 0.05), CFrame.new(0, 0.08, 0.64), kit.Jersey)
	numPlate.Transparency = 1
	local backGui = Instance.new("SurfaceGui")
	backGui.Name = "JerseyNumber"
	backGui.Face = Enum.NormalId.Back
	backGui.CanvasSize = Vector2.new(256, 256)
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
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.68, 1.76, 0.68), CFrame.new(0, 0, 0), kit.Jersey, nil, Enum.MeshType.Head)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.68, 1.76, 0.68), CFrame.new(0, 0, 0), kit.Jersey, nil, Enum.MeshType.Head)
		weldVisual(leftLowerArm, "LongSleeveL", Vector3.new(0.61, 1.28, 0.61), CFrame.new(0, 0.20, 0), kit.Jersey, nil, Enum.MeshType.Head)
		weldVisual(rightLowerArm, "LongSleeveR", Vector3.new(0.61, 1.28, 0.61), CFrame.new(0, 0.20, 0), kit.Jersey, nil, Enum.MeshType.Head)
	else
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.70, 0.88, 0.70), CFrame.new(0, 0.42, 0), kit.Jersey, nil, Enum.MeshType.Head)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.70, 0.88, 0.70), CFrame.new(0, 0.42, 0), kit.Jersey, nil, Enum.MeshType.Head)
	end

	local handSize = if kit.Gloves then Vector3.new(0.70, 0.72, 0.72) else Vector3.new(0.50, 0.52, 0.52)
	local handColor = kit.Gloves or kit.Skin
	weldVisual(leftLowerArm, "LeftHand", handSize, CFrame.new(0, -0.88, 0), handColor, Enum.PartType.Ball)
	weldVisual(rightLowerArm, "RightHand", handSize, CFrame.new(0, -0.88, 0), handColor, Enum.PartType.Ball)

	weldVisual(leftUpperLeg, "ShortLegL", Vector3.new(0.88, 1.34, 0.88), CFrame.new(0, 0.48, 0), kit.Shorts, nil, Enum.MeshType.Head)
	weldVisual(rightUpperLeg, "ShortLegR", Vector3.new(0.88, 1.34, 0.88), CFrame.new(0, 0.48, 0), kit.Shorts, nil, Enum.MeshType.Head)

	weldVisual(leftLowerLeg, "SockTrimL", Vector3.new(0.70, 0.26, 0.70), CFrame.new(0, 0.88, 0), kit.Jersey, nil, Enum.MeshType.Head)
	weldVisual(rightLowerLeg, "SockTrimR", Vector3.new(0.70, 0.26, 0.70), CFrame.new(0, 0.88, 0), kit.Jersey, nil, Enum.MeshType.Head)
	weldVisual(leftLowerLeg, "LeftBoot", Vector3.new(0.68, 0.50, 1.30), CFrame.new(0, -0.96, -0.26), kit.Boots, nil, Enum.MeshType.Sphere)
	weldVisual(rightLowerLeg, "RightBoot", Vector3.new(0.68, 0.50, 1.30), CFrame.new(0, -0.96, -0.26), kit.Boots, nil, Enum.MeshType.Sphere)

	weldVisual(head, "HairCap", Vector3.new(1.68, 1.00, 1.70), CFrame.new(0, 0.48, 0.10), kit.Hair, nil, Enum.MeshType.Sphere)
	weldVisual(head, "HairTuft", Vector3.new(0.92, 0.48, 1.00), CFrame.new(0, 0.82, -0.34), kit.Hair, nil, Enum.MeshType.Sphere)
	weldVisual(head, "LeftEye", Vector3.new(0.22, 0.27, 0.16), CFrame.new(-0.33, 0.08, -0.74), Color3.fromRGB(22, 26, 34), Enum.PartType.Ball)
	weldVisual(head, "RightEye", Vector3.new(0.22, 0.27, 0.16), CFrame.new(0.33, 0.08, -0.74), Color3.fromRGB(22, 26, 34), Enum.PartType.Ball)

	createMotor("RootJoint", root, lowerTorso, CFrame.new(0, -0.31, 0), CFrame.new(0, 0, 0))
	createMotor("Waist", lowerTorso, upperTorso, CFrame.new(0, 0.48, 0), CFrame.new(0, -0.99, 0))
	createMotor("Neck", upperTorso, head, CFrame.new(0, 1.10, 0), CFrame.new(0, -0.76, 0))

	createMotor("LeftShoulder", upperTorso, leftUpperArm, CFrame.new(-1.24, 0.74, 0), CFrame.new(0, 0.76, 0))
	createMotor("LeftElbow", leftUpperArm, leftLowerArm, CFrame.new(0, -0.80, 0), CFrame.new(0, 0.74, 0))
	createMotor("RightShoulder", upperTorso, rightUpperArm, CFrame.new(1.24, 0.74, 0), CFrame.new(0, 0.76, 0))
	createMotor("RightElbow", rightUpperArm, rightLowerArm, CFrame.new(0, -0.80, 0), CFrame.new(0, 0.74, 0))

	createMotor("LeftHip", lowerTorso, leftUpperLeg, CFrame.new(-0.54, -0.31, 0), CFrame.new(0, 0.96, 0))
	createMotor("LeftKnee", leftUpperLeg, leftLowerLeg, CFrame.new(0, -1.05, 0), CFrame.new(0, 0.96, 0))
	createMotor("RightHip", lowerTorso, rightUpperLeg, CFrame.new(0.54, -0.31, 0), CFrame.new(0, 0.96, 0))
	createMotor("RightKnee", rightUpperLeg, rightLowerLeg, CFrame.new(0, -1.05, 0), CFrame.new(0, 0.96, 0))

	local humanoid = Instance.new("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 3.45
	humanoid.WalkSpeed = 29
	humanoid.JumpPower = 54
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
