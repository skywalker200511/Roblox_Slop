--!strict
-- Reactive yet beatable Goalkeeper AI + manual test controls (1 / 2 / 3):
-- - Shuffles across the goal line to cover near/center angles (still leaves
--   true corners, power shots, and whipped curves beatable)
-- - Automatically jumps for high central shots and dives left/right for shots
--   2+ feet off-center after a human reaction hesitation
-- - Catches slow shots/rollers cleanly and steals the ball from dribblers who
--   run very close to the keeper, holds briefly, then punts upfield.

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

	self.State = "Idle" -- Idle | DiveLeft | DiveRight | Jump | Land | StandUp | HoldBall | Clear | Return
	self.StateStart = os.clock()
	self.DiveStartPos = homePos
	self.DiveTargetPos = homePos
	self.DiveHopHeight = 1.6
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
	self.BallController:setGKPossession(false)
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
	local halfGoal = (Config.Goal.Width / 2) - 2.2
	local clampedX = math.clamp(targetX, -halfGoal, halfGoal)

	self.State = if worldSign < 0 then "DiveLeft" else "DiveRight"
	self.StateStart = os.clock()
	self.DiveStartPos = curPos
	self.DiveTargetPos = Vector3.new(clampedX, self.HomePos.Y, targetZ)
	self.DiveHopHeight = math.clamp(hopHeight, 1.0, 4.4)
	self.DiveWorldSign = worldSign
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim(if worldSign < 0 then "GKDiveLeft" else "GKDiveRight", animDir)
	self:_emitDust(7)
end

function GoalkeeperController:_startJump(targetX: number, targetZ: number, jumpHeight: number)
	local curPos = self.Root.Position
	local halfGoal = (Config.Goal.Width / 2) - 2.2
	local clampedX = math.clamp(targetX, -halfGoal, halfGoal)
	local leanDir = if clampedX < curPos.X - 0.3 then 1 elseif clampedX > curPos.X + 0.3 then -1 else 0

	self.State = "Jump"
	self.StateStart = os.clock()
	self.DiveStartPos = curPos
	self.DiveTargetPos = Vector3.new(clampedX, self.HomePos.Y, targetZ)
	self.DiveHopHeight = math.clamp(jumpHeight, 2.0, 5.8)
	self.DiveWorldSign = -leanDir
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim("GKJump", leanDir)
	self:_emitDust(6)
end

function GoalkeeperController:_catchBall(feedbackText: string)
	local now = os.clock()
	self.LastSaveTime = now
	self.ShotDetectedAt = 0
	self.State = "HoldBall"
	self.StateStart = now

	local curPos = self.Root.Position
	local halfGoal = (Config.Goal.Width / 2) - 3.0
	local holdPos = Vector3.new(
		math.clamp(curPos.X, -halfGoal, halfGoal),
		self.HomePos.Y,
		math.max(curPos.Z, self.HomePos.Z)
	)
	self.Root.CFrame = CFrame.lookAt(holdPos, holdPos + Vector3.new(0, 0, 20))
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim("GKCatch", 0)

	self.BallController:setGKPossession(true)
	self:_positionHeldBall()

	if self.OnSaveEvent then
		self.OnSaveEvent(feedbackText, "Save")
	end
end

function GoalkeeperController:_positionHeldBall()
	local ball = self.BallController.Ball
	if not ball or not ball.Parent then
		return
	end
	local holdPoint = self.Root.Position + Vector3.new(0, 0.35, 1.55)
	ball.CFrame = CFrame.new(holdPoint)
	ball.AssemblyLinearVelocity = Vector3.zero
	ball.AssemblyAngularVelocity = Vector3.zero
end

function GoalkeeperController:triggerDive(direction: string)
	if self.State == "DiveLeft" or self.State == "DiveRight" or self.State == "Jump" or self.State == "Clear" or self.State == "HoldBall" then
		return
	end

	local worldSign = if direction == "Left" then -1 else 1
	local curPos = self.Root.Position
	self:_startDive(curPos.X + worldSign * Config.Goalkeeper.DiveDistance, self.HomePos.Z, 1.8, worldSign)
end

