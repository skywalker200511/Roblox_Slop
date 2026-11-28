--!strict
-- Server-authoritative football physics, spin/Magnus curve simulation,
-- natural non-attached dribbling, shooting, skills, tackles, and trails.

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local BallController = {}
BallController.__index = BallController

local function makePanelPatch(ball: Part, name: string, localDir: Vector3)
	local patch = Instance.new("Part")
	patch.Name = name
	patch.Shape = Enum.PartType.Cylinder
	patch.Size = Vector3.new(0.10, 0.92, 0.92)
	patch.Color = Color3.fromRGB(22, 26, 34)
	patch.Material = Enum.Material.SmoothPlastic
	patch.CanCollide = false
	patch.CanQuery = false
	patch.CanTouch = false
	patch.Massless = true
	patch.CollisionGroup = "Ball"

	local r = Config.Ball.Radius - 0.02
	local unit = localDir.Unit
	-- Cylinder axis is local X; orient local X along outward normal
	local up = if math.abs(unit.Y) > 0.9 then Vector3.new(1, 0, 0) else Vector3.new(0, 1, 0)
	local zAxis = unit:Cross(up).Unit
	local yAxis = zAxis:Cross(unit).Unit
	patch.CFrame = ball.CFrame * CFrame.fromMatrix(unit * r, unit, yAxis, zAxis)
	patch.Parent = ball

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = ball
	weld.Part1 = patch
	weld.Parent = patch
end

function BallController.new(onShotFeedback: (string, string?) -> (), onPlayerImpactLaunch: (Player, Vector3) -> ())
	local self = setmetatable({}, BallController)

	pcall(function()
		PhysicsService:RegisterCollisionGroup("Ball")
	end)

	local existing = Workspace:FindFirstChild("Football")
	if existing then
		existing:Destroy()
	end

	local r = Config.Ball.Radius
	local ball = Instance.new("Part")
	ball.Name = "Football"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(r * 2, r * 2, r * 2)
	ball.Position = Config.Ball.SpawnPos
	ball.Color = Color3.fromRGB(246, 248, 252)
	ball.Material = Enum.Material.SmoothPlastic
	ball.TopSurface = Enum.SurfaceType.Smooth
	ball.BottomSurface = Enum.SurfaceType.Smooth
	ball.CustomPhysicalProperties = PhysicalProperties.new(0.45, 0.48, 0.56, 1.0, 0.78)
	ball.CollisionGroup = "Ball"
	ball.Parent = Workspace

	-- Keep server authoritative so curve forces, scoring, and saves are deterministic
	pcall(function()
		ball:SetNetworkOwner(nil)
	end)

	-- Classic football dark panel patches so ball spin & curve rotation are clearly visible
	local patchDirs = {
		Vector3.new(1, 0, 0),
		Vector3.new(-1, 0, 0),
		Vector3.new(0, 1, 0),
		Vector3.new(0, -1, 0),
		Vector3.new(0, 0, 1),
		Vector3.new(0, 0, -1),
	}
	for idx, dir in patchDirs do
		makePanelPatch(ball, "Panel_" .. tostring(idx), dir)
	end

	-- Shot trail for readable flight path and curve feedback
	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(0, r * 0.45, 0)
	att0.Parent = ball
	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(0, -r * 0.45, 0)
	att1.Parent = ball

	local trail = Instance.new("Trail")
	trail.Name = "ShotTrail"
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.Lifetime = 0.36
	trail.MinLength = 0.2
	trail.FaceCamera = true
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	trail.Enabled = false
	trail.Parent = ball

	self.Ball = ball
	self.Trail = trail
	self.SpinVec = Vector3.zero
	self.LastDribbleTime = 0
	self.KickIgnoreUntil = 0
	self.ActiveShot = false
	self.ShotReported = false
	self.PostHitReported = false
	self.LastKickWasGK = false
	self.LastShotType = ""
	self.OnShotFeedback = onShotFeedback
	self.OnPlayerImpactLaunch = onPlayerImpactLaunch

	ball.Touched:Connect(function(hit: BasePart)
		if not self.ActiveShot or self.PostHitReported then
			return
		end
		if hit.Name == "LeftPost" or hit.Name == "RightPost" or hit.Name == "Crossbar" then
			self.PostHitReported = true
			if self.OnShotFeedback then
				self.OnShotFeedback(if hit.Name == "Crossbar" then "CROSSBAR!" else "POST!", "Accent")
			end
		end
	end)

	return self
