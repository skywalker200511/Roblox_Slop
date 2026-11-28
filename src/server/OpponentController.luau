--!strict
-- Practice tackle opponent dummy controller:
-- Traps passed balls for tackle practice, and triggers real server-side physics
-- ragdoll (unanchored + BallSocketConstraints + limb collisions + tumble impulse)
-- when hit by a standing tackle (F) or slide tackle (C), then recovers cleanly.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CharacterBuilder = require(script.Parent.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)
local RagdollUtil = require(ReplicatedStorage.Shared.RagdollUtil)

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

	self.State = "Idle" -- Idle | HasBall | Ragdoll | StandUp | Return
	self.StateStart = os.clock()
	self.RagdollEndTime = 0
	self.ReturnAt = 0
	self.AnimStart = self.StateStart
	self.FacingDir = Vector3.new(0, 0, 1)
	self.HasBallUntil = 0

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
	RagdollUtil.setRagdoll(self.Model, false)
	self.Root.Anchored = true
	self.State = "Idle"
	self.StateStart = os.clock()
	self.RagdollEndTime = 0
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
	if self.State == "Ragdoll" and (now - self.StateStart) < 0.45 then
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

	local rightAxis = flatDir:Cross(Vector3.yAxis)
	if rightAxis.Magnitude < 0.01 then
		rightAxis = Vector3.new(1, 0, 0)
	else
		rightAxis = rightAxis.Unit
	end

	self.State = "Ragdoll"
	self.StateStart = now
	self.RagdollEndTime = now + (if isSlide then cfg.LaunchDuration else cfg.FallDuration)
	self.ReturnAt = self.RagdollEndTime + cfg.StandUpDuration + cfg.ReturnDelay
	self.FacingDir = -flatDir
	self.HasBallUntil = 0
	self.Model:SetAttribute("MoveSpeed", 0)

	-- Unanchor & let server physics simulate full-body limb ragdoll tumble
	self.Root.Anchored = false
	pcall(function()
		self.Root:SetNetworkOwner(nil)
	end)

	local launchVel = if isSlide
		then flatDir * 44 + Vector3.new(0, 26, 0)
		else flatDir * 22 + Vector3.new(0, 12, 0)
	local tumbleSpin = if isSlide
		then rightAxis * 10 + Vector3.new(0, 7, 0)
		else rightAxis * 6 + Vector3.new(0, 4, 0)

	self:_setAnim("Ragdoll", 0)
	RagdollUtil.setRagdoll(self.Model, true, launchVel, tumbleSpin)
	self:_emitDust(if isSlide then 12 else 7)

	if self.OnHitFeedback then
		self.OnHitFeedback(if isSlide then "OPPONENT LAUNCHED!" else "TACKLE HIT!", if isSlide then "Accent" else "Info")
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

	if self.State == "Ragdoll" then
		-- Safety bounds check if knocked off-map
		if root.Position.Y < -8 then
			self:reset()
			return
		end

		if now >= self.RagdollEndTime then
			local halfW = (Config.Pitch.Width / 2) + 12
			local halfL = (Config.Pitch.Length / 2) + 12
			local landedX = math.clamp(root.Position.X, -halfW, halfW)
			local landedZ = math.clamp(root.Position.Z, -halfL, halfL)
			local recoverPos = Vector3.new(landedX, self.HomePos.Y, landedZ)

			RagdollUtil.setRagdoll(self.Model, false)
			root.Anchored = true
			root.CFrame = CFrame.lookAt(recoverPos, recoverPos + self.FacingDir)

			self.State = "StandUp"
			self.StateStart = now
			self:_setAnim("StandUp", 0)
		end
		return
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
