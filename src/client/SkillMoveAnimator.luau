--!strict
-- Exclusive Procedural Skill Move Animator (Client):
-- Takes full exclusive control of all 15 Motor6D joints during Ball Roll (X)
-- and Elastico (C) so ProceduralAnimator's leg IK never fights or dampens the
-- footwork! Works identically for BOTH local and remote players via replicated
-- AnimState / AnimStartTime / AnimDir attributes.
-- - BallRoll: plants support foot, climbs opposite sole onto the ball, sweeps
--   the leg across the body with angled cleat, and steps cleanly into stride.
-- - Elastico: plants support foot, swings working foot far outward for a hard
--   outside-of-boot shoulder feint, then whips the leg & inside-of-boot violently
--   across the body into an explosive sprint cut.

local SkillMoveAnimator = {}
SkillMoveAnimator.__index = SkillMoveAnimator

type PoseTable = { [string]: CFrame }
type Keyframe = { t: number, pose: PoseTable }

local ZERO_CF = CFrame.new()

local BALL_ROLL_MAX_DUR = 0.50
local ELASTICO_MAX_DUR = 0.56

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

local function rad(deg: number): number
	return math.rad(deg)
end

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

local function lerpPose(a: PoseTable, b: PoseTable, alpha: number): PoseTable
	local out: PoseTable = {}
	local t = clamp01(alpha)
	for _, name in JOINT_NAMES do
		local ca = a[name]
		local cb = b[name]
		if ca ~= nil or cb ~= nil then
			out[name] = (ca or ZERO_CF):Lerp(cb or ZERO_CF, t)
		end
	end
	return out
end

