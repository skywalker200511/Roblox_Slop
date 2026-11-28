--!strict
-- Shared deterministic shot launch, power-scaled ShotError calculation,
-- and gliding flight integrator used identically by server kicks (BallController)
-- and the widening frosted-glass trajectory cone (PlayerController).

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

-- Computes the current shot error half-angle (in radians) based on charge power,
-- shot type, and whether the player is sprinting while shooting.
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

	-- Slight extra spread when shooting at full sprint
	local spd = moveSpeed or 0
	if spd > 28 then
		local sprintFactor = math.clamp((spd - 28) / 12, 0, 1)
		deg += errCfg.SprintPenaltyDeg * sprintFactor
	end

	return math.rad(deg)
end

-- Applies a natural triangular-distributed angular error (biased slightly toward
-- center, reaching the full cone edges at high power) while preserving shot speed.
function ShotPhysics.applyShotError(velocity: Vector3, errorRad: number): Vector3
	if errorRad <= 0.0005 or velocity.Magnitude < 0.1 then
		return velocity
	end

	local speed = velocity.Magnitude
	local dir = velocity.Unit

	-- Triangular distribution in [-1, 1] feels fair and athletic
	local yawSample = math.random() - math.random()
	local pitchSample = math.random() - math.random()

	local yawOffset = yawSample * errorRad
	local pitchOffset = pitchSample * errorRad * Config.ShotError.VerticalRatio

	-- Rotate cleanly around world up (yaw) and shot's local right axis (pitch)
	local rightAxis = dir:Cross(Vector3.yAxis)
	if rightAxis.Magnitude < 0.01 then
		rightAxis = Vector3.new(1, 0, 0)
	else
		rightAxis = rightAxis.Unit
	end

	local deviatedDir = (CFrame.fromAxisAngle(Vector3.yAxis, yawOffset) * CFrame.fromAxisAngle(rightAxis, pitchOffset)):VectorToWorldSpace(dir)
	-- Never let random downward error slam a shot straight into the turf
	if deviatedDir.Y < 0.03 then
		deviatedDir = Vector3.new(deviatedDir.X, 0.03, deviatedDir.Z).Unit
	end

	return deviatedDir.Unit * speed
end

-- Computes nominal launch velocity and spin vector directly from 3D camera aim.
function ShotPhysics.computeShot(
	cameraAimDir: Vector3,
	chargeAlpha: number,
	shotKind: string,
	curveSign: number
): (Vector3, Vector3)
	local t = math.clamp(chargeAlpha, 0, 1)
	local aimUnit = if cameraAimDir.Magnitude > 0.001 then cameraAimDir.Unit else Vector3.new(0, 0, -1)
	local flatAim = ShotPhysics.flatUnit(aimUnit)

	local pitchAdjust = (aimUnit.Y + 0.14) * 0.86

	if shotKind == "PowerShot" then
		local cfg = Config.Actions.PowerShot
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local lift = math.clamp(cfg.BaseLift + cfg.ChargeLiftBonus * t + pitchAdjust * 0.8, 0.04, 0.46)

		if curveSign ~= 0 then
			local sign = if curveSign > 0 then 1 else -1
			local rightVec = Vector3.new(-flatAim.Z, 0, flatAim.X)
			local startFlat = ShotPhysics.flatUnit(flatAim - rightVec * (sign * cfg.CounterAimOffset))
			local launchDir = (startFlat + Vector3.new(0, lift, 0)).Unit
			local spinY = -sign * (cfg.SpinAmount * (0.85 + 0.25 * t))
			return launchDir * power, Vector3.new(0, spinY, 0)
		end

		local launchDir = (flatAim + Vector3.new(0, lift, 0)).Unit
		return launchDir * power, Vector3.zero
	elseif shotKind == "CurveShot" and curveSign ~= 0 then
		local cfg = Config.Actions.CurveShot
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local lift = math.clamp(cfg.BaseLift + cfg.ChargeLiftBonus * t + pitchAdjust, 0.06, 0.56)

		local sign = if curveSign > 0 then 1 else -1
		local rightVec = Vector3.new(-flatAim.Z, 0, flatAim.X)
		local startFlat = ShotPhysics.flatUnit(flatAim - rightVec * (sign * cfg.CounterAimOffset))
		local launchDir = (startFlat + Vector3.new(0, lift, 0)).Unit

		local spinY = -sign * (cfg.SpinAmount * (0.82 + 0.28 * t))
		return launchDir * power, Vector3.new(0, spinY, 0)
	elseif shotKind == "BicycleKick" then
		local cfg = Config.Actions.BicycleKick
		local lift = math.clamp(cfg.Lift + pitchAdjust * 0.6, 0.06, 0.44)
		local launchDir = (flatAim + Vector3.new(0, lift, 0)).Unit
		local rightAxis = flatAim:Cross(Vector3.yAxis)
		return launchDir * cfg.Power, rightAxis * 14
	elseif shotKind == "Volley" then
		local cfg = Config.Actions.Volley
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local lift = math.clamp(cfg.Lift + pitchAdjust * 0.72, 0.05, 0.46)
		local launchDir = (flatAim + Vector3.new(0, lift, 0)).Unit
		local rightAxis = flatAim:Cross(Vector3.yAxis)
		return launchDir * power, rightAxis * 10
	else
		local cfg = Config.Actions.NormalShot
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local lift = math.clamp(cfg.BaseLift + cfg.ChargeLiftBonus * t + pitchAdjust, 0.05, 0.54)
		local launchDir = (flatAim + Vector3.new(0, lift, 0)).Unit
		return launchDir * power, Vector3.zero
	end
end

function ShotPhysics.stepAero(vel: Vector3, spin: Vector3, isGrounded: boolean, dt: number): (Vector3, Vector3)
	if math.abs(spin.Y) > 0.5 and vel.Magnitude > 4 then
		local magnusAccel = Vector3.new(0, spin.Y, 0):Cross(vel) * (Config.Ball.MagnusStrength * 0.028)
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
