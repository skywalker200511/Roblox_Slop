--!strict
-- Shared deterministic shot launch, ground-pass speed boost, mouse-pitch-controlled
-- elevation, deterministic speed-scaled FlickUp calculation, latency-compensated
-- free-ball advancement, strong ground-pass curve via boosted ground Magnus + low
-- ground spin decay, slightly upward-biased ShotError, and gliding flight integrator.

local Workspace = game:GetService("Workspace")
local Config = require(script.Parent.Config)

local ShotPhysics = {}

function ShotPhysics.flatUnit(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 0.001 then
		return Vector3.new(0, 0, -1)
	end
	return f.Unit
end

function ShotPhysics.computeLaunchOrigin(rootPos: Vector3, cameraAimDir: Vector3): Vector3
	local flatAim = ShotPhysics.flatUnit(cameraAimDir)
	local lead = Config.Ball.FootLeadForward + 0.55
	return Vector3.new(
		rootPos.X + flatAim.X * lead,
		Config.Ball.Radius + 0.06,
		rootPos.Z + flatAim.Z * lead
	)
end

-- Maps mouse vertical look pitch (aimUnit.Y) into shot elevation loft.
-- Looking down stays on/near the ground (0 elevation); looking up raises elevation smoothly.
local function computeMouseElevation(aimUnit: Vector3, fallbackBaseLift: number): number
	local pitchDeg = math.deg(math.asin(math.clamp(aimUnit.Y, -0.99, 0.99)))
	local lowDeg = Config.Actions.GroundAimPitchDeg or -6
	local highDeg = Config.Actions.MaxAimPitchDeg or 28
	local minElev = Config.Actions.MinElevation or 0.0
	local maxElev = Config.Actions.MaxElevation or 0.46

	if pitchDeg <= lowDeg then
		return minElev
	end

	local span = math.max(highDeg - lowDeg, 1)
	local upAlpha = math.clamp((pitchDeg - lowDeg) / span, 0, 1)
	local base = math.max(minElev, fallbackBaseLift * 0.45)
	return base + (maxElev - base) * upAlpha
end

-- Gives low/grounded passes extra zip so they cover real distance cleanly across the pitch
local function computeGroundPassMultiplier(elev: number): number
	local boost = Config.Ball.GroundPassSpeedMultiplier or 1.18
	if elev <= 0.04 then
		return boost
	elseif elev >= 0.14 then
		return 1.0
	end
	local t = (elev - 0.04) / 0.10
	return boost + (1.0 - boost) * t
end

function ShotPhysics.computeErrorAngleRad(chargeAlpha: number, shotKind: string, moveSpeed: number?): number
	local errCfg = Config.ShotError
	if not errCfg or not errCfg.Enabled then
		return 0
	end

	local t = math.clamp(chargeAlpha, 0, 1)
	local shaped = math.pow(t, errCfg.ChargeExponent)
	local deg = 0

	if shotKind == "PowerShot" then
		deg = errCfg.PowerMinDeg + (errCfg.PowerMaxDeg - errCfg.PowerMinDeg) * shaped
	elseif shotKind == "CurveShot" then
		deg = errCfg.CurveMinDeg + (errCfg.CurveMaxDeg - errCfg.CurveMinDeg) * shaped
	elseif shotKind == "Volley" or shotKind == "BicycleKick" then
		deg = errCfg.AerialDeg
	else
		deg = errCfg.NormalMinDeg + (errCfg.NormalMaxDeg - errCfg.NormalMinDeg) * shaped
	end

	local spd = moveSpeed or 0
	if spd > 16 then
		local sprintFactor = math.clamp((spd - 16) / 6, 0, 1)
		deg += errCfg.SprintPenaltyDeg * sprintFactor
	end

	return math.rad(deg)
end

function ShotPhysics.applyShotError(velocity: Vector3, errorRad: number): Vector3
	if errorRad <= 0.0005 or velocity.Magnitude < 0.1 then
		return velocity
	end

	local errCfg = Config.ShotError
	local speed = velocity.Magnitude
	local dir = velocity.Unit

	local yawSample = math.random() - math.random()
	local yawOffset = yawSample * errorRad

	local rawVert = math.random() - math.random()
	local bias = math.clamp(errCfg.UpwardBias or 0.48, 0, 0.9)
	local biasedVert = math.clamp(rawVert + bias * 0.65, -1, 1.1)
	local pitchOffset = biasedVert * errorRad * (errCfg.VerticalRatio or 0.42)

	local rightAxis = dir:Cross(Vector3.yAxis)
	if rightAxis.Magnitude < 0.01 then
		rightAxis = Vector3.new(1, 0, 0)
	else
		rightAxis = rightAxis.Unit
	end

	local deviatedDir = (CFrame.fromAxisAngle(Vector3.yAxis, yawOffset) * CFrame.fromAxisAngle(rightAxis, pitchOffset)):VectorToWorldSpace(dir)
	-- Keep grounded passes parallel to turf instead of slamming downward into grass
	local minY = if math.abs(dir.Y) < 0.015 then 0.0 else 0.03
	if deviatedDir.Y < minY then
		deviatedDir = Vector3.new(deviatedDir.X, minY, deviatedDir.Z).Unit
	end

	return deviatedDir.Unit * speed
end

-- Computes launch velocity and spin vector where power sets speed and mouse pitch sets elevation.
function ShotPhysics.computeShot(
	cameraAimDir: Vector3,
	chargeAlpha: number,
	shotKind: string,
	curveSign: number
): (Vector3, Vector3)
	local t = math.clamp(chargeAlpha, 0, 1)
	local aimUnit = if cameraAimDir.Magnitude > 0.001 then cameraAimDir.Unit else Vector3.new(0, 0, -1)
	local flatAim = ShotPhysics.flatUnit(aimUnit)

	if shotKind == "PowerShot" then
		local cfg = Config.Actions.PowerShot
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local elev = computeMouseElevation(aimUnit, cfg.BaseLift)

		if curveSign ~= 0 then
			local sign = if curveSign > 0 then 1 else -1
			local rightVec = Vector3.new(-flatAim.Z, 0, flatAim.X)
			local startFlat = ShotPhysics.flatUnit(flatAim - rightVec * (sign * cfg.CounterAimOffset))
			local launchDir = (startFlat + Vector3.new(0, elev, 0)).Unit
			local spinY = -sign * (cfg.SpinAmount * (0.85 + 0.25 * t))
			return launchDir * power, Vector3.new(0, spinY, 0)
		end

		local launchDir = (flatAim + Vector3.new(0, elev, 0)).Unit
		return launchDir * power, Vector3.zero
	elseif shotKind == "CurveShot" and curveSign ~= 0 then
		local cfg = Config.Actions.CurveShot
		local elev = computeMouseElevation(aimUnit, cfg.BaseLift)
		local power = (cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t) * computeGroundPassMultiplier(elev)

		local sign = if curveSign > 0 then 1 else -1
		local rightVec = Vector3.new(-flatAim.Z, 0, flatAim.X)
		local startFlat = ShotPhysics.flatUnit(flatAim - rightVec * (sign * cfg.CounterAimOffset))
		local launchDir = (startFlat + Vector3.new(0, elev, 0)).Unit

		local spinY = -sign * (cfg.SpinAmount * (0.85 + 0.28 * t))
		return launchDir * power, Vector3.new(0, spinY, 0)
	elseif shotKind == "BicycleKick" then
		local cfg = Config.Actions.BicycleKick
		local elev = math.max(0.14, computeMouseElevation(aimUnit, cfg.Lift))
		local launchDir = (flatAim + Vector3.new(0, elev, 0)).Unit
		local rightAxis = flatAim:Cross(Vector3.yAxis)
		return launchDir * cfg.Power, rightAxis * 14
	elseif shotKind == "Volley" then
		local cfg = Config.Actions.Volley
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local elev = math.max(0.08, computeMouseElevation(aimUnit, cfg.Lift))
		local launchDir = (flatAim + Vector3.new(0, elev, 0)).Unit
		local rightAxis = flatAim:Cross(Vector3.yAxis)
		return launchDir * power, rightAxis * 10
	else
		local cfg = Config.Actions.NormalShot
		local elev = computeMouseElevation(aimUnit, cfg.BaseLift)
		local power = (cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t) * computeGroundPassMultiplier(elev)
		local launchDir = (flatAim + Vector3.new(0, elev, 0)).Unit
		return launchDir * power, Vector3.zero
	end
end

-- Deterministic speed-scaled Flick-Up calculation shared identically by client
-- instant prediction and server authoritative execution.
function ShotPhysics.computeFlickUp(facingDir: Vector3, carryVel: Vector3?): (Vector3, Vector3, Vector3)
	local cfg = Config.Actions.FlickUp
	local rawVel = carryVel or Vector3.zero
	local flatCarry = Vector3.new(rawVel.X, 0, rawVel.Z)
	local maxCarry = (Config.Movement.SprintSpeed or 19.5) + 1.5
	local playerSpeed = math.min(flatCarry.Magnitude, maxCarry)

	local dir = ShotPhysics.flatUnit(facingDir)
	if playerSpeed > 1.2 then
		dir = ShotPhysics.flatUnit(flatCarry:Lerp(dir * playerSpeed, 0.25))
	end

	local standFwd = cfg.StandingForwardVelocity or 2.4
	local moveMult = cfg.MovingForwardMultiplier or 1.24
	local moveBonus = cfg.MovingForwardBonus or 3.2
	local maxFwd = cfg.MaxForwardVelocity or 27.0

	local speedBlend = math.clamp(playerSpeed / 4.0, 0, 1)
	local runningFwd = playerSpeed * moveMult + moveBonus
	local forwardSpeed = math.clamp(standFwd + speedBlend * (runningFwd - standFwd), standFwd, maxFwd)

	local sprintNorm = math.clamp(playerSpeed / math.max(Config.Movement.SprintSpeed or 19.5, 1), 0, 1)
	local upwardSpeed = (cfg.StandingUpwardVelocity or 13.8) + sprintNorm * (cfg.RunningUpwardBonus or 1.8)

	local rightAxis = dir:Cross(Vector3.yAxis)
	local velocity = dir * forwardSpeed + Vector3.new(0, upwardSpeed, 0)
	local spin = -rightAxis * (cfg.Backspin or 6)
	return velocity, spin, dir
end

-- Applies Magnus curve (both aerial and boosted ground-pass whip), aerodynamic drag, and spin decay.
function ShotPhysics.stepAero(vel: Vector3, spin: Vector3, isGrounded: boolean, dt: number): (Vector3, Vector3)
	if math.abs(spin.Y) > 0.3 and vel.Magnitude > 2.5 then
		local groundBoost = if isGrounded then (Config.Ball.GroundMagnusMultiplier or 1.75) else 1.0
		local magnusAccel = Vector3.new(0, spin.Y, 0):Cross(vel) * (Config.Ball.MagnusStrength * groundBoost * 0.028)
		vel += Vector3.new(magnusAccel.X, 0, magnusAccel.Z) * dt
	end

	local drag = if isGrounded then Config.Ball.GroundDrag else Config.Ball.AirDrag
	local damping = math.exp(-drag * dt)
	vel = Vector3.new(
		vel.X * damping,
		vel.Y * (if isGrounded then 1 else math.exp(-0.04 * dt)),
		vel.Z * damping
	)

	local spinDecay = if isGrounded then Config.Ball.SpinDecayGround else Config.Ball.SpinDecayAir
	spin *= math.exp(-spinDecay * dt)

	return vel, spin
end

-- Integrates a free ball forward by `duration` seconds using the exact gliding gravity
-- and aero model (used for server latency compensation on Flick-Ups).
function ShotPhysics.advanceFreeBall(
	origin: Vector3,
	initialVelocity: Vector3,
	initialSpin: Vector3,
	duration: number
): (Vector3, Vector3, Vector3)
	if duration <= 0.001 then
		return origin, initialVelocity, initialSpin
	end

	local steps = math.max(1, math.ceil(duration / (1 / 60)))
	local dt = duration / steps
	local effGravity = Workspace.Gravity * Config.Ball.GravityScale
	local floorY = Config.Ball.Radius + 0.02

	local pos = origin
	local vel = initialVelocity
	local spin = initialSpin

	for _ = 1, steps do
		local isGrounded = pos.Y <= (floorY + 0.12) and math.abs(vel.Y) < 2.2
		vel, spin = ShotPhysics.stepAero(vel, spin, isGrounded, dt)
		if not isGrounded then
			vel -= Vector3.new(0, effGravity * dt, 0)
		end
		pos += vel * dt
		if pos.Y < floorY then
			pos = Vector3.new(pos.X, floorY, pos.Z)
			if vel.Y < 0 then
				vel = Vector3.new(vel.X, -vel.Y * 0.56, vel.Z)
			end
		end
	end

	return pos, vel, spin
end

function ShotPhysics.sampleTrajectory(
	origin: Vector3,
	initialVelocity: Vector3,
	initialSpin: Vector3,
	duration: number,
	segments: number
): { Vector3 }
	local pts: { Vector3 } = table.create(segments + 1)
	pts[1] = origin

	local dt = duration / math.max(segments, 1)
	local effGravity = Workspace.Gravity * Config.Ball.GravityScale
	local floorY = Config.Ball.Radius + 0.02

	local pos = origin
	local vel = initialVelocity
	local spin = initialSpin

	for i = 1, segments do
		local isGrounded = pos.Y <= (floorY + 0.12) and math.abs(vel.Y) < 2.2
		vel, spin = ShotPhysics.stepAero(vel, spin, isGrounded, dt)
		if not isGrounded then
			vel -= Vector3.new(0, effGravity * dt, 0)
		end
		pos += vel * dt
		if pos.Y < floorY then
			pos = Vector3.new(pos.X, floorY, pos.Z)
			if vel.Y < 0 then
				vel = Vector3.new(vel.X, -vel.Y * 0.56, vel.Z)
			end
		end
		pts[i + 1] = pos
	end

	return pts
end

return ShotPhysics
