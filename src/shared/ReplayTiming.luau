--!strict
-- Shared Goal Replay pacing & yardage math used identically by both the server
-- (ReplayManager) and client (ReplayController) so real playback duration matches
-- the 3-phase speed curve exactly:
-- 1. Slow down when the player is about to strike the ball (0.28x)
-- 2. Speed back up to cinematic 0.75x (never normal 1.0x) during ball flight
-- 3. Slow down again right as the ball is about to hit & ripple the net (0.28x)

local Config = require(script.Parent.Config)

local ReplayTiming = {}

local function smoothstep(edge0: number, edge1: number, x: number): number
	if edge1 <= edge0 then
		return if x >= edge1 then 1 else 0
	end
	local t = math.clamp((x - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Smooth raised plateau weight (0 outside [a, d], 1 inside [b, c])
local function plateauWeight(t: number, a: number, b: number, c: number, d: number): number
	if t <= a or t >= d then
		return 0
	elseif t < b then
		return smoothstep(a, b, t)
	elseif t <= c then
		return 1
	else
		return 1 - smoothstep(c, d, t)
	end
end

-- Converts pitch distance in studs to real football yards (120-yard standard pitch:
-- Penalty spot = 12 yds, Penalty box = 18 yds, Halfway line = 60 yds).
function ReplayTiming.studsToYards(studs: number): number
	local pitchLen = Config.Pitch.Length or 380
	local pitchYards = Config.Pitch.LengthYards or 120
	local studsPerYard = pitchLen / math.max(pitchYards, 1)
	local rawYards = studs / studsPerYard
	return math.max(1.0, math.floor(rawYards * 10 + 0.5) / 10)
end

-- Returns (timeScale, phaseTag) for clip timestamp `clipT` given normalized
-- `strikeT` (foot-to-ball strike) and `netT` (ball hitting the net).
-- Max speed never exceeds ReplayFlightSpeed (0.75x).
function ReplayTiming.evaluateTimeScale(
	clipT: number,
	strikeT: number,
	netT: number,
	_rawDuration: number
): (number, string)
	local flightSpeed = Config.Match.ReplayFlightSpeed or 0.75
	local slowSpeed = Config.Match.ReplaySlowSpeed or 0.28
	local gap = math.max(0.12, netT - strikeT)

	-- Adaptively compress inner ramp edges on close-range finishes so the ball
	-- still visibly accelerates back up to 0.75x between strike and net impact.
	local strikeRampIn = 0.28
	local strikeHoldBefore = 0.16
	local strikeHoldAfter = math.min(0.10, gap * 0.14)
	local strikeRampOut = math.min(0.24, gap * 0.26)

	local netRampIn = math.min(0.28, gap * 0.28)
	local netHoldBefore = math.min(0.14, gap * 0.16)
	local netHoldAfter = 0.34
	local netRampOut = 0.30

	local strikeW = plateauWeight(
		clipT,
		strikeT - strikeHoldBefore - strikeRampIn,
		strikeT - strikeHoldBefore,
		strikeT + strikeHoldAfter,
		strikeT + strikeHoldAfter + strikeRampOut
	)

	local netW = plateauWeight(
		clipT,
		netT - netHoldBefore - netRampIn,
		netT - netHoldBefore,
		netT + netHoldAfter,
		netT + netHoldAfter + netRampOut
	)

	local slowWeight = math.max(strikeW, netW)
	local timeScale = flightSpeed + (slowSpeed - flightSpeed) * slowWeight

	-- Slight cool-down cap after net ripple so aftermath doesn't feel rushed
	if clipT > (netT + netHoldAfter + netRampOut) then
		timeScale = math.min(timeScale, 0.62)
	end

	local phaseTag = "FLIGHT"
	if strikeW >= 0.45 and strikeW >= netW then
		phaseTag = "STRIKE"
	elseif netW >= 0.45 then
		phaseTag = "NET"
	elseif clipT < (strikeT - strikeHoldBefore - strikeRampIn) then
		phaseTag = "BUILDUP"
	end

	return math.clamp(timeScale, 0.20, flightSpeed), phaseTag
end

-- Numerically integrates real playback duration (in seconds) across [0, rawDuration]
-- using the exact 3-phase speed curve so server timer and client clip stay in lockstep.
function ReplayTiming.computePlaybackDuration(
	rawDuration: number,
	strikeT: number,
	netT: number
): number
	local step = 0.02
	local realSec = 0
	local t = 0
	while t < rawDuration do
		local dt = math.min(step, rawDuration - t)
		local scale = ReplayTiming.evaluateTimeScale(t + dt * 0.5, strikeT, netT, rawDuration)
		realSec += dt / math.max(scale, 0.15)
		t += dt
	end
	-- Small +0.35s cushion on the final frame before cutting back to kickoff
	return math.clamp(realSec + 0.35, 4.0, 11.5)
end

return ReplayTiming
