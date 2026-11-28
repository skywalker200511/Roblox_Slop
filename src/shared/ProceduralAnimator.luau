--!strict
-- Smooth 60Hz procedural Motor6D animation engine for athletic footballer rigs
-- (works for both Player and Goalkeeper models with zero external animation IDs).
-- Uses cached rest C0 transforms so Roblox's default Animator never overrides poses.

local ProceduralAnimator = {}
ProceduralAnimator.__index = ProceduralAnimator

export type JointMap = { [string]: Motor6D }
export type PoseTable = { [string]: CFrame }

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

-- Keyframe helper: evaluates a piecewise-linear sequence of {t, pose}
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
			-- Smoothstep easing for crisp, athletic motion
			alpha = alpha * alpha * (3 - 2 * alpha)
			return lerpPose(f0.pose, f1.pose, alpha)
		end
	end
	return frames[#frames].pose
end

function ProceduralAnimator.new(character: Model)
	local self = setmetatable({}, ProceduralAnimator)
	self.Character = character
	self.Joints = {} :: JointMap
	self.RestC0 = {} :: PoseTable
	self.CurrentPose = {} :: PoseTable
	self.RunPhase = 0
	self.DribbleTapTimer = 0
	self.DribbleFootSide = 1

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

-- Locomotion poses (Idle, Run, Sprint, Charge)
local function buildLocomotionPose(speed: number, isSprinting: boolean, runPhase: number, timeNow: number, isGK: boolean, chargeAlpha: number, curveBias: number): PoseTable
	local pose: PoseTable = {}

	if speed < 1.2 then
		-- Athletic ready stance (goalkeeper slightly wider & lower)
		local breathe = math.sin(timeNow * 2.6)
		local crouchY = if isGK then -0.30 else -0.08
		local kneeBend = if isGK then -26 else -10
		local hipLift = if isGK then 14 else 6
		local armOut = if isGK then 26 else 8
		local elbowForward = if isGK then 52 else 18

		pose.RootJoint = CFrame.new(0, crouchY + breathe * 0.03, 0) * CFrame.Angles(rad(if isGK then -10 else -3), 0, 0)
		pose.Waist = CFrame.Angles(rad(if isGK then -10 else -4 + breathe * 1.5), 0, 0)
		pose.Neck = CFrame.Angles(rad(if isGK then 16 else 4), 0, 0)
		pose.LeftHip = CFrame.Angles(rad(hipLift), 0, rad(if isGK then -10 else -3))
		pose.RightHip = CFrame.Angles(rad(hipLift), 0, rad(if isGK then 10 else 3))
		pose.LeftKnee = CFrame.Angles(rad(kneeBend), 0, 0)
		pose.RightKnee = CFrame.Angles(rad(kneeBend), 0, 0)
		pose.LeftShoulder = CFrame.Angles(rad(if isGK then 22 else 4), 0, rad(-armOut))
		pose.RightShoulder = CFrame.Angles(rad(if isGK then 22 else 4), 0, rad(armOut))
		pose.LeftElbow = CFrame.Angles(rad(elbowForward), 0, 0)
		pose.RightElbow = CFrame.Angles(rad(elbowForward), 0, 0)
	else
		local norm = clamp01(speed / 30)
		local strideAmp = if isSprinting then 58 else (30 + norm * 22)
		local armAmp = if isSprinting then 56 else (26 + norm * 20)
		local leanFwd = if isSprinting then -18 else (-6 - norm * 8)

		local s = math.sin(runPhase)
		local c = math.cos(runPhase)
		local bob = math.abs(s) * (if isSprinting then 0.24 else 0.14)

		local leftHipX = s * strideAmp
		local rightHipX = -s * strideAmp

		-- Trailing/lifting knee bends naturally backward (negative X)
		local leftKneeX = -math.max(0, -c) * (if isSprinting then 74 else 52) - 10
		local rightKneeX = -math.max(0, c) * (if isSprinting then 74 else 52) - 10

		pose.RootJoint = CFrame.new(0, bob - 0.10, 0) * CFrame.Angles(rad(leanFwd), rad(s * 6), rad(-s * 3))
		pose.Waist = CFrame.Angles(rad(leanFwd * 0.45), rad(-s * 12), 0)
		pose.Neck = CFrame.Angles(rad(-leanFwd * 0.85), rad(s * 6), 0)

		pose.LeftHip = CFrame.Angles(rad(leftHipX), 0, rad(-2))
		pose.RightHip = CFrame.Angles(rad(rightHipX), 0, rad(2))
		pose.LeftKnee = CFrame.Angles(rad(leftKneeX), 0, 0)
		pose.RightKnee = CFrame.Angles(rad(rightKneeX), 0, 0)

		pose.LeftShoulder = CFrame.Angles(rad(-s * armAmp), 0, rad(-8))
		pose.RightShoulder = CFrame.Angles(rad(s * armAmp), 0, rad(8))
		pose.LeftElbow = CFrame.Angles(rad(if isSprinting then 88 else 58), 0, 0)
		pose.RightElbow = CFrame.Angles(rad(if isSprinting then 88 else 58), 0, 0)
	end

	-- Subtle shot wind-up lean while holding shot charge
	if chargeAlpha > 0.02 then
		local windup: PoseTable = {
			RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(-8), rad(-18 * chargeAlpha), rad(curveBias * 14 * chargeAlpha)),
			Waist = CFrame.Angles(rad(-6), rad(-14 * chargeAlpha), rad(curveBias * 10 * chargeAlpha)),
			RightHip = CFrame.Angles(rad(-42 * chargeAlpha), 0, rad(10 * chargeAlpha)),
			RightKnee = CFrame.Angles(rad(-68 * chargeAlpha), 0, 0),
			LeftShoulder = CFrame.Angles(rad(22 * chargeAlpha), 0, rad(-34 * chargeAlpha)),
			RightShoulder = CFrame.Angles(rad(-26 * chargeAlpha), 0, rad(20 * chargeAlpha)),
		}
		pose = lerpPose(pose, windup, math.min(0.65, chargeAlpha * 0.7))
	end

	return pose
