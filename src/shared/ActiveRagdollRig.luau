--!strict
-- Active-Ragdoll Physics Rig & Loose-Limb Muscle Driver (Shared):
-- Replaces rigid Motor6D limb welds on player characters with physical
-- BallSocketConstraints + two-attachment AlignOrientation muscle motors across
-- all 14 articulated joints (Waist, Neck, Shoulders, Elbows, Wrists, Hips,
-- Knees, Ankles), keeping RootJoint as the pelvis link to HumanoidRootPart.
-- - Snaps every articulated limb AND its welded cosmetics (hair, jersey trims,
--   boots, studs, fingers) into exact anatomical rest CFrames relative to
--   HumanoidRootPart BEFORE disabling Motor6Ds and after every teleport so limbs
--   never spawn at world origin (0, 0, 0) or explode through BallSocketConstraints.
-- - Uses a dominant pelvis mass (Density 2.6) + light loose limbs (0.22–0.32) so
--   bipedal leg suspension stays rock-solid with zero oscillation/bouncing while
--   the torso, head, arms, and legs still feel loose and physical.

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

-- Balanced loose-limb specs with lightweight limbs so suspension stays bounce-free
local MUSCLE_SPECS: { [string]: JointMuscleSpec } = {
	Waist = {
		Responsiveness = 16,
		MaxTorque = 2200,
		UpperAngle = 58,
		TwistAngle = 42,
		FrictionTorque = 2.4,
		Density = 0.28,
		Group = "Core",
	},
	Neck = {
		Responsiveness = 14,
		MaxTorque = 420,
		UpperAngle = 55,
		TwistAngle = 45,
		FrictionTorque = 1.0,
		Density = 0.24,
		Group = "Core",
	},
	LeftShoulder = {
		Responsiveness = 12,
		MaxTorque = 320,
		UpperAngle = 148,
		TwistAngle = 68,
		FrictionTorque = 0.85,
		Density = 0.22,
		Group = "Arm",
	},
	RightShoulder = {
		Responsiveness = 12,
		MaxTorque = 320,
		UpperAngle = 148,
		TwistAngle = 68,
		FrictionTorque = 0.85,
		Density = 0.22,
		Group = "Arm",
	},
	LeftElbow = {
		Responsiveness = 13,
		MaxTorque = 190,
		UpperAngle = 128,
		TwistAngle = 26,
		FrictionTorque = 0.65,
		Density = 0.20,
		Group = "Arm",
	},
	RightElbow = {
		Responsiveness = 13,
		MaxTorque = 190,
		UpperAngle = 128,
		TwistAngle = 26,
		FrictionTorque = 0.65,
		Density = 0.20,
		Group = "Arm",
	},
	LeftWrist = {
		Responsiveness = 22,
		MaxTorque = 70,
		UpperAngle = 48,
		TwistAngle = 26,
		FrictionTorque = 0.35,
		Density = 0.32,
		Group = "Arm",
	},
	RightWrist = {
		Responsiveness = 22,
		MaxTorque = 70,
		UpperAngle = 48,
		TwistAngle = 26,
		FrictionTorque = 0.35,
		Density = 0.32,
		Group = "Arm",
	},
	LeftHip = {
		Responsiveness = 24,
		MaxTorque = 1750,
		UpperAngle = 112,
		TwistAngle = 45,
		FrictionTorque = 2.2,
		Density = 0.26,
		Group = "Leg",
	},
	RightHip = {
		Responsiveness = 24,
		MaxTorque = 1750,
		UpperAngle = 112,
		TwistAngle = 45,
		FrictionTorque = 2.2,
		Density = 0.26,
		Group = "Leg",
	},
	LeftKnee = {
		Responsiveness = 26,
		MaxTorque = 1050,
		UpperAngle = 122,
		TwistAngle = 18,
		FrictionTorque = 1.6,
		Density = 0.24,
		Group = "Leg",
	},
	RightKnee = {
		Responsiveness = 26,
		MaxTorque = 1050,
		UpperAngle = 122,
		TwistAngle = 18,
		FrictionTorque = 1.6,
		Density = 0.24,
		Group = "Leg",
	},
	LeftAnkle = {
		Responsiveness = 28,
		MaxTorque = 280,
		UpperAngle = 50,
		TwistAngle = 24,
		FrictionTorque = 0.7,
		Density = 0.36,
		Group = "Leg",
	},
	RightAnkle = {
		Responsiveness = 28,
		MaxTorque = 280,
		UpperAngle = 50,
		TwistAngle = 24,
		FrictionTorque = 0.7,
		Density = 0.36,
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

local ZERO_CF = CFrame.new()
local RECOVER_RAMP_DURATION = 0.55

-- Heavier pelvis root so totalBodyMass / rootMass stays ~1.25 (eliminates spring overshoot)
local ROOT_ACTIVE_PHYS = PhysicalProperties.new(2.60, 0.12, 0.04, 0.8, 0.8)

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
	return PhysicalProperties.new(density, 0.35, 0.08, 0.85, 0.85)
end

-- Recursively transforms all welded cosmetic children of a limb by `delta`,
-- skipping any nested articulated skeleton limb (e.g. LeftFoot inside LeftLowerLeg,
-- LeftHand inside LeftLowerArm) which gets positioned by its own joint next.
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

-- Snaps LowerTorso and all 14 articulated limbs (+ all welded cosmetics) into
-- their exact anatomical rest CFrames relative to HumanoidRootPart.
-- Must run BEFORE disabling Motor6Ds in setup() and after any teleport/PivotTo!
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
	if not rig or not rig.Parent then
		return 10
	end
	local seenRoots: { [BasePart]: boolean } = {}
	local total = 0
	for _, desc in rig:GetDescendants() do
		if desc:IsA("BasePart") and not desc.Massless then
			local arp = desc.AssemblyRootPart
			if arp and not seenRoots[arp] then
				seenRoots[arp] = true
				total += arp.AssemblyMass
			end
		end
	end
	return math.max(total, 1.0)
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

-- Server-side setup: snaps all limbs + cosmetics cleanly onto HumanoidRootPart,
-- then converts the 14 articulated joints into Active-Ragdoll BallSocket +
-- AlignOrientation muscle motors.
function ActiveRagdollRig.setup(rig: Model)
	if not rig or rig:GetAttribute("ActiveRagdollEnabled") == true then
		return
	end

	-- CRITICAL: Position every limb & welded cosmetic at its exact anatomical CFrame
	-- relative to HumanoidRootPart BEFORE disabling Motor6Ds!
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
			socket.LimitsEnabled = true
			socket.UpperAngle = spec.UpperAngle
			socket.TwistLimitsEnabled = true
			socket.TwistLowerAngle = -spec.TwistAngle
			socket.TwistUpperAngle = spec.TwistAngle
			socket.MaxFrictionTorque = spec.FrictionTorque
			socket.Restitution = 0.04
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
		muscle.MaxAngularVelocity = 42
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
				desc.MaxTorque = spec.MaxTorque * 0.16
				desc.Responsiveness = math.max(8, spec.Responsiveness * 0.55)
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

function ActiveRagdollRig.attachToAnimator(rig: Model, animator: any)
	if not rig or not animator or not animator.Joints or not animator.RestC0 then
		return
	end
	if rig:GetAttribute("ActiveRagdollEnabled") ~= true then
		return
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
	if cached and #cached.Entries > 0 and cached.Entries[1].Muscle.Parent ~= nil then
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

	if animator.Joints and typeof(animator.Joints["Waist"]) == "Instance" then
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
			recoverAlpha = 0.16 + 0.84 * (u * u * (3 - 2 * u))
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
				respMult = 1.38
				torqueMult = 1.35
			elseif spec.Group == "Core" then
				respMult = 1.12
			end
		elseif isCelebrate then
			respMult = 1.25
			torqueMult = 1.25
		end

		local effResp = math.clamp(spec.Responsiveness * respMult * (0.45 + 0.55 * recoverAlpha), 7, 46)
		local effTorque = spec.MaxTorque * torqueMult * recoverAlpha

		if not entry.Muscle.Enabled then
			entry.Muscle.Enabled = true
		end
		entry.Muscle.Responsiveness = effResp
		entry.Muscle.MaxTorque = effTorque
	end
end

return ActiveRagdollRig
