--!strict
-- Builds a lean, athletic ~6.1-stud custom footballer rig with clean Motor6D
-- joints so every football action animates smoothly and readably.
-- Used for both the Player (cobalt #10 kit) and the Goalkeeper (neon-yellow kit + gloves).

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
	Jersey = Color3.fromRGB(28, 96, 224),
	JerseyAccent = Color3.fromRGB(242, 246, 255),
	Shorts = Color3.fromRGB(18, 28, 52),
	Socks = Color3.fromRGB(242, 246, 255),
	Skin = Color3.fromRGB(218, 174, 138),
	Hair = Color3.fromRGB(34, 28, 24),
	Boots = Color3.fromRGB(245, 118, 28),
	Gloves = nil,
	NumberText = "10",
}

local GK_KIT: KitColors = {
	Jersey = Color3.fromRGB(218, 232, 34),
	JerseyAccent = Color3.fromRGB(20, 24, 30),
	Shorts = Color3.fromRGB(20, 24, 30),
	Socks = Color3.fromRGB(218, 232, 34),
	Skin = Color3.fromRGB(194, 148, 112),
	Hair = Color3.fromRGB(26, 22, 20),
	Boots = Color3.fromRGB(36, 196, 240),
	Gloves = Color3.fromRGB(248, 250, 252),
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
		-- Ball physics interactions with characters are handled cleanly in BallController / GoalkeeperController
		-- so box-shaped HumanoidRootParts never cause glitchy ball bounces.
		PhysicsService:CollisionGroupSetCollidable("Ball", "Character", false)
	end)
end

local function makeBodyPart(name: string, size: Vector3, color: Color3, parent: Instance, canCollide: boolean?): Part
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
	p.Parent = parent
	return p
end

local function weldVisual(part0: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, shape: Enum.PartType?): Part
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

