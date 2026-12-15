--!strict
-- Active-Ragdoll Physics Rig & Loose-Limb Muscle Driver (Shared):
-- Replaces rigid Motor6D limb welds on player characters with physical
-- BallSocketConstraints + two-attachment AlignOrientation muscle motors across
-- all 14 articulated joints (Waist, Neck, Shoulders, Elbows, Wrists, Hips,
-- Knees, Ankles), keeping RootJoint as the pelvis link to HumanoidRootPart.
-- - Aligns every BallSocketConstraint attachment axis along the bone (-Y) so
--   knees, hips, ankles, elbows, and shoulders swing freely without jamming.
-- - Pre-installs gravity-balanced BipedalDriveForce & BipedalUprightAlign on
--   HumanoidRootPart so the character never sinks into the floor on spawn.
-- - Auto-rebinds ProceduralAnimator joints/RestC0 if limbs stream in after
--   CharacterAdded so leg stepping & arm swing NEVER stall at ZERO_CF.
-- - Provides `setNetworkOwner` and `ensureNetworkOwner` across all 15 physical
--   assemblies so the server never steals limb simulation back from the client.

local Workspace = game:GetService("Workspace")

local ActiveRagdollRig = {}

export type JointMuscleSpec = {
	Responsiveness: number,
	MaxTorque: number,
	UpperAngle: number,
	TwistAngle: number,
	FrictionTorque: number,
	Density: number,
	Group: string, -- "Core" | "Arm" | "Leg"
}

local MUSCLE_SPECS: { [string]: JointMuscleSpec } = {
	Waist = {
		Responsiveness = 18,
		MaxTorque = 2400,
		UpperAngle = 62,
		TwistAngle = 48,
		FrictionTorque = 2.2,
		Density = 0.24,
		Group = "Core",
	},
	Neck = {
		Responsiveness = 16,
		MaxTorque = 450,
		UpperAngle = 58,
		TwistAngle = 52,
		FrictionTorque = 0.9,
		Density = 0.22,
		Group = "Core",
	},
	LeftShoulder = {
		Responsiveness = 14,
		MaxTorque = 380,
		UpperAngle = 175,
		TwistAngle = 78,
		FrictionTorque = 0.75,
		Density = 0.20,
		Group = "Arm",
	},
	RightShoulder = {
		Responsiveness = 14,
		MaxTorque = 380,
		UpperAngle = 175,
		TwistAngle = 78,
		FrictionTorque = 0.75,
		Density = 0.20,
		Group = "Arm",
	},
	LeftElbow = {
		Responsiveness = 16,
		MaxTorque = 240,
		UpperAngle = 145,
		TwistAngle = 35,
		FrictionTorque = 0.55,
		Density = 0.18,
		Group = "Arm",
	},
	RightElbow = {
		Responsiveness = 16,
		MaxTorque = 240,
		UpperAngle = 145,
		TwistAngle = 35,
		FrictionTorque = 0.55,
		Density = 0.18,
		Group = "Arm",
	},
	LeftWrist = {
		Responsiveness = 24,
		MaxTorque = 80,
		UpperAngle = 55,
		TwistAngle = 32,
		FrictionTorque = 0.3,
		Density = 0.26,
		Group = "Arm",
	},
	RightWrist = {
		Responsiveness = 24,
		MaxTorque = 80,
		UpperAngle = 55,
		TwistAngle = 32,
		FrictionTorque = 0.3,
		Density = 0.26,
		Group = "Arm",
	},
	LeftHip = {
		Responsiveness = 36,
		MaxTorque = 3000,
		UpperAngle = 135,
		TwistAngle = 55,
		FrictionTorque = 1.6,
		Density = 0.22,
		Group = "Leg",
	},
	RightHip = {
		Responsiveness = 36,
		MaxTorque = 3000,
		UpperAngle = 135,
		TwistAngle = 55,
		FrictionTorque = 1.6,
		Density = 0.22,
		Group = "Leg",
	},
	LeftKnee = {
		Responsiveness = 38,
		MaxTorque = 2100,
		UpperAngle = 142,
		TwistAngle = 28,
		FrictionTorque = 1.0,
		Density = 0.20,
		Group = "Leg",
	},
	RightKnee = {
		Responsiveness = 38,
		MaxTorque = 2100,
		UpperAngle = 142,
		TwistAngle = 28,
		FrictionTorque = 1.0,
		Density = 0.20,
		Group = "Leg",
	},
	LeftAnkle = {
		Responsiveness = 38,
		MaxTorque = 580,
		UpperAngle = 72,
		TwistAngle = 34,
		FrictionTorque = 0.5,
		Density = 0.28,
		Group = "Leg",
	},
	RightAnkle = {
		Responsiveness = 38,
		MaxTorque = 580,
		UpperAngle = 72,
		TwistAngle = 34,
		FrictionTorque = 0.5,
		Density = 0.28,
		Group = "Leg",
	},
}

