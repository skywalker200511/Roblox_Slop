--!strict
-- Hybrid Ground-Locked Foot-Planting (2-Bone Analytical Leg IK) + Spring-Damper
-- Upper-Body Inertia & Procedural Action Engine for ~6.8-stud mannequin rigs.
-- - Planted boots lock directly to world-space turf coordinates (zero foot skating)
-- - Stepping feet lift in athletic knee-drive arcs and re-plant on turns/pivots
-- - Arms, torso twist, and acceleration lean/banking react dynamically to real
--   world velocity & foot separation while preserving snappy arcade controls
-- - Action animations & full RagdollUtil physics seamlessly blend in and out.

local ProceduralAnimator = {}
ProceduralAnimator.__index = ProceduralAnimator

export type JointMap = { [string]: Motor6D }
export type PoseTable = { [string]: CFrame }

type FootState = {
	Side: number, -- -1 = Left, +1 = Right
	PlantedPos: Vector3,
	StepStartPos: Vector3,
	StepTargetPos: Vector3,
	CurrentPos: Vector3,
	IsStepping: boolean,
	StepProgress: number,
	StepDuration: number,
	StepLiftHeight: number,
}

local JOINT_NAMES = {
	"RootJoint",
	"Waist",
	"Neck",
	"LeftShoulder",
	"LeftElbow",
	"RightShoulder",
	"RightElbow",
	"LeftHip",
	"LeftKnee",
	"RightHip",
	"RightKnee",
}

-- Exact skeleton segment lengths matching CharacterBuilder.luau (~6.8-stud rig)
local THIGH_LEN = 1.42 -- Hip pivot (+0.68) to Knee pivot (-0.74)
local SHIN_LEN = 1.38 -- Knee pivot (+0.68) to Ankle cap (-0.70)
local MAX_LEG_REACH = (THIGH_LEN + SHIN_LEN) * 0.992
local ANKLE_GROUND_Y = 0.27 -- Places boot sole flush at Y = 0.00 on pitch turf

local ZERO_CF = CFrame.new()

local function rad(deg: number): number
	return math.rad(deg)
end

local function clamp01(v: number): number
	return math.clamp(v, 0, 1)
end

local function lerpPose(a: PoseTable, b: PoseTable, alpha: number): PoseTable
	local out: PoseTable = {}
	local t = clamp01(alpha)
	for _, name in JOINT_NAMES do
		local cfA = a[name] or ZERO_CF
		local cfB = b[name] or ZERO_CF
		out[name] = cfA:Lerp(cfB, t)
	end
	return out
end

