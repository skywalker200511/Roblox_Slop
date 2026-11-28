--!strict
-- Server-authoritative football physics, explicit player possession,
-- smooth leading-foot dribbling, mouse-aimed shots (via shared ShotPhysics),
-- Magnus curve simulation, skills, tackles, and lightweight kick bursts.

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local BallController = {}
BallController.__index = BallController

local function makePanelPatch(ball: Part, name: string, localDir: Vector3)
	local patch = Instance.new("Part")
	patch.Name = name
	patch.Shape = Enum.PartType.Cylinder
	patch.Size = Vector3.new(0.11, 1.0, 1.0)
	patch.Color = Color3.fromRGB(26, 32, 42)
	patch.Material = Enum.Material.SmoothPlastic
	patch.CanCollide = false
	patch.CanQuery = false
	patch.CanTouch = false
	patch.CastShadow = false
	patch.Massless = true
	patch.CollisionGroup = "Ball"

	local r = Config.Ball.Radius - 0.02
	local unit = localDir.Unit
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
	ball.Color = Color3.fromRGB(252, 254, 255)
	ball.Material = Enum.Material.SmoothPlastic
	ball.TopSurface = Enum.SurfaceType.Smooth
	ball.BottomSurface = Enum.SurfaceType.Smooth
	ball.CustomPhysicalProperties = PhysicalProperties.new(0.45, 0.46, 0.56, 1.0, 0.78)
	ball.CollisionGroup = "Ball"
	ball:SetAttribute("OwnerUserId", 0)
	ball:SetAttribute("IsPossessed", false)
	ball.Parent = Workspace

	pcall(function()
		ball:SetNetworkOwner(nil)
	end)

	-- Classic football dark panel patches so ball spin & roll are clearly visible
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

	-- Lightweight kick burst particle emitter
	local kickBurst = Instance.new("ParticleEmitter")
	kickBurst.Name = "KickBurst"
	kickBurst.Enabled = false
	kickBurst.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
	kickBurst.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	kickBurst.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	kickBurst.Lifetime = NumberRange.new(0.18, 0.34)
	kickBurst.Speed = NumberRange.new(10, 22)
	kickBurst.SpreadAngle = Vector2.new(180, 180)
	kickBurst.Drag = 4.0
	kickBurst.Parent = ball

	-- Crisp flight trail after shots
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
	trail.Lifetime = 0.34
	trail.MinLength = 0.2
	trail.FaceCamera = true
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.95),
		NumberSequenceKeypoint.new(1, 0.12),
	})
	trail.Enabled = false
	trail.Parent = ball

	self.Ball = ball
	self.Trail = trail
	self.KickBurst = kickBurst
	self.SpinVec = Vector3.zero

	-- Explicit possession state
	self.Owner = nil :: Player?
	self.PickupLockUntil = 0
	self.DribblePhase = 0
	self.LastDribbleTapTime = 0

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

function BallController:setOwner(player: Player?)
	self.Owner = player
	self.Ball:SetAttribute("OwnerUserId", if player then player.UserId else 0)
	self.Ball:SetAttribute("IsPossessed", player ~= nil)
	if player then
		self.SpinVec = Vector3.zero
		self.ActiveShot = false
		self.ShotReported = false
		self.LastKickWasGK = false
		self.Trail.Enabled = false
	end
end

function BallController:releasePossession(pickupLockSec: number?)
	if self.Owner ~= nil then
		self:setOwner(nil)
	end
	if pickupLockSec and pickupLockSec > 0 then
		self.PickupLockUntil = math.max(self.PickupLockUntil, os.clock() + pickupLockSec)
	end
end

function BallController:setTrailColor(color: Color3, enabled: boolean)
	self.Trail.Color = ColorSequence.new(color)
	self.Trail.Enabled = enabled
end

function BallController:reset(position: Vector3?)
	self:releasePossession(0.25)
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
	self:setTrailColor(Color3.fromRGB(255, 255, 255), false)
end

function BallController:_placeAtKickingFoot(root: BasePart, flatAim: Vector3)
	-- Keep launch origin right at the player's foot so shots feel immediate and accurate
	local footOrigin = Vector3.new(
		root.Position.X + flatAim.X * 2.8,
		Config.Ball.Radius + 0.06,
		root.Position.Z + flatAim.Z * 2.8
	)
	self.Ball.CFrame = CFrame.new(footOrigin) * self.Ball.CFrame.Rotation
