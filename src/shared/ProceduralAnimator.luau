--!strict
-- Smooth procedural Motor6D animation engine + ground-locked 2-bone leg IK
-- foot-planting with world-level articulated ankles & wrists, exact lobby/pitch
-- floor-elevation sampling (zero shoe clipping on turf, walkways, tracks, or
-- raised center dais), calmer athletic stride cadence, underdamped spring-damper
-- upper-body inertia, natural one-footed running & two-footed stationary jumps,
-- multiplayer remote replication smoothing, Chest & Knee aerial ball control,
-- heavy PowerShot follow-through, GK Spread / Jump / Catch poses, and all 14
-- procedural goal celebrations.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Config = require(script.Parent.Config)

local ProceduralAnimator = {}
ProceduralAnimator.__index = ProceduralAnimator

export type JointMap = { [string]: Motor6D }
export type PoseTable = { [string]: CFrame }

type FootState = {
	Side: number,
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

local THIGH_LEN = 1.42
local SHIN_LEN = 1.38
local MAX_LEG_REACH = (THIGH_LEN + SHIN_LEN) * 0.992
-- Exact ankle-pivot-to-cleat-stud-bottom drop in CharacterBuilder.luau (0.3125) + 0.004 anti-Z-fight margin
local ANKLE_GROUND_OFFSET = 0.316

local ZERO_CF = CFrame.new()

local function rad(deg: number): number
	return math.rad(deg)
end

local function clamp01(v: number): number
	return math.clamp(v, 0, 1)
end

local function getFloorBaseY(rootPosY: number): number
	local lobbyFloorY = if Config.Lobby and Config.Lobby.Center then Config.Lobby.Center.Y else 120
	if rootPosY >= (lobbyFloorY - 20) then
		return lobbyFloorY
	end
	return 0
end

local function extractFlatYawCF(cf: CFrame): CFrame
	local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	if look.Magnitude < 0.001 then
		return CFrame.new()
	end
	return CFrame.lookAt(Vector3.zero, look.Unit).Rotation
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

-- Exact world-level ankle solver:
-- Keeps planted cleats 100% flat on the turf/lobby floor regardless of shin tilt,
-- and adds natural push-off toe extension + mid-swing clearance during steps.
local function solveAnkleOrientation(
	lowerTorsoCF: CFrame,
	hipRot: CFrame,
	kneeRot: CFrame,
	flatRootRot: CFrame,
	foot: FootState
): CFrame
	local lowerLegRot = lowerTorsoCF.Rotation * hipRot.Rotation * kneeRot.Rotation

	local pitchDeg = 0
	if foot.IsStepping then
		local t = clamp01(foot.StepProgress)
		if t < 0.35 then
			-- Toe-off plantarflexion as boot pushes off the turf
			pitchDeg = -18 * math.sin((t / 0.35) * math.pi)
		else
			-- Gentle toe-up dorsiflexion mid-swing so cleat studs clear the ground cleanly
			pitchDeg = 10 * math.sin(((t - 0.35) / 0.65) * math.pi)
		end
	end

	-- Subtle natural athletic outward toe angle (±5 deg)
	local toeOutDeg = -foot.Side * 5
	local desiredFootRot = flatRootRot * CFrame.Angles(rad(pitchDeg), rad(toeOutDeg), 0)
	return (lowerLegRot:Inverse() * desiredFootRot).Rotation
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
		StepDuration = 0.17,
		StepLiftHeight = 0.40,
	}
end

local function buildRunningJumpPose(vy: number, takeoffSide: number): PoseTable
	local side = if takeoffSide ~= 0 then takeoffSide else 1
	local riseT = math.clamp(vy / 19.0, -1, 1)

	local takeoffClimb: PoseTable = {
		RootJoint = CFrame.new(0, 0.04, 0) * CFrame.Angles(rad(5), rad(-10 * side), rad(5 * side)),
		Waist = CFrame.Angles(rad(6), rad(14 * side), rad(-3 * side)),
		Neck = CFrame.Angles(rad(6), rad(-4 * side), 0),
		LeftHip = if side > 0 then CFrame.Angles(rad(76), 0, rad(-6)) else CFrame.Angles(rad(-22), 0, rad(-5)),
		LeftKnee = if side > 0 then CFrame.Angles(rad(-96), 0, 0) else CFrame.Angles(rad(-10), 0, 0),
		LeftAnkle = if side > 0 then CFrame.Angles(rad(-12), 0, 0) else CFrame.Angles(rad(-28), 0, 0),
		RightHip = if side > 0 then CFrame.Angles(rad(-22), 0, rad(5)) else CFrame.Angles(rad(76), 0, rad(6)),
		RightKnee = if side > 0 then CFrame.Angles(rad(-10), 0, 0) else CFrame.Angles(rad(-96), 0, 0),
		RightAnkle = if side > 0 then CFrame.Angles(rad(-28), 0, 0) else CFrame.Angles(rad(-12), 0, 0),
		LeftShoulder = if side > 0 then CFrame.Angles(rad(-32), 0, rad(-22)) else CFrame.Angles(rad(74), 0, rad(-18)),
		LeftElbow = if side > 0 then CFrame.Angles(rad(52), 0, 0) else CFrame.Angles(rad(72), 0, 0),
		RightShoulder = if side > 0 then CFrame.Angles(rad(74), 0, rad(18)) else CFrame.Angles(rad(-32), 0, rad(22)),
		RightElbow = if side > 0 then CFrame.Angles(rad(72), 0, 0) else CFrame.Angles(rad(52), 0, 0),
	}

	local apexPose: PoseTable = {
		RootJoint = CFrame.new(0, -0.04, 0) * CFrame.Angles(rad(-2), rad(-5 * side), rad(3 * side)),
		Waist = CFrame.Angles(rad(2), rad(7 * side), 0),
		Neck = CFrame.Angles(rad(4), 0, 0),
		LeftHip = if side > 0 then CFrame.Angles(rad(54), 0, rad(-7)) else CFrame.Angles(rad(-4), 0, rad(-6)),
		LeftKnee = if side > 0 then CFrame.Angles(rad(-74), 0, 0) else CFrame.Angles(rad(-46), 0, 0),
		LeftAnkle = CFrame.Angles(rad(-12), 0, 0),
		RightHip = if side > 0 then CFrame.Angles(rad(-4), 0, rad(6)) else CFrame.Angles(rad(54), 0, rad(7)),
		RightKnee = if side > 0 then CFrame.Angles(rad(-46), 0, 0) else CFrame.Angles(rad(-74), 0, 0),
		RightAnkle = CFrame.Angles(rad(-12), 0, 0),
		LeftShoulder = if side > 0 then CFrame.Angles(rad(-10), 0, rad(-28)) else CFrame.Angles(rad(42), 0, rad(-26)),
		LeftElbow = CFrame.Angles(rad(58), 0, 0),
		RightShoulder = if side > 0 then CFrame.Angles(rad(42), 0, rad(26)) else CFrame.Angles(rad(-10), 0, rad(28)),
		RightElbow = CFrame.Angles(rad(58), 0, 0),
	}

	local descendPose: PoseTable = {
		RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(-8), rad(-3 * side), 0),
		Waist = CFrame.Angles(rad(-6), rad(4 * side), 0),
		Neck = CFrame.Angles(rad(6), 0, 0),
		LeftHip = if side > 0 then CFrame.Angles(rad(30), 0, rad(-5)) else CFrame.Angles(rad(14), 0, rad(-5)),
		LeftKnee = if side > 0 then CFrame.Angles(rad(-32), 0, 0) else CFrame.Angles(rad(-24), 0, 0),
		LeftAnkle = CFrame.Angles(rad(8), 0, 0),
		RightHip = if side > 0 then CFrame.Angles(rad(14), 0, rad(5)) else CFrame.Angles(rad(30), 0, rad(5)),
		RightKnee = if side > 0 then CFrame.Angles(rad(-24), 0, 0) else CFrame.Angles(rad(-32), 0, 0),
		RightAnkle = CFrame.Angles(rad(8), 0, 0),
		LeftShoulder = CFrame.Angles(rad(12), 0, rad(-24)),
		LeftElbow = CFrame.Angles(rad(46), 0, 0),
		RightShoulder = CFrame.Angles(rad(12), 0, rad(24)),
		RightElbow = CFrame.Angles(rad(46), 0, 0),
	}

	if riseT >= 0 then
		return lerpPose(apexPose, takeoffClimb, math.pow(riseT, 0.75))
	else
		return lerpPose(apexPose, descendPose, math.pow(-riseT, 0.85))
	end
end

local function buildStandingJumpPose(vy: number): PoseTable
	local riseT = math.clamp(vy / 20.0, -1, 1)

	local takeoffClimb: PoseTable = {
		RootJoint = CFrame.new(0, 0.05, 0) * CFrame.Angles(rad(5), 0, 0),
		Waist = CFrame.Angles(rad(7), 0, 0),
		Neck = CFrame.Angles(rad(10), 0, 0),
		LeftHip = CFrame.Angles(rad(-6), 0, rad(-5)),
		LeftKnee = CFrame.Angles(rad(-14), 0, 0),
		LeftAnkle = CFrame.Angles(rad(-24), 0, 0),
		RightHip = CFrame.Angles(rad(-3), 0, rad(5)),
		RightKnee = CFrame.Angles(rad(-16), 0, 0),
		RightAnkle = CFrame.Angles(rad(-24), 0, 0),
		LeftShoulder = CFrame.Angles(rad(82), 0, rad(-18)),
		LeftElbow = CFrame.Angles(rad(58), 0, 0),
		RightShoulder = CFrame.Angles(rad(76), 0, rad(18)),
		RightElbow = CFrame.Angles(rad(58), 0, 0),
	}

	local apexPose: PoseTable = {
		RootJoint = CFrame.new(0, -0.04, 0) * CFrame.Angles(rad(-2), 0, 0),
		Waist = CFrame.Angles(rad(2), 0, 0),
		Neck = CFrame.Angles(rad(6), 0, 0),
		LeftHip = CFrame.Angles(rad(30), 0, rad(-7)),
		LeftKnee = CFrame.Angles(rad(-60), 0, 0),
		LeftAnkle = CFrame.Angles(rad(-10), 0, 0),
		RightHip = CFrame.Angles(rad(24), 0, rad(7)),
		RightKnee = CFrame.Angles(rad(-52), 0, 0),
		RightAnkle = CFrame.Angles(rad(-10), 0, 0),
		LeftShoulder = CFrame.Angles(rad(34), 0, rad(-34)),
		LeftElbow = CFrame.Angles(rad(64), 0, 0),
		RightShoulder = CFrame.Angles(rad(30), 0, rad(34)),
		RightElbow = CFrame.Angles(rad(64), 0, 0),
	}

	local descendPose: PoseTable = {
		RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(-6), 0, 0),
		Waist = CFrame.Angles(rad(-6), 0, 0),
		Neck = CFrame.Angles(rad(6), 0, 0),
		LeftHip = CFrame.Angles(rad(16), 0, rad(-6)),
		LeftKnee = CFrame.Angles(rad(-24), 0, 0),
		LeftAnkle = CFrame.Angles(rad(10), 0, 0),
		RightHip = CFrame.Angles(rad(12), 0, rad(6)),
		RightKnee = CFrame.Angles(rad(-20), 0, 0),
		RightAnkle = CFrame.Angles(rad(10), 0, 0),
		LeftShoulder = CFrame.Angles(rad(14), 0, rad(-26)),
		LeftElbow = CFrame.Angles(rad(48), 0, 0),
		RightShoulder = CFrame.Angles(rad(14), 0, rad(26)),
		RightElbow = CFrame.Angles(rad(48), 0, 0),
	}

	if riseT >= 0 then
		return lerpPose(apexPose, takeoffClimb, math.pow(riseT, 0.75))
	else
		return lerpPose(apexPose, descendPose, math.pow(-riseT, 0.85))
	end
end

-- Helper for intuitive shoulder orientation:
-- First pitches/abducts the upper arm cleanly via Rx(pitch) * Rz(roll),
-- then applies bone-axis internal/external twist Ry(twist) where:
--   RightShoulder: +twist rotates bent forearm INWARD across chest/face
--   LeftShoulder:  -twist rotates bent forearm INWARD across chest/face
local function shoulderCF(pitchDeg: number, rollDeg: number, twistDeg: number): CFrame
	return CFrame.Angles(rad(pitchDeg), 0, rad(rollDeg)) * CFrame.Angles(0, rad(twistDeg), 0)