local function evalSequence(frames: { { t: number, pose: PoseTable } }, elapsed: number): PoseTable
	if #frames == 0 then
		return {}
	end
	if elapsed <= frames[1].t then
		return frames[1].pose
	end
	for i = 1, #frames - 1 do
		local f0 = frames[i]
		local f1 = frames[i + 1]
		if elapsed <= f1.t then
			local span = math.max(f1.t - f0.t, 0.001)
			local alpha = (elapsed - f0.t) / span
			alpha = alpha * alpha * (3 - 2 * alpha)
			return lerpPose(f0.pose, f1.pose, alpha)
		end
	end
	return frames[#frames].pose
end

-- Exact closed-form 2-Bone Analytical Leg IK in hip-socket space.
-- Keeps each boot locked to its world-space ankle target while bending the knee forward.
local function solveLegIK(
	lowerTorsoCF: CFrame,
	hipRestC0: CFrame,
	ankleWorldPos: Vector3,
	sideSign: number
): (CFrame, CFrame)
	local hipFrame = lowerTorsoCF * hipRestC0
	local localTarget = hipFrame:PointToObjectSpace(ankleWorldPos)
	local rawDist = localTarget.Magnitude
	local dir = if rawDist > 0.001 then localTarget / rawDist else Vector3.new(0, -1, 0)
	local d = math.clamp(rawDist, 0.16, MAX_LEG_REACH)

	local cosAlpha = math.clamp(
		(THIGH_LEN * THIGH_LEN + d * d - SHIN_LEN * SHIN_LEN) / (2 * THIGH_LEN * d),
		-1,
		1
	)
	local alpha = math.acos(cosAlpha)

	local cosBeta = math.clamp(
		(THIGH_LEN * THIGH_LEN + SHIN_LEN * SHIN_LEN - d * d) / (2 * THIGH_LEN * SHIN_LEN),
		-1,
		1
	)
	local kneeBend = math.pi - math.acos(cosBeta)

	-- Forward knee pole (-Z) with subtle outward athletic alignment
	local pole = Vector3.new(sideSign * 0.13, 0, -1).Unit
	local bendAxis = dir:Cross(pole)
	if bendAxis.Magnitude < 0.001 then
		bendAxis = Vector3.new(1, 0, 0)
	else
		bendAxis = bendAxis.Unit
	end

	local thighDir = CFrame.fromAxisAngle(bendAxis, alpha):VectorToWorldSpace(dir).Unit
	local rightVec = bendAxis
	local upVec = -thighDir
	local backVec = rightVec:Cross(upVec).Unit
	local hipRot = CFrame.fromMatrix(Vector3.zero, rightVec, upVec, backVec)
	local kneeRot = CFrame.Angles(-kneeBend, 0, 0)

	return hipRot, kneeRot
end

local function makeFootState(sideSign: number, initialPos: Vector3): FootState
	return {
		Side = sideSign,
		PlantedPos = initialPos,
		StepStartPos = initialPos,
		StepTargetPos = initialPos,
		CurrentPos = initialPos,
		IsStepping = false,
		StepProgress = 0,
		StepDuration = 0.16,
		StepLiftHeight = 0.45,
	}
end

function ProceduralAnimator.new(character: Model)
	local self = setmetatable({}, ProceduralAnimator)
	self.Character = character
	self.Joints = {} :: JointMap
	self.RestC0 = {} :: PoseTable
	self.CurrentPose = {} :: PoseTable
	self.WasRagdolled = false
	self.FeetNeedReset = true
	self.DribbleTapTimer = 0
	self.DribbleFootSide = 1

	-- Real-world motion & spring-inertia tracking for physical weight
	self.LastRootPos = nil :: Vector3?
	self.SmoothedVel = Vector3.zero
	self.PrevSmoothedVel = Vector3.zero
	self.SpringLeanPitch = 0
	self.SpringLeanRoll = 0
	self.LastStepSide = 1 -- Alternates cleanly when both feet want to step
	self.LeftFoot = makeFootState(-1, Vector3.new(-0.42, ANKLE_GROUND_Y, 0))
	self.RightFoot = makeFootState(1, Vector3.new(0.42, ANKLE_GROUND_Y, 0))

	for _, desc in character:GetDescendants() do
		if desc:IsA("Motor6D") then
			self.Joints[desc.Name] = desc
			self.RestC0[desc.Name] = desc.C0
			self.CurrentPose[desc.Name] = ZERO_CF
		end
	end

	return self
end

function ProceduralAnimator:triggerDribbleTap()
	self.DribbleTapTimer = 0.16
	self.DribbleFootSide = -self.DribbleFootSide
end

function ProceduralAnimator:_resetFeetToRoot(root: BasePart, isGK: boolean)
	local pos = root.Position
	local right = Vector3.new(root.CFrame.RightVector.X, 0, root.CFrame.RightVector.Z)
	if right.Magnitude < 0.01 then
		right = Vector3.new(1, 0, 0)
	else
		right = right.Unit
	end
	local stanceHalfW = if isGK then 0.54 else 0.42
	local groundBase = Vector3.new(pos.X, ANKLE_GROUND_Y, pos.Z)
	local leftSpot = groundBase - right * stanceHalfW
	local rightSpot = groundBase + right * stanceHalfW

	self.LeftFoot = makeFootState(-1, leftSpot)
	self.RightFoot = makeFootState(1, rightSpot)
	self.FeetNeedReset = false
end

function ProceduralAnimator:_stepFootState(
	foot: FootState,
	otherFoot: FootState,
	idealRest: Vector3,
	moveDir: Vector3,
	speed: number,
	isSprinting: boolean,
	dt: number
)
	local isMoving = speed > 1.2
	local stepDur = if isMoving
		then math.clamp(0.195 - speed * 0.0020, 0.115, 0.195)
		else 0.155
	local leadDist = if isMoving
		then math.clamp(speed * (stepDur * 0.56), 0.42, 1.52)
		else 0.0
	local liftHeight = if not isMoving
		then 0.34
		elseif isSprinting then math.clamp(0.82 + (speed - 24) * 0.024, 0.85, 1.22)
		else math.clamp(0.42 + speed * 0.018, 0.44, 0.88)

	if foot.IsStepping then
		foot.StepProgress += dt / math.max(foot.StepDuration, 0.05)

		-- Re-target smoothly during first 65% of swing so sharp 180-degree cuts redirect mid-step
		if foot.StepProgress < 0.65 then
			local remainTime = (1 - foot.StepProgress) * foot.StepDuration
			local predictedCenter = idealRest + moveDir * (speed * remainTime * 0.72 + leadDist)
			foot.StepTargetPos = Vector3.new(predictedCenter.X, ANKLE_GROUND_Y, predictedCenter.Z)
		end

		if foot.StepProgress >= 1.0 then
			foot.IsStepping = false
			foot.StepProgress = 0
			foot.PlantedPos = foot.StepTargetPos
			foot.CurrentPos = foot.PlantedPos
		else
			local t = clamp01(foot.StepProgress)
			local horizT = t * t * (3 - 2 * t)
			local flatPos = foot.StepStartPos:Lerp(foot.StepTargetPos, horizT)
			-- Slightly front-loaded lift arc mimics real knee drive and crisp turf strike
			local arc = math.sin(math.pow(t, 0.82) * math.pi)
			foot.CurrentPos = Vector3.new(flatPos.X, ANKLE_GROUND_Y + arc * foot.StepLiftHeight, flatPos.Z)
		end
		return
	end

	-- Foot is firmly planted on the grass: lock CurrentPos to exact world-space turf spot
	foot.CurrentPos = foot.PlantedPos

	local offset = Vector3.new(foot.PlantedPos.X - idealRest.X, 0, foot.PlantedPos.Z - idealRest.Z)
	local distFromIdeal = offset.Magnitude
	local behindDist = if isMoving then -offset:Dot(moveDir) else 0

	local triggerDist = if isMoving
		then math.clamp(0.70 + speed * 0.016, 0.74, 1.36)
		else 0.38

	local wantsStep = (distFromIdeal >= triggerDist) or (isMoving and behindDist >= (triggerDist * 0.88))
	if not wantsStep then
		return
	end

	-- Strict alternation at walk/idle; slight natural athletic flight overlap at full sprint
	local overlapGate = if not isMoving
		then 1.0
		elseif isSprinting then 0.56
		else 0.78

	local emergencyStretch = distFromIdeal >= 1.66
	local otherAllows = (not otherFoot.IsStepping) or (otherFoot.StepProgress >= overlapGate) or emergencyStretch

	if otherAllows then
		foot.IsStepping = true
		foot.StepProgress = 0
		foot.StepDuration = stepDur
		foot.StepLiftHeight = liftHeight
		foot.StepStartPos = foot.PlantedPos
		local initialTarget = idealRest + moveDir * (speed * stepDur * 0.72 + leadDist)
		foot.StepTargetPos = Vector3.new(initialTarget.X, ANKLE_GROUND_Y, initialTarget.Z)
		self.LastStepSide = foot.Side
	end
end

function ProceduralAnimator:_buildGroundedLocomotionPose(
	root: BasePart,
	dt: number,
	timeNow: number,
	isSprinting: boolean,
	isGK: boolean,
	chargeAlpha: number
): PoseTable
	local rootPos = root.Position
	local rootCF = root.CFrame

	-- Detect airborne jump (standing root Y is ~3.625)
	if rootPos.Y > 4.30 then
		self.FeetNeedReset = true
		local vy = root.AssemblyLinearVelocity.Y
		local tuck = math.clamp(vy * 1.4, -18, 28)
		return {
			RootJoint = CFrame.new(0, -0.06, 0) * CFrame.Angles(rad(-6), 0, 0),
			Waist = CFrame.Angles(rad(-6), 0, 0),
			Neck = CFrame.Angles(rad(8), 0, 0),
			LeftHip = CFrame.Angles(rad(24 + tuck * 0.5), 0, rad(-6)),
			RightHip = CFrame.Angles(rad(14 + tuck * 0.4), 0, rad(6)),
			LeftKnee = CFrame.Angles(rad(-46 - math.max(0, tuck)), 0, 0),
			RightKnee = CFrame.Angles(rad(-36 - math.max(0, tuck * 0.7)), 0, 0),
			LeftShoulder = CFrame.Angles(rad(22), 0, rad(-34)),
			RightShoulder = CFrame.Angles(rad(22), 0, rad(34)),
			LeftElbow = CFrame.Angles(rad(48), 0, 0),
			RightElbow = CFrame.Angles(rad(48), 0, 0),
		}
	end

	if self.FeetNeedReset then
		self:_resetFeetToRoot(root, isGK)
	end

	local speed = self.SmoothedVel.Magnitude
	local moveDir = if speed > 1.0 then self.SmoothedVel / speed else Vector3.zero

	local flatRight = Vector3.new(rootCF.RightVector.X, 0, rootCF.RightVector.Z)
	if flatRight.Magnitude < 0.01 then
		flatRight = Vector3.new(1, 0, 0)
	else
		flatRight = flatRight.Unit
	end

	local stanceHalfW = if isGK then 0.54 else 0.42
	local groundBase = Vector3.new(rootPos.X, ANKLE_GROUND_Y, rootPos.Z)
	local leftIdeal = groundBase - flatRight * stanceHalfW
	local rightIdeal = groundBase + flatRight * stanceHalfW

	-- Update both feet (alternate check order so idle/start steps feel balanced)
	if self.LastStepSide >= 0 then
		self:_stepFootState(self.LeftFoot, self.RightFoot, leftIdeal, moveDir, speed, isSprinting, dt)
		self:_stepFootState(self.RightFoot, self.LeftFoot, rightIdeal, moveDir, speed, isSprinting, dt)
	else
		self:_stepFootState(self.RightFoot, self.LeftFoot, rightIdeal, moveDir, speed, isSprinting, dt)
		self:_stepFootState(self.LeftFoot, self.RightFoot, leftIdeal, moveDir, speed, isSprinting, dt)
	end

	-- Compute world-to-local acceleration for physical lean & banking inertia
	local rawAccel = (self.SmoothedVel - self.PrevSmoothedVel) / math.max(dt, 1 / 240)
	if rawAccel.Magnitude > 110 then
		rawAccel = rawAccel.Unit * 110
	end
	local localAccel = rootCF:VectorToObjectSpace(rawAccel)

	local speedNorm = clamp01(speed / 40)
	local baseForwardLean = if isGK and speed < 1.2
		then -10
		elseif isSprinting then -15
		else (-2 - speedNorm * 9)
	local accelPitch = math.clamp(localAccel.Z * 0.14, -10, 10)
	local targetPitch = math.clamp(baseForwardLean + accelPitch, -24, 10)
	local targetRoll = math.clamp(-localAccel.X * 0.18, -14, 14)

	local springAlpha = 1 - math.exp(-11 * dt)
	self.SpringLeanPitch += (targetPitch - self.SpringLeanPitch) * springAlpha
	self.SpringLeanRoll += (targetRoll - self.SpringLeanRoll) * springAlpha

	-- Measure live foot stride separation to synchronize hips, torso twist, and arms
	local leftLocal = rootCF:PointToObjectSpace(self.LeftFoot.CurrentPos)
	local rightLocal = rootCF:PointToObjectSpace(self.RightFoot.CurrentPos)
	local strideSwing = math.clamp((rightLocal.Z - leftLocal.Z) / 2.3, -1, 1)
	local footSpread = Vector3.new(
		self.LeftFoot.CurrentPos.X - self.RightFoot.CurrentPos.X,
		0,
		self.LeftFoot.CurrentPos.Z - self.RightFoot.CurrentPos.Z
	).Magnitude

	-- Dynamic pelvis drop keeps both legs within natural bend during wide strides
	local breathe = if speed < 1.2 then math.sin(timeNow * 2.5) * 0.025 else 0
	local basePelvisDrop = if isGK then -0.34 else -0.22
	local strideDip = math.clamp((footSpread - 0.85) * 0.16, 0, 0.34)
	local flightBounce = if (self.LeftFoot.IsStepping and self.RightFoot.IsStepping) then 0.16 else 0
	local pelvisY = basePelvisDrop - strideDip + flightBounce + breathe

	local hipYaw = strideSwing * (if isSprinting then 9 else 5.5)
	local torsoCounterYaw = -strideSwing * (if isSprinting then 14 else 9)

	local rootOffsetCF = CFrame.new(0, pelvisY, 0)
		* CFrame.Angles(rad(self.SpringLeanPitch * 0.65), rad(hipYaw), rad(self.SpringLeanRoll * 0.65))

	local restRootC0 = self.RestC0["RootJoint"] or CFrame.new(0, -0.22, 0)
	local lowerTorsoCF = rootCF * restRootC0 * rootOffsetCF

	-- Apply subtle forward nudge on active dribble foot
	local leftTargetWorld = self.LeftFoot.CurrentPos
	local rightTargetWorld = self.RightFoot.CurrentPos
	if self.DribbleTapTimer > 0 then
		local tapAlpha = math.sin((self.DribbleTapTimer / 0.16) * math.pi)
		local fwd = Vector3.new(rootCF.LookVector.X, 0, rootCF.LookVector.Z)
		if fwd.Magnitude > 0.01 then
			fwd = fwd.Unit
			if self.DribbleFootSide > 0 then
				rightTargetWorld += fwd * (0.34 * tapAlpha) + Vector3.new(0, 0.18 * tapAlpha, 0)
			else
				leftTargetWorld += fwd * (0.34 * tapAlpha) + Vector3.new(0, 0.18 * tapAlpha, 0)
			end
		end
	end

	-- Solve exact 2-bone IK for both legs directly from ground-locked foot positions
	local leftHipRest = self.RestC0["LeftHip"] or CFrame.new(-0.38, -0.22, 0)
	local rightHipRest = self.RestC0["RightHip"] or CFrame.new(0.38, -0.22, 0)
	local leftHipRot, leftKneeRot = solveLegIK(lowerTorsoCF, leftHipRest, leftTargetWorld, -1)
	local rightHipRot, rightKneeRot = solveLegIK(lowerTorsoCF, rightHipRest, rightTargetWorld, 1)

	-- Synchronized upper body: arms counter-swing in lockstep with actual foot stride
	local armSwingDeg = strideSwing * (if isSprinting then 58 else (24 + speedNorm * 28))
	local armOutDeg = if isGK and speed < 1.2 then 22 else (7 + math.abs(self.SpringLeanRoll) * 0.45)
	local elbowBendDeg = if isGK and speed < 1.2
		then 48
		elseif speed < 1.2 then 16
		elseif isSprinting then 84
		else (26 + speedNorm * 44)

	local pose: PoseTable = {
		RootJoint = rootOffsetCF,
		Waist = CFrame.Angles(rad(self.SpringLeanPitch * 0.45), rad(torsoCounterYaw), rad(self.SpringLeanRoll * 0.35)),
		Neck = CFrame.Angles(rad(-self.SpringLeanPitch * 0.85), rad(-torsoCounterYaw * 0.45), rad(-self.SpringLeanRoll * 0.5)),
		LeftHip = leftHipRot,
		LeftKnee = leftKneeRot,
		RightHip = rightHipRot,
		RightKnee = rightKneeRot,
		LeftShoulder = CFrame.Angles(rad(-armSwingDeg), 0, rad(-armOutDeg)),
		RightShoulder = CFrame.Angles(rad(armSwingDeg), 0, rad(armOutDeg)),
		LeftElbow = CFrame.Angles(rad(elbowBendDeg + math.max(0, -strideSwing) * 14), 0, 0),
		RightElbow = CFrame.Angles(rad(elbowBendDeg + math.max(0, strideSwing) * 14), 0, 0),
	}

	-- When charging a shot, keep the plant (left) foot ground-locked via IK while
	-- drawing the kicking (right) leg and torso back into the shooting windup!
	if chargeAlpha > 0.02 then
		local windupWeight = math.min(0.78, chargeAlpha * 0.82)
		pose.Waist = pose.Waist:Lerp(CFrame.Angles(rad(-6), rad(-18 * chargeAlpha), 0), windupWeight)
		pose.RightHip = pose.RightHip:Lerp(CFrame.Angles(rad(-48 * chargeAlpha), 0, rad(6 * chargeAlpha)), windupWeight)
		pose.RightKnee = pose.RightKnee:Lerp(CFrame.Angles(rad(-74 * chargeAlpha), 0, 0), windupWeight)
		pose.LeftShoulder = pose.LeftShoulder:Lerp(CFrame.Angles(rad(26 * chargeAlpha), 0, rad(-32 * chargeAlpha)), windupWeight)
		pose.RightShoulder = pose.RightShoulder:Lerp(CFrame.Angles(rad(-28 * chargeAlpha), 0, rad(22 * chargeAlpha)), windupWeight)
	end

	return pose
end

local function buildActionPose(state: string, elapsed: number, animDir: number): PoseTable?
	if state == "NormalShot" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.18, 0) * CFrame.Angles(rad(-6), rad(-20), 0),
					Waist = CFrame.Angles(rad(-6), rad(-16), 0),
					Neck = CFrame.Angles(rad(8), rad(18), 0),
					LeftHip = CFrame.Angles(rad(20), 0, rad(-4)),
					LeftKnee = CFrame.Angles(rad(-20), 0, 0),
					RightHip = CFrame.Angles(rad(-62), 0, rad(5)),
					RightKnee = CFrame.Angles(rad(-78), 0, 0),
					LeftShoulder = CFrame.Angles(rad(30), 0, rad(-34)),
					LeftElbow = CFrame.Angles(rad(40), 0, 0),
					RightShoulder = CFrame.Angles(rad(-36), 0, rad(18)),
					RightElbow = CFrame.Angles(rad(34), 0, 0),
				},
			},
			{
				t = 0.10,
				pose = {
					RootJoint = CFrame.new(0, -0.10, -0.16) * CFrame.Angles(rad(8), rad(20), 0),
					Waist = CFrame.Angles(rad(8), rad(20), 0),
					Neck = CFrame.Angles(rad(-6), rad(-16), 0),
					LeftHip = CFrame.Angles(rad(-16), 0, rad(-4)),
					LeftKnee = CFrame.Angles(rad(-12), 0, 0),
					RightHip = CFrame.Angles(rad(78), 0, rad(4)),
					RightKnee = CFrame.Angles(rad(-10), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-38), 0, rad(-28)),
					LeftElbow = CFrame.Angles(rad(46), 0, 0),
					RightShoulder = CFrame.Angles(rad(42), 0, rad(20)),
					RightElbow = CFrame.Angles(rad(40), 0, 0),
				},
			},
			{
				t = 0.30,
				pose = {
					RootJoint = CFrame.new(0, -0.14, 0) * CFrame.Angles(rad(4), rad(10), 0),
					Waist = CFrame.Angles(rad(4), rad(8), 0),
					RightHip = CFrame.Angles(rad(28), 0, 0),
					RightKnee = CFrame.Angles(rad(-20), 0, 0),
					LeftHip = CFrame.Angles(rad(-8), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "CurveShot" then
		local side = if animDir ~= 0 then animDir else 1
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.16, 0) * CFrame.Angles(rad(-5), rad(-24 * side), 0),
					Waist = CFrame.Angles(rad(-4), rad(-18 * side), 0),
					Neck = CFrame.Angles(rad(6), rad(24 * side), 0),
					LeftHip = CFrame.Angles(rad(18), 0, rad(-5)),
					LeftKnee = CFrame.Angles(rad(-22), 0, 0),
					RightHip = CFrame.Angles(rad(-52), rad(-18 * side), rad(12)),
					RightKnee = CFrame.Angles(rad(-72), 0, 0),
					LeftShoulder = CFrame.Angles(rad(22), 0, rad(-38)),
					LeftElbow = CFrame.Angles(rad(35), 0, 0),
					RightShoulder = CFrame.Angles(rad(-24), 0, rad(32)),
					RightElbow = CFrame.Angles(rad(36), 0, 0),
				},
			},
			{
				t = 0.13,
				pose = {
					RootJoint = CFrame.new(0, -0.10, -0.15) * CFrame.Angles(rad(6), rad(28 * side), 0),
					Waist = CFrame.Angles(rad(6), rad(24 * side), 0),
					Neck = CFrame.Angles(rad(-4), rad(-20 * side), 0),
					LeftHip = CFrame.Angles(rad(-14), 0, rad(-5)),
					LeftKnee = CFrame.Angles(rad(-12), 0, 0),
					RightHip = CFrame.Angles(rad(70), rad(30 * side), rad(-8)),
					RightKnee = CFrame.Angles(rad(-14), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-32), 0, rad(-34)),
					LeftElbow = CFrame.Angles(rad(42), 0, 0),
					RightShoulder = CFrame.Angles(rad(48), 0, rad(24)),
					RightElbow = CFrame.Angles(rad(52), 0, 0),
				},
			},
			{
				t = 0.36,
				pose = {
					RootJoint = CFrame.new(0, -0.14, 0) * CFrame.Angles(rad(3), rad(10 * side), 0),
					Waist = CFrame.Angles(rad(3), rad(8 * side), 0),
					RightHip = CFrame.Angles(rad(20), rad(10 * side), 0),
					RightKnee = CFrame.Angles(rad(-18), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "PowerShot" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.22, 0.08) * CFrame.Angles(rad(-10), rad(-28), 0),
					Waist = CFrame.Angles(rad(-10), rad(-24), 0),
					Neck = CFrame.Angles(rad(12), rad(26), 0),
					LeftHip = CFrame.Angles(rad(26), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-30), 0, 0),
					RightHip = CFrame.Angles(rad(-78), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-96), 0, 0),
					LeftShoulder = CFrame.Angles(rad(42), 0, rad(-44)),
					LeftElbow = CFrame.Angles(rad(48), 0, 0),
					RightShoulder = CFrame.Angles(rad(-52), 0, rad(28)),
					RightElbow = CFrame.Angles(rad(40), 0, 0),
				},
			},
			{
				t = 0.11,
				pose = {
					RootJoint = CFrame.new(0, 0.04, -0.26) * CFrame.Angles(rad(16), rad(28), 0),
					Waist = CFrame.Angles(rad(14), rad(26), 0),
					Neck = CFrame.Angles(rad(-10), rad(-22), 0),
					LeftHip = CFrame.Angles(rad(-24), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-12), 0, 0),
					RightHip = CFrame.Angles(rad(98), 0, rad(4)),
					RightKnee = CFrame.Angles(rad(-6), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-54), 0, rad(-38)),
					LeftElbow = CFrame.Angles(rad(52), 0, 0),
					RightShoulder = CFrame.Angles(rad(62), 0, rad(26)),
					RightElbow = CFrame.Angles(rad(44), 0, 0),
				},
			},
			{
				t = 0.40,
				pose = {
					RootJoint = CFrame.new(0, -0.14, 0) * CFrame.Angles(rad(6), rad(12), 0),
					Waist = CFrame.Angles(rad(4), rad(10), 0),
					RightHip = CFrame.Angles(rad(34), 0, 0),
					RightKnee = CFrame.Angles(rad(-22), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "RainbowFlick" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.32, 0) * CFrame.Angles(rad(-22), 0, 0),
					Waist = CFrame.Angles(rad(-20), 0, 0),
					Neck = CFrame.Angles(rad(26), 0, 0),
					LeftHip = CFrame.Angles(rad(32), 0, rad(-5)),
					LeftKnee = CFrame.Angles(rad(-40), 0, 0),
					RightHip = CFrame.Angles(rad(-20), 0, rad(5)),
					RightKnee = CFrame.Angles(rad(-34), 0, 0),
					LeftShoulder = CFrame.Angles(rad(26), 0, rad(-36)),
					RightShoulder = CFrame.Angles(rad(26), 0, rad(36)),
					LeftElbow = CFrame.Angles(rad(38), 0, 0),
					RightElbow = CFrame.Angles(rad(38), 0, 0),
				},
			},
			{
				t = 0.14,
				pose = {
					RootJoint = CFrame.new(0, 0.28, -0.14) * CFrame.Angles(rad(-28), rad(8), 0),
					Waist = CFrame.Angles(rad(-24), 0, 0),
					Neck = CFrame.Angles(rad(32), 0, 0),
					LeftHip = CFrame.Angles(rad(16), 0, rad(-5)),
					LeftKnee = CFrame.Angles(rad(-20), 0, 0),
					RightHip = CFrame.Angles(rad(-52), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-112), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-16), 0, rad(-54)),
					RightShoulder = CFrame.Angles(rad(-16), 0, rad(54)),
					LeftElbow = CFrame.Angles(rad(28), 0, 0),
					RightElbow = CFrame.Angles(rad(28), 0, 0),
				},
			},
			{
				t = 0.40,
				pose = {
					RootJoint = CFrame.new(0, -0.14, 0) * CFrame.Angles(rad(-6), 0, 0),
					Waist = CFrame.Angles(rad(-4), 0, 0),
					Neck = CFrame.Angles(rad(22), 0, 0),
					RightHip = CFrame.Angles(rad(10), 0, 0),
					RightKnee = CFrame.Angles(rad(-14), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "Volley" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, 0.42, 0) * CFrame.Angles(rad(6), rad(-26), rad(30)),
					Waist = CFrame.Angles(rad(6), rad(-20), rad(14)),
					Neck = CFrame.Angles(rad(4), rad(24), rad(-20)),
					LeftHip = CFrame.Angles(rad(30), 0, rad(-10)),
					LeftKnee = CFrame.Angles(rad(-54), 0, 0),
					RightHip = CFrame.Angles(rad(-34), 0, rad(32)),
					RightKnee = CFrame.Angles(rad(-68), 0, 0),
					LeftShoulder = CFrame.Angles(rad(14), 0, rad(-66)),
					RightShoulder = CFrame.Angles(rad(-18), 0, rad(56)),
				},
			},
			{
				t = 0.14,
				pose = {
					RootJoint = CFrame.new(0, 0.65, -0.16) * CFrame.Angles(rad(16), rad(32), rad(38)),
					Waist = CFrame.Angles(rad(10), rad(26), rad(12)),
					Neck = CFrame.Angles(rad(-6), rad(-24), rad(-24)),
					LeftHip = CFrame.Angles(rad(-18), 0, rad(-14)),
					LeftKnee = CFrame.Angles(rad(-42), 0, 0),
					RightHip = CFrame.Angles(rad(82), rad(14), rad(22)),
					RightKnee = CFrame.Angles(rad(-8), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-26), 0, rad(-72)),
					RightShoulder = CFrame.Angles(rad(38), 0, rad(38)),
				},
			},
			{
				t = 0.38,
				pose = {
					RootJoint = CFrame.new(0, -0.16, 0) * CFrame.Angles(rad(-8), rad(10), rad(5)),
					LeftHip = CFrame.Angles(rad(16), 0, 0),
					LeftKnee = CFrame.Angles(rad(-28), 0, 0),
					RightHip = CFrame.Angles(rad(20), 0, 0),
					RightKnee = CFrame.Angles(rad(-24), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "BicycleKick" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, 0.42, 0) * CFrame.Angles(rad(36), 0, 0),
					Waist = CFrame.Angles(rad(20), 0, 0),
					LeftHip = CFrame.Angles(rad(72), 0, rad(-5)),
					LeftKnee = CFrame.Angles(rad(-30), 0, 0),
					RightHip = CFrame.Angles(rad(-22), 0, rad(5)),
					RightKnee = CFrame.Angles(rad(-64), 0, 0),
					LeftShoulder = CFrame.Angles(rad(56), 0, rad(-42)),
					RightShoulder = CFrame.Angles(rad(56), 0, rad(42)),
				},
			},
			{
				t = 0.16,
				pose = {
					RootJoint = CFrame.new(0, 1.45, 0.22) * CFrame.Angles(rad(124), rad(10), rad(12)),
					Waist = CFrame.Angles(rad(26), rad(8), 0),
					Neck = CFrame.Angles(rad(-22), 0, 0),
					LeftHip = CFrame.Angles(rad(-24), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-48), 0, 0),
					RightHip = CFrame.Angles(rad(106), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-8), 0, 0),
					LeftShoulder = CFrame.Angles(rad(108), 0, rad(-48)),
					RightShoulder = CFrame.Angles(rad(80), 0, rad(44)),
					LeftElbow = CFrame.Angles(rad(26), 0, 0),
					RightElbow = CFrame.Angles(rad(26), 0, 0),
				},
			},
			{
				t = 0.36,
				pose = {
					RootJoint = CFrame.new(0, -1.60, 0.14) * CFrame.Angles(rad(82), 0, rad(8)),
					Waist = CFrame.Angles(rad(-28), 0, 0),
					Neck = CFrame.Angles(rad(-24), 0, 0),
					LeftHip = CFrame.Angles(rad(74), 0, rad(-10)),
					LeftKnee = CFrame.Angles(rad(-96), 0, 0),
					RightHip = CFrame.Angles(rad(64), 0, rad(10)),
					RightKnee = CFrame.Angles(rad(-90), 0, 0),
					LeftShoulder = CFrame.Angles(rad(52), 0, rad(-32)),
					RightShoulder = CFrame.Angles(rad(52), 0, rad(32)),
					LeftElbow = CFrame.Angles(rad(58), 0, 0),
					RightElbow = CFrame.Angles(rad(58), 0, 0),
				},
			},
			{
				t = 0.54,
				pose = {
					RootJoint = CFrame.new(0, -0.75, 0) * CFrame.Angles(rad(-30), 0, 0),
					Waist = CFrame.Angles(rad(-20), 0, 0),
					LeftHip = CFrame.Angles(rad(60), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-86), 0, 0),
					RightHip = CFrame.Angles(rad(40), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-70), 0, 0),
					LeftShoulder = CFrame.Angles(rad(54), 0, rad(-18)),
					RightShoulder = CFrame.Angles(rad(54), 0, rad(18)),
				},
			},
			{
				t = 0.68,
				pose = {},
			},
		}, elapsed)
	elseif state == "StandingTackle" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.26, -0.18) * CFrame.Angles(rad(-16), rad(-12), 0),
					Waist = CFrame.Angles(rad(-12), rad(-10), 0),
					LeftHip = CFrame.Angles(rad(-20), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-36), 0, 0),
					RightHip = CFrame.Angles(rad(70), 0, rad(5)),
					RightKnee = CFrame.Angles(rad(-12), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-28), 0, rad(-32)),
					RightShoulder = CFrame.Angles(rad(38), 0, rad(24)),
				},
			},
			{
				t = 0.18,
				pose = {
					RootJoint = CFrame.new(0, -0.44, -0.45) * CFrame.Angles(rad(-22), rad(16), 0),
					Waist = CFrame.Angles(rad(-16), rad(14), 0),
					LeftHip = CFrame.Angles(rad(-34), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-48), 0, 0),
					RightHip = CFrame.Angles(rad(84), 0, rad(4)),
					RightKnee = CFrame.Angles(rad(-6), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-38), 0, rad(-44)),
					RightShoulder = CFrame.Angles(rad(28), 0, rad(30)),
				},
			},
			{
				t = 0.42,
				pose = {
					RootJoint = CFrame.new(0, -0.14, 0) * CFrame.Angles(rad(-6), 0, 0),
					RightHip = CFrame.Angles(rad(16), 0, 0),
					RightKnee = CFrame.Angles(rad(-20), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "SlideTackle" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -1.30, 0) * CFrame.Angles(rad(42), rad(-16), rad(22)),
					Waist = CFrame.Angles(rad(-14), rad(14), rad(-10)),
					Neck = CFrame.Angles(rad(-24), 0, 0),
					RightHip = CFrame.Angles(rad(74), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-8), 0, 0),
					LeftHip = CFrame.Angles(rad(28), rad(-20), rad(-22)),
					LeftKnee = CFrame.Angles(rad(-100), 0, 0),
					LeftShoulder = CFrame.Angles(rad(16), 0, rad(-48)),
					LeftElbow = CFrame.Angles(rad(22), 0, 0),
					RightShoulder = CFrame.Angles(rad(-28), 0, rad(46)),
					RightElbow = CFrame.Angles(rad(42), 0, 0),
				},
			},
			{
				t = 0.10,
				pose = {
					RootJoint = CFrame.new(0, -1.95, -0.25) * CFrame.Angles(rad(64), rad(-20), rad(26)),
					Waist = CFrame.Angles(rad(-22), rad(18), rad(-12)),
					Neck = CFrame.Angles(rad(-34), rad(10), 0),
					RightHip = CFrame.Angles(rad(82), 0, rad(5)),
					RightKnee = CFrame.Angles(rad(-4), 0, 0),
					LeftHip = CFrame.Angles(rad(22), rad(-26), rad(-26)),
					LeftKnee = CFrame.Angles(rad(-112), 0, 0),
					LeftShoulder = CFrame.Angles(rad(12), 0, rad(-60)),
					LeftElbow = CFrame.Angles(rad(18), 0, 0),
					RightShoulder = CFrame.Angles(rad(-22), 0, rad(54)),
					RightElbow = CFrame.Angles(rad(34), 0, 0),
				},
			},
			{
				t = 0.42,
				pose = {
					RootJoint = CFrame.new(0, -2.00, -0.25) * CFrame.Angles(rad(68), rad(-16), rad(28)),
					Waist = CFrame.Angles(rad(-22), rad(16), rad(-12)),
					Neck = CFrame.Angles(rad(-30), rad(8), 0),
					RightHip = CFrame.Angles(rad(78), 0, rad(5)),
					RightKnee = CFrame.Angles(rad(-8), 0, 0),
					LeftHip = CFrame.Angles(rad(20), rad(-26), rad(-26)),
					LeftKnee = CFrame.Angles(rad(-112), 0, 0),
					LeftShoulder = CFrame.Angles(rad(14), 0, rad(-62)),
					RightShoulder = CFrame.Angles(rad(-20), 0, rad(56)),
				},
			},
		}, elapsed)
	elseif state == "Fall" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -2.05, 0) * CFrame.Angles(rad(74), 0, rad(46)),
					Waist = CFrame.Angles(rad(-20), 0, rad(-16)),
					Neck = CFrame.Angles(rad(-22), 0, 0),
					LeftHip = CFrame.Angles(rad(50), 0, rad(-12)),
					LeftKnee = CFrame.Angles(rad(-92), 0, 0),
					RightHip = CFrame.Angles(rad(64), 0, rad(12)),
					RightKnee = CFrame.Angles(rad(-80), 0, 0),
					LeftShoulder = CFrame.Angles(rad(54), 0, rad(-36)),
					RightShoulder = CFrame.Angles(rad(54), 0, rad(36)),
					LeftElbow = CFrame.Angles(rad(64), 0, 0),
					RightElbow = CFrame.Angles(rad(64), 0, 0),
				},
			},
			{
				t = 0.26,
				pose = {
					RootJoint = CFrame.new(0, -1.85, 0) * CFrame.Angles(rad(18), 0, rad(14)),
					Waist = CFrame.Angles(rad(-30), 0, 0),
					LeftHip = CFrame.Angles(rad(68), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-102), 0, 0),
					RightHip = CFrame.Angles(rad(58), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-94), 0, 0),
					LeftShoulder = CFrame.Angles(rad(70), 0, rad(-20)),
					RightShoulder = CFrame.Angles(rad(70), 0, rad(20)),
					LeftElbow = CFrame.Angles(rad(44), 0, 0),
					RightElbow = CFrame.Angles(rad(44), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "StandUp" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -1.48, 0) * CFrame.Angles(rad(-34), 0, 0),
					Waist = CFrame.Angles(rad(-22), 0, 0),
					Neck = CFrame.Angles(rad(24), 0, 0),
					LeftHip = CFrame.Angles(rad(68), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-98), 0, 0),
					RightHip = CFrame.Angles(rad(44), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-84), 0, 0),
					LeftShoulder = CFrame.Angles(rad(68), 0, rad(-16)),
					RightShoulder = CFrame.Angles(rad(68), 0, rad(16)),
					LeftElbow = CFrame.Angles(rad(26), 0, 0),
					RightElbow = CFrame.Angles(rad(26), 0, 0),
				},
			},
			{
				t = 0.20,
				pose = {
					RootJoint = CFrame.new(0, -0.58, 0) * CFrame.Angles(rad(-16), 0, 0),
					Waist = CFrame.Angles(rad(-12), 0, 0),
					Neck = CFrame.Angles(rad(12), 0, 0),
					LeftHip = CFrame.Angles(rad(38), 0, rad(-5)),
					LeftKnee = CFrame.Angles(rad(-60), 0, 0),
					RightHip = CFrame.Angles(rad(30), 0, rad(5)),
					RightKnee = CFrame.Angles(rad(-48), 0, 0),
					LeftShoulder = CFrame.Angles(rad(24), 0, rad(-12)),
					RightShoulder = CFrame.Angles(rad(24), 0, rad(12)),
				},
			},
			{
				t = 0.40,
				pose = {},
			},
		}, elapsed)
	elseif state == "Celebrate" then
		local hop = math.abs(math.sin(elapsed * 7.5))
		local sway = math.sin(elapsed * 7.5)
		return {
			RootJoint = CFrame.new(0, hop * 0.80, 0) * CFrame.Angles(rad(8 * hop), rad(sway * 12), rad(sway * 5)),
			Waist = CFrame.Angles(rad(8 * hop), rad(-sway * 8), 0),
			Neck = CFrame.Angles(rad(12), 0, 0),
			LeftHip = CFrame.Angles(rad(22 * hop), 0, rad(-6)),
			LeftKnee = CFrame.Angles(rad(-48 * hop), 0, 0),
			RightHip = CFrame.Angles(rad(22 * hop), 0, rad(6)),
			RightKnee = CFrame.Angles(rad(-48 * hop), 0, 0),
			LeftShoulder = CFrame.Angles(rad(138 + hop * 16), 0, rad(-28)),
			LeftElbow = CFrame.Angles(rad(24), 0, 0),
			RightShoulder = CFrame.Angles(rad(138 + hop * 16), 0, rad(28)),
			RightElbow = CFrame.Angles(rad(24), 0, 0),
		}
	elseif state == "GKDiveLeft" or state == "GKDiveRight" then
		local dir = if animDir ~= 0 then animDir else (if state == "GKDiveLeft" then 1 else -1)
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.32, 0) * CFrame.Angles(rad(-10), 0, rad(-34 * dir)),
					Waist = CFrame.Angles(rad(-6), 0, rad(-10 * dir)),
					LeftShoulder = CFrame.Angles(rad(106), 0, rad(-24)),
					RightShoulder = CFrame.Angles(rad(106), 0, rad(24)),
					LeftHip = CFrame.Angles(rad(20), 0, rad(-10)),
					RightHip = CFrame.Angles(rad(20), 0, rad(10)),
					LeftKnee = CFrame.Angles(rad(-40), 0, 0),
					RightKnee = CFrame.Angles(rad(-40), 0, 0),
				},
			},
			{
				t = 0.14,
				pose = {
					RootJoint = CFrame.new(0, -0.52, 0) * CFrame.Angles(rad(-6), 0, rad(-82 * dir)),
					Waist = CFrame.Angles(rad(6), 0, rad(-8 * dir)),
					Neck = CFrame.Angles(rad(12), 0, rad(22 * dir)),
					LeftShoulder = CFrame.Angles(rad(164), 0, rad(-8)),
					RightShoulder = CFrame.Angles(rad(164), 0, rad(8)),
					LeftElbow = CFrame.Angles(rad(10), 0, 0),
					RightElbow = CFrame.Angles(rad(10), 0, 0),
					LeftHip = CFrame.Angles(rad(-8), 0, rad(-5)),
					RightHip = CFrame.Angles(rad(14), 0, rad(5)),
					LeftKnee = CFrame.Angles(rad(-16), 0, 0),
					RightKnee = CFrame.Angles(rad(-24), 0, 0),
				},
			},
			{
				t = 0.44,
				pose = {
					RootJoint = CFrame.new(0, -1.98, 0) * CFrame.Angles(rad(-4), 0, rad(-86 * dir)),
					Waist = CFrame.Angles(rad(-6), 0, 0),
					Neck = CFrame.Angles(rad(14), 0, rad(26 * dir)),
					LeftShoulder = CFrame.Angles(rad(150), 0, rad(-12)),
					RightShoulder = CFrame.Angles(rad(150), 0, rad(12)),
					LeftElbow = CFrame.Angles(rad(20), 0, 0),
					RightElbow = CFrame.Angles(rad(20), 0, 0),
					LeftHip = CFrame.Angles(rad(14), 0, rad(-6)),
					RightHip = CFrame.Angles(rad(22), 0, rad(6)),
					LeftKnee = CFrame.Angles(rad(-34), 0, 0),
					RightKnee = CFrame.Angles(rad(-40), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "GKLand" then
		local dir = if animDir ~= 0 then animDir else 1
		return {
			RootJoint = CFrame.new(0, -2.02, 0) * CFrame.Angles(rad(6), 0, rad(-84 * dir)),
			Waist = CFrame.Angles(rad(-12), 0, 0),
			Neck = CFrame.Angles(rad(14), 0, rad(22 * dir)),
			LeftShoulder = CFrame.Angles(rad(114), 0, rad(-20)),
			RightShoulder = CFrame.Angles(rad(114), 0, rad(20)),
			LeftElbow = CFrame.Angles(rad(44), 0, 0),
			RightElbow = CFrame.Angles(rad(44), 0, 0),
			LeftHip = CFrame.Angles(rad(34), 0, rad(-6)),
			RightHip = CFrame.Angles(rad(42), 0, rad(6)),
			LeftKnee = CFrame.Angles(rad(-58), 0, 0),
			RightKnee = CFrame.Angles(rad(-64), 0, 0),
		}
	elseif state == "GKClear" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.08, 0) * CFrame.Angles(rad(-6), rad(-16), 0),
					Waist = CFrame.Angles(rad(-8), rad(-12), 0),
					LeftShoulder = CFrame.Angles(rad(72), 0, rad(-14)),
					RightShoulder = CFrame.Angles(rad(72), 0, rad(14)),
					LeftElbow = CFrame.Angles(rad(38), 0, 0),
					RightElbow = CFrame.Angles(rad(38), 0, 0),
					RightHip = CFrame.Angles(rad(-54), 0, rad(5)),
					RightKnee = CFrame.Angles(rad(-70), 0, 0),
				},
			},
			{
				t = 0.16,
				pose = {
					RootJoint = CFrame.new(0, 0.10, -0.18) * CFrame.Angles(rad(20), rad(22), rad(-10)),
					Waist = CFrame.Angles(rad(16), rad(20), 0),
					Neck = CFrame.Angles(rad(-10), rad(-16), 0),
					LeftHip = CFrame.Angles(rad(-20), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-10), 0, 0),
					RightHip = CFrame.Angles(rad(98), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-6), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-38), 0, rad(-48)),
					RightShoulder = CFrame.Angles(rad(48), 0, rad(40)),
				},
			},
			{
				t = 0.48,
				pose = {},
			},
		}, elapsed)
	end

	return nil