end

function BallController:applyKick(velocity: Vector3, spin: Vector3, trailColor: Color3, shotType: string, isGK: boolean?)
	self:releasePossession(0.32)
	local ball = self.Ball
	ball.AssemblyLinearVelocity = velocity
	self.SpinVec = spin
	ball.AssemblyAngularVelocity = spin * 0.45
	self.ActiveShot = not isGK and shotType ~= "RainbowFlick" and shotType ~= "Poke"
	self.ShotReported = false
	self.PostHitReported = false
	self.LastKickWasGK = if isGK then true else false
	self.LastShotType = shotType
	self:setTrailColor(trailColor, true)
	self.KickBurst:Emit(10)
end

function BallController:dispossess(knockDir: Vector3, power: number, lift: number, feedbackText: string?, feedbackStyle: string?)
	self:releasePossession(0.50)
	local dir = ShotPhysics.flatUnit(knockDir)
	local vel = (dir + Vector3.new(0, lift, 0)).Unit * power
	self.Ball.AssemblyLinearVelocity = vel
	self.SpinVec = Vector3.zero
	self.ActiveShot = false
	self.ShotReported = true
	self:setTrailColor(Color3.fromRGB(250, 232, 60), true)
	self.KickBurst:Emit(8)
	if feedbackText and self.OnShotFeedback then
		self.OnShotFeedback(feedbackText, feedbackStyle or "Info")
	end
end

function BallController:performNormalShot(player: Player, root: BasePart, cameraAimDir: Vector3, chargeAlpha: number): boolean
	local isOwner = (self.Owner == player)
	local dist = (self.Ball.Position - root.Position).Magnitude
	if not isOwner and dist > Config.Actions.NormalShot.Range then
		return false
	end

	local flatAim = ShotPhysics.flatUnit(cameraAimDir)
	if isOwner then
		self:_placeAtKickingFoot(root, flatAim)
	end

	local vel, spin = ShotPhysics.computeShot(cameraAimDir, chargeAlpha, "NormalShot", 0)
	self:applyKick(vel, spin, Color3.fromRGB(255, 226, 92), "NormalShot")
	return true
end

function BallController:performCurveShot(player: Player, root: BasePart, cameraAimDir: Vector3, chargeAlpha: number, curveSign: number): boolean
	local isOwner = (self.Owner == player)
	local dist = (self.Ball.Position - root.Position).Magnitude
	if not isOwner and dist > Config.Actions.CurveShot.Range then
		return false
	end

	local flatAim = ShotPhysics.flatUnit(cameraAimDir)
	if isOwner then
		self:_placeAtKickingFoot(root, flatAim)
	end

	local sign = curveSign
	if sign == 0 then
		sign = if self.Ball.Position.X >= 0 then -1 else 1
	end

	local vel, spin = ShotPhysics.computeShot(cameraAimDir, chargeAlpha, "CurveShot", sign)
	self:applyKick(vel, spin, Color3.fromRGB(56, 214, 255), "CurveShot")
	return true
end

function BallController:performRainbowFlick(player: Player, root: BasePart, facingDir: Vector3): (boolean, string?)
	local cfg = Config.Actions.RainbowFlick
	local isOwner = (self.Owner == player)
	local ballPos = self.Ball.Position
	local flatDist = Vector3.new(ballPos.X - root.Position.X, 0, ballPos.Z - root.Position.Z).Magnitude

	if not isOwner and flatDist > cfg.Range then
		return false, "Move closer to the ball"
	end
	if not isOwner and ballPos.Y > cfg.MaxGroundBallY then
		return false, "Ball must be on the ground"
	end

	local dir = ShotPhysics.flatUnit(facingDir)
	local rightAxis = dir:Cross(Vector3.yAxis)
	local velocity = dir * cfg.ForwardVelocity + Vector3.new(0, cfg.UpwardVelocity, 0)

	if isOwner then
		self:_placeAtKickingFoot(root, dir)
	else
		self.Ball.Position = Vector3.new(ballPos.X, math.max(ballPos.Y, Config.Ball.Radius + 0.3), ballPos.Z)
	end

	self:applyKick(velocity, -rightAxis * cfg.Backspin, Color3.fromRGB(196, 138, 255), "RainbowFlick")
	return true, nil
