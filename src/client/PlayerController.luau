--!strict
-- Agile arcade football player movement with snappy 180-degree pivots,
-- stamina/sprint, zero-lag leading-foot ball possession, Q/E curve toggles,
-- LMB+RMB Power Shot, widening frosted-glass trajectory cone reflecting live
-- power-scaled ShotError, dynamic camera framing, skills, tackles, and recovery.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local InputConfig = require(ReplicatedStorage.Shared.InputConfig)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local PlayerController = {}
PlayerController.__index = PlayerController

local function rotateYawToward(currentDir: Vector3, targetDir: Vector3, rate: number, dt: number): Vector3
	local curYaw = math.atan2(currentDir.X, currentDir.Z)
	local tgtYaw = math.atan2(targetDir.X, targetDir.Z)
	local diff = tgtYaw - curYaw
	while diff > math.pi do
		diff -= math.pi * 2
	end
	while diff < -math.pi do
		diff += math.pi * 2
	end
	local alpha = 1 - math.exp(-rate * dt)
	local nextYaw = curYaw + diff * alpha
	return Vector3.new(math.sin(nextYaw), 0, math.cos(nextYaw))
end

type TracerRig = {
	Cores: { Part },
	LeftEdges: { Part },
	RightEdges: { Part },
	TipDisc: Part,
}

