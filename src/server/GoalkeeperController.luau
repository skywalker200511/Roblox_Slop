--!strict
-- Modular Goalkeeper controller for testing.
-- Guards the target goal (AwayGoal at Z = -120), supports Dive Left, Dive Right,
-- Land/StandUp recovery, Long Ball / Clear, and fair save collision detection.
-- Structured so player-controlled or AI keeper brains can plug in later cleanly.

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
	-- Face +Z (down the pitch toward the attacker)
	local homeCF = CFrame.lookAt(homePos, homePos + Vector3.new(0, 0, 10))
	local rig = CharacterBuilder.createRig("Goalkeeper", true, homeCF)
	rig.Parent = Workspace

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	-- Anchor NPC keeper root so dive trajectories & return jog are smooth and predictable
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
	self.DiveWorldSign = 0 -- -1 = screen-left (-X), +1 = screen-right (+X)
	self.LastSaveTime = 0

	self:_setAnim("Idle", 0)
	return self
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
	-- direction: "Left" (screen-left = -X world) or "Right" (screen-right = +X world)
	if self.State == "DiveLeft" or self.State == "DiveRight" or self.State == "Clear" then
		return
	end

	local worldSign = if direction == "Left" then -1 else 1
	-- Because keeper faces +Z, keeper local +X is world -X.
	-- So AnimDir = +1 dives toward world -X (screen-left), AnimDir = -1 toward world +X (screen-right).
	local animDir = -worldSign
	local halfGoal = (Config.Goal.Width / 2) - 2.0
	local curPos = self.Root.Position
	local targetX = math.clamp(curPos.X + worldSign * Config.Goalkeeper.DiveDistance, -halfGoal, halfGoal)

	self.State = if direction == "Left" then "DiveLeft" else "DiveRight"
	self.StateStart = os.clock()
	self.DiveStartPos = curPos
	self.DiveTargetPos = Vector3.new(targetX, self.HomePos.Y, self.HomePos.Z)
	self.DiveWorldSign = worldSign
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim(if direction == "Left" then "GKDiveLeft" else "GKDiveRight", animDir)
end

function GoalkeeperController:triggerLongBall()
	if self.State == "Clear" then
		return
	end

	self.State = "Clear"
	self.StateStart = os.clock()
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim("GKClear", 0)

	-- Position keeper cleanly at current/home spot facing upfield
	local curPos = Vector3.new(math.clamp(self.Root.Position.X, -8, 8), self.HomePos.Y, self.HomePos.Z)
	self.Root.CFrame = CFrame.lookAt(curPos, curPos + Vector3.new(0, 0, 20))

	-- Launch booming clearance upfield slightly after the kick wind-up
	task.delay(0.16, function()
		if not self.Model or not self.Model.Parent then
			return
		end
		local launchOrigin = curPos + Vector3.new(0, -1.0, 3.2)
		-- Slight natural variation toward midfield so each clearance feels alive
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

	-- 1. Update goalkeeper movement & state machine
	if self.State == "DiveLeft" or self.State == "DiveRight" then
		local dur = Config.Goalkeeper.DiveDuration
		local t = math.clamp(elapsed / dur, 0, 1)
		-- Ease-out quadratic horizontal launch + gentle dive hop arc
		local eased = 1 - (1 - t) * (1 - t)
		local pos = self.DiveStartPos:Lerp(self.DiveTargetPos, eased)
		local hopY = math.sin(t * math.pi) * 1.25
		root.CFrame = CFrame.lookAt(Vector3.new(pos.X, pos.Y + hopY, pos.Z), Vector3.new(pos.X, pos.Y + hopY, pos.Z + 10))

		if t >= 1 then
			self.State = "Land"
			self.StateStart = now
			self:_setAnim("GKLand", -self.DiveWorldSign)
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
		if dist <= 0.35 then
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
		-- Idle: subtle lateral tracking of the ball inside the 6-yard area (stays fair & predictable)
		local ballPos = self.BallController.Ball.Position
		local desiredX = math.clamp(ballPos.X * 0.22, -4.5, 4.5)
		local curPos = root.Position
		local diffX = desiredX - curPos.X
		if math.abs(diffX) > 0.15 then
			local moveX = math.clamp(diffX, -6 * dt, 6 * dt)
			local nextPos = Vector3.new(curPos.X + moveX, self.HomePos.Y, self.HomePos.Z)
			root.CFrame = CFrame.lookAt(nextPos, nextPos + Vector3.new(0, 0, 10))
			self.Model:SetAttribute("MoveSpeed", math.abs(moveX / math.max(dt, 0.001)))
		else
			self.Model:SetAttribute("MoveSpeed", 0)
		end
	end

	-- 2. Fair save / shot-blocking detection
	if (now - self.LastSaveTime) < 0.45 or self.State == "Clear" then
		return
	end

	local ball = self.BallController.Ball
	local ballPos = ball.Position
	local ballVel = ball.AssemblyLinearVelocity
	local isDiving = (self.State == "DiveLeft" or self.State == "DiveRight" or self.State == "Land")
	local reach = if isDiving then Config.Goalkeeper.DiveSaveReachRadius else Config.Goalkeeper.SaveReachRadius

	-- Shift reach center slightly toward outstretched gloves while diving
	local keeperCenter = root.Position + Vector3.new(if isDiving then self.DiveWorldSign * 2.2 else 0, if isDiving then -0.4 else 0.4, 0)
	local dist = (ballPos - keeperCenter).Magnitude

	if dist <= reach and ballVel.Magnitude > 8 and ballPos.Z > Config.Goal.AwayGoalZ then
		-- Deflect ball cleanly away from goal (forward + slight sideways parry)
		self.LastSaveTime = now
		local parrySide = if ballPos.X >= keeperCenter.X then 1 else -1
		local parryDir = Vector3.new(parrySide * 0.55, 0.35, 1.0).Unit
		local parrySpeed = math.clamp(ballVel.Magnitude * 0.55, 28, 56)

		ball.AssemblyLinearVelocity = parryDir * parrySpeed
		self.BallController.SpinVec = Vector3.zero
		self.BallController.ActiveShot = false
		self.BallController.ShotReported = true
		self.BallController.KickIgnoreUntil = now + 0.25
		self.BallController:setTrailColor(Color3.fromRGB(250, 232, 60), true)

		if self.OnSaveEvent then
			self.OnSaveEvent("SAVE!", "Save")
		end
	end
end

return GoalkeeperController