end

-- All 14 Goal Celebrations (Free, Common, Rare, Epic & Legendary) with grounded flat ankles
local function buildCelebrationPose(celebrationId: string, elapsed: number): PoseTable
	if celebrationId == "cel_arms_wide" then
		local entry = clamp01(elapsed / 0.24)
		local ease = entry * entry * (3 - 2 * entry)
		local bank = math.sin(elapsed * 3.4)
		local stride = math.sin(elapsed * 7.2)
		local lHip = stride * 26
		local lKnee = -18 - math.max(0, -stride) * 32
		local rHip = -stride * 26
		local rKnee = -18 - math.max(0, stride) * 32
		return lerpPose({}, {
			RootJoint = CFrame.new(0, -0.06 + math.abs(stride) * 0.12, 0)
				* CFrame.Angles(rad(-18), rad(bank * 10), rad(bank * 15)),
			Waist = CFrame.Angles(rad(-8), rad(-bank * 6), rad(bank * 8)),
			Neck = CFrame.Angles(rad(22), 0, rad(-bank * 10)),
			LeftHip = CFrame.Angles(rad(lHip), 0, rad(-6)),
			LeftKnee = CFrame.Angles(rad(lKnee), 0, 0),
			LeftAnkle = CFrame.Angles(rad(-(lHip + lKnee) * 0.45), 0, 0),
			RightHip = CFrame.Angles(rad(rHip), 0, rad(6)),
			RightKnee = CFrame.Angles(rad(rKnee), 0, 0),
			RightAnkle = CFrame.Angles(rad(-(rHip + rKnee) * 0.45), 0, 0),
			LeftShoulder = shoulderCF(-14, -88, -10),
			LeftElbow = CFrame.Angles(rad(10), 0, 0),
			RightShoulder = shoulderCF(-14, 88, 10),
			RightElbow = CFrame.Angles(rad(10), 0, 0),
		}, ease)
	elseif celebrationId == "cel_point_sky" then
		local raise = clamp01(elapsed / 0.34)
		local ease = raise * raise * (3 - 2 * raise)
		local sway = math.sin(math.max(0, elapsed - 0.20) * 2.8)
		local pulse = math.sin(math.max(0, elapsed - 0.20) * 5.6) * 0.5 + 0.5
		return lerpPose({
			RootJoint = CFrame.new(0, -0.06, 0) * CFrame.Angles(rad(-4), 0, 0),
			LeftHip = CFrame.Angles(rad(12), 0, rad(-6)),
			LeftKnee = CFrame.Angles(rad(-18), 0, 0),
			LeftAnkle = CFrame.Angles(rad(10), 0, rad(6)),
			RightHip = CFrame.Angles(rad(-8), 0, rad(6)),
			RightKnee = CFrame.Angles(rad(-14), 0, 0),
			RightAnkle = CFrame.Angles(rad(26), 0, rad(-6)),
			LeftShoulder = shoulderCF(26, -18, 0),
			LeftElbow = CFrame.Angles(rad(42), 0, 0),
			RightShoulder = shoulderCF(26, 18, 0),
			RightElbow = CFrame.Angles(rad(42), 0, 0),
		}, {
			RootJoint = CFrame.new(0, -0.04 + pulse * 0.04, 0) * CFrame.Angles(rad(4), rad(sway * 6), rad(sway * 2)),
			Waist = CFrame.Angles(rad(11 + pulse * 3), rad(-sway * 4), 0),
			Neck = CFrame.Angles(rad(24), rad(sway * 4), 0),
			LeftHip = CFrame.Angles(rad(16), 0, rad(-7)),
			LeftKnee = CFrame.Angles(rad(-20), 0, 0),
			LeftAnkle = CFrame.Angles(rad(0), 0, rad(7)),
			RightHip = CFrame.Angles(rad(-12), 0, rad(7)),
			RightKnee = CFrame.Angles(rad(-16), 0, 0),
			RightAnkle = CFrame.Angles(rad(24), 0, rad(-7)),
			LeftShoulder = shoulderCF(162 + pulse * 6, -12, 0),
			LeftElbow = CFrame.Angles(rad(8), 0, 0),
			RightShoulder = shoulderCF(162 + pulse * 6, 12, 0),
			RightElbow = CFrame.Angles(rad(8), 0, 0),
		}, ease)
	elseif celebrationId == "cel_knee_slide" then
		local pump = math.sin(math.max(0, elapsed - 0.34) * 7.5)
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.22, -0.10) * CFrame.Angles(rad(-14), 0, 0),
					Waist = CFrame.Angles(rad(-8), 0, 0),
					LeftHip = CFrame.Angles(rad(34), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-52), 0, 0),
					LeftAnkle = CFrame.Angles(rad(24), 0, 0),
					RightHip = CFrame.Angles(rad(26), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-46), 0, 0),
					RightAnkle = CFrame.Angles(rad(24), 0, 0),
					LeftShoulder = shoulderCF(-22, -32, 0),
					LeftElbow = CFrame.Angles(rad(38), 0, 0),
					RightShoulder = shoulderCF(-22, 32, 0),
					RightElbow = CFrame.Angles(rad(38), 0, 0),
				},
			},
			{
				t = 0.24,
				pose = {
					RootJoint = CFrame.new(0, -1.66, -0.14) * CFrame.Angles(rad(16), 0, 0),
					Waist = CFrame.Angles(rad(14), 0, 0),
					Neck = CFrame.Angles(rad(12), 0, 0),
					LeftHip = CFrame.Angles(rad(14), 0, rad(-11)),
					LeftKnee = CFrame.Angles(rad(-114), 0, 0),
					LeftAnkle = CFrame.Angles(rad(-26), 0, 0),
					RightHip = CFrame.Angles(rad(14), 0, rad(11)),
					RightKnee = CFrame.Angles(rad(-114), 0, 0),
					RightAnkle = CFrame.Angles(rad(-26), 0, 0),
					LeftShoulder = shoulderCF(46, -54, -18),
					LeftElbow = CFrame.Angles(rad(86), 0, 0),
					RightShoulder = shoulderCF(46, 54, 18),
					RightElbow = CFrame.Angles(rad(86), 0, 0),
				},
			},
			{
				t = 0.52,
				pose = {
					RootJoint = CFrame.new(0, -1.70, -0.16) * CFrame.Angles(rad(18), rad(pump * 5), 0),
					Waist = CFrame.Angles(rad(16 + pump * 4), 0, 0),
					Neck = CFrame.Angles(rad(14), 0, 0),
					LeftHip = CFrame.Angles(rad(14), 0, rad(-12)),
					LeftKnee = CFrame.Angles(rad(-115), 0, 0),
					LeftAnkle = CFrame.Angles(rad(-28), 0, 0),
					RightHip = CFrame.Angles(rad(14), 0, rad(12)),
					RightKnee = CFrame.Angles(rad(-115), 0, 0),
					RightAnkle = CFrame.Angles(rad(-28), 0, 0),
					LeftShoulder = shoulderCF(48 + pump * 14, -56, -18),
					LeftElbow = CFrame.Angles(rad(92 - pump * 10), 0, 0),
					RightShoulder = shoulderCF(48 + pump * 14, 56, 18),
					RightElbow = CFrame.Angles(rad(92 - pump * 10), 0, 0),
				},
			},
		}, elapsed)
	elseif celebrationId == "cel_shush" then
		local entry = clamp01(elapsed / 0.28)
		local ease = entry * entry * (3 - 2 * entry)
		local sway = math.sin(math.max(0, elapsed - 0.16) * 2.5)
		local breathe = math.sin(elapsed * 4.2) * 0.02
		return lerpPose({
			RootJoint = CFrame.new(0, -0.06, 0),
			LeftHip = CFrame.Angles(rad(10), 0, rad(-6)),
			LeftKnee = CFrame.Angles(rad(-16), 0, 0),
			LeftAnkle = CFrame.Angles(rad(6), 0, rad(6)),
			RightHip = CFrame.Angles(rad(-8), 0, rad(6)),
			RightKnee = CFrame.Angles(rad(-14), 0, 0),
			RightAnkle = CFrame.Angles(rad(22), 0, rad(-6)),
			LeftShoulder = shoulderCF(-6, -14, 0),
			LeftElbow = CFrame.Angles(rad(20), 0, 0),
			RightShoulder = shoulderCF(24, 12, 20),
			RightElbow = CFrame.Angles(rad(48), 0, 0),
		}, {
			RootJoint = CFrame.new(0, -0.06 + breathe, 0)
				* CFrame.Angles(rad(-3), rad(sway * 8 - 6), rad(sway * 3)),
			Waist = CFrame.Angles(rad(-2), rad(8 + sway * 5), 0),
			Neck = CFrame.Angles(rad(3), rad(-6 + sway * 12), rad(sway * 4)),
			LeftHip = CFrame.Angles(rad(14), 0, rad(-8)),
			LeftKnee = CFrame.Angles(rad(-18), 0, 0),
			LeftAnkle = CFrame.Angles(rad(7), 0, rad(8)),
			RightHip = CFrame.Angles(rad(-10), 0, rad(8)),
			RightKnee = CFrame.Angles(rad(-16), 0, 0),
			RightAnkle = CFrame.Angles(rad(29), 0, rad(-8)),
			LeftShoulder = shoulderCF(-8 - sway * 5, -16, -12),
			LeftElbow = CFrame.Angles(rad(24), 0, 0),
			RightShoulder = shoulderCF(86, 10, 58),
			RightElbow = CFrame.Angles(rad(122), 0, 0),
		}, ease)
	elseif celebrationId == "cel_calma" then
		local entry = clamp01(elapsed / 0.24)
		local ease = entry * entry * (3 - 2 * entry)
		local press = math.sin(math.max(0, elapsed - 0.12) * 5.0)
		local downPush = press * 0.5 + 0.5
		local look = math.sin(elapsed * 2.0)
		local kneeAngle = -22 - downPush * 8
		local ankleCounter = -( -4 + 14 + kneeAngle )
		return lerpPose({
			RootJoint = CFrame.new(0, -0.08, 0),
			LeftShoulder = shoulderCF(22, -14, -12),
			RightShoulder = shoulderCF(22, 14, 12),
			LeftElbow = CFrame.Angles(rad(36), 0, 0),
			RightElbow = CFrame.Angles(rad(36), 0, 0),
		}, {
			RootJoint = CFrame.new(0, -0.10 - downPush * 0.08, 0) * CFrame.Angles(rad(-4), rad(look * 8), 0),
			Waist = CFrame.Angles(rad(-4), rad(-look * 4), 0),
			Neck = CFrame.Angles(rad(5 - downPush * 5), rad(look * 6), 0),
			LeftHip = CFrame.Angles(rad(14), 0, rad(-11)),
			LeftKnee = CFrame.Angles(rad(kneeAngle), 0, 0),
			LeftAnkle = CFrame.Angles(rad(ankleCounter), 0, rad(11)),
			RightHip = CFrame.Angles(rad(14), 0, rad(11)),
			RightKnee = CFrame.Angles(rad(kneeAngle), 0, 0),
			RightAnkle = CFrame.Angles(rad(ankleCounter), 0, rad(-11)),
			LeftShoulder = shoulderCF(50 + press * 18, -12, -26),
			LeftElbow = CFrame.Angles(rad(58 - press * 20), 0, 0),
			RightShoulder = shoulderCF(50 + press * 18, 12, 26),
			RightElbow = CFrame.Angles(rad(58 - press * 20), 0, 0),
		}, ease)
	elseif celebrationId == "cel_cold" then
		local entry = clamp01(elapsed / 0.24)
		local ease = entry * entry * (3 - 2 * entry)
		local rub = math.sin(math.max(0, elapsed - 0.14) * 8.5)
		local sway = math.sin(elapsed * 2.6)
		return lerpPose({
			RootJoint = CFrame.new(0, -0.08, 0),
			LeftShoulder = shoulderCF(18, 6, -24),
			LeftElbow = CFrame.Angles(rad(46), 0, 0),
			RightShoulder = shoulderCF(20, -6, 24),
			RightElbow = CFrame.Angles(rad(46), 0, 0),
		}, {
			RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(-6), rad(sway * 9), rad(sway * 3)),
			Waist = CFrame.Angles(rad(-7), rad(rub * 4 - sway * 4), 0),
			Neck = CFrame.Angles(rad(8), rad(-sway * 6), rad(rub * 2)),
			LeftHip = CFrame.Angles(rad(14), 0, rad(-10)),
			LeftKnee = CFrame.Angles(rad(-20), 0, 0),
			LeftAnkle = CFrame.Angles(rad(12), 0, rad(10)),
			RightHip = CFrame.Angles(rad(8), 0, rad(10)),
			RightKnee = CFrame.Angles(rad(-18), 0, 0),
			RightAnkle = CFrame.Angles(rad(16), 0, rad(-10)),
			LeftShoulder = shoulderCF(33 - rub * 6, 18, -68),
			LeftElbow = CFrame.Angles(rad(106 - rub * 8), 0, 0),
			RightShoulder = shoulderCF(42 + rub * 6, -15, 68),
			RightElbow = CFrame.Angles(rad(104 + rub * 8), 0, 0),
		}, ease)
	elseif celebrationId == "cel_shuffle" then
		local beat = elapsed * 8.6
		local s = math.sin(beat)
		local c = math.cos(beat)
		local hop = math.abs(s)
		local lHip = 36 * math.max(0, s) - 16 * math.max(0, -s)
		local lKnee = -22 - math.max(0, s) * 58
		local rHip = 36 * math.max(0, -s) - 16 * math.max(0, s)
		local rKnee = -22 - math.max(0, -s) * 58
		return {
			RootJoint = CFrame.new(0, -0.08 + hop * 0.22, 0) * CFrame.Angles(rad(-5), rad(s * 22), rad(c * 6)),
			Waist = CFrame.Angles(rad(4), rad(-s * 16), rad(-c * 5)),
			Neck = CFrame.Angles(rad(5), rad(s * 9), 0),
			LeftHip = CFrame.Angles(rad(lHip), rad(s * 10), rad(-12 - hop * 7)),
			LeftKnee = CFrame.Angles(rad(lKnee), 0, 0),
			LeftAnkle = CFrame.Angles(rad(-(lHip + lKnee) * 0.55), 0, rad(10)),
			RightHip = CFrame.Angles(rad(rHip), rad(-s * 10), rad(12 + hop * 7)),
			RightKnee = CFrame.Angles(rad(rKnee), 0, 0),
			RightAnkle = CFrame.Angles(rad(-(rHip + rKnee) * 0.55), 0, rad(-10)),
			LeftShoulder = shoulderCF(38 - s * 34, -22, -22),
			LeftElbow = CFrame.Angles(rad(84 + c * 16), 0, 0),
			RightShoulder = shoulderCF(38 + s * 34, 22, 22),
			RightElbow = CFrame.Angles(rad(84 - c * 16), 0, 0),
		}
	elseif celebrationId == "cel_siuu" or celebrationId == "cel_shockwave_siuu" then
		local isShockwave = (celebrationId == "cel_shockwave_siuu")
		local peakY = if isShockwave then 1.98 else 1.72
		local landDip = if isShockwave then -0.40 else -0.28
		local holdBreathe = math.sin(math.max(0, elapsed - 0.90) * 4.5) * 0.03

		if elapsed < 0.22 then
			local u = elapsed / 0.22
			local ease = u * u * (3 - 2 * u)
			return lerpPose({
				RootJoint = CFrame.new(0, -0.08, 0),
			}, {
				RootJoint = CFrame.new(0, -0.38, 0) * CFrame.Angles(rad(-18), 0, 0),
				Waist = CFrame.Angles(rad(-12), 0, 0),
				LeftHip = CFrame.Angles(rad(46), 0, rad(-8)),
				LeftKnee = CFrame.Angles(rad(-74), 0, 0),
				LeftAnkle = CFrame.Angles(rad(46), 0, rad(8)),
				RightHip = CFrame.Angles(rad(46), 0, rad(8)),
				RightKnee = CFrame.Angles(rad(-74), 0, 0),
				RightAnkle = CFrame.Angles(rad(46), 0, rad(-8)),
				LeftShoulder = CFrame.Angles(rad(-36), 0, rad(-22)),
				LeftElbow = CFrame.Angles(rad(44), 0, 0),
				RightShoulder = CFrame.Angles(rad(-36), 0, rad(22)),
				RightElbow = CFrame.Angles(rad(44), 0, 0),
			}, ease)
		elseif elapsed < 0.78 then
			local u = (elapsed - 0.22) / 0.56
			local arcY = -0.30 + math.sin(u * math.pi) * (peakY + 0.30)
			local spinYaw = u * 180
			local flare = clamp01((u - 0.55) / 0.45)
			return {
				RootJoint = CFrame.new(0, arcY, 0) * CFrame.Angles(rad(8 - flare * 4), rad(spinYaw), 0),
				Waist = CFrame.Angles(rad(8 + flare * 6), 0, 0),
				Neck = CFrame.Angles(rad(10), 0, 0),
				LeftHip = CFrame.Angles(rad(18 * (1 - flare) + 12 * flare), 0, rad(-6 - flare * 16)),
				LeftKnee = CFrame.Angles(rad(-42 * (1 - flare) - 24 * flare), 0, 0),
				LeftAnkle = CFrame.Angles(rad(-14 * (1 - flare) + 8 * flare), 0, rad(6 + flare * 16)),
				RightHip = CFrame.Angles(rad(18 * (1 - flare) + 12 * flare), 0, rad(6 + flare * 16)),
				RightKnee = CFrame.Angles(rad(-42 * (1 - flare) - 24 * flare), 0, 0),
				RightAnkle = CFrame.Angles(rad(-14 * (1 - flare) + 8 * flare), 0, rad(-6 - flare * 16)),
				LeftShoulder = CFrame.Angles(rad(124 * (1 - flare) - 20 * flare), 0, rad(-18 - flare * 32)),
				LeftElbow = CFrame.Angles(rad(68 * (1 - flare) + 14 * flare), 0, 0),
				RightShoulder = CFrame.Angles(rad(124 * (1 - flare) - 20 * flare), 0, rad(18 + flare * 32)),
				RightElbow = CFrame.Angles(rad(68 * (1 - flare) + 14 * flare), 0, 0),
			}
		else
			local landT = clamp01((elapsed - 0.78) / 0.24)
			local settle = landT * landT * (3 - 2 * landT)
			local yPos = landDip + (0.10 + holdBreathe) * settle
			local hipP = 22 - 8 * settle
			local kneeP = -42 + 16 * settle
			local ankleP = -(6 + hipP + kneeP)
			return {
				RootJoint = CFrame.new(0, yPos, 0) * CFrame.Angles(rad(6), rad(180), 0),
				Waist = CFrame.Angles(rad(14), 0, 0),
				Neck = CFrame.Angles(rad(16), 0, 0),
				LeftHip = CFrame.Angles(rad(hipP), 0, rad(-24)),
				LeftKnee = CFrame.Angles(rad(kneeP), 0, 0),
				LeftAnkle = CFrame.Angles(rad(ankleP), 0, rad(24)),
				RightHip = CFrame.Angles(rad(hipP), 0, rad(24)),
				RightKnee = CFrame.Angles(rad(kneeP), 0, 0),
				RightAnkle = CFrame.Angles(rad(ankleP), 0, rad(-24)),
				LeftShoulder = CFrame.Angles(rad(-26), 0, rad(-48)),
				LeftElbow = CFrame.Angles(rad(14), 0, 0),
				RightShoulder = CFrame.Angles(rad(-26), 0, rad(48)),
				RightElbow = CFrame.Angles(rad(14), 0, 0),
			}
		end
	elseif celebrationId == "cel_backflip" or celebrationId == "cel_firework_backflip" then
		local isFirework = (celebrationId == "cel_firework_backflip")
		local peakY = if isFirework then 2.55 else 2.30

		if elapsed < 0.22 then
			local u = elapsed / 0.22
			local ease = u * u * (3 - 2 * u)
			return lerpPose({}, {
				RootJoint = CFrame.new(0, -0.52, 0) * CFrame.Angles(rad(-22), 0, 0),
				Waist = CFrame.Angles(rad(-16), 0, 0),
				Neck = CFrame.Angles(rad(18), 0, 0),
				LeftHip = CFrame.Angles(rad(56), 0, rad(-8)),
				LeftKnee = CFrame.Angles(rad(-84), 0, 0),
				LeftAnkle = CFrame.Angles(rad(50), 0, rad(8)),
				RightHip = CFrame.Angles(rad(56), 0, rad(8)),
				RightKnee = CFrame.Angles(rad(-84), 0, 0),
				RightAnkle = CFrame.Angles(rad(50), 0, rad(-8)),
				LeftShoulder = CFrame.Angles(rad(-48), 0, rad(-20)),
				LeftElbow = CFrame.Angles(rad(26), 0, 0),
				RightShoulder = CFrame.Angles(rad(-48), 0, rad(20)),
				RightElbow = CFrame.Angles(rad(26), 0, 0),
			}, ease)
		elseif elapsed < 0.88 then
			local u = (elapsed - 0.22) / 0.66
			local arcY = -0.26 + math.sin(u * math.pi) * (peakY + 0.26)
			local tuck = math.sin(u * math.pi)
			local flipDeg = u * 360
			return {
				RootJoint = CFrame.new(0, arcY, 0) * CFrame.Angles(rad(flipDeg), 0, 0),
				Waist = CFrame.Angles(rad(-18 * tuck), 0, 0),
				Neck = CFrame.Angles(rad(16 * tuck), 0, 0),
				LeftHip = CFrame.Angles(rad(92 * tuck + 14 * (1 - tuck)), 0, rad(-8)),
				LeftKnee = CFrame.Angles(rad(-118 * tuck - 20 * (1 - tuck)), 0, 0),
				LeftAnkle = CFrame.Angles(rad(-24 * tuck), 0, 0),
				RightHip = CFrame.Angles(rad(92 * tuck + 14 * (1 - tuck)), 0, rad(8)),
				RightKnee = CFrame.Angles(rad(-118 * tuck - 20 * (1 - tuck)), 0, 0),
				RightAnkle = CFrame.Angles(rad(-24 * tuck), 0, 0),
				LeftShoulder = CFrame.Angles(rad(132 * tuck + 28 * (1 - tuck)), 0, rad(-24)),
				LeftElbow = CFrame.Angles(rad(82 * tuck + 20 * (1 - tuck)), 0, 0),
				RightShoulder = CFrame.Angles(rad(132 * tuck + 28 * (1 - tuck)), 0, rad(24)),
				RightElbow = CFrame.Angles(rad(82 * tuck + 20 * (1 - tuck)), 0, 0),
			}
		else
			local postT = elapsed - 0.88
			local victoryPump = math.sin(math.max(0, postT - 0.30) * 6.5) * 8
			return evalSequence({
				{
					t = 0.0,
					pose = {
						RootJoint = CFrame.new(0, -0.44, 0) * CFrame.Angles(rad(-16), 0, 0),
						Waist = CFrame.Angles(rad(-10), 0, 0),
						LeftHip = CFrame.Angles(rad(44), 0, rad(-12)),
						LeftKnee = CFrame.Angles(rad(-68), 0, 0),
						LeftAnkle = CFrame.Angles(rad(40), 0, rad(12)),
						RightHip = CFrame.Angles(rad(44), 0, rad(12)),
						RightKnee = CFrame.Angles(rad(-68), 0, 0),
						RightAnkle = CFrame.Angles(rad(40), 0, rad(-12)),
						LeftShoulder = CFrame.Angles(rad(22), 0, rad(-58)),
						RightShoulder = CFrame.Angles(rad(22), 0, rad(58)),
					},
				},
				{
					t = 0.30,
					pose = {
						RootJoint = CFrame.new(0, -0.02, 0) * CFrame.Angles(rad(6), 0, 0),
						Waist = CFrame.Angles(rad(8), 0, 0),
						Neck = CFrame.Angles(rad(14), 0, 0),
						LeftHip = CFrame.Angles(rad(8), 0, rad(-10)),
						LeftKnee = CFrame.Angles(rad(-14), 0, 0),
						LeftAnkle = CFrame.Angles(rad(0), 0, rad(10)),
						RightHip = CFrame.Angles(rad(8), 0, rad(10)),
						RightKnee = CFrame.Angles(rad(-14), 0, 0),
						RightAnkle = CFrame.Angles(rad(0), 0, rad(-10)),
						LeftShoulder = CFrame.Angles(rad(148 + victoryPump), 0, rad(-28)),
						LeftElbow = CFrame.Angles(rad(22), 0, 0),
						RightShoulder = CFrame.Angles(rad(148 + victoryPump), 0, rad(28)),
						RightElbow = CFrame.Angles(rad(22), 0, 0),
					},
				},
			}, postT)
		end
	elseif celebrationId == "cel_meditation" then
		local breathe = math.sin(math.max(0, elapsed - 0.35) * 2.8)
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.40, 0),
					LeftHip = CFrame.Angles(rad(36), 0, rad(-14)),
					LeftKnee = CFrame.Angles(rad(-56), 0, 0),
					LeftAnkle = CFrame.Angles(rad(20), 0, rad(14)),
					RightHip = CFrame.Angles(rad(36), 0, rad(14)),
					RightKnee = CFrame.Angles(rad(-56), 0, 0),
					RightAnkle = CFrame.Angles(rad(20), 0, rad(-14)),
				},
			},
			{
				t = 0.36,
				pose = {
					RootJoint = CFrame.new(0, -1.64 + breathe * 0.025, 0),
					Waist = CFrame.Angles(rad(2 + breathe * 2), 0, 0),
					Neck = CFrame.Angles(rad(-4), 0, 0),
					LeftHip = CFrame.Angles(rad(76), rad(34), rad(-40)),
					LeftKnee = CFrame.Angles(rad(-118), 0, 0),
					LeftAnkle = CFrame.Angles(rad(-18), 0, 0),
					RightHip = CFrame.Angles(rad(76), rad(-34), rad(40)),
					RightKnee = CFrame.Angles(rad(-118), 0, 0),
					RightAnkle = CFrame.Angles(rad(-18), 0, 0),
					LeftShoulder = shoulderCF(32, -34, -8),
					LeftElbow = CFrame.Angles(rad(48), 0, 0),
					RightShoulder = shoulderCF(32, 34, 8),
					RightElbow = CFrame.Angles(rad(48), 0, 0),
				},
			},
		}, elapsed)
	elseif celebrationId == "cel_crown_throne" then
		local breathe = math.sin(math.max(0, elapsed - 0.90) * 3.6) * 3
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.22, 0) * CFrame.Angles(rad(-6), 0, 0),
					LeftHip = CFrame.Angles(rad(34), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-48), 0, 0),
					LeftAnkle = CFrame.Angles(rad(20), 0, rad(6)),
					RightHip = CFrame.Angles(rad(-6), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-42), 0, 0),
					RightAnkle = CFrame.Angles(rad(-10), 0, 0),
				},
			},
			{
				t = 0.34,
				pose = {
					RootJoint = CFrame.new(0, -1.04, 0) * CFrame.Angles(rad(-4), 0, 0),
					Waist = CFrame.Angles(rad(4), 0, 0),
					Neck = CFrame.Angles(rad(-10), 0, 0),
					LeftHip = CFrame.Angles(rad(82), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-94), 0, 0),
					LeftAnkle = CFrame.Angles(rad(16), 0, rad(8)),
					RightHip = CFrame.Angles(rad(-12), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-104), 0, 0),
					RightAnkle = CFrame.Angles(rad(-24), 0, 0),
					LeftShoulder = shoulderCF(128, -22, -46),
					LeftElbow = CFrame.Angles(rad(104), 0, 0),
					RightShoulder = shoulderCF(128, 22, 46),
					RightElbow = CFrame.Angles(rad(104), 0, 0),
				},
			},
			{
				t = 0.78,
				pose = {
					RootJoint = CFrame.new(0, -1.04, 0) * CFrame.Angles(rad(4), 0, 0),
					Waist = CFrame.Angles(rad(10), 0, 0),
					Neck = CFrame.Angles(rad(14), 0, 0),
					LeftHip = CFrame.Angles(rad(82), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-94), 0, 0),
					LeftAnkle = CFrame.Angles(rad(8), 0, rad(8)),
					RightHip = CFrame.Angles(rad(-12), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-104), 0, 0),
					RightAnkle = CFrame.Angles(rad(-24), 0, 0),
					LeftShoulder = shoulderCF(124, -22, -44),
					LeftElbow = CFrame.Angles(rad(100), 0, 0),
					RightShoulder = shoulderCF(124, 22, 44),
					RightElbow = CFrame.Angles(rad(100), 0, 0),
				},
			},
			{
				t = 1.15,
				pose = {
					RootJoint = CFrame.new(0, -1.02, 0) * CFrame.Angles(rad(6), 0, 0),
					Waist = CFrame.Angles(rad(12), 0, 0),
					Neck = CFrame.Angles(rad(16), 0, 0),
					LeftHip = CFrame.Angles(rad(82), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-94), 0, 0),
					LeftAnkle = CFrame.Angles(rad(6), 0, rad(8)),
					RightHip = CFrame.Angles(rad(-12), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-104), 0, 0),
					RightAnkle = CFrame.Angles(rad(-24), 0, 0),
					LeftShoulder = CFrame.Angles(rad(48 + breathe), 0, rad(-66)),
					LeftElbow = CFrame.Angles(rad(26), 0, 0),
					RightShoulder = CFrame.Angles(rad(48 + breathe), 0, rad(66)),
					RightElbow = CFrame.Angles(rad(26), 0, 0),
				},
			},
		}, elapsed)
	end

	-- Default Hop (cel_default_hop)
	local hop = math.abs(math.sin(elapsed * 7.5))
	local sway = math.sin(elapsed * 7.5)
	return {
		RootJoint = CFrame.new(0, hop * 0.80, 0) * CFrame.Angles(rad(8 * hop), rad(sway * 12), rad(sway * 5)),
		Waist = CFrame.Angles(rad(8 * hop), rad(-sway * 8), 0),
		Neck = CFrame.Angles(rad(12), 0, 0),
		LeftHip = CFrame.Angles(rad(22 * hop), 0, rad(-6)),
		LeftKnee = CFrame.Angles(rad(-48 * hop), 0, 0),
		LeftAnkle = CFrame.Angles(rad(-16 * hop), 0, rad(6)),
		RightHip = CFrame.Angles(rad(22 * hop), 0, rad(6)),
		RightKnee = CFrame.Angles(rad(-48 * hop), 0, 0),
		RightAnkle = CFrame.Angles(rad(-16 * hop), 0, rad(-6)),
		LeftShoulder = CFrame.Angles(rad(138 + hop * 16), 0, rad(-28)),
		LeftElbow = CFrame.Angles(rad(24), 0, 0),
		RightShoulder = CFrame.Angles(rad(138 + hop * 16), 0, rad(28)),
		RightElbow = CFrame.Angles(rad(24), 0, 0),
	}
