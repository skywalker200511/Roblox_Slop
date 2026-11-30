--!strict
-- Slower, beatable Goalkeeper AI:
-- - Walks/jogs across the full goal mouth to intercept and cleanly catch slow
--   rollers / weak shots (never awkwardly dives past a slow ball from midfield)
-- - Swept full-height feet-to-head body capsule collision prevents fast central
--   Power Shots (low, mid, or head-high) from tunneling or phasing through the keeper
-- - Keeps tighter patrol/dive limits (MaxPatrolX / MaxDiveX / MaxAutoDiveDistance)
--   and PowerShot fingertip scaling on wide dives so well-placed corners still score
-- - Steals cleanly from very close dribblers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CharacterBuilder = require(script.Parent.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local GoalkeeperController = {}
GoalkeeperController.__index = GoalkeeperController

-- Evaluates the closest distance from the ball's swept travel segment (p0 -> p1)
-- to a vertical capsule centered at (cx, cz) spanning [yMin, yMax].
-- Prevents high-speed Power Shots from tunneling through the keeper between frames.
local function sweptDistToVerticalCapsule(
	p0: Vector3,
	p1: Vector3,
	cx: number,
	cz: number,
	yMin: number,
	yMax: number
): (number, Vector3)
	local seg = p1 - p0
	local bestDist = math.huge
	local bestPoint = p1

	local function evalAt(t: number)
		local pt = p0 + seg * t
		local clampedY = math.clamp(pt.Y, yMin, yMax)
		local dx = pt.X - cx
		local dy = pt.Y - clampedY
		local dz = pt.Z - cz
		local d = math.sqrt(dx * dx + dy * dy + dz * dz)
		if d < bestDist then
			bestDist = d
			bestPoint = pt
		end
	end

	evalAt(0)
	evalAt(1)

	local flatLenSq = seg.X * seg.X + seg.Z * seg.Z
	if flatLenSq > 0.0001 then
		local tXZ = math.clamp(((cx - p0.X) * seg.X + (cz - p0.Z) * seg.Z) / flatLenSq, 0, 1)
		evalAt(tXZ)
	end

	if math.abs(seg.Z) > 0.0001 then
		local tZ = (cz - p0.Z) / seg.Z
		if tZ > 0 and tZ < 1 then
			evalAt(tZ)
		end
	end

	return bestDist, bestPoint
end

-- Evaluates the closest distance from the ball's swept segment (p0 -> p1) to a point.
local function sweptDistToPoint(p0: Vector3, p1: Vector3, target: Vector3): (number, Vector3)
	local seg = p1 - p0
	local lenSq = seg:Dot(seg)
	local t = if lenSq > 0.0001 then math.clamp((target - p0):Dot(seg) / lenSq, 0, 1) else 1
	local pt = p0 + seg * t
	return (pt - target).Magnitude, pt
end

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
	self.DiveHopHeight = 1.4
	self.DiveWorldSign = 0
	self.LastSaveTime = 0
	self.ShotDetectedAt = 0
	self.LastSeenKickTime = 0
	self.LastBallPos = ballController.Ball.Position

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
	self.LastSeenKickTime = 0
	self.Root.CFrame = CFrame.lookAt(self.HomePos, self.HomePos + Vector3.new(0, 0, 10))
	self.Model:SetAttribute("MoveSpeed", 0)
	if self.BallController.Ball then
		self.LastBallPos = self.BallController.Ball.Position
	end
	self:_setAnim("Idle", 0)
end

function GoalkeeperController:_startDive(targetX: number, targetZ: number, hopHeight: number, worldSign: number)
	local curPos = self.Root.Position
	local animDir = -worldSign
	local maxDiveX = Config.Goalkeeper.MaxDiveX or 11.0
	local clampedX = math.clamp(targetX, -maxDiveX, maxDiveX)

	self.State = if worldSign < 0 then "DiveLeft" else "DiveRight"
	self.StateStart = os.clock()
	self.DiveStartPos = curPos
	self.DiveTargetPos = Vector3.new(clampedX, self.HomePos.Y, targetZ)
	self.DiveHopHeight = math.clamp(hopHeight, 0.8, 2.8)
	self.DiveWorldSign = worldSign
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim(if worldSign < 0 then "GKDiveLeft" else "GKDiveRight", animDir)
	self:_emitDust(7)
end

function GoalkeeperController:_startJump(targetX: number, targetZ: number, jumpHeight: number)
	local curPos = self.Root.Position
	local maxDiveX = Config.Goalkeeper.MaxDiveX or 11.0
	local clampedX = math.clamp(targetX, -maxDiveX, maxDiveX)
	local leanDir = if clampedX < curPos.X - 0.3 then 1 elseif clampedX > curPos.X + 0.3 then -1 else 0

	self.State = "Jump"
	self.StateStart = os.clock()
	self.DiveStartPos = curPos
	self.DiveTargetPos = Vector3.new(clampedX, self.HomePos.Y, targetZ)
	self.DiveHopHeight = math.clamp(jumpHeight, 1.4, 4.0)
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
	local fullGoalClampX = (Config.Goal.Width / 2) - 1.5
	local holdPos = Vector3.new(
		math.clamp(curPos.X, -fullGoalClampX, fullGoalClampX),
		self.HomePos.Y,
		math.max(curPos.Z, self.HomePos.Z)
	)
	self.Root.CFrame = CFrame.lookAt(holdPos, holdPos + Vector3.new(0, 0, 20))
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim("GKCatch", 0)

	self.BallController:setGKPossession(true)
	self:_positionHeldBall()
	self.LastBallPos = self.BallController.Ball.Position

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
	self:_startDive(curPos.X + worldSign * Config.Goalkeeper.DiveDistance, self.HomePos.Z, 1.5, worldSign)
end

function GoalkeeperController:triggerLongBall()
	if self.State == "Clear" then
		return
	end

	self.State = "Clear"
	self.StateStart = os.clock()
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim("GKClear", 0)

	local curPos = Vector3.new(math.clamp(self.Root.Position.X, -14, 14), self.HomePos.Y, self.HomePos.Z)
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
		self.LastBallPos = self.BallController.Ball.Position
		if self.OnSaveEvent then
			self.OnSaveEvent("GK LONG BALL!", "Info")
		end
	end)