end

function BallController:evaluateAerialKick(player: Player, root: BasePart): (string?, boolean)
	-- Aerial kicks only trigger on an airborne, unpossessed ball
	if self.Owner == player then
		return nil, false
	end

	local ballPos = self.Ball.Position
	local flatDist = Vector3.new(ballPos.X - root.Position.X, 0, ballPos.Z - root.Position.Z).Magnitude
	local ballY = ballPos.Y

	local volleyCfg = Config.Actions.Volley
	local bikeCfg = Config.Actions.BicycleKick
	if ballY < volleyCfg.MinBallY then
		return nil, false
	end

	local forward = ShotPhysics.flatUnit(root.CFrame.LookVector)
	local toBallFlat = Vector3.new(ballPos.X - root.Position.X, 0, ballPos.Z - root.Position.Z)
	local forwardDot = if toBallFlat.Magnitude > 0.25 then forward:Dot(toBallFlat.Unit) else 0
	local toGoal = ShotPhysics.flatUnit(Vector3.new(0, 0, Config.Goal.AwayGoalZ) - root.Position)
	local facingGoalDot = forward:Dot(toGoal)

	local inBikeHeight = ballY >= bikeCfg.MinBallY and ballY <= bikeCfg.MaxBallY
	local inBikeRange = flatDist <= bikeCfg.Range
	local overheadPosition = (forwardDot <= 0.35) or (facingGoalDot <= -0.15) or (ballY >= 6.4 and flatDist <= 6.2)

	if inBikeHeight and inBikeRange and overheadPosition then
		return "BicycleKick", true
	end

	if ballY >= volleyCfg.MinBallY and ballY <= volleyCfg.MaxBallY and flatDist <= volleyCfg.Range then
		return "Volley", true
	end

	return nil, false
end

function BallController:performAerialKick(root: BasePart, cameraAimDir: Vector3, chargeAlpha: number, kickKind: string): boolean
	local vel, spin = ShotPhysics.computeShot(cameraAimDir, chargeAlpha, kickKind, 0)
	if kickKind == "BicycleKick" then
		self:applyKick(vel, spin, Color3.fromRGB(255, 118, 42), "BicycleKick")
		if self.OnShotFeedback then
			self.OnShotFeedback("BICYCLE KICK!", "Accent")
		end
	else
		self:applyKick(vel, spin, Color3.fromRGB(255, 194, 56), "Volley")
		if self.OnShotFeedback then
			self.OnShotFeedback("VOLLEY!", "Accent")
		end
	end
	return true
end

function BallController:performStandingTackle(player: Player, root: BasePart, aimDir: Vector3): boolean
	-- A player tackling while already controlling the ball does not drop their own possession
	if self.Owner == player then
		return false
	end

	local cfg = Config.Actions.StandingTackle
	local dist = (self.Ball.Position - root.Position).Magnitude
	if dist > cfg.Range then
		return false
	end

	local dir = ShotPhysics.flatUnit(aimDir)
	if self.Owner ~= nil then
		self:dispossess(dir, cfg.PokePower, cfg.Lift, "TACKLE WON!", "Info")
	else
		local launchDir = (dir + Vector3.new(0, cfg.Lift, 0)).Unit
		self:applyKick(launchDir * cfg.PokePower, Vector3.zero, Color3.fromRGB(224, 236, 248), "Poke")
	end
	return true
end

function BallController:performSlideTackleTouch(player: Player, root: BasePart, slideDir: Vector3): boolean
	-- Never accidentally lose own possession on a slide
	if self.Owner == player then
		return false
	end

	local cfg = Config.Actions.SlideTackle
	local dist = (self.Ball.Position - root.Position).Magnitude
	if dist > cfg.Range or self.Ball.Position.Y > 4.8 then
		return false
	end

	local dir = ShotPhysics.flatUnit(slideDir)
	if self.Owner ~= nil then
		self:dispossess(dir, cfg.DeflectPower, cfg.Lift, "SLIDE TACKLE!", "Info")
	else
		local launchDir = (dir + Vector3.new(0, cfg.Lift, 0)).Unit
		self:applyKick(launchDir * cfg.DeflectPower, Vector3.zero, Color3.fromRGB(206, 230, 255), "SlideDeflect")
	end
	return true