local function createClientVisuals(): (Part, Part, TracerRig)
	local existing = Workspace:FindFirstChild("ClientIndicators")
	if existing then
		existing:Destroy()
	end
	local container = Instance.new("Folder")
	container.Name = "ClientIndicators"
	container.Parent = Workspace

	local shadow = Instance.new("Part")
	shadow.Name = "BallGroundRing"
	shadow.Shape = Enum.PartType.Cylinder
	shadow.Size = Vector3.new(0.05, 1.9, 1.9)
	shadow.Anchored = true
	shadow.CanCollide = false
	shadow.CanQuery = false
	shadow.CanTouch = false
	shadow.CastShadow = false
	shadow.Material = Enum.Material.SmoothPlastic
	shadow.Color = Color3.fromRGB(24, 34, 44)
	shadow.Transparency = 0.62
	shadow.Parent = container

	local possRing = Instance.new("Part")
	possRing.Name = "PossessionRing"
	possRing.Shape = Enum.PartType.Cylinder
	possRing.Size = Vector3.new(0.04, 2.5, 2.5)
	possRing.Anchored = true
	possRing.CanCollide = false
	possRing.CanQuery = false
	possRing.CanTouch = false
	possRing.CastShadow = false
	possRing.Material = Enum.Material.SmoothPlastic
	possRing.Color = Color3.fromRGB(238, 244, 250)
	possRing.Transparency = 1
	possRing.Parent = container

	-- Wide, frosted-glass trajectory cone with crisp opaque edge boundary rails
	local tracerFolder = Instance.new("Folder")
	tracerFolder.Name = "ShotTracer"
	tracerFolder.Parent = container

	local segCount = Config.Tracer.SegmentCount
	local baseW = Config.Tracer.BaseWidth
	local ribH = Config.Tracer.RibbonHeight
	local edgeT = Config.Tracer.EdgeThickness
	local glassTrans = Config.Tracer.GlassTransparency

	local cores: { Part } = table.create(segCount)
	local leftEdges: { Part } = table.create(segCount)
	local rightEdges: { Part } = table.create(segCount)
	local hiddenCF = CFrame.new(0, -100, 0)

	for i = 1, segCount do
		local core = Instance.new("Part")
		core.Name = "TracerCore_" .. tostring(i)
		core.Size = Vector3.new(baseW, ribH, 1)
		core.Anchored = true
		core.CanCollide = false
		core.CanQuery = false
		core.CanTouch = false
		core.CastShadow = false
		core.Material = Enum.Material.Glass
		core.Color = Color3.fromRGB(238, 246, 255)
		core.Transparency = glassTrans
		core.TopSurface = Enum.SurfaceType.Smooth
		core.BottomSurface = Enum.SurfaceType.Smooth
		core.CFrame = hiddenCF
		core.Parent = tracerFolder
		cores[i] = core

		local leftE = Instance.new("Part")
		leftE.Name = "TracerEdgeL_" .. tostring(i)
		leftE.Shape = Enum.PartType.Cylinder
		leftE.Size = Vector3.new(1, edgeT, edgeT)
		leftE.Anchored = true
		leftE.CanCollide = false
		leftE.CanQuery = false
		leftE.CanTouch = false
		leftE.CastShadow = false
		leftE.Material = Enum.Material.SmoothPlastic
		leftE.Color = Color3.fromRGB(255, 255, 255)
		leftE.Transparency = 0
		leftE.CFrame = hiddenCF
		leftE.Parent = tracerFolder
		leftEdges[i] = leftE

		local rightE = Instance.new("Part")
		rightE.Name = "TracerEdgeR_" .. tostring(i)
		rightE.Shape = Enum.PartType.Cylinder
		rightE.Size = Vector3.new(1, edgeT, edgeT)
		rightE.Anchored = true
		rightE.CanCollide = false
		rightE.CanQuery = false
		rightE.CanTouch = false
		rightE.CastShadow = false
		rightE.Material = Enum.Material.SmoothPlastic
		rightE.Color = Color3.fromRGB(255, 255, 255)
		rightE.Transparency = 0
		rightE.CFrame = hiddenCF
		rightE.Parent = tracerFolder
		rightEdges[i] = rightE
	end

	-- Frosted-glass end spread disc showing exact error width at preview tip
	local tipDisc = Instance.new("Part")
	tipDisc.Name = "TracerTip"
	tipDisc.Shape = Enum.PartType.Cylinder
	tipDisc.Size = Vector3.new(ribH * 1.15, baseW, baseW)
	tipDisc.Anchored = true
	tipDisc.CanCollide = false
	tipDisc.CanQuery = false
	tipDisc.CanTouch = false
	tipDisc.CastShadow = false
	tipDisc.Material = Enum.Material.Glass
	tipDisc.Color = Color3.fromRGB(246, 250, 255)
	tipDisc.Transparency = math.max(0.14, glassTrans - 0.06)
	tipDisc.CFrame = hiddenCF
	tipDisc.Parent = tracerFolder

	return shadow, possRing, {
		Cores = cores,
		LeftEdges = leftEdges,
		RightEdges = rightEdges,
		TipDisc = tipDisc,
	}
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

	self.State = "Free"
	self.StateEndTime = 0
	self.ActionCooldownUntil = 0
	self.SlideDir = Vector3.new(0, 0, -1)
	self.LaunchStartTime = 0
	self.LastSlideFleckTime = 0

	self.CurveMode = "Off"
	self.IsChargingShot = false
	self.IsPowerShot = false
	self.LmbDown = false
	self.RmbDown = false
	self.LastRmbDownTime = 0
	self.ChargeStartTime = 0
	self.LocalReleaseLockUntil = 0
	self.DribblePhase = 0
	self.LastSyncTime = 0
	self.TracerVisible = false

	local shadow, possRing, tracerRig = createClientVisuals()
	self.BallShadow = shadow
	self.PossessionRing = possRing
	self.TracerRig = tracerRig

	self.HUD:updateCurveMode(self.CurveMode)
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
	self:resetLocalState()
end

function PlayerController:resetLocalState()
	self.CurrentVel = Vector3.zero
	self.FacingDir = Vector3.new(0, 0, -1)
	self.State = "Free"
	self.IsChargingShot = false
	self.IsPowerShot = false
	self.Stamina = Config.Movement.MaxStamina
	self.ExhaustedUntil = 0
	self:_setCurveMode("Off")
	self:_hideTracer()
end

function PlayerController:_getCurveSign(): number
	if self.CurveMode == "Left" then
		return -1
	elseif self.CurveMode == "Right" then
		return 1
	end
	return 0
end

