--!strict
-- Procedural Skill Move Animator Overlay (Client):
-- Layers crisp, directional procedural Motor6D animations for Ball Roll (X)
-- and Elastico (C) directly over ProceduralAnimator for BOTH local and remote
-- players (replicated cleanly via AnimState / AnimStartTime / AnimDir).
-- - BallRoll: sole-of-boot lateral roll sweeping the ball across the body
-- - Elastico: two-phase outside-foot feint followed by explosive inside-foot snap cut

local SkillMoveAnimator = {}
SkillMoveAnimator.__index = SkillMoveAnimator

type PoseTable = { [string]: CFrame }
type Keyframe = { t: number, pose: PoseTable }

local ZERO_CF = CFrame.new()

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

-- Helper that mirrors leg & arm poses cleanly for left (-1) vs right (+1) direction
local function mirrorSidePose(side: number, rightBase: PoseTable): PoseTable
	if side >= 0 then
		return rightBase
	end

	-- Mirror X-translation, yaw, and roll; swap Left <-> Right limbs
	local function mirrorCF(cf: CFrame): CFrame
		local rx, ry, rz = cf:ToEulerAnglesYXZ()
		-- In YXZ: ry is yaw, rx is pitch, rz is roll -> negate yaw and roll, negate X position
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

-- Ball Roll (defined for rolling RIGHT, side = +1: left sole drags ball across to right)
local function buildBallRollPose(elapsed: number, side: number): PoseTable?
	if elapsed > 0.46 then
		return nil
	end

	local frames: { Keyframe } = {
		{
			-- Frame 1: Quick dip, plant right leg, lift left sole onto top of ball
			t = 0.0,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.18, 0) * CFrame.Angles(rad(-8), rad(10), rad(-6)),
				Waist = CFrame.Angles(rad(-8), rad(8), rad(-6)),
				Neck = CFrame.Angles(rad(10), rad(-10), 0),
				LeftHip = CFrame.Angles(rad(42), rad(14), rad(-6)),
				LeftKnee = CFrame.Angles(rad(-52), 0, 0),
				LeftAnkle = CFrame.Angles(rad(-18), 0, rad(12)),
				RightHip = CFrame.Angles(rad(14), 0, rad(14)),
				RightKnee = CFrame.Angles(rad(-28), 0, 0),
				RightAnkle = CFrame.Angles(rad(14), 0, rad(-14)),
				LeftShoulder = CFrame.Angles(rad(18), 0, rad(-34)),
				LeftElbow = CFrame.Angles(rad(44), 0, 0),
				RightShoulder = CFrame.Angles(rad(-16), 0, rad(42)),
				RightElbow = CFrame.Angles(rad(38), 0, 0),
			}),
		},
		{
			-- Frame 2: Mid sole-roll sweep across body toward +X (right)
			t = 0.16,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.24, -0.04) * CFrame.Angles(rad(-10), rad(-12), rad(-15)),
				Waist = CFrame.Angles(rad(-10), rad(-10), rad(-10)),
				Neck = CFrame.Angles(rad(12), rad(14), rad(10)),
				LeftHip = CFrame.Angles(rad(36), rad(-24), rad(16)),
				LeftKnee = CFrame.Angles(rad(-36), 0, 0),
				LeftAnkle = CFrame.Angles(rad(-22), rad(-14), rad(-16)),
				RightHip = CFrame.Angles(rad(20), rad(-6), rad(26)),
				RightKnee = CFrame.Angles(rad(-38), 0, 0),
				RightAnkle = CFrame.Angles(rad(18), 0, rad(-20)),
				LeftShoulder = CFrame.Angles(rad(-18), 0, rad(-46)),
				LeftElbow = CFrame.Angles(rad(42), 0, 0),
				RightShoulder = CFrame.Angles(rad(26), 0, rad(52)),
				RightElbow = CFrame.Angles(rad(46), 0, 0),
			}),
		},
		{
			-- Frame 3: Complete drag & wide lateral step-out into stride
			t = 0.32,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.16, -0.06) * CFrame.Angles(rad(-10), rad(-14), rad(-8)),
				Waist = CFrame.Angles(rad(-6), rad(-8), rad(-4)),
				Neck = CFrame.Angles(rad(10), rad(12), 0),
				LeftHip = CFrame.Angles(rad(18), rad(-10), rad(4)),
				LeftKnee = CFrame.Angles(rad(-24), 0, 0),
				LeftAnkle = CFrame.Angles(rad(8), 0, 0),
				RightHip = CFrame.Angles(rad(30), 0, rad(18)),
				RightKnee = CFrame.Angles(rad(-34), 0, 0),
				RightAnkle = CFrame.Angles(rad(10), 0, rad(-12)),
				LeftShoulder = CFrame.Angles(rad(12), 0, rad(-28)),
				LeftElbow = CFrame.Angles(rad(36), 0, 0),
				RightShoulder = CFrame.Angles(rad(-14), 0, rad(32)),
				RightElbow = CFrame.Angles(rad(38), 0, 0),
			}),
		},
		{
			t = 0.46,
			pose = {},
		},
	}

	return evalSequence(frames, elapsed)
end