-- Strict topological parent -> child order (CRITICAL for snapLimbsToRoot!)
local JOINT_LIST = {
	"Waist",
	"Neck",
	"LeftShoulder",
	"LeftElbow",
	"LeftWrist",
	"RightShoulder",
	"RightElbow",
	"RightWrist",
	"LeftHip",
	"LeftKnee",
	"LeftAnkle",
	"RightHip",
	"RightKnee",
	"RightAnkle",
}

local ACTIVE_LIMB_NAMES: { [string]: boolean } = {
	UpperTorso = true,
	Head = true,
	LeftUpperArm = true,
	LeftLowerArm = true,
	LeftHand = true,
	RightUpperArm = true,
	RightLowerArm = true,
	RightHand = true,
	LeftUpperLeg = true,
	LeftLowerLeg = true,
	LeftFoot = true,
	RightUpperLeg = true,
	RightLowerLeg = true,
	RightFoot = true,
}

local ALL_SKELETON_PARTS: { [string]: boolean } = {
	HumanoidRootPart = true,
	LowerTorso = true,
	UpperTorso = true,
	Head = true,
	LeftUpperArm = true,
	LeftLowerArm = true,
	LeftHand = true,
	RightUpperArm = true,
	RightLowerArm = true,
	RightHand = true,
	LeftUpperLeg = true,
	LeftLowerLeg = true,
	LeftFoot = true,
	RightUpperLeg = true,
	RightLowerLeg = true,
	RightFoot = true,
}

local EXTRA_NOCOLLIDE_PAIRS = {
	{ "UpperTorso", "LeftLowerArm" },
	{ "UpperTorso", "RightLowerArm" },
	{ "LowerTorso", "LeftUpperArm" },
	{ "LowerTorso", "RightUpperArm" },
	{ "LowerTorso", "LeftLowerArm" },
	{ "LowerTorso", "RightLowerArm" },
	{ "LeftLowerLeg", "RightLowerLeg" },
	{ "LeftFoot", "RightFoot" },
	{ "HumanoidRootPart", "LeftLowerLeg" },
	{ "HumanoidRootPart", "RightLowerLeg" },
	{ "HumanoidRootPart", "LeftUpperArm" },
	{ "HumanoidRootPart", "RightUpperArm" },
}

local BIPEDAL_SUPPRESSED_STATES = {
	Enum.HumanoidStateType.GettingUp,
	Enum.HumanoidStateType.Running,
	Enum.HumanoidStateType.RunningNoPhysics,
	Enum.HumanoidStateType.Jumping,
	Enum.HumanoidStateType.Climbing,
	Enum.HumanoidStateType.Freefall,
	Enum.HumanoidStateType.Landed,
}

local BONE_AXIS_ROT = CFrame.Angles(0, 0, math.rad(-90))
local ZERO_CF = CFrame.new()
local RECOVER_RAMP_DURATION = 0.55

local ROOT_ACTIVE_PHYS = PhysicalProperties.new(2.80, 0.12, 0.02, 0.8, 0.8)

type RigMuscleEntry = {
	Name: string,
	Spec: JointMuscleSpec,
	TargetAtt: Attachment,
	Muscle: AlignOrientation,
	Socket: BallSocketConstraint?,
	RestC0: CFrame,
}

type RigCache = {
	Entries: { RigMuscleEntry },
}

local clientRigCaches: { [Model]: RigCache } = {}

local function findPartByName(rig: Model, name: string): BasePart?
	local direct = rig:FindFirstChild(name)
	if direct and direct:IsA("BasePart") then
		return direct
	end
	local desc = rig:FindFirstChild(name, true)
	if desc and desc:IsA("BasePart") then
		return desc
	end
	return nil
