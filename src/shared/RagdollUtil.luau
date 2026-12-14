--!strict
-- Shared authoritative ragdoll utility for both Active-Ragdoll player rigs and
-- standard Motor6D NPC rigs (Practice Defender).
-- - For Active-Ragdoll player rigs (`ActiveRagdollEnabled == true`):
--   * Knockdown (`enabled = true`): drops all AlignOrientation muscle torque to 0,
--     switches limbs to low-friction bouncy collisions, keeps Humanoid in Physics
--     mode, lifts clear of turf, and launches the entire body cleanly with zero
--     joint-swap pop!
--   * Recovery (`enabled = false`): sets `RagdollRecoverStart`, restores soft
--     active-ragdoll limb muscles, and KEEPS Humanoid in Physics/PlatformStand
--     mode so our bipedal leg suspension springs physically lift the player up
--     without Roblox's default rigid Humanoid fighting it.
-- - For standard Motor6D NPC rigs: toggles Motor6D <-> BallSocketConstraint cleanly.

local Workspace = game:GetService("Workspace")

local ActiveRagdollRig = require(script.Parent.ActiveRagdollRig)

local RagdollUtil = {}

local LIMB_NAMES: { [string]: boolean } = {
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

local SUPPRESSED_STATES = {
	Enum.HumanoidStateType.GettingUp,
	Enum.HumanoidStateType.Running,
	Enum.HumanoidStateType.RunningNoPhysics,
	Enum.HumanoidStateType.Jumping,
	Enum.HumanoidStateType.Climbing,
	Enum.HumanoidStateType.Freefall,
	Enum.HumanoidStateType.Landed,
}

local RAGDOLL_PHYS = PhysicalProperties.new(0.78, 0.14, 0.28, 0.8, 0.8)
local NORMAL_PHYS = PhysicalProperties.new(0.85, 0.42, 0.10, 1.0, 1.0)

function RagdollUtil.setRagdoll(
	character: Model?,
	enabled: boolean,
	linearVelocity: Vector3?,
	angularVelocity: Vector3?
)
	if not character or not character.Parent then
		return
	end

	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = character:FindFirstChildOfClass("Humanoid")
	local isActiveRagdoll = (character:GetAttribute("ActiveRagdollEnabled") == true)

	character:SetAttribute("IsRagdolled", enabled)

	if hum then
		hum.AutoRotate = false
		if enabled or isActiveRagdoll then
			hum.PlatformStand = true
			for _, st in SUPPRESSED_STATES do
				pcall(function()
					hum:SetStateEnabled(st, false)
				end)
			end
			pcall(function()
				hum:SetStateEnabled(Enum.HumanoidStateType.Physics, true)
				hum:ChangeState(Enum.HumanoidStateType.Physics)
			end)
		else
			for _, st in SUPPRESSED_STATES do
				pcall(function()
					hum:SetStateEnabled(st, true)
				end)
			end
			hum.PlatformStand = false
			pcall(function()
				hum:ChangeState(Enum.HumanoidStateType.Running)
			end)
		end
	end

	if isActiveRagdoll then
		if enabled then
			ActiveRagdollRig.dropMusclesForRagdoll(character)
		else
			character:SetAttribute("RagdollRecoverStart", Workspace:GetServerTimeNow())
			ActiveRagdollRig.applyActiveLimbPhysics(character)
		end
	else
		for _, desc in character:GetDescendants() do
			if desc:IsA("BallSocketConstraint") and desc.Name:match("^Ragdoll_") then
				desc.Enabled = enabled
			elseif desc:IsA("Motor6D") and desc.Name ~= "RootJoint" then
				desc.Enabled = not enabled
			end
		end
	end

	-- Lift slightly off the turf right before launch so feet/shins never snag the grass on frame 0
	if enabled and root and linearVelocity ~= nil then
		if root.Position.Y < 4.5 then
			root.CFrame = root.CFrame + Vector3.new(0, 0.65, 0)
		end
	end

	if root then
		root.CanCollide = not enabled
		if not enabled then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end

	for _, desc in character:GetDescendants() do
		if desc:IsA("BasePart") and LIMB_NAMES[desc.Name] then
			if enabled then
				desc.Massless = false
				desc.CanCollide = true
				desc.CustomPhysicalProperties = RAGDOLL_PHYS
				if linearVelocity then
					desc.AssemblyLinearVelocity = linearVelocity
				end
				if angularVelocity then
					local jitter = Vector3.new(
						(math.random() - 0.5) * 10,
						(math.random() - 0.5) * 10,
						(math.random() - 0.5) * 10
					)
					desc.AssemblyAngularVelocity = angularVelocity + jitter
				end
			else
				desc.CanCollide = false
				if not isActiveRagdoll then
					desc.Massless = true
					desc.CustomPhysicalProperties = NORMAL_PHYS
				end
				desc.AssemblyLinearVelocity = Vector3.zero
				desc.AssemblyAngularVelocity = Vector3.zero
			end
		end
	end

	if enabled and root then
		if linearVelocity then
			root.AssemblyLinearVelocity = linearVelocity
		end
		if angularVelocity then
			root.AssemblyAngularVelocity = angularVelocity
		end
	end
end

return RagdollUtil
