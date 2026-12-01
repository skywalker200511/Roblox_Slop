--!strict
-- Dual-Goal Goalkeeper AI Controller (supports both North -Z and South +Z goals):
-- - Covers the goal first: steps out along the goal-center-to-ball shooting line
--   up to a capped central rush limit (MaxRushFromGoal / MaxRushX) while pulling
--   back to seal the near post if the attacker drifts wide—never chased out into
--   the corner leaving an empty net
-- - Enters a wide "make yourself big" GKSpread stance (arms stretched wide,
--   low wide base, expanded close-range SpreadBlockRadius) whenever facing an
--   attacker or danger ball inside the box
-- - Smother-dives only when an attacker enters the immediate goal-mouth danger
--   corridor, while keeping swept feet-to-head body capsule saves & corner dives
-- - On catch/steal, launches the ball ballistically to the farthest teammate on
--   its defending team, strictly capped at the halfway line (Z = 0).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CharacterBuilder = require(script.Parent.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local GoalkeeperController = {}
GoalkeeperController.__index = GoalkeeperController

local function sweptDistToVerticalCapsule(
	p0: Vector3,
	p1: Vector3,
	cx: number,
	cz: number,
	yMin: number,
	yMax: number
): (number, Vector3)
	local bestDist = math.huge
	local bestPoint = p0
	local steps = 6
	for s = 0, steps do
		local t = s / steps
		local pt = p0:Lerp(p1, t)
		local clampedY = math.clamp(pt.Y, yMin, yMax)
		local dx = pt.X - cx
		local dy = pt.Y - clampedY
		local dz = pt.Z - cz
		local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
		if dist < bestDist then
			bestDist = dist
			bestPoint = pt
		end
	end
	return bestDist, bestPoint
end

local function sweptDistToPoint(p0: Vector3, p1: Vector3, target: Vector3): (number, Vector3)
	local seg = p1 - p0
	local lenSq = seg:Dot(seg)
	local t = if lenSq > 1e-6 then math.clamp((target - p0):Dot(seg) / lenSq, 0, 1) else 0
	local pt = p0 + seg * t
	return (pt - target).Magnitude, pt
end

function GoalkeeperController.new(
	ballController: any,
	onSaveEvent: (string, string?) -> (),
	endSign: number?,
	modelName: string?,
	defendingTeam: string?
)
	local self = setmetatable({}, GoalkeeperController)

	local sign = if endSign == 1 then 1 else -1
	local name = modelName or (if sign < 0 then "GoalkeeperNorth" else "GoalkeeperSouth")
	local team = defendingTeam or (if sign < 0 then "Blue" else "Red")

	local existing = Workspace:FindFirstChild(name)
	if existing then
		existing:Destroy()
	end
	local legacy = Workspace:FindFirstChild("Goalkeeper")
	if legacy then
		legacy:Destroy()
	end

	local cfg = Config.Goalkeeper
	local goalZ = if sign < 0 then Config.Goal.AwayGoalZ else Config.Goal.HomeGoalZ
	local inwardZ = -sign
	local homeOffset = cfg.HomeOffsetFromGoal or 7.0
	local homePos = Vector3.new(0, 3.65, goalZ + inwardZ * homeOffset)
	local homeCF = CFrame.lookAt(homePos, homePos + Vector3.new(0, 0, inwardZ * 10))

	local rig = CharacterBuilder.createRig(name, true, homeCF)
	rig.Parent = Workspace

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true

	self.Model = rig
	self.Root = root
	self.EndSign = sign
	self.GoalZ = goalZ
	self.InwardZ = inwardZ
	self.HomePos = homePos
	self.MaxAdvanceZ = goalZ + inwardZ * (cfg.MaxAdvanceFromGoal or 10.5)
	self.SlowGatherMaxZ = goalZ + inwardZ * (cfg.SlowGatherFromGoal or 22.0)
	self.DefendingTeam = team
	self.BallController = ballController
	self.OnSaveEvent = onSaveEvent

	self.State = "Idle"
	self.StateStart = os.clock()
	self.DiveStartPos = homePos
	self.DiveTargetPos = homePos
	self.DiveHopHeight = 1.5
	self.DiveWorldSign = 0
	self.LastSaveTime = 0
	self.ShotDetectedAt = 0
	self.LastSeenKickTime = 0
	self.LastBallPos = ballController.Ball.Position
	self.LastActivePlayers = {} :: { Player }

	self:setDefendingTeam(team)
	self.Model:SetAttribute("GKSpread", false)
	self:_setAnim("Idle", 0)
	return self
end

function GoalkeeperController:setDefendingTeam(teamSide: string)
	self.DefendingTeam = teamSide
	self.Model:SetAttribute("TeamSide", teamSide)

	local lCfg = Config.Lobby
	local accentCol = if teamSide == "Red" then lCfg.RedColor else lCfg.BlueColor
	local jerseyCol = if teamSide == "Red"
		then Color3.fromRGB(228, 178, 68)
		else Color3.fromRGB(192, 214, 72)

	for _, desc in self.Model:GetDescendants() do
		if desc:IsA("BasePart") then
			if desc.Name == "JerseyCollar" or desc.Name == "JerseyStripeFront" then
				desc.Color = accentCol
			elseif
				desc.Name == "JerseyChestUpper"
				or desc.Name == "JerseyShoulderL"
				or desc.Name == "JerseyShoulderR"
				or desc.Name == "JerseyTorsoMid"
				or desc.Name == "JerseyWaistHem"
				or desc.Name == "SleeveL"
				or desc.Name == "SleeveR"
				or desc.Name == "LongSleeveL"
				or desc.Name == "LongSleeveR"
			then
				desc.Color = jerseyCol
			end
		end
	end
end

function GoalkeeperController:_emitDust(count: number)
	local att = self.Root:FindFirstChild("FootVFXAttachment")
	if att then
		local emitter = att:FindFirstChild("DustPuff") :: ParticleEmitter?
		if emitter then
			emitter:Emit(count)
		end
	end
end

function GoalkeeperController:_setAnim(animState: string, animDir: number)
	self.Model:SetAttribute("AnimState", animState)
	self.Model:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
	self.Model:SetAttribute("AnimDir", animDir)
end

function GoalkeeperController:reset()
	self.BallController:setGKPossession(false, self.Model)
	self.State = "Idle"
	self.StateStart = os.clock()
	self.DiveWorldSign = 0
	self.ShotDetectedAt = 0
	self.LastSeenKickTime = 0
	self.Root.CFrame = CFrame.lookAt(self.HomePos, self.HomePos + Vector3.new(0, 0, self.InwardZ * 10))
	self.Model:SetAttribute("MoveSpeed", 0)
	self.Model:SetAttribute("IsSprinting", false)
	self.Model:SetAttribute("GKSpread", false)
	if self.BallController.Ball then
		self.LastBallPos = self.BallController.Ball.Position
	end
	self:_setAnim("Idle", 0)
end

function GoalkeeperController:_startDive(
	targetX: number,
	targetZ: number,
	hopHeight: number,
	worldSign: number,
	maxClampXOverride: number?
)
	local curPos = self.Root.Position
	local animDir = -worldSign * self.InwardZ
	local maxDiveX = maxClampXOverride or (Config.Goalkeeper.MaxDiveX or 14.5)
	local clampedX = math.clamp(targetX, -maxDiveX, maxDiveX)

	self.State = if worldSign < 0 then "DiveLeft" else "DiveRight"
	self.StateStart = os.clock()
	self.DiveStartPos = curPos
	self.DiveTargetPos = Vector3.new(clampedX, self.HomePos.Y, targetZ)
	self.DiveHopHeight = math.clamp(hopHeight, 0.8, 2.8)
	self.DiveWorldSign = worldSign
	self.Model:SetAttribute("MoveSpeed", 0)
	self.Model:SetAttribute("IsSprinting", false)
	self.Model:SetAttribute("GKSpread", false)
	self:_setAnim(if animDir > 0 then "GKDiveLeft" else "GKDiveRight", animDir)
	self:_emitDust(7)
end

function GoalkeeperController:_startJump(
	targetX: number,
	targetZ: number,
	jumpHeight: number,
	maxClampXOverride: number?
)
	local curPos = self.Root.Position
	local maxDiveX = maxClampXOverride or (Config.Goalkeeper.MaxDiveX or 14.5)
	local clampedX = math.clamp(targetX, -maxDiveX, maxDiveX)
	local leanDir = if clampedX < curPos.X - 0.3
		then self.InwardZ
		elseif clampedX > curPos.X + 0.3 then -self.InwardZ
		else 0

	self.State = "Jump"
	self.StateStart = os.clock()
	self.DiveStartPos = curPos
	self.DiveTargetPos = Vector3.new(clampedX, self.HomePos.Y, targetZ)
	self.DiveHopHeight = math.clamp(jumpHeight, 1.4, 4.0)
	self.DiveWorldSign = -leanDir * self.InwardZ
	self.Model:SetAttribute("MoveSpeed", 0)
	self.Model:SetAttribute("IsSprinting", false)
	self.Model:SetAttribute("GKSpread", false)
	self:_setAnim("GKJump", leanDir)
	self:_emitDust(6)
end

function GoalkeeperController:_clampInGoalZone(pos: Vector3): Vector3
	local cfg = Config.Goalkeeper
	local homeOffset = cfg.HomeOffsetFromGoal or 7.0
	local maxX = (cfg.MaxRushX or 16.0) + 1.5
	local maxDistZ = (cfg.MaxRushFromGoal or 24.0) + 2.0
	local curDistZ = (pos.Z - self.GoalZ) * self.InwardZ
	local clampedDistZ = math.clamp(curDistZ, homeOffset, maxDistZ)
	return Vector3.new(
		math.clamp(pos.X, -maxX, maxX),
		self.HomePos.Y,
		self.GoalZ + self.InwardZ * clampedDistZ
	)
end

function GoalkeeperController:_catchBall(feedbackText: string)
	local now = os.clock()
	self.LastSaveTime = now
	self.ShotDetectedAt = 0
	self.State = "HoldBall"
	self.StateStart = now

	local holdPos = self:_clampInGoalZone(self.Root.Position)
	self.Root.CFrame = CFrame.lookAt(holdPos, holdPos + Vector3.new(0, 0, self.InwardZ * 20))
	self.Model:SetAttribute("MoveSpeed", 0)
	self.Model:SetAttribute("IsSprinting", false)
	self.Model:SetAttribute("GKSpread", false)
	self:_setAnim("GKCatch", 0)

	self.BallController:setGKPossession(true, self.Model)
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
	local holdPoint = self.Root.Position + Vector3.new(0, 0.35, self.InwardZ * 1.55)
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

function GoalkeeperController:_computeTeammateLaunch(launchOrigin: Vector3): Vector3
	local cfg = Config.Goalkeeper
	local halfwayZ = cfg.HalfwayLineZ or 0
	local minDist = cfg.MinDistributionDist or 28
	local halfW = (Config.Pitch.Width * 0.5) - 16

	local playersToCheck = if #self.LastActivePlayers > 0 then self.LastActivePlayers else Players:GetPlayers()
	local bestTarget: Vector3? = nil
	local originFromGoal = (launchOrigin.Z - self.GoalZ) * self.InwardZ
	local bestUpfieldDist = math.max(14.0, originFromGoal + 8.0)

	for _, player in playersToCheck do
		if not player.Parent then
			continue
		end
		if (player:GetAttribute("TeamSide") :: string?) ~= self.DefendingTeam then
			continue
		end
		local char = player.Character
		local pRoot = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		if not pRoot or pRoot.Position.Y >= 60 then
			continue
		end

		local upfieldDist = (pRoot.Position.Z - self.GoalZ) * self.InwardZ
		if upfieldDist > bestUpfieldDist then
			bestUpfieldDist = upfieldDist
			bestTarget = pRoot.Position
		end
	end

	local targetX: number
	local targetZ: number
	local minForwardDist = math.max(minDist, originFromGoal + 18.0)

	if bestTarget then
		targetX = math.clamp(bestTarget.X, -halfW, halfW)
		if self.InwardZ > 0 then
			local minTargetZ = math.min(halfwayZ, self.GoalZ + minForwardDist)
			targetZ = math.clamp(bestTarget.Z, minTargetZ, halfwayZ)
		else
			local maxTargetZ = math.max(halfwayZ, self.GoalZ - minForwardDist)
			targetZ = math.clamp(bestTarget.Z, halfwayZ, maxTargetZ)
		end
	else
		targetX = (math.random() - 0.5) * 34
		targetZ = halfwayZ - self.InwardZ * 26
	end

	local targetPos = Vector3.new(targetX, Config.Ball.Radius + 0.12, targetZ)
	local deltaXZ = Vector3.new(targetPos.X - launchOrigin.X, 0, targetPos.Z - launchOrigin.Z)
	local flatDist = math.max(deltaXZ.Magnitude, 12)
	local flatDir = if deltaXZ.Magnitude > 0.01 then deltaXZ.Unit else Vector3.new(0, 0, self.InwardZ)

	local flightTime = math.clamp(flatDist / 64, 1.05, 2.55)
	local airDrag = Config.Ball.AirDrag or 0.044
	local effG = Workspace.Gravity * Config.Ball.GravityScale
	local horizSpeed = (flatDist / flightTime) * math.exp(0.5 * airDrag * flightTime)
	local vertSpeed = ((targetPos.Y - launchOrigin.Y) + 0.5 * effG * flightTime * flightTime) / flightTime
	vertSpeed = math.clamp(vertSpeed, 8.0, 23.0)

	return flatDir * horizSpeed + Vector3.new(0, vertSpeed, 0)
end

function GoalkeeperController:triggerLongBall()
	if self.State == "Clear" then
		return
	end

	self.State = "Clear"
	self.StateStart = os.clock()
	self.Model:SetAttribute("MoveSpeed", 0)
	self.Model:SetAttribute("IsSprinting", false)
	self.Model:SetAttribute("GKSpread", false)
	self:_setAnim("GKClear", 0)

	local curPos = self:_clampInGoalZone(self.Root.Position)
	local launchOrigin = curPos + Vector3.new(0, -1.1, self.InwardZ * 3.4)
	local clearVel = self:_computeTeammateLaunch(launchOrigin)
	local faceFlat = ShotPhysics.flatUnit(clearVel)
	self.Root.CFrame = CFrame.lookAt(curPos, curPos + faceFlat * 20)

	if self.BallController.GKHasBall and self.BallController.GKHolderModel == self.Model then
		self:_positionHeldBall()
	end

	task.delay(0.16, function()
		if not self.Model or not self.Model.Parent or self.BallController.Frozen then
			return
		end
		if self.State ~= "Clear" then
			return
		end
		local freshOrigin = self.Root.Position + Vector3.new(0, -1.1, self.InwardZ * 3.4)
		local freshVel = self:_computeTeammateLaunch(freshOrigin)
		self.BallController:launchFromGoalkeeperVelocity(freshOrigin, freshVel)
		self.LastBallPos = self.BallController.Ball.Position
		if self.OnSaveEvent then
			self.OnSaveEvent("GK LONG BALL!", "Info")
		end
	end)
end

function GoalkeeperController:_predictShotIntercept(ballPos: Vector3, ballVel: Vector3, keeperZ: number, horizonOverride: number?): (Vector3?, number)
	local velTowardGoal = -(ballVel.Z * self.InwardZ)
	local distFromKeeper = (ballPos.Z - keeperZ) * self.InwardZ
	if velTowardGoal <= 1.2 or distFromKeeper <= 0 or distFromKeeper > 175 then
		return nil, 999
	end

	local horizon = horizonOverride or 1.20
	local segs = 12
	local points = ShotPhysics.sampleTrajectory(ballPos, ballVel, Vector3.zero, horizon, segs)
	local dtSeg = horizon / segs

	for i = 1, segs do
		local p0 = points[i]
		local p1 = points[i + 1]
		local d0 = (p0.Z - keeperZ) * self.InwardZ
		local d1 = (p1.Z - keeperZ) * self.InwardZ
		if d0 > 0 and d1 <= 0 then
			local denom = math.max(d0 - d1, 0.001)
			local frac = math.clamp(d0 / denom, 0, 1)
			local hitPos = p0:Lerp(p1, frac)
			local hitTime = ((i - 1) + frac) * dtSeg
			return hitPos, hitTime
		end
	end

	return nil, 999
end

function GoalkeeperController:_isDefenderControllingLooseBall(ballPos: Vector3): boolean
	local playersToCheck = if #self.LastActivePlayers > 0 then self.LastActivePlayers else Players:GetPlayers()
	local closestDef = math.huge
	local closestAtk = math.huge

	for _, player in playersToCheck do
		if not player.Parent then
			continue
		end
		local char = player.Character
		local pRoot = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		if not pRoot or pRoot.Position.Y >= 60 then
			continue
		end
		local dist = Vector3.new(pRoot.Position.X - ballPos.X, 0, pRoot.Position.Z - ballPos.Z).Magnitude
		if (player:GetAttribute("TeamSide") :: string?) == self.DefendingTeam then
			if dist < closestDef then
				closestDef = dist
			end
		else
			if dist < closestAtk then
				closestAtk = dist
			end
		end
	end

	return closestDef <= 10.0 and (closestDef + 4.0) < closestAtk
end

function GoalkeeperController:step(dt: number, activePitchPlayers: { Player }?)
	if activePitchPlayers then
		self.LastActivePlayers = activePitchPlayers
	end

	if self.BallController.Frozen then
		return
	end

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

	local inwardZ = self.InwardZ
	local goalZ = self.GoalZ
	local isMyBallHold = self.BallController.GKHasBall and (self.BallController.GKHolderModel == self.Model)

	if self.State == "HoldBall" then
		if not isMyBallHold then
			self.State = "Return"
			self.StateStart = now
			self:_setAnim("Idle", 0)
			return
		end
		self:_positionHeldBall()
		self.LastBallPos = ball.Position
		if elapsed >= (cfg.HoldDuration or 1.35) then
			self:triggerLongBall()
		end
		return
	elseif self.State == "DiveLeft" or self.State == "DiveRight" then
		local dur = cfg.DiveDuration
		local t = math.clamp(elapsed / dur, 0, 1)
		local eased = 1 - (1 - t) * (1 - t)
		local pos = self.DiveStartPos:Lerp(self.DiveTargetPos, eased)
		local hopY = math.sin(t * math.pi) * self.DiveHopHeight
		root.CFrame = CFrame.lookAt(
			Vector3.new(pos.X, pos.Y + hopY, pos.Z),
			Vector3.new(pos.X, pos.Y + hopY, pos.Z + inwardZ * 10)
		)

		if t >= 1 then
			self.State = "Land"
			self.StateStart = now
			self:_setAnim("GKLand", -self.DiveWorldSign * inwardZ)
			self:_emitDust(10)
		end
	elseif self.State == "Jump" then
		local dur = cfg.JumpDuration or 0.62
		local t = math.clamp(elapsed / dur, 0, 1)
		local eased = 1 - (1 - t) * (1 - t)
		local pos = self.DiveStartPos:Lerp(self.DiveTargetPos, eased)
		local hopY = math.sin(t * math.pi) * self.DiveHopHeight
		root.CFrame = CFrame.lookAt(
			Vector3.new(pos.X, pos.Y + hopY, pos.Z),
			Vector3.new(pos.X, pos.Y + hopY, pos.Z + inwardZ * 10)
		)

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
		if isMyBallHold then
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
		self.Model:SetAttribute("GKSpread", false)
		if dist <= 0.4 then
			root.CFrame = CFrame.lookAt(self.HomePos, self.HomePos + Vector3.new(0, 0, inwardZ * 10))
			self.Model:SetAttribute("MoveSpeed", 0)
			self.Model:SetAttribute("IsSprinting", false)
			self.State = "Idle"
		else
			local stepDist = math.min(dist, cfg.ReturnSpeed * dt)
			local nextPos = curPos + toHome.Unit * stepDist
			local lookZ = if inwardZ > 0 then math.max(ballPos.Z, nextPos.Z + 8) else math.min(ballPos.Z, nextPos.Z - 8)
			local lookTarget = Vector3.new(math.clamp(ballPos.X, -28, 28), nextPos.Y, lookZ)
			root.CFrame = CFrame.lookAt(nextPos, lookTarget)
			self.Model:SetAttribute("MoveSpeed", cfg.ReturnSpeed)
			self.Model:SetAttribute("IsSprinting", dist > 14.0)
		end
	else
		local curPos = root.Position
		local halfGoal = Config.Goal.Width / 2
		local homeOffset = cfg.HomeOffsetFromGoal or 7.0
		local maxPatrolX = cfg.MaxPatrolX or 8.5
		local slowGatherCap = cfg.SlowGatherMaxSpeed or 42
		local rushTriggerDepth = cfg.BoxRushTriggerDepth or Config.Pitch.PenaltyBoxDepth
		local rushTriggerHalfW = cfg.BoxRushTriggerHalfW or (Config.Pitch.PenaltyBoxWidth * 0.5)
		local maxRushFromGoal = cfg.MaxRushFromGoal or 24.0
		local wideMaxAdvance = cfg.WideMaxAdvanceFromGoal or 11.5
		local maxRushX = cfg.MaxRushX or 16.0
		local rushSpeed = cfg.RushSpeed or 14.5

		local rawBallFromGoalZ = (ballPos.Z - goalZ) * inwardZ
		local distBallToGoalZ = math.max(rawBallFromGoalZ, 6.0)
		local keeperFromGoalNow = (curPos.Z - goalZ) * inwardZ

		-- Default patrol along the goal mouth cutting the shooting angle
		local boxProgress = math.clamp((58 - distBallToGoalZ) / 42, 0, 1)
		local desiredZ = self.HomePos.Z + (self.MaxAdvanceZ - self.HomePos.Z) * boxProgress
		local keeperFromGoal = math.abs(desiredZ - goalZ)
		local angleX = ballPos.X * (keeperFromGoal / distBallToGoalZ)
		local closeWeight = math.clamp(1 - (distBallToGoalZ - 14) / 48, 0.25, 0.85)
		local desiredX = math.clamp(angleX * (1 - closeWeight) + ballPos.X * closeWeight, -maxPatrolX, maxPatrolX)
		local moveSpeed = if keeperFromGoalNow > ((cfg.MaxAdvanceFromGoal or 10.5) + 2.5)
			then (cfg.BoxReturnSpeed or 13.0)
			else (cfg.ShuffleSpeed or 7.4)

		local isCoveringBox = false
		local isRushing = false

		local isLooseBall = (self.BallController.Owner == nil)
			and (not self.BallController.GKHasBall)
			and (not self.BallController.OpponentHasBall)
		local ballInFrontOfGoal = rawBallFromGoalZ > 0
		local ballInPenaltyBox = ballInFrontOfGoal
			and (rawBallFromGoalZ <= rushTriggerDepth)
			and (math.abs(ballPos.X) <= rushTriggerHalfW)
		local isSlowBall = isLooseBall and (ballSpeed <= slowGatherCap) and ballInFrontOfGoal
		local handledSpecial = false

		local velTowardGoal = -(ballVel.Z * inwardZ)

		-- 1. Opposing attacker inside the penalty box:
		--    Step out along the goal-center -> ball bisector up to MaxRushFromGoal (capped
		--    inside ±MaxRushX so the keeper NEVER gets dragged wide out of the goal!),
		--    pull back to seal the near post if the attacker goes wide, and hold a wide
		--    "make yourself big" spread stance covering the net.
		local owner = self.BallController.Owner
		local isOpposingAttacker = owner ~= nil and ((owner:GetAttribute("TeamSide") :: string?) ~= self.DefendingTeam)
		if isOpposingAttacker and ballInPenaltyBox then
			self.ShotDetectedAt = 0
			isCoveringBox = true
			handledSpecial = true

			local absBallX = math.abs(ballPos.X)
			local wideFactor = math.clamp((absBallX - 14.0) / 34.0, 0, 1)
			local effectiveMaxAdvance = maxRushFromGoal - (maxRushFromGoal - wideMaxAdvance) * wideFactor

			local targetDistZ = math.clamp(rawBallFromGoalZ - 1.5, homeOffset, effectiveMaxAdvance)
			local rayX = ballPos.X * (targetDistZ / math.max(rawBallFromGoalZ, 4.0))
			local nearPostX = math.clamp(ballPos.X, -maxRushX, maxRushX)
			desiredX = math.clamp(rayX * 0.72 + nearPostX * 0.28, -maxRushX, maxRushX)
			desiredZ = goalZ + inwardZ * targetDistZ

			local distToSpot = Vector3.new(desiredX - curPos.X, 0, desiredZ - curPos.Z).Magnitude
			if distToSpot > 2.2 then
				moveSpeed = rushSpeed
				isRushing = true
			else
				moveSpeed = cfg.ShuffleSpeed or 7.4
			end

			-- Only smother-dive when the attacker is right inside the central danger corridor
			-- (never bait the keeper into diving away from the goal mouth when attacker is wide)
			local inCentralDanger = (rawBallFromGoalZ <= (maxRushFromGoal + 3.0)) and (absBallX <= (halfGoal + 2.0))
			local flatDistToBall = Vector3.new(ballPos.X - curPos.X, 0, ballPos.Z - curPos.Z).Magnitude
			local rushDiveDist = cfg.RushDiveDist or 7.2
			local stealRadius = cfg.StealRadius or 4.2
			if inCentralDanger and flatDistToBall <= rushDiveDist and flatDistToBall >= stealRadius then
				local diveSign = if ballPos.X < curPos.X then -1 else 1
				local maxAutoDive = cfg.MaxAutoDiveDistance or 5.5
				local diveX = curPos.X + diveSign * math.min(math.abs(ballPos.X - curPos.X), maxAutoDive)
				local diveDistZ = math.clamp(rawBallFromGoalZ - 0.5, homeOffset, maxRushFromGoal)
				local diveZ = goalZ + inwardZ * diveDistZ
				self:_startDive(diveX, diveZ, 0.85, diveSign, maxRushX)
				self.LastBallPos = ballPos
				return
			end
		end

		-- 2. Slow/loose ball inside the central box -> rush out up to limit to gather;
		--    wide loose balls still keep the keeper covering the goal angle & looking big.
		if not handledSpecial and isSlowBall then
			local slowRollingTowardGoal = (velTowardGoal > 1.2) and (distBallToGoalZ < 140)
			local looseDepth = cfg.LooseBoxGatherDepth or 30.0
			local looseHalfW = cfg.LooseBoxGatherHalfW or 24.0
			local looseInDangerZone = ballInFrontOfGoal
				and (rawBallFromGoalZ <= looseDepth)
				and (math.abs(ballPos.X) <= looseHalfW)
				and (not self:_isDefenderControllingLooseBall(ballPos))

			if looseInDangerZone then
				local targetDistZ = math.clamp(rawBallFromGoalZ - 0.4, homeOffset, maxRushFromGoal)
				desiredX = math.clamp(ballPos.X, -maxRushX, maxRushX)
				desiredZ = goalZ + inwardZ * targetDistZ
				moveSpeed = rushSpeed
				isRushing = true
				isCoveringBox = true
				handledSpecial = true
			elseif slowRollingTowardGoal then
				local hitPos = self:_predictShotIntercept(ballPos, ballVel, self.HomePos.Z, 4.5)
				local targetLineX = if hitPos then hitPos.X else ballPos.X
				if math.abs(targetLineX) <= (halfGoal + 3.0) then
					local fullGoalX = halfGoal - 0.8
					desiredX = math.clamp(targetLineX, -fullGoalX, fullGoalX)
					if distBallToGoalZ <= ((cfg.SlowGatherFromGoal or 22.0) + 12) then
						desiredX = math.clamp(ballPos.X, -fullGoalX, fullGoalX)
						local rawTargetZ = ballPos.Z - inwardZ * 0.5
						desiredZ = if inwardZ > 0
							then math.clamp(rawTargetZ, self.HomePos.Z, self.SlowGatherMaxZ)
							else math.clamp(rawTargetZ, self.SlowGatherMaxZ, self.HomePos.Z)
					else
						desiredZ = self.HomePos.Z
					end
					moveSpeed = cfg.SlowGatherSpeed or 12.2
					handledSpecial = true
				end
			elseif ballInPenaltyBox then
				-- Wide loose ball in box: hold near-post angle & look big without chasing into the corner
				isCoveringBox = true
				local targetDistZ = math.clamp(rawBallFromGoalZ * 0.45, homeOffset, wideMaxAdvance)
				local rayX = ballPos.X * (targetDistZ / math.max(rawBallFromGoalZ, 4.0))
				desiredX = math.clamp(rayX, -maxRushX, maxRushX)
				desiredZ = goalZ + inwardZ * targetDistZ
				handledSpecial = true
			end
		end

		-- 3. Medium / Fast incoming shot -> intercept, jump, or dive
		local ballDistFromKeeperZ = (ballPos.Z - curPos.Z) * inwardZ
		local isFastShotIncoming = (not handledSpecial)
			and isLooseBall
			and (velTowardGoal > 10)
			and (ballDistFromKeeperZ > 0)

		if isFastShotIncoming then
			if self.ShotDetectedAt == 0 then
				self.ShotDetectedAt = now
			end

			local hitPos, hitTime = self:_predictShotIntercept(ballPos, ballVel, curPos.Z, 1.20)
			if hitPos then
				local onTargetX = math.abs(hitPos.X) <= (halfGoal + 2.2)
				local onTargetY = hitPos.Y <= (Config.Goal.Height + 1.5) and hitPos.Y >= 0
				local offLineDiveClamp = if keeperFromGoalNow > 12.0 then maxRushX else (cfg.MaxDiveX or 14.5)

				if onTargetX and onTargetY then
					desiredX = math.clamp(hitPos.X, -halfGoal, halfGoal)

					local lateralGap = hitPos.X - curPos.X
					local absGap = math.abs(lateralGap)
					local isHighCentralShot = (absGap <= 3.0) and (hitPos.Y >= 5.2)
					local baseDelay = if isHighCentralShot
						then (cfg.CenterJumpReactionDelay or 0.18)
						else (cfg.ReactionDelay or 0.36)
					local extraDelay = if (not isHighCentralShot and ballSpeed >= (cfg.PowerShotSpeedThreshold or 82))
						then (cfg.FastShotExtraDelay or 0.08)
						else 0
					local reactionReady = (now - self.ShotDetectedAt) >= (baseDelay + extraDelay)

					if reactionReady then
						local jumpDistZ = cfg.JumpTriggerDistZ or 38
						local diveDistZ = cfg.DiveTriggerDistZ or 42
						local jumpWindow = cfg.AutoJumpWindow or 0.48
						local diveWindow = cfg.AutoDiveWindow or 0.48

						if ballDistFromKeeperZ <= jumpDistZ and hitTime <= jumpWindow and isHighCentralShot then
							local jumpH = math.clamp((hitPos.Y - 4.4) * 0.85, 1.4, 4.0)
							self:_startJump(curPos.X + lateralGap * 0.75, curPos.Z, jumpH, offLineDiveClamp)
							self.ShotDetectedAt = 0
							self.LastBallPos = ballPos
							return
						elseif ballDistFromKeeperZ <= diveDistZ and hitTime <= diveWindow and absGap > 2.2 then
							local diveSign = if lateralGap < 0 then -1 else 1
							local maxAutoDive = cfg.MaxAutoDiveDistance or 5.5
							local diveX = curPos.X + diveSign * math.min(absGap * 0.82, maxAutoDive)
							local hopH = math.clamp((hitPos.Y - 4.6) * 0.42, 0.8, 2.8)
							self:_startDive(diveX, curPos.Z, hopH, diveSign, offLineDiveClamp)
							self.ShotDetectedAt = 0
							self.LastBallPos = ballPos
							return
						end
					end
				end
			end
		elseif not handledSpecial then
			self.ShotDetectedAt = 0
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

		-- Always square chest & outstretched gloves directly toward the ball when covering the box
		local lookTarget: Vector3
		if isCoveringBox then
			local toBallFlat = Vector3.new(ballPos.X - nextPos.X, 0, ballPos.Z - nextPos.Z)
			if toBallFlat.Magnitude > 0.4 then
				lookTarget = Vector3.new(ballPos.X, nextPos.Y, ballPos.Z)
			else
				lookTarget = nextPos + Vector3.new(0, 0, inwardZ * 10)
			end
		else
			local lookZ = if inwardZ > 0 then math.max(ballPos.Z, nextPos.Z + 8) else math.min(ballPos.Z, nextPos.Z - 8)
			lookTarget = Vector3.new(math.clamp(ballPos.X, -36, 36), nextPos.Y, lookZ)
		end
		root.CFrame = CFrame.lookAt(nextPos, lookTarget)
		self.Model:SetAttribute("MoveSpeed", movedSpeed)
		self.Model:SetAttribute("IsSprinting", isRushing and movedSpeed > 9.0)
		self.Model:SetAttribute("GKSpread", isCoveringBox)
	end

	if self.BallController.GKHasBall or (now - self.LastSaveTime) < 0.45 then
		self.LastBallPos = ballPos
		return
	end

	local isDiving = (self.State == "DiveLeft" or self.State == "DiveRight" or self.State == "Land")
	local isJumping = (self.State == "Jump")
	local isSpreadStance = (self.Model:GetAttribute("GKSpread") == true)
	local owner = self.BallController.Owner
	local isPossessedByAttacker = owner ~= nil
	local catchCap = cfg.CatchMaxSpeed or 46
	local rootPos = root.Position

	local didBlock = false
	local hitPoint = ballPos

	local function isValidBlockPoint(pt: Vector3): boolean
		local inFrontOfGoal = ((pt.Z - goalZ) * inwardZ) > 0
		local notBehindKeeper = ((pt.Z - rootPos.Z) * inwardZ) >= -1.8
		return inFrontOfGoal and notBehindKeeper
	end

	if isPossessedByAttacker then
		if (owner:GetAttribute("TeamSide") :: string?) ~= self.DefendingTeam then
			local stealReach = if isDiving then (cfg.DiveStealRadius or 4.8) else (cfg.StealRadius or 4.2)
			local keeperCenter = rootPos + Vector3.new(if isDiving then self.DiveWorldSign * 1.4 else 0, 0.3, 0)
			if (ballPos - keeperCenter).Magnitude <= stealReach and ((ballPos.Z - goalZ) * inwardZ) > 0 then
				self:_catchBall("GK STEAL!")
				return
			end
		end
	else
		local isPowerSpeed = ballSpeed >= (cfg.PowerShotSpeedThreshold or 82)

		if isDiving then
			local coreDist, corePt = sweptDistToPoint(prevBallPos, ballPos, rootPos + Vector3.new(0, -0.2, 0))
			if coreDist <= 2.6 and isValidBlockPoint(corePt) then
				didBlock = true
				hitPoint = corePt
			else
				local diveReach = cfg.DiveSaveReachRadius
				if isPowerSpeed then
					diveReach *= (cfg.PowerShotReachScale or 0.78)
				end
				local gloveCenter = rootPos + Vector3.new(self.DiveWorldSign * 1.4, -0.2, 0)
				local diveDist, divePt = sweptDistToPoint(prevBallPos, ballPos, gloveCenter)
				if diveDist <= diveReach and isValidBlockPoint(divePt) then
					didBlock = true
					hitPoint = divePt
				end
			end
		elseif isJumping then
			local jumpDist, jumpPt = sweptDistToVerticalCapsule(
				prevBallPos,
				ballPos,
				rootPos.X,
				rootPos.Z,
				rootPos.Y - 1.2,
				rootPos.Y + 4.35
			)
			local jumpReach = cfg.JumpSaveReachRadius or 3.9
			if isPowerSpeed and math.abs(jumpPt.X - rootPos.X) > 2.8 then
				jumpReach *= (cfg.PowerShotReachScale or 0.78)
			end
			if jumpDist <= jumpReach and isValidBlockPoint(jumpPt) then
				didBlock = true
				hitPoint = jumpPt
			end
		else
			-- Spread stance expands the close-range blocking silhouette across the outstretched arms & legs
			local bodyRadius = if ballSpeed <= (cfg.SlowGatherMaxSpeed or 42)
				then (cfg.SlowGatherReachRadius or 4.2)
				elseif isSpreadStance then (cfg.SpreadBlockRadius or 3.85)
				else (cfg.BodyBlockRadius or 3.2)
			local bodyDist, bodyPt = sweptDistToVerticalCapsule(
				prevBallPos,
				ballPos,
				rootPos.X,
				rootPos.Z,
				0.55,
				rootPos.Y + 3.25
			)
			if bodyDist <= bodyRadius and isValidBlockPoint(bodyPt) then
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
		local reboundZ = if inwardZ > 0
			then math.max(hitPoint.Z, rootPos.Z + 1.1)
			else math.min(hitPoint.Z, rootPos.Z - 1.1)
		local reboundPos = Vector3.new(
			hitPoint.X,
			math.max(hitPoint.Y, Config.Ball.Radius + 0.12),
			reboundZ
		)
		ball.CFrame = CFrame.new(reboundPos) * ball.CFrame.Rotation

		local parrySide = if hitPoint.X >= rootPos.X then 1 else -1
		local parryDir = Vector3.new(parrySide * 0.62, 0, inwardZ).Unit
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