end

local function makeLimbPhys(density: number): PhysicalProperties
	return PhysicalProperties.new(density, 0.35, 0.04, 0.85, 0.85)
end

local function transformCosmeticChildren(parentInst: Instance, delta: CFrame)
	for _, child in parentInst:GetChildren() do
		if child:IsA("BasePart") then
			if not ALL_SKELETON_PARTS[child.Name] then
				child.CFrame = delta * child.CFrame
				child.AssemblyLinearVelocity = Vector3.zero
				child.AssemblyAngularVelocity = Vector3.zero
				transformCosmeticChildren(child, delta)
			end
		elseif child:IsA("Model") or child:IsA("Folder") then
			transformCosmeticChildren(child, delta)
		end
	end
end

local function moveLimbWithCosmetics(limb: BasePart, targetCF: CFrame)
	local oldCF = limb.CFrame
	local delta = targetCF * oldCF:Inverse()
	limb.CFrame = targetCF
	limb.AssemblyLinearVelocity = Vector3.zero
	limb.AssemblyAngularVelocity = Vector3.zero
	transformCosmeticChildren(limb, delta)
end

function ActiveRagdollRig.snapLimbsToRoot(rig: Model?)
	if not rig then
		return
	end

	local motors: { [string]: Motor6D } = {}
	for _, desc in rig:GetDescendants() do
		if desc:IsA("Motor6D") then
			motors[desc.Name] = desc
		end
	end

	local rootJoint = motors["RootJoint"]
	if rootJoint and rootJoint.Part0 and rootJoint.Part1 then
		local restRootC0 = CFrame.new(0, -0.22, 0)
		rootJoint.C0 = restRootC0
		local targetLowerCF = rootJoint.Part0.CFrame * restRootC0 * rootJoint.C1:Inverse()
		moveLimbWithCosmetics(rootJoint.Part1, targetLowerCF)
	end

	for _, name in JOINT_LIST do
		local m = motors[name]
		if m and m.Part0 and m.Part1 then
			local targetCF = m.Part0.CFrame * m.C0 * m.C1:Inverse()
			moveLimbWithCosmetics(m.Part1, targetCF)
		end
	end
end

function ActiveRagdollRig.setNetworkOwner(rig: Model?, owner: Player?)
	if not rig or not rig.Parent then
		return
	end
	local seen: { [BasePart]: boolean } = {}
	for _, desc in rig:GetDescendants() do
		if desc:IsA("BasePart") and not desc.Anchored then
			local arp = desc.AssemblyRootPart or desc
			if not seen[arp] then
				seen[arp] = true
				pcall(function()
					arp:SetNetworkOwner(owner)
				end)
			end
		end
	end
end

-- Lightweight periodic check: re-asserts ownership ONLY on assemblies whose owner drifted away
function ActiveRagdollRig.ensureNetworkOwner(rig: Model?, owner: Player?)
	if not rig or not rig.Parent then
		return
	end
	local seen: { [BasePart]: boolean } = {}
	for _, desc in rig:GetDescendants() do
		if desc:IsA("BasePart") and not desc.Anchored then
			local arp = desc.AssemblyRootPart or desc
			if not seen[arp] then
				seen[arp] = true
				local ok, curOwner = pcall(function()
					return arp:GetNetworkOwner()
				end)
				if ok and curOwner ~= owner then
					pcall(function()
						arp:SetNetworkOwner(owner)
					end)
				end
			end
		end
	end
end

function ActiveRagdollRig.configureHumanoidForBipedal(rig: Model?)
	if not rig or not rig.Parent then
		return
	end
	local hum = rig:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	hum.AutoRotate = false
	hum.PlatformStand = true
	for _, st in BIPEDAL_SUPPRESSED_STATES do
		pcall(function()
			hum:SetStateEnabled(st, false)
		end)
	end
	pcall(function()
		hum:SetStateEnabled(Enum.HumanoidStateType.Physics, true)
		if hum:GetState() ~= Enum.HumanoidStateType.Physics then
			hum:ChangeState(Enum.HumanoidStateType.Physics)
		end
	end)
end