end

function ProceduralAnimator.new(character: Model)
	local self = setmetatable({}, ProceduralAnimator)
	self.Character = character
	self.Joints = {} :: JointMap
	self.RestC0 = {} :: PoseTable
	self.CurrentPose = {} :: PoseTable
	self.JointCount = 0
	self.WasRagdolled = false
	self.WasAirborne = false
	self.LandingDip = 0
	self.GKSpreadAlpha = 0
	self.FeetNeedReset = true
	self.DribbleTapTimer = 0
	self.DribbleFootSide = 1

	self.LastRootPos = nil :: Vector3?
	self.LastFloorY = 0
	self.SmoothedSurfaceDelta = 0
	self.TimeSincePosChange = 0
	self.SmoothedVel = Vector3.zero
	self.PrevSmoothedVel = Vector3.zero
	self.SmoothedVelY = 0
	self.SpringLeanPitch = 0
	self.SpringLeanPitchVel = 0
	self.SpringLeanRoll = 0
	self.SpringLeanRollVel = 0
	self.ClumsyFlail = 0
	self.LastStepSide = 1
	self.LeftFoot = makeFootState(-1, Vector3.new(-0.42, ANKLE_GROUND_OFFSET, 0))
	self.RightFoot = makeFootState(1, Vector3.new(0.42, ANKLE_GROUND_OFFSET, 0))

	self.LobbyFloorParams = RaycastParams.new()
	self.LobbyFloorParams.FilterType = Enum.RaycastFilterType.Include
	self.LobbyFloorParams.IgnoreWater = true
	self.LobbyFloorFilterReady = false

	self:_bindJoints()
	return self
