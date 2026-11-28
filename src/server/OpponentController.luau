--!strict
-- Stationary practice opponent dummy for testing standing tackles and slide tackles.
-- Positioned cleanly off the direct center shooting lane so it never interferes
-- with shots or scoring. Reacts reliably with Hit/Fall or Launch -> LandRoll -> StandUp,
-- then jogs back to its practice mark.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CharacterBuilder = require(script.Parent.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local OpponentController = {}
OpponentController.__index = OpponentController

function OpponentController.new(onFeedback: (string, string?) -> ())
	local self = setmetatable({}, OpponentController)

	local existing = Workspace:FindFirstChild("OpponentDummy")
	if existing then
		existing:Destroy()
	end

	local homePos = Config.Opponent.HomePosition
	local homeCF = CFrame.lookAt(homePos, homePos + Vector3.new(0, 0, 10))
	local rig = CharacterBuilder.createRig("OpponentDummy", false, homeCF, "Opponent")
	rig.Parent = Workspace

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true

	-- Subtle practice marker ring under the opponent's home spot
	local marker = Instance.new("Part")
	marker.Name = "OpponentPracticeRing"
	marker.Shape = Enum.PartType.Cylinder
	marker.Size = Vector3.new(0.05, 5.0, 5.0)
	marker.CFrame = CFrame.new(homePos.X, 0.04, homePos.Z) * CFrame.Angles(0, 0, math.rad(90))
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker.CastShadow = false
	marker.Material = Enum.Material.SmoothPlastic
	marker.Color = Color3.fromRGB(206, 46, 54)
	marker.Transparency = 0.65
	marker.Parent = rig

	self.Model = rig
	self.Root = root
	self.HomePos = homePos
	self.OnFeedback = onFeedback

	self.State = "Idle" -- Idle | Fall | Launched | LandRoll | StandUp | Pause | Return
	self.StateStart = os.clock()
	self.StartPos = homePos
	self.TargetPos = homePos
	self.FaceDir = Vector3.new(0, 0, 1)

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
	self.Model:SetAttribute("AnimState", animState)
	self.Model:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
	self.Model:SetAttribute("AnimDir", animDir)
end

function OpponentController:reset()
	self.State = "Idle"
	self.StateStart = os.clock()
	self.FaceDir = Vector3.new(0, 0, 1)
	self.Root.CFrame = CFrame.lookAt(self.HomePos, self.HomePos + self.FaceDir)
	self.Model:SetAttribute("MoveSpeed", 0)
	self:_setAnim("Idle", 0)
end

function OpponentController:tryHitByTackle(attackerRoot: BasePart, tackleDir: Vector3, isSlide: boolean): boolean
	if self.State == "Fall" or self.State == "Launched" or self.State == "LandRoll" or self.State == "StandUp" then
		return false
	end

	local range = if isSlide then Config.Actions.SlideTackle.OpponentHitRange else Config.Actions.StandingTackle.OpponentHitRange
	local curPos = self.Root.Position
	local flatDist = Vector3.new(curPos.X - attackerRoot.Position.X, 0, curPos.Z - attackerRoot.Position.Z).Magnitude
	if flatDist > range then
		return false
	end

	local pushDir = ShotPhysics.flatUnit(tackleDir)
	local halfW = (Config.Pitch.Width / 2) + 8
	local halfL = (Config.Pitch.Length / 2) + 8

	self.StartPos = curPos
	self.FaceDir = -pushDir
	self.Model:SetAttribute("MoveSpeed", 0)
	self.StateStart = os.clock()

	if isSlide then
		local rawTarget = curPos + pushDir * Config.Opponent.SlideLaunchDistance
		self.TargetPos = Vector3.new(math.clamp(rawTarget.X, -halfW, halfW), self.HomePos.Y, math.clamp(rawTarget.Z, -halfL, halfL))
		self.State = "Launched"
		self:_setAnim("Launched", 0)
		self:_emitDust(10)
		if self.OnFeedback then
			self.OnFeedback("SLIDE TACKLE HIT!", "Accent")
		end
	else
		local rawTarget = curPos + pushDir * Config.Opponent.StandingKnockDistance
		self.TargetPos = Vector3.new(math.clamp(rawTarget.X, -halfW, halfW), self.HomePos.Y, math.clamp(rawTarget.Z, -halfL, halfL))
		self.State = "Fall"
		self:_setAnim("Fall", 0)
		self:_emitDust(7)
		if self.OnFeedback then
			self.OnFeedback("TACKLE HIT!", "Info")
		end
	end

	return true
end

function OpponentController:step(dt: number, players: { Player })
	local now = os.clock()
	local elapsed = now - self.StateStart
	local root = self.Root

	if self.State == "Fall" then
		local dur = Config.Opponent.FallDuration
		local t = math.clamp(elapsed / dur, 0, 1)
		local eased = 1 - (1 - t) * (1 - t)
		local pos = self.StartPos:Lerp(self.TargetPos, eased)
		root.CFrame = CFrame.lookAt(pos, pos + self.FaceDir)

		if t >= 1 then
			self.State = "StandUp"
			self.StateStart = now
			self:_setAnim("StandUp", 0)
		end
	elseif self.State == "Launched" then
		local dur = Config.Opponent.LaunchDuration
		local t = math.clamp(elapsed / dur, 0, 1)
		local pos = self.StartPos:Lerp(self.TargetPos, t)
		local arcY = math.sin(t * math.pi) * Config.Opponent.SlideLaunchHeight
		local airbornePos = Vector3.new(pos.X, pos.Y + arcY, pos.Z)
		root.CFrame = CFrame.lookAt(airbornePos, airbornePos + self.FaceDir)

		if t >= 1 then
			self.State = "LandRoll"
			self.StateStart = now
			self:_setAnim("LandRoll", 0)
			self:_emitDust(14)
		end
	elseif self.State == "LandRoll" then
		if elapsed >= Config.Opponent.LandRollDuration then
			self.State = "StandUp"
			self.StateStart = now
			self:_setAnim("StandUp", 0)
		end
	elseif self.State == "StandUp" then
		if elapsed >= Config.Opponent.StandUpDuration then
			self.State = "Pause"
			self.StateStart = now
			self:_setAnim("Idle", 0)
		end
	elseif self.State == "Pause" then
		if elapsed >= Config.Opponent.ReturnDelay then
			self.State = "Return"
			self.StateStart = now
		end
	elseif self.State == "Return" then
		local curPos = root.Position
		local toHome = self.HomePos - curPos
		local dist = toHome.Magnitude
		if dist <= 0.4 then
			self.FaceDir = Vector3.new(0, 0, 1)
			root.CFrame = CFrame.lookAt(self.HomePos, self.HomePos + self.FaceDir)
			self.Model:SetAttribute("MoveSpeed", 0)
			self.State = "Idle"
		else
			local dir = ShotPhysics.flatUnit(toHome)
			local stepDist = math.min(dist, Config.Opponent.ReturnSpeed * dt)
			local nextPos = curPos + dir * stepDist
			root.CFrame = CFrame.lookAt(nextPos, nextPos + dir)
			self.Model:SetAttribute("MoveSpeed", Config.Opponent.ReturnSpeed)
		end
	else
		-- Idle: stay planted at practice mark and smoothly face the player so tackles feel responsive
		local lookDir = Vector3.new(0, 0, 1)
		local firstPlayer = players[1]
		if firstPlayer and firstPlayer.Character then
			local pRoot = firstPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if pRoot then
				local toPlayer = pRoot.Position - self.HomePos
				if toPlayer.Magnitude > 1.0 then
					lookDir = ShotPhysics.flatUnit(toPlayer)
				end
			end
		end
		self.FaceDir = ShotPhysics.flatUnit(self.FaceDir:Lerp(lookDir, 1 - math.exp(-6 * dt)))
		root.CFrame = CFrame.lookAt(self.HomePos, self.HomePos + self.FaceDir)
		self.Model:SetAttribute("MoveSpeed", 0)
	end
end

return OpponentController