function ActiveRagdollRig.computeTotalBodyMass(rig: Model?): number
	if not rig then
		return 10
	end
	local seenRoots: { [BasePart]: boolean } = {}
	local total = 0
	for _, desc in rig:GetDescendants() do
		if desc:IsA("BasePart") and not desc.Massless then
			local arp = desc.AssemblyRootPart or desc
			if arp and not seenRoots[arp] then
				seenRoots[arp] = true
				local m = arp.AssemblyMass
				if m <= 0 then
					m = desc:GetMass()
				end
				total += m
			end
		end
	end
	return math.max(total, 1.0)
end

function ActiveRagdollRig.ensureRootActuators(rig: Model?, targetLookDir: Vector3?): (Attachment?, VectorForce?, AlignOrientation?)
	if not rig then
		return nil, nil, nil
	end
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil, nil, nil
	end

	local att = root:FindFirstChild("BipedalRootAtt") :: Attachment?
	if not att or not att:IsA("Attachment") then
		att = Instance.new("Attachment")
		att.Name = "BipedalRootAtt"
		att.Position = Vector3.zero
		att.Parent = root
	end

	local totalMass = ActiveRagdollRig.computeTotalBodyMass(rig)

	local vf = root:FindFirstChild("BipedalDriveForce") :: VectorForce?
	if not vf or not vf:IsA("VectorForce") then
		vf = Instance.new("VectorForce")
		vf.Name = "BipedalDriveForce"
		vf.Attachment0 = att
		vf.RelativeTo = Enum.ActuatorRelativeTo.World
		vf.ApplyAtCenterOfMass = true
		vf.Force = Vector3.new(0, totalMass * Workspace.Gravity, 0)
		vf.Enabled = true
		vf.Parent = root
	else
		vf.Attachment0 = att
	end

	local look = targetLookDir or root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, -1)
	else
		flatLook = flatLook.Unit
	end

	local ao = root:FindFirstChild("BipedalUprightAlign") :: AlignOrientation?
	if not ao or not ao:IsA("AlignOrientation") then
		ao = Instance.new("AlignOrientation")
		ao.Name = "BipedalUprightAlign"
		ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
		ao.Attachment0 = att
		ao.RigidityEnabled = false
		ao.MaxAngularVelocity = 24
		ao.Responsiveness = 18
		ao.MaxTorque = totalMass * 380
		ao.CFrame = CFrame.lookAt(Vector3.zero, flatLook)
		ao.Enabled = true
		ao.Parent = root
	else
		ao.Attachment0 = att
	end

	return att, vf, ao
end

function ActiveRagdollRig.stabilizeRootAtCFrame(rig: Model?, cf: CFrame)
	if not rig then
		return
	end
	local _, vf, ao = ActiveRagdollRig.ensureRootActuators(rig, cf.LookVector)
	local totalMass = ActiveRagdollRig.computeTotalBodyMass(rig)
	if vf then
		vf.Force = Vector3.new(0, totalMass * Workspace.Gravity, 0)
		vf.Enabled = true
	end
	if ao then
		local look = cf.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude < 0.01 then
			flatLook = Vector3.new(0, 0, -1)
		else
			flatLook = flatLook.Unit
		end
		ao.CFrame = CFrame.lookAt(Vector3.zero, flatLook)
		ao.MaxTorque = totalMass * 380
		ao.Enabled = true
	end
end

function ActiveRagdollRig.applyVelocityKick(rig: Model?, targetVel: Vector3, limbBlend: number?)
	if not rig or not rig.Parent then
		return
	end
	local blend = math.clamp(limbBlend or 0.72, 0, 1)
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity = targetVel
	end
	for _, desc in rig:GetDescendants() do
		if desc:IsA("BasePart") and ACTIVE_LIMB_NAMES[desc.Name] then
			desc.AssemblyLinearVelocity = desc.AssemblyLinearVelocity:Lerp(targetVel, blend)
		end
	end
end