function PlayerController:_setCurveMode(mode: string)
	self.CurveMode = mode
	self.HUD:updateCurveMode(mode)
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
	local rig = self.TracerRig
	for i = 1, #rig.Cores do
		rig.Cores[i].CFrame = hiddenCF
		rig.LeftEdges[i].CFrame = hiddenCF
		rig.RightEdges[i].CFrame = hiddenCF
	end
	rig.TipDisc.CFrame = hiddenCF
end

-- Renders the wide frosted-glass ribbon whose width flares outward with both
-- distance and live power-scaled ShotError angle!
function PlayerController:_updateTracer(
	origin: Vector3,
	velocity: Vector3,
	spin: Vector3,
	errorRad: number,
	shotKind: string
)
	self.TracerVisible = true
	local rig = self.TracerRig
	local segCount = #rig.Cores
	local points = ShotPhysics.sampleTrajectory(
		origin,
		velocity,
		spin,
		Config.Tracer.PreviewDuration,
		segCount
	)

	local baseW = Config.Tracer.BaseWidth
	local ribH = Config.Tracer.RibbonHeight
	local edgeT = Config.Tracer.EdgeThickness
	local tanErr = math.tan(errorRad)

	-- Clean frosted-glass tint reflecting shot mode
	local glassColor = if shotKind == "PowerShot"
		then Color3.fromRGB(255, 224, 186)
		elseif shotKind == "CurveShot" then Color3.fromRGB(204, 236, 255)
		else Color3.fromRGB(238, 246, 255)
	local edgeColor = if shotKind == "PowerShot"
		then Color3.fromRGB(255, 210, 148)
		elseif shotKind == "CurveShot" then Color3.fromRGB(220, 244, 255)
		else Color3.fromRGB(255, 255, 255)

	-- Precompute cumulative arc distance & left/right boundary points at every node
	local leftPts: { Vector3 } = table.create(segCount + 1)
	local rightPts: { Vector3 } = table.create(segCount + 1)
	local widths: { number } = table.create(segCount + 1)

	local accumDist = 0
	for i = 1, segCount + 1 do
		if i > 1 then
			accumDist += (points[i] - points[i - 1]).Magnitude
		end

		local tangent: Vector3
		if i == 1 then
			tangent = points[2] - points[1]
		elseif i == segCount + 1 then
			tangent = points[i] - points[i - 1]
		else
			tangent = points[i + 1] - points[i - 1]
		end
		if tangent.Magnitude < 0.001 then
			tangent = Vector3.new(0, 0, -1)
		else
			tangent = tangent.Unit
		end

		local sideVec = tangent:Cross(Vector3.yAxis)
		if sideVec.Magnitude < 0.01 then
			sideVec = Vector3.new(1, 0, 0)
		else
			sideVec = sideVec.Unit
		end

		-- Exact cone half-width: starts wide at base and spreads wider with power/error!
		local halfW = (baseW * 0.5) + accumDist * tanErr
		widths[i] = halfW * 2
		leftPts[i] = points[i] - sideVec * halfW
		rightPts[i] = points[i] + sideVec * halfW
	end

	-- Position each frosted-glass ribbon slab + left/right opaque boundary rails
	for i = 1, segCount do
		local p0 = points[i]
		local p1 = points[i + 1]
		local delta = p1 - p0
		local len = delta.Magnitude

		local core = rig.Cores[i]
		local leftE = rig.LeftEdges[i]
		local rightE = rig.RightEdges[i]

		if len > 0.04 then
			local mid = (p0 + p1) * 0.5
			local segWidth = (widths[i] + widths[i + 1]) * 0.5

			core.Color = glassColor
			core.Size = Vector3.new(segWidth, ribH, len + 0.16)
			core.CFrame = CFrame.lookAt(mid, p1, Vector3.yAxis)

			local lDelta = leftPts[i + 1] - leftPts[i]
			if lDelta.Magnitude > 0.04 then
				local lMid = (leftPts[i] + leftPts[i + 1]) * 0.5
				leftE.Color = edgeColor
				leftE.Size = Vector3.new(lDelta.Magnitude + 0.12, edgeT, edgeT)
				leftE.CFrame = CFrame.lookAt(lMid, leftPts[i + 1]) * CFrame.Angles(0, math.rad(90), 0)
			else
				leftE.CFrame = CFrame.new(0, -100, 0)
			end

			local rDelta = rightPts[i + 1] - rightPts[i]
			if rDelta.Magnitude > 0.04 then
				local rMid = (rightPts[i] + rightPts[i + 1]) * 0.5
				rightE.Color = edgeColor
				rightE.Size = Vector3.new(rDelta.Magnitude + 0.12, edgeT, edgeT)
				rightE.CFrame = CFrame.lookAt(rMid, rightPts[i + 1]) * CFrame.Angles(0, math.rad(90), 0)
			else
				rightE.CFrame = CFrame.new(0, -100, 0)
			end
		else
			core.CFrame = CFrame.new(0, -100, 0)
			leftE.CFrame = CFrame.new(0, -100, 0)
			rightE.CFrame = CFrame.new(0, -100, 0)
		end
	end

	-- Position glass spread disc at the preview endpoint matching exact error diameter
	local endPt = points[segCount + 1]
	local prevPt = points[segCount]
	local endWidth = widths[segCount + 1]
	rig.TipDisc.Color = glassColor
	rig.TipDisc.Size = Vector3.new(ribH * 1.25, endWidth, endWidth)
	local endLook = CFrame.lookAt(endPt, endPt + (endPt - prevPt), Vector3.yAxis)
	rig.TipDisc.CFrame = endLook * CFrame.Angles(0, 0, math.rad(90))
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

	local fwd = self.CameraController:getPlanarForward()
	local right = self.CameraController:getPlanarRight()
	local worldDir = right * x + fwd * z
	if worldDir.Magnitude < 0.01 then
		return Vector3.zero, x
	end
	return worldDir.Unit, x
