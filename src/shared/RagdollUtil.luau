--!strict
-- Shared authoritative ragdoll utility for both client-owned player rigs and
-- server-owned NPC rigs (OpponentDummy). Enables real limb mass, collisions,
-- BallSocketConstraints, and Humanoid.PlatformStand while releasing limb
-- Motor6Ds so head, arms, torso, and legs tumble physically and recover cleanly.

local RagdollUtil = {}

local LIMB_NAMES: { [string]: boolean } = {
	LowerTorso = true,
	UpperTorso = true,
	Head = true,
	LeftUpperArm = true,
	LeftLowerArm = true,
	RightUpperArm = true,
	RightLowerArm = true,
	LeftUpperLeg = true,
	LeftLowerLeg = true,
	RightUpperLeg = true,
	RightLowerLeg = true,
}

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

	character:SetAttribute("IsRagdolled", enabled)

	if hum then
		hum.PlatformStand = enabled
		if enabled then
			pcall(function()
				hum:ChangeState(Enum.HumanoidStateType.Physics)
			end)
		else
			pcall(function()
				hum:ChangeState(Enum.HumanoidStateType.GettingUp)
			end)
		end
	end

	-- Keep RootJoint active so HumanoidRootPart stays bonded to LowerTorso (pelvis)
	-- while all other limbs/torso/head swing freely on their BallSocketConstraints.
	for _, desc in character:GetDescendants() do
		if desc:IsA("BallSocketConstraint") and desc.Name:match("^Ragdoll_") then
			desc.Enabled = enabled
		elseif desc:IsA("Motor6D") and desc.Name ~= "RootJoint" then
			desc.Enabled = not enabled
		end
	end

	-- Let the physical torso/limbs contact the turf instead of the invisible root box
	if root then
		root.CanCollide = not enabled
		if not enabled then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end

	for _, child in character:GetChildren() do
		if child:IsA("BasePart") and LIMB_NAMES[child.Name] then
			child.Massless = not enabled
			child.CanCollide = enabled
			if enabled then
				if linearVelocity then
					child.AssemblyLinearVelocity = linearVelocity
				end
				if angularVelocity then
					local jitter = Vector3.new(
						(math.random() - 0.5) * 6,
						(math.random() - 0.5) * 6,
						(math.random() - 0.5) * 6
					)
					child.AssemblyAngularVelocity = angularVelocity + jitter
				end
			else
				child.AssemblyLinearVelocity = Vector3.zero
				child.AssemblyAngularVelocity = Vector3.zero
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