function ActiveRagdollRig.setup(rig: Model)
	if not rig or rig:GetAttribute("ActiveRagdollEnabled") == true then
		return
	end

	ActiveRagdollRig.snapLimbsToRoot(rig)

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CustomPhysicalProperties = ROOT_ACTIVE_PHYS
	end

	local lowerTorso = rig:FindFirstChild("LowerTorso") :: BasePart?
	if lowerTorso then
		lowerTorso.Massless = true
		lowerTorso.CanCollide = false
	end

	local motors: { [string]: Motor6D } = {}
	local sockets: { [string]: BallSocketConstraint } = {}
	for _, desc in rig:GetDescendants() do
		if desc:IsA("Motor6D") and MUSCLE_SPECS[desc.Name] then
			motors[desc.Name] = desc
		elseif desc:IsA("BallSocketConstraint") and desc.Name:match("^Ragdoll_") then
			local jName = desc.Name:sub(9)
			sockets[jName] = desc
		end
	end

	for _, pair in EXTRA_NOCOLLIDE_PAIRS do
		local p0 = findPartByName(rig, pair[1])
		local p1 = findPartByName(rig, pair[2])
		if p0 and p1 then
			local nc = Instance.new("NoCollisionConstraint")
			nc.Name = "ActiveNoCollide_" .. pair[1] .. "_" .. pair[2]
			nc.Part0 = p0
			nc.Part1 = p1
			nc.Parent = p0
		end
	end

	for _, name in JOINT_LIST do
		local motor = motors[name]
		local spec = MUSCLE_SPECS[name]
		if not motor or not spec then
			continue
		end

		local part0 = motor.Part0
		local part1 = motor.Part1
		if not part0 or not part1 then
			continue
		end

		local restC0 = motor.C0
		local restC1 = motor.C1

		local socket = sockets[name]
		if socket then
			if socket.Attachment0 then
				socket.Attachment0.CFrame = restC0 * BONE_AXIS_ROT
			end
			if socket.Attachment1 then
				socket.Attachment1.CFrame = restC1 * BONE_AXIS_ROT
			end
			socket.LimitsEnabled = true
			socket.UpperAngle = spec.UpperAngle
			socket.TwistLimitsEnabled = true
			socket.TwistLowerAngle = -spec.TwistAngle
			socket.TwistUpperAngle = spec.TwistAngle
			socket.MaxFrictionTorque = spec.FrictionTorque
			socket.Restitution = 0.02
			socket.Enabled = true
		end

		local targetAtt = Instance.new("Attachment")
		targetAtt.Name = "MuscleTarget_" .. name
		targetAtt.CFrame = restC0
		targetAtt.Parent = part0

		local driverAtt = Instance.new("Attachment")
		driverAtt.Name = "MuscleDriver_" .. name
		driverAtt.CFrame = restC1
		driverAtt.Parent = part1

		local muscle = Instance.new("AlignOrientation")
		muscle.Name = "ActiveMuscle_" .. name
		muscle.Mode = Enum.OrientationAlignmentMode.TwoAttachment
		muscle.Attachment0 = driverAtt
		muscle.Attachment1 = targetAtt
		muscle.RigidityEnabled = false
		muscle.ReactionTorqueEnabled = false
		muscle.MaxAngularVelocity = 52
		muscle.Responsiveness = spec.Responsiveness
		muscle.MaxTorque = spec.MaxTorque
		muscle.Enabled = true
		muscle.Parent = part1

		part1.Massless = false
		part1.CanCollide = false
		part1.CustomPhysicalProperties = makeLimbPhys(spec.Density)

		motor.Enabled = false
	end

	ActiveRagdollRig.configureHumanoidForBipedal(rig)
	if root then
		ActiveRagdollRig.stabilizeRootAtCFrame(rig, root.CFrame)
	end
	rig:SetAttribute("ActiveRagdollEnabled", true)
	rig:SetAttribute("RagdollRecoverStart", 0)
end

function ActiveRagdollRig.applyActiveLimbPhysics(rig: Model)
	if not rig or not rig.Parent then
		return
	end
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CustomPhysicalProperties = ROOT_ACTIVE_PHYS
	end
	local lowerTorso = rig:FindFirstChild("LowerTorso") :: BasePart?
	if lowerTorso then
		lowerTorso.Massless = true
		lowerTorso.CanCollide = false
	end

	for _, desc in rig:GetDescendants() do
		if desc:IsA("AlignOrientation") and desc.Name:match("^ActiveMuscle_") then
			local jName = desc.Name:sub(14)
			local spec = MUSCLE_SPECS[jName]
			if spec then
				desc.Enabled = true
				desc.MaxTorque = spec.MaxTorque * 0.22
				desc.Responsiveness = math.max(10, spec.Responsiveness * 0.60)
				local part1 = desc.Parent
				if part1 and part1:IsA("BasePart") then
					part1.Massless = false
					part1.CanCollide = false
					part1.CustomPhysicalProperties = makeLimbPhys(spec.Density)
				end
			end
		elseif desc:IsA("BallSocketConstraint") and desc.Name:match("^Ragdoll_") then
			local jName = desc.Name:sub(9)
			local spec = MUSCLE_SPECS[jName]
			desc.Enabled = true
			if spec then
				desc.MaxFrictionTorque = spec.FrictionTorque
			end
		elseif desc:IsA("Motor6D") and desc.Name ~= "RootJoint" and MUSCLE_SPECS[desc.Name] then
			desc.Enabled = false
		end
	end

	ActiveRagdollRig.configureHumanoidForBipedal(rig)