end

function PlayerController:_hasPossession(ball: BasePart?): boolean
	if not ball or os.clock() < self.LocalReleaseLockUntil then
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
	local overhead = (forwardDot <= 0.35) or (facingGoalDot <= -0.15) or (ballY >= 5.6 and flatDist <= 6.2)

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

	self.IsChargingShot = false
	self.IsPowerShot = false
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

function PlayerController:_releaseShot()
	self:_hideTracer()

	local isPower = self.IsPowerShot
	self.IsChargingShot = false
	self.IsPowerShot = false

	if not self.Root or self.State ~= "Free" then
		return
	end
	local now = os.clock()
	if now < self.ActionCooldownUntil then
		return
	end

	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	local chargeDuration = math.clamp((now - self.ChargeStartTime) / 0.52, 0, 1)
	local camAimDir = self.CameraController:getAimDirection()
	local flatAim = ShotPhysics.flatUnit(camAimDir)
	local curveSign = self:_getCurveSign()

	self.FacingDir = flatAim

	local aerial = self:_getAerialOption(ball)
	if aerial == "BicycleKick" then
		self.State = "Action"
		self.StateEndTime = now + Config.Actions.BicycleKick.RecoveryTime
		self.ActionCooldownUntil = self.StateEndTime
		self.Root.AssemblyLinearVelocity = Vector3.new(0, 18, 0)
		self:_setAnim("BicycleKick", 0)
		self.CameraController:pulseShotLinger(0, true)
		self.Remotes.Action:FireServer("Shoot", {
			aimDir = camAimDir,
			charge = math.max(chargeDuration, 0.72),
			curveSign = 0,
			isPowerShot = false,
		})
		self:_setCurveMode("Off")
		return
	elseif aerial == "Volley" then
		self.State = "Action"
		self.StateEndTime = now + Config.Actions.Volley.RecoveryTime
		self.ActionCooldownUntil = self.StateEndTime
		self.Root.AssemblyLinearVelocity = Vector3.new(self.CurrentVel.X * 0.4, 13, self.CurrentVel.Z * 0.4)
		self:_setAnim("Volley", 0)
		self.CameraController:pulseShotLinger(0, false)
		self.Remotes.Action:FireServer("Shoot", {
			aimDir = camAimDir,
			charge = chargeDuration,
			curveSign = 0,
			isPowerShot = false,
		})
		self:_setCurveMode("Off")
		return
	end

	local launchOrigin = ShotPhysics.computeLaunchOrigin(self.Root.Position, camAimDir)
	self.LocalReleaseLockUntil = now + 0.34
	self.CameraController:pulseShotLinger(curveSign, isPower)

	if isPower then
		self.State = "Action"
		self.StateEndTime = now + 0.38
		self.ActionCooldownUntil = now + Config.Actions.PowerShot.Cooldown
		self:_setAnim("PowerShot", 0)
		self:_emitFootVFX("GrassFlecks", 10)
	elseif curveSign ~= 0 then
		self.State = "Action"
		self.StateEndTime = now + 0.34
		self.ActionCooldownUntil = now + Config.Actions.CurveShot.Cooldown
		self:_setAnim("CurveShot", curveSign)
	else
		self.State = "Action"
		self.StateEndTime = now + 0.28
		self.ActionCooldownUntil = now + Config.Actions.NormalShot.Cooldown
		self:_setAnim("NormalShot", 0)
	end

	self.Remotes.Action:FireServer("Shoot", {
		aimDir = camAimDir,
		charge = chargeDuration,
		curveSign = curveSign,
		isPowerShot = isPower,
		launchOrigin = launchOrigin,
	})

	if self.CurveMode ~= "Off" then
		self:_setCurveMode("Off")
	end
