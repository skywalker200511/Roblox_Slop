--!strict
-- Autonomous reactive Goalkeeper AI + manual test controls (1 / 2 / 3).
-- Actively tracks the ball across the goal line, narrows the angle when the
-- attacker enters the box, predicts incoming curved/straight shot paths via
-- ShotPhysics, launches full-stretch dives with vertical leap height matched
-- to shot elevation, parries saves safely wide, and recovers cleanly.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CharacterBuilder = require(script.Parent.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local GoalkeeperController = {}
GoalkeeperController.__index = GoalkeeperController

function GoalkeeperController.new(ballController: any, onSaveEvent: (string, string?) -> ())
	local self = setmetatable({}, GoalkeeperController)

	local existing = Workspace:FindFirstChild("Goalkeeper")
	if existing then
		existing:Destroy()
	end

	local homePos = Config.Goalkeeper.HomePosition
	local homeCF = CFrame.lookAt(homePos, homePos + Vector3.new(0, 0, 10))
	local rig = CharacterBuilder.createRig("Goalkeeper", true, homeCF)
	rig.Parent = Workspace

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true

	self.Model = rig
	self.Root = root
	self.HomePos = homePos
	self.BallController = ballController
	self.OnSaveEvent = onSaveEvent

	self.State = "Idle"
	self.StateStart = os.clock()
	self.DiveStartPos = homePos
	self.DiveTargetPos = homePos
	self.DiveHopHeight = 2.0
	self.DiveWorldSign = 0
	self.LastSaveTime = 0
	self.ShotDetectedAt = 0

	self:_setAnim("Idle", 0)
	return self
end

function GoalkeeperController:_emitDust(count: number)
	local att = self.Root:FindFirstChild("FootVFXAttachment")
	if att then
		local dust = att:FindFirstChild("DustPuff") :: ParticleEmitter?
		if dust then
			dust:Emit(count)
		end
	end
end

function GoalkeeperController:_setAnim(animState: string, animDir: number)
	self.Model:SetAttribute("AnimState", animState)
	self.Model:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
	self.Model:SetAttribute("AnimDir", animDir)
end

function GoalkeeperController:reset()
	self.State = "Idle"
	self.StateStart = os.clock()
	self.DiveWorldSign = 0
	self.ShotDetectedAt = 0
	self.Root.CFrame = CFrame.lookAt(self.HomePos, self.HomePos + Vector3.new(0, 0, 10))
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim("Idle", 0)
end

function GoalkeeperController:_startDive(targetX: number, targetZ: number, hopHeight: number, worldSign: number)
	local curPos = self.Root.Position
	local animDir = -worldSign
	local halfGoal = (Config.Goal.Width / 2) - 2.0
	local clampedX = math.clamp(targetX, -halfGoal, halfGoal)

	self.State = if worldSign < 0 then "DiveLeft" else "DiveRight"
	self.StateStart = os.clock()
	self.DiveStartPos = curPos
	self.DiveTargetPos = Vector3.new(clampedX, self.HomePos.Y, targetZ)
	self.DiveHopHeight = math.clamp(hopHeight, 0.8, 5.4)
	self.DiveWorldSign = worldSign
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim(if worldSign < 0 then "GKDiveLeft" else "GKDiveRight", animDir)
	self:_emitDust(8)
end

function GoalkeeperController:triggerDive(direction: string)
	if self.State == "DiveLeft" or self.State == "DiveRight" or self.State == "Clear" then
		return
	end
	local worldSign = if direction == "Left" then -1 else 1
	local curPos = self.Root.Position
	self:_startDive(curPos.X + worldSign * Config.Goalkeeper.DiveDistance, self.HomePos.Z, 2.2, worldSign)
end

function GoalkeeperController:triggerLongBall()
	if self.State == "Clear" then
		return
	end

	self.State = "Clear"
	self.StateStart = os.clock()
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim("GKClear", 0)

	local curPos = Vector3.new(math.clamp(self.Root.Position.X, -11, 11), self.HomePos.Y, self.HomePos.Z)
	self.Root.CFrame = CFrame.lookAt(curPos, curPos + Vector3.new(0, 0, 20))

	task.delay(0.16, function()
		if not self.Model or not self.Model.Parent then
			return
		end
		local launchOrigin = curPos + Vector3.new(0, -1.6, 4.2)
		local spreadX = (math.random() - 0.5) * 0.24
		local clearDir = Vector3.new(spreadX, 0, 1).Unit
		self.BallController:launchFromGoalkeeper(launchOrigin, clearDir)
		if self.OnSaveEvent then
			self.OnSaveEvent("GK LONG BALL!", "Info")
		end
	end)
end

function GoalkeeperController:_predictShotIntercept(ballPos: Vector3, ballVel: Vector3, keeperZ: number): (Vector3?, number)
	if ballVel.Z >= -14 or ballPos.Z <= keeperZ or ballPos.Z > (keeperZ + 165) then
		return nil, 999
	end

	local horizon = 1.05
	local segs = 12
	local points = ShotPhysics.sampleTrajectory(ballPos, ballVel, self.BallController.SpinVec, horizon, segs)
	local dtSeg = horizon / segs

	for i = 1, segs do
		local p0 = points[i]
		local p1 = points[i + 1]
		if p0.Z > keeperZ and p1.Z <= keeperZ then
			local denom = math.max(p0.Z - p1.Z, 0.001)
			local frac = math.clamp((p0.Z - keeperZ) / denom, 0, 1)
			local hitPos = p0:Lerp(p1, frac)
			local hitTime = ((i - 1) + frac) * dtSeg
			return hitPos, hitTime
		end
	end

	return nil, 999
end

function GoalkeeperController:step(dt: number)
	local now = os.clock()
	local elapsed = now - self.StateStart
	local root = self.Root
	local ball = self.BallController.Ball
	local ballPos = ball.Position
	local ballVel = ball.AssemblyLinearVelocity
	local cfg = Config.Goalkeeper

	if self.State == "DiveLeft" or self.State == "DiveRight" then
		local dur = cfg.DiveDuration
		local t = math.clamp(elapsed / dur, 0, 1)
		local eased = 1 - (1 - t) * (1 - t)
		local pos = self.DiveStartPos:Lerp(self.DiveTargetPos, eased)
		local hopY = math.sin(t * math.pi) * self.DiveHopHeight
		root.CFrame = CFrame.lookAt(Vector3.new(pos.X, pos.Y + hopY, pos.Z), Vector3.new(pos.X, pos.Y + hopY, pos.Z + 10))

		if t >= 1 then
			self.State = "Land"
			self.StateStart = now
			self:_setAnim("GKLand", -self.DiveWorldSign)
			self:_emitDust(12)
		end
	elseif self.State == "Land" then
		if elapsed >= cfg.LandDuration then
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
	elseif self.State == "Clear" then
		if elapsed >= 0.52 then
			self.State = "Return"
			self.StateStart = now
			self:_setAnim("Idle", 0)
		end
	elseif self.State == "Return" then
		local curPos = root.Position
		local toHome = self.HomePos - curPos
		local dist = toHome.Magnitude
		if dist <= 0.5 then
			root.CFrame = CFrame.lookAt(self.HomePos, self.HomePos + Vector3.new(0, 0, 10))
			self.Model:SetAttribute("MoveSpeed", 0)
			self.State = "Idle"
		else
			local stepDist = math.min(dist, cfg.ReturnSpeed * dt)
			local nextPos = curPos + toHome.Unit * stepDist
			root.CFrame = CFrame.lookAt(nextPos, nextPos + Vector3.new(0, 0, 10))
			self.Model:SetAttribute("MoveSpeed", cfg.ReturnSpeed)
		end
	else
		local curPos = root.Position
		local halfGoal = (Config.Goal.Width / 2) - 2.2

		local boxProgress = math.clamp((ballPos.Z - (Config.Goal.AwayGoalZ + 65)) / -48, 0, 1)
		local desiredZ = self.HomePos.Z + (cfg.MaxAdvanceZ - self.HomePos.Z) * boxProgress
		local desiredX = math.clamp(ballPos.X * 0.36, -halfGoal * 0.68, halfGoal * 0.68)

		local isShotIncoming = (self.BallController.Owner == nil) and (ballVel.Z < -16) and (ballPos.Z > curPos.Z)
		if isShotIncoming then
			if self.ShotDetectedAt == 0 then
				self.ShotDetectedAt = now
			end

			local hitPos, hitTime = self:_predictShotIntercept(ballPos, ballVel, curPos.Z)
			if hitPos then
				local onTargetX = math.abs(hitPos.X) <= (Config.Goal.Width / 2 + 3.2)
				local onTargetY = hitPos.Y <= (Config.Goal.Height + 2.5) and hitPos.Y >= 0

				if onTargetX and onTargetY then
					desiredX = math.clamp(hitPos.X, -halfGoal, halfGoal)

					local lateralGap = hitPos.X - curPos.X
					local reactionReady = (now - self.ShotDetectedAt) >= cfg.ReactionDelay
					if reactionReady and hitTime <= cfg.AutoDiveWindow and math.abs(lateralGap) > 3.2 then
						local diveSign = if lateralGap < 0 then -1 else 1
						local maxReachX = curPos.X + diveSign * math.min(math.abs(lateralGap), cfg.DiveDistance)
						local hopHeight = math.clamp((hitPos.Y - 5.2) * 0.65, 1.0, 5.2)
						self:_startDive(maxReachX, curPos.Z, hopHeight, diveSign)
						self.ShotDetectedAt = 0
						return
					end
				end
			end
		else
			self.ShotDetectedAt = 0

			local distToBall = (ballPos - curPos).Magnitude
			if self.BallController.Owner ~= nil and ballPos.Z < (Config.Goal.AwayGoalZ + 22) and distToBall <= 11.5 and distToBall >= 4.2 then
				local diveSign = if ballPos.X < curPos.X then -1 else 1
				self:_startDive(ballPos.X, math.min(ballPos.Z - 1.5, cfg.MaxAdvanceZ + 2), 1.0, diveSign)
				return
			end
		end

		local targetPos = Vector3.new(desiredX, self.HomePos.Y, desiredZ)
		local diff = targetPos - curPos
		local dist = diff.Magnitude
		if dist > 0.2 then
			local stepDist = math.min(dist, cfg.ShuffleSpeed * dt)
			local nextPos = curPos + diff.Unit * stepDist
			root.CFrame = CFrame.lookAt(nextPos, nextPos + Vector3.new(0, 0, 10))
			self.Model:SetAttribute("MoveSpeed", stepDist / math.max(dt, 0.001))
		else
			self.Model:SetAttribute("MoveSpeed", 0)
		end
	end

	if (now - self.LastSaveTime) < 0.45 or self.State == "Clear" then
		return
	end

	local isDiving = (self.State == "DiveLeft" or self.State == "DiveRight" or self.State == "Land")
	local reach = if isDiving then cfg.DiveSaveReachRadius else cfg.SaveReachRadius
	local keeperCenter = root.Position + Vector3.new(if isDiving then self.DiveWorldSign * 3.4 else 0, if isDiving then 0.2 else 0.7, 0)
	local dist = (ballPos - keeperCenter).Magnitude

	local isPossessedByAttacker = self.BallController.Owner ~= nil
	if dist <= reach and ballPos.Z > Config.Goal.AwayGoalZ and (ballVel.Magnitude > 8 or isPossessedByAttacker) then
		self.LastSaveTime = now
		local parrySide = if ballPos.X >= keeperCenter.X then 1 else -1
		local parryDir = Vector3.new(parrySide * 0.65, 0, 1.0).Unit
		local parrySpeed = if isPossessedByAttacker then 46 else math.clamp(ballVel.Magnitude * 0.52, 34, 64)

		self.BallController:dispossess(
			parryDir,
			parrySpeed,
			0.32,
			if isPossessedByAttacker then "GK SMOTHER SAVE!" elseif isDiving then "DIVING SAVE!" else "SAVE!",
			"Save"
		)
	end
end

return GoalkeeperController