function CharacterBuilder.createRig(name: string, isGoalkeeper: boolean, spawnCF: CFrame): Model
	ensureCollisionGroups()
	local kit = if isGoalkeeper then GK_KIT else PLAYER_KIT

	local model = Instance.new("Model")
	model.Name = name

	-- Root Part (sits around pelvis/hip level Y = 3.25 when standing on Y = 0)
	local root = makeBodyPart("HumanoidRootPart", Vector3.new(1.5, 1.8, 0.9), Color3.fromRGB(255, 255, 255), model, true)
	root.Transparency = 1
	root.CFrame = spawnCF
	root.CustomPhysicalProperties = PhysicalProperties.new(1.0, 0.3, 0.0, 1.0, 1.0)

	-- Pelvis / Shorts (LowerTorso)
	local lowerTorso = makeBodyPart("LowerTorso", Vector3.new(1.36, 0.66, 0.78), kit.Shorts, model)
	-- Athletic Chest / Jersey (UpperTorso)
	local upperTorso = makeBodyPart("UpperTorso", Vector3.new(1.54, 1.38, 0.84), kit.Jersey, model)
	-- Head
	local head = makeBodyPart("Head", Vector3.new(0.98, 1.08, 1.00), kit.Skin, model)

	-- Lean athletic arms
	local leftUpperArm = makeBodyPart("LeftUpperArm", Vector3.new(0.38, 1.18, 0.40), kit.Skin, model)
	local leftLowerArm = makeBodyPart("LeftLowerArm", Vector3.new(0.34, 1.12, 0.35), kit.Skin, model)
	local rightUpperArm = makeBodyPart("RightUpperArm", Vector3.new(0.38, 1.18, 0.40), kit.Skin, model)
	local rightLowerArm = makeBodyPart("RightLowerArm", Vector3.new(0.34, 1.12, 0.35), kit.Skin, model)

	-- Longer athletic legs (lean footballer silhouette)
	local leftUpperLeg = makeBodyPart("LeftUpperLeg", Vector3.new(0.48, 1.50, 0.50), kit.Skin, model)
	local leftLowerLeg = makeBodyPart("LeftLowerLeg", Vector3.new(0.41, 1.46, 0.43), kit.Socks, model)
	local rightUpperLeg = makeBodyPart("RightUpperLeg", Vector3.new(0.48, 1.50, 0.50), kit.Skin, model)
	local rightLowerLeg = makeBodyPart("RightLowerLeg", Vector3.new(0.41, 1.46, 0.43), kit.Socks, model)

	-- Visual details: jersey stripes, sleeves, shorts thighs, hair, eyes, cleats, GK gloves
	-- Jersey vertical front accent stripe & collar
	weldVisual(upperTorso, "JerseyStripeFront", Vector3.new(0.32, 1.36, 0.06), CFrame.new(0, 0, -0.41), kit.JerseyAccent)
	weldVisual(upperTorso, "Collar", Vector3.new(0.68, 0.16, 0.66), CFrame.new(0, 0.72, 0), kit.JerseyAccent)

	-- Jersey number on back (+Z face)
	local backGui = Instance.new("SurfaceGui")
	backGui.Name = "JerseyNumber"
	backGui.Face = Enum.NormalId.Back
	backGui.CanvasSize = Vector2.new(120, 120)
	backGui.Parent = upperTorso
	local numLabel = Instance.new("TextLabel")
	numLabel.Size = UDim2.fromScale(1, 1)
	numLabel.BackgroundTransparency = 1
	numLabel.Font = Enum.Font.GothamBlack
	numLabel.Text = kit.NumberText
	numLabel.TextColor3 = kit.JerseyAccent
	numLabel.TextScaled = true
	numLabel.Parent = backGui

	-- Sleeves on upper arms (long sleeves for GK, short athletic sleeves for outfield player)
	if isGoalkeeper then
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.42, 1.18, 0.44), CFrame.new(0, 0, 0), kit.Jersey)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.42, 1.18, 0.44), CFrame.new(0, 0, 0), kit.Jersey)
		weldVisual(leftLowerArm, "LongSleeveL", Vector3.new(0.38, 0.82, 0.39), CFrame.new(0, 0.14, 0), kit.Jersey)
		weldVisual(rightLowerArm, "LongSleeveR", Vector3.new(0.38, 0.82, 0.39), CFrame.new(0, 0.14, 0), kit.Jersey)
	else
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.42, 0.56, 0.44), CFrame.new(0, 0.30, 0), kit.Jersey)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.42, 0.56, 0.44), CFrame.new(0, 0.30, 0), kit.Jersey)
	end

	-- Hands or padded goalkeeper gloves
	local handSize = if kit.Gloves then Vector3.new(0.42, 0.44, 0.46) else Vector3.new(0.30, 0.32, 0.32)
	local handColor = kit.Gloves or kit.Skin
	weldVisual(leftLowerArm, "LeftHand", handSize, CFrame.new(0, -0.60, 0), handColor)
	weldVisual(rightLowerArm, "RightHand", handSize, CFrame.new(0, -0.60, 0), handColor)

	-- Shorts legs covering upper half of thighs
	weldVisual(leftUpperLeg, "ShortLegL", Vector3.new(0.54, 0.82, 0.56), CFrame.new(0, 0.34, 0), kit.Shorts)
	weldVisual(rightUpperLeg, "ShortLegR", Vector3.new(0.54, 0.82, 0.56), CFrame.new(0, 0.34, 0), kit.Shorts)

	-- Sock trim band & cleats/boots (forward toe points along -Z)
	weldVisual(leftLowerLeg, "SockTrimL", Vector3.new(0.43, 0.16, 0.45), CFrame.new(0, 0.58, 0), kit.Jersey)
	weldVisual(rightLowerLeg, "SockTrimR", Vector3.new(0.43, 0.16, 0.45), CFrame.new(0, 0.58, 0), kit.Jersey)
	weldVisual(leftLowerLeg, "LeftBoot", Vector3.new(0.44, 0.32, 0.82), CFrame.new(0, -0.62, -0.16), kit.Boots)
	weldVisual(rightLowerLeg, "RightBoot", Vector3.new(0.44, 0.32, 0.82), CFrame.new(0, -0.62, -0.16), kit.Boots)

	-- Hair & simple crisp eyes so character facing is immediately obvious
	weldVisual(head, "HairTop", Vector3.new(1.04, 0.34, 1.06), CFrame.new(0, 0.48, 0.03), kit.Hair)
	weldVisual(head, "HairBack", Vector3.new(1.02, 0.62, 0.24), CFrame.new(0, 0.16, 0.44), kit.Hair)
	weldVisual(head, "LeftEye", Vector3.new(0.14, 0.16, 0.08), CFrame.new(-0.22, 0.08, -0.49), Color3.fromRGB(20, 24, 30))
	weldVisual(head, "RightEye", Vector3.new(0.14, 0.16, 0.08), CFrame.new(0.22, 0.08, -0.49), Color3.fromRGB(20, 24, 30))

	-- Articulated Motor6D skeleton
	createMotor("RootJoint", root, lowerTorso, CFrame.new(0, -0.20, 0), CFrame.new(0, 0, 0))
	createMotor("Waist", lowerTorso, upperTorso, CFrame.new(0, 0.30, 0), CFrame.new(0, -0.68, 0))
	createMotor("Neck", upperTorso, head, CFrame.new(0, 0.72, 0), CFrame.new(0, -0.56, 0))

	createMotor("LeftShoulder", upperTorso, leftUpperArm, CFrame.new(-0.96, 0.50, 0), CFrame.new(0, 0.52, 0))
	createMotor("LeftElbow", leftUpperArm, leftLowerArm, CFrame.new(0, -0.54, 0), CFrame.new(0, 0.52, 0))
	createMotor("RightShoulder", upperTorso, rightUpperArm, CFrame.new(0.96, 0.50, 0), CFrame.new(0, 0.52, 0))
	createMotor("RightElbow", rightUpperArm, rightLowerArm, CFrame.new(0, -0.54, 0), CFrame.new(0, 0.52, 0))

	createMotor("LeftHip", lowerTorso, leftUpperLeg, CFrame.new(-0.38, -0.10, 0), CFrame.new(0, 0.72, 0))
	createMotor("LeftKnee", leftUpperLeg, leftLowerLeg, CFrame.new(0, -0.74, 0), CFrame.new(0, 0.70, 0))
	createMotor("RightHip", lowerTorso, rightUpperLeg, CFrame.new(0.38, -0.10, 0), CFrame.new(0, 0.72, 0))
	createMotor("RightKnee", rightUpperLeg, rightLowerLeg, CFrame.new(0, -0.74, 0), CFrame.new(0, 0.70, 0))

	-- Humanoid configured for responsive arcade football (no ragdoll/death break)
	local humanoid = Instance.new("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 2.35 -- Places boot soles cleanly flush on Y = 0
	humanoid.WalkSpeed = 20
	humanoid.JumpPower = 44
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
