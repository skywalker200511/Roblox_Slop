--!strict
-- Responsive football player movement, stamina/sprint, mouse-look shot aiming,
-- solid white opaque pre-shot trajectory tracer, subtle possession indicator,
-- lightweight slide/landing particles, skills, tackles, and recovery.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local InputConfig = require(ReplicatedStorage.Shared.InputConfig)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local PlayerController = {}
PlayerController.__index = PlayerController

local function createClientVisuals(): (Part, Part, { Part }, Part)
	local existing = Workspace:FindFirstChild("ClientIndicators")
	if existing then
		existing:Destroy()
	end
	local container = Instance.new("Folder")
	container.Name = "ClientIndicators"
	container.Parent = Workspace

	-- Subtle ground shadow under airborne/free ball
	local shadow = Instance.new("Part")
	shadow.Name = "BallGroundRing"
	shadow.Shape = Enum.PartType.Cylinder
	shadow.Size = Vector3.new(0.06, 2.6, 2.6)
	shadow.Anchored = true
	shadow.CanCollide = false
	shadow.CanQuery = false
	shadow.CanTouch = false
	shadow.CastShadow = false
	shadow.Material = Enum.Material.SmoothPlastic
	shadow.Color = Color3.fromRGB(20, 32, 46)
	shadow.Transparency = 0.55
	shadow.Parent = container

	-- Subtle bright possession ring under ball when controlled by the player
	local possRing = Instance.new("Part")
	possRing.Name = "PossessionRing"
	possRing.Shape = Enum.PartType.Cylinder
	possRing.Size = Vector3.new(0.05, 3.6, 3.6)
	possRing.Anchored = true
	possRing.CanCollide = false
	possRing.CanQuery = false
	possRing.CanTouch = false
	possRing.CastShadow = false
	possRing.Material = Enum.Material.Neon
	possRing.Color = Color3.fromRGB(96, 214, 255)
	possRing.Transparency = 1
	possRing.Parent = container

	-- Solid white, opaque pre-shot trajectory tracer (single clean arc, replaces old arrow)
	local tracerFolder = Instance.new("Folder")
	tracerFolder.Name = "ShotTracer"
	tracerFolder.Parent = container

	local segCount = Config.Tracer.SegmentCount
	local thick = Config.Tracer.Thickness
	local segments: { Part } = table.create(segCount)

	for i = 1, segCount do
		local seg = Instance.new("Part")
		seg.Name = "TracerSeg_" .. tostring(i)
		seg.Shape = Enum.PartType.Cylinder
		seg.Size = Vector3.new(1, thick, thick)
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.CastShadow = false
		-- Pure solid opaque white (no BloomEffect in Lighting, readable on grass & sky)
		seg.Material = Enum.Material.Neon
		seg.Color = Color3.fromRGB(255, 255, 255)
		seg.Transparency = 0
		seg.CFrame = CFrame.new(0, -100, 0)
		seg.Parent = tracerFolder
		segments[i] = seg
	end

	local tipDot = Instance.new("Part")
	tipDot.Name = "TracerTip"
	tipDot.Shape = Enum.PartType.Ball
	tipDot.Size = Vector3.new(thick * 2.1, thick * 2.1, thick * 2.1)
	tipDot.Anchored = true
	tipDot.CanCollide = false
	tipDot.CanQuery = false
	tipDot.CanTouch = false
	tipDot.CastShadow = false
	tipDot.Material = Enum.Material.Neon
	tipDot.Color = Color3.fromRGB(255, 255, 255)
	tipDot.Transparency = 0
	tipDot.CFrame = CFrame.new(0, -100, 0)
	tipDot.Parent = tracerFolder

	return shadow, possRing, segments, tipDot
end