-- Elastico (defined for cutting RIGHT, side = +1: outside-foot feint LEFT, explosive inside-foot snap RIGHT)
local function buildElasticoPose(elapsed: number, side: number): PoseTable?
	if elapsed > 0.52 then
		return nil
	end

	local frames: { Keyframe } = {
		{
			-- Frame 1: Quick coil
			t = 0.0,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.22, 0) * CFrame.Angles(rad(-10), rad(12), rad(10)),
				Waist = CFrame.Angles(rad(-10), rad(10), rad(8)),
				Neck = CFrame.Angles(rad(10), rad(-10), 0),
				LeftHip = CFrame.Angles(rad(22), 0, rad(-12)),
				LeftKnee = CFrame.Angles(rad(-36), 0, 0),
				LeftAnkle = CFrame.Angles(rad(16), 0, rad(10)),
				RightHip = CFrame.Angles(rad(34), rad(18), rad(-6)),
				RightKnee = CFrame.Angles(rad(-48), 0, 0),
				RightAnkle = CFrame.Angles(rad(-16), rad(20), rad(14)),
				LeftShoulder = CFrame.Angles(rad(-14), 0, rad(-42)),
				LeftElbow = CFrame.Angles(rad(48), 0, 0),
				RightShoulder = CFrame.Angles(rad(24), 0, rad(36)),
				RightElbow = CFrame.Angles(rad(44), 0, 0),
			}),
		},
		{
			-- Frame 2 (Peak of Feint): Hard shoulder drop left (-side) + outside-of-boot flick left
			t = 0.17,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.28, -0.02) * CFrame.Angles(rad(-14), rad(22), rad(18)),
				Waist = CFrame.Angles(rad(-12), rad(18), rad(14)),
				Neck = CFrame.Angles(rad(14), rad(-22), rad(-12)),
				LeftHip = CFrame.Angles(rad(24), 0, rad(-20)),
				LeftKnee = CFrame.Angles(rad(-46), 0, 0),
				LeftAnkle = CFrame.Angles(rad(22), 0, rad(16)),
				RightHip = CFrame.Angles(rad(48), rad(28), rad(-14)),
				RightKnee = CFrame.Angles(rad(-32), 0, 0),
				RightAnkle = CFrame.Angles(rad(-22), rad(28), rad(20)),
				LeftShoulder = CFrame.Angles(rad(-24), 0, rad(-54)),
				LeftElbow = CFrame.Angles(rad(52), 0, 0),
				RightShoulder = CFrame.Angles(rad(36), 0, rad(46)),
				RightElbow = CFrame.Angles(rad(48), 0, 0),
			}),
		},
		{
			-- Frame 3 (Explosive Snap Cut): Whip hips & inside-of-boot sharply RIGHT (+side)
			t = 0.31,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.16, -0.12) * CFrame.Angles(rad(-14), rad(-26), rad(-20)),
				Waist = CFrame.Angles(rad(-10), rad(-22), rad(-14)),
				Neck = CFrame.Angles(rad(14), rad(24), rad(12)),
				LeftHip = CFrame.Angles(rad(-12), rad(-10), rad(-10)),
				LeftKnee = CFrame.Angles(rad(-22), 0, 0),
				LeftAnkle = CFrame.Angles(rad(16), 0, rad(8)),
				RightHip = CFrame.Angles(rad(58), rad(-24), rad(28)),
				RightKnee = CFrame.Angles(rad(-20), 0, 0),
				RightAnkle = CFrame.Angles(rad(-14), rad(-26), rad(-18)),
				LeftShoulder = CFrame.Angles(rad(42), 0, rad(-44)),
				LeftElbow = CFrame.Angles(rad(54), 0, 0),
				RightShoulder = CFrame.Angles(rad(-36), 0, rad(58)),
				RightElbow = CFrame.Angles(rad(44), 0, 0),
			}),
		},
		{
			-- Frame 4: Explosive sprint exit in cut direction
			t = 0.44,
			pose = mirrorSidePose(side, {
				RootJoint = CFrame.new(0, -0.12, -0.08) * CFrame.Angles(rad(-12), rad(-10), rad(-8)),
				Waist = CFrame.Angles(rad(-8), rad(-8), rad(-4)),
				Neck = CFrame.Angles(rad(12), rad(8), 0),
				LeftHip = CFrame.Angles(rad(30), 0, rad(-6)),
				LeftKnee = CFrame.Angles(rad(-36), 0, 0),
				RightHip = CFrame.Angles(rad(-10), 0, rad(10)),
				RightKnee = CFrame.Angles(rad(-18), 0, 0),
				LeftShoulder = CFrame.Angles(rad(-18), 0, rad(-26)),
				RightShoulder = CFrame.Angles(rad(24), 0, rad(28)),
			}),
		},
		{
			t = 0.52,
			pose = {},
		},
	}

	return evalSequence(frames, elapsed)
end

function SkillMoveAnimator.new()
	local self = setmetatable({}, SkillMoveAnimator)
	return self
end

function SkillMoveAnimator:apply(character: Model, animator: any, dt: number, timeNow: number)
	if not character or not character.Parent or not animator then
		return
	end
	if character:GetAttribute("IsRagdolled") == true then
		return
	end

	local animState = (character:GetAttribute("AnimState") :: string?) or "Idle"
	if animState ~= "BallRoll" and animState ~= "Elastico" then
		return
	end

	local animStart = (character:GetAttribute("AnimStartTime") :: number?) or timeNow
	local animDir = (character:GetAttribute("AnimDir") :: number?) or 1
	local side = if animDir < 0 then -1 else 1
	local elapsed = math.max(0, timeNow - animStart)

	local pose: PoseTable? = if animState == "BallRoll"
		then buildBallRollPose(elapsed, side)
		else buildElasticoPose(elapsed, side)

	if not pose then
		return
	end

	local joints = animator.Joints
	local restC0 = animator.RestC0
	local currentPose = animator.CurrentPose
	if not joints or not restC0 or not currentPose then
		return
	end

	local alpha = 1 - math.exp(-26 * math.min(dt, 0.05))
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

	animator.FeetNeedReset = true
end

return SkillMoveAnimator