end

function ActiveRagdollRig.dropMusclesForRagdoll(rig: Model)
	if not rig or not rig.Parent then
		return
	end
	for _, desc in rig:GetDescendants() do
		if desc:IsA("AlignOrientation") and desc.Name:match("^ActiveMuscle_") then
			desc.Enabled = false
		elseif desc:IsA("BallSocketConstraint") and desc.Name:match("^Ragdoll_") then
			desc.Enabled = true
			desc.MaxFrictionTorque = 0.15
		elseif desc:IsA("Motor6D") and desc.Name ~= "RootJoint" and MUSCLE_SPECS[desc.Name] then
			desc.Enabled = false
		end
	end
end

function ActiveRagdollRig.resetVelocities(rig: Model?)
	if not rig or not rig.Parent then
		return
	end
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	for _, desc in rig:GetDescendants() do
		if desc:IsA("BasePart") and (ACTIVE_LIMB_NAMES[desc.Name] or desc.Name == "LowerTorso") then
			desc.AssemblyLinearVelocity = Vector3.zero
			desc.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

-- Ensures ALL 14 articulated joints + RootJoint exist in ProceduralAnimator.Joints/RestC0
-- even if limbs streamed in after CharacterAdded, then replaces the 14 limb Motor6Ds with
-- lightweight proxies so ProceduralAnimator always writes CurrentPose every frame!
function ActiveRagdollRig.attachToAnimator(rig: Model, animator: any)
	if not rig or not animator or not animator.Joints or not animator.RestC0 then
		return
	end
	if rig:GetAttribute("ActiveRagdollEnabled") ~= true then
		return
	end

	-- Re-scan rig descendants if RootJoint or any of the 14 limb joints is missing
	local needsScan = (animator.Joints["RootJoint"] == nil)
	if not needsScan then
		for _, name in JOINT_LIST do
			if animator.Joints[name] == nil or animator.RestC0[name] == nil then
				needsScan = true
				break
			end
		end
	end

	if needsScan then
		for _, desc in rig:GetDescendants() do
			if desc:IsA("Motor6D") then
				if desc.Name == "RootJoint" then
					if animator.Joints["RootJoint"] == nil then
						animator.Joints["RootJoint"] = desc
						animator.RestC0["RootJoint"] = desc.C0
					end
				elseif MUSCLE_SPECS[desc.Name] and animator.Joints[desc.Name] == nil then
					animator.Joints[desc.Name] = desc
					animator.RestC0[desc.Name] = desc.C0
				end
			end
		end
	end

	for _, name in JOINT_LIST do
		local existing = animator.Joints[name]
		local rest = animator.RestC0[name]
		if existing and rest and typeof(existing) == "Instance" then
			animator.Joints[name] = {
				Name = name,
				Enabled = true,
				C0 = rest,
				C1 = (existing :: Motor6D).C1,
				Part0 = (existing :: Motor6D).Part0,
				Part1 = (existing :: Motor6D).Part1,
				Parent = existing.Parent,
			}
		end
	end
end

function ActiveRagdollRig.unbindClientRig(rig: Model?)
	if rig then
		clientRigCaches[rig] = nil
	end
end

