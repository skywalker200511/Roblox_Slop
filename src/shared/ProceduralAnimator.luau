--!strict
-- Smooth 60Hz procedural Motor6D animation engine for connected athletic
-- footballer rigs (Player, Goalkeeper, and Practice Opponent).
-- Upright, non-leaning curve shot animation (camera handles curve shift/angle),
-- plus a crisp PowerShot strike animation.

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

local function buildLocomotionPose(
	speed: number,
	isSprinting: boolean,
	runPhase: number,
	timeNow: number,
	isGK: boolean,
	chargeAlpha: number
): PoseTable
	local pose: PoseTable = {}

	if speed < 1.2 then
		local breathe = math.sin(timeNow * 2.5)
		local crouchY = if isGK then -0.26 else -0.06
		local kneeBend = if isGK then -24 else -8
		local hipLift = if isGK then 12 else 5
		local armOut = if isGK then 22 else 6
		local elbowForward = if isGK then 48 else 16

		pose.RootJoint = CFrame.new(0, crouchY + breathe * 0.025, 0) * CFrame.Angles(rad(if isGK then -9 else -2), 0, 0)
		pose.Waist = CFrame.Angles(rad(if isGK then -8 else -3 + breathe * 1.2), 0, 0)
		pose.Neck = CFrame.Angles(rad(if isGK then 14 else 3), 0, 0)
		pose.LeftHip = CFrame.Angles(rad(hipLift), 0, rad(if isGK then -7 else -2))
		pose.RightHip = CFrame.Angles(rad(hipLift), 0, rad(if isGK then 7 else 2))
		pose.LeftKnee = CFrame.Angles(rad(kneeBend), 0, 0)
		pose.RightKnee = CFrame.Angles(rad(kneeBend), 0, 0)
		pose.LeftShoulder = CFrame.Angles(rad(if isGK then 20 else 4), 0, rad(-armOut))
		pose.RightShoulder = CFrame.Angles(rad(if isGK then 20 else 4), 0, rad(armOut))
		pose.LeftElbow = CFrame.Angles(rad(elbowForward), 0, 0)
		pose.RightElbow = CFrame.Angles(rad(elbowForward), 0, 0)
	else
		local norm = clamp01(speed / 38)
		local strideAmp = if isSprinting then 54 else (28 + norm * 20)
		local armAmp = if isSprinting then 52 else (24 + norm * 18)
		local leanFwd = if isSprinting then -16 else (-5 - norm * 7)

		local s = math.sin(runPhase)
		local c = math.cos(runPhase)
		local bob = math.abs(s) * (if isSprinting then 0.22 else 0.12)

		local leftHipX = s * strideAmp
		local rightHipX = -s * strideAmp

		local leftKneeX = -math.max(0, -c) * (if isSprinting then 68 else 48) - 8
		local rightKneeX = -math.max(0, c) * (if isSprinting then 68 else 48) - 8

		pose.RootJoint = CFrame.new(0, bob - 0.08, 0) * CFrame.Angles(rad(leanFwd), rad(s * 5), rad(-s * 2.5))
		pose.Waist = CFrame.Angles(rad(leanFwd * 0.4), rad(-s * 10), 0)
		pose.Neck = CFrame.Angles(rad(-leanFwd * 0.8), rad(s * 5), 0)

		pose.LeftHip = CFrame.Angles(rad(leftHipX), 0, rad(-2))
		pose.RightHip = CFrame.Angles(rad(rightHipX), 0, rad(2))
		pose.LeftKnee = CFrame.Angles(rad(leftKneeX), 0, 0)
		pose.RightKnee = CFrame.Angles(rad(rightKneeX), 0, 0)

		pose.LeftShoulder = CFrame.Angles(rad(-s * armAmp), 0, rad(-6))
		pose.RightShoulder = CFrame.Angles(rad(s * armAmp), 0, rad(6))
		pose.LeftElbow = CFrame.Angles(rad(if isSprinting then 84 else 56), 0, 0)
		pose.RightElbow = CFrame.Angles(rad(if isSprinting then 84 else 56), 0, 0)
	end

	-- Upright planted backswing when charging a shot (no sideways body lean!)
	if chargeAlpha > 0.02 then
		local windup: PoseTable = {
			RootJoint = CFrame.new(0, -0.06, 0) * CFrame.Angles(rad(-6), rad(-14 * chargeAlpha), 0),
			Waist = CFrame.Angles(rad(-4), rad(-10 * chargeAlpha), 0),
			RightHip = CFrame.Angles(rad(-42 * chargeAlpha), 0, rad(4 * chargeAlpha)),
			RightKnee = CFrame.Angles(rad(-66 * chargeAlpha), 0, 0),
			LeftShoulder = CFrame.Angles(rad(20 * chargeAlpha), 0, rad(-26 * chargeAlpha)),
			RightShoulder = CFrame.Angles(rad(-24 * chargeAlpha), 0, rad(18 * chargeAlpha)),
		}
		pose = lerpPose(pose, windup, math.min(0.65, chargeAlpha * 0.7))
	end

	return pose
end