function PlayerController.new(remotes: {
	Action: RemoteEvent,
	StateSync: RemoteEvent,
}, cameraController: any, hudController: any)
	local self = setmetatable({}, PlayerController)
	self.Remotes = remotes
	self.CameraController = cameraController
	self.HUD = hudController

	self.Character = nil :: Model?
	self.Humanoid = nil :: Humanoid?
	self.Root = nil :: BasePart?

	self.CurrentVel = Vector3.zero
	self.FacingDir = Vector3.new(0, 0, -1)
	self.Stamina = Config.Movement.MaxStamina
	self.ExhaustedUntil = 0

	self.State = "Free" -- Free | Action | Slide | SlideFall | Launched | LandRoll | StandUp
	self.StateEndTime = 0
	self.ActionCooldownUntil = 0
	self.SlideDir = Vector3.new(0, 0, -1)
	self.LaunchStartTime = 0
	self.LastSlideFleckTime = 0

	self.ChargingKind = nil :: string? -- "NormalShot" | "CurveShot" | nil
	self.ChargeStartTime = 0
	self.LastSyncTime = 0
	self.TracerVisible = false

	local shadow, possRing, segments, tipDot = createClientVisuals()
	self.BallShadow = shadow
	self.PossessionRing = possRing
	self.TracerSegments = segments
	self.TracerTip = tipDot

	self:_bindInputs()
	return self
end

function PlayerController:setCharacter(character: Model?)
	self.Character = character
	if not character then
		self.Humanoid = nil
		self.Root = nil
		return
	end

	self.Humanoid = character:WaitForChild("Humanoid") :: Humanoid
	self.Root = character:WaitForChild("HumanoidRootPart") :: BasePart
	self.CurrentVel = Vector3.zero
	self.FacingDir = Vector3.new(0, 0, -1)
	self.State = "Free"
	self.ChargingKind = nil
	self:_hideTracer()
end

function PlayerController:_emitFootVFX(emitterName: string, count: number)
	if not self.Root then
		return
	end
	local att = self.Root:FindFirstChild("FootVFXAttachment")
	if att then
		local emitter = att:FindFirstChild(emitterName) :: ParticleEmitter?
		if emitter then
			emitter:Emit(count)
		end
	end
end

function PlayerController:_hideTracer()
	if not self.TracerVisible then
		return
	end
	self.TracerVisible = false
	local hiddenCF = CFrame.new(0, -100, 0)
	for _, seg in self.TracerSegments do
		seg.CFrame = hiddenCF
	end
	self.TracerTip.CFrame = hiddenCF
end