end

-- Action-specific procedural keyframe sequences
local function buildActionPose(state: string, elapsed: number, animDir: number): PoseTable?
	if state == "NormalShot" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.15, 0) * CFrame.Angles(rad(-6), rad(-24), rad(8)),
					Waist = CFrame.Angles(rad(-8), rad(-20), 0),
					Neck = CFrame.Angles(rad(10), rad(24), 0),
					LeftHip = CFrame.Angles(rad(24), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-24), 0, 0),
					RightHip = CFrame.Angles(rad(-68), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-82), 0, 0),
					LeftShoulder = CFrame.Angles(rad(35), 0, rad(-42)),
					LeftElbow = CFrame.Angles(rad(45), 0, 0),
					RightShoulder = CFrame.Angles(rad(-42), 0, rad(22)),
					RightElbow = CFrame.Angles(rad(35), 0, 0),
				},
			},
			{
				t = 0.11,
				pose = {
					RootJoint = CFrame.new(0, -0.05, -0.25) * CFrame.Angles(rad(10), rad(22), rad(-10)),
					Waist = CFrame.Angles(rad(12), rad(24), 0),
					Neck = CFrame.Angles(rad(-8), rad(-18), 0),
					LeftHip = CFrame.Angles(rad(-18), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-12), 0, 0),
					RightHip = CFrame.Angles(rad(82), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-10), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-45), 0, rad(-35)),
					LeftElbow = CFrame.Angles(rad(50), 0, 0),
					RightShoulder = CFrame.Angles(rad(48), 0, rad(24)),
					RightElbow = CFrame.Angles(rad(42), 0, 0),
				},
			},
			{
				t = 0.34,
				pose = {
					RootJoint = CFrame.new(0, -0.04, 0) * CFrame.Angles(rad(4), rad(12), rad(-4)),
					Waist = CFrame.Angles(rad(4), rad(10), 0),
					RightHip = CFrame.Angles(rad(34), 0, 0),
					RightKnee = CFrame.Angles(rad(-24), 0, 0),
					LeftHip = CFrame.Angles(rad(-8), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-12), 0, rad(-16)),
					RightShoulder = CFrame.Angles(rad(22), 0, rad(14)),
				},
			},
		}, elapsed)
	elseif state == "CurveShot" then
		-- Distinct open-hip finesse lean + sweeping wrap-around inside-foot whip
		local side = if animDir ~= 0 then animDir else 1
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.22, 0) * CFrame.Angles(rad(-8), rad(-34 * side), rad(24 * side)),
					Waist = CFrame.Angles(rad(-6), rad(-24 * side), rad(14 * side)),
					Neck = CFrame.Angles(rad(10), rad(34 * side), rad(-14 * side)),
					LeftHip = CFrame.Angles(rad(20), 0, rad(-16)),
					LeftKnee = CFrame.Angles(rad(-28), 0, 0),
					RightHip = CFrame.Angles(rad(-52), rad(-28 * side), rad(28)),
					RightKnee = CFrame.Angles(rad(-74), 0, 0),
					LeftShoulder = CFrame.Angles(rad(25), 0, rad(-64)),
					LeftElbow = CFrame.Angles(rad(35), 0, 0),
					RightShoulder = CFrame.Angles(rad(-20), 0, rad(48)),
					RightElbow = CFrame.Angles(rad(40), 0, 0),
				},
			},
			{
				t = 0.16,
				pose = {
					RootJoint = CFrame.new(0, -0.10, -0.2) * CFrame.Angles(rad(12), rad(38 * side), rad(22 * side)),
					Waist = CFrame.Angles(rad(10), rad(34 * side), rad(10 * side)),
					Neck = CFrame.Angles(rad(-6), rad(-28 * side), rad(-12 * side)),
					LeftHip = CFrame.Angles(rad(-16), 0, rad(-12)),
					LeftKnee = CFrame.Angles(rad(-16), 0, 0),
					RightHip = CFrame.Angles(rad(72), rad(38 * side), rad(-18)),
					RightKnee = CFrame.Angles(rad(-18), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-36), 0, rad(-58)),
					LeftElbow = CFrame.Angles(rad(45), 0, 0),
					RightShoulder = CFrame.Angles(rad(54), 0, rad(32)),
					RightElbow = CFrame.Angles(rad(60), 0, 0),
				},
			},
			{
				t = 0.44,
				pose = {
					RootJoint = CFrame.new(0, -0.05, 0) * CFrame.Angles(rad(4), rad(14 * side), rad(6 * side)),
					Waist = CFrame.Angles(rad(4), rad(10 * side), 0),
					RightHip = CFrame.Angles(rad(22), rad(14 * side), 0),
					RightKnee = CFrame.Angles(rad(-22), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "RainbowFlick" then
		-- Athletic dip + sharp back-heel flick up behind the back
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.32, 0) * CFrame.Angles(rad(-24), 0, 0),
					Waist = CFrame.Angles(rad(-22), 0, 0),
					Neck = CFrame.Angles(rad(28), 0, 0),
					LeftHip = CFrame.Angles(rad(34), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-42), 0, 0),
					RightHip = CFrame.Angles(rad(-22), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-35), 0, 0),
					LeftShoulder = CFrame.Angles(rad(28), 0, rad(-42)),
					RightShoulder = CFrame.Angles(rad(28), 0, rad(42)),
					LeftElbow = CFrame.Angles(rad(40), 0, 0),
					RightElbow = CFrame.Angles(rad(40), 0, 0),
				},
			},
			{
				t = 0.14,
				pose = {
					RootJoint = CFrame.new(0, 0.35, -0.15) * CFrame.Angles(rad(-32), rad(8), 0),
					Waist = CFrame.Angles(rad(-26), 0, 0),
					Neck = CFrame.Angles(rad(36), 0, 0),
					LeftHip = CFrame.Angles(rad(18), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-22), 0, 0),
					RightHip = CFrame.Angles(rad(-58), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-118), 0, 0), -- Sharp heel flick up!
					LeftShoulder = CFrame.Angles(rad(-18), 0, rad(-62)),
					RightShoulder = CFrame.Angles(rad(-18), 0, rad(62)),
					LeftElbow = CFrame.Angles(rad(30), 0, 0),
					RightElbow = CFrame.Angles(rad(30), 0, 0),
				},
			},
			{
				t = 0.42,
				pose = {
					RootJoint = CFrame.new(0, 0, 0) * CFrame.Angles(rad(-6), 0, 0),
					Waist = CFrame.Angles(rad(-4), 0, 0),
					Neck = CFrame.Angles(rad(24), 0, 0), -- Look up at the lifted ball
					RightHip = CFrame.Angles(rad(10), 0, 0),
					RightKnee = CFrame.Angles(rad(-14), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "Volley" then
		-- Side-lean airborne sweeping strike
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, 0.45, 0) * CFrame.Angles(rad(6), rad(-28), rad(34)),
					Waist = CFrame.Angles(rad(6), rad(-22), rad(16)),
					Neck = CFrame.Angles(rad(4), rad(26), rad(-24)),
					LeftHip = CFrame.Angles(rad(32), 0, rad(-14)),
					LeftKnee = CFrame.Angles(rad(-58), 0, 0),
					RightHip = CFrame.Angles(rad(-36), 0, rad(42)),
					RightKnee = CFrame.Angles(rad(-72), 0, 0),
					LeftShoulder = CFrame.Angles(rad(15), 0, rad(-76)),
					RightShoulder = CFrame.Angles(rad(-20), 0, rad(64)),
				},
			},
			{
				t = 0.14,
				pose = {
					RootJoint = CFrame.new(0, 0.72, -0.2) * CFrame.Angles(rad(18), rad(34), rad(42)),
					Waist = CFrame.Angles(rad(12), rad(28), rad(14)),
					Neck = CFrame.Angles(rad(-6), rad(-26), rad(-28)),
					LeftHip = CFrame.Angles(rad(-20), 0, rad(-18)),
					LeftKnee = CFrame.Angles(rad(-45), 0, 0),
					RightHip = CFrame.Angles(rad(86), rad(16), rad(28)),
					RightKnee = CFrame.Angles(rad(-8), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-28), 0, rad(-82)),
					RightShoulder = CFrame.Angles(rad(42), 0, rad(42)),
				},
			},
			{
				t = 0.40,
				pose = {
					RootJoint = CFrame.new(0, -0.18, 0) * CFrame.Angles(rad(-10), rad(12), rad(6)),
					LeftHip = CFrame.Angles(rad(18), 0, 0),
					LeftKnee = CFrame.Angles(rad(-32), 0, 0),
					RightHip = CFrame.Angles(rad(22), 0, 0),
					RightKnee = CFrame.Angles(rad(-28), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "BicycleKick" then
		-- Full acrobatic overhead scissor kick + tucked landing roll + stand-up!
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, 0.45, 0) * CFrame.Angles(rad(38), 0, 0),
					Waist = CFrame.Angles(rad(22), 0, 0),
					LeftHip = CFrame.Angles(rad(76), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-32), 0, 0),
					RightHip = CFrame.Angles(rad(-24), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-68), 0, 0),
					LeftShoulder = CFrame.Angles(rad(60), 0, rad(-48)),
					RightShoulder = CFrame.Angles(rad(60), 0, rad(48)),
				},
			},
			{
				t = 0.16,
				pose = {
					-- Inverted overhead strike peak!
					RootJoint = CFrame.new(0, 1.55, 0.25) * CFrame.Angles(rad(128), rad(12), rad(14)),
					Waist = CFrame.Angles(rad(28), rad(10), 0),
					Neck = CFrame.Angles(rad(-24), 0, 0),
					LeftHip = CFrame.Angles(rad(-28), 0, rad(-10)),
					LeftKnee = CFrame.Angles(rad(-52), 0, 0),
					RightHip = CFrame.Angles(rad(112), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-8), 0, 0),
					LeftShoulder = CFrame.Angles(rad(115), 0, rad(-58)),
					RightShoulder = CFrame.Angles(rad(85), 0, rad(52)),
					LeftElbow = CFrame.Angles(rad(28), 0, 0),
					RightElbow = CFrame.Angles(rad(28), 0, 0),
				},
			},
			{
				t = 0.36,
				pose = {
					-- Controlled back-tuck landing
					RootJoint = CFrame.new(0, -1.65, 0.15) * CFrame.Angles(rad(84), 0, rad(10)),
					Waist = CFrame.Angles(rad(-32), 0, 0),
					Neck = CFrame.Angles(rad(-28), 0, 0),
					LeftHip = CFrame.Angles(rad(78), 0, rad(-12)),
					LeftKnee = CFrame.Angles(rad(-102), 0, 0),
					RightHip = CFrame.Angles(rad(68), 0, rad(12)),
					RightKnee = CFrame.Angles(rad(-96), 0, 0),
					LeftShoulder = CFrame.Angles(rad(56), 0, rad(-36)),
					RightShoulder = CFrame.Angles(rad(56), 0, rad(36)),
					LeftElbow = CFrame.Angles(rad(62), 0, 0),
					RightElbow = CFrame.Angles(rad(62), 0, 0),
				},
			},
			{
				t = 0.56,
				pose = {
					-- Push up onto feet
					RootJoint = CFrame.new(0, -0.78, 0) * CFrame.Angles(rad(-32), 0, 0),
					Waist = CFrame.Angles(rad(-22), 0, 0),
					LeftHip = CFrame.Angles(rad(64), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-92), 0, 0),
					RightHip = CFrame.Angles(rad(42), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-74), 0, 0),
					LeftShoulder = CFrame.Angles(rad(58), 0, rad(-20)),
					RightShoulder = CFrame.Angles(rad(58), 0, rad(20)),
				},
			},
			{
				t = 0.72,
				pose = {},
			},
		}, elapsed)
	elseif state == "StandingTackle" then
		-- Fast forward poke lunge
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.25, -0.2) * CFrame.Angles(rad(-18), rad(-14), 0),
					Waist = CFrame.Angles(rad(-14), rad(-12), 0),
					LeftHip = CFrame.Angles(rad(-22), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-38), 0, 0),
					RightHip = CFrame.Angles(rad(74), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-12), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-32), 0, rad(-38)),
					RightShoulder = CFrame.Angles(rad(42), 0, rad(28)),
				},
			},
			{
				t = 0.18,
				pose = {
					RootJoint = CFrame.new(0, -0.45, -0.55) * CFrame.Angles(rad(-24), rad(18), 0),
					Waist = CFrame.Angles(rad(-18), rad(16), 0),
					LeftHip = CFrame.Angles(rad(-38), 0, rad(-10)),
					LeftKnee = CFrame.Angles(rad(-52), 0, 0),
					RightHip = CFrame.Angles(rad(88), 0, rad(4)),
					RightKnee = CFrame.Angles(rad(-6), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-42), 0, rad(-52)),
					RightShoulder = CFrame.Angles(rad(30), 0, rad(36)),
				},
			},
			{
				t = 0.44,
				pose = {
					RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(-6), 0, 0),
					RightHip = CFrame.Angles(rad(18), 0, 0),
					RightKnee = CFrame.Angles(rad(-22), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "SlideTackle" then
		-- Low turf slide with leading right leg extended & trailing leg tucked
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -1.35, 0) * CFrame.Angles(rad(44), rad(-18), rad(24)),
					Waist = CFrame.Angles(rad(-14), rad(16), rad(-12)),
					Neck = CFrame.Angles(rad(-26), 0, 0),
					RightHip = CFrame.Angles(rad(78), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-8), 0, 0),
					LeftHip = CFrame.Angles(rad(32), rad(-24), rad(-28)),
					LeftKnee = CFrame.Angles(rad(-106), 0, 0),
					LeftShoulder = CFrame.Angles(rad(18), 0, rad(-58)),
					LeftElbow = CFrame.Angles(rad(22), 0, 0),
					RightShoulder = CFrame.Angles(rad(-32), 0, rad(54)),
					RightElbow = CFrame.Angles(rad(45), 0, 0),
				},
			},
			{
				t = 0.10,
				pose = {
					RootJoint = CFrame.new(0, -2.05, -0.3) * CFrame.Angles(rad(66), rad(-22), rad(28)),
					Waist = CFrame.Angles(rad(-24), rad(20), rad(-14)),
					Neck = CFrame.Angles(rad(-36), rad(12), 0),
					RightHip = CFrame.Angles(rad(86), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-4), 0, 0),
					LeftHip = CFrame.Angles(rad(26), rad(-32), rad(-34)),
					LeftKnee = CFrame.Angles(rad(-118), 0, 0),
					LeftShoulder = CFrame.Angles(rad(12), 0, rad(-72)),
					LeftElbow = CFrame.Angles(rad(18), 0, 0),
					RightShoulder = CFrame.Angles(rad(-24), 0, rad(64)),
					RightElbow = CFrame.Angles(rad(35), 0, 0),
				},
			},
			{
				t = 0.42,
				pose = {
					RootJoint = CFrame.new(0, -2.10, -0.3) * CFrame.Angles(rad(70), rad(-18), rad(32)),
					Waist = CFrame.Angles(rad(-24), rad(18), rad(-14)),
					Neck = CFrame.Angles(rad(-32), rad(10), 0),
					RightHip = CFrame.Angles(rad(82), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-8), 0, 0),
					LeftHip = CFrame.Angles(rad(24), rad(-32), rad(-34)),
					LeftKnee = CFrame.Angles(rad(-118), 0, 0),
					LeftShoulder = CFrame.Angles(rad(14), 0, rad(-74)),
					RightShoulder = CFrame.Angles(rad(-22), 0, rad(66)),
				},
			},
		}, elapsed)
	elseif state == "Fall" then
		-- Controlled tumble/brace on grass after slide ends
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -2.15, 0) * CFrame.Angles(rad(76), 0, rad(52)),
					Waist = CFrame.Angles(rad(-22), 0, rad(-18)),
					Neck = CFrame.Angles(rad(-24), 0, 0),
					LeftHip = CFrame.Angles(rad(54), 0, rad(-14)),
					LeftKnee = CFrame.Angles(rad(-96), 0, 0),
					RightHip = CFrame.Angles(rad(68), 0, rad(14)),
					RightKnee = CFrame.Angles(rad(-84), 0, 0),
					LeftShoulder = CFrame.Angles(rad(58), 0, rad(-42)),
					RightShoulder = CFrame.Angles(rad(58), 0, rad(42)),
					LeftElbow = CFrame.Angles(rad(68), 0, 0),
					RightElbow = CFrame.Angles(rad(68), 0, 0),
				},
			},
			{
				t = 0.26,
				pose = {
					RootJoint = CFrame.new(0, -1.95, 0) * CFrame.Angles(rad(18), 0, rad(18)),
					Waist = CFrame.Angles(rad(-34), 0, 0),
					LeftHip = CFrame.Angles(rad(72), 0, rad(-10)),
					LeftKnee = CFrame.Angles(rad(-106), 0, 0),
					RightHip = CFrame.Angles(rad(62), 0, rad(10)),
					RightKnee = CFrame.Angles(rad(-98), 0, 0),
					LeftShoulder = CFrame.Angles(rad(74), 0, rad(-22)),
					RightShoulder = CFrame.Angles(rad(74), 0, rad(22)),
					LeftElbow = CFrame.Angles(rad(48), 0, 0),
					RightElbow = CFrame.Angles(rad(48), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "Launched" then
		-- Safe arcade knockback airborne pose (non-graphic, readable flail/brace)
		local wobble = math.sin(elapsed * 16) * 10
		return {
			RootJoint = CFrame.new(0, 0.2, 0) * CFrame.Angles(rad(52 + wobble * 0.6), rad(wobble), rad(18)),
			Waist = CFrame.Angles(rad(16), 0, rad(-8)),
			Neck = CFrame.Angles(rad(-18), 0, 0),
			LeftHip = CFrame.Angles(rad(42 + wobble), 0, rad(-18)),
			LeftKnee = CFrame.Angles(rad(-74), 0, 0),
			RightHip = CFrame.Angles(rad(28 - wobble), 0, rad(18)),
			RightKnee = CFrame.Angles(rad(-64), 0, 0),
			LeftShoulder = CFrame.Angles(rad(92), 0, rad(-68)),
			LeftElbow = CFrame.Angles(rad(38), 0, 0),
			RightShoulder = CFrame.Angles(rad(84), 0, rad(68)),
			RightElbow = CFrame.Angles(rad(38), 0, 0),
		}
	elseif state == "LandRoll" then
		-- Tuck, brace on grass, and absorb momentum
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -2.05, 0) * CFrame.Angles(rad(82), 0, rad(22)),
					Waist = CFrame.Angles(rad(-26), 0, 0),
					Neck = CFrame.Angles(rad(-28), 0, 0),
					LeftHip = CFrame.Angles(rad(84), 0, rad(-12)),
					LeftKnee = CFrame.Angles(rad(-112), 0, 0),
					RightHip = CFrame.Angles(rad(84), 0, rad(12)),
					RightKnee = CFrame.Angles(rad(-112), 0, 0),
					LeftShoulder = CFrame.Angles(rad(76), 0, rad(-34)),
					RightShoulder = CFrame.Angles(rad(76), 0, rad(34)),
					LeftElbow = CFrame.Angles(rad(84), 0, 0),
					RightElbow = CFrame.Angles(rad(84), 0, 0),
				},
			},
			{
				t = 0.30,
				pose = {
					RootJoint = CFrame.new(0, -1.75, 0) * CFrame.Angles(rad(-42), 0, 0),
					Waist = CFrame.Angles(rad(-32), 0, 0),
					LeftHip = CFrame.Angles(rad(74), 0, rad(-10)),
					LeftKnee = CFrame.Angles(rad(-108), 0, 0),
					RightHip = CFrame.Angles(rad(52), 0, rad(10)),
					RightKnee = CFrame.Angles(rad(-96), 0, 0),
					LeftShoulder = CFrame.Angles(rad(84), 0, rad(-18)),
					RightShoulder = CFrame.Angles(rad(84), 0, rad(18)),
					LeftElbow = CFrame.Angles(rad(34), 0, 0),
					RightElbow = CFrame.Angles(rad(34), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "StandUp" then
		-- Push off the grass cleanly back into athletic stance
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -1.55, 0) * CFrame.Angles(rad(-38), 0, 0),
					Waist = CFrame.Angles(rad(-24), 0, 0),
					Neck = CFrame.Angles(rad(28), 0, 0),
					LeftHip = CFrame.Angles(rad(72), 0, rad(-10)),
					LeftKnee = CFrame.Angles(rad(-104), 0, 0),
					RightHip = CFrame.Angles(rad(48), 0, rad(10)),
					RightKnee = CFrame.Angles(rad(-88), 0, 0),
					LeftShoulder = CFrame.Angles(rad(72), 0, rad(-18)),
					RightShoulder = CFrame.Angles(rad(72), 0, rad(18)),
					LeftElbow = CFrame.Angles(rad(28), 0, 0),
					RightElbow = CFrame.Angles(rad(28), 0, 0),
				},
			},
			{
				t = 0.20,
				pose = {
					RootJoint = CFrame.new(0, -0.62, 0) * CFrame.Angles(rad(-18), 0, 0),
					Waist = CFrame.Angles(rad(-14), 0, 0),
					Neck = CFrame.Angles(rad(14), 0, 0),
					LeftHip = CFrame.Angles(rad(42), 0, rad(-6)),
					LeftKnee = CFrame.Angles(rad(-64), 0, 0),
					RightHip = CFrame.Angles(rad(34), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-52), 0, 0),
					LeftShoulder = CFrame.Angles(rad(28), 0, rad(-14)),
					RightShoulder = CFrame.Angles(rad(28), 0, rad(14)),
				},
			},
			{
				t = 0.40,
				pose = {},
			},
		}, elapsed)
	elseif state == "Celebrate" then
		-- Upbeat goal celebration: double fist-pump hop!
		local hop = math.abs(math.sin(elapsed * 7.5))
		local sway = math.sin(elapsed * 7.5)
		return {
			RootJoint = CFrame.new(0, hop * 0.85, 0) * CFrame.Angles(rad(8 * hop), rad(sway * 14), rad(sway * 6)),
			Waist = CFrame.Angles(rad(10 * hop), rad(-sway * 10), 0),
			Neck = CFrame.Angles(rad(14), 0, 0),
			LeftHip = CFrame.Angles(rad(24 * hop), 0, rad(-8)),
			LeftKnee = CFrame.Angles(rad(-52 * hop), 0, 0),
			RightHip = CFrame.Angles(rad(24 * hop), 0, rad(8)),
			RightKnee = CFrame.Angles(rad(-52 * hop), 0, 0),
			LeftShoulder = CFrame.Angles(rad(142 + hop * 18), 0, rad(-34)),
			LeftElbow = CFrame.Angles(rad(28), 0, 0),
			RightShoulder = CFrame.Angles(rad(142 + hop * 18), 0, rad(34)),
			RightElbow = CFrame.Angles(rad(28), 0, 0),
		}
	elseif state == "GKDiveLeft" or state == "GKDiveRight" then
		-- Outstretched horizontal goalkeeper dive (relative to keeper's own local X)
		-- Note: keeper faces +Z, so screen-left (-X world) is keeper's local +X (right side of keeper).
		local dir = if animDir ~= 0 then animDir else (if state == "GKDiveLeft" then 1 else -1)
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.35, 0) * CFrame.Angles(rad(-10), 0, rad(-36 * dir)),
					Waist = CFrame.Angles(rad(-6), 0, rad(-12 * dir)),
					LeftShoulder = CFrame.Angles(rad(110), 0, rad(-30)),
					RightShoulder = CFrame.Angles(rad(110), 0, rad(30)),
					LeftHip = CFrame.Angles(rad(22), 0, rad(-12)),
					RightHip = CFrame.Angles(rad(22), 0, rad(12)),
					LeftKnee = CFrame.Angles(rad(-42), 0, 0),
					RightKnee = CFrame.Angles(rad(-42), 0, 0),
				},
			},
			{
				t = 0.14,
				pose = {
					-- Full horizontal stretch!
					RootJoint = CFrame.new(0, -0.55, 0) * CFrame.Angles(rad(-6), 0, rad(-84 * dir)),
					Waist = CFrame.Angles(rad(6), 0, rad(-8 * dir)),
					Neck = CFrame.Angles(rad(12), 0, rad(24 * dir)),
					LeftShoulder = CFrame.Angles(rad(168), 0, rad(-10)),
					RightShoulder = CFrame.Angles(rad(168), 0, rad(10)),
					LeftElbow = CFrame.Angles(rad(10), 0, 0),
					RightElbow = CFrame.Angles(rad(10), 0, 0),
					LeftHip = CFrame.Angles(rad(-10), 0, rad(-6)),
					RightHip = CFrame.Angles(rad(16), 0, rad(6)),
					LeftKnee = CFrame.Angles(rad(-18), 0, 0),
					RightKnee = CFrame.Angles(rad(-26), 0, 0),
				},
			},
			{
				t = 0.44,
				pose = {
					-- Drop to turf outstretched
					RootJoint = CFrame.new(0, -2.05, 0) * CFrame.Angles(rad(-4), 0, rad(-88 * dir)),
					Waist = CFrame.Angles(rad(-6), 0, 0),
					Neck = CFrame.Angles(rad(16), 0, rad(28 * dir)),
					LeftShoulder = CFrame.Angles(rad(154), 0, rad(-14)),
					RightShoulder = CFrame.Angles(rad(154), 0, rad(14)),
					LeftElbow = CFrame.Angles(rad(22), 0, 0),
					RightElbow = CFrame.Angles(rad(22), 0, 0),
					LeftHip = CFrame.Angles(rad(14), 0, rad(-8)),
					RightHip = CFrame.Angles(rad(24), 0, rad(8)),
					LeftKnee = CFrame.Angles(rad(-36), 0, 0),
					RightKnee = CFrame.Angles(rad(-42), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "GKLand" then
		local dir = if animDir ~= 0 then animDir else 1
		return {
			RootJoint = CFrame.new(0, -2.12, 0) * CFrame.Angles(rad(6), 0, rad(-86 * dir)),
			Waist = CFrame.Angles(rad(-14), 0, 0),
			Neck = CFrame.Angles(rad(14), 0, rad(24 * dir)),
			LeftShoulder = CFrame.Angles(rad(118), 0, rad(-24)),
			RightShoulder = CFrame.Angles(rad(118), 0, rad(24)),
			LeftElbow = CFrame.Angles(rad(48), 0, 0),
			RightElbow = CFrame.Angles(rad(48), 0, 0),
			LeftHip = CFrame.Angles(rad(36), 0, rad(-8)),
			RightHip = CFrame.Angles(rad(46), 0, rad(8)),
			LeftKnee = CFrame.Angles(rad(-62), 0, 0),
			RightKnee = CFrame.Angles(rad(-68), 0, 0),
		}
	elseif state == "GKClear" then
		-- Booming goalkeeper drop-kick / punt clearance
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(-6), rad(-18), 0),
					Waist = CFrame.Angles(rad(-8), rad(-14), 0),
					LeftShoulder = CFrame.Angles(rad(76), 0, rad(-16)),
					RightShoulder = CFrame.Angles(rad(76), 0, rad(16)),
					LeftElbow = CFrame.Angles(rad(42), 0, 0),
					RightElbow = CFrame.Angles(rad(42), 0, 0),
					RightHip = CFrame.Angles(rad(-58), 0, rad(6)),
					RightKnee = CFrame.Angles(rad(-74), 0, 0),
				},
			},
			{
				t = 0.16,
				pose = {
					RootJoint = CFrame.new(0, 0.12, -0.2) * CFrame.Angles(rad(22), rad(24), rad(-12)),
					Waist = CFrame.Angles(rad(18), rad(22), 0),
					Neck = CFrame.Angles(rad(-12), rad(-18), 0),
					LeftHip = CFrame.Angles(rad(-22), 0, rad(-8)),
					LeftKnee = CFrame.Angles(rad(-10), 0, 0),
					RightHip = CFrame.Angles(rad(104), 0, rad(8)),
					RightKnee = CFrame.Angles(rad(-6), 0, 0),
					LeftShoulder = CFrame.Angles(rad(-42), 0, rad(-58)),
					RightShoulder = CFrame.Angles(rad(52), 0, rad(46)),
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

	local animState = (char:GetAttribute("AnimState") :: string?) or "Idle"
	local animStart = (char:GetAttribute("AnimStartTime") :: number?) or 0
	local animDir = (char:GetAttribute("AnimDir") :: number?) or 0
	local isSprinting = (char:GetAttribute("IsSprinting") :: boolean?) or false
	local isGK = (char:GetAttribute("IsGoalkeeper") :: boolean?) or false
	local chargeAlpha = (char:GetAttribute("ChargeAlpha") :: number?) or 0
	local curveBias = (char:GetAttribute("CurveBias") :: number?) or 0

	local horizSpeed = (char:GetAttribute("MoveSpeed") :: number?)
	if horizSpeed == nil then
		local vel = root.AssemblyLinearVelocity
		horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	end

	if horizSpeed > 1.2 then
		local freq = if isSprinting then 13.5 else (6.5 + (horizSpeed / 22) * 4.5)
		self.RunPhase += dt * freq
	end

	local elapsed = math.max(0, timeNow - animStart)
	local targetPose = buildActionPose(animState, elapsed, animDir)
	if not targetPose then
		targetPose = buildLocomotionPose(horizSpeed, isSprinting, self.RunPhase, timeNow, isGK, chargeAlpha, curveBias)
	end

	-- Overlay crisp foot-tap when dribbling
	if self.DribbleTapTimer > 0 then
		self.DribbleTapTimer = math.max(0, self.DribbleTapTimer - dt)
		local tapAlpha = math.sin((self.DribbleTapTimer / 0.16) * math.pi)
		if self.DribbleFootSide > 0 then
			targetPose.RightHip = (targetPose.RightHip or ZERO_CF) * CFrame.Angles(rad(34 * tapAlpha), rad(14 * tapAlpha), 0)
			targetPose.RightKnee = (targetPose.RightKnee or ZERO_CF) * CFrame.Angles(rad(-20 * tapAlpha), 0, 0)
		else
			targetPose.LeftHip = (targetPose.LeftHip or ZERO_CF) * CFrame.Angles(rad(34 * tapAlpha), rad(-14 * tapAlpha), 0)
			targetPose.LeftKnee = (targetPose.LeftKnee or ZERO_CF) * CFrame.Angles(rad(-20 * tapAlpha), 0, 0)
		end
	end

	-- Fast exponential blend for snappy arcade feel without snapping harshly
	local blendRate = if animState ~= "Idle" and animState ~= "Run" and animState ~= "Sprint" then 26 else 18
	local alpha = 1 - math.exp(-blendRate * dt)

	for _, name in JOINT_NAMES do
		local joint = self.Joints[name]
		local rest = self.RestC0[name]
		if joint and rest then
			local goalCF = targetPose[name] or ZERO_CF
			local curCF = self.CurrentPose[name] or ZERO_CF
			local nextCF = curCF:Lerp(goalCF, alpha)
			self.CurrentPose[name] = nextCF
			joint.C0 = rest * nextCF
		end
	end
end

return ProceduralAnimator