end

function ProceduralAnimator:_ensureLobbyFloorFilter(): boolean
	if self.LobbyFloorFilterReady then
		local list = self.LobbyFloorParams.FilterDescendantsInstances
		if #list > 0 and list[1].Parent ~= nil then
			return true
		end
	end

	local lobby = Workspace:FindFirstChild("LobbyDressingRoom")
	if not lobby then
		return false
	end

	local targets: { Instance } = {}
	local floorFolder = lobby:FindFirstChild("Floor")
	if floorFolder then
		table.insert(targets, floorFolder)
	end
	local enterDoor = lobby:FindFirstChild("EnterDoor")
	local enterTrigger = if enterDoor then enterDoor:FindFirstChild("EnterDoorTrigger") else nil
	if enterTrigger then
		table.insert(targets, enterTrigger)
	end
	local showpieces = lobby:FindFirstChild("Showpieces")
	if showpieces then
		for _, desc in showpieces:GetDescendants() do
			if desc:IsA("BasePart") and desc.Name == "ShowpieceTrigger" then
				table.insert(targets, desc)
			end
		end
	end

	if #targets > 0 then
		self.LobbyFloorParams.FilterDescendantsInstances = targets
		self.LobbyFloorFilterReady = true
		return true
	end
	return false
end

-- Returns exact walkable surface elevation at (worldX, worldZ):
-- - On the pitch (baseFloorY == 0): strictly 0.0
-- - In the lobby (baseFloorY >= 60): exact top of walkway (+0.036), floor track
--   (+0.062), center divider (+0.114), trigger pads (+0.18), or center dais (+0.210)
function ProceduralAnimator:_sampleSurfaceY(worldX: number, worldZ: number, baseFloorY: number): number
	if baseFloorY < 60 then
		return baseFloorY
	end
	if self:_ensureLobbyFloorFilter() then
		local origin = Vector3.new(worldX, baseFloorY + 0.55, worldZ)
		local hit = Workspace:Raycast(origin, Vector3.new(0, -1.0, 0), self.LobbyFloorParams)
		if hit then
			return math.clamp(hit.Position.Y, baseFloorY, baseFloorY + 0.30)
		end
	end
	return baseFloorY + 0.04
end

function ProceduralAnimator:_bindJoints()
	local char = self.Character
	if not char or not char.Parent then
		return
	end
	local count = 0
	for _, desc in char:GetDescendants() do
		if desc:IsA("Motor6D") then
			if not self.Joints[desc.Name] then
				self.Joints[desc.Name] = desc
				self.RestC0[desc.Name] = desc.C0
				self.CurrentPose[desc.Name] = ZERO_CF
			end
		end
	end
	for _, name in JOINT_NAMES do
		if self.Joints[name] then
			count += 1
		end
	end
	self.JointCount = count
end

function ProceduralAnimator:triggerDribbleTap()
	self.DribbleTapTimer = 0.16
	self.DribbleFootSide = -self.DribbleFootSide
end