end

function ProceduralAnimator:update(dt: number, timeNow: number)
	local char = self.Character
	if not char or not char.Parent then
		return
	end

	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	local stepDt = math.clamp(dt, 1 / 240, 0.05)
	local rootPos = root.Position

	-- Track real world-space velocity for ground-locked stepping & inertia lean
	self.PrevSmoothedVel = self.SmoothedVel
	if self.LastRootPos == nil then
		self.LastRootPos = rootPos
		self.SmoothedVel = Vector3.zero
		self.FeetNeedReset = true
	else
		local delta = rootPos - self.LastRootPos
		if delta.Magnitude > 8.0 then
			-- Kickoff reset / teleport: snap feet cleanly under new position
			self.SmoothedVel = Vector3.zero
			self.PrevSmoothedVel = Vector3.zero
			self.FeetNeedReset = true
		else
			local rawHorizVel = Vector3.new(delta.X, 0, delta.Z) / stepDt
			local velAlpha = 1 - math.exp(-22 * stepDt)
			self.SmoothedVel = self.SmoothedVel:Lerp(rawHorizVel, velAlpha)
		end
		self.LastRootPos = rootPos
	end

	local animState = (char:GetAttribute("AnimState") :: string?) or "Idle"
	local isRagdolled = (char:GetAttribute("IsRagdolled") == true) or animState == "Launched" or animState == "Ragdoll"
	if isRagdolled then
		self.WasRagdolled = true
		self.FeetNeedReset = true
		local rootJoint = self.Joints["RootJoint"]
		local rootRest = self.RestC0["RootJoint"]
		if rootJoint and rootRest then
			rootJoint.C0 = rootRest
		end
		return
	end

	if self.WasRagdolled then
		self.WasRagdolled = false
		self.FeetNeedReset = true
		for _, name in JOINT_NAMES do
			self.CurrentPose[name] = ZERO_CF
		end
	end

	if self.DribbleTapTimer > 0 then
		self.DribbleTapTimer = math.max(0, self.DribbleTapTimer - stepDt)
	end

	local animStart = (char:GetAttribute("AnimStartTime") :: number?) or 0
	local animDir = (char:GetAttribute("AnimDir") :: number?) or 0
	local isSprinting = (char:GetAttribute("IsSprinting") :: boolean?) or false
	local isGK = (char:GetAttribute("IsGoalkeeper") :: boolean?) or false
	local chargeAlpha = (char:GetAttribute("ChargeAlpha") :: number?) or 0

	local elapsed = math.max(0, timeNow - animStart)
	local actionPose = buildActionPose(animState, elapsed, animDir)
	local targetPose: PoseTable
	local usingIK = false

	if actionPose then
		targetPose = actionPose
		self.FeetNeedReset = true
	else
		usingIK = true
		targetPose = self:_buildGroundedLocomotionPose(root, stepDt, timeNow, isSprinting, isGK, chargeAlpha)
	end

	-- Fast blend on IK legs so planted feet stay tightly glued to the grass
	local defaultBlendRate = if actionPose then 26 else 22
	local defaultAlpha = 1 - math.exp(-defaultBlendRate * stepDt)
	local ikLegAlpha = 1 - math.exp(-44 * stepDt)

	for _, name in JOINT_NAMES do
		local joint = self.Joints[name]
		local rest = self.RestC0[name]
		if joint and rest and joint.Enabled then
			local goalCF = targetPose[name] or ZERO_CF
			if name ~= "RootJoint" then
				goalCF = goalCF.Rotation
			end
			local curCF = self.CurrentPose[name] or ZERO_CF
			local isLegJoint = (name == "LeftHip" or name == "LeftKnee" or name == "RightHip" or name == "RightKnee")
			local blendAlpha = if usingIK and isLegJoint then ikLegAlpha else defaultAlpha
			local nextCF = curCF:Lerp(goalCF, blendAlpha)
			self.CurrentPose[name] = nextCF
			joint.C0 = rest * nextCF
		end
	end
end

return ProceduralAnimator