function GoalkeeperController:triggerLongBall()
	if self.State == "Clear" then
		return
	end

	self.State = "Clear"
	self.StateStart = os.clock()
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim("GKClear", 0)

	local curPos = Vector3.new(math.clamp(self.Root.Position.X, -10, 10), self.HomePos.Y, self.HomePos.Z)
	self.Root.CFrame = CFrame.lookAt(curPos, curPos + Vector3.new(0, 0, 20))

	if self.BallController.GKHasBall then
		self:_positionHeldBall()
	end

	task.delay(0.16, function()
		if not self.Model or not self.Model.Parent then
			return
		end
		local launchOrigin = curPos + Vector3.new(0, -1.2, 3.6)
		local spreadX = (math.random() - 0.5) * 0.24
		local clearDir = Vector3.new(spreadX, 0, 1).Unit
		self.BallController:launchFromGoalkeeper(launchOrigin, clearDir)
		if self.OnSaveEvent then
			self.OnSaveEvent("GK LONG BALL!", "Info")
		end
	end)
end

function GoalkeeperController:_predictShotIntercept(ballPos: Vector3, ballVel: Vector3, keeperZ: number): (Vector3?, number)
	if ballVel.Z >= -10 or ballPos.Z <= keeperZ or ballPos.Z > (keeperZ + 150) then
		return nil, 999
	end

	local horizon = 1.35
	local segs = 14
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
	local cfg = Config.Goalkeeper
	local ball = self.BallController.Ball
	if not ball or not ball.Parent then
		return
	end
	local ballPos = ball.Position
	local ballVel = ball.AssemblyLinearVelocity

	if self.State == "HoldBall" then
		self:_positionHeldBall()
		if elapsed >= (cfg.HoldDuration or 1.45) then
			self:triggerLongBall()
		end
		return
	elseif self.State == "DiveLeft" or self.State == "DiveRight" then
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
			self:_emitDust(10)
		end
	elseif self.State == "Jump" then
		local dur = cfg.JumpDuration or 0.48
		local t = math.clamp(elapsed / dur, 0, 1)
		local eased = 1 - (1 - t) * (1 - t)
		local pos = self.DiveStartPos:Lerp(self.DiveTargetPos, eased)
		local hopY = math.sin(t * math.pi) * self.DiveHopHeight
		root.CFrame = CFrame.lookAt(Vector3.new(pos.X, pos.Y + hopY, pos.Z), Vector3.new(pos.X, pos.Y + hopY, pos.Z + 10))

		if t >= 1 then
			self.State = "Return"
			self.StateStart = now
			self:_setAnim("Idle", 0)
			self:_emitDust(6)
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
		if self.BallController.GKHasBall then
			self:_positionHeldBall()
		end
		if elapsed >= 0.52 then
			self.State = "Return"
			self.StateStart = now
			self:_setAnim("Idle", 0)
		end
		return
	elseif self.State == "Return" then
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
	else
		-- Idle: cover goal angle & react with jumps/dives to incoming shots or close dribblers
		local curPos = root.Position
		local halfGoal = (Config.Goal.Width / 2) - 2.4
		local maxAdvanceZ = cfg.MaxAdvanceZ or -179.0
		local boxProgress = math.clamp((ballPos.Z - (Config.Goal.AwayGoalZ + 62)) / -44, 0, 1)
		local desiredZ = self.HomePos.Z + (maxAdvanceZ - self.HomePos.Z) * boxProgress
		local desiredX = math.clamp(ballPos.X * 0.42, -11.5, 11.5)

		local isShotIncoming = (self.BallController.Owner == nil)
			and (not self.BallController.GKHasBall)
			and (ballVel.Z < -10)
			and (ballPos.Z > curPos.Z)

		if isShotIncoming then
			if self.ShotDetectedAt == 0 then
				self.ShotDetectedAt = now
			end

			local hitPos, hitTime = self:_predictShotIntercept(ballPos, ballVel, curPos.Z)
			if hitPos then
				local onTargetX = math.abs(hitPos.X) <= (Config.Goal.Width / 2 + 2.5)
				local onTargetY = hitPos.Y <= (Config.Goal.Height + 2.0) and hitPos.Y >= 0

				if onTargetX and onTargetY then
					desiredX = math.clamp(hitPos.X, -halfGoal, halfGoal)
					local lateralGap = hitPos.X - curPos.X
					local absGap = math.abs(lateralGap)
					local reactionReady = (now - self.ShotDetectedAt) >= (cfg.ReactionDelay or 0.20)

					if reactionReady and hitTime <= (cfg.AutoDiveWindow or 0.85) then
						if absGap <= 3.0 and hitPos.Y >= 5.2 then
							-- High central shot: leap straight up to tip or catch it
							local jumpH = math.clamp(hitPos.Y - 4.2, 2.0, 5.8)
							self:_startJump(hitPos.X, curPos.Z, jumpH)
							self.ShotDetectedAt = 0
							return
						elseif absGap > 2.0 then
							-- Angled shot: dive toward it with capped auto-dive reach (corners remain beatable!)
							local diveSign = if lateralGap < 0 then -1 else 1
							local maxAutoDive = cfg.MaxAutoDiveDistance or 10.5
							local diveX = curPos.X + diveSign * math.min(absGap, maxAutoDive)
							local hopH = math.clamp((hitPos.Y - 4.0) * 0.55, 1.1, 4.4)
							self:_startDive(diveX, curPos.Z, hopH, diveSign)
							self.ShotDetectedAt = 0
							return
						end
					end
				end
			end
		else
			self.ShotDetectedAt = 0

			-- If an attacker dribbles right into the 6-yard area near the keeper, dive out to smother/steal
			if self.BallController.Owner ~= nil and ballPos.Z < (Config.Goal.AwayGoalZ + 18) and ballPos.Z > Config.Goal.AwayGoalZ then
				local distToBall = (ballPos - curPos).Magnitude
				if distToBall <= 9.0 and distToBall >= (cfg.StealRadius or 4.8) then
					local diveSign = if ballPos.X < curPos.X then -1 else 1
					self:_startDive(ballPos.X, math.min(ballPos.Z - 0.8, maxAdvanceZ + 2.5), 1.0, diveSign)
					return
				end
			end
		end

		local targetPos = Vector3.new(desiredX, self.HomePos.Y, desiredZ)
		local diff = targetPos - curPos
		local dist = diff.Magnitude
		local shuffleSpeed = cfg.ShuffleSpeed or 11.5
		if dist > 0.18 then
			local stepDist = math.min(dist, shuffleSpeed * dt)
			local nextPos = curPos + diff.Unit * stepDist
			root.CFrame = CFrame.lookAt(nextPos, nextPos + Vector3.new(0, 0, 10))
			self.Model:SetAttribute("MoveSpeed", stepDist / math.max(dt, 0.001))
		else
			self.Model:SetAttribute("MoveSpeed", 0)
		end
	end

	-- Save / Catch / Dribbler-Steal detection
	if (now - self.LastSaveTime) < 0.45 then
		return
	end

	local isDiving = (self.State == "DiveLeft" or self.State == "DiveRight" or self.State == "Land")
	local isJumping = (self.State == "Jump")
	local isPossessedByAttacker = self.BallController.Owner ~= nil

	local reach = if isPossessedByAttacker
		then (if isDiving then (cfg.DiveStealRadius or 6.0) else (cfg.StealRadius or 4.8))
		elseif isDiving then cfg.DiveSaveReachRadius
		elseif isJumping then (cfg.JumpSaveReachRadius or 6.2)
		else cfg.SaveReachRadius

	local keeperCenter = root.Position
		+ Vector3.new(
			if isDiving then self.DiveWorldSign * 2.4 else 0,
			if isJumping then 1.4 elseif isDiving then -0.2 else 0.5,
			0
		)
	local dist = (ballPos - keeperCenter).Magnitude

	if dist <= reach and ballPos.Z > Config.Goal.AwayGoalZ then
		-- 1. Steal cleanly from a dribbler who gets very close to the keeper
		if isPossessedByAttacker then
			self:_catchBall("GK STEAL!")
			return
		end

		-- 2. Slow shot or loose ball: catch & hold before punting upfield
		local ballSpeed = ballVel.Magnitude
		local catchCap = cfg.CatchMaxSpeed or 58
		if ballSpeed <= catchCap then
			self:_catchBall("GK CATCH!")
			return
		end

		-- 3. Fast shot: parry / punch away from goal
		self.LastSaveTime = now
		local parrySide = if ballPos.X >= keeperCenter.X then 1 else -1
		local parryDir = Vector3.new(parrySide * 0.62, 0, 1.0).Unit
		local parrySpeed = math.clamp(ballSpeed * 0.52, 30, 56)

		self.BallController:dispossess(
			parryDir,
			parrySpeed,
			0.30,
			if isDiving then "DIVING SAVE!" elseif isJumping then "TIPPED SAVE!" else "SAVE!",
			"Save"
		)
	end
end

return GoalkeeperController
