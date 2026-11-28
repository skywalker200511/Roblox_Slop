--!strict
-- Modular Goalkeeper controller for testing.
-- Guards the scaled Away Goal (Z = -150), supports Dive Left, Dive Right,
-- Land/StandUp recovery with turf dust puffs, fair save/dispossession collision,
-- and Long Ball clearance upfield.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CharacterBuilder = require(script.Parent.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)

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

	self.State = "Idle" -- Idle | DiveLeft | DiveRight | Land | StandUp | Clear | Return
	self.StateStart = os.clock()
	self.DiveStartPos = homePos
	self.DiveTargetPos = homePos
	self.DiveWorldSign = 0
	self.LastSaveTime = 0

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
	self.Root.CFrame = CFrame.lookAt(self.HomePos, self.HomePos + Vector3.new(0, 0, 10))
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim("Idle", 0)
end

function GoalkeeperController:triggerDive(direction: string)
	if self.State == "DiveLeft" or self.State == "DiveRight" or self.State == "Clear" then
		return
	end

	local worldSign = if direction == "Left" then -1 else 1
	local animDir = -worldSign
	local halfGoal = (Config.Goal.Width / 2) - 2.4
	local curPos = self.Root.Position
	local targetX = math.clamp(curPos.X + worldSign * Config.Goalkeeper.DiveDistance, -halfGoal, halfGoal)

	self.State = if direction == "Left" then "DiveLeft" else "DiveRight"
	self.StateStart = os.clock()
	self.DiveStartPos = curPos
	self.DiveTargetPos = Vector3.new(targetX, self.HomePos.Y, self.HomePos.Z)
	self.DiveWorldSign = worldSign
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim(if direction == "Left" then "GKDiveLeft" else "GKDiveRight", animDir)
	self:_emitDust(6)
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

function GoalkeeperController:step(dt: number)
	local now = os.clock()
	local elapsed = now - self.StateStart
	local root = self.Root

	if self.State == "DiveLeft" or self.State == "DiveRight" then
		local dur = Config.Goalkeeper.DiveDuration
		local t = math.clamp(elapsed / dur, 0, 1)
		local eased = 1 - (1 - t) * (1 - t)
		local pos = self.DiveStartPos:Lerp(self.DiveTargetPos, eased)
		local hopY = math.sin(t * math.pi) * 1.45
		root.CFrame = CFrame.lookAt(Vector3.new(pos.X, pos.Y + hopY, pos.Z), Vector3.new(pos.X, pos.Y + hopY, pos.Z + 10))

		if t >= 1 then
			self.State = "Land"
			self.StateStart = now
			self:_setAnim("GKLand", -self.DiveWorldSign)
			self:_emitDust(10)
		end
	elseif self.State == "Land" then
		if elapsed >= Config.Goalkeeper.LandDuration then
			self.State = "StandUp"
			self.StateStart = now
			self:_setAnim("StandUp", 0)
		end
	elseif self.State == "StandUp" then
		if elapsed >= Config.Goalkeeper.StandUpDuration then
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
		if dist <= 0.4 then
			root.CFrame = CFrame.lookAt(self.HomePos, self.HomePos + Vector3.new(0, 0, 10))
			self.Model:SetAttribute("MoveSpeed", 0)
			self.State = "Idle"
		else
			local stepDist = math.min(dist, Config.Goalkeeper.ReturnSpeed * dt)
			local nextPos = curPos + toHome.Unit * stepDist
			root.CFrame = CFrame.lookAt(nextPos, nextPos + Vector3.new(0, 0, 10))
			self.Model:SetAttribute("MoveSpeed", Config.Goalkeeper.ReturnSpeed)
		end
	else
		local ballPos = self.BallController.Ball.Position
		local desiredX = math.clamp(ballPos.X * 0.22, -6.0, 6.0)
		local curPos = root.Position
		local diffX = desiredX - curPos.X
		if math.abs(diffX) > 0.15 then
			local moveX = math.clamp(diffX, -7.5 * dt, 7.5 * dt)
			local nextPos = Vector3.new(curPos.X + moveX, self.HomePos.Y, self.HomePos.Z)
			root.CFrame = CFrame.lookAt(nextPos, nextPos + Vector3.new(0, 0, 10))
			self.Model:SetAttribute("MoveSpeed", math.abs(moveX / math.max(dt, 0.001)))
		else
			self.Model:SetAttribute("MoveSpeed", 0)
		end
	end

	-- Fair save & goalkeeper tackle/dispossession detection
	if (now - self.LastSaveTime) < 0.45 or self.State == "Clear" then
		return
	end

	local ball = self.BallController.Ball
	local ballPos = ball.Position
	local ballVel = ball.AssemblyLinearVelocity
	local isDiving = (self.State == "DiveLeft" or self.State == "DiveRight" or self.State == "Land")
	local reach = if isDiving then Config.Goalkeeper.DiveSaveReachRadius else Config.Goalkeeper.SaveReachRadius

	local keeperCenter = root.Position + Vector3.new(if isDiving then self.DiveWorldSign * 2.6 else 0, if isDiving then -0.3 else 0.5, 0)
	local dist = (ballPos - keeperCenter).Magnitude

	local isPossessedByAttacker = self.BallController.Owner ~= nil
	if dist <= reach and ballPos.Z > Config.Goal.AwayGoalZ and (ballVel.Magnitude > 8 or isPossessedByAttacker) then
		self.LastSaveTime = now
		local parrySide = if ballPos.X >= keeperCenter.X then 1 else -1
		local parryDir = Vector3.new(parrySide * 0.55, 0, 1.0).Unit
		local parrySpeed = if isPossessedByAttacker then 46 else math.clamp(ballVel.Magnitude * 0.55, 32, 64)

		self.BallController:dispossess(
			parryDir,
			parrySpeed,
			0.34,
			if isPossessedByAttacker then "GK TACKLE / SAVE!" else "SAVE!",
			"Save"
		)
	end
end

return GoalkeeperController