local function buildActionPose(state: string, elapsed: number, animDir: number): PoseTable?
	if state == "NormalShot" then
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.12, 0) * CFrame.Angles(rad(-6), rad(-20), 0),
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
					RootJoint = CFrame.new(0, -0.04, -0.16) * CFrame.Angles(rad(8), rad(20), 0),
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
					RootJoint = CFrame.new(0, -0.04, 0) * CFrame.Angles(rad(4), rad(10), 0),
					Waist = CFrame.Angles(rad(4), rad(8), 0),
					RightHip = CFrame.Angles(rad(28), 0, 0),
					RightKnee = CFrame.Angles(rad(-20), 0, 0),
					LeftHip = CFrame.Angles(rad(-8), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "CurveShot" then
		-- Upright, balanced finesse whip-strike (zero sideways torso lean!)
		local side = if animDir ~= 0 then animDir else 1
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.10, 0) * CFrame.Angles(rad(-5), rad(-24 * side), 0),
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
					RootJoint = CFrame.new(0, -0.04, -0.15) * CFrame.Angles(rad(6), rad(28 * side), 0),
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
					RootJoint = CFrame.new(0, -0.04, 0) * CFrame.Angles(rad(3), rad(10 * side), 0),
					Waist = CFrame.Angles(rad(3), rad(8 * side), 0),
					RightHip = CFrame.Angles(rad(20), rad(10 * side), 0),
					RightKnee = CFrame.Angles(rad(-18), 0, 0),
				},
			},
		}, elapsed)
	elseif state == "PowerShot" then
		-- Heavy, authoritative full-swing thunderbolt drive
		return evalSequence({
			{
				t = 0.0,
				pose = {
					RootJoint = CFrame.new(0, -0.18, 0.08) * CFrame.Angles(rad(-10), rad(-28), 0),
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
					RootJoint = CFrame.new(0, 0.08, -0.26) * CFrame.Angles(rad(16), rad(28), 0),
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
					RootJoint = CFrame.new(0, -0.04, 0) * CFrame.Angles(rad(6), rad(12), 0),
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
					RootJoint = CFrame.new(0, -0.28, 0) * CFrame.Angles(rad(-22), 0, 0),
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
					RootJoint = CFrame.new(0, 0.32, -0.14) * CFrame.Angles(rad(-28), rad(8), 0),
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
					RootJoint = CFrame.new(0, 0, 0) * CFrame.Angles(rad(-6), 0, 0),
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
					RootJoint = CFrame.new(0, -0.22, -0.18) * CFrame.Angles(rad(-16), rad(-12), 0),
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
					RootJoint = CFrame.new(0, -0.40, -0.45) * CFrame.Angles(rad(-22), rad(16), 0),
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
					RootJoint = CFrame.new(0, -0.08, 0) * CFrame.Angles(rad(-6), 0, 0),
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

	local animState = (char:GetAttribute("AnimState") :: string?) or "Idle"
	local animStart = (char:GetAttribute("AnimStartTime") :: number?) or 0
	local animDir = (char:GetAttribute("AnimDir") :: number?) or 0
	local isSprinting = (char:GetAttribute("IsSprinting") :: boolean?) or false
	local isGK = (char:GetAttribute("IsGoalkeeper") :: boolean?) or false
	local chargeAlpha = (char:GetAttribute("ChargeAlpha") :: number?) or 0

	local horizSpeed = (char:GetAttribute("MoveSpeed") :: number?)
	if horizSpeed == nil then
		local vel = root.AssemblyLinearVelocity
		horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	end

	if horizSpeed > 1.2 then
		local freq = if isSprinting then 13.5 else (6.5 + (horizSpeed / 26) * 4.5)
		self.RunPhase += dt * freq
	end

	local elapsed = math.max(0, timeNow - animStart)
	local targetPose = buildActionPose(animState, elapsed, animDir)
	if not targetPose then
		targetPose = buildLocomotionPose(horizSpeed, isSprinting, self.RunPhase, timeNow, isGK, chargeAlpha)
	end

	if self.DribbleTapTimer > 0 then
		self.DribbleTapTimer = math.max(0, self.DribbleTapTimer - dt)
		local tapAlpha = math.sin((self.DribbleTapTimer / 0.16) * math.pi)
		if self.DribbleFootSide > 0 then
			targetPose.RightHip = (targetPose.RightHip or ZERO_CF) * CFrame.Angles(rad(30 * tapAlpha), rad(12 * tapAlpha), 0)
			targetPose.RightKnee = (targetPose.RightKnee or ZERO_CF) * CFrame.Angles(rad(-18 * tapAlpha), 0, 0)
		else
			targetPose.LeftHip = (targetPose.LeftHip or ZERO_CF) * CFrame.Angles(rad(30 * tapAlpha), rad(-12 * tapAlpha), 0)
			targetPose.LeftKnee = (targetPose.LeftKnee or ZERO_CF) * CFrame.Angles(rad(-18 * tapAlpha), 0, 0)
		end
	end

	local blendRate = if animState ~= "Idle" and animState ~= "Run" and animState ~= "Sprint" then 26 else 18
	local alpha = 1 - math.exp(-blendRate * dt)

	for _, name in JOINT_NAMES do
		local joint = self.Joints[name]
		local rest = self.RestC0[name]
		if joint and rest then
			local goalCF = targetPose[name] or ZERO_CF
			if name ~= "RootJoint" then
				goalCF = goalCF.Rotation
			end
			local curCF = self.CurrentPose[name] or ZERO_CF
			local nextCF = curCF:Lerp(goalCF, alpha)
			self.CurrentPose[name] = nextCF
			joint.C0 = rest * nextCF
		end
	end
end

return ProceduralAnimator