function ProceduralAnimator:_resetFeetToRoot(root: BasePart, isGK: boolean, floorY: number)
	local pos = root.Position
	local right = Vector3.new(root.CFrame.RightVector.X, 0, root.CFrame.RightVector.Z)
	if right.Magnitude < 0.01 then
		right = Vector3.new(1, 0, 0)
	else
		right = right.Unit
	end
	local stanceHalfW = if isGK then 0.56 else 0.42
	local lx = pos.X - right.X * stanceHalfW
	local lz = pos.Z - right.Z * stanceHalfW
	local rx = pos.X + right.X * stanceHalfW
	local rz = pos.Z + right.Z * stanceHalfW

	local leftSpot = Vector3.new(lx, self:_sampleSurfaceY(lx, lz, floorY) + ANKLE_GROUND_OFFSET, lz)
	local rightSpot = Vector3.new(rx, self:_sampleSurfaceY(rx, rz, floorY) + ANKLE_GROUND_OFFSET, rz)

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
	dt: number,
	floorY: number
)
	local isMoving = speed > 1.0
	local stepDur = if isMoving
		then math.clamp(0.205 - speed * 0.0025, 0.145, 0.205)
		else 0.16
	local leadDist = if isMoving
		then math.clamp(speed * (stepDur * 0.52), 0.28, 1.02)
		else 0.0
	local liftHeight = if not isMoving
		then 0.28
		elseif isSprinting then math.clamp(0.54 + (speed - 13.5) * 0.024, 0.54, 0.78)
		else math.clamp(0.30 + speed * 0.016, 0.30, 0.54)

	if foot.IsStepping then
		foot.StepProgress += dt / math.max(foot.StepDuration, 0.05)

		if foot.StepProgress < 0.65 then
			local remainTime = (1 - foot.StepProgress) * foot.StepDuration
			local predictedCenter = idealRest + moveDir * (speed * remainTime * 0.72 + leadDist)
			local targetAnkleY = self:_sampleSurfaceY(predictedCenter.X, predictedCenter.Z, floorY) + ANKLE_GROUND_OFFSET
			foot.StepTargetPos = Vector3.new(predictedCenter.X, targetAnkleY, predictedCenter.Z)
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
			local baseY = foot.StepStartPos.Y + (foot.StepTargetPos.Y - foot.StepStartPos.Y) * horizT
			local arc = math.sin(math.pow(t, 0.82) * math.pi)
			foot.CurrentPos = Vector3.new(flatPos.X, baseY + arc * foot.StepLiftHeight, flatPos.Z)
		end
		return
	end

	local plantedAnkleY = self:_sampleSurfaceY(foot.PlantedPos.X, foot.PlantedPos.Z, floorY) + ANKLE_GROUND_OFFSET
	foot.PlantedPos = Vector3.new(foot.PlantedPos.X, plantedAnkleY, foot.PlantedPos.Z)
	foot.CurrentPos = foot.PlantedPos

	local offset = Vector3.new(foot.PlantedPos.X - idealRest.X, 0, foot.PlantedPos.Z - idealRest.Z)
	local distFromIdeal = offset.Magnitude
	local behindDist = if isMoving then -offset:Dot(moveDir) else 0

	local triggerDist = if isMoving
		then math.clamp(0.52 + speed * 0.018, 0.54, 1.02)
		else 0.32

	local wantsStep = (distFromIdeal >= triggerDist) or (isMoving and behindDist >= (triggerDist * 0.88))
	if not wantsStep then
		return
	end

	local overlapGate = if not isMoving
		then 1.0
		elseif isSprinting then 0.56
		else 0.78

	local emergencyStretch = distFromIdeal >= 1.56
	local otherAllows = (not otherFoot.IsStepping) or (otherFoot.StepProgress >= overlapGate) or emergencyStretch

	if otherAllows then
		foot.IsStepping = true
		foot.StepProgress = 0
		foot.StepDuration = stepDur
		foot.StepLiftHeight = liftHeight
		foot.StepStartPos = foot.PlantedPos
		local initialTarget = idealRest + moveDir * (speed * stepDur * 0.72 + leadDist)
		local targetAnkleY = self:_sampleSurfaceY(initialTarget.X, initialTarget.Z, floorY) + ANKLE_GROUND_OFFSET
		foot.StepTargetPos = Vector3.new(initialTarget.X, targetAnkleY, initialTarget.Z)
		self.LastStepSide = foot.Side
	end
end

function ProceduralAnimator:_buildGroundedLocomotionPose(
	root: BasePart,
	dt: number,
	timeNow: number,
	isSprinting: boolean,
	isGK: boolean,
	isGKSpread: boolean,
	chargeAlpha: number,
	animState: string,
	animDir: number,
	floorY: number,
	surfaceDelta: number
): (PoseTable, boolean)
	local rootPos = root.Position
	local rootCF = root.CFrame
	local relRootY = rootPos.Y - floorY

	local inJumpState = (animState == "JumpRun" or animState == "JumpStand")
	local isAirborne = inJumpState or (relRootY > 4.02)

	if isAirborne then
		self.WasAirborne = true
		self.FeetNeedReset = true
		local vy = if math.abs(root.AssemblyLinearVelocity.Y) > 0.25 then root.AssemblyLinearVelocity.Y else self.SmoothedVelY
		if animState == "JumpRun" or (not inJumpState and self.SmoothedVel.Magnitude > 2.8) then
			local side = if animDir ~= 0 then animDir else self.LastStepSide
			return buildRunningJumpPose(vy, side), false
		else
			return buildStandingJumpPose(vy), false
		end
	end

	if self.WasAirborne then
		self.WasAirborne = false
		self.LandingDip = 1.0
		self.SpringLeanPitchVel -= 90
		self.FeetNeedReset = true
	end

	if self.LandingDip > 0 then
		self.LandingDip = math.max(0, self.LandingDip - dt * 5.2)
	end

	local spreadGoal = if (isGK and isGKSpread) then 1 else 0
	self.GKSpreadAlpha += (spreadGoal - self.GKSpreadAlpha) * (1 - math.exp(-10 * dt))
	local spread = self.GKSpreadAlpha

	if self.FeetNeedReset then
		self:_resetFeetToRoot(root, isGK, floorY)
	end

	local speed = self.SmoothedVel.Magnitude
	local moveDir = if speed > 1.0 then self.SmoothedVel / speed else Vector3.zero

	local flatRight = Vector3.new(rootCF.RightVector.X, 0, rootCF.RightVector.Z)
	if flatRight.Magnitude < 0.01 then
		flatRight = Vector3.new(1, 0, 0)
	else
		flatRight = flatRight.Unit
	end

	local stanceHalfW = if isGK then (0.54 + spread * 0.28) else 0.42
	local groundBase = Vector3.new(rootPos.X, floorY + surfaceDelta + ANKLE_GROUND_OFFSET, rootPos.Z)
	local leftIdeal = groundBase - flatRight * stanceHalfW
	local rightIdeal = groundBase + flatRight * stanceHalfW

	if self.LastStepSide >= 0 then
		self:_stepFootState(self.LeftFoot, self.RightFoot, leftIdeal, moveDir, speed, isSprinting, dt, floorY)
		self:_stepFootState(self.RightFoot, self.LeftFoot, rightIdeal, moveDir, speed, isSprinting, dt, floorY)
	else
		self:_stepFootState(self.RightFoot, self.LeftFoot, rightIdeal, moveDir, speed, isSprinting, dt, floorY)
		self:_stepFootState(self.LeftFoot, self.RightFoot, leftIdeal, moveDir, speed, isSprinting, dt, floorY)
	end

	local rawAccel = (self.SmoothedVel - self.PrevSmoothedVel) / math.max(dt, 1 / 240)
	if rawAccel.Magnitude > 110 then
		rawAccel = rawAccel.Unit * 110
	end
	local localAccel = rootCF:VectorToObjectSpace(rawAccel)

	local speedNorm = clamp01(speed / 17.2)
	local baseForwardLean = if isGK and spread > 0.25
		then (-12 - speedNorm * 4)
		elseif isGK and speed < 1.2 then -10
		elseif isSprinting then -14
		else (-2 - speedNorm * 7)

	local accelPitch = math.clamp(localAccel.Z * 0.26, -16, 16)
	local targetPitch = math.clamp(baseForwardLean + accelPitch, -28, 16)
	local targetRoll = math.clamp(-localAccel.X * 0.30, -20, 20)

	local stiffness = 68
	local damping = 8.5
	self.SpringLeanPitchVel += ((targetPitch - self.SpringLeanPitch) * stiffness - self.SpringLeanPitchVel * damping) * dt
	self.SpringLeanPitch = math.clamp(self.SpringLeanPitch + self.SpringLeanPitchVel * dt, -34, 24)

	self.SpringLeanRollVel += ((targetRoll - self.SpringLeanRoll) * stiffness - self.SpringLeanRollVel * damping) * dt
	self.SpringLeanRoll = math.clamp(self.SpringLeanRoll + self.SpringLeanRollVel * dt, -26, 26)

	local jerkMag = math.clamp((rawAccel.Magnitude - 22) / 55, 0, 1)
	self.ClumsyFlail += (jerkMag - self.ClumsyFlail) * (1 - math.exp(-10 * dt))

	local leftLocal = rootCF:PointToObjectSpace(self.LeftFoot.CurrentPos)
	local rightLocal = rootCF:PointToObjectSpace(self.RightFoot.CurrentPos)
	local strideSwing = math.clamp((rightLocal.Z - leftLocal.Z) / 2.0, -1, 1)
	local footSpread = Vector3.new(
		self.LeftFoot.CurrentPos.X - self.RightFoot.CurrentPos.X,
		0,
		self.LeftFoot.CurrentPos.Z - self.RightFoot.CurrentPos.Z
	).Magnitude

	-- Lift pelvis smoothly by surfaceDelta so stepping onto Lobby walkways, tracks,
	-- or the Center Dais preserves natural upright leg posture with zero clipping.
	local breathe = if speed < 1.2 then math.sin(timeNow * 2.5) * 0.022 else 0
	local basePelvisDrop = if isGK then (-0.30 - spread * (if speed < 4.0 then 0.14 else 0.06)) else -0.18
	local strideDip = math.clamp((footSpread - 0.85) * 0.16, 0, 0.34)
	local landingCushion = self.LandingDip * self.LandingDip * 0.42
	local flightBounce = if (self.LeftFoot.IsStepping and self.RightFoot.IsStepping) then 0.14 else 0
	local pelvisY = basePelvisDrop + surfaceDelta - strideDip - landingCushion + flightBounce + breathe

	local hipYaw = strideSwing * (if isSprinting then 9 else 5.5) * (1 - spread * 0.45)
	local torsoCounterYaw = -strideSwing * (if isSprinting then 14 else 9) * (1 - spread * 0.45)

	local rootOffsetCF = CFrame.new(0, pelvisY, 0)
		* CFrame.Angles(rad(self.SpringLeanPitch * 0.65), rad(hipYaw), rad(self.SpringLeanRoll * 0.65))

	local restRootC0 = self.RestC0["RootJoint"] or CFrame.new(0, -0.22, 0)
	local lowerTorsoCF = rootCF * restRootC0 * rootOffsetCF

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

	local leftHipRest = self.RestC0["LeftHip"] or CFrame.new(-0.38, -0.22, 0)
	local rightHipRest = self.RestC0["RightHip"] or CFrame.new(0.38, -0.22, 0)
	local leftHipRot, leftKneeRot = solveLegIK(lowerTorsoCF, leftHipRest, leftTargetWorld, -1)
	local rightHipRot, rightKneeRot = solveLegIK(lowerTorsoCF, rightHipRest, rightTargetWorld, 1)

	-- Keep both cleats flat against the ground when planted, and flexed naturally mid-step
	local flatRootRot = extractFlatYawCF(rootCF)
	local leftAnkleRot = solveAnkleOrientation(lowerTorsoCF, leftHipRot, leftKneeRot, flatRootRot, self.LeftFoot)
	local rightAnkleRot = solveAnkleOrientation(lowerTorsoCF, rightHipRot, rightKneeRot, flatRootRot, self.RightFoot)

	local normalArmSwing = strideSwing * (if isSprinting then 56 else (24 + speedNorm * 28))
	local normalArmOut = if isGK and speed < 1.2
		then 22
		else (7 + math.abs(self.SpringLeanRoll) * 0.65 + self.ClumsyFlail * 22 + self.LandingDip * 14)
	local normalElbow = if isGK and speed < 1.2
		then 48
		elseif speed < 1.2 then 16
		elseif isSprinting then 82
		else (26 + speedNorm * 44)

	local spreadArmOut = if speed < 6.0 then 76 else 58
	local armOutDeg = normalArmOut + (spreadArmOut - normalArmOut) * spread
	local armSwingDeg = normalArmSwing * (1 - spread * 0.72)
	local armForwardBias = 16 * spread
	local elbowBendDeg = normalElbow + (20 - normalElbow) * spread

	local pose: PoseTable = {
		RootJoint = rootOffsetCF,
		Waist = CFrame.Angles(rad(self.SpringLeanPitch * 0.45), rad(torsoCounterYaw), rad(self.SpringLeanRoll * 0.35)),
		Neck = CFrame.Angles(
			rad(-self.SpringLeanPitch * 0.65 - self.SpringLeanPitchVel * 0.08),
			rad(-torsoCounterYaw * 0.45),
			rad(-self.SpringLeanRoll * 0.35 - self.SpringLeanRollVel * 0.06)
		),
		LeftHip = leftHipRot,
		LeftKnee = leftKneeRot,
		LeftAnkle = leftAnkleRot,
		RightHip = rightHipRot,
		RightKnee = rightKneeRot,
		RightAnkle = rightAnkleRot,
		LeftShoulder = CFrame.Angles(rad(armForwardBias - armSwingDeg), 0, rad(-armOutDeg)),
		RightShoulder = CFrame.Angles(rad(armForwardBias + armSwingDeg), 0, rad(armOutDeg)),
		LeftElbow = CFrame.Angles(rad(elbowBendDeg + math.max(0, -strideSwing) * 14 * (1 - spread)), 0, 0),
		RightElbow = CFrame.Angles(rad(elbowBendDeg + math.max(0, strideSwing) * 14 * (1 - spread)), 0, 0),
		LeftWrist = CFrame.Angles(rad(4), 0, rad(4)),
		RightWrist = CFrame.Angles(rad(4), 0, rad(-4)),
	}

	if chargeAlpha > 0.02 then
		local windupWeight = math.min(0.78, chargeAlpha * 0.82)
		pose.Waist = pose.Waist:Lerp(CFrame.Angles(rad(-6), rad(-18 * chargeAlpha), 0), windupWeight)
		pose.RightHip = pose.RightHip:Lerp(CFrame.Angles(rad(-48 * chargeAlpha), 0, rad(6 * chargeAlpha)), windupWeight)
		pose.RightKnee = pose.RightKnee:Lerp(CFrame.Angles(rad(-74 * chargeAlpha), 0, 0), windupWeight)
		pose.RightAnkle = pose.RightAnkle:Lerp(CFrame.Angles(rad(-24 * chargeAlpha), 0, 0), windupWeight)
		pose.LeftShoulder = pose.LeftShoulder:Lerp(CFrame.Angles(rad(26 * chargeAlpha), 0, rad(-32 * chargeAlpha)), windupWeight)
		pose.RightShoulder = pose.RightShoulder:Lerp(CFrame.Angles(rad(-28 * chargeAlpha), 0, rad(22 * chargeAlpha)), windupWeight)
	end

	return pose, true