end

function PlayerController:_bindInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end

		if InputConfig.matchesInput("CurveLeftToggle", input) then
			self:_setCurveMode(if self.CurveMode == "Left" then "Off" else "Left")
			return
		elseif InputConfig.matchesInput("CurveRightToggle", input) then
			self:_setCurveMode(if self.CurveMode == "Right" then "Off" else "Right")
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
			self:resetLocalState()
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
				self.LocalReleaseLockUntil = os.clock() + 0.5
				self.Remotes.Action:FireServer("TestLaunch", { aimDir = self.FacingDir })
				self:triggerLaunch(-self.FacingDir)
				self.HUD:showBanner("LAUNCHED! (RECOVERING)", "Miss")
			end
			return
		end

		local now = os.clock()

		if InputConfig.matchesInput("PowerShotMod", input) then
			self.RmbDown = true
			self.LastRmbDownTime = now
			if self.State == "Free" and self.IsChargingShot then
				self.IsPowerShot = true
			end
			return
		end

		if self.State ~= "Free" then
			return
		end

		if InputConfig.matchesInput("NormalShot", input) then
			self.LmbDown = true
			if now < self.ActionCooldownUntil then
				return
			end
			local ball = Workspace:FindFirstChild("Football") :: BasePart?
			local isPowerChord = self.RmbDown or ((now - self.LastRmbDownTime) <= 0.16)
			if self:_getAerialOption(ball) ~= nil then
				self.ChargeStartTime = now
				self.IsPowerShot = false
				self:_releaseShot()
			else
				self.IsChargingShot = true
				self.IsPowerShot = isPowerChord
				self.ChargeStartTime = now
			end
			return
		end

		if InputConfig.matchesInput("RainbowFlick", input) then
			if now < self.ActionCooldownUntil then
				return
			end
			local aimDir = self.CameraController:getPlanarForward()
			self.FacingDir = aimDir
			self.LocalReleaseLockUntil = now + 0.35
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
			self.IsChargingShot = false
			self.IsPowerShot = false
			self:_hideTracer()
			self.State = "Slide"
			self.StateEndTime = now + cfg.SlideDuration
			self.LastSlideFleckTime = now
			self:_setAnim("SlideTackle", 0)
			self:_emitFootVFX("GrassFlecks", 14)
			self.Remotes.Action:FireServer("SlideTackle", { aimDir = slideDir })
			return
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if InputConfig.matchesInput("NormalShot", input) then
			self.LmbDown = false
			if self.IsChargingShot then
				self:_releaseShot()
			end
		elseif InputConfig.matchesInput("PowerShotMod", input) then
			self.RmbDown = false
			if self.IsChargingShot and self.IsPowerShot then
				self:_releaseShot()
			end
		end
	end)