end

-- Predicts shot arrival using current velocity WITHOUT cheating on Magnus curve spin,
-- so whipped curve shots can genuinely fool the keeper.
function GoalkeeperController:_predictShotIntercept(ballPos: Vector3, ballVel: Vector3, keeperZ: number, horizonOverride: number?): (Vector3?, number)
	if ballVel.Z >= -1.2 or ballPos.Z <= keeperZ or ballPos.Z > (keeperZ + 175) then
		return nil, 999
	end

	local horizon = horizonOverride or 1.25
	local segs = 14
	local points = ShotPhysics.sampleTrajectory(ballPos, ballVel, Vector3.zero, horizon, segs)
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
	local prevBallPos = self.LastBallPos or ballPos
	if (ballPos - prevBallPos).Magnitude > 22 then
		prevBallPos = ballPos
	end
	local ballVel = ball.AssemblyLinearVelocity
	local ballSpeed = ballVel.Magnitude

	local kickTime = self.BallController.LastKickTime or 0
	if kickTime ~= self.LastSeenKickTime then
		self.LastSeenKickTime = kickTime
		self.ShotDetectedAt = now
	end

	if self.State == "HoldBall" then
		self:_positionHeldBall()
		self.LastBallPos = ball.Position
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
		local dur = cfg.JumpDuration or 0.62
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
		self.LastBallPos = ball.Position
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
			local lookTarget = Vector3.new(math.clamp(ballPos.X, -28, 28), nextPos.Y, math.max(ballPos.Z, nextPos.Z + 8))
			root.CFrame = CFrame.lookAt(nextPos, lookTarget)
			self.Model:SetAttribute("MoveSpeed", cfg.ReturnSpeed)
		end
	else
		local curPos = root.Position
		local halfGoal = Config.Goal.Width / 2
		local maxPatrolX = cfg.MaxPatrolX or 8.5
		local maxAdvanceZ = cfg.MaxAdvanceZ or -179.5
		local slowGatherMaxZ = cfg.SlowGatherMaxZ or -168.0
		local slowGatherCap = cfg.SlowGatherMaxSpeed or 42
		local goalZ = Config.Goal.AwayGoalZ
		local distBallToGoalZ = math.max(ballPos.Z - goalZ, 6.0)
		local boxProgress = math.clamp((ballPos.Z - (goalZ + 58)) / -42, 0, 1)
		local desiredZ = self.HomePos.Z + (maxAdvanceZ - self.HomePos.Z) * boxProgress

		local angleX = ballPos.X * ((desiredZ - goalZ) / distBallToGoalZ)
		local closeWeight = math.clamp(1 - (distBallToGoalZ - 14) / 48, 0.25, 0.85)
		local desiredX = math.clamp(angleX * (1 - closeWeight) + ballPos.X * closeWeight, -maxPatrolX, maxPatrolX)
		local moveSpeed = cfg.ShuffleSpeed or 7.5

		local isLooseBall = (self.BallController.Owner == nil) and (not self.BallController.GKHasBall) and (not self.BallController.OpponentHasBall)
		local isSlowBall = isLooseBall and (ballSpeed <= slowGatherCap) and (ballPos.Z > goalZ)
		local handledSlowGather = false

		-- 1. Slow rollers / weak shots / dying loose balls near the box:
		-- Walk/jog directly to intercept & catch across the full goal width (never dive past them)
		if isSlowBall then
			local slowRollingTowardGoal = (ballVel.Z < -1.2) and (ballPos.Z < (goalZ + 140))
			local slowLooseInBox = (ballPos.Z < (goalZ + 28)) and (math.abs(ballPos.X) <= (halfGoal + 5.0)) and (ballSpeed <= 22)

			if slowRollingTowardGoal then
				local hitPos = self:_predictShotIntercept(ballPos, ballVel, self.HomePos.Z, 4.5)
				local targetLineX = if hitPos then hitPos.X else ballPos.X
				if math.abs(targetLineX) <= (halfGoal + 3.0) then
					local fullGoalX = halfGoal - 0.8
					desiredX = math.clamp(targetLineX, -fullGoalX, fullGoalX)
					if ballPos.Z <= (slowGatherMaxZ + 12) then
						desiredX = math.clamp(ballPos.X, -fullGoalX, fullGoalX)
						desiredZ = math.clamp(ballPos.Z - 0.5, self.HomePos.Z, slowGatherMaxZ)
					else
						desiredZ = self.HomePos.Z
					end
					moveSpeed = cfg.SlowGatherSpeed or 13.5
					handledSlowGather = true
				end
			elseif slowLooseInBox then
				local fullGoalX = halfGoal + 3.0
				desiredX = math.clamp(ballPos.X, -fullGoalX, fullGoalX)
				desiredZ = math.clamp(ballPos.Z, self.HomePos.Z, slowGatherMaxZ)
				moveSpeed = cfg.SlowGatherSpeed or 13.5
				handledSlowGather = true
			end
		end

		-- 2. Medium / Fast incoming shots:
		-- - Central high shots straight over the keeper trigger a faster vertical reflex hop
		-- - Angled/wide shots keep slower reaction delay & capped dive reach so corners still score
		local isFastShotIncoming = (not handledSlowGather)
			and isLooseBall
			and (ballVel.Z < -10)
			and (ballPos.Z > curPos.Z)

		if isFastShotIncoming then
			if self.ShotDetectedAt == 0 then
				self.ShotDetectedAt = now
			end

			local ballDistFromKeeperZ = ballPos.Z - curPos.Z
			local hitPos, hitTime = self:_predictShotIntercept(ballPos, ballVel, curPos.Z, 1.20)
			if hitPos then
				local onTargetX = math.abs(hitPos.X) <= (halfGoal + 2.2)
				local onTargetY = hitPos.Y <= (Config.Goal.Height + 1.5) and hitPos.Y >= 0

				if onTargetX and onTargetY then
					desiredX = math.clamp(hitPos.X, -maxPatrolX, maxPatrolX)

					local lateralGap = hitPos.X - curPos.X
					local absGap = math.abs(lateralGap)
					local timeSinceDetect = now - self.ShotDetectedAt

					local jumpDistZ = cfg.JumpTriggerDistZ or 38
					local diveDistZ = cfg.DiveTriggerDistZ or 42
					local jumpWindow = cfg.AutoJumpWindow or 0.48
					local diveWindow = cfg.AutoDiveWindow or 0.48

					local centerJumpReady = timeSinceDetect >= (cfg.CenterJumpReactionDelay or 0.18)
					local diveBaseDelay = cfg.ReactionDelay or 0.36
					local diveExtraDelay = if ballSpeed >= (cfg.PowerShotSpeedThreshold or 82)
						then (cfg.FastShotExtraDelay or 0.08)
						else 0
					local diveReactionReady = timeSinceDetect >= (diveBaseDelay + diveExtraDelay)

					if centerJumpReady and ballDistFromKeeperZ <= jumpDistZ and hitTime <= jumpWindow and absGap <= 3.0 and hitPos.Y >= 6.2 then
						local jumpH = math.clamp((hitPos.Y - 5.0) * 0.78, 1.4, 4.0)
						self:_startJump(curPos.X + lateralGap * 0.60, curPos.Z, jumpH)
						self.ShotDetectedAt = 0
						self.LastBallPos = ballPos
						return
					elseif diveReactionReady and ballDistFromKeeperZ <= diveDistZ and hitTime <= diveWindow and absGap > 2.8 then
						local diveSign = if lateralGap < 0 then -1 else 1
						local maxAutoDive = cfg.MaxAutoDiveDistance or 5.5
						local diveX = curPos.X + diveSign * math.min(absGap * 0.80, maxAutoDive)
						local hopH = math.clamp((hitPos.Y - 4.4) * 0.42, 0.8, 2.8)
						self:_startDive(diveX, curPos.Z, hopH, diveSign)
						self.ShotDetectedAt = 0
						self.LastBallPos = ballPos
						return
					end
				end
			end
		elseif not handledSlowGather then
			self.ShotDetectedAt = 0

			-- Dive out only when an attacker dribbles very close inside the 6-yard area
			if self.BallController.Owner ~= nil and ballPos.Z < (goalZ + 14) and ballPos.Z > goalZ then
				local distToBall = (ballPos - curPos).Magnitude
				if distToBall <= 6.5 and distToBall >= (cfg.StealRadius or 3.6) then
					local diveSign = if ballPos.X < curPos.X then -1 else 1
					local maxAutoDive = cfg.MaxAutoDiveDistance or 5.5
					local diveX = curPos.X + diveSign * math.min(math.abs(ballPos.X - curPos.X), maxAutoDive)
					self:_startDive(diveX, math.min(ballPos.Z - 0.6, maxAdvanceZ + 1.8), 0.8, diveSign)
					self.LastBallPos = ballPos
					return
				end
			end
		end

		local targetPos = Vector3.new(desiredX, self.HomePos.Y, desiredZ)
		local diff = targetPos - curPos
		local dist = diff.Magnitude
		local nextPos = curPos
		local movedSpeed = 0
		if dist > 0.16 then
			local stepDist = math.min(dist, moveSpeed * dt)
			nextPos = curPos + diff.Unit * stepDist
			movedSpeed = stepDist / math.max(dt, 0.001)
		end

		local lookTarget = Vector3.new(math.clamp(ballPos.X, -36, 36), nextPos.Y, math.max(ballPos.Z, nextPos.Z + 8))
		root.CFrame = CFrame.lookAt(nextPos, lookTarget)
		self.Model:SetAttribute("MoveSpeed", movedSpeed)
	end

	-- Swept Save / Catch / Dribbler-Steal detection
	if (now - self.LastSaveTime) < 0.45 then
		self.LastBallPos = ballPos
		return
	end

	local isDiving = (self.State == "DiveLeft" or self.State == "DiveRight" or self.State == "Land")
	local isJumping = (self.State == "Jump")
	local isPossessedByAttacker = self.BallController.Owner ~= nil
	local catchCap = cfg.CatchMaxSpeed or 46
	local rootPos = root.Position

	local didBlock = false
	local hitPoint = ballPos

	if isPossessedByAttacker then
		local stealReach = if isDiving then (cfg.DiveStealRadius or 4.5) else (cfg.StealRadius or 3.6)
		local keeperCenter = rootPos + Vector3.new(if isDiving then self.DiveWorldSign * 1.4 else 0, 0.3, 0)
		if (ballPos - keeperCenter).Magnitude <= stealReach and ballPos.Z > Config.Goal.AwayGoalZ then
			self:_catchBall("GK STEAL!")
			return
		end
	else
		local isPowerSpeed = ballSpeed >= (cfg.PowerShotSpeedThreshold or 82)

		if isDiving then
			-- 1. Core torso check (unshrunk, so shots straight into the diving keeper's body don't phase through)
			local coreDist, corePt = sweptDistToPoint(prevBallPos, ballPos, rootPos + Vector3.new(0, -0.2, 0))
			if coreDist <= 2.6 and corePt.Z > Config.Goal.AwayGoalZ and corePt.Z >= (rootPos.Z - 1.8) then
				didBlock = true
				hitPoint = corePt
			else
				-- 2. Outstretched glove check (scaled by PowerShotReachScale so fast corner shots can still slip past fingertips)
				local diveReach = cfg.DiveSaveReachRadius
				if isPowerSpeed then
					diveReach *= (cfg.PowerShotReachScale or 0.78)
				end
				local gloveCenter = rootPos + Vector3.new(self.DiveWorldSign * 1.4, -0.2, 0)
				local diveDist, divePt = sweptDistToPoint(prevBallPos, ballPos, gloveCenter)
				if diveDist <= diveReach and divePt.Z > Config.Goal.AwayGoalZ and divePt.Z >= (rootPos.Z - 1.8) then
					didBlock = true
					hitPoint = divePt
				end
			end
		elseif isJumping then
			-- Full vertical capsule from feet up to outstretched overhead hands (unshrunk on central shots)
			local jumpDist, jumpPt = sweptDistToVerticalCapsule(
				prevBallPos,
				ballPos,
				rootPos.X,
				rootPos.Z,
				math.max(0.5, rootPos.Y - 2.6),
				rootPos.Y + 4.3
			)
			local jumpReach = cfg.JumpSaveReachRadius or 3.9
			if isPowerSpeed and math.abs(jumpPt.X - rootPos.X) > 2.8 then
				jumpReach *= (cfg.PowerShotReachScale or 0.78)
			end
			if jumpDist <= jumpReach and jumpPt.Z > Config.Goal.AwayGoalZ and jumpPt.Z >= (rootPos.Z - 1.8) then
				didBlock = true
				hitPoint = jumpPt
			end
		else
			-- Standing / shuffling full-height feet-to-head body capsule:
			-- NEVER shrunk by PowerShotReachScale, so central Power Shots (low, mid, or head-high) always get blocked!
			local bodyRadius = if ballSpeed <= (cfg.SlowGatherMaxSpeed or 42)
				then (cfg.SlowGatherReachRadius or 4.2)
				else (cfg.BodyBlockRadius or 3.2)
			local bodyDist, bodyPt = sweptDistToVerticalCapsule(
				prevBallPos,
				ballPos,
				rootPos.X,
				rootPos.Z,
				0.55,
				rootPos.Y + 3.25
			)
			if bodyDist <= bodyRadius and bodyPt.Z > Config.Goal.AwayGoalZ and bodyPt.Z >= (rootPos.Z - 1.8) then
				didBlock = true
				hitPoint = bodyPt
			end
		end
	end

	if didBlock then
		if ballSpeed <= catchCap then
			self:_catchBall("GK CATCH!")
			return
		end

		self.LastSaveTime = now
		-- Snap ball cleanly to the front of the keeper so swept high-speed saves never cross the goal line
		local reboundPos = Vector3.new(
			hitPoint.X,
			math.max(hitPoint.Y, Config.Ball.Radius + 0.12),
			math.max(hitPoint.Z, rootPos.Z + 1.1)
		)
		ball.CFrame = CFrame.new(reboundPos) * ball.CFrame.Rotation

		local parrySide = if hitPoint.X >= rootPos.X then 1 else -1
		local parryDir = Vector3.new(parrySide * 0.62, 0, 1.0).Unit
		local parrySpeed = math.clamp(ballSpeed * 0.50, 28, 54)

		self.BallController:dispossess(
			parryDir,
			parrySpeed,
			0.30,
			if isDiving then "DIVING SAVE!" elseif isJumping then "TIPPED SAVE!" else "SAVE!",
			"Save"
		)
		self.LastBallPos = ball.Position
		return
	end

	self.LastBallPos = ballPos
end

return GoalkeeperController