end

function BallController:launchFromGoalkeeper(originPos: Vector3, clearDir: Vector3)
	self:releasePossession(0.45)
	local ball = self.Ball
	ball.CFrame = CFrame.new(originPos)
	local dir = ShotPhysics.flatUnit(clearDir)
	local vel = dir * Config.Goalkeeper.ClearPower + Vector3.new(0, Config.Goalkeeper.ClearUpward, 0)
	local rightAxis = dir:Cross(Vector3.yAxis)
	self:applyKick(vel, -rightAxis * 14, Color3.fromRGB(162, 244, 72), "GKClear", true)
end

function BallController:step(dt: number, players: { Player }, onDribbleTouch: (Player) -> ())
	local ball = self.Ball
	if not ball or not ball.Parent then
		return
	end

	local now = os.clock()

	-- 1. If a player has explicit possession, smoothly carry the ball right at their leading foot
	if self.Owner ~= nil then
		local owner = self.Owner
		local char = owner.Character
		local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil

		if not owner.Parent or not char or not root then
			self:releasePossession(0.1)
		else
			local animState = (char:GetAttribute("AnimState") :: string?) or "Idle"
			if animState == "Launched" or animState == "LandRoll" then
				-- Heavy impact/launch knocks the ball loose cleanly
				local looseDir = ShotPhysics.flatUnit(root.CFrame.LookVector)
				self:dispossess(looseDir, 24, 0.25)
				return
			end

			local pVel = root.AssemblyLinearVelocity
			local pFlatVel = Vector3.new(pVel.X, 0, pVel.Z)
			local pSpeed = pFlatVel.Magnitude

			-- Blend facing direction with movement direction so sharp turns stay glued to the leading foot
			local facing = ShotPhysics.flatUnit(root.CFrame.LookVector)
			local leadDir = if pSpeed > 2.5 then ShotPhysics.flatUnit(facing:Lerp(pFlatVel.Unit, 0.55)) else facing
			local rightDir = Vector3.new(-leadDir.Z, 0, leadDir.X)

			-- Subtle rhythmic left-right footwork weave while dribbling
			if pSpeed > 2.0 then
				self.DribblePhase += dt * (4.5 + pSpeed * 0.22)
				if (now - self.LastDribbleTapTime) >= Config.Ball.PossessionDribbleTapInterval then
					self.LastDribbleTapTime = now
					if onDribbleTouch then
						onDribbleTouch(owner)
					end
				end
			end

			local weave = if pSpeed > 2.0 then math.sin(self.DribblePhase) * 0.42 else 0.28
			local leadDist = Config.Ball.PossessionLeadDistance + math.min(pSpeed * 0.022, 0.75)

			-- Keep ball inside stadium perimeter boards while dribbling
			local halfW = (Config.Pitch.Width / 2) + 14.5
			local halfL = (Config.Pitch.Length / 2) + 16.5
			local targetX = math.clamp(root.Position.X + leadDir.X * leadDist + rightDir.X * weave, -halfW, halfW)
			local targetZ = math.clamp(root.Position.Z + leadDir.Z * leadDist + rightDir.Z * weave, -halfL, halfL)
			local targetY = Config.Ball.Radius + 0.03
			local targetPos = Vector3.new(targetX, targetY, targetZ)

			-- Feedforward velocity + critically damped spring correction:
			-- zero lag behind sprinting player, smooth around sharp turns, no teleporting or jitter!
			local posError = targetPos - ball.Position
			local followRate = Config.Ball.PossessionFollowRate
			local desiredVel = Vector3.new(
				pFlatVel.X + posError.X * followRate,
				posError.Y * 22,
				pFlatVel.Z + posError.Z * followRate
			)

			-- Cap extreme correction spikes while guaranteeing the ball never lags far behind
			if posError.Magnitude > 9.0 then
				ball.CFrame = CFrame.new(ball.Position:Lerp(targetPos, 0.45)) * ball.CFrame.Rotation
			end

			ball.AssemblyLinearVelocity = desiredVel

			-- Realistic rolling spin matching actual ground motion
			local flatMove = Vector3.new(desiredVel.X, 0, desiredVel.Z)
			if flatMove.Magnitude > 0.4 then
				local rollAxis = Vector3.yAxis:Cross(flatMove.Unit)
				ball.AssemblyAngularVelocity = rollAxis * (flatMove.Magnitude / Config.Ball.Radius)
			else
				ball.AssemblyAngularVelocity = Vector3.zero
			end

			return
		end
	end

	-- 2. Free-ball physics simulation (Magnus curve, drag, bounds)
	local vel = ball.AssemblyLinearVelocity
	local pos = ball.Position
	local isGrounded = pos.Y <= (Config.Ball.Radius + 0.35)

	if self.SpinVec.Magnitude > 0.5 and vel.Magnitude > 4 then
		local magnusAccel = self.SpinVec:Cross(vel) * (Config.Ball.MagnusStrength * 0.025)
		magnusAccel = Vector3.new(magnusAccel.X, math.clamp(magnusAccel.Y, -6, 6), magnusAccel.Z)
		vel += magnusAccel * dt
	end

	local drag = if isGrounded then Config.Ball.GroundDrag else Config.Ball.AirDrag
	local damping = math.exp(-drag * dt)
	vel = Vector3.new(vel.X * damping, vel.Y * (if isGrounded then 1 else math.exp(-0.12 * dt)), vel.Z * damping)

	if isGrounded and Vector3.new(vel.X, 0, vel.Z).Magnitude < 0.35 then
		vel = Vector3.new(0, vel.Y, 0)
	end

	ball.AssemblyLinearVelocity = vel

	local spinDecay = if isGrounded then Config.Ball.SpinDecayGround else Config.Ball.SpinDecayAir
	self.SpinVec *= math.exp(-spinDecay * dt)

	if self.Trail.Enabled and vel.Magnitude < 24 then
		self.Trail.Enabled = false
	end

	-- Safety bounds check
	if pos.Y < -10 or math.abs(pos.X) > 155 or math.abs(pos.Z) > 200 then
		self:reset()
		return
	end

	-- 3. Check if an eligible player takes possession of the free ball
	if now < self.PickupLockUntil then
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
			or animState == "Volley"
			or animState == "NormalShot"
			or animState == "CurveShot"
			or animState == "RainbowFlick"

		local delta = pos - root.Position
		local flatDelta = Vector3.new(delta.X, 0, delta.Z)
		local flatDist = flatDelta.Magnitude

		-- Heavy GK clearance impact triggers brief arcade launch
		if self.LastKickWasGK and vel.Magnitude >= Config.Actions.Launch.HighImpactBallSpeed and delta.Magnitude <= 3.4 and not isLocked then
			self.LastKickWasGK = false
			ball.AssemblyLinearVelocity = -vel * 0.35 + Vector3.new(0, 14, 0)
			self.PickupLockUntil = now + 0.45
			if self.OnPlayerImpactLaunch then
				self.OnPlayerImpactLaunch(player, ShotPhysics.flatUnit(vel))
			end
			return
		end

		if isLocked then
			continue
		end

		-- Claim explicit possession when close to a grounded/low controllable ball
		if flatDist <= Config.Ball.ClaimRange and pos.Y <= Config.Ball.ClaimMaxHeight and vel.Magnitude <= Config.Ball.ClaimMaxSpeed then
			self:setOwner(player)
			return
		end

		-- Mid-air fast shot body deflection
		if flatDist <= Config.Ball.BodyDeflectRadius and math.abs(delta.Y) <= 3.4 and vel.Magnitude > Config.Ball.ClaimMaxSpeed then
			local outDir = if flatDist > 0.1 then flatDelta.Unit else ShotPhysics.flatUnit(root.CFrame.LookVector)
			ball.AssemblyLinearVelocity = outDir * math.clamp(vel.Magnitude * 0.42, 16, 36) + Vector3.new(0, 9, 0)
			self.SpinVec *= 0.2
			self.ActiveShot = false
			self.PickupLockUntil = now + 0.22
			return
		end
	end
end

return BallController
