--!strict
-- Practice tackle opponent dummy controller:
-- Can trap/take possession of balls passed or kicked near it so you can test
-- standing tackles (F) and slide tackles (C), and reacts with knockback or
-- airborne launch + recovery when tackled.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CharacterBuilder = require(script.Parent.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)

local OpponentController = {}
OpponentController.__index = OpponentController

function OpponentController.new(onHitFeedback: (string, string?) -> ())
	local self = setmetatable({}, OpponentController)

	local existing = Workspace:FindFirstChild("OpponentDummy")
	if existing then
		existing:Destroy()
	end

	local homePos = Config.Opponent.HomePosition
	local rig = CharacterBuilder.createRig("OpponentDummy", false, CFrame.lookAt(homePos, homePos + Vector3.new(0, 0, 10)), "Opponent")
	rig.Parent = Workspace

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true

	self.Model = rig
	self.Root = root
	self.HomePos = homePos
	self.OnHitFeedback = onHitFeedback

	self.State = "Idle" -- Idle | HasBall | Fall | Launched | LandRoll | StandUp | Return
	self.StateStart = os.clock()
	self.ReturnAt = 0
	self.AnimStart = self.StateStart
	self.StartPos = homePos
	self.TargetPos = homePos
	self.LaunchHeight = 0
	self.FacingDir = Vector3.new(0, 0, 1)
	self.HasBallUntil = 0
	self.LastDribbleStepTime = 0

	self:_setAnim("Idle", 0)
	return self
end

function OpponentController:_emitDust(count: number)
	local att = self.Root:FindFirstChild("FootVFXAttachment")
	if att then
		local dust = att:FindFirstChild("DustPuff") :: ParticleEmitter?
		if dust then
			dust:Emit(count)
		end
	end
end

function OpponentController:_setAnim(animState: string, animDir: number)
	self.AnimStart = os.clock()
	self.Model:SetAttribute("AnimState", animState)
	self.Model:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
	self.Model:SetAttribute("AnimDir", animDir)
end

function OpponentController:reset()
	self.State = "Idle"
	self.StateStart = os.clock()
	self.ReturnAt = 0
	self.HasBallUntil = 0
	self.FacingDir = Vector3.new(0, 0, 1)
	self.Root.CFrame = CFrame.lookAt(self.HomePos, self.HomePos + self.FacingDir)
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim("Idle", 0)
end

function OpponentController:canHoldBall(): boolean
	return self.State == "HasBall" and os.clock() < self.HasBallUntil
end

function OpponentController:canClaimBall(ballPos: Vector3, ballVel: Vector3): boolean
	if self.State ~= "Idle" and self.State ~= "Return" then
		return false
	end
	if os.clock() < self.ReturnAt then
		return false
	end
	local cfg = Config.Opponent
	local delta = ballPos - self.Root.Position
	local flatDist = Vector3.new(delta.X, 0, delta.Z).Magnitude
	return flatDist <= (cfg.ClaimRange or 5.6)
		and ballPos.Y <= (Config.Ball.ClaimMaxHeight or 3.4)
		and ballVel.Magnitude <= (Config.Ball.ClaimMaxSpeed or 68)
end

function OpponentController:stepPossession(dt: number, ball: BasePart)
	local now = os.clock()
	if now >= self.HasBallUntil then
		self.State = "Idle"
		self.Model:SetAttribute("MoveSpeed", 0)
		self:_setAnim("Idle", 0)
		return
	end

	local root = self.Root
	local cfg = Config.Opponent
	local leadForward = cfg.FootLeadForward or 2.1
	local forward = Vector3.new(self.FacingDir.X, 0, self.FacingDir.Z)
	if forward.Magnitude < 0.01 then
		forward = Vector3.new(0, 0, 1)
	else
		forward = forward.Unit
	end

	-- Face toward center pitch so the player can approach & tackle easily
	local towardCenter = Vector3.new(-root.Position.X, 0, -root.Position.Z)
	if towardCenter.Magnitude > 2 then
		self.FacingDir = towardCenter.Unit
		forward = self.FacingDir
	end
	root.CFrame = CFrame.lookAt(root.Position, root.Position + forward)
	self.Model:SetAttribute("MoveSpeed", 0)

	local targetBallPos = Vector3.new(
		root.Position.X + forward.X * leadForward,
		Config.Ball.Radius + 0.02,
		root.Position.Z + forward.Z * leadForward
	)
	local prevPos = ball.Position
	local nextPos = prevPos:Lerp(targetBallPos, 1 - math.exp(-32 * dt))
	local stepDelta = nextPos - prevPos
	local stepFlat = Vector3.new(stepDelta.X, 0, stepDelta.Z)

	local nextRot = ball.CFrame.Rotation
	if stepFlat.Magnitude > 0.002 then
		local rollAxis = Vector3.yAxis:Cross(stepFlat.Unit)
		local rollAngle = stepFlat.Magnitude / Config.Ball.Radius
		nextRot = CFrame.fromAxisAngle(rollAxis, rollAngle) * nextRot
	end

	ball.CFrame = CFrame.new(nextPos) * nextRot
	ball.AssemblyLinearVelocity = Vector3.zero
	ball.AssemblyAngularVelocity = Vector3.zero
end