local function getOrBuildClientCache(rig: Model, animator: any): RigCache
	local cached = clientRigCaches[rig]
	if cached and #cached.Entries >= #JOINT_LIST and cached.Entries[1].Muscle.Parent ~= nil then
		return cached
	end

	local targetAtts: { [string]: Attachment } = {}
	local muscles: { [string]: AlignOrientation } = {}
	local sockets: { [string]: BallSocketConstraint } = {}

	for _, desc in rig:GetDescendants() do
		if desc:IsA("Attachment") and desc.Name:match("^MuscleTarget_") then
			targetAtts[desc.Name:sub(14)] = desc
		elseif desc:IsA("AlignOrientation") and desc.Name:match("^ActiveMuscle_") then
			muscles[desc.Name:sub(14)] = desc
		elseif desc:IsA("BallSocketConstraint") and desc.Name:match("^Ragdoll_") then
			sockets[desc.Name:sub(9)] = desc
		end
	end

	local entries: { RigMuscleEntry } = {}
	for _, name in JOINT_LIST do
		local spec = MUSCLE_SPECS[name]
		local targetAtt = targetAtts[name]
		local muscle = muscles[name]
		local restC0 = if animator and animator.RestC0 then animator.RestC0[name] else nil
		if spec and targetAtt and muscle then
			table.insert(entries, {
				Name = name,
				Spec = spec,
				TargetAtt = targetAtt,
				Muscle = muscle,
				Socket = sockets[name],
				RestC0 = restC0 or targetAtt.CFrame,
			})
		end
	end

	local newCache: RigCache = { Entries = entries }
	clientRigCaches[rig] = newCache
	return newCache
end

function ActiveRagdollRig.driveMuscles(rig: Model, animator: any, _dt: number, timeNow: number)
	if not rig or not rig.Parent or not animator then
		return
	end
	if rig:GetAttribute("ActiveRagdollEnabled") ~= true then
		return
	end

	-- Re-verify ALL 14 proxy joints (handles late-replicated limbs after CharacterAdded!)
	local joints = animator.Joints
	if joints and (joints["LeftHip"] == nil or typeof(joints["Waist"]) == "Instance" or typeof(joints["LeftHip"]) == "Instance") then
		ActiveRagdollRig.attachToAnimator(rig, animator)
	end

	local isRagdolled = (rig:GetAttribute("IsRagdolled") == true)
	local cache = getOrBuildClientCache(rig, animator)

	if isRagdolled then
		for _, entry in cache.Entries do
			if entry.Muscle.Enabled then
				entry.Muscle.Enabled = false
			end
		end
		return
	end

	local recoverStart = (rig:GetAttribute("RagdollRecoverStart") :: number?) or 0
	local recoverAlpha = 1.0
	if recoverStart > 0 then
		local elapsed = math.max(0, timeNow - recoverStart)
		if elapsed < RECOVER_RAMP_DURATION then
			local u = elapsed / RECOVER_RAMP_DURATION
			recoverAlpha = 0.22 + 0.78 * (u * u * (3 - 2 * u))
		end
	end

	local animState = (rig:GetAttribute("AnimState") :: string?) or "Idle"
	local isSkillOrKick = animState == "BallRoll"
		or animState == "Elastico"
		or animState == "NormalShot"
		or animState == "CurveShot"
		or animState == "PowerShot"
		or animState == "FlickUp"
		or animState == "Volley"
		or animState == "BicycleKick"
		or animState == "StandingTackle"
		or animState == "SlideTackle"
	local isCelebrate = (animState == "Celebrate")

	local currentPose = animator.CurrentPose
	if not currentPose then
		return
	end

	for _, entry in cache.Entries do
		local poseCF = currentPose[entry.Name] or ZERO_CF
		entry.TargetAtt.CFrame = entry.RestC0 * poseCF.Rotation

		local spec = entry.Spec
		local respMult = 1.0
		local torqueMult = 1.0

		if isSkillOrKick then
			if spec.Group == "Leg" then
				respMult = 1.35
				torqueMult = 1.35
			elseif spec.Group == "Core" then
				respMult = 1.12
			end
		elseif isCelebrate then
			respMult = 1.25
			torqueMult = 1.25
		end

		local effResp = math.clamp(spec.Responsiveness * respMult * (0.50 + 0.50 * recoverAlpha), 8, 52)
		local effTorque = spec.MaxTorque * torqueMult * recoverAlpha

		if not entry.Muscle.Enabled then
			entry.Muscle.Enabled = true
		end
		entry.Muscle.Responsiveness = effResp
		entry.Muscle.MaxTorque = effTorque
	end
end

return ActiveRagdollRig