end

local function buildActionPose(state: string, elapsed: number, animDir: number, celebrationId: string): PoseTable?
	if state == "ChestControl" then
		if elapsed > 0.48 then
			return nil
		end
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.14, 0.04) * CFrame.Angles(rad(10), 0, 0),
					Waist = CFrame.Angles(rad(18), 0, 0),
					Neck = CFrame.Angles(rad(-10), 0, 0),
					LeftHip = CFrame.Angles(rad(12), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-24), 0, 0),
					LeftAnkle = CFrame.Angles(rad(2), 0, rad(6)),
					RightHip = CFrame.Angles(rad(16), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-26), 0, 0),
					RightAnkle = CFrame.Angles(rad(0), 0, rad(-6)),
					LeftShoulder = CFrame.Angles(rad(-18), 0, rad(-38)),
					LeftElbow = CFrame.Angles(rad(34), 0, 0),
					RightShoulder = CFrame.Angles(rad(-18), 0, rad(38)),
					RightElbow = CFrame.Angles(rad(34), 0, 0),
				},
			},
			{
				t = 0.14,
				pose = {
					RootJoint = CFrame.new(0, -0.22, 0.10) * CFrame.Angles(rad(14), 0, 0),
					Waist = CFrame.Angles(rad(24), 0, 0),
					Neck = CFrame.Angles(rad(-14), 0, 0),
					LeftHip = CFrame.Angles(rad(16), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-36), 0, 0),
					LeftAnkle = CFrame.Angles(rad(6), 0, rad(8)),
					RightHip = CFrame.Angles(rad(20), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-36), 0, 0),
					RightAnkle = CFrame.Angles(rad(2), 0, rad(-8)),
					LeftShoulder = CFrame.Angles(rad(-28), 0, rad(-48)),
					LeftElbow = CFrame.Angles(rad(42), 0, 0),
					RightShoulder = CFrame.Angles(rad(-28), 0, rad(48)),
					RightElbow = CFrame.Angles(rad(42), 0, 0),
				},
			},
			{
				t = 0.34,
				pose = {
					RootJoint = CFrame.new(0, -0.12, -0.06) * CFrame.Angles(rad(-8), 0, 0),
					Waist = CFrame.Angles(rad(-10), 0, 0),
					Neck = CFrame.Angles(rad(-8), 0, 0),
					LeftHip = CFrame.Angles(rad(10), 0, rad(-4)),
					LeftKnee = CFrame.Angles(rad(-18), 0, 0),
					LeftAnkle = CFrame.Angles(rad(16), 0, rad(4)),
					RightHip = CFrame.Angles(rad(12), 0, rad(4)),
					RightKnee = CFrame.Angles(rad(-18), 0, 0),
					RightAnkle = CFrame.Angles(rad(14), 0, rad(-4)),
					LeftShoulder = CFrame.Angles(rad(12), 0, rad(-18)),
					LeftElbow = CFrame.Angles(rad(28), 0, 0),
					RightShoulder = CFrame.Angles(rad(12), 0, rad(18)),
					RightElbow = CFrame.Angles(rad(28), 0, 0),
				},
			},
			{
				t = 0.48,
				pose = {},
			},
		}, elapsed)
	elseif state == "KneeControl" then
		if elapsed > 0.38 then
			return nil
		end
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.08, 0) * CFrame.Angles(rad(6), rad(-8), rad(-4)),
					Waist = CFrame.Angles(rad(8), rad(-6), 0),
					Neck = CFrame.Angles(rad(-14), 0, 0),
					LeftHip = CFrame.Angles(rad(10), 0, rad(-5)),
					LeftKnee = CFrame.Angles(rad(-18), 0, 0),
					LeftAnkle = CFrame.Angles(rad(2), 0, rad(5)),
					RightHip = CFrame.Angles(rad(76), rad(6), rad(8)),
					RightKnee = CFrame.Angles(rad(-92), 0, 0),
					RightAnkle = CFrame.Angles(rad(-16), 0, 0),
					LeftShoulder = CFrame.Angles(rad(10), 0, rad(-36)),
					LeftElbow = CFrame.Angles(rad(38), 0, 0),
					RightShoulder = CFrame.Angles(rad(-12), 0, rad(34)),
					RightElbow = CFrame.Angles(rad(36), 0, 0),
				},
			},
			{
				t = 0.13,
				pose = {
					RootJoint = CFrame.new(0, -0.16, 0.04) * CFrame.Angles(rad(8), rad(-4), rad(-4)),
					Waist = CFrame.Angles(rad(4), rad(-4), 0),
					Neck = CFrame.Angles(rad(-18), 0, 0),
					LeftHip = CFrame.Angles(rad(16), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-30), 0, 0),
					LeftAnkle = CFrame.Angles(rad(6), 0, rad(6)),
					RightHip = CFrame.Angles(rad(58), rad(4), rad(8)),
					RightKnee = CFrame.Angles(rad(-84), 0, 0),
					RightAnkle = CFrame.Angles(rad(-12), 0, 0),
					LeftShoulder = CFrame.Angles(rad(6), 0, rad(-42)),
					LeftElbow = CFrame.Angles(rad(42), 0, 0),
					RightShoulder = CFrame.Angles(rad(-8), 0, rad(40)),
					RightElbow = CFrame.Angles(rad(40), 0, 0),
				},
			},
			{
				t = 0.28,
				pose = {
					RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(-4), 0, 0),
					Waist = CFrame.Angles(rad(-4), 0, 0),
					Neck = CFrame.Angles(rad(-8), 0, 0),
					LeftHip = CFrame.Angles(rad(8), 0, rad(-4)),
					LeftKnee = CFrame.Angles(rad(-14), 0, 0),
					LeftAnkle = CFrame.Angles(rad(10), 0, rad(4)),
					RightHip = CFrame.Angles(rad(22), 0, rad(4)),
					RightKnee = CFrame.Angles(rad(-30), 0, 0),
					RightAnkle = CFrame.Angles(rad(12), 0, rad(-4)),
					LeftShoulder = CFrame.Angles(rad(6), 0, rad(-16)),
					RightShoulder = CFrame.Angles(rad(6), 0, rad(16)),
				},
			},
			{
				t = 0.38,
				pose = {},
			},
		}, elapsed)
	elseif state == "NormalShot" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.14, 0) * CFrame.Angles(rad(-6), rad(-20), 0),
					Waist = CFrame.Angles(rad(-6), rad(-16), 0),
					Neck = CFrame.Angles(rad(8), rad(18), 0),
					LeftHip = CFrame.Angles(rad(20), 0, rad(-4)),
					LeftKnee = CFrame.Angles(rad(-20), 0, 0),
					LeftAnkle = CFrame.Angles(rad(6), 0, rad(4)),
					RightHip = CFrame.Angles(rad(-62), 0, rad(5)),
					RightKnee = CFrame.Angles(rad(-78), 0, 0),
					RightAnkle = CFrame.Angles(rad(-26), 0, 0),
					LeftShoulder = CFrame.Angles(rad(30), 0, rad(-34)),
					LeftElbow = CFrame.Angles(rad(40), 0, 0),
					RightShoulder = CFrame.Angles(rad(-36), 0, rad(18)),
					RightElbow = CFrame.Angles(rad(34), 0, 0),
				},
			},
			{
				t = 0.10,
				pose = {
					RootJoint = CFrame.new(0, -0.06, -0.16) * CFrame.Angles(rad(8), rad(20), 0),
					Waist = CFrame.Angles(rad(8), rad(20), 0),
					Neck = CFrame.Angles(rad(-6), rad(-16), 0),
					LeftHip = CFrame.Angles(rad(-16), 0, rad(-4)),
					LeftKnee = CFrame.Angles(rad(-12), 0, 0),
					LeftAnkle = CFrame.Angles(rad(20), 0, rad(4)),
					RightHip = CFrame.Angles(rad(78), 0, rad(4)),
					RightKnee = CFrame.Angles(rad(-10), 0, 0),
					RightAnkle = CFrame.Angles(rad(-28), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-38), 0, rad(-28)),
					LeftElbow = CFrame.Angles(rad(46), 0, 0),
					RightShoulder = CFrame.Angles(rad(42), 0, rad(20)),
					RightElbow = CFrame.Angles(rad(40), 0, 0),
				},
			},
			{
				t = 0.30,
				pose = {
					RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(4), rad(10), 0),
					Waist = CFrame.Angles(rad(4), rad(8), 0),
					RightHip = CFrame.Angles(rad(28), 0, 0),
					RightKnee = CFrame.Angles(rad(-20), 0, 0),
					RightAnkle = CFrame.Angles(rad(-10), 0, 0),
					LeftHip = CFrame.Angles(rad(-8), 0, 0),
					LeftAnkle = CFrame.Angles(rad(8), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "CurveShot" then
		local side = if animDir ~= 0 then animDir else 1
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.12, 0) * CFrame.Angles(rad(-5), rad(-24 * side), 0),
					Waist = CFrame.Angles(rad(-4), rad(-18 * side), 0),
					Neck = CFrame.Angles(rad(6), rad(24 * side), 0),
					LeftHip = CFrame.Angles(rad(18), 0, rad(-5)),
					LeftKnee = CFrame.Angles(rad(-22), 0, 0),
					LeftAnkle = CFrame.Angles(rad(9), 0, rad(5)),
					RightHip = CFrame.Angles(rad(-52), rad(-18 * side), rad(12)),
					RightKnee = CFrame.Angles(rad(-72), 0, 0),
					RightAnkle = CFrame.Angles(rad(-22), rad(16 * side), 0),
					LeftShoulder = CFrame.Angles(rad(22), 0, rad(-38)),
					LeftElbow = CFrame.Angles(rad(35), 0, 0),
					RightShoulder = CFrame.Angles(rad(-24), 0, rad(32)),
					RightElbow = CFrame.Angles(rad(36), 0, 0),
				},
			},
			{
				t = 0.13,
				pose = {
					RootJoint = CFrame.new(0, -0.06, -0.15) * CFrame.Angles(rad(6), rad(28 * side), 0),
					Waist = CFrame.Angles(rad(6), rad(24 * side), 0),
					Neck = CFrame.Angles(rad(-4), rad(-20 * side), 0),
					LeftHip = CFrame.Angles(rad(-14), 0, rad(-5)),
					LeftKnee = CFrame.Angles(rad(-12), 0, 0),
					LeftAnkle = CFrame.Angles(rad(20), 0, rad(5)),
					RightHip = CFrame.Angles(rad(70), rad(30 * side), rad(-8)),
					RightKnee = CFrame.Angles(rad(-14), 0, 0),
					RightAnkle = CFrame.Angles(rad(-24), rad(-18 * side), 0),
					LeftShoulder = CFrame.Angles(rad(-32), 0, rad(-34)),
					LeftElbow = CFrame.Angles(rad(42), 0, 0),
					RightShoulder = CFrame.Angles(rad(48), 0, rad(24)),
					RightElbow = CFrame.Angles(rad(52), 0, 0),
				},
			},
			{
				t = 0.36,
				pose = {
					RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(3), rad(10 * side), 0),
					Waist = CFrame.Angles(rad(3), rad(8 * side), 0),
					RightHip = CFrame.Angles(rad(20), rad(10 * side), 0),
					RightKnee = CFrame.Angles(rad(-18), 0, 0),
					RightAnkle = CFrame.Angles(rad(-8), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "PowerShot" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.20, 0.10) * CFrame.Angles(rad(-12), rad(-32), rad(-6)),
					Waist = CFrame.Angles(rad(-12), rad(-26), 0),
					Neck = CFrame.Angles(rad(14), rad(28), 0),
					LeftHip = CFrame.Angles(rad(28), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-32), 0, 0),
					LeftAnkle = CFrame.Angles(rad(16), 0, rad(6)),
					RightHip = CFrame.Angles(rad(-84), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-102), 0, 0),
					RightAnkle = CFrame.Angles(rad(-30), 0, 0),
					LeftShoulder = CFrame.Angles(rad(46), 0, rad(-48)),
					LeftElbow = CFrame.Angles(rad(48), 0, 0),
					RightShoulder = CFrame.Angles(rad(-56), 0, rad(30)),
					RightElbow = CFrame.Angles(rad(40), 0, 0),
				},
			},
			{
				t = 0.11,
				pose = {
					RootJoint = CFrame.new(0, 0.14, -0.32) * CFrame.Angles(rad(22), rad(36), rad(10)),
					Waist = CFrame.Angles(rad(18), rad(30), rad(6)),
					Neck = CFrame.Angles(rad(-14), rad(-26), 0),
					LeftHip = CFrame.Angles(rad(-28), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-14), 0, 0),
					LeftAnkle = CFrame.Angles(rad(20), 0, rad(8)),
					RightHip = CFrame.Angles(rad(110), rad(12), rad(6)),
					RightKnee = CFrame.Angles(rad(-4), 0, 0),
					RightAnkle = CFrame.Angles(rad(-32), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-62), 0, rad(-44)),
					LeftElbow = CFrame.Angles(rad(52), 0, 0),
					RightShoulder = CFrame.Angles(rad(70), 0, rad(32)),
					RightElbow = CFrame.Angles(rad(46), 0, 0),
				},
			},
			{
				t = 0.28,
				pose = {
					RootJoint = CFrame.new(0, -0.18, -0.18) * CFrame.Angles(rad(10), rad(24), rad(12)),
					Waist = CFrame.Angles(rad(8), rad(16), rad(8)),
					LeftHip = CFrame.Angles(rad(14), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-34), 0, 0),
					LeftAnkle = CFrame.Angles(rad(10), 0, rad(8)),
					RightHip = CFrame.Angles(rad(44), rad(8), rad(10)),
					RightKnee = CFrame.Angles(rad(-32), 0, 0),
					RightAnkle = CFrame.Angles(rad(-16), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-24), 0, rad(-38)),
					RightShoulder = CFrame.Angles(rad(34), 0, rad(36)),
				},
			},
			{
				t = 0.46,
				pose = {
					RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(4), rad(8), 0),
					Waist = CFrame.Angles(rad(2), rad(6), 0),
					RightHip = CFrame.Angles(rad(16), 0, 0),
					RightKnee = CFrame.Angles(rad(-16), 0, 0),
					RightAnkle = CFrame.Angles(rad(-4), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "FlickUp" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.20, 0) * CFrame.Angles(rad(-14), rad(-8), 0),
					Waist = CFrame.Angles(rad(-10), rad(-6), 0),
					Neck = CFrame.Angles(rad(16), 0, 0),
					LeftHip = CFrame.Angles(rad(22), 0, rad(-5)),
					LeftKnee = CFrame.Angles(rad(-28), 0, 0),
					LeftAnkle = CFrame.Angles(rad(20), 0, rad(5)),
					RightHip = CFrame.Angles(rad(-36), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-54), 0, 0),
					RightAnkle = CFrame.Angles(rad(-18), 0, 0),
					LeftShoulder = CFrame.Angles(rad(20), 0, rad(-30)),
					RightShoulder = CFrame.Angles(rad(20), 0, rad(30)),
					LeftElbow = CFrame.Angles(rad(36), 0, 0),
					RightElbow = CFrame.Angles(rad(36), 0, 0),
				},
			},
			{
				t = 0.14,
				pose = {
					RootJoint = CFrame.new(0, 0.10, -0.10) * CFrame.Angles(rad(-8), rad(8), 0),
					Waist = CFrame.Angles(rad(-8), 0, 0),
					Neck = CFrame.Angles(rad(20), 0, 0),
					LeftHip = CFrame.Angles(rad(10), 0, rad(-5)),
					LeftKnee = CFrame.Angles(rad(-16), 0, 0),
					LeftAnkle = CFrame.Angles(rad(14), 0, rad(5)),
					RightHip = CFrame.Angles(rad(52), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-42), 0, 0),
					RightAnkle = CFrame.Angles(rad(18), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-14), 0, rad(-46)),
					RightShoulder = CFrame.Angles(rad(-14), 0, rad(46)),
					LeftElbow = CFrame.Angles(rad(28), 0, 0),
					RightElbow = CFrame.Angles(rad(28), 0, 0),
				},
			},
			{
				t = 0.34,
				pose = {
					RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(-4), 0, 0),
					Waist = CFrame.Angles(rad(-2), 0, 0),
					Neck = CFrame.Angles(rad(12), 0, 0),
					RightHip = CFrame.Angles(rad(12), 0, 0),
					RightKnee = CFrame.Angles(rad(-14), 0, 0),
					RightAnkle = CFrame.Angles(rad(6), 0, 0),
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
					RightAnkle = CFrame.Angles(rad(-26), 0, 0),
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
					RightAnkle = CFrame.Angles(rad(-30), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-26), 0, rad(-72)),
					RightShoulder = CFrame.Angles(rad(38), 0, rad(38)),
				},
			},
			{
				t = 0.38,
				pose = {
					RootJoint = CFrame.new(0, -0.12, 0) * CFrame.Angles(rad(-8), rad(10), rad(5)),
					LeftHip = CFrame.Angles(rad(16), 0, 0),
					LeftKnee = CFrame.Angles(rad(-28), 0, 0),
					LeftAnkle = CFrame.Angles(rad(20), 0, 0),
					RightHip = CFrame.Angles(rad(20), 0, 0),
					RightKnee = CFrame.Angles(rad(-24), 0, 0),
					RightAnkle = CFrame.Angles(rad(12), 0, 0),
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
					RightAnkle = CFrame.Angles(rad(-24), 0, 0),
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
					RightAnkle = CFrame.Angles(rad(-32), 0, 0),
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
					RootJoint = CFrame.new(0, -0.22, -0.18) * CFrame.Angles(rad(-16), rad(-12), 0),
					Waist = CFrame.Angles(rad(-12), rad(-10), 0),
					LeftHip = CFrame.Angles(rad(-20), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-36), 0, 0),
					RightHip = CFrame.Angles(rad(70), 0, rad(5)),
					RightKnee = CFrame.Angles(rad(-12), 0, 0),
					RightAnkle = CFrame.Angles(rad(-14), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-28), 0, rad(-32)),
					RightShoulder = CFrame.Angles(rad(38), 0, rad(24)),
				},
			},
			{
				t = 0.18,
				pose = {
					RootJoint = CFrame.new(0, -0.40, -0.45) * CFrame.Angles(rad(-22), rad(16), 0),
					Waist = CFrame.Angles(rad(-16), rad(14), 0),
					LeftHip = CFrame.Angles(rad(-34), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-48), 0, 0),
					RightHip = CFrame.Angles(rad(84), 0, rad(4)),
					RightKnee = CFrame.Angles(rad(-6), 0, 0),
					RightAnkle = CFrame.Angles(rad(-22), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-38), 0, rad(-44)),
					RightShoulder = CFrame.Angles(rad(28), 0, rad(30)),
				},
			},
			{
				t = 0.42,
				pose = {
					RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(-6), 0, 0),
					RightHip = CFrame.Angles(rad(16), 0, 0),
					RightKnee = CFrame.Angles(rad(-20), 0, 0),
					RightAnkle = CFrame.Angles(rad(10), 0, 0),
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
					RightAnkle = CFrame.Angles(rad(-22), 0, 0),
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
					RightAnkle = CFrame.Angles(rad(-26), 0, 0),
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
					RightAnkle = CFrame.Angles(rad(-24), 0, 0),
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
	elseif state == "Launched" then
		local wobble = math.sin(elapsed * 15) * 8
		return {
			RootJoint = CFrame.new(0, 0.2, 0) * CFrame.Angles(rad(48 + wobble * 0.5), rad(wobble), rad(14)),
			Waist = CFrame.Angles(rad(14), 0, rad(-6)),
			Neck = CFrame.Angles(rad(-16), 0, 0),
			LeftHip = CFrame.Angles(rad(38 + wobble), 0, rad(-14)),
			LeftKnee = CFrame.Angles(rad(-70), 0, 0),
			RightHip = CFrame.Angles(rad(26 - wobble), 0, rad(14)),
			RightKnee = CFrame.Angles(rad(-60), 0, 0),
			LeftShoulder = CFrame.Angles(rad(86), 0, rad(-56)),
			LeftElbow = CFrame.Angles(rad(36), 0, 0),
			RightShoulder = CFrame.Angles(rad(78), 0, rad(56)),
			RightElbow = CFrame.Angles(rad(36), 0, 0),
		}
	elseif state == "LandRoll" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -1.95, 0) * CFrame.Angles(rad(78), 0, rad(18)),
					Waist = CFrame.Angles(rad(-24), 0, 0),
					Neck = CFrame.Angles(rad(-24), 0, 0),
					LeftHip = CFrame.Angles(rad(78), 0, rad(-10)),
					LeftKnee = CFrame.Angles(rad(-106), 0, 0),
					RightHip = CFrame.Angles(rad(78), 0, rad(10)),
					RightKnee = CFrame.Angles(rad(-106), 0, 0),
					LeftShoulder = CFrame.Angles(rad(72), 0, rad(-28)),
					RightShoulder = CFrame.Angles(rad(72), 0, rad(28)),
					LeftElbow = CFrame.Angles(rad(78), 0, 0),
					RightElbow = CFrame.Angles(rad(78), 0, 0),
				},
			},
			{
				t = 0.30,
				pose = {
					RootJoint = CFrame.new(0, -1.65, 0) * CFrame.Angles(rad(-38), 0, 0),
					Waist = CFrame.Angles(rad(-28), 0, 0),
					LeftHip = CFrame.Angles(rad(70), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-102), 0, 0),
					RightHip = CFrame.Angles(rad(48), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-92), 0, 0),
					LeftShoulder = CFrame.Angles(rad(78), 0, rad(-16)),
					RightShoulder = CFrame.Angles(rad(78), 0, rad(16)),
					LeftElbow = CFrame.Angles(rad(32), 0, 0),
					RightElbow = CFrame.Angles(rad(32), 0, 0),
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
		return buildCelebrationPose(celebrationId, elapsed)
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
				t = 0.22,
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
					LeftAnkle = CFrame.Angles(rad(-18), 0, 0),
					RightAnkle = CFrame.Angles(rad(-18), 0, 0),
				},
			},
			{
				t = 0.64,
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
	elseif state == "GKJump" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.34, 0) * CFrame.Angles(rad(-14), 0, 0),
					Waist = CFrame.Angles(rad(-8), 0, 0),
					Neck = CFrame.Angles(rad(18), 0, 0),
					LeftHip = CFrame.Angles(rad(34), 0, rad(-8)),
					RightHip = CFrame.Angles(rad(34), 0, rad(8)),
					LeftKnee = CFrame.Angles(rad(-52), 0, 0),
					RightKnee = CFrame.Angles(rad(-52), 0, 0),
					LeftAnkle = CFrame.Angles(rad(32), 0, rad(8)),
					RightAnkle = CFrame.Angles(rad(32), 0, rad(-8)),
					LeftShoulder = CFrame.Angles(rad(86), 0, rad(-20)),
					RightShoulder = CFrame.Angles(rad(86), 0, rad(20)),
					LeftElbow = CFrame.Angles(rad(42), 0, 0),
					RightElbow = CFrame.Angles(rad(42), 0, 0),
				},
			},
			{
				t = 0.22,
				pose = {
					RootJoint = CFrame.new(0, 0.12, 0) * CFrame.Angles(rad(6), 0, rad(-8 * animDir)),
					Waist = CFrame.Angles(rad(6), 0, rad(-4 * animDir)),
					Neck = CFrame.Angles(rad(22), 0, 0),
					LeftHip = CFrame.Angles(rad(14), 0, rad(-6)),
					RightHip = CFrame.Angles(rad(26), 0, rad(6)),
					LeftKnee = CFrame.Angles(rad(-32), 0, 0),
					RightKnee = CFrame.Angles(rad(-48), 0, 0),
					LeftAnkle = CFrame.Angles(rad(-18), 0, 0),
					RightAnkle = CFrame.Angles(rad(-18), 0, 0),
					LeftShoulder = CFrame.Angles(rad(164), 0, rad(-12)),
					RightShoulder = CFrame.Angles(rad(164), 0, rad(12)),
					LeftElbow = CFrame.Angles(rad(14), 0, 0),
					RightElbow = CFrame.Angles(rad(14), 0, 0),
				},
			},
			{
				t = 0.58,
				pose = {
					RootJoint = CFrame.new(0, -0.22, 0) * CFrame.Angles(rad(-8), 0, 0),
					Waist = CFrame.Angles(rad(-6), 0, 0),
					LeftHip = CFrame.Angles(rad(24), 0, rad(-6)),
					RightHip = CFrame.Angles(rad(24), 0, rad(6)),
					LeftKnee = CFrame.Angles(rad(-36), 0, 0),
					RightKnee = CFrame.Angles(rad(-36), 0, 0),
					LeftAnkle = CFrame.Angles(rad(20), 0, rad(6)),
					RightAnkle = CFrame.Angles(rad(20), 0, rad(-6)),
					LeftShoulder = CFrame.Angles(rad(74), 0, rad(-16)),
					RightShoulder = CFrame.Angles(rad(74), 0, rad(16)),
					LeftElbow = CFrame.Angles(rad(48), 0, 0),
					RightElbow = CFrame.Angles(rad(48), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "GKCatch" then
		local breathe = math.sin(elapsed * 3.5)
		return {
			RootJoint = CFrame.new(0, -0.14 + breathe * 0.02, 0) * CFrame.Angles(rad(-6), 0, 0),
			Waist = CFrame.Angles(rad(-6), 0, 0),
			Neck = CFrame.Angles(rad(8), 0, 0),
			LeftHip = CFrame.Angles(rad(10), 0, rad(-6)),
			RightHip = CFrame.Angles(rad(10), 0, rad(6)),
			LeftKnee = CFrame.Angles(rad(-18), 0, 0),
			RightKnee = CFrame.Angles(rad(-18), 0, 0),
			LeftAnkle = CFrame.Angles(rad(14), 0, rad(6)),
			RightAnkle = CFrame.Angles(rad(14), 0, rad(-6)),
			LeftShoulder = CFrame.Angles(rad(56), rad(18), rad(-10)),
			RightShoulder = CFrame.Angles(rad(56), rad(-18), rad(10)),
			LeftElbow = CFrame.Angles(rad(86), 0, 0),
			RightElbow = CFrame.Angles(rad(86), 0, 0),
		}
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
					RootJoint = CFrame.new(0, -0.06, 0) * CFrame.Angles(rad(-6), rad(-16), 0),
					Waist = CFrame.Angles(rad(-8), rad(-12), 0),
					LeftShoulder = CFrame.Angles(rad(72), 0, rad(-14)),
					RightShoulder = CFrame.Angles(rad(72), 0, rad(14)),
					LeftElbow = CFrame.Angles(rad(38), 0, 0),
					RightElbow = CFrame.Angles(rad(38), 0, 0),
					RightHip = CFrame.Angles(rad(-54), 0, rad(5)),
					RightKnee = CFrame.Angles(rad(-70), 0, 0),
					RightAnkle = CFrame.Angles(rad(-24), 0, 0),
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
					LeftAnkle = CFrame.Angles(rad(10), 0, rad(6)),
					RightHip = CFrame.Angles(rad(98), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-6), 0, 0),
					RightAnkle = CFrame.Angles(rad(-28), 0, 0),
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

	if self.JointCount < #JOINT_NAMES then
		self:_bindJoints()
	end

	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	local stepDt = math.clamp(dt, 1 / 240, 0.05)
	local rootPos = root.Position
	local floorY = getFloorBaseY(rootPos.Y)
	local localPlayer = Players.LocalPlayer
	local isLocalChar = (localPlayer ~= nil and localPlayer.Character == char)

	local rawSurfaceY = self:_sampleSurfaceY(rootPos.X, rootPos.Z, floorY)
	local targetSurfaceDelta = rawSurfaceY - floorY

	self.PrevSmoothedVel = self.SmoothedVel
	if self.LastRootPos == nil or math.abs(floorY - self.LastFloorY) > 1.0 then
		self.LastRootPos = rootPos
		self.LastFloorY = floorY
		self.SmoothedSurfaceDelta = targetSurfaceDelta
		self.TimeSincePosChange = 0
		self.SmoothedVel = Vector3.zero
		self.PrevSmoothedVel = Vector3.zero
		self.SmoothedVelY = 0
		self.SpringLeanPitch = 0
		self.SpringLeanPitchVel = 0
		self.SpringLeanRoll = 0
		self.SpringLeanRollVel = 0
		self.ClumsyFlail = 0
		self.WasAirborne = false
		self.LandingDip = 0
		self.FeetNeedReset = true
	else
		self.SmoothedSurfaceDelta += (targetSurfaceDelta - self.SmoothedSurfaceDelta) * (1 - math.exp(-22 * stepDt))
		local delta = rootPos - self.LastRootPos
		local flatDelta = Vector3.new(delta.X, 0, delta.Z)
		if delta.Magnitude > 8.0 then
			self.SmoothedVel = Vector3.zero
			self.PrevSmoothedVel = Vector3.zero
			self.SmoothedVelY = 0
			self.SmoothedSurfaceDelta = targetSurfaceDelta
			self.TimeSincePosChange = 0
			self.SpringLeanPitch = 0
			self.SpringLeanPitchVel = 0
			self.SpringLeanRoll = 0
			self.SpringLeanRollVel = 0
			self.ClumsyFlail = 0
			self.WasAirborne = false
			self.LandingDip = 0
			self.FeetNeedReset = true
		elseif delta.Magnitude > 0.002 then
			local sampleDt = math.clamp(self.TimeSincePosChange + stepDt, stepDt, 0.14)
			local rawHorizVel = flatDelta / sampleDt
			if rawHorizVel.Magnitude > 48 then
				rawHorizVel = rawHorizVel.Unit * 48
			end
			local rawVelY = math.clamp(delta.Y / sampleDt, -40, 40)
			local velRate = if isLocalChar then 22 else 14
			local vAlpha = 1 - math.exp(-velRate * stepDt)
			self.SmoothedVel = self.SmoothedVel:Lerp(rawHorizVel, vAlpha)
			self.SmoothedVelY += (rawVelY - self.SmoothedVelY) * vAlpha
			self.TimeSincePosChange = 0
		else
			self.TimeSincePosChange += stepDt
			local stopGrace = if isLocalChar then 0.02 else 0.09
			if self.TimeSincePosChange >= stopGrace then
				local stopAlpha = 1 - math.exp(-16 * stepDt)
				self.SmoothedVel = self.SmoothedVel:Lerp(Vector3.zero, stopAlpha)
				self.SmoothedVelY += (0 - self.SmoothedVelY) * stopAlpha
			end
		end
		self.LastRootPos = rootPos
	end

	local animState = (char:GetAttribute("AnimState") :: string?) or "Idle"
	local isRagdolled = (char:GetAttribute("IsRagdolled") == true) or animState == "Launched" or animState == "Ragdoll"
	if isRagdolled then
		self.WasRagdolled = true
		self.WasAirborne = false
		self.LandingDip = 0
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
		self.WasAirborne = false
		self.LandingDip = 0
		self.FeetNeedReset = true
		self.SpringLeanPitch = 0
		self.SpringLeanPitchVel = 0
		self.SpringLeanRoll = 0
		self.SpringLeanRollVel = 0
		self.ClumsyFlail = 0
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
	local isGKSpread = isGK and ((char:GetAttribute("GKSpread") :: boolean?) == true)
	local chargeAlpha = (char:GetAttribute("ChargeAlpha") :: number?) or 0

	local previewCel = char:GetAttribute("PreviewCelebration") :: string?
	local equippedCel = char:GetAttribute("Celebration") :: string?
	local celebrationId = if (typeof(previewCel) == "string" and previewCel ~= "")
		then previewCel
		elseif (typeof(equippedCel) == "string" and equippedCel ~= "") then equippedCel
		else "cel_default_hop"

	local elapsed = math.max(0, timeNow - animStart)
	local actionPose = buildActionPose(animState, elapsed, animDir, celebrationId)
	local targetPose: PoseTable
	local usingIK = false

	if actionPose then
		targetPose = actionPose
		-- Lift grounded action/celebration poses cleanly onto raised lobby floor layers
		if self.SmoothedSurfaceDelta > 0.002 then
			local baseRoot = targetPose.RootJoint or ZERO_CF
			targetPose.RootJoint = CFrame.new(0, self.SmoothedSurfaceDelta, 0) * baseRoot
		end
		self.FeetNeedReset = true
	else
		targetPose, usingIK = self:_buildGroundedLocomotionPose(
			root,
			stepDt,
			timeNow,
			isSprinting,
			isGK,
			isGKSpread,
			chargeAlpha,
			animState,
			animDir,
			floorY,
			self.SmoothedSurfaceDelta
		)
	end

	local defaultBlendRate = if animState == "Celebrate"
		then 34
		elseif actionPose then 26
		elseif not usingIK then 20
		else 22
	local defaultAlpha = 1 - math.exp(-defaultBlendRate * stepDt)
	local ikLegAlpha = 1 - math.exp(-44 * stepDt)

	for _, name in JOINT_NAMES do
		local joint = self.Joints[name]
		local rest = self.RestC0[name]
		if joint and rest then
			local goalCF = targetPose[name] or ZERO_CF
			if name ~= "RootJoint" then
				goalCF = goalCF.Rotation
			end
			local curCF = self.CurrentPose[name] or ZERO_CF
			local isLegJoint = (
				name == "LeftHip"
				or name == "LeftKnee"
				or name == "LeftAnkle"
				or name == "RightHip"
				or name == "RightKnee"
				or name == "RightAnkle"
			)
			local blendAlpha = if usingIK and isLegJoint then ikLegAlpha else defaultAlpha
			local nextCF = curCF:Lerp(goalCF, blendAlpha)
			self.CurrentPose[name] = nextCF
			joint.C0 = rest * nextCF
		end
	end
end

return ProceduralAnimator
