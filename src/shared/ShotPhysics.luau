--!strict
-- Shared deterministic shot launch & trajectory simulation used by BOTH
-- server kicks (BallController) and the client pre-shot white tracer (PlayerController),
-- guaranteeing that shots follow mouse-look aim accurately in 3rd and 1st person.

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

-- Computes launch velocity and spin vector directly from the 3D camera aim direction.
-- Normal and Curve shots share the exact same mouse-look base aim, with Curve adding
-- lateral Magnus spin and a slight counter-angle so the ball bends noticeably onto target.
function ShotPhysics.computeShot(
	cameraAimDir: Vector3,
	chargeAlpha: number,
	shotKind: string,
	curveSign: number
): (Vector3, Vector3)
	local t = math.clamp(chargeAlpha, 0, 1)
	local aimUnit = if cameraAimDir.Magnitude > 0.001 then cameraAimDir.Unit else Vector3.new(0, 0, -1)
	local flatAim = ShotPhysics.flatUnit(aimUnit)

	-- Project vertical mouse pitch into playable shot loft:
	-- Default comfortable third-person look (~ -8 deg, aimUnit.Y ~= -0.14) gives crisp BaseLift.
	-- Looking higher lofts the ball toward the top corners; looking down keeps it driven low
	-- without slamming straight into the turf.
	local pitchAdjust = (aimUnit.Y + 0.14) * 0.92

	if shotKind == "CurveShot" then
		local cfg = Config.Actions.CurveShot
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local lift = math.clamp(cfg.BaseLift + cfg.ChargeLiftBonus * t + pitchAdjust, 0.06, 0.62)

		local sign = if curveSign ~= 0 then (if curveSign > 0 then 1 else -1) else 1
		local rightVec = Vector3.new(-flatAim.Z, 0, flatAim.X)
		-- Offset slightly opposite the curve direction so the bend visually sweeps into the crosshair
		local startFlat = ShotPhysics.flatUnit(flatAim - rightVec * (sign * cfg.CounterAimOffset))
		local launchDir = (startFlat + Vector3.new(0, lift, 0)).Unit

		-- Vertical spin axis: Spin x Vel bends right when Spin.Y < 0, left when Spin.Y > 0
		local spinY = -sign * (cfg.SpinAmount * (0.78 + 0.32 * t))
		return launchDir * power, Vector3.new(0, spinY, 0)
	elseif shotKind == "BicycleKick" then
		local cfg = Config.Actions.BicycleKick
		local lift = math.clamp(cfg.Lift + pitchAdjust * 0.6, 0.06, 0.50)
		local launchDir = (flatAim + Vector3.new(0, lift, 0)).Unit
		local rightAxis = flatAim:Cross(Vector3.yAxis)
		return launchDir * cfg.Power, rightAxis * 22
	elseif shotKind == "Volley" then
		local cfg = Config.Actions.Volley
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local lift = math.clamp(cfg.Lift + pitchAdjust * 0.75, 0.05, 0.52)
		local launchDir = (flatAim + Vector3.new(0, lift, 0)).Unit
		local rightAxis = flatAim:Cross(Vector3.yAxis)
		return launchDir * power, rightAxis * 16
	else
		-- NormalShot
		local cfg = Config.Actions.NormalShot
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local lift = math.clamp(cfg.BaseLift + cfg.ChargeLiftBonus * t + pitchAdjust, 0.05, 0.62)
		local launchDir = (flatAim + Vector3.new(0, lift, 0)).Unit
		local rightAxis = flatAim:Cross(Vector3.yAxis)
		return launchDir * power, rightAxis * 10
	end
end

-- Simulates the exact short flight path (including gravity, air drag, and Magnus curve)
-- so the opaque white pre-shot trajectory tracer matches real ball flight.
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

	local dt = duration / math.max(segments, 1)
	local gravity = Workspace.Gravity
	local radius = Config.Ball.Radius

	points[1] = pos
	for i = 1, segments do
		-- Magnus lateral bend
		if spin.Magnitude > 0.5 and vel.Magnitude > 4 then
			local magnusAccel = spin:Cross(vel) * (Config.Ball.MagnusStrength * 0.025)
			magnusAccel = Vector3.new(magnusAccel.X, math.clamp(magnusAccel.Y, -6, 6), magnusAccel.Z)
			vel += magnusAccel * dt
		end

		-- Gravity and air drag
		vel += Vector3.new(0, -gravity * dt, 0)
		local damp = math.exp(-Config.Ball.AirDrag * dt)
		vel = Vector3.new(vel.X * damp, vel.Y * math.exp(-0.12 * dt), vel.Z * damp)

		pos += vel * dt
		spin *= math.exp(-Config.Ball.SpinDecayAir * dt)

		-- Reflect cleanly if low driven shot skims the grass
		if pos.Y < radius then
			pos = Vector3.new(pos.X, radius, pos.Z)
			vel = Vector3.new(vel.X * 0.88, math.abs(vel.Y) * 0.52, vel.Z * 0.88)
		end

		points[i + 1] = pos
	end

	return points
end

return ShotPhysics