function OpponentController:tryHitByTackle(attackerRoot: BasePart, tackleDir: Vector3, isSlide: boolean): boolean
	local now = os.clock()
	if (now - self.AnimStart) < 0.25 and (self.State == "Fall" or self.State == "Launched") then
		return false
	end

	local cfg = Config.Opponent
	local hitRadius = if isSlide then Config.Actions.SlideTackle.OpponentHitRange else Config.Actions.StandingTackle.OpponentHitRange
	local myPos = self.Root.Position
	local dist = (myPos - attackerRoot.Position).Magnitude
	if dist > hitRadius then
		return false
	end

	local flatDir = Vector3.new(tackleDir.X, 0, tackleDir.Z)
	if flatDir.Magnitude < 0.01 then
		flatDir = Vector3.new(myPos.X - attackerRoot.Position.X, 0, myPos.Z - attackerRoot.Position.Z)
	end
	if flatDir.Magnitude < 0.01 then
		flatDir = Vector3.new(0, 0, 1)
	else
		flatDir = flatDir.Unit
	end

	self.StartPos = myPos
	self.StateStart = now
	self.ReturnAt = now + cfg.ReturnDelay
	self.FacingDir = -flatDir
	self.HasBallUntil = 0
	self.Model:SetAttribute("MoveSpeed", 0)

	if isSlide then
		self.State = "Launched"
		self.TargetPos = myPos + flatDir * cfg.SlideLaunchDistance
		self.LaunchHeight = cfg.SlideLaunchHeight
		self:_setAnim("Launched", 0)
		self:_emitDust(10)
		if self.OnHitFeedback then
			self.OnHitFeedback("OPPONENT LAUNCHED!", "Accent")
		end
	else
		self.State = "Fall"
		self.TargetPos = myPos + flatDir * cfg.StandingKnockDistance
		self.LaunchHeight = 0
		self:_setAnim("Fall", 0)
		self:_emitDust(6)
		if self.OnHitFeedback then
			self.OnHitFeedback("TACKLE HIT!", "Info")
		end
	end

	return true
end

function OpponentController:step(dt: number, players: { Player })
	local _ = players
	local now = os.clock()
	local elapsed = now - self.StateStart
	local root = self.Root
	local cfg = Config.Opponent

	if self.State == "HasBall" then
		if now >= self.HasBallUntil then
			self.State = "Idle"
			self.Model:SetAttribute("MoveSpeed", 0)
			self:_setAnim("Idle", 0)
		end
		return
	end

	if self.State == "Fall" then
		local dur = cfg.FallDuration
		local t = math.clamp(elapsed / dur, 0, 1)
		local eased = 1 - (1 - t) * (1 - t)
		local pos = self.StartPos:Lerp(self.TargetPos, eased)
		root.CFrame = CFrame.lookAt(pos, pos + self.FacingDir)

		if t >= 1 then
			self.State = "StandUp"
			self.StateStart = now
			self:_setAnim("StandUp", 0)
		end
	elseif self.State == "Launched" then
		local dur = cfg.LaunchDuration
		local t = math.clamp(elapsed / dur, 0, 1)
		local pos = self.StartPos:Lerp(self.TargetPos, t)
		local arcY = math.sin(t * math.pi) * self.LaunchHeight
		root.CFrame = CFrame.lookAt(Vector3.new(pos.X, pos.Y + arcY, pos.Z), Vector3.new(pos.X, pos.Y + arcY, pos.Z) + self.FacingDir)

		if t >= 1 then
			self.State = "LandRoll"
			self.StateStart = now
			self:_setAnim("LandRoll", 0)
			self:_emitDust(12)
		end
	elseif self.State == "LandRoll" then
		if elapsed >= cfg.LandRollDuration then
			self.State = "StandUp"
			self.StateStart = now
			self:_setAnim("StandUp", 0)
		end
	elseif self.State == "StandUp" then
		if elapsed >= cfg.StandUpDuration then
			self.State = "Return"
			self.StateStart = now
			self:_setAnim("Idle", 0)
		end
	elseif self.State == "Return" then
		if now < self.ReturnAt then
			return
		end
		local curPos = root.Position
		local toHome = self.HomePos - curPos
		local dist = toHome.Magnitude
		if dist <= 0.4 then
			root.CFrame = CFrame.lookAt(self.HomePos, self.HomePos + Vector3.new(0, 0, 10))
			self.Model:SetAttribute("MoveSpeed", 0)
			self.State = "Idle"
		else
			local stepDist = math.min(dist, cfg.ReturnSpeed * dt)
			local nextPos = curPos + toHome.Unit * stepDist
			root.CFrame = CFrame.lookAt(nextPos, nextPos + Vector3.new(0, 0, 10))
			self.Model:SetAttribute("MoveSpeed", cfg.ReturnSpeed)
		end
	end

	-- When a ball is trapped by the dummy, keep possession active for tackle testing
	if self.State == "Idle" and (now - self.AnimStart) > 0.25 and (root.Position - self.HomePos).Magnitude < 0.5 then
		local ball = Workspace:FindFirstChild("Football") :: BasePart?
		if ball and ball:GetAttribute("PossessedByOpponent") == true and self.HasBallUntil == 0 then
			self.State = "HasBall"
			self.HasBallUntil = now + (cfg.HoldDuration or 4.0)
			self:_setAnim("Idle", 0)
		end
	end
end

return OpponentController
