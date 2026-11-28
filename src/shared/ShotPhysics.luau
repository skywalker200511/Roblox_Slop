--!strict
-- Shared deterministic shot launch, mouse-pitch-controlled elevation (independent
-- of power bar charge), strong ground-pass curve via boosted ground Magnus + low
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
	return Vector3.new(
		rootPos.X + flatAim.X * Config.Ball.FootLeadForward,
		Config.Ball.Radius + 0.05,
		rootPos.Z + flatAim.Z * Config.Ball.FootLeadForward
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
	if spd > 28 then
		local sprintFactor = math.clamp((spd - 28) / 12, 0, 1)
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
	local minY = if math.abs(dir.Y) < 0.015 then -0.02 else 0.03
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
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local elev = computeMouseElevation(aimUnit, cfg.BaseLift)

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
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local elev = computeMouseElevation(aimUnit, cfg.BaseLift)
		local launchDir = (flatAim + Vector3.new(0, elev, 0)).Unit
		return launchDir * power, Vector3.zero
	end
end

-- Applies Magnus curve (both aerial and boosted ground-pass whip), aerodynamic drag, and spin decay.
function ShotPhysics.stepAero(vel: Vector3, spin: Vector3, isGrounded: boolean, dt: number): (Vector3, Vector3)
	if math.abs(spin.Y) > 0.3 and vel.Magnitude > 2.5 then
		local groundBoost = if isGrounded then (Config.Ball.GroundMagnusMultiplier or 1.75) else 1.0
		local magnusAccel = Vector3.new(0, spin.Y, 0):Cross(vel) * (Config.Ball.MagnusStrength * groundBoost * 0.028)
		vel += Vector3.new(magnusAccel.X, 0, magnusAccel.Z) * dt
	end

	local drag = if isGrounded then Config.Ball.GroundDrag else Config.Ball.AirDrag
	local horizDamp = math.exp(-drag * dt)
	local vertDamp = if isGrounded then 1 else math.exp(-0.04 * dt)
	vel = Vector3.new(vel.X * horizDamp, vel.Y * vertDamp, vel.Z * horizDamp)

	local spinDecay = if isGrounded then Config.Ball.SpinDecayGround else Config.Ball.SpinDecayAir
	spin *= math.exp(-spinDecay * dt)

	return vel, spin
end

function ShotPhysics.sampleTrajectory(
	origin: Vector3,
	initialVelocity: Vector3,
	initialSpin: Vector3,
	duration: number,
	segments: number
): { Vector3 }
	local points: { Vector3 } = table.create(segments + 1)
	local pos = origin
	local vel = initialVelocity
	local spin = initialSpin

	local effectiveGravity = Workspace.Gravity * Config.Ball.GravityScale
	local radius = Config.Ball.Radius
	local subStepsPerSeg = 3
	local dt = duration / math.max(segments * subStepsPerSeg, 1)

	points[1] = pos
	for seg = 1, segments do
		for _ = 1, subStepsPerSeg do
			local isGrounded = pos.Y <= (radius + 0.12) and math.abs(vel.Y) < 2.0
			vel, spin = ShotPhysics.stepAero(vel, spin, isGrounded, dt)
			if not isGrounded then
				vel += Vector3.new(0, -effectiveGravity * dt, 0)
			end
			pos += vel * dt

			if pos.Y < radius then
				pos = Vector3.new(pos.X, radius, pos.Z)
				if vel.Y < -2.5 then
					vel = Vector3.new(vel.X * 0.92, -vel.Y * 0.62, vel.Z * 0.92)
				else
					vel = Vector3.new(vel.X, 0, vel.Z)
				end
			end
		end
		points[seg + 1] = pos
	end

	return points
end

return ShotPhysics