end

function BallController:setTrailColor(color: Color3, enabled: boolean)
	self.Trail.Color = ColorSequence.new(color)
	self.Trail.Enabled = enabled
end

function BallController:reset(position: Vector3?)
	local ball = self.Ball
	local target = position or Config.Ball.SpawnPos
	ball.CFrame = CFrame.new(target)
	ball.AssemblyLinearVelocity = Vector3.zero
	ball.AssemblyAngularVelocity = Vector3.zero
	self.SpinVec = Vector3.zero
	self.ActiveShot = false
	self.ShotReported = false
	self.PostHitReported = false
	self.LastKickWasGK = false
	self.LastShotType = ""
	self.KickIgnoreUntil = os.clock() + 0.25
	self:setTrailColor(Color3.fromRGB(255, 255, 255), false)
end

local function flatUnit(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 0.001 then
		return Vector3.new(0, 0, -1)
	end
	return f.Unit
end

local function applyGoalAssist(ballPos: Vector3, aimDir: Vector3, assistStrength: number): Vector3
	local targetGoalPos = Vector3.new(0, 0, Config.Goal.AwayGoalZ)
	local toGoal = flatUnit(targetGoalPos - ballPos)
	-- Only assist when player is already aiming roughly toward the target goal
	if aimDir:Dot(toGoal) > 0.55 then
		return flatUnit(aimDir:Lerp(toGoal, assistStrength))
	end
	return aimDir
end

function BallController:getDistanceFromRoot(root: BasePart): (number, Vector3)
	local delta = self.Ball.Position - root.Position
	return delta.Magnitude, delta
end

function BallController:applyKick(velocity: Vector3, spin: Vector3, trailColor: Color3, shotType: string, isGK: boolean?)
	local ball = self.Ball
	ball.AssemblyLinearVelocity = velocity
	self.SpinVec = spin
	ball.AssemblyAngularVelocity = spin * 0.45
	self.KickIgnoreUntil = os.clock() + 0.28
	self.ActiveShot = not isGK and shotType ~= "RainbowFlick" and shotType ~= "Poke"
	self.ShotReported = false
	self.PostHitReported = false
	self.LastKickWasGK = if isGK then true else false
	self.LastShotType = shotType
	self:setTrailColor(trailColor, true)
end

function BallController:performNormalShot(root: BasePart, aimDir: Vector3, chargeAlpha: number): boolean
	local cfg = Config.Actions.NormalShot
	local dist = (self.Ball.Position - root.Position).Magnitude
	if dist > cfg.Range then
		return false
	end

	local dir = applyGoalAssist(self.Ball.Position, flatUnit(aimDir), cfg.GoalAssistStrength)
	local t = math.clamp(chargeAlpha, 0, 1)
	local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
	local lift = cfg.BaseLift + cfg.ChargeLiftBonus * t
	local launchDir = (dir + Vector3.new(0, lift, 0)).Unit

	-- Subtle topspin/knuckle rotation
	local rightAxis = dir:Cross(Vector3.yAxis)
	self:applyKick(launchDir * power, rightAxis * 10, Color3.fromRGB(255, 214, 70), "NormalShot")
	return true
end

function BallController:performCurveShot(root: BasePart, aimDir: Vector3, chargeAlpha: number, curveSign: number): boolean
	local cfg = Config.Actions.CurveShot
	local dist = (self.Ball.Position - root.Position).Magnitude
	if dist > cfg.Range then
		return false
	end

	local dir = flatUnit(aimDir)
	local t = math.clamp(chargeAlpha, 0, 1)
	local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
	local lift = cfg.BaseLift + cfg.ChargeLiftBonus * t

	-- Determine curve direction: +1 bends right, -1 bends left.
	-- If player didn't steer with A/D, bend naturally inward toward far post.
	local sign = curveSign
	if sign == 0 then
		sign = if self.Ball.Position.X >= 0 then -1 else 1
	end

	-- Start shot slightly angled opposite to bend so it visibly whips back inside the post!
	local rightVec = Vector3.new(-dir.Z, 0, dir.X) -- 90 deg right of forward
	local startDir = flatUnit(dir - rightVec * (sign * 0.22))
	local launchDir = (startDir + Vector3.new(0, lift, 0)).Unit

	-- Vertical spin axis (+Y bends ball toward rightVec via Spin x Velocity; verify:
	-- Y x (0,0,-1) = (-1, 0, 0) = Left. So -Y bends Right, +Y bends Left!)
	local spinY = -sign * (cfg.SpinAmount * (0.75 + 0.35 * t))
	self:applyKick(launchDir * power, Vector3.new(0, spinY, 0), Color3.fromRGB(56, 206, 255), "CurveShot")
	return true
end

function BallController:performRainbowFlick(root: BasePart, facingDir: Vector3): (boolean, string?)
	local cfg = Config.Actions.RainbowFlick
	local ballPos = self.Ball.Position
	local flatDist = Vector3.new(ballPos.X - root.Position.X, 0, ballPos.Z - root.Position.Z).Magnitude
	if flatDist > cfg.Range then
		return false, "Move closer to the ball"
	end
	if ballPos.Y > cfg.MaxGroundBallY then
		return false, "Ball must be on the ground"
	end

	local dir = flatUnit(facingDir)
	local rightAxis = dir:Cross(Vector3.yAxis)
	local velocity = dir * cfg.ForwardVelocity + Vector3.new(0, cfg.UpwardVelocity, 0)

	-- Lift cleanly from player's feet in a readable arc over the player
	self.Ball.Position = Vector3.new(ballPos.X, math.max(ballPos.Y, Config.Ball.Radius + 0.3), ballPos.Z)
	self:applyKick(velocity, -rightAxis * cfg.Backspin, Color3.fromRGB(190, 130, 255), "RainbowFlick")
	return true, nil
end

function BallController:evaluateAerialKick(root: BasePart, aimDir: Vector3): (string?, boolean)
	-- Returns ("BicycleKick" | "Volley" | nil, inRange)
	local ballPos = self.Ball.Position
	local flatDist = Vector3.new(ballPos.X - root.Position.X, 0, ballPos.Z - root.Position.Z).Magnitude
	local ballY = ballPos.Y

	local volleyCfg = Config.Actions.Volley
	local bikeCfg = Config.Actions.BicycleKick

	if ballY < volleyCfg.MinBallY then
		return nil, false
	end

	local forward = flatUnit(root.CFrame.LookVector)
	local toBallFlat = Vector3.new(ballPos.X - root.Position.X, 0, ballPos.Z - root.Position.Z)
	local forwardDot = if toBallFlat.Magnitude > 0.25 then forward:Dot(toBallFlat.Unit) else 0
	local toGoal = flatUnit(Vector3.new(0, 0, Config.Goal.AwayGoalZ) - root.Position)
	local facingGoalDot = forward:Dot(toGoal)

	-- Bicycle kick triggers when the ball is high and overhead/behind or player's back is toward the goal
	local inBikeHeight = ballY >= bikeCfg.MinBallY and ballY <= bikeCfg.MaxBallY
	local inBikeRange = flatDist <= bikeCfg.Range
	local overheadPosition = (forwardDot <= 0.35) or (facingGoalDot <= -0.15) or (ballY >= 5.6 and flatDist <= 5.5)

	if inBikeHeight and inBikeRange and overheadPosition then
		return "BicycleKick", true
	end

	if ballY >= volleyCfg.MinBallY and ballY <= volleyCfg.MaxBallY and flatDist <= volleyCfg.Range then
		return "Volley", true
	end

	return nil, false
end

function BallController:performAerialKick(root: BasePart, aimDir: Vector3, chargeAlpha: number, kickKind: string): boolean
	local t = math.clamp(chargeAlpha, 0, 1)
	if kickKind == "BicycleKick" then
		local cfg = Config.Actions.BicycleKick
		local dir = applyGoalAssist(self.Ball.Position, flatUnit(aimDir), 0.48)
		local launchDir = (dir + Vector3.new(0, cfg.Lift, 0)).Unit
		local rightAxis = dir:Cross(Vector3.yAxis)
		self:applyKick(launchDir * cfg.Power, rightAxis * 22, Color3.fromRGB(255, 112, 42), "BicycleKick")
		if self.OnShotFeedback then
			self.OnShotFeedback("BICYCLE KICK!", "Accent")
		end
		return true
	else
		local cfg = Config.Actions.Volley
		local dir = applyGoalAssist(self.Ball.Position, flatUnit(aimDir), 0.36)
		local power = cfg.MinPower + (cfg.MaxPower - cfg.MinPower) * t
		local launchDir = (dir + Vector3.new(0, cfg.Lift, 0)).Unit
		local rightAxis = dir:Cross(Vector3.yAxis)
		self:applyKick(launchDir * power, rightAxis * 16, Color3.fromRGB(255, 186, 52), "Volley")
		if self.OnShotFeedback then
			self.OnShotFeedback("VOLLEY!", "Accent")
		end
		return true
	end
end

function BallController:performStandingTackle(root: BasePart, aimDir: Vector3): boolean
	local cfg = Config.Actions.StandingTackle
	local dist = (self.Ball.Position - root.Position).Magnitude
	if dist > cfg.Range then
		return false
	end

	local dir = flatUnit(aimDir)
	local launchDir = (dir + Vector3.new(0, cfg.Lift, 0)).Unit
	self:applyKick(launchDir * cfg.PokePower, Vector3.zero, Color3.fromRGB(220, 232, 245), "Poke")
	return true
end

function BallController:performSlideTackleTouch(root: BasePart, slideDir: Vector3): boolean
	local cfg = Config.Actions.SlideTackle
	local dist = (self.Ball.Position - root.Position).Magnitude
	if dist > cfg.Range or self.Ball.Position.Y > 4.2 then
		return false
	end

	local dir = flatUnit(slideDir)
	local launchDir = (dir + Vector3.new(0, cfg.Lift, 0)).Unit
	self:applyKick(launchDir * cfg.DeflectPower, Vector3.zero, Color3.fromRGB(200, 224, 255), "SlideDeflect")
	return true
end

function BallController:launchFromGoalkeeper(originPos: Vector3, clearDir: Vector3)
	local ball = self.Ball
	ball.CFrame = CFrame.new(originPos)
	local dir = flatUnit(clearDir)
	local vel = dir * Config.Goalkeeper.ClearPower + Vector3.new(0, Config.Goalkeeper.ClearUpward, 0)
	local rightAxis = dir:Cross(Vector3.yAxis)
	self:applyKick(vel, -rightAxis * 14, Color3.fromRGB(162, 244, 72), "GKClear", true)
end

function BallController:step(dt: number, players: { Player }, onDribbleTouch: (Player) -> ())
	local ball = self.Ball
	if not ball or not ball.Parent then
		return
	end

	local vel = ball.AssemblyLinearVelocity
	local pos = ball.Position
	local isGrounded = pos.Y <= (Config.Ball.Radius + 0.35)

	-- 1. Magnus curve acceleration from ball spin
	if self.SpinVec.Magnitude > 0.5 and vel.Magnitude > 4 then
		local magnusAccel = self.SpinVec:Cross(vel) * (Config.Ball.MagnusStrength * 0.025)
		-- Keep lateral curve readable without pushing ball into the floor
		magnusAccel = Vector3.new(magnusAccel.X, math.clamp(magnusAccel.Y, -6, 6), magnusAccel.Z)
		vel += magnusAccel * dt
	end

	-- 2. Smooth air drag / grass rolling friction
	local drag = if isGrounded then Config.Ball.GroundDrag else Config.Ball.AirDrag
	local damping = math.exp(-drag * dt)
	vel = Vector3.new(vel.X * damping, vel.Y * (if isGrounded then 1 else math.exp(-0.12 * dt)), vel.Z * damping)

	if isGrounded and Vector3.new(vel.X, 0, vel.Z).Magnitude < 0.35 then
		vel = Vector3.new(0, vel.Y, 0)
	end

	ball.AssemblyLinearVelocity = vel

	-- Decay spin smoothly
	local spinDecay = if isGrounded then Config.Ball.SpinDecayGround else Config.Ball.SpinDecayAir
	self.SpinVec *= math.exp(-spinDecay * dt)

	-- Disable shot trail once ball slows down
	if self.Trail.Enabled and vel.Magnitude < 22 then
		self.Trail.Enabled = false
	end

	-- Keep ball inside stadium safety bounds if anything ever knocks it out
	if pos.Y < -10 or math.abs(pos.X) > 130 or math.abs(pos.Z) > 165 then
		self:reset()
		return
	end

	-- 3. Natural non-attached dribbling & body-impact deflection with players
	local now = os.clock()
	if now < self.KickIgnoreUntil then
		return
	end

	for _, player in players do
		local char = player.Character
		if not char then
			continue
		end
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			continue
		end

		local animState = (char:GetAttribute("AnimState") :: string?) or "Idle"
		local isLocked = animState == "SlideTackle"
			or animState == "Fall"
			or animState == "Launched"
			or animState == "LandRoll"
			or animState == "StandUp"
			or animState == "BicycleKick"

		local delta = pos - root.Position
		local flatDelta = Vector3.new(delta.X, 0, delta.Z)
		local flatDist = flatDelta.Magnitude

		-- Check heavy impact launch if a booming GK clearance hits the player
		if self.LastKickWasGK and vel.Magnitude >= Config.Actions.Launch.HighImpactBallSpeed and delta.Magnitude <= 3.0 and not isLocked then
			self.LastKickWasGK = false
			ball.AssemblyLinearVelocity = -vel * 0.35 + Vector3.new(0, 12, 0)
			self.KickIgnoreUntil = now + 0.3
			if self.OnPlayerImpactLaunch then
				self.OnPlayerImpactLaunch(player, flatUnit(vel))
			end
			return
		end

		-- Fast ball body block / deflection
		if flatDist <= Config.Ball.BodyDeflectRadius and math.abs(delta.Y) <= 2.9 and vel.Magnitude > 36 and not isLocked then
			local outDir = if flatDist > 0.1 then flatDelta.Unit else flatUnit(root.CFrame.LookVector)
			ball.AssemblyLinearVelocity = outDir * math.clamp(vel.Magnitude * 0.45, 14, 34) + Vector3.new(0, 8, 0)
			self.SpinVec *= 0.2
			self.ActiveShot = false
			self.KickIgnoreUntil = now + 0.18
			return
		end

		-- Natural rhythmic dribbling touches (never welds/attaches ball!)
		if not isLocked and flatDist <= Config.Ball.DribbleRange and pos.Y <= Config.Ball.DribbleMaxBallHeight then
			local pVel = root.AssemblyLinearVelocity
			local pFlatVel = Vector3.new(pVel.X, 0, pVel.Z)
			local pSpeed = pFlatVel.Magnitude

			if pSpeed > 2.0 and (now - self.LastDribbleTime) >= Config.Ball.DribbleTouchInterval then
				local moveDir = pFlatVel.Unit
				local targetPos = root.Position + moveDir * Config.Ball.DribbleLeadDistance
				local toTarget = Vector3.new(targetPos.X - pos.X, 0, targetPos.Z - pos.Z)
				local desiredVel = moveDir * (pSpeed * Config.Ball.DribbleSpeedFactor) + toTarget * 4.2
				local maxDribbleSpeed = math.max(pSpeed * 1.32, 16)
				if desiredVel.Magnitude > maxDribbleSpeed then
					desiredVel = desiredVel.Unit * maxDribbleSpeed
				end

				ball.AssemblyLinearVelocity = Vector3.new(desiredVel.X, math.min(vel.Y, 2.5), desiredVel.Z)
				self.SpinVec = Vector3.zero
				self.ActiveShot = false
				self.LastKickWasGK = false
				self.LastDribbleTime = now
				if onDribbleTouch then
					onDribbleTouch(player)
				end
			elseif pSpeed <= 2.0 and flatDist < 2.2 then
				-- Gentle separation nudge when standing right next to the ball
				local away = if flatDist > 0.05 then flatDelta.Unit else flatUnit(root.CFrame.LookVector)
				ball.AssemblyLinearVelocity = Vector3.new(away.X * 6, vel.Y, away.Z * 6)
			end
		end
	end
end

return BallController