local function evalSequence(frames: { Keyframe }, elapsed: number): PoseTable
	if elapsed <= frames[1].t then
		return frames[1].pose
	end
	for i = 1, #frames - 1 do
		local a = frames[i]
		local b = frames[i + 1]
		if elapsed <= b.t then
			local u = (elapsed - a.t) / math.max(b.t - a.t, 0.0001)
			local smooth = u * u * (3 - 2 * u)
			return lerpPose(a.pose, b.pose, smooth)
		end
	end
	return frames[#frames].pose
end

-- Exact YZ-plane mirror for left (-1) vs right (+1) direction
local function mirrorSidePose(side: number, rightBase: PoseTable): PoseTable
	if side >= 0 then
		return rightBase
	end

	local function mirrorCF(cf: CFrame): CFrame
		local rx, ry, rz = cf:ToEulerAnglesYXZ()
		return CFrame.new(-cf.X, cf.Y, cf.Z) * CFrame.fromEulerAnglesYXZ(rx, -ry, -rz)
	end

	local out: PoseTable = {}
	local swapPairs: { [string]: string } = {
		LeftShoulder = "RightShoulder",
		RightShoulder = "LeftShoulder",
		LeftElbow = "RightElbow",
		RightElbow = "LeftElbow",
		LeftWrist = "RightWrist",
		RightWrist = "LeftWrist",
		LeftHip = "RightHip",
		RightHip = "LeftHip",
		LeftKnee = "RightKnee",
		RightKnee = "LeftKnee",
		LeftAnkle = "RightAnkle",
		RightAnkle = "LeftAnkle",
	}

	for name, cf in rightBase do
		local targetName = swapPairs[name] or name
		out[targetName] = mirrorCF(cf)
	end
	return out
end

-- Ball Roll (authored for rolling RIGHT, side = +1: left foot climbs onto ball
-- and sweeps it across to the right while the right leg drives laterally)
local function buildBallRollPose(elapsed: number, side: number): PoseTable?
	if elapsed > BALL_ROLL_MAX_DUR then
		return nil
	end

	local frames: { Keyframe } = {
		{
			-- 0.00s: Quick dip, plant right foot, lift left foot high & forward onto top of ball
			t = 0.00,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.18, 0) * CFrame.Angles(rad(-10), rad(12), rad(-5)),
				Waist = CFrame.Angles(rad(-8), rad(10), rad(-5)),
				Neck = CFrame.Angles(rad(10), rad(-12), 0),
				LeftHip = CFrame.Angles(rad(58), rad(14), rad(-14)),
				LeftKnee = CFrame.Angles(rad(-52), 0, 0),
				LeftAnkle = CFrame.Angles(rad(-28), rad(-8), rad(14)),
				RightHip = CFrame.Angles(rad(18), 0, rad(12)),
				RightKnee = CFrame.Angles(rad(-32), 0, 0),
				RightAnkle = CFrame.Angles(rad(18), 0, rad(-12)),
				LeftShoulder = CFrame.Angles(rad(22), 0, rad(-40)),
				LeftElbow = CFrame.Angles(rad(48), 0, 0),
				RightShoulder = CFrame.Angles(rad(-18), 0, rad(44)),
				RightElbow = CFrame.Angles(rad(40), 0, 0),
			}),
		},
		{
			-- 0.14s: Sole pressed squarely onto ball, starting lateral drag across center
			t = 0.14,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.26, -0.02) * CFrame.Angles(rad(-12), rad(-4), rad(-12)),
				Waist = CFrame.Angles(rad(-10), rad(-4), rad(-8)),
				Neck = CFrame.Angles(rad(12), rad(8), rad(8)),
				LeftHip = CFrame.Angles(rad(52), rad(-6), rad(6)),
				LeftKnee = CFrame.Angles(rad(-34), 0, 0),
				LeftAnkle = CFrame.Angles(rad(-24), rad(-12), rad(-6)),
				RightHip = CFrame.Angles(rad(16), 0, rad(24)),
				RightKnee = CFrame.Angles(rad(-42), 0, 0),
				RightAnkle = CFrame.Angles(rad(24), 0, rad(-22)),
				LeftShoulder = CFrame.Angles(rad(-6), 0, rad(-48)),
				LeftElbow = CFrame.Angles(rad(46), 0, 0),
				RightShoulder = CFrame.Angles(rad(16), 0, rad(52)),
				RightElbow = CFrame.Angles(rad(44), 0, 0),
			}),
		},
		{
			-- 0.28s: Full sole sweep across the front of the body to the right + wide lateral push
			t = 0.28,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.24, -0.06) * CFrame.Angles(rad(-12), rad(-20), rad(-18)),
				Waist = CFrame.Angles(rad(-10), rad(-12), rad(-10)),
				Neck = CFrame.Angles(rad(14), rad(24), rad(14)),
				LeftHip = CFrame.Angles(rad(42), rad(-26), rad(34)),
				LeftKnee = CFrame.Angles(rad(-24), 0, 0),
				LeftAnkle = CFrame.Angles(rad(-20), rad(-18), rad(-18)),
				RightHip = CFrame.Angles(rad(28), rad(-8), rad(30)),
				RightKnee = CFrame.Angles(rad(-44), 0, 0),
				RightAnkle = CFrame.Angles(rad(18), 0, rad(-24)),
				LeftShoulder = CFrame.Angles(rad(-26), 0, rad(-52)),
				LeftElbow = CFrame.Angles(rad(44), 0, 0),
				RightShoulder = CFrame.Angles(rad(32), 0, rad(56)),
				RightElbow = CFrame.Angles(rad(48), 0, 0),
			}),
		},
		{
			-- 0.39s: Left foot steps down on new lane while right knee drives forward into stride
			t = 0.39,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.14, -0.08) * CFrame.Angles(rad(-12), rad(-10), rad(-8)),
				Waist = CFrame.Angles(rad(-6), rad(-6), rad(-4)),
				Neck = CFrame.Angles(rad(12), rad(10), 0),
				LeftHip = CFrame.Angles(rad(12), rad(-6), rad(8)),
				LeftKnee = CFrame.Angles(rad(-22), 0, 0),
				LeftAnkle = CFrame.Angles(rad(14), 0, rad(-6)),
				RightHip = CFrame.Angles(rad(48), 0, rad(14)),
				RightKnee = CFrame.Angles(rad(-62), 0, 0),
				RightAnkle = CFrame.Angles(rad(-10), 0, rad(-8)),
				LeftShoulder = CFrame.Angles(rad(22), 0, rad(-28)),
				LeftElbow = CFrame.Angles(rad(42), 0, 0),
				RightShoulder = CFrame.Angles(rad(-20), 0, rad(30)),
				RightElbow = CFrame.Angles(rad(42), 0, 0),
			}),
		},
		{
			-- 0.50s: Smooth athletic exit into locomotion
			t = BALL_ROLL_MAX_DUR,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.16, 0) * CFrame.Angles(rad(-10), 0, 0),
				Waist = CFrame.Angles(rad(-4), 0, 0),
				Neck = CFrame.Angles(rad(10), 0, 0),
				LeftHip = CFrame.Angles(rad(12), 0, rad(-4)),
				LeftKnee = CFrame.Angles(rad(-22), 0, 0),
				LeftAnkle = CFrame.Angles(rad(14), 0, 0),
				RightHip = CFrame.Angles(rad(18), 0, rad(4)),
				RightKnee = CFrame.Angles(rad(-26), 0, 0),
				RightAnkle = CFrame.Angles(rad(10), 0, 0),
				LeftShoulder = CFrame.Angles(rad(8), 0, rad(-18)),
				LeftElbow = CFrame.Angles(rad(36), 0, 0),
				RightShoulder = CFrame.Angles(rad(-8), 0, rad(18)),
				RightElbow = CFrame.Angles(rad(36), 0, 0),
			}),
		},
	}

	return evalSequence(frames, elapsed)
