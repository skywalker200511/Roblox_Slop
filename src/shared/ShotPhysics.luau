--!strict
-- Shared deterministic shot launch & flight integrator used identically by BOTH
-- server kicks (BallController) and the client trajectory guide (PlayerController).
-- Guarantees that the real ball flight matches the preview curve and endpoint.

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

-- Computes exact foot launch position directly in front of the player along aim direction
function ShotPhysics.computeLaunchOrigin(rootPos: Vector3, cameraAimDir: Vector3): Vector3
	local flatAim = ShotPhysics.flatUnit(cameraAimDir)
	return Vector3.new(
		rootPos.X + flatAim.X * Config.Ball.FootLeadForward,
		Config.Ball.Radius + 0.05,
		rootPos.Z + flatAim.Z * Config.Ball.FootLeadForward
	)
end

-- Computes launch velocity and spin vector directly from the 3D camera aim direction.
-- curveSign: -1 (Left curve), 0 (Off / straight normal shot), +1 (Right curve).
function ShotPhysics.computeShot(
	cameraAimDir: Vector3,
	chargeAlpha: number,
	shotKind: string,
	curveSign: number
): (Vector3, Vector3)
	local t = math.clamp(chargeAlpha, 0, 1)
	local aimUnit = if cameraAimDir.Magnitude > 0.001 then cameraAimDir.Unit else Vector3.new(0, 0, -1)
	local flatAim = ShotPhysics.flatUnit(aimUnit)

	-- Project vertical mouse pitch into playable shot loft
	local pitchAdjust = (aimUnit.Y + 0.14) * 0.90

	if shotKind == "CurveShot" and curveSign ~= 0 then
		local cfg = Config.Actions.CurveShot
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local lift = math.clamp(cfg.BaseLift + cfg.ChargeLiftBonus * t + pitchAdjust, 0.06, 0.58)

		local sign = if curveSign > 0 then 1 else -1
		local rightVec = Vector3.new(-flatAim.Z, 0, flatAim.X)
		-- Slight counter-angle so the ball bends smoothly back toward the reticle
		local startFlat = ShotPhysics.flatUnit(flatAim - rightVec * (sign * cfg.CounterAimOffset))
		local launchDir = (startFlat + Vector3.new(0, lift, 0)).Unit

		-- Pure vertical spin axis (Spin.Y < 0 bends right, Spin.Y > 0 bends left)
		local spinY = -sign * (cfg.SpinAmount * (0.82 + 0.28 * t))
		return launchDir * power, Vector3.new(0, spinY, 0)
	elseif shotKind == "BicycleKick" then
		local cfg = Config.Actions.BicycleKick
		local lift = math.clamp(cfg.Lift + pitchAdjust * 0.6, 0.06, 0.48)
		local launchDir = (flatAim + Vector3.new(0, lift, 0)).Unit
		local rightAxis = flatAim:Cross(Vector3.yAxis)
		return launchDir * cfg.Power, rightAxis * 16
	elseif shotKind == "Volley" then
		local cfg = Config.Actions.Volley
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local lift = math.clamp(cfg.Lift + pitchAdjust * 0.72, 0.05, 0.50)
		local launchDir = (flatAim + Vector3.new(0, lift, 0)).Unit
		local rightAxis = flatAim:Cross(Vector3.yAxis)
		return launchDir * power, rightAxis * 12
	else
		-- Normal straight shot (zero lateral spin)
		local cfg = Config.Actions.NormalShot
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local lift = math.clamp(cfg.BaseLift + cfg.ChargeLiftBonus * t + pitchAdjust, 0.05, 0.58)
		local launchDir = (flatAim + Vector3.new(0, lift, 0)).Unit
		return launchDir * power, Vector3.zero
	end
end

-- Exact shared aerodynamic step (Magnus curve + air/ground drag) used by BOTH
-- BallController (real physics) and sampleTrajectory (client preview).
function ShotPhysics.stepAero(vel: Vector3, spin: Vector3, isGrounded: boolean, dt: number): (Vector3, Vector3)
	-- Purely horizontal Magnus bend from vertical spin (prevents vertical wobble)
	if math.abs(spin.Y) > 0.5 and vel.Magnitude > 4 then
		local magnusAccel = Vector3.new(0, spin.Y, 0):Cross(vel) * (Config.Ball.MagnusStrength * 0.025)
		vel += Vector3.new(magnusAccel.X, 0, magnusAccel.Z) * dt
	end

	local drag = if isGrounded then Config.Ball.GroundDrag else Config.Ball.AirDrag
	local horizDamp = math.exp(-drag * dt)
	local vertDamp = if isGrounded then 1 else math.exp(-0.08 * dt)
	vel = Vector3.new(vel.X * horizDamp, vel.Y * vertDamp, vel.Z * horizDamp)

	local spinDecay = if isGrounded then Config.Ball.SpinDecayGround else Config.Ball.SpinDecayAir
	spin *= math.exp(-spinDecay * dt)

	return vel, spin
end

-- Samples the exact trajectory using 60Hz substeps so preview and real ball flight align closely.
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

	local gravity = Workspace.Gravity
	local radius = Config.Ball.Radius
	local subStepsPerSeg = 3
	local dt = duration / math.max(segments * subStepsPerSeg, 1)

	points[1] = pos
	for seg = 1, segments do
		for _ = 1, subStepsPerSeg do
			local isGrounded = pos.Y <= (radius + 0.12) and math.abs(vel.Y) < 2.0
			vel, spin = ShotPhysics.stepAero(vel, spin, isGrounded, dt)
			if not isGrounded then
				vel += Vector3.new(0, -gravity * dt, 0)
			end
			pos += vel * dt

			if pos.Y < radius then
				pos = Vector3.new(pos.X, radius, pos.Z)
				if vel.Y < -3.0 then
					vel = Vector3.new(vel.X * 0.90, -vel.Y * 0.58, vel.Z * 0.90)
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