end

function PlayerController:_updatePossessedBall(dt: number, ball: BasePart, root: BasePart)
	local pSpeed = self.CurrentVel.Magnitude
	local leadDir = ShotPhysics.flatUnit(self.FacingDir)
	local rightDir = Vector3.new(-leadDir.Z, 0, leadDir.X)

	if pSpeed > 1.5 then
		self.DribblePhase += dt * (5.2 + pSpeed * 0.24)
	end

	local sideWeave = if pSpeed > 1.5
		then math.sin(self.DribblePhase) * 0.34 + 0.18
		else Config.Ball.FootSideOffset
	local forwardDist = Config.Ball.FootLeadForward + math.min(pSpeed * 0.015, 0.45)

	local halfW = (Config.Pitch.Width / 2) + 14.5
	local halfL = (Config.Pitch.Length / 2) + 16.5
	local targetX = math.clamp(root.Position.X + leadDir.X * forwardDist + rightDir.X * sideWeave, -halfW, halfW)
	local targetZ = math.clamp(root.Position.Z + leadDir.Z * forwardDist + rightDir.Z * sideWeave, -halfL, halfL)
	local targetPos = Vector3.new(targetX, Config.Ball.Radius + 0.02, targetZ)

	local followAlpha = 1 - math.exp(-36 * dt)
	local prevPos = ball.Position
	local nextPos = prevPos:Lerp(targetPos, followAlpha)
	local stepDelta = nextPos - prevPos
	local stepFlat = Vector3.new(stepDelta.X, 0, stepDelta.Z)

	local nextRot = ball.CFrame.Rotation
	if stepFlat.Magnitude > 0.002 then
		local rollAxis = Vector3.yAxis:Cross(stepFlat.Unit)
		local rollAngle = stepFlat.Magnitude / Config.Ball.Radius
		nextRot = CFrame.fromAxisAngle(rollAxis, rollAngle) * nextRot
	end

	ball.CFrame = CFrame.new(nextPos) * nextRot
	ball.AssemblyLinearVelocity = Vector3.new(self.CurrentVel.X, 0, self.CurrentVel.Z)
	if stepFlat.Magnitude > 0.002 and dt > 0.001 then
		local rollAxis = Vector3.yAxis:Cross(stepFlat.Unit)
		ball.AssemblyAngularVelocity = rollAxis * ((stepFlat.Magnitude / dt) / Config.Ball.Radius)
	else
		ball.AssemblyAngularVelocity = Vector3.zero
	end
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
	local moveDir = self:_getMoveInput()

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
		local grounded = (root.Position.Y <= 4.2 and root.AssemblyLinearVelocity.Y <= 2)
		if ((now - self.LaunchStartTime) > 0.22 and grounded) or now >= self.StateEndTime then
			self.State = "LandRoll"
			self.StateEndTime = now + Config.Actions.Launch.LandRollDuration
			self:_setAnim("LandRoll", 0)
			self:_emitFootVFX("DustPuff", 12)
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
		if self.IsChargingShot then
			targetSpeed *= 0.76
		end

		local targetVel = moveDir * targetSpeed
		local rate = Config.Movement.Deceleration

		if moveDir.Magnitude > 0.1 then
			local curSpeed = self.CurrentVel.Magnitude
			local turnDot = if curSpeed > 1.0 then self.CurrentVel.Unit:Dot(moveDir) else 1.0

			if curSpeed > 1.0 and turnDot < 0.55 then
				local cutSeverity = (0.55 - turnDot) / 1.55
				self.CurrentVel *= math.exp(-(16 + cutSeverity * 24) * dt)
			end

			rate = Config.Movement.Acceleration * (if turnDot < 0.25 then 2.2 else 1.0)
		end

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
			local desiredFace = if self.IsChargingShot
				then self.CameraController:getPlanarForward()
				elseif moveDir.Magnitude > 0.1 then moveDir
				else self.CurrentVel.Unit
			self.FacingDir = rotateYawToward(self.FacingDir, desiredFace, Config.Movement.TurnResponsiveness, dt)
		else
			hum.WalkSpeed = Config.Movement.WalkSpeed
			hum:Move(Vector3.zero, false)
			if self.IsChargingShot or hasBall then
				local camFwd = self.CameraController:getPlanarForward()
				self.FacingDir = rotateYawToward(self.FacingDir, camFwd, 20, dt)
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

	if hasBall and ball then
		self:_updatePossessedBall(dt, ball, root)
	end

	local moveSpeed = if self.State == "Free" then self.CurrentVel.Magnitude else 0
	local chargeAlpha = if self.IsChargingShot then math.clamp((now - self.ChargeStartTime) / 0.52, 0, 1) else 0
	local curveSign = self:_getCurveSign()

	self.CameraController:setShotPresentation(self.IsChargingShot, curveSign, self.IsPowerShot)

	char:SetAttribute("MoveSpeed", moveSpeed)
	char:SetAttribute("IsSprinting", isSprinting)
	char:SetAttribute("ChargeAlpha", chargeAlpha)
	char:SetAttribute("CurveBias", 0)

	if (now - self.LastSyncTime) >= 0.08 then
		self.LastSyncTime = now
		self.Remotes.StateSync:FireServer({
			moveSpeed = moveSpeed,
			isSprinting = isSprinting,
			chargeAlpha = chargeAlpha,
			curveBias = 0,
		})
	end

	local aerialOption = if self.State == "Free" then self:_getAerialOption(ball) else nil
	self.HUD:updateMeters(
		self.Stamina / Config.Movement.MaxStamina,
		isExhausted,
		chargeAlpha,
		curveSign ~= 0,
		self.IsPowerShot,
		aerialOption,
		hasBall
	)

	if ball then
		local h = math.max(0, ball.Position.Y - Config.Ball.Radius)
		local ringScale = math.clamp(1.9 + h * 0.15, 1.7, 4.4)
		self.BallShadow.Size = Vector3.new(0.05, ringScale, ringScale)
		self.BallShadow.CFrame = CFrame.new(ball.Position.X, 0.04, ball.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
		self.BallShadow.Color = if aerialOption == "BicycleKick"
			then Color3.fromRGB(224, 114, 42)
			elseif aerialOption == "Volley" then Color3.fromRGB(228, 184, 52)
			else Color3.fromRGB(24, 34, 44)
		self.BallShadow.Transparency = if hasBall then 1 elseif aerialOption then 0.30 else math.clamp(0.54 + h * 0.03, 0.54, 0.85)

		if hasBall then
			self.PossessionRing.Size = Vector3.new(0.04, 2.5, 2.5)
			self.PossessionRing.CFrame = CFrame.new(ball.Position.X, 0.05, ball.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
			self.PossessionRing.Transparency = 0.55
		else
			self.PossessionRing.Transparency = 1
		end

		local canShootBall = hasBall or (ball.Position - root.Position).Magnitude <= Config.Actions.PowerShot.Range
		if self.IsChargingShot and self.State == "Free" and canShootBall then
			local camAim = self.CameraController:getAimDirection()
			local launchOrigin = if hasBall
				then ShotPhysics.computeLaunchOrigin(root.Position, camAim)
				else ball.Position

			local shotKind = if self.IsPowerShot
				then "PowerShot"
				elseif curveSign ~= 0 then "CurveShot"
				else "NormalShot"
			local vel, spin = ShotPhysics.computeShot(camAim, chargeAlpha, shotKind, curveSign)
			local errorRad = ShotPhysics.computeErrorAngleRad(chargeAlpha, shotKind, moveSpeed)
			self:_updateTracer(launchOrigin, vel, spin, errorRad, shotKind)
		else
			self:_hideTracer()
		end
	else
		self:_hideTracer()
	end
end

return PlayerController