end

-- Elastico / Flip-Flap (authored for cutting RIGHT, side = +1:
-- Left foot fakes LEFT with outside of boot + big shoulder drop, then whips violently
-- RIGHT with inside of boot into an explosive burst stride. Mirrored for cutting LEFT
-- using the Right foot!)
local function buildElasticoPose(elapsed: number, side: number): PoseTable?
	if elapsed > ELASTICO_MAX_DUR then
		return nil
	end

	local frames: { Keyframe } = {
		{
			-- 0.00s: Low coil, plant right leg, cock left leg forward
			t = 0.00,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.22, 0) * CFrame.Angles(rad(-12), rad(12), rad(8)),
				Waist = CFrame.Angles(rad(-10), rad(10), rad(8)),
				Neck = CFrame.Angles(rad(10), rad(-10), 0),
				RightHip = CFrame.Angles(rad(24), 0, rad(10)),
				RightKnee = CFrame.Angles(rad(-42), 0, 0),
				RightAnkle = CFrame.Angles(rad(20), 0, rad(-10)),
				LeftHip = CFrame.Angles(rad(36), rad(16), rad(-14)),
				LeftKnee = CFrame.Angles(rad(-52), 0, 0),
				LeftAnkle = CFrame.Angles(rad(-18), rad(16), rad(-14)),
				LeftShoulder = CFrame.Angles(rad(-18), 0, rad(-44)),
				LeftElbow = CFrame.Angles(rad(48), 0, 0),
				RightShoulder = CFrame.Angles(rad(26), 0, rad(40)),
				RightElbow = CFrame.Angles(rad(46), 0, 0),
			}),
		},
		{
			-- 0.17s (Peak of Fake): Hard shoulder drop LEFT + outside-of-left-boot slap LEFT
			t = 0.17,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.32, -0.02) * CFrame.Angles(rad(-15), rad(24), rad(22)),
				Waist = CFrame.Angles(rad(-14), rad(22), rad(16)),
				Neck = CFrame.Angles(rad(14), rad(10), rad(-10)),
				RightHip = CFrame.Angles(rad(26), 0, rad(22)),
				RightKnee = CFrame.Angles(rad(-50), 0, 0),
				RightAnkle = CFrame.Angles(rad(24), 0, rad(-18)),
				LeftHip = CFrame.Angles(rad(54), rad(26), rad(-36)),
				LeftKnee = CFrame.Angles(rad(-28), 0, 0),
				LeftAnkle = CFrame.Angles(rad(-24), rad(24), rad(-22)),
				LeftShoulder = CFrame.Angles(rad(-28), 0, rad(-60)),
				LeftElbow = CFrame.Angles(rad(54), 0, 0),
				RightShoulder = CFrame.Angles(rad(44), 0, rad(50)),
				RightElbow = CFrame.Angles(rad(50), 0, 0),
			}),
		},
		{
			-- 0.32s (Explosive Whip Snap): Left leg whips 66 degrees across to RIGHT with inside of boot!
			t = 0.32,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.14, -0.14) * CFrame.Angles(rad(-14), rad(-28), rad(-22)),
				Waist = CFrame.Angles(rad(-10), rad(-24), rad(-16)),
				Neck = CFrame.Angles(rad(14), rad(28), rad(14)),
				RightHip = CFrame.Angles(rad(-18), rad(-10), rad(16)),
				RightKnee = CFrame.Angles(rad(-24), 0, 0),
				RightAnkle = CFrame.Angles(rad(-22), 0, rad(-10)),
				LeftHip = CFrame.Angles(rad(66), rad(-34), rad(30)),
				LeftKnee = CFrame.Angles(rad(-20), 0, 0),
				LeftAnkle = CFrame.Angles(rad(-12), rad(-28), rad(18)),
				LeftShoulder = CFrame.Angles(rad(48), 0, rad(-48)),
				LeftElbow = CFrame.Angles(rad(56), 0, 0),
				RightShoulder = CFrame.Angles(rad(-42), 0, rad(62)),
				RightElbow = CFrame.Angles(rad(44), 0, 0),
			}),
		},
		{
			-- 0.45s: Explosive sprint exit step driving forward-right
			t = 0.45,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.12, -0.10) * CFrame.Angles(rad(-14), rad(-12), rad(-10)),
				Waist = CFrame.Angles(rad(-8), rad(-8), rad(-5)),
				Neck = CFrame.Angles(rad(12), rad(10), 0),
				LeftHip = CFrame.Angles(rad(10), rad(-4), rad(6)),
				LeftKnee = CFrame.Angles(rad(-20), 0, 0),
				LeftAnkle = CFrame.Angles(rad(12), 0, rad(-4)),
				RightHip = CFrame.Angles(rad(58), 0, rad(12)),
				RightKnee = CFrame.Angles(rad(-68), 0, 0),
				RightAnkle = CFrame.Angles(rad(-14), 0, rad(-8)),
				LeftShoulder = CFrame.Angles(rad(-24), 0, rad(-30)),
				LeftElbow = CFrame.Angles(rad(44), 0, 0),
				RightShoulder = CFrame.Angles(rad(34), 0, rad(32)),
				RightElbow = CFrame.Angles(rad(46), 0, 0),
			}),
		},
		{
			-- 0.56s: Clean sprint handoff back to locomotion IK
			t = ELASTICO_MAX_DUR,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.16, 0) * CFrame.Angles(rad(-12), 0, 0),
				Waist = CFrame.Angles(rad(-6), 0, 0),
				Neck = CFrame.Angles(rad(10), 0, 0),
				LeftHip = CFrame.Angles(rad(-8), 0, rad(-4)),
				LeftKnee = CFrame.Angles(rad(-22), 0, 0),
				LeftAnkle = CFrame.Angles(rad(12), 0, 0),
				RightHip = CFrame.Angles(rad(24), 0, rad(4)),
				RightKnee = CFrame.Angles(rad(-32), 0, 0),
				RightAnkle = CFrame.Angles(rad(8), 0, 0),
				LeftShoulder = CFrame.Angles(rad(-10), 0, rad(-20)),
				LeftElbow = CFrame.Angles(rad(38), 0, 0),
				RightShoulder = CFrame.Angles(rad(14), 0, rad(20)),
				RightElbow = CFrame.Angles(rad(38), 0, 0),
			}),
		},
	}

	return evalSequence(frames, elapsed)