function PlayerController:_updateTracer(origin: Vector3, velocity: Vector3, spin: Vector3)
	self.TracerVisible = true
	local segs = self.TracerSegments
	local points = ShotPhysics.sampleTrajectory(
		origin,
		velocity,
		spin,
		Config.Tracer.PreviewDuration,
		#segs
	)
	local thick = Config.Tracer.Thickness

	for i = 1, #segs do
		local p0 = points[i]
		local p1 = points[i + 1]
		local delta = p1 - p0
		local len = delta.Magnitude
		local seg = segs[i]
		if len > 0.05 then
			local mid = (p0 + p1) * 0.5
			seg.Size = Vector3.new(len + 0.08, thick, thick)
			-- Align cylinder's local X axis along p0 -> p1
			seg.CFrame = CFrame.lookAt(mid, p1) * CFrame.Angles(0, math.rad(90), 0)
		else
			seg.CFrame = CFrame.new(0, -100, 0)
		end
	end

	self.TracerTip.CFrame = CFrame.new(points[#points])
end

function PlayerController:_setAnim(animState: string, animDir: number?)
	local char = self.Character
	if not char then
		return
	end
	local nowServer = workspace:GetServerTimeNow()
	char:SetAttribute("AnimState", animState)
	char:SetAttribute("AnimStartTime", nowServer)
	char:SetAttribute("AnimDir", animDir or 0)
	self.Remotes.StateSync:FireServer({
		animState = animState,
		animStartTime = nowServer,
		animDir = animDir or 0,
	})
end

function PlayerController:_getMoveInput(): (Vector3, number)
	local x = 0
	local z = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then
		z += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then
		z -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		x -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		x += 1
	end

	if x == 0 and z == 0 then
		return Vector3.zero, 0
	end

	-- Camera-relative planar movement (follows mouse-look seamlessly in 3rd & 1st person)
	local fwd = self.CameraController:getPlanarForward()
	local right = self.CameraController:getPlanarRight()
	local worldDir = right * x + fwd * z
	if worldDir.Magnitude < 0.01 then
		return Vector3.zero, x
	end
	return worldDir.Unit, x
end

function PlayerController:_hasPossession(ball: BasePart?): boolean
	if not ball then
		return false
	end
	return ball:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId
end

function PlayerController:_getAerialOption(ball: BasePart?): string?
	if not self.Root or not ball or self:_hasPossession(ball) then
		return nil
	end
	local ballPos = ball.Position
	local flatDist = Vector3.new(ballPos.X - self.Root.Position.X, 0, ballPos.Z - self.Root.Position.Z).Magnitude
	local ballY = ballPos.Y

	local volleyCfg = Config.Actions.Volley
	local bikeCfg = Config.Actions.BicycleKick
	if ballY < volleyCfg.MinBallY then
		return nil
	end

	local forward = ShotPhysics.flatUnit(self.FacingDir)
	local toBallFlat = Vector3.new(ballPos.X - self.Root.Position.X, 0, ballPos.Z - self.Root.Position.Z)
	local forwardDot = if toBallFlat.Magnitude > 0.25 then forward:Dot(toBallFlat.Unit) else 0
	local toGoal = ShotPhysics.flatUnit(Vector3.new(0, 0, Config.Goal.AwayGoalZ) - self.Root.Position)
	local facingGoalDot = forward:Dot(toGoal)

	local inBikeHeight = ballY >= bikeCfg.MinBallY and ballY <= bikeCfg.MaxBallY
	local inBikeRange = flatDist <= bikeCfg.Range
	local overhead = (forwardDot <= 0.35) or (facingGoalDot <= -0.15) or (ballY >= 6.4 and flatDist <= 6.2)

	if inBikeHeight and inBikeRange and overhead then
		return "BicycleKick"
	end
	if ballY >= volleyCfg.MinBallY and ballY <= volleyCfg.MaxBallY and flatDist <= volleyCfg.Range then
		return "Volley"
	end
	return nil
end

function PlayerController:triggerLaunch(impulseDir: Vector3)
	if not self.Root or not self.Humanoid then
		return
	end
	if self.State == "Launched" or self.State == "LandRoll" then
		return
	end

	self.ChargingKind = nil
	self:_hideTracer()
	self.State = "Launched"
	self.LaunchStartTime = os.clock()
	self.StateEndTime = self.LaunchStartTime + 1.35

	local dir = ShotPhysics.flatUnit(impulseDir)
	self.CurrentVel = Vector3.zero
	self.Humanoid:Move(Vector3.zero, false)
	self.Root.AssemblyLinearVelocity = dir * Config.Actions.Launch.HorizontalSpeed
		+ Vector3.new(0, Config.Actions.Launch.UpwardSpeed, 0)
	self:_setAnim("Launched", 0)
end

function PlayerController:_releaseShot(kind: string)
	self:_hideTracer()
	if not self.Root or self.State ~= "Free" then
		return
	end
	local now = os.clock()
	if now < self.ActionCooldownUntil then
		return
	end

	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	local chargeDuration = math.clamp((now - self.ChargeStartTime) / 0.55, 0, 1)
	-- Shot direction ALWAYS comes from the mouse-look camera forward vector (works in 3rd & 1st person)
	local camAimDir = self.CameraController:getAimDirection()
	local flatAim = ShotPhysics.flatUnit(camAimDir)
	local _, steerX = self:_getMoveInput()

	-- Turn the character cleanly toward the mouse aim direction on strike
	self.FacingDir = flatAim

	if kind == "NormalShot" then
		local aerial = self:_getAerialOption(ball)
		if aerial == "BicycleKick" then
			self.State = "Action"
			self.StateEndTime = now + Config.Actions.BicycleKick.RecoveryTime
			self.ActionCooldownUntil = self.StateEndTime
			self.Root.AssemblyLinearVelocity = Vector3.new(0, 18, 0)
			self:_setAnim("BicycleKick", 0)
			self.Remotes.Action:FireServer("NormalShot", { aimDir = camAimDir, charge = math.max(chargeDuration, 0.72) })
			return
		elseif aerial == "Volley" then
			self.State = "Action"
			self.StateEndTime = now + Config.Actions.Volley.RecoveryTime
			self.ActionCooldownUntil = self.StateEndTime
			self.Root.AssemblyLinearVelocity = Vector3.new(self.CurrentVel.X * 0.4, 13, self.CurrentVel.Z * 0.4)
			self:_setAnim("Volley", 0)
			self.Remotes.Action:FireServer("NormalShot", { aimDir = camAimDir, charge = chargeDuration })
			return
		end

		self.State = "Action"
		self.StateEndTime = now + 0.28
		self.ActionCooldownUntil = now + Config.Actions.NormalShot.Cooldown
		self:_setAnim("NormalShot", 0)
		self.Remotes.Action:FireServer("NormalShot", { aimDir = camAimDir, charge = chargeDuration })
	elseif kind == "CurveShot" then
		local curveSign = steerX
		if curveSign == 0 and ball then
			curveSign = if ball.Position.X >= 0 then -1 else 1
		end
		self.State = "Action"
		self.StateEndTime = now + 0.36
		self.ActionCooldownUntil = now + Config.Actions.CurveShot.Cooldown
		self:_setAnim("CurveShot", curveSign)
		self.Remotes.Action:FireServer("CurveShot", {
			aimDir = camAimDir,
			charge = chargeDuration,
			curveSign = curveSign,
		})
	end
end

function PlayerController:_bindInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end

		if InputConfig.matchesInput("ToggleHelp", input) then
			self.HUD:toggleHelp()
			return
		elseif InputConfig.matchesInput("ToggleCamera", input) then
			local mode = self.CameraController:toggleViewMode()
			self.HUD:showBanner("VIEW: " .. string.upper(mode), "Info")
			return
		elseif InputConfig.matchesInput("ToggleMouseLock", input) then
			local locked = self.CameraController:toggleMouseLock()
			self.HUD:showBanner(if locked then "MOUSE LOCKED" else "CURSOR FREE (TAB)", "Info")
			return
		elseif InputConfig.matchesInput("ResetPlay", input) then
			self.State = "Free"
			self.ChargingKind = nil
			self:_hideTracer()
			self.CurrentVel = Vector3.zero
			self.Stamina = Config.Movement.MaxStamina
			self.Remotes.Action:FireServer("ResetPlay", {})
			return
		elseif InputConfig.matchesInput("GKDiveLeft", input) then
			self.Remotes.Action:FireServer("GKDiveLeft", {})
			return
		elseif InputConfig.matchesInput("GKDiveRight", input) then
			self.Remotes.Action:FireServer("GKDiveRight", {})
			return
		elseif InputConfig.matchesInput("GKLongBall", input) then
			self.Remotes.Action:FireServer("GKLongBall", {})
			return
		end

		if not self.Root or not self.Humanoid then
			return
		end

		if InputConfig.matchesInput("TestLaunch", input) then
			if self.State == "Free" or self.State == "Action" then
				self.Remotes.Action:FireServer("TestLaunch", { aimDir = self.FacingDir })
				self:triggerLaunch(-self.FacingDir)
				self.HUD:showBanner("LAUNCHED! (RECOVERING)", "Miss")
			end
			return
		end

		if self.State ~= "Free" then
			return
		end
		local now = os.clock()

		if InputConfig.matchesInput("NormalShot", input) then
			if now < self.ActionCooldownUntil then
				return
			end
			local ball = Workspace:FindFirstChild("Football") :: BasePart?
			if self:_getAerialOption(ball) ~= nil then
				self.ChargeStartTime = now
				self:_releaseShot("NormalShot")
			else
				self.ChargingKind = "NormalShot"
				self.ChargeStartTime = now
			end
			return
		end

		if InputConfig.matchesInput("CurveShot", input) then
			if now < self.ActionCooldownUntil then
				return
			end
			self.ChargingKind = "CurveShot"
			self.ChargeStartTime = now
			return
		end

		if InputConfig.matchesInput("RainbowFlick", input) then
			if now < self.ActionCooldownUntil then
				return
			end
			local aimDir = self.CameraController:getPlanarForward()
			self.FacingDir = aimDir
			self.State = "Action"
			self.StateEndTime = now + 0.36
			self.ActionCooldownUntil = now + Config.Actions.RainbowFlick.Cooldown
			self:_setAnim("RainbowFlick", 0)
			self.Remotes.Action:FireServer("RainbowFlick", { aimDir = aimDir })
			return
		end

		if InputConfig.matchesInput("StandingTackle", input) then
			if now < self.ActionCooldownUntil then
				return
			end
			local cfg = Config.Actions.StandingTackle
			local moveDir = self:_getMoveInput()
			local tackleDir = if moveDir.Magnitude > 0.1 then moveDir else self.CameraController:getPlanarForward()
			self.FacingDir = tackleDir
			self.State = "Action"
			self.StateEndTime = now + cfg.ActiveTime + cfg.RecoveryTime
			self.ActionCooldownUntil = self.StateEndTime
			self.Root.AssemblyLinearVelocity = tackleDir * cfg.LungeSpeed + Vector3.new(0, self.Root.AssemblyLinearVelocity.Y, 0)
			self:_setAnim("StandingTackle", 0)
			self:_emitFootVFX("GrassFlecks", 8)
			self.Remotes.Action:FireServer("StandingTackle", { aimDir = tackleDir })
			return
		end

		if InputConfig.matchesInput("SlideTackle", input) then
			if now < self.ActionCooldownUntil then
				return
			end
			local cfg = Config.Actions.SlideTackle
			local moveDir = self:_getMoveInput()
			local slideDir = if moveDir.Magnitude > 0.1 then moveDir else self.CameraController:getPlanarForward()
			self.FacingDir = slideDir
			self.SlideDir = slideDir
			self.ChargingKind = nil
			self:_hideTracer()
			self.State = "Slide"
			self.StateEndTime = now + cfg.SlideDuration
			self.LastSlideFleckTime = now
			self:_setAnim("SlideTackle", 0)
			self:_emitFootVFX("GrassFlecks", 16)
			self.Remotes.Action:FireServer("SlideTackle", { aimDir = slideDir })
			return
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if self.ChargingKind == "NormalShot" and InputConfig.matchesInput("NormalShot", input) then
			self.ChargingKind = nil
			self:_releaseShot("NormalShot")
		elseif self.ChargingKind == "CurveShot" and InputConfig.matchesInput("CurveShot", input) then
			self.ChargingKind = nil
			self:_releaseShot("CurveShot")
		end
	end)
end

function PlayerController:update(dt: number)
	local char = self.Character
	local hum = self.Humanoid
	local root = self.Root
	if not char or not hum or not root or not root.Parent then
		return
	end

	local now = os.clock()
	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	local hasBall = self:_hasPossession(ball)
	local moveDir, steerX = self:_getMoveInput()

	-- 1. Action & recovery state transitions
	if self.State == "Action" then
		if now >= self.StateEndTime then
			self.State = "Free"
			self:_setAnim("Idle", 0)
		end
	elseif self.State == "Slide" then
		local remain = math.max(0, self.StateEndTime - now)
		local ratio = math.clamp(remain / Config.Actions.SlideTackle.SlideDuration, 0.25, 1)
		local slideVel = self.SlideDir * (Config.Actions.SlideTackle.SlideSpeed * ratio)
		hum:Move(Vector3.zero, false)
		root.AssemblyLinearVelocity = Vector3.new(slideVel.X, root.AssemblyLinearVelocity.Y, slideVel.Z)

		if (now - self.LastSlideFleckTime) >= 0.08 then
			self.LastSlideFleckTime = now
			self:_emitFootVFX("GrassFlecks", 5)
		end

		if now >= self.StateEndTime then
			self.State = "SlideFall"
			self.StateEndTime = now + Config.Actions.SlideTackle.FallDuration
			self:_setAnim("Fall", 0)
			self:_emitFootVFX("DustPuff", 8)
		end
	elseif self.State == "SlideFall" then
		hum:Move(Vector3.zero, false)
		root.AssemblyLinearVelocity = Vector3.new(
			root.AssemblyLinearVelocity.X * math.exp(-6 * dt),
			root.AssemblyLinearVelocity.Y,
			root.AssemblyLinearVelocity.Z * math.exp(-6 * dt)
		)
		if now >= self.StateEndTime then
			self.State = "StandUp"
			self.StateEndTime = now + Config.Actions.SlideTackle.StandUpDuration
			self:_setAnim("StandUp", 0)
		end
	elseif self.State == "Launched" then
		hum:Move(Vector3.zero, false)
		local grounded = (root.Position.Y <= 4.3 and root.AssemblyLinearVelocity.Y <= 2)
		if ((now - self.LaunchStartTime) > 0.22 and grounded) or now >= self.StateEndTime then
			self.State = "LandRoll"
			self.StateEndTime = now + Config.Actions.Launch.LandRollDuration
			self:_setAnim("LandRoll", 0)
			self:_emitFootVFX("DustPuff", 14)
		end
	elseif self.State == "LandRoll" then
		hum:Move(Vector3.zero, false)
		root.AssemblyLinearVelocity = Vector3.new(
			root.AssemblyLinearVelocity.X * math.exp(-7 * dt),
			root.AssemblyLinearVelocity.Y,
			root.AssemblyLinearVelocity.Z * math.exp(-7 * dt)
		)
		if now >= self.StateEndTime then
			self.State = "StandUp"
			self.StateEndTime = now + Config.Actions.Launch.StandUpDuration
			self:_setAnim("StandUp", 0)
		end
	elseif self.State == "StandUp" then
		hum:Move(Vector3.zero, false)
		self.CurrentVel = Vector3.zero
		if now >= self.StateEndTime then
			self.State = "Free"
			self.ActionCooldownUntil = now + 0.12
			self:_setAnim("Idle", 0)
		end
	end

	-- 2. Smooth football movement & sprint stamina
	local isSprinting = false
	local wantsSprint = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
	local isExhausted = now < self.ExhaustedUntil

	if self.State == "Free" then
		if wantsSprint and not isExhausted and moveDir.Magnitude > 0.1 and self.Stamina > 1 then
			isSprinting = true
			self.Stamina = math.max(0, self.Stamina - Config.Movement.StaminaDrainPerSec * dt)
			if self.Stamina <= 0.1 then
				self.ExhaustedUntil = now + Config.Movement.StaminaExhaustCooldown
				isSprinting = false
			end
		else
			self.Stamina = math.min(Config.Movement.MaxStamina, self.Stamina + Config.Movement.StaminaRegenPerSec * dt)
		end

		local targetSpeed = if isSprinting then Config.Movement.SprintSpeed else Config.Movement.WalkSpeed
		if hasBall then
			targetSpeed *= Config.Movement.DribbleSpeedMultiplier
		end
		if self.ChargingKind ~= nil then
			targetSpeed *= 0.74
		end

		local targetVel = moveDir * targetSpeed
		local rate = if moveDir.Magnitude > 0.1 then Config.Movement.Acceleration else Config.Movement.Deceleration
		local diff = targetVel - self.CurrentVel
		local maxStep = rate * dt
		if diff.Magnitude <= maxStep then
			self.CurrentVel = targetVel
		else
			self.CurrentVel += diff.Unit * maxStep
		end

		local speed = self.CurrentVel.Magnitude
		if speed > 0.3 then
			hum.WalkSpeed = speed
			hum:Move(self.CurrentVel.Unit, false)
			-- When charging a shot, face toward mouse aim; otherwise turn cleanly with movement
			local desiredFace = if self.ChargingKind ~= nil
				then self.CameraController:getPlanarForward()
				else self.CurrentVel.Unit
			self.FacingDir = ShotPhysics.flatUnit(
				self.FacingDir:Lerp(desiredFace, 1 - math.exp(-Config.Movement.TurnResponsiveness * dt))
			)
		else
			hum.WalkSpeed = Config.Movement.WalkSpeed
			hum:Move(Vector3.zero, false)
			if self.ChargingKind ~= nil or hasBall then
				-- Face cleanly toward mouse-look aim when dribbling or preparing a shot
				local camFwd = self.CameraController:getPlanarForward()
				self.FacingDir = ShotPhysics.flatUnit(self.FacingDir:Lerp(camFwd, 1 - math.exp(-12 * dt)))
			end
		end
	else
		self.Stamina = math.min(Config.Movement.MaxStamina, self.Stamina + (Config.Movement.StaminaRegenPerSec * 0.5) * dt)
		if self.State == "Action" then
			self.CurrentVel *= math.exp(-6 * dt)
			if self.CurrentVel.Magnitude > 0.5 then
				hum.WalkSpeed = self.CurrentVel.Magnitude
				hum:Move(self.CurrentVel.Unit, false)
			else
				hum:Move(Vector3.zero, false)
			end
		end
	end

	local pos = root.Position
	local lookCF = CFrame.lookAt(pos, pos + self.FacingDir)
	root.CFrame = CFrame.new(pos) * lookCF.Rotation

	-- 3. Sync procedural animation parameters
	local moveSpeed = if self.State == "Free" then self.CurrentVel.Magnitude else 0
	local chargeAlpha = 0
	if self.ChargingKind ~= nil then
		chargeAlpha = math.clamp((now - self.ChargeStartTime) / 0.55, 0, 1)
	end
	local curveBias = if self.ChargingKind == "CurveShot" then (if steerX ~= 0 then steerX else 1) else 0

	char:SetAttribute("MoveSpeed", moveSpeed)
	char:SetAttribute("IsSprinting", isSprinting)
	char:SetAttribute("ChargeAlpha", chargeAlpha)
	char:SetAttribute("CurveBias", curveBias)

	if (now - self.LastSyncTime) >= 0.08 then
		self.LastSyncTime = now
		self.Remotes.StateSync:FireServer({
			moveSpeed = moveSpeed,
			isSprinting = isSprinting,
			chargeAlpha = chargeAlpha,
			curveBias = curveBias,
		})
	end

	-- 4. Update HUD meters, possession ring, ball shadow, and solid white trajectory tracer
	local aerialOption = if self.State == "Free" then self:_getAerialOption(ball) else nil
	self.HUD:updateMeters(
		self.Stamina / Config.Movement.MaxStamina,
		isExhausted,
		chargeAlpha,
		self.ChargingKind == "CurveShot",
		aerialOption,
		hasBall
	)

	if ball then
		-- Ground shadow & subtle possession ring
		local h = math.max(0, ball.Position.Y - Config.Ball.Radius)
		local ringScale = math.clamp(2.6 + h * 0.16, 2.4, 5.4)
		self.BallShadow.Size = Vector3.new(0.06, ringScale, ringScale)
		self.BallShadow.CFrame = CFrame.new(ball.Position.X, 0.04, ball.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
		self.BallShadow.Color = if aerialOption == "BicycleKick"
			then Color3.fromRGB(249, 115, 22)
			elseif aerialOption == "Volley" then Color3.fromRGB(250, 204, 21)
			else Color3.fromRGB(20, 32, 46)
		self.BallShadow.Transparency = if hasBall then 1 elseif aerialOption then 0.22 else math.clamp(0.45 + h * 0.03, 0.45, 0.82)

		if hasBall then
			local pulse = 3.5 + math.sin(now * 6) * 0.18
			self.PossessionRing.Size = Vector3.new(0.05, pulse, pulse)
			self.PossessionRing.CFrame = CFrame.new(ball.Position.X, 0.06, ball.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
			self.PossessionRing.Transparency = 0.28
		else
			self.PossessionRing.Transparency = 1
		end

		-- Solid white opaque trajectory tracer before a shot (disappears promptly after shot)
		local canShootBall = hasBall or (ball.Position - root.Position).Magnitude <= Config.Actions.CurveShot.Range
		if self.ChargingKind ~= nil and self.State == "Free" and canShootBall then
			local camAim = self.CameraController:getAimDirection()
			local flatAim = ShotPhysics.flatUnit(camAim)
			local launchOrigin = if hasBall
				then Vector3.new(root.Position.X + flatAim.X * 2.8, Config.Ball.Radius + 0.06, root.Position.Z + flatAim.Z * 2.8)
				else ball.Position

			local curveSign = steerX
			if curveSign == 0 then
				curveSign = if ball.Position.X >= 0 then -1 else 1
			end

			local vel, spin = ShotPhysics.computeShot(camAim, chargeAlpha, self.ChargingKind, curveSign)
			self:_updateTracer(launchOrigin, vel, spin)
		else
			self:_hideTracer()
		end
	else
		self:_hideTracer()
	end
end

return PlayerController
