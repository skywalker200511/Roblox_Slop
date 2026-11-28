--!strict
-- Responsive football player movement, stamina/sprint, aiming & ground visuals,
-- shot charging, rainbow flick, aerial volley / bicycle kick, standing & slide
-- tackles, safe launch reactions, and reliable recovery sequences.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local InputConfig = require(ReplicatedStorage.Shared.InputConfig)

local PlayerController = {}
PlayerController.__index = PlayerController

local function flatUnit(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 0.001 then
		return Vector3.new(0, 0, -1)
	end
	return f.Unit
end

local function createGroundIndicators(): (Part, Part)
	local folder = Workspace:FindFirstChild("ClientIndicators")
	if folder then
		folder:Destroy()
	end
	local container = Instance.new("Folder")
	container.Name = "ClientIndicators"
	container.Parent = Workspace

	-- Ball ground shadow/landing ring (makes aerial volley & bicycle height effortless to read)
	local shadow = Instance.new("Part")
	shadow.Name = "BallGroundRing"
	shadow.Shape = Enum.PartType.Cylinder
	shadow.Size = Vector3.new(0.06, 2.4, 2.4)
	shadow.Anchored = true
	shadow.CanCollide = false
	shadow.CanQuery = false
	shadow.CanTouch = false
	shadow.Material = Enum.Material.SmoothPlastic
	shadow.Color = Color3.fromRGB(15, 23, 42)
	shadow.Transparency = 0.45
	shadow.Parent = container

	-- Clean ground aim arrow shown while charging a shot or close to the ball
	local arrow = Instance.new("Part")
	arrow.Name = "AimIndicator"
	arrow.Size = Vector3.new(0.65, 0.06, 5.2)
	arrow.Anchored = true
	arrow.CanCollide = false
	arrow.CanQuery = false
	arrow.CanTouch = false
	arrow.Material = Enum.Material.Neon
	arrow.Color = Color3.fromRGB(250, 204, 21)
	arrow.Transparency = 0.25
	arrow.Parent = container

	return shadow, arrow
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

	-- Smooth locomotion state
	self.CurrentVel = Vector3.zero
	self.FacingDir = Vector3.new(0, 0, -1)
	self.Stamina = Config.Movement.MaxStamina
	self.ExhaustedUntil = 0

	-- Action state machine
	self.State = "Free" -- Free | Action | Slide | SlideFall | Launched | LandRoll | StandUp
	self.StateEndTime = 0
	self.ActionCooldownUntil = 0
	self.SlideDir = Vector3.new(0, 0, -1)
	self.LaunchStartTime = 0

	-- Shot charging state
	self.ChargingKind = nil :: string? -- "NormalShot" | "CurveShot" | nil
	self.ChargeStartTime = 0
	self.LastSyncTime = 0

	local shadow, arrow = createGroundIndicators()
	self.BallShadow = shadow
	self.AimArrow = arrow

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
		z -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then
		z += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		x -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		x += 1
	end

	local raw = Vector3.new(x, 0, z)
	if raw.Magnitude < 0.01 then
		return Vector3.zero, x
	end

	-- Camera-relative planar movement so WASD always matches the screen view
	local cam = Workspace.CurrentCamera
	if cam then
		local camFwd = flatUnit(cam.CFrame.LookVector)
		local camRight = flatUnit(cam.CFrame.RightVector)
		local worldDir = camRight * x + camFwd * (-z)
		if worldDir.Magnitude > 0.01 then
			return worldDir.Unit, x
		end
	end

	return raw.Unit, x
end

function PlayerController:_getAerialOption(ball: BasePart?): string?
	if not self.Root or not ball then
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

	local forward = flatUnit(self.FacingDir)
	local toBallFlat = Vector3.new(ballPos.X - self.Root.Position.X, 0, ballPos.Z - self.Root.Position.Z)
	local forwardDot = if toBallFlat.Magnitude > 0.25 then forward:Dot(toBallFlat.Unit) else 0
	local toGoal = flatUnit(Vector3.new(0, 0, Config.Goal.AwayGoalZ) - self.Root.Position)
	local facingGoalDot = forward:Dot(toGoal)

	local inBikeHeight = ballY >= bikeCfg.MinBallY and ballY <= bikeCfg.MaxBallY
	local inBikeRange = flatDist <= bikeCfg.Range
	local overhead = (forwardDot <= 0.35) or (facingGoalDot <= -0.15) or (ballY >= 5.6 and flatDist <= 5.5)

	if inBikeHeight and inBikeRange and overhead then
		return "BicycleKick"
	end
	if ballY >= volleyCfg.MinBallY and ballY <= volleyCfg.MaxBallY and flatDist <= volleyCfg.Range then
		return "Volley"
	end
	return nil
end

function PlayerController:_getAimDirection(ball: BasePart?): Vector3
	local moveDir = self:_getMoveInput()
	if moveDir.Magnitude > 0.1 then
		return moveDir
	end
	if self.FacingDir.Magnitude > 0.1 then
		return flatUnit(self.FacingDir)
	end
	if ball and self.Root then
		return flatUnit(ball.Position - self.Root.Position)
	end
	return Vector3.new(0, 0, -1)
end

function PlayerController:triggerLaunch(impulseDir: Vector3)
	if not self.Root or not self.Humanoid then
		return
	end
	if self.State == "Launched" or self.State == "LandRoll" then
		return
	end

	self.ChargingKind = nil
	self.State = "Launched"
	self.LaunchStartTime = os.clock()
	self.StateEndTime = self.LaunchStartTime + 1.3 -- Max airborne safety fallback

	local dir = flatUnit(impulseDir)
	self.CurrentVel = Vector3.zero
	self.Humanoid:Move(Vector3.zero, false)
	self.Root.AssemblyLinearVelocity = dir * Config.Actions.Launch.HorizontalSpeed
		+ Vector3.new(0, Config.Actions.Launch.UpwardSpeed, 0)
	self:_setAnim("Launched", 0)
end

function PlayerController:_releaseShot(kind: string)
	if not self.Root or self.State ~= "Free" then
		return
	end
	local now = os.clock()
	if now < self.ActionCooldownUntil then
		return
	end

	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	local chargeDuration = math.clamp((now - self.ChargeStartTime) / 0.55, 0, 1)
	local aimDir = self:_getAimDirection(ball)
	local _, steerX = self:_getMoveInput()

	-- Face the shot direction cleanly
	self.FacingDir = aimDir

	if kind == "NormalShot" then
		local aerial = self:_getAerialOption(ball)
		if aerial == "BicycleKick" then
			self.State = "Action"
			self.StateEndTime = now + Config.Actions.BicycleKick.RecoveryTime
			self.ActionCooldownUntil = self.StateEndTime
			-- Slight acrobatic upward hop for the overhead kick
			self.Root.AssemblyLinearVelocity = Vector3.new(0, 16, 0)
			self:_setAnim("BicycleKick", 0)
			self.Remotes.Action:FireServer("NormalShot", { aimDir = aimDir, charge = math.max(chargeDuration, 0.7) })
			return
		elseif aerial == "Volley" then
			self.State = "Action"
			self.StateEndTime = now + Config.Actions.Volley.RecoveryTime
			self.ActionCooldownUntil = self.StateEndTime
			self.Root.AssemblyLinearVelocity = Vector3.new(self.CurrentVel.X * 0.4, 12, self.CurrentVel.Z * 0.4)
			self:_setAnim("Volley", 0)
			self.Remotes.Action:FireServer("NormalShot", { aimDir = aimDir, charge = chargeDuration })
			return
		end

		self.State = "Action"
		self.StateEndTime = now + 0.30
		self.ActionCooldownUntil = now + Config.Actions.NormalShot.Cooldown
		self:_setAnim("NormalShot", 0)
		self.Remotes.Action:FireServer("NormalShot", { aimDir = aimDir, charge = chargeDuration })
	elseif kind == "CurveShot" then
		local curveSign = steerX
		if curveSign == 0 and ball then
			curveSign = if ball.Position.X >= 0 then -1 else 1
		end
		self.State = "Action"
		self.StateEndTime = now + 0.38
		self.ActionCooldownUntil = now + Config.Actions.CurveShot.Cooldown
		self:_setAnim("CurveShot", curveSign)
		self.Remotes.Action:FireServer("CurveShot", {
			aimDir = aimDir,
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

		-- Utility & Goalkeeper Test controls (always responsive)
		if InputConfig.matchesInput("ToggleHelp", input) then
			self.HUD:toggleHelp()
			return
		elseif InputConfig.matchesInput("ToggleCamera", input) then
			local mode = self.CameraController:toggleMode()
			self.HUD:showBanner("CAMERA: " .. string.upper(mode), "Info")
			return
		elseif InputConfig.matchesInput("ResetPlay", input) then
			self.State = "Free"
			self.ChargingKind = nil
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

		-- Test Launch reaction (works when Free or Action)
		if InputConfig.matchesInput("TestLaunch", input) then
			if self.State == "Free" or self.State == "Action" then
				self:triggerLaunch(-self.FacingDir)
				self.HUD:showBanner("LAUNCHED! (RECOVERING)", "Miss")
			end
			return
		end

		-- All remaining actions require Free movement state
		if self.State ~= "Free" then
			return
		end
		local now = os.clock()

		-- Normal Shot / Airborne Volley / Bicycle Kick
		if InputConfig.matchesInput("NormalShot", input) then
			if now < self.ActionCooldownUntil then
				return
			end
			local ball = Workspace:FindFirstChild("Football") :: BasePart?
			-- Fire aerial kicks immediately on press for crisp timing!
			if self:_getAerialOption(ball) ~= nil then
				self.ChargeStartTime = now
				self:_releaseShot("NormalShot")
			else
				self.ChargingKind = "NormalShot"
				self.ChargeStartTime = now
			end
			return
		end

		-- Curve Shot
		if InputConfig.matchesInput("CurveShot", input) then
			if now < self.ActionCooldownUntil then
				return
			end
			self.ChargingKind = "CurveShot"
			self.ChargeStartTime = now
			return
		end

		-- Rainbow Flick
		if InputConfig.matchesInput("RainbowFlick", input) then
			if now < self.ActionCooldownUntil then
				return
			end
			local ball = Workspace:FindFirstChild("Football") :: BasePart?
			local aimDir = self:_getAimDirection(ball)
			self.FacingDir = aimDir
			self.State = "Action"
			self.StateEndTime = now + 0.36
			self.ActionCooldownUntil = now + Config.Actions.RainbowFlick.Cooldown
			self:_setAnim("RainbowFlick", 0)
			self.Remotes.Action:FireServer("RainbowFlick", { aimDir = aimDir })
			return
		end

		-- Standing Tackle / Poke
		if InputConfig.matchesInput("StandingTackle", input) then
			if now < self.ActionCooldownUntil then
				return
			end
			local cfg = Config.Actions.StandingTackle
			local aimDir = self:_getAimDirection(nil)
			self.FacingDir = aimDir
			self.State = "Action"
			self.StateEndTime = now + cfg.ActiveTime + cfg.RecoveryTime
			self.ActionCooldownUntil = self.StateEndTime
			self.Root.AssemblyLinearVelocity = aimDir * cfg.LungeSpeed + Vector3.new(0, self.Root.AssemblyLinearVelocity.Y, 0)
			self:_setAnim("StandingTackle", 0)
			self.Remotes.Action:FireServer("StandingTackle", { aimDir = aimDir })
			return
		end

		-- Slide Tackle
		if InputConfig.matchesInput("SlideTackle", input) then
			if now < self.ActionCooldownUntil then
				return
			end
			local cfg = Config.Actions.SlideTackle
			local aimDir = self:_getAimDirection(nil)
			self.FacingDir = aimDir
			self.SlideDir = aimDir
			self.ChargingKind = nil
			self.State = "Slide"
			self.StateEndTime = now + cfg.SlideDuration
			self:_setAnim("SlideTackle", 0)
			self.Remotes.Action:FireServer("SlideTackle", { aimDir = aimDir })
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
	local moveDir, steerX = self:_getMoveInput()

	-- 1. Update state machine transitions (slide -> fall -> stand-up, launch -> land roll -> stand-up)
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

		if now >= self.StateEndTime then
			self.State = "SlideFall"
			self.StateEndTime = now + Config.Actions.SlideTackle.FallDuration
			self:_setAnim("Fall", 0)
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
		local grounded = (root.Position.Y <= 3.7 and root.AssemblyLinearVelocity.Y <= 2)
		if ((now - self.LaunchStartTime) > 0.22 and grounded) or now >= self.StateEndTime then
			self.State = "LandRoll"
			self.StateEndTime = now + Config.Actions.Launch.LandRollDuration
			self:_setAnim("LandRoll", 0)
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

	-- 2. Responsive football movement & sprint stamina (when Free or finishing non-locked Action)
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

		local nearBall = ball ~= nil and (ball.Position - root.Position).Magnitude <= (Config.Ball.DribbleRange + 1.0)
		local targetSpeed = if isSprinting then Config.Movement.SprintSpeed else Config.Movement.WalkSpeed
		if nearBall then
			targetSpeed *= Config.Movement.DribbleSpeedMultiplier
		end
		if self.ChargingKind ~= nil then
			targetSpeed *= 0.72 -- Slight planted footing while charging shot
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
			self.FacingDir = flatUnit(self.FacingDir:Lerp(self.CurrentVel.Unit, 1 - math.exp(-Config.Movement.TurnResponsiveness * dt)))
		else
			hum.WalkSpeed = Config.Movement.WalkSpeed
			hum:Move(Vector3.zero, false)
			-- When standing close to the ball, gently orient toward it so aiming feels natural
			if ball and (ball.Position - root.Position).Magnitude < 12 then
				local toBall = flatUnit(ball.Position - root.Position)
				self.FacingDir = flatUnit(self.FacingDir:Lerp(toBall, 1 - math.exp(-8 * dt)))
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

	-- Apply crisp yaw orientation to HumanoidRootPart without interfering with vertical position
	local pos = root.Position
	local lookCF = CFrame.lookAt(pos, pos + self.FacingDir)
	root.CFrame = CFrame.new(pos) * lookCF.Rotation

	-- 3. Update local attributes + lightweight server sync for procedural animator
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

	if (now - self.LastSyncTime) >= 0.1 then
		self.LastSyncTime = now
		self.Remotes.StateSync:FireServer({
			moveSpeed = moveSpeed,
			isSprinting = isSprinting,
			chargeAlpha = chargeAlpha,
			curveBias = curveBias,
		})
	end

	-- 4. Update HUD meters and ground indicators (ball shadow ring & shot aim arrow)
	local aerialOption = if self.State == "Free" then self:_getAerialOption(ball) else nil
	self.HUD:updateMeters(
		self.Stamina / Config.Movement.MaxStamina,
		isExhausted,
		chargeAlpha,
		self.ChargingKind == "CurveShot",
		aerialOption
	)

	if ball then
		local h = math.max(0, ball.Position.Y - Config.Ball.Radius)
		local ringScale = math.clamp(2.4 + h * 0.18, 2.2, 5.2)
		self.BallShadow.Size = Vector3.new(0.06, ringScale, ringScale)
		self.BallShadow.CFrame = CFrame.new(ball.Position.X, 0.05, ball.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
		self.BallShadow.Color = if aerialOption == "BicycleKick"
			then Color3.fromRGB(249, 115, 22)
			elseif aerialOption == "Volley" then Color3.fromRGB(250, 204, 21)
			else Color3.fromRGB(15, 23, 42)
		self.BallShadow.Transparency = if aerialOption then 0.2 else math.clamp(0.42 + h * 0.03, 0.42, 0.8)

		local distToBall = (ball.Position - root.Position).Magnitude
		if self.ChargingKind ~= nil or distToBall <= 8.5 then
			local aimDir = self:_getAimDirection(ball)
			local arrowLen = 4.2 + chargeAlpha * 5.0
			local origin = Vector3.new(ball.Position.X, 0.07, ball.Position.Z)
			local yawBias = if self.ChargingKind == "CurveShot" then math.rad(-curveBias * 14) else 0
			local arrowDir = (CFrame.Angles(0, yawBias, 0):VectorToWorldSpace(aimDir)).Unit
			self.AimArrow.Size = Vector3.new(0.55, 0.06, arrowLen)
			self.AimArrow.CFrame = CFrame.lookAt(origin + arrowDir * (arrowLen * 0.5 + 1.4), origin + arrowDir * (arrowLen + 2.4))
			self.AimArrow.Color = if self.ChargingKind == "CurveShot"
				then Color3.fromRGB(56, 206, 255)
				elseif aerialOption == "BicycleKick" then Color3.fromRGB(255, 112, 42)
				else Color3.fromRGB(250, 204, 21)
			self.AimArrow.Transparency = if self.ChargingKind ~= nil then 0.18 else 0.55
		else
			self.AimArrow.Transparency = 1
		end
	end
end

return PlayerController