end

function SkillMoveAnimator.new()
	local self = setmetatable({}, SkillMoveAnimator)
	return self
end

function SkillMoveAnimator:isActive(character: Model?, timeNow: number): boolean
	if not character or not character.Parent then
		return false
	end
	if character:GetAttribute("IsRagdolled") == true then
		return false
	end
	local animState = (character:GetAttribute("AnimState") :: string?) or "Idle"
	if animState ~= "BallRoll" and animState ~= "Elastico" then
		return false
	end
	local animStart = (character:GetAttribute("AnimStartTime") :: number?) or timeNow
	local elapsed = math.max(0, timeNow - animStart)
	local maxDur = if animState == "BallRoll" then BALL_ROLL_MAX_DUR else ELASTICO_MAX_DUR
	return elapsed <= maxDur
end

function SkillMoveAnimator:apply(character: Model, animator: any, dt: number, timeNow: number): boolean
	if not self:isActive(character, timeNow) or not animator then
		return false
	end

	local animState = (character:GetAttribute("AnimState") :: string?) or "Idle"
	local animStart = (character:GetAttribute("AnimStartTime") :: number?) or timeNow
	local animDir = (character:GetAttribute("AnimDir") :: number?) or 1
	local side = if animDir < 0 then -1 else 1
	local elapsed = math.max(0, timeNow - animStart)

	local pose: PoseTable? = if animState == "BallRoll"
		then buildBallRollPose(elapsed, side)
		else buildElasticoPose(elapsed, side)

	if not pose then
		return false
	end

	local joints = animator.Joints
	local restC0 = animator.RestC0
	local currentPose = animator.CurrentPose
	if not joints or not restC0 or not currentPose then
		return false
	end

	-- Keep ProceduralAnimator root tracking synced while we own the joints exclusively
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		animator.LastRootPos = root.Position
	end
	animator.FeetNeedReset = true

	-- Snappy blend so every foot lift, sole sweep, and inside-foot whip hits at full amplitude
	local clampedDt = math.min(dt, 0.05)
	local blendRate = if elapsed < 0.06 then 32 else 52
	local alpha = 1 - math.exp(-blendRate * clampedDt)
	local surfaceDelta = if typeof(animator.SmoothedSurfaceDelta) == "number" then animator.SmoothedSurfaceDelta else 0

	for _, name in JOINT_NAMES do
		local joint = joints[name]
		local rest = restC0[name]
		if joint and rest and joint.Enabled then
			local goalCF = pose[name] or ZERO_CF
			if name == "RootJoint" and surfaceDelta > 0.002 then
				goalCF = CFrame.new(0, surfaceDelta, 0) * goalCF
			elseif name ~= "RootJoint" then
				goalCF = goalCF.Rotation
			end
			local curCF = currentPose[name] or ZERO_CF
			local nextCF = curCF:Lerp(goalCF, alpha)
			currentPose[name] = nextCF
			joint.C0 = rest * nextCF
		end
	end

	return true
end

return SkillMoveAnimator
