--!strict
-- Section 3 & 4: Grounded Bipedal Active-Ragdoll Physics Locomotion +
-- Ragdoll-Foot-Driven Ball Dribbling:
-- - Real gravity, velocity, and dual-foot raycasted leg suspension springs
--   (`BipedalDriveForce`) hold the character standing physically on two feet.
-- - Springy `BipedalUprightAlign` adds physical forward lean on sprint, braking
--   tilt-back, banking into turns, subtle footstep rock, landing knee squash,
--   and seamless limp knockdown -> physical stand-up push-off recovery.
-- - Ragdoll-foot-driven dribbling: reads live physical world positions and swing
--   velocities of `LeftFoot` and `RightFoot` so each stride physically taps,
--   rolls, and nudges the ball ahead with real turf rolling momentum—and guides
--   the ball directly off the live working cleat during Ball Roll (X) & Elastico (C).
-- - Shots launch from the ball's live foot-driven position so strikes right out
--   of dribbles and skill moves connect cleanly without magnetic snapping.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ActiveRagdollRig = require(ReplicatedStorage.Shared.ActiveRagdollRig)
local Config = require(ReplicatedStorage.Shared.Config)
local InputConfig = require(ReplicatedStorage.Shared.InputConfig)
local RagdollUtil = require(ReplicatedStorage.Shared.RagdollUtil)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local PlayerController = {}
PlayerController.__index = PlayerController

local STANDING_GROUND_Y = 3.60
local PRACTICE_ARENA_Z = -1400

type PendingFirstTimeShot = {
	ChargeAlpha: number,
	CurveSign: number,
	IsPower: boolean,
	ExpiresAt: number,
}

type ActiveSkillState = {
	Name: string, -- "BallRoll" | "Elastico"
	Side: number, -- -1 = left, +1 = right
	StartTime: number,
	Duration: number,
	ForwardDir: Vector3,
	RightDir: Vector3,
	SnapEmitted: boolean,
}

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

local function computeChargeTrajectoryColor(chargeAlpha: number, isPowerShot: boolean): Color3
	local t = math.clamp(chargeAlpha, 0, 1)
	if isPowerShot then
		t = math.clamp(t * 0.65 + 0.35, 0, 1)
	end

	local lowCol = Color3.fromRGB(72, 224, 255)
	local midCol = Color3.fromRGB(255, 208, 56)
	local highCol = Color3.fromRGB(255, 68, 48)

	if t < 0.5 then
		return lowCol:Lerp(midCol, t * 2)
	else
		return midCol:Lerp(highCol, (t - 0.5) * 2)
	end
end

local function clampRootXZToPitch(x: number, z: number, centerZ: number?): (number, number)
	local cz = centerZ or 0
	local halfW = (Config.Pitch.Width / 2) - 1.2
	local halfL = (Config.Pitch.Length / 2) - 1.2
	local goalHalfW = (Config.Goal.Width / 2) - 1.2
	local goalDepth = Config.Goal.Depth

	local clampedX = math.clamp(x, -halfW, halfW)
	local inGoalMouth = math.abs(clampedX) <= goalHalfW
	local maxZ = if inGoalMouth then (halfL + goalDepth - 1.2) else halfL
	local clampedRelZ = math.clamp(z - cz, -maxZ, maxZ)
	return clampedX, cz + clampedRelZ
end

local function clampRootXZToLobby(x: number, z: number): (number, number)
	local lCfg = Config.Lobby
	local cx = lCfg.Center.X
	local cz = lCfg.Center.Z
	local maxR = (lCfg.Radius or 56) - 2.2
	local dx = x - cx
	local dz = z - cz
	local distSq = dx * dx + dz * dz
	if distSq > (maxR * maxR) then
		local dist = math.sqrt(distSq)
		local scale = maxR / math.max(dist, 0.001)
		return cx + dx * scale, cz + dz * scale
	end
	return x, z
end

local function createClientVisuals(): (Part, Part, { Part })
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

	local tracerFolder = Instance.new("Folder")
	tracerFolder.Name = "ShotTracer"
	tracerFolder.Parent = container

	local segCount = Config.Tracer.SegmentCount
	local thick = Config.Tracer.Thickness
	local startTrans = Config.Tracer.StartTransparency
	local endTrans = Config.Tracer.EndTransparency
	local segments: { Part } = table.create(segCount)
	local hiddenCF = CFrame.new(0, -100, 0)

	for i = 1, segCount do
		local frac = (i - 1) / math.max(segCount - 1, 1)
		local seg = Instance.new("Part")
		seg.Name = "TracerSeg_" .. tostring(i)
		seg.Shape = Enum.PartType.Cylinder
		seg.Size = Vector3.new(1, thick, thick)
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.CastShadow = false
		seg.Material = Enum.Material.SmoothPlastic
		seg.Color = Color3.fromRGB(255, 255, 255)
		local fadeT = math.clamp((frac - 0.35) / 0.65, 0, 1)
		seg.Transparency = startTrans + (endTrans - startTrans) * (fadeT * fadeT)
		seg.CFrame = hiddenCF
		seg.Parent = tracerFolder
		segments[i] = seg
	end

	return shadow, possRing, segments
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

	-- Grounded bipedal physics actuators attached to HumanoidRootPart
	self.BipedalAtt = nil :: Attachment?
	self.DriveForce = nil :: VectorForce?
	self.UprightAlign = nil :: AlignOrientation?
	self.TotalBodyMass = 12
	self.LastMassCheck = 0
	self.FootRayParams = RaycastParams.new()
	self.FootRayParams.FilterType = Enum.RaycastFilterType.Exclude
	self.FootRayParams.IgnoreWater = true
	self.LastRayFilterSync = 0

	-- Live physical ragdoll foot tracking for foot-driven ball dribbling
	self.LeftFootPart = nil :: BasePart?
	self.RightFootPart = nil :: BasePart?
	self.PrevLeftFootPos = nil :: Vector3?
	self.PrevRightFootPos = nil :: Vector3?
	self.DribbleBallVel = Vector3.zero
	self.WasPossessingBall = false
	self.LastLeftFootTapAt = 0
	self.LastRightFootTapAt = 0
	self.LastDribbleFootSide = 1

	self.CurrentVel = Vector3.zero
	self.PrevPhysVel = Vector3.zero
	self.IsGrounded = true
	self.LastGroundY = 0
	self.JumpTakeoffGraceUntil = 0
	self.LastAirVelY = 0
	self.LandingCompression = 0
	self.StridePhase = 0
	self.SmoothedPitchRad = 0
	self.SmoothedRollRad = 0
	self.StandUpStartTime = 0
	self.StandUpDuration = 0.55

	self.LastJumpTime = 0
	self.LastJumpFoot = 1
	self.AirMaxSpeed = Config.Movement.JumpMaxHorizontalSpeed or 10.6
	self.ActiveJumpAnim = nil :: string?
	self.FreeAnimName = nil :: string?
	self.FreeAnimEndTime = 0
	self.FacingDir = Vector3.new(0, 0, -1)
	self.Stamina = Config.Movement.MaxStamina
	self.ExhaustedUntil = 0

	self.State = "Free"
	self.StateEndTime = 0
	self.ActionCooldownUntil = 0
	self.PowerShotReadyAt = 0
	self.StandingTackleReadyAt = 0
	self.SlideTackleReadyAt = 0
	self.SkillReadyAt = 0
	self.SkillImmuneUntil = 0
	self.LastSkillName = ""
	self.ActiveSkill = nil :: ActiveSkillState?
	self.LastSkillSide = -1
	self.SlideDir = Vector3.new(0, 0, -1)
	self.LaunchStartTime = 0
	self.LaunchMinEndTime = 0
	self.LaunchStandUpDuration = Config.Actions.Launch.StandUpDuration or 0.52
	self.LastSlideFleckTime = 0
	self.LastCutFleckTime = 0

	self.CurveMode = "Off"
	self.IsChargingShot = false
	self.IsPreloadingLoose = false
	self.PendingFirstTimeShot = nil :: PendingFirstTimeShot?
	self.IsPowerShot = false
	self.LmbDown = false
	self.RmbDown = false
	self.LastRmbDownTime = 0
	self.ChargeStartTime = 0
	self.LocalReleaseLockUntil = 0
	self.LastClaimRequestAt = 0
	self.DribblePhase = 0
	self.LastSyncTime = 0
	self.TracerVisible = false
	self.CurrentShootGhostAlpha = 0

	local shadow, possRing, segments = createClientVisuals()
	self.BallShadow = shadow
	self.PossessionRing = possRing
	self.TracerSegments = segments

	self.HUD:updateCurveMode(self.CurveMode)
	self:_bindInputs()
	return self
end

function PlayerController:_isPracticeMode(): boolean
	local lp = Players.LocalPlayer
	return (lp ~= nil) and (lp:GetAttribute("PracticeMode") == true)
end

function PlayerController:_isInLobby(): boolean
	if self:_isPracticeMode() then
		return false
	end
	local lp = Players.LocalPlayer
	if lp and lp:GetAttribute("InLobby") == true then
		return true
	end
	if self.Root and self.Root.Position.Y >= 60 then
		return true
	end
	return false
end

function PlayerController:_isLockerOpen(): boolean
	local lp = Players.LocalPlayer
	return (lp ~= nil) and (lp:GetAttribute("LockerRoomOpen") == true)
end

function PlayerController:_isShowpieceOpen(): boolean
	local lp = Players.LocalPlayer
	return (lp ~= nil) and (lp:GetAttribute("ShowpieceModalOpen") == true)
end

function PlayerController:_isPitchFrozen(): boolean
	if self:_isPracticeMode() then
		return false
	end
	if self:_isLockerOpen() then
		return true
	end
	if self:_isInLobby() then
		return false
	end
	return workspace:GetAttribute("MatchFrozen") == true
		or workspace:GetAttribute("ReplayPlaying") == true
		or workspace:GetAttribute("GoalCelebrationActive") == true
end

function PlayerController:_getActiveBall(): BasePart?
	if self:_isInLobby() then
		return nil
	end
	if self:_isPracticeMode() then
		local arena = Workspace:FindFirstChild("PracticeArena")
		local pBall = if arena then arena:FindFirstChild("PracticeFootball") else nil
		if pBall and pBall:IsA("BasePart") then
			return pBall
		end
		return nil
	end
	local ball = Workspace:FindFirstChild("Football")
	return if ball and ball:IsA("BasePart") then ball else nil
end

function PlayerController:_resolveFootParts(): (BasePart?, BasePart?)
	local char = self.Character
	if not char or not char.Parent then
		self.LeftFootPart = nil
		self.RightFootPart = nil
		return nil, nil
	end
	if not self.LeftFootPart or not self.LeftFootPart.Parent then
		local lf = char:FindFirstChild("LeftFoot", true)
		self.LeftFootPart = if lf and lf:IsA("BasePart") then lf else nil
	end
	if not self.RightFootPart or not self.RightFootPart.Parent then
		local rf = char:FindFirstChild("RightFoot", true)
		self.RightFootPart = if rf and rf:IsA("BasePart") then rf else nil
	end
	return self.LeftFootPart, self.RightFootPart
end

function PlayerController:_ensureBipedalActuators()
	local char = self.Character
	local root = self.Root
	if not char or not root or not root.Parent then
		return
	end

	if self.DriveForce and self.DriveForce.Parent == root and self.UprightAlign and self.UprightAlign.Parent == root then
		return
	end

	for _, oldName in { "BipedalRootAtt", "BipedalDriveForce", "BipedalUprightAlign" } do
		local old = root:FindFirstChild(oldName)
		if old then
			old:Destroy()
		end
	end

	local att = Instance.new("Attachment")
	att.Name = "BipedalRootAtt"
	att.Position = Vector3.zero
	att.Parent = root

	local vf = Instance.new("VectorForce")
	vf.Name = "BipedalDriveForce"
	vf.Attachment0 = att
	vf.RelativeTo = Enum.ActuatorRelativeTo.World
	vf.ApplyAtCenterOfMass = true
	vf.Force = Vector3.zero
	vf.Enabled = true
	vf.Parent = root

	local bpCfg = Config.BipedalPhysics
	local ao = Instance.new("AlignOrientation")
	ao.Name = "BipedalUprightAlign"
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.RigidityEnabled = false
	ao.MaxAngularVelocity = 24
	ao.Responsiveness = bpCfg.UprightResponsiveness or 17
	ao.MaxTorque = 6000
	ao.CFrame = CFrame.lookAt(Vector3.zero, self.FacingDir)
	ao.Enabled = true
	ao.Parent = root

	self.BipedalAtt = att
	self.DriveForce = vf
	self.UprightAlign = ao
	self.TotalBodyMass = ActiveRagdollRig.computeTotalBodyMass(char)
	self.LastMassCheck = os.clock()
	ActiveRagdollRig.configureHumanoidForBipedal(char)
end

function PlayerController:_refreshFootRayFilter(now: number)
	local char = self.Character
	if not char then
		return
	end
	if (now - self.LastRayFilterSync) < 0.8 and #self.FootRayParams.FilterDescendantsInstances > 0 then
		return
	end
	self.LastRayFilterSync = now

	local exclude: { Instance } = { char }
	for _, name in {
		"Football",
		"ClientIndicators",
		"GoalkeeperNorth",
		"GoalkeeperSouth",
		"Goalkeeper",
		"OpponentDummy",
	} do
		local obj = Workspace:FindFirstChild(name)
		if obj then
			table.insert(exclude, obj)
		end
	end
	for _, otherPlayer in Players:GetPlayers() do
		if otherPlayer ~= Players.LocalPlayer and otherPlayer.Character then
			table.insert(exclude, otherPlayer.Character)
		end
	end
	local practiceArena = Workspace:FindFirstChild("PracticeArena")
	if practiceArena then
		local pBall = practiceArena:FindFirstChild("PracticeFootball")
		if pBall then
			table.insert(exclude, pBall)
		end
		local pDef = practiceArena:FindFirstChild("PracticeDefender")
		if pDef then
			table.insert(exclude, pDef)
		end
	end
	self.FootRayParams.FilterDescendantsInstances = exclude
end

function PlayerController:_sampleDualFootGround(root: BasePart, baseFloorY: number): (boolean, number)
	local bpCfg = Config.BipedalPhysics
	local rayLen = bpCfg.FootRaycastLength or 5.6
	local rayVec = Vector3.new(0, -rayLen, 0)

	local flatRight = Vector3.new(-self.FacingDir.Z, 0, self.FacingDir.X)
	if flatRight.Magnitude > 0.01 then
		flatRight = flatRight.Unit
	else
		flatRight = Vector3.new(1, 0, 0)
	end

	local leftOrigin = root.Position - flatRight * 0.44 + Vector3.new(0, 0.25, 0)
	local rightOrigin = root.Position + flatRight * 0.44 + Vector3.new(0, 0.25, 0)

	local hitL = Workspace:Raycast(leftOrigin, rayVec, self.FootRayParams)
	local hitR = Workspace:Raycast(rightOrigin, rayVec, self.FootRayParams)

	local bestY: number? = nil
	if hitL and hitL.Normal.Y >= 0.55 then
		bestY = hitL.Position.Y
	end
	if hitR and hitR.Normal.Y >= 0.55 then
		if bestY == nil or hitR.Position.Y > bestY then
			bestY = hitR.Position.Y
		end
	end

	if bestY ~= nil then
		local clampedY = math.clamp(bestY, baseFloorY - 0.15, baseFloorY + 0.65)
		return true, clampedY
	end

	if (root.Position.Y - baseFloorY) <= (bpCfg.MaxLegSupportHeight or 4.35) then
		return true, baseFloorY
	end
	return false, baseFloorY
end

function PlayerController:resetAbilityCooldowns()
	self.PowerShotReadyAt = 0
	self.StandingTackleReadyAt = 0
	self.SlideTackleReadyAt = 0
	self.SkillReadyAt = 0
	self.SkillImmuneUntil = 0
end

function PlayerController:setCharacter(character: Model?)
	self.Character = character
	self.BipedalAtt = nil
	self.DriveForce = nil
	self.UprightAlign = nil
	self.LeftFootPart = nil
	self.RightFootPart = nil
	self.PrevLeftFootPos = nil
	self.PrevRightFootPos = nil

	if not character then
		self.Humanoid = nil
		self.Root = nil
		self:_hideBallIndicators()
		return
	end

	self.Humanoid = character:WaitForChild("Humanoid") :: Humanoid
	self.Root = character:WaitForChild("HumanoidRootPart") :: BasePart
	self:_resolveFootParts()
	self:_ensureBipedalActuators()
	self:resetAbilityCooldowns()
	self:resetLocalState()
end

function PlayerController:resetLocalState(targetYaw: number?)
	if self.Character then
		RagdollUtil.setRagdoll(self.Character, false)
		ActiveRagdollRig.configureHumanoidForBipedal(self.Character)
		ActiveRagdollRig.resetVelocities(self.Character)
	end
	if self.Root then
		self.Root.Anchored = false
		self.Root.CanCollide = true
	end
	self.CurrentVel = Vector3.zero
	self.PrevPhysVel = Vector3.zero
	self.DribbleBallVel = Vector3.zero
	self.WasPossessingBall = false
	self.PrevLeftFootPos = nil
	self.PrevRightFootPos = nil
	self.IsGrounded = true
	self.JumpTakeoffGraceUntil = 0
	self.LastAirVelY = 0
	self.LandingCompression = 0
	self.StridePhase = 0
	self.SmoothedPitchRad = 0
	self.SmoothedRollRad = 0
	self.StandUpStartTime = 0
	self.AirMaxSpeed = Config.Movement.JumpMaxHorizontalSpeed or 10.6
	self.ActiveJumpAnim = nil
	self.FreeAnimName = nil
	self.FreeAnimEndTime = 0
	if typeof(targetYaw) == "number" then
		self.FacingDir = ShotPhysics.flatUnit(Vector3.new(-math.sin(targetYaw), 0, -math.cos(targetYaw)))
	elseif self.Root then
		self.FacingDir = ShotPhysics.flatUnit(self.Root.CFrame.LookVector)
	else
		self.FacingDir = Vector3.new(0, 0, -1)
	end
	self:_ensureBipedalActuators()
	if self.DriveForce then
		self.DriveForce.Force = Vector3.zero
		self.DriveForce.Enabled = true
	end
	if self.UprightAlign then
		self.UprightAlign.CFrame = CFrame.lookAt(Vector3.zero, self.FacingDir)
		self.UprightAlign.Enabled = true
	end
	self.State = "Free"
	self.ActiveSkill = nil
	self.SkillImmuneUntil = 0
	self.LastSkillName = ""
	self.LaunchMinEndTime = 0
	self.IsChargingShot = false
	self.IsPreloadingLoose = false
	self.PendingFirstTimeShot = nil
	self.IsPowerShot = false
	self.LmbDown = false
	self.RmbDown = false
	self.CurrentShootGhostAlpha = 0
	self.CameraController:setExternalTransparency(0)
	self.Stamina = Config.Movement.MaxStamina
	self.ExhaustedUntil = 0
	self:_setCurveMode("Off")
	self:_hideTracer()
end

function PlayerController:_getChargeAlpha(now: number): number
	local fillTime = math.max(Config.Actions.ChargeFillTime or 1.15, 0.1)
	return math.clamp((now - self.ChargeStartTime) / fillTime, 0, 1)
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

function PlayerController:_updateShootingModelTransparency(dt: number, isShootingPose: boolean)
	local goalAlpha = if isShootingPose then 1 else 0
	local rate = if goalAlpha > self.CurrentShootGhostAlpha then 24 else 14
	self.CurrentShootGhostAlpha += (goalAlpha - self.CurrentShootGhostAlpha) * (1 - math.exp(-rate * dt))

	local modValue = 0.88 * self.CurrentShootGhostAlpha
	self.CameraController:setExternalTransparency(modValue)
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
end

function PlayerController:_hideBallIndicators()
	self.BallShadow.Transparency = 1
	self.PossessionRing.Transparency = 1
	self:_hideTracer()
end

function PlayerController:_updateTracer(
	origin: Vector3,
	velocity: Vector3,
	spin: Vector3,
	chargeAlpha: number,
	isPowerShot: boolean,
	visibilityAlpha: number?
)
	self.TracerVisible = true
	local segs = self.TracerSegments
	local points = ShotPhysics.sampleTrajectory(
		origin,
		velocity,
		spin,
		Config.Tracer.PreviewDuration,
		#segs
	)

	local segCount = #segs
	local thick = Config.Tracer.Thickness
	local startTrans = Config.Tracer.StartTransparency
	local endTrans = Config.Tracer.EndTransparency
	local vis = math.clamp(if visibilityAlpha ~= nil then visibilityAlpha else 1.0, 0.05, 1.0)
	local lineColor = computeChargeTrajectoryColor(chargeAlpha, isPowerShot)

	for i = 1, segCount do
		local p0 = points[i]
		local p1 = points[i + 1]
		local delta = p1 - p0
		local len = delta.Magnitude
		local seg = segs[i]
		if len > 0.04 then
			local frac = (i - 1) / math.max(segCount - 1, 1)
			local fadeT = math.clamp((frac - 0.35) / 0.65, 0, 1)
			local baseTrans = startTrans + (endTrans - startTrans) * (fadeT * fadeT)
			local mid = (p0 + p1) * 0.5
			seg.Color = lineColor
			seg.Transparency = 1 - (1 - baseTrans) * vis
			seg.Size = Vector3.new(len + 0.14, thick, thick)
			seg.CFrame = CFrame.lookAt(mid, p1) * CFrame.Angles(0, math.rad(90), 0)
		else
			seg.CFrame = CFrame.new(0, -100, 0)
		end
	end
end

function PlayerController:_setAnim(animState: string, animDir: number?)
	local char = self.Character
	if not char then
		return
	end
	if animState == "Idle" and char:GetAttribute("AnimState") == "Celebrate" then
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
	if
		not ball
		or self.State == "Launched"
		or self.State == "StandUp"
		or os.clock() < self.LocalReleaseLockUntil
		or self:_isInLobby()
		or self:_isPitchFrozen()
	then
		return false
	end
	return ball:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId
end

function PlayerController:_isBallLoose(ball: BasePart?): boolean
	if not ball then
		return false
	end
	if (ball:GetAttribute("OwnerUserId") :: number?) ~= 0 then
		return false
	end
	if ball:GetAttribute("PossessedByOpponent") == true or ball:GetAttribute("PossessedByGK") == true then
		return false
	end
	return true
end

function PlayerController:_isLookingAtBall(ball: BasePart, minDotOverride: number?): boolean
	local minDot = minDotOverride or (Config.Actions.PreloadLookDot or 0.68)
	local cam = Workspace.CurrentCamera
	if cam then
		local toBall3D = ball.Position - cam.CFrame.Position
		if toBall3D.Magnitude > 0.5 then
			if cam.CFrame.LookVector:Dot(toBall3D.Unit) >= minDot then
				return true
			end
		end
	end

	if self.Root then
		local flatToBall = Vector3.new(ball.Position.X - self.Root.Position.X, 0, ball.Position.Z - self.Root.Position.Z)
		if flatToBall.Magnitude <= 4.2 then
			return true
		end
		local camFwd = self.CameraController:getPlanarForward()
		if camFwd:Dot(flatToBall.Unit) >= minDot then
			return true
		end
	end
	return false
end

function PlayerController:_canPreloadLooseBall(
	ball: BasePart?,
	maxDistOverride: number?,
	minDotOverride: number?
): (boolean, number)
	if not self.Root or not ball or not self:_isBallLoose(ball) or self:_isInLobby() or self:_isPitchFrozen() then
		return false, 999
	end
	local flatDist = Vector3.new(ball.Position.X - self.Root.Position.X, 0, ball.Position.Z - self.Root.Position.Z).Magnitude
	local maxDist = maxDistOverride or (Config.Actions.PreloadMaxDistance or 26)
	if flatDist > maxDist then
		return false, flatDist
	end
	if not self:_isLookingAtBall(ball, minDotOverride) then
		return false, flatDist
	end
	return true, flatDist
end

function PlayerController:_getBallHomingMoveDir(ball: BasePart): Vector3
	local root = self.Root
	if not root then
		return Vector3.zero
	end

	local flatToBall = Vector3.new(ball.Position.X - root.Position.X, 0, ball.Position.Z - root.Position.Z)
	local rawDist = flatToBall.Magnitude

	local interceptSpeed = math.max(self.CurrentVel.Magnitude, Config.Movement.WalkSpeed)
	local leadTime = math.clamp(rawDist / math.max(interceptSpeed, 1), 0, 0.45)
	local ballVel = ball.AssemblyLinearVelocity
	local targetX = ball.Position.X + ballVel.X * leadTime
	local targetZ = ball.Position.Z + ballVel.Z * leadTime

	local toTarget = Vector3.new(targetX - root.Position.X, 0, targetZ - root.Position.Z)
	if toTarget.Magnitude < 1.1 then
		return Vector3.zero
	end

	local dirToBall = toTarget.Unit

	local strafeX = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		strafeX -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		strafeX += 1
	end
	if strafeX ~= 0 then
		local rightOfBall = Vector3.new(-dirToBall.Z, 0, dirToBall.X)
		dirToBall = (dirToBall + rightOfBall * (strafeX * 0.45)).Unit
	end

	return dirToBall
end

function PlayerController:_getAerialOption(ball: BasePart?): string?
	if not self.Root or not ball or self:_hasPossession(ball) or self:_isInLobby() or self:_isPitchFrozen() then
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

	local arenaCenterZ = if self:_isPracticeMode() then PRACTICE_ARENA_Z else 0
	local forward = ShotPhysics.flatUnit(self.FacingDir)
	local toBallFlat = Vector3.new(ballPos.X - self.Root.Position.X, 0, ballPos.Z - self.Root.Position.Z)
	local forwardDot = if toBallFlat.Magnitude > 0.25 then forward:Dot(toBallFlat.Unit) else 0
	local nearestGoalZ = if (self.Root.Position.Z - arenaCenterZ) < 0
		then (arenaCenterZ + Config.Goal.AwayGoalZ)
		else (arenaCenterZ + Config.Goal.HomeGoalZ)
	local toGoal = ShotPhysics.flatUnit(Vector3.new(0, 0, nearestGoalZ) - self.Root.Position)
	local facingGoalDot = forward:Dot(toGoal)

	local inBikeHeight = ballY >= bikeCfg.MinBallY and ballY <= bikeCfg.MaxBallY
	local inBikeRange = flatDist <= bikeCfg.Range
	local overhead = (forwardDot <= 0.35) or (facingGoalDot <= -0.15) or (ballY >= 4.2 and flatDist <= 6.2)

	if inBikeHeight and inBikeRange and overhead then
		return "BicycleKick"
	end
	if ballY >= volleyCfg.MinBallY and ballY <= volleyCfg.MaxBallY and flatDist <= volleyCfg.Range then
		return "Volley"
	end
	return nil
end

function PlayerController:triggerLaunch(impulseDir: Vector3, launchKind: string?)
	if self:_isInLobby() or self:_isPitchFrozen() or not self.Character or not self.Root or not self.Humanoid then
		return
	end
	if self.State == "Launched" then
		return
	end

	local isTackleLaunch = (launchKind == "SlideTackle")
	local launchCfg = Config.Actions.Launch
	local horizSpeed = if isTackleLaunch then (launchCfg.TackleHorizontalSpeed or 52) else (launchCfg.HorizontalSpeed or 58)
	local upSpeed = if isTackleLaunch then (launchCfg.TackleUpwardSpeed or 42) else (launchCfg.UpwardSpeed or 46)
	local minDuration = if isTackleLaunch then (launchCfg.TackleMinDuration or 1.15) else 1.25
	local duration = if isTackleLaunch then (launchCfg.TackleDuration or 2.25) else 2.40
	self.LaunchStandUpDuration = if isTackleLaunch
		then (launchCfg.TackleStandUpDuration or 0.55)
		else (launchCfg.StandUpDuration or 0.52)

	local now = os.clock()
	self.IsChargingShot = false
	self.IsPreloadingLoose = false
	self.PendingFirstTimeShot = nil
	self.IsPowerShot = false
	self.LmbDown = false
	self.RmbDown = false
	self.ActiveJumpAnim = nil
	self.ActiveSkill = nil
	self.SkillImmuneUntil = 0
	self.FreeAnimName = nil
	self.FreeAnimEndTime = 0
	self.LocalReleaseLockUntil = now + duration + self.LaunchStandUpDuration
	self:_hideTracer()
	self.State = "Launched"
	self.LaunchStartTime = now
	self.LaunchMinEndTime = now + minDuration
	self.StateEndTime = now + duration

	if self.DriveForce then
		self.DriveForce.Enabled = false
		self.DriveForce.Force = Vector3.zero
	end
	if self.UprightAlign then
		self.UprightAlign.Enabled = false
	end

	local dir = ShotPhysics.flatUnit(impulseDir)
	local rightAxis = dir:Cross(Vector3.yAxis)
	if rightAxis.Magnitude < 0.01 then
		rightAxis = Vector3.new(1, 0, 0)
	else
		rightAxis = rightAxis.Unit
	end

	self.CurrentVel = Vector3.zero
	self.IsGrounded = false
	self.Humanoid:Move(Vector3.zero, false)

	local launchVel = dir * horizSpeed + Vector3.new(0, upSpeed, 0)
	local yawSpin = (if math.random() < 0.5 then -1 else 1) * (8.5 + math.random() * 4.5)
	local tumbleSpin = rightAxis * (if isTackleLaunch then 13.5 else 15.0) + Vector3.new(0, yawSpin, 0)

	self:_setAnim("Launched", 0)
	self:_emitFootVFX("DustPuff", 12)
	self.CameraController:setShotPresentation(false, 0, false)
	self.CameraController:triggerShake(if isTackleLaunch then 0.36 else 0.42, 0.24)
	RagdollUtil.setRagdoll(self.Character, true, launchVel, tumbleSpin)
end

function PlayerController:_triggerStandingTackle(now: number)
	if not self.Root or self:_isInLobby() or self:_isPitchFrozen() then
		return
	end
	if now < self.ActionCooldownUntil or now < self.StandingTackleReadyAt then
		return
	end
	local cfg = Config.Actions.StandingTackle
	local moveDir = self:_getMoveInput()
	local tackleDir = if moveDir.Magnitude > 0.1 then moveDir else self.CameraController:getPlanarForward()
	self.FacingDir = tackleDir
	self.IsChargingShot = false
	self.IsPreloadingLoose = false
	self.PendingFirstTimeShot = nil
	self.IsPowerShot = false
	self.ActiveJumpAnim = nil
	self.ActiveSkill = nil
	self.FreeAnimName = nil
	self.FreeAnimEndTime = 0
	self:_hideTracer()
	self.State = "Action"
	self.StateEndTime = now + cfg.ActiveTime + cfg.RecoveryTime
	self.ActionCooldownUntil = self.StateEndTime
	self.StandingTackleReadyAt = now + (cfg.Cooldown or 2.5)
	local lungeVel = tackleDir * cfg.LungeSpeed
	self.CurrentVel = lungeVel
	ActiveRagdollRig.applyVelocityKick(self.Character, Vector3.new(lungeVel.X, self.Root.AssemblyLinearVelocity.Y, lungeVel.Z), 0.55)
	self:_setAnim("StandingTackle", 0)
	self:_emitFootVFX("GrassFlecks", 8)
	self.Remotes.Action:FireServer("StandingTackle", { aimDir = tackleDir })
end

function PlayerController:_triggerSlideTackle(now: number)
	if not self.Root or self:_isInLobby() or self:_isPitchFrozen() then
		return
	end
	if now < self.ActionCooldownUntil or now < self.SlideTackleReadyAt then
		return
	end
	if not self.IsGrounded then
		return
	end
	local cfg = Config.Actions.SlideTackle
	local moveDir = self:_getMoveInput()
	local slideDir = if moveDir.Magnitude > 0.1 then moveDir else self.CameraController:getPlanarForward()
	self.FacingDir = slideDir
	self.SlideDir = slideDir
	self.IsChargingShot = false
	self.IsPreloadingLoose = false
	self.PendingFirstTimeShot = nil
	self.IsPowerShot = false
	self.ActiveJumpAnim = nil
	self.ActiveSkill = nil
	self.FreeAnimName = nil
	self.FreeAnimEndTime = 0
	self:_hideTracer()
	self.State = "Slide"
	self.StateEndTime = now + cfg.SlideDuration
	self.SlideTackleReadyAt = now + (cfg.Cooldown or 5.0)
	self.LastSlideFleckTime = now
	local slideLaunch = slideDir * cfg.SlideSpeed
	self.CurrentVel = slideLaunch
	ActiveRagdollRig.applyVelocityKick(self.Character, Vector3.new(slideLaunch.X, -2.5, slideLaunch.Z), 0.65)
	self:_setAnim("SlideTackle", 0)
	self:_emitFootVFX("GrassFlecks", 14)
	self.Remotes.Action:FireServer("SlideTackle", { aimDir = slideDir })
end

function PlayerController:_trySkillMove(skillName: string, now: number, ball: BasePart?)
	if not self.Root or not ball or self:_isInLobby() or self:_isPitchFrozen() then
		return
	end
	if self.State ~= "Free" or now < self.ActionCooldownUntil or now < self.SkillReadyAt then
		return
	end
	if not self.IsGrounded then
		return
	end

	local skillsCfg = Config.Actions.Skills
	local moveCfg = if skillName == "Elastico" then skillsCfg.Elastico else skillsCfg.BallRoll
	local duration = moveCfg.Duration or 0.48
	local postCooldown = skillsCfg.Cooldown or 0.5
	local immuneDur = skillsCfg.ImmunityDuration or 1.0

	local fwdDir = ShotPhysics.flatUnit(self.CameraController:getPlanarForward())
	local rightDir = ShotPhysics.flatUnit(self.CameraController:getPlanarRight())

	local _, strafeX = self:_getMoveInput()
	local side: number
	if strafeX < 0 then
		side = -1
	elseif strafeX > 0 then
		side = 1
	else
		local lateralDot = self.CurrentVel:Dot(rightDir)
		if math.abs(lateralDot) > 1.8 then
			side = if lateralDot < 0 then -1 else 1
		else
			self.LastSkillSide = -self.LastSkillSide
			side = self.LastSkillSide
		end
	end
	self.LastSkillSide = side

	self.IsChargingShot = false
	self.IsPreloadingLoose = false
	self.PendingFirstTimeShot = nil
	self.IsPowerShot = false
	self.ActiveJumpAnim = nil
	self.FreeAnimName = nil
	self.FreeAnimEndTime = 0
	self:_hideTracer()

	self.FacingDir = fwdDir
	self.State = "Skill"
	self.StateEndTime = now + duration
	self.ActionCooldownUntil = now + duration * 0.90
	self.SkillReadyAt = now + duration + postCooldown
	self.SkillImmuneUntil = now + immuneDur
	self.LastSkillName = skillName
	self.ActiveSkill = {
		Name = skillName,
		Side = side,
		StartTime = now,
		Duration = duration,
		ForwardDir = fwdDir,
		RightDir = rightDir,
		SnapEmitted = false,
	}

	self:_setAnim(skillName, side)
	self:_emitFootVFX("GrassFlecks", if skillName == "Elastico" then 10 else 7)
	self.Remotes.Action:FireServer("SkillMove", {
		skill = skillName,
		side = side,
		aimDir = fwdDir,
	})
end

function PlayerController:_applyLocalKickPrediction(ball: BasePart, launchOrigin: Vector3, vel: Vector3, spin: Vector3)
	local mass = ball.AssemblyMass
	local glideForce = ball:FindFirstChild("GlideGravityLift")
	if glideForce and glideForce:IsA("VectorForce") then
		glideForce.Force = Vector3.new(
			0,
			mass * Workspace.Gravity * (1 - Config.Ball.GravityScale),
			0
		)
		glideForce.Enabled = true
	end

	local aeroForce = ball:FindFirstChild("AeroMagnusForce")
	if aeroForce and aeroForce:IsA("VectorForce") then
		local isGrounded = launchOrigin.Y <= (Config.Ball.Radius + 0.16) and math.abs(vel.Y) < 2.2
		local totalAccel = Vector3.zero
		if math.abs(spin.Y) > 0.3 and vel.Magnitude > 2.5 then
			local magnusMult = if isGrounded then (Config.Ball.GroundMagnusMultiplier or 1.75) else 1.0
			local magnusAccel = spin:Cross(vel) * (Config.Ball.MagnusStrength * magnusMult * 0.025)
			totalAccel += Vector3.new(magnusAccel.X, math.clamp(magnusAccel.Y, -6, 6), magnusAccel.Z)
		end
		local drag = if isGrounded then Config.Ball.GroundDrag else Config.Ball.AirDrag
		local dragY = if isGrounded then 0 else (-vel.Y * 0.04)
		totalAccel += Vector3.new(-vel.X * drag, dragY, -vel.Z * drag)
		aeroForce.Force = totalAccel * mass
		aeroForce.Enabled = true
	end

	ball.CFrame = CFrame.new(launchOrigin) * ball.CFrame.Rotation
	ball.AssemblyLinearVelocity = vel
	local hasHorizontalSpin = (math.abs(spin.X) > 0.1) or (math.abs(spin.Z) > 0.1)
	if hasHorizontalSpin then
		ball.AssemblyAngularVelocity = spin * 0.75
	else
		local predFlat = Vector3.new(vel.X, 0, vel.Z)
		local predSpeed = predFlat.Magnitude
		local rollAng = if predSpeed > 0.5
			then Vector3.yAxis:Cross(predFlat / predSpeed) * (predSpeed / Config.Ball.Radius)
			else Vector3.zero
		ball.AssemblyAngularVelocity = rollAng + Vector3.new(0, spin.Y * 0.75, 0)
	end
end

function PlayerController:_executeStrike(ball: BasePart, chargeAlpha: number, curveSign: number, isPower: boolean, now: number): boolean
	if not self.Root or self:_isInLobby() or self:_isPitchFrozen() then
		return false
	end

	if isPower and now < self.PowerShotReadyAt then
		isPower = false
	end

	local camAimDir = self.CameraController:getAimDirection()
	local flatAim = ShotPhysics.flatUnit(camAimDir)
	self.FacingDir = flatAim

	local aerial = self:_getAerialOption(ball)
	if aerial == "BicycleKick" then
		self.ActiveJumpAnim = nil
		self.FreeAnimName = nil
		self.FreeAnimEndTime = 0
		self.State = "Action"
		self.StateEndTime = now + Config.Actions.BicycleKick.RecoveryTime
		self.ActionCooldownUntil = self.StateEndTime
		self.JumpTakeoffGraceUntil = now + 0.16
		local curV = self.Root.AssemblyLinearVelocity
		ActiveRagdollRig.applyVelocityKick(self.Character, Vector3.new(curV.X * 0.4, math.max(curV.Y, 17), curV.Z * 0.4), 0.75)
		self:_setAnim("BicycleKick", 0)
		self.CameraController:pulseShotLinger(0, true)
		self.CameraController:triggerShake(0.30, 0.22)
		self.Remotes.Action:FireServer("Shoot", {
			aimDir = camAimDir,
			charge = math.max(chargeAlpha, 0.72),
			curveSign = 0,
			isPowerShot = false,
			pressTime = workspace:GetServerTimeNow(),
		})
		self:_setCurveMode("Off")
		return true
	elseif aerial == "Volley" then
		self.ActiveJumpAnim = nil
		self.FreeAnimName = nil
		self.FreeAnimEndTime = 0
		self.State = "Action"
		self.StateEndTime = now + Config.Actions.Volley.RecoveryTime
		self.ActionCooldownUntil = self.StateEndTime
		self.JumpTakeoffGraceUntil = now + 0.14
		local curV = self.Root.AssemblyLinearVelocity
		ActiveRagdollRig.applyVelocityKick(self.Character, Vector3.new(curV.X * 0.5, math.max(curV.Y, 13), curV.Z * 0.5), 0.70)
		self:_setAnim("Volley", 0)
		self.CameraController:pulseShotLinger(0, false)
		self.Remotes.Action:FireServer("Shoot", {
			aimDir = camAimDir,
			charge = chargeAlpha,
			curveSign = 0,
			isPowerShot = false,
			pressTime = workspace:GetServerTimeNow(),
		})
		self:_setCurveMode("Off")
		return true
	end

	local hasBall = self:_hasPossession(ball)
	local maxRange = if isPower
		then Config.Actions.PowerShot.Range
		elseif curveSign ~= 0 then Config.Actions.CurveShot.Range
		else Config.Actions.NormalShot.Range
	local dist3D = (ball.Position - self.Root.Position).Magnitude

	if not hasBall and (not self:_isBallLoose(ball) or dist3D > maxRange) then
		return false
	end

	local arenaCenterZ = if self:_isPracticeMode() then PRACTICE_ARENA_Z else 0
	local flatCarry = Vector3.new(self.CurrentVel.X, 0, self.CurrentVel.Z)
	local playerSpeed = flatCarry.Magnitude
	local knockOnMax = Config.Actions.KnockOnMaxCharge or 0.16
	local isKnockOn = hasBall and (not isPower) and (chargeAlpha <= knockOnMax)

	-- Launch directly from the ball's live foot-driven position when nearby so
	-- strikes out of dribbles, Ball Rolls, and Elasticos never snap sideways!
	local launchOrigin: Vector3
	if isKnockOn then
		local leadForward = Config.Ball.FootLeadForward + 0.55 + math.min(playerSpeed * 0.08, 1.25)
		local limitX = (Config.Pitch.Width / 2) - Config.Ball.Radius - 0.1
		local limitZ = (Config.Pitch.Length / 2) - Config.Ball.Radius - 0.1
		launchOrigin = Vector3.new(
			math.clamp(self.Root.Position.X + flatAim.X * leadForward, -limitX, limitX),
			Config.Ball.Radius + 0.06,
			arenaCenterZ + math.clamp((self.Root.Position.Z - arenaCenterZ) + flatAim.Z * leadForward, -limitZ, limitZ)
		)
	elseif hasBall then
		local flatBallDist = Vector3.new(ball.Position.X - self.Root.Position.X, 0, ball.Position.Z - self.Root.Position.Z).Magnitude
		if flatBallDist <= 5.5 then
			launchOrigin = Vector3.new(ball.Position.X, math.max(ball.Position.Y, Config.Ball.Radius + 0.06), ball.Position.Z)
		else
			launchOrigin = ShotPhysics.computeLaunchOrigin(self.Root.Position, camAimDir)
		end
	else
		launchOrigin = ball.Position
	end

	self.ActiveJumpAnim = nil

	if isKnockOn then
		local shotKind = if curveSign ~= 0 then "CurveShot" else "NormalShot"
		local predVel, predSpin = ShotPhysics.computeShot(camAimDir, chargeAlpha, shotKind, curveSign, playerSpeed)

		self.LocalReleaseLockUntil = now + (Config.Actions.KnockOnSelfLock or 0.45)
		self.ActionCooldownUntil = now + (Config.Actions.KnockOnCooldown or 0.30)
		local animName = if curveSign ~= 0 then "CurveShot" else "NormalShot"
		self.FreeAnimName = animName
		self.FreeAnimEndTime = now + 0.22
		self:_setAnim(animName, curveSign)
		self:_emitFootVFX("GrassFlecks", 4)
		self:_applyLocalKickPrediction(ball, launchOrigin, predVel, predSpin)

		self.Remotes.Action:FireServer("Shoot", {
			aimDir = camAimDir,
			charge = chargeAlpha,
			curveSign = curveSign,
			isPowerShot = false,
			launchOrigin = launchOrigin,
			vel = flatCarry,
			pressTime = workspace:GetServerTimeNow(),
		})

		if self.CurveMode ~= "Off" then
			self:_setCurveMode("Off")
		end
		return true
	end

	self.FreeAnimName = nil
	self.FreeAnimEndTime = 0
	self.LocalReleaseLockUntil = now + 0.34
	self.CameraController:pulseShotLinger(curveSign, isPower)

	if hasBall then
		local predKind = if isPower
			then "PowerShot"
			elseif curveSign ~= 0 then "CurveShot"
			else "NormalShot"
		local predVel, predSpin = ShotPhysics.computeShot(camAimDir, chargeAlpha, predKind, curveSign, playerSpeed)
		self:_applyLocalKickPrediction(ball, launchOrigin, predVel, predSpin)
	end

	if isPower then
		self.State = "Action"
		self.StateEndTime = now + 0.46
		self.ActionCooldownUntil = now + Config.Actions.PowerShot.Cooldown
		if not self:_isPracticeMode() then
			self.PowerShotReadyAt = now + (Config.Actions.PowerShot.ReuseCooldown or 20.0)
		end
		local lungeV = flatAim * 12
		self.CurrentVel = lungeV
		ActiveRagdollRig.applyVelocityKick(self.Character, Vector3.new(lungeV.X, self.Root.AssemblyLinearVelocity.Y + 2.5, lungeV.Z), 0.50)
		self.CameraController:triggerShake(0.42, 0.28)
		self:_setAnim("PowerShot", 0)
		self:_emitFootVFX("GrassFlecks", 14)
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
		charge = chargeAlpha,
		curveSign = curveSign,
		isPowerShot = isPower,
		launchOrigin = launchOrigin,
		vel = flatCarry,
		pressTime = workspace:GetServerTimeNow(),
	})

	if self.CurveMode ~= "Off" then
		self:_setCurveMode("Off")
	end
	return true
end

function PlayerController:_releaseShot()
	self:_hideTracer()

	local isPower = self.IsPowerShot
	local wasPreloading = self.IsPreloadingLoose
	self.IsChargingShot = false
	self.IsPreloadingLoose = false
	self.IsPowerShot = false

	if not self.Root or self.State ~= "Free" or self:_isInLobby() or self:_isPitchFrozen() then
		return
	end
	local now = os.clock()
	if now < self.ActionCooldownUntil then
		return
	end

	local ball = self:_getActiveBall()
	if not ball then
		return
	end

	local chargeAlpha = self:_getChargeAlpha(now)
	local curveSign = self:_getCurveSign()

	if self:_executeStrike(ball, chargeAlpha, curveSign, isPower, now) then
		self.PendingFirstTimeShot = nil
		return
	end

	if wasPreloading and self:_isBallLoose(ball) then
		local canPreload = self:_canPreloadLooseBall(ball, (Config.Actions.PreloadMaxDistance or 26) + 2, 0.25)
		if canPreload then
			self.PendingFirstTimeShot = {
				ChargeAlpha = chargeAlpha,
				CurveSign = curveSign,
				IsPower = isPower and (now >= self.PowerShotReadyAt),
				ExpiresAt = now + (Config.Actions.FirstTimeQueueWindow or 1.15),
			}
		end
	end
end

function PlayerController:_tryFlickUp(now: number, ball: BasePart?)
	if not self.Root or now < self.ActionCooldownUntil or self:_isInLobby() or self:_isPitchFrozen() then
		return
	end
	if not self.IsGrounded then
		return
	end

	local cfg = Config.Actions.FlickUp
	local arenaCenterZ = if self:_isPracticeMode() then PRACTICE_ARENA_Z else 0
	local flatCarry = Vector3.new(self.CurrentVel.X, 0, self.CurrentVel.Z)
	local playerSpeed = flatCarry.Magnitude
	local flickVel, flickSpin, flickDir = ShotPhysics.computeFlickUp(self.FacingDir, flatCarry)

	self.FacingDir = flickDir
	self.IsChargingShot = false
	self.IsPreloadingLoose = false
	self.IsPowerShot = false
	self.PendingFirstTimeShot = nil
	self:_hideTracer()

	local launchOrigin: Vector3
	if ball and (ball.Position - self.Root.Position).Magnitude <= 5.5 then
		launchOrigin = Vector3.new(ball.Position.X, math.max(ball.Position.Y, Config.Ball.Radius + 0.42), ball.Position.Z)
	else
		local leadForward = Config.Ball.FootLeadForward + 0.60 + math.min(playerSpeed * 0.11, 1.75)
		local limitX = (Config.Pitch.Width / 2) - Config.Ball.Radius - 0.1
		local limitZ = (Config.Pitch.Length / 2) - Config.Ball.Radius - 0.1
		launchOrigin = Vector3.new(
			math.clamp(self.Root.Position.X + flickDir.X * leadForward, -limitX, limitX),
			Config.Ball.Radius + 0.42,
			arenaCenterZ + math.clamp((self.Root.Position.Z - arenaCenterZ) + flickDir.Z * leadForward, -limitZ, limitZ)
		)
	end

	self.LocalReleaseLockUntil = now + 0.85
	self.ActionCooldownUntil = now + (cfg.Cooldown or 0.50)
	self.FreeAnimName = "FlickUp"
	self.FreeAnimEndTime = now + 0.34
	self:_setAnim("FlickUp", 0)
	self:_emitFootVFX("GrassFlecks", 6)

	if ball then
		self:_applyLocalKickPrediction(ball, launchOrigin, flickVel, flickSpin)
	end

	self.Remotes.Action:FireServer("FlickUp", {
		aimDir = flickDir,
		vel = flatCarry,
		launchOrigin = launchOrigin,
		pressTime = workspace:GetServerTimeNow(),
	})
end

function PlayerController:_tryJump(now: number)
	if not self.Root or not self.Character or self:_isPitchFrozen() or self:_isShowpieceOpen() then
		return
	end
	local mCfg = Config.Movement
	local jumpCd = mCfg.JumpCooldown or 0.42
	if not self.IsGrounded or (now - self.LastJumpTime) < jumpCd then
		return
	end

	local rootVel = self.Root.AssemblyLinearVelocity
	local preJumpVel = Vector3.new(rootVel.X, 0, rootVel.Z)
	local preJumpSpeed = preJumpVel.Magnitude
	local isMovingJump = preJumpSpeed > 2.8

	self.LastJumpTime = now
	self.JumpTakeoffGraceUntil = now + 0.16
	self.IsGrounded = false
	self.LandingCompression = 0
	self.FreeAnimName = nil
	self.FreeAnimEndTime = 0
	self:_emitFootVFX("DustPuff", 6)

	local launchVel: Vector3
	if isMovingJump then
		local carryFactor = mCfg.JumpHorizontalCarry or 0.62
		local maxAirSpeed = mCfg.JumpMaxHorizontalSpeed or 10.6
		local launchHorizSpeed = math.min(preJumpSpeed * carryFactor, maxAirSpeed)
		local horiz = preJumpVel.Unit * launchHorizSpeed
		self.AirMaxSpeed = math.max(launchHorizSpeed, 5.2)
		launchVel = Vector3.new(horiz.X, mCfg.JumpVelocity or 23.5, horiz.Z)

		self.LastJumpFoot = -self.LastJumpFoot
		self.ActiveJumpAnim = "JumpRun"
		self:_setAnim("JumpRun", self.LastJumpFoot)
	else
		local horiz = preJumpVel * 0.45
		self.AirMaxSpeed = mCfg.JumpStandingMaxAirSpeed or 4.2
		launchVel = Vector3.new(horiz.X, mCfg.StandingJumpVelocity or 24.5, horiz.Z)

		self.ActiveJumpAnim = "JumpStand"
		self:_setAnim("JumpStand", 0)
	end

	self.CurrentVel = Vector3.new(launchVel.X, 0, launchVel.Z)
	ActiveRagdollRig.applyVelocityKick(self.Character, launchVel, 0.78)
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
			if not self:_isPitchFrozen() and not self:_isShowpieceOpen() then
				self.CameraController:toggleViewMode()
			end
			return
		elseif InputConfig.matchesInput("ToggleMouseLock", input) then
			if not self:_isLockerOpen() and not self:_isShowpieceOpen() then
				self.CameraController:toggleMouseLock()
			end
			return
		end

		if input.KeyCode == Enum.KeyCode.T and self:_isPracticeMode() then
			self:resetLocalState()
			self.Remotes.Action:FireServer("ResetPlay", {})
			return
		end

		if self:_isPitchFrozen() then
			return
		end

		if self.State == "Launched" or self.State == "StandUp" then
			return
		end

		if InputConfig.matchesInput("Jump", input) then
			if self.Root and self.Humanoid and self.State == "Free" and not self:_isShowpieceOpen() then
				local now = os.clock()
				if self:_isInLobby() then
					self:_tryJump(now)
				else
					local ball = self:_getActiveBall()
					if not self:_hasPossession(ball) then
						self:_tryJump(now)
					end
				end
			end
			return
		end

		if InputConfig.matchesInput("FlickUp", input) or InputConfig.matchesInput("SlideTackle", input) then
			if self.Root and self.Humanoid and self.State == "Free" and not self:_isShowpieceOpen() then
				local now = os.clock()
				if self:_isInLobby() then
					self:_tryJump(now)
				else
					local ball = self:_getActiveBall()
					if self:_hasPossession(ball) then
						if InputConfig.matchesInput("FlickUp", input) then
							self:_tryFlickUp(now, ball)
						end
					else
						if InputConfig.matchesInput("SlideTackle", input) then
							self:_triggerSlideTackle(now)
						end
					end
				end
			end
			return
		end

		if self:_isInLobby() then
			return
		end

		if InputConfig.matchesInput("CurveLeftToggle", input) then
			self:_setCurveMode(if self.CurveMode == "Left" then "Off" else "Left")
			return
		elseif InputConfig.matchesInput("CurveRightToggle", input) then
			self:_setCurveMode(if self.CurveMode == "Right" then "Off" else "Right")
			return
		end

		if not self.Root or not self.Humanoid then
			return
		end

		local now = os.clock()

		if InputConfig.matchesInput("PowerShotMod", input) then
			self.RmbDown = true
			self.LastRmbDownTime = now
			if self.State == "Free" and self.IsChargingShot and now >= self.PowerShotReadyAt then
				self.IsPowerShot = true
			end
			return
		end

		if self.State ~= "Free" then
			return
		end

		local ball = self:_getActiveBall()
		local hasBall = self:_hasPossession(ball)

		if InputConfig.matchesInput("SkillBallRoll", input) then
			if hasBall then
				self:_trySkillMove("BallRoll", now, ball)
			end
			return
		elseif InputConfig.matchesInput("SkillElastico", input) then
			if hasBall then
				self:_trySkillMove("Elastico", now, ball)
			end
			return
		end

		if InputConfig.matchesInput("NormalShot", input) then
			self.LmbDown = true
			if now < self.ActionCooldownUntil then
				return
			end
			local isPowerChord = (self.RmbDown or ((now - self.LastRmbDownTime) <= 0.16))
				and (now >= self.PowerShotReadyAt)
			if hasBall then
				self.IsChargingShot = true
				self.IsPreloadingLoose = false
				self.PendingFirstTimeShot = nil
				self.IsPowerShot = isPowerChord
				self.ChargeStartTime = now
			else
				local canPreload = self:_canPreloadLooseBall(ball)
				if canPreload then
					self.IsChargingShot = true
					self.IsPreloadingLoose = true
					self.PendingFirstTimeShot = nil
					self.IsPowerShot = isPowerChord
					self.ChargeStartTime = now
				elseif self:_getAerialOption(ball) ~= nil then
					self.ChargeStartTime = now
					self.IsPowerShot = false
					self:_releaseShot()
				else
					self:_triggerStandingTackle(now)
				end
			end
			return
		end

		if InputConfig.matchesInput("StandingTackle", input) then
			if hasBall then
				return
			end
			self:_triggerStandingTackle(now)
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

-- Section 4: Ragdoll-Foot-Driven Ball Dribbling
-- Reads live world positions & swing velocities of the physical LeftFoot & RightFoot:
-- - During normal running/walking, each physical foot tap nudges the ball ahead with
--   real turf rolling inertia instead of locking the ball to a fixed air offset.
-- - During Ball Roll (X) & Elastico (C), guides the ball directly off the live
--   working ragdoll cleat so sole drags and outside/inside snaps track your actual foot.
function PlayerController:_updatePossessedBall(dt: number, ball: BasePart, root: BasePart, now: number)
	local glideF = ball:FindFirstChild("GlideGravityLift")
	if glideF and glideF:IsA("VectorForce") and glideF.Enabled then
		glideF.Enabled = false
	end
	local aeroF = ball:FindFirstChild("AeroMagnusForce")
	if aeroF and aeroF:IsA("VectorForce") and aeroF.Enabled then
		aeroF.Enabled = false
	end

	local fdCfg = Config.Ball.FootDribble
	local prevPos = ball.Position
	local groundY = Config.Ball.Radius + 0.02
	local arenaCenterZ = if self:_isPracticeMode() then PRACTICE_ARENA_Z else 0
	local limitX = (Config.Pitch.Width / 2) - Config.Ball.Radius - 0.05

	local function clampBallXZ(x: number, z: number): (number, number)
		local cx = math.clamp(x, -limitX, limitX)
		local inGoalMouthX = math.abs(cx) <= ((Config.Goal.Width / 2) - Config.Ball.Radius - 0.35)
		local limitZ = if inGoalMouthX
			then (Config.Pitch.Length / 2) + Config.Goal.Depth - Config.Ball.Radius
			else (Config.Pitch.Length / 2) - Config.Ball.Radius - 0.05
		local cz = arenaCenterZ + math.clamp(z - arenaCenterZ, -limitZ, limitZ)
		return cx, cz
	end

	-- Sample live physical LeftFoot & RightFoot world positions and velocities
	local leftFoot, rightFoot = self:_resolveFootParts()
	local safeDt = math.max(dt, 1 / 240)
	local leadDir = ShotPhysics.flatUnit(self.FacingDir)
	local rightDir = Vector3.new(-leadDir.Z, 0, leadDir.X)

	local leftToePos = if leftFoot
		then (leftFoot.Position + leftFoot.CFrame.LookVector * 0.24)
		else (root.Position - rightDir * 0.45 + Vector3.new(0, -3.2, 0))
	local rightToePos = if rightFoot
		then (rightFoot.Position + rightFoot.CFrame.LookVector * 0.24)
		else (root.Position + rightDir * 0.45 + Vector3.new(0, -3.2, 0))

	local leftFootVel = Vector3.zero
	if leftFoot then
		local physV = leftFoot.AssemblyLinearVelocity
		local fdV = if self.PrevLeftFootPos then ((leftToePos - self.PrevLeftFootPos) / safeDt) else physV
		leftFootVel = Vector3.new(physV.X * 0.55 + fdV.X * 0.45, 0, physV.Z * 0.55 + fdV.Z * 0.45)
	end
	local rightFootVel = Vector3.zero
	if rightFoot then
		local physV = rightFoot.AssemblyLinearVelocity
		local fdV = if self.PrevRightFootPos then ((rightToePos - self.PrevRightFootPos) / safeDt) else physV
		rightFootVel = Vector3.new(physV.X * 0.55 + fdV.X * 0.45, 0, physV.Z * 0.55 + fdV.Z * 0.45)
	end
	self.PrevLeftFootPos = leftToePos
	self.PrevRightFootPos = rightToePos

	-- Initialize dribble velocity softly on the first frame of possession (first-touch cushion)
	if not self.WasPossessingBall then
		local incoming = ball.AssemblyLinearVelocity
		local cushion = fdCfg.FirstTouchCushion or 0.52
		self.DribbleBallVel = Vector3.new(incoming.X, 0, incoming.Z) * cushion + self.CurrentVel * (1 - cushion)
	end

	-- 1. Aerial Trap Cushion Drop (ChestControl / KneeControl)
	local trapKind = (ball:GetAttribute("TrapKind") :: string?) or ""
	local trapTime = (ball:GetAttribute("TrapTime") :: number?) or 0
	local trapElapsed = math.max(0, workspace:GetServerTimeNow() - trapTime)

	local inChestTrap = (trapKind == "ChestControl") and (trapElapsed < 0.46)
	local inKneeTrap = (trapKind == "KneeControl") and (trapElapsed < 0.36)

	if inChestTrap or inKneeTrap then
		local targetY = groundY
		local forwardDist = Config.Ball.FootLeadForward
		local sideWeave = 0
		if inChestTrap then
			local u = trapElapsed / 0.46
			local chestY = root.Position.Y + 0.90
			if u <= 0.30 then
				local p = u / 0.30
				targetY = chestY + math.sin(p * math.pi) * 0.28
				forwardDist = 1.28 + 0.30 * p
			else
				local dropT = (u - 0.30) / 0.70
				targetY = chestY + (groundY - chestY) * (dropT * dropT)
				forwardDist = 1.58 + (forwardDist - 1.58) * dropT
			end
		else
			local u = trapElapsed / 0.36
			local kneeY = math.max(root.Position.Y - 1.05, groundY + 0.8)
			if u <= 0.32 then
				local p = u / 0.32
				targetY = kneeY + math.sin(p * math.pi) * 0.26
				forwardDist = 1.55 + 0.20 * p
				sideWeave = 0.34
			else
				local dropT = (u - 0.32) / 0.68
				targetY = kneeY + (groundY - kneeY) * (dropT * dropT)
				forwardDist = 1.75 + (forwardDist - 1.75) * dropT
				sideWeave = 0.34 * (1 - dropT * 0.4)
			end
		end

		local tx, tz = clampBallXZ(
			root.Position.X + leadDir.X * forwardDist + rightDir.X * sideWeave,
			root.Position.Z + leadDir.Z * forwardDist + rightDir.Z * sideWeave
		)
		local xzAlpha = 1 - math.exp(-26 * dt)
		local yAlpha = 1 - math.exp(-28 * dt)
		local nextPos = Vector3.new(
			prevPos.X + (tx - prevPos.X) * xzAlpha,
			math.max(prevPos.Y + (targetY - prevPos.Y) * yAlpha, groundY),
			prevPos.Z + (tz - prevPos.Z) * xzAlpha
		)
		self.DribbleBallVel = self.CurrentVel
		ball.CFrame = CFrame.new(nextPos) * ball.CFrame.Rotation
		ball.AssemblyLinearVelocity = Vector3.new(self.CurrentVel.X, 0, self.CurrentVel.Z)
		return
	end

	-- 2. Skill Move Foot-Coupled Ball Control (Ball Roll & Elastico follow the live working cleat!)
	local skill = self.ActiveSkill
	if self.State == "Skill" and skill then
		local u = math.clamp((now - skill.StartTime) / math.max(skill.Duration, 0.05), 0, 1)
		local sFwd = skill.ForwardDir
		local sRight = skill.RightDir
		-- Rolling/cutting RIGHT (+1) uses LeftFoot; rolling/cutting LEFT (-1) uses RightFoot
		local workFootPos = if skill.Side >= 0 then leftToePos else rightToePos

		local targetX: number
		local targetZ: number
		local followRate = 48

		if skill.Name == "BallRoll" then
			local cfg = Config.Actions.Skills.BallRoll
			local startSide = -skill.Side * 0.55
			local peakSide = skill.Side * (cfg.BallLateralOffset or 2.55)
			local arcSide: number
			local arcFwd: number
			if u <= 0.16 then
				arcSide = startSide
				arcFwd = 2.05
			elseif u <= 0.72 then
				local p = (u - 0.16) / 0.56
				local pEase = p * p * (3 - 2 * p)
				arcSide = startSide + (peakSide - startSide) * pEase
				arcFwd = (cfg.BallForwardOffset or 2.25) + math.sin(p * math.pi) * 0.30
			else
				local p = (u - 0.72) / 0.28
				arcSide = peakSide + (skill.Side * 1.05 - peakSide) * p
				arcFwd = (cfg.BallForwardOffset or 2.25) + 0.20 * p
			end

			local arcPos = root.Position + sFwd * arcFwd + sRight * arcSide
			-- Anchor ball directly under the sweeping physical cleat sole!
			local footAnchored = workFootPos + sFwd * 0.52 + sRight * (skill.Side * 0.42)
			local footWeight = if u < 0.78 then 0.62 else 0.35
			local blended = arcPos:Lerp(footAnchored, footWeight)
			targetX, targetZ = clampBallXZ(blended.X, blended.Z)
		else
			local cfg = Config.Actions.Skills.Elastico
			local feintFrac = cfg.FeintFraction or 0.40
			local feintPeak = -skill.Side * (cfg.FeintBallOffset or 2.45)
			local snapPeak = skill.Side * (cfg.SnapBallOffset or 2.75)
			local arcSide: number
			local arcFwd: number
			local footSideOff: number
			if u < feintFrac then
				local p = u / feintFrac
				local pEase = 1 - (1 - p) * (1 - p)
				arcSide = feintPeak * pEase
				arcFwd = 2.05 + 0.38 * pEase
				-- Outside edge of working boot pushes the fake
				footSideOff = -skill.Side * 0.68
			elseif u < 0.78 then
				local p = (u - feintFrac) / math.max(0.78 - feintFrac, 0.05)
				local whip = 1 - math.pow(1 - p, 3)
				arcSide = feintPeak + (snapPeak - feintPeak) * whip
				arcFwd = (cfg.BallForwardOffset or 2.55) + 0.45 * whip
				-- Inside edge of working boot whips the ball across
				footSideOff = skill.Side * 0.82
			else
				local p = (u - 0.78) / 0.22
				arcSide = snapPeak + (skill.Side * 1.10 - snapPeak) * p
				arcFwd = (cfg.BallForwardOffset or 2.55) + 0.45 - 0.25 * p
				footSideOff = skill.Side * 0.60
			end

			local arcPos = root.Position + sFwd * arcFwd + sRight * arcSide
			local footAnchored = workFootPos + sFwd * 0.75 + sRight * footSideOff
			local footWeight = if u < 0.78 then 0.58 else 0.30
			local blended = arcPos:Lerp(footAnchored, footWeight)
			targetX, targetZ = clampBallXZ(blended.X, blended.Z)
		end

		local xzAlpha = 1 - math.exp(-followRate * dt)
		local yAlpha = 1 - math.exp(-22 * dt)
		local nextPos = Vector3.new(
			prevPos.X + (targetX - prevPos.X) * xzAlpha,
			math.max(prevPos.Y + (groundY - prevPos.Y) * yAlpha, groundY),
			prevPos.Z + (targetZ - prevPos.Z) * xzAlpha
		)
		local stepFlat = Vector3.new(nextPos.X - prevPos.X, 0, nextPos.Z - prevPos.Z)
		self.DribbleBallVel = stepFlat / safeDt

		local nextRot = ball.CFrame.Rotation
		if stepFlat.Magnitude > 0.002 then
			local rollAxis = Vector3.yAxis:Cross(stepFlat.Unit)
			local rollAngle = stepFlat.Magnitude / Config.Ball.Radius
			nextRot = CFrame.fromAxisAngle(rollAxis, rollAngle) * nextRot
		end
		ball.CFrame = CFrame.new(nextPos) * nextRot
		ball.AssemblyLinearVelocity = Vector3.new(self.DribbleBallVel.X, 0, self.DribbleBallVel.Z)
		if stepFlat.Magnitude > 0.002 then
			local rollAxis = Vector3.yAxis:Cross(stepFlat.Unit)
			ball.AssemblyAngularVelocity = rollAxis * ((stepFlat.Magnitude / safeDt) / Config.Ball.Radius)
		end
		return
	end

	-- 3. Physical Ragdoll-Foot-Driven Ground Dribbling
	local playerVelFlat = Vector3.new(self.CurrentVel.X, 0, self.CurrentVel.Z)
	local pSpeed = playerVelFlat.Magnitude
	local moveDir = if pSpeed > 0.8 then (playerVelFlat / pSpeed) else leadDir

	-- Natural turf rolling deceleration between foot touches
	local rollDrag = fdCfg.TurfRollDrag or 2.65
	self.DribbleBallVel *= math.exp(-rollDrag * dt)

	local contactR = fdCfg.ContactRadius or 1.72
	local tapDebounce = fdCfg.FootTapDebounce or 0.13
	local ballFlatPos = Vector3.new(prevPos.X, 0, prevPos.Z)

	-- Check physical contact with BOTH ragdoll feet (LeftFoot = -1, RightFoot = +1)
	local function tryFootContact(footPos: Vector3, footVel: Vector3, sideSign: number, lastTapAt: number): number
		if (now - lastTapAt) < tapDebounce then
			return lastTapAt
		end
		-- Only kick/tap when the physical foot is near ground level
		if footPos.Y > (self.LastGroundY + 2.3) then
			return lastTapAt
		end
		local footFlat = Vector3.new(footPos.X, 0, footPos.Z)
		local toBall = ballFlatPos - footFlat
		local dist = toBall.Magnitude
		if dist > contactR then
			return lastTapAt
		end

		local relFootVel = footVel - self.DribbleBallVel
		local footSpeed = footVel.Magnitude
		local approaching = if dist > 0.05 then (relFootVel:Dot(toBall / dist) > 0.45) else true
		local movingForward = (pSpeed > 1.2) and (footVel:Dot(moveDir) > pSpeed * 0.45)

		if (approaching and footSpeed > 1.8) or movingForward then
			-- Blend actual physical foot swing direction with intended running direction
			local swingDir = if footSpeed > 2.0 then (footVel / footSpeed) else moveDir
			local pushDir = ShotPhysics.flatUnit(moveDir * 0.72 + swingDir * 0.28)
			local pushRight = Vector3.new(-pushDir.Z, 0, pushDir.X)

			local leadMult = fdCfg.TapSpeedLeadMult or 1.24
			local basePush = fdCfg.TapBasePush or 2.4
			local footBonus = math.min(footSpeed, 28) * (fdCfg.TapFootVelWeight or 0.26)
			local tapSpeed = math.clamp(pSpeed * leadMult + basePush + footBonus * 0.35, basePush, 24.5)

			-- Subtle alternating inward angle off the left vs right boot
			local weave = -sideSign * (fdCfg.TapSideWeave or 1.45) * math.clamp(pSpeed / 14, 0.25, 1.0)
			self.DribbleBallVel = pushDir * tapSpeed + pushRight * weave
			self.LastDribbleFootSide = sideSign

			if pSpeed > 11.5 then
				self:_emitFootVFX("GrassFlecks", 2)
			end
			return now
		end
		return lastTapAt
	end

	self.LastLeftFootTapAt = tryFootContact(leftToePos, leftFootVel, -1, self.LastLeftFootTapAt)
	self.LastRightFootTapAt = tryFootContact(rightToePos, rightFootVel, 1, self.LastRightFootTapAt)

	-- Compute the active physical foot pocket so sharp turns & stops stay responsive
	local leftFwdProj = Vector3.new(leftToePos.X - root.Position.X, 0, leftToePos.Z - root.Position.Z):Dot(moveDir)
	local rightFwdProj = Vector3.new(rightToePos.X - root.Position.X, 0, rightToePos.Z - root.Position.Z):Dot(moveDir)
	local leadingFootPos = if leftFwdProj >= rightFwdProj then leftToePos else rightToePos

	local pocketTarget: Vector3
	if pSpeed < 1.2 then
		-- Standing still: ball rests snugly right beside the dominant physical foot
		local restFoot = if self.LastDribbleFootSide < 0 then leftToePos else rightToePos
		local footPocket = Vector3.new(restFoot.X, 0, restFoot.Z) + leadDir * 1.15 + rightDir * (self.LastDribbleFootSide * 0.22)
		local rootPocket = Vector3.new(root.Position.X, 0, root.Position.Z) + leadDir * 1.85 + rightDir * (self.LastDribbleFootSide * 0.42)
		pocketTarget = footPocket:Lerp(rootPocket, 0.35)

		local err = pocketTarget - ballFlatPos
		local idleStiff = fdCfg.IdlePocketStiffness or 24.0
		self.DribbleBallVel += (err * idleStiff - self.DribbleBallVel * 9.0) * dt
	else
		-- Moving: pocket sits ahead of the leading physical foot along your stride direction
		local strideLead = 1.25 + math.min(pSpeed * 0.065, 1.05)
		local footPocket = Vector3.new(leadingFootPos.X, 0, leadingFootPos.Z) + moveDir * strideLead
		local rootPocket = Vector3.new(root.Position.X, 0, root.Position.Z) + moveDir * (Config.Ball.FootLeadForward + math.min(pSpeed * 0.045, 0.85))
		pocketTarget = footPocket:Lerp(rootPocket, 0.42)

		local err = pocketTarget - ballFlatPos
		local errDist = err.Magnitude
		local behindPlayer = (ballFlatPos - Vector3.new(root.Position.X, 0, root.Position.Z)):Dot(moveDir) < 0.35

		-- Only hook the ball back softly when it drifts out of the natural foot stride zone
		-- or falls behind you on a sharp direction cut (preserving free rolling between taps!)
		if errDist > 1.35 or behindPlayer then
			local hookGain = fdCfg.HookStiffness or 38.0
			if behindPlayer then
				hookGain *= 1.55
			end
			local relVel = self.DribbleBallVel - playerVelFlat
			local hookAccel = err * hookGain - relVel * (fdCfg.HookDamping or 6.8)
			if hookAccel.Magnitude > 85 then
				hookAccel = hookAccel.Unit * 85
			end
			self.DribbleBallVel += hookAccel * dt
		end
	end

	-- Integrate real rolling motion
	local nextFlatX = prevPos.X + self.DribbleBallVel.X * dt
	local nextFlatZ = prevPos.Z + self.DribbleBallVel.Z * dt

	-- Soft control leash: guarantees the ball never drifts out of dribbling reach on extreme cuts
	local maxLeash = fdCfg.MaxPocketRadius or 3.45
	local rootFlatX, rootFlatZ = root.Position.X, root.Position.Z
	local dxRoot = nextFlatX - rootFlatX
	local dzRoot = nextFlatZ - rootFlatZ
	local rootDist = math.sqrt(dxRoot * dxRoot + dzRoot * dzRoot)
	if rootDist > maxLeash then
		local scale = maxLeash / rootDist
		nextFlatX = rootFlatX + dxRoot * scale
		nextFlatZ = rootFlatZ + dzRoot * scale
		-- Redirect outward radial velocity gently back along player velocity
		local outDir = Vector3.new(dxRoot / rootDist, 0, dzRoot / rootDist)
		local radialOut = self.DribbleBallVel:Dot(outDir) - playerVelFlat:Dot(outDir)
		if radialOut > 0 then
			self.DribbleBallVel -= outDir * (radialOut * 0.85)
		end
	end

	-- Prevent the ball from overlapping inside the player's torso/root center
	local minClear = 1.18
	local dxClear = nextFlatX - rootFlatX
	local dzClear = nextFlatZ - rootFlatZ
	local clearDist = math.sqrt(dxClear * dxClear + dzClear * dzClear)
	if clearDist < minClear then
		local pushOut = if clearDist > 0.05 then Vector3.new(dxClear / clearDist, 0, dzClear / clearDist) else leadDir
		nextFlatX = rootFlatX + pushOut.X * minClear
		nextFlatZ = rootFlatZ + pushOut.Z * minClear
	end

	nextFlatX, nextFlatZ = clampBallXZ(nextFlatX, nextFlatZ)

	local yAlpha = 1 - math.exp(-18 * dt)
	local nextY = math.max(prevPos.Y + (groundY - prevPos.Y) * yAlpha, groundY)
	local nextPos = Vector3.new(nextFlatX, nextY, nextFlatZ)
	local stepFlat = Vector3.new(nextPos.X - prevPos.X, 0, nextPos.Z - prevPos.Z)

	local nextRot = ball.CFrame.Rotation
	if stepFlat.Magnitude > 0.0015 then
		local rollAxis = Vector3.yAxis:Cross(stepFlat.Unit)
		local rollAngle = stepFlat.Magnitude / Config.Ball.Radius
		nextRot = CFrame.fromAxisAngle(rollAxis, rollAngle) * nextRot
	end

	ball.CFrame = CFrame.new(nextPos) * nextRot
	ball.AssemblyLinearVelocity = Vector3.new(self.DribbleBallVel.X, 0, self.DribbleBallVel.Z)
	if stepFlat.Magnitude > 0.0015 then
		local rollAxis = Vector3.yAxis:Cross(stepFlat.Unit)
		ball.AssemblyAngularVelocity = rollAxis * ((stepFlat.Magnitude / safeDt) / Config.Ball.Radius)
	else
		ball.AssemblyAngularVelocity = Vector3.zero
	end
end

-- Soft physical boundary containment: only intervenes if actually outside the arena bounds
function PlayerController:_enforceSoftArenaBounds(root: BasePart, inLobby: boolean, arenaCenterZ: number)
	local pos = root.Position
	local cx, cz = if inLobby
		then clampRootXZToLobby(pos.X, pos.Z)
		else clampRootXZToPitch(pos.X, pos.Z, arenaCenterZ)
	local dx = cx - pos.X
	local dz = cz - pos.Z
	if (dx * dx + dz * dz) > 0.01 then
		root.CFrame = CFrame.new(cx, pos.Y, cz) * root.CFrame.Rotation
		local v = root.AssemblyLinearVelocity
		local nx = if math.abs(dx) > 0.05 then 0 else v.X
		local nz = if math.abs(dz) > 0.05 then 0 else v.Z
		root.AssemblyLinearVelocity = Vector3.new(nx, v.Y, nz)
	end
end

-- Core physical bipedal driver: applies dual-foot leg suspension spring force,
-- physical horizontal locomotion force, and springy upright/lean/bob alignment.
function PlayerController:_stepBipedalPhysics(
	dt: number,
	now: number,
	root: BasePart,
	baseFloorY: number,
	desiredVelXZ: Vector3,
	moveGain: number,
	baseTargetHeight: number,
	extraPitchRad: number,
	extraRollRad: number,
	supportScale: number,
	inLobby: boolean,
	arenaCenterZ: number
)
	self:_ensureBipedalActuators()
	local vf = self.DriveForce
	local ao = self.UprightAlign
	if not vf or not ao then
		return
	end

	local bpCfg = Config.BipedalPhysics
	if (now - self.LastMassCheck) >= 1.0 then
		self.LastMassCheck = now
		self.TotalBodyMass = ActiveRagdollRig.computeTotalBodyMass(self.Character)
	end
	local mass = self.TotalBodyMass

	self:_refreshFootRayFilter(now)
	local rootVel = root.AssemblyLinearVelocity
	local flatVel = Vector3.new(rootVel.X, 0, rootVel.Z)
	local flatSpeed = flatVel.Magnitude

	if self.LandingCompression > 0.001 then
		self.LandingCompression *= math.exp(-(bpCfg.LandingDecayRate or 6.5) * dt)
		if self.LandingCompression < 0.004 then
			self.LandingCompression = 0
		end
	end

	if self.IsGrounded and flatSpeed > 0.8 and self.State == "Free" then
		self.StridePhase += dt * (4.8 + flatSpeed * 0.42)
	end

	local hasFloor, groundY = self:_sampleDualFootGround(root, baseFloorY)
	self.LastGroundY = groundY
	local heightAboveGround = root.Position.Y - groundY

	local maxSupport = bpCfg.MaxLegSupportHeight or 4.35
	local inTakeoffGrace = now < self.JumpTakeoffGraceUntil
	local wasGrounded = self.IsGrounded

	if inTakeoffGrace then
		self.IsGrounded = false
	elseif hasFloor and heightAboveGround <= maxSupport and rootVel.Y <= 9.0 then
		self.IsGrounded = true
	else
		self.IsGrounded = false
	end

	if not self.IsGrounded then
		self.LastAirVelY = rootVel.Y
	elseif not wasGrounded then
		local impact = math.clamp(-self.LastAirVelY, 0, 45)
		if impact > 5.5 then
			local maxSquash = bpCfg.LandingSquashMax or 0.58
			self.LandingCompression = math.max(self.LandingCompression, math.clamp(impact / 28, 0.16, maxSquash))
			self:_emitFootVFX("DustPuff", 5)
		end
		self.LastAirVelY = 0
		if self.ActiveJumpAnim ~= nil then
			self.ActiveJumpAnim = nil
			local char = self.Character
			if char then
				local curAnim = char:GetAttribute("AnimState")
				if curAnim == "JumpRun" or curAnim == "JumpStand" then
					self:_setAnim("Idle", 0)
				end
			end
		end
	end

	local forceY = 0
	local grav = Workspace.Gravity
	if self.IsGrounded then
		local speedNorm = math.clamp(flatSpeed / math.max(Config.Movement.SprintSpeed or 17.2, 1), 0, 1)
		local bobAmp = (bpCfg.StrideBobAmplitude or 0.16) * speedNorm * (if self.State == "Free" then 1 else 0)
		local strideBounce = (math.abs(math.sin(self.StridePhase)) - 0.45) * bobAmp
		local targetY = groundY + baseTargetHeight + strideBounce - self.LandingCompression

		local heightErr = targetY - root.Position.Y
		local stiff = (bpCfg.SuspensionStiffness or 195) * supportScale
		local damp = (bpCfg.SuspensionDamping or 21) * (0.65 + 0.35 * supportScale)
		local springAccelY = stiff * heightErr - damp * rootVel.Y
		local clampedAccelY = math.clamp(springAccelY, -52, 145)
		forceY = mass * (grav + clampedAccelY)

		local minSafeY = groundY + 1.15
		if root.Position.Y < minSafeY then
			root.CFrame = CFrame.new(root.Position.X, minSafeY, root.Position.Z) * root.CFrame.Rotation
			if rootVel.Y < 0 then
				root.AssemblyLinearVelocity = Vector3.new(rootVel.X, 0, rootVel.Z)
			end
		end
	else
		local airGrav = Config.Movement.JumpGravity or 82
		forceY = mass * (grav - airGrav)
	end

	local effGain = if self.IsGrounded then moveGain else (bpCfg.AirForceGain or 3.6)
	local velErrX = desiredVelXZ.X - rootVel.X
	local velErrZ = desiredVelXZ.Z - rootVel.Z
	local maxAcc = bpCfg.MaxHorizontalAccel or 95
	local accelVec = Vector3.new(velErrX * effGain, 0, velErrZ * effGain)
	if accelVec.Magnitude > maxAcc then
		accelVec = accelVec.Unit * maxAcc
	end
	local forceX = mass * accelVec.X
	local forceZ = mass * accelVec.Z

	vf.Enabled = true
	vf.Force = Vector3.new(forceX, forceY, forceZ)

	local rawAccel = (flatVel - self.PrevPhysVel) / math.max(dt, 1 / 240)
	self.PrevPhysVel = flatVel

	local fwd = ShotPhysics.flatUnit(self.FacingDir)
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	local fwdSpeed = flatVel:Dot(fwd)
	local fwdAccel = math.clamp(rawAccel:Dot(fwd), -45, 45)
	local latAccel = math.clamp(rawAccel:Dot(right), -45, 45)

	local maxLean = math.rad(bpCfg.ForwardLeanMaxDeg or 12.5)
	local maxBank = math.rad(bpCfg.TurnBankMaxDeg or 10.0)
	local speedNorm = math.clamp(fwdSpeed / math.max(Config.Movement.SprintSpeed or 17.2, 1), -0.5, 1.2)

	local targetPitch = -math.clamp(speedNorm * math.rad(7.5) + (fwdAccel / 45) * math.rad(6.0), -maxLean, maxLean)
		- self.LandingCompression * math.rad(16)
		+ extraPitchRad

	local strideRock = if (self.IsGrounded and self.State == "Free" and flatSpeed > 1.2)
		then math.sin(self.StridePhase) * math.rad(bpCfg.StrideRollDeg or 4.2) * math.min(1, flatSpeed / 12)
		else 0
	local targetRoll = math.clamp(-(latAccel / 45) * maxBank, -maxBank, maxBank) + strideRock + extraRollRad

	local tiltAlpha = 1 - math.exp(-12 * dt)
	self.SmoothedPitchRad += (targetPitch - self.SmoothedPitchRad) * tiltAlpha
	self.SmoothedRollRad += (targetRoll - self.SmoothedRollRad) * tiltAlpha

	local yawCF = CFrame.lookAt(Vector3.zero, fwd)
	ao.CFrame = yawCF * CFrame.Angles(self.SmoothedPitchRad, 0, self.SmoothedRollRad)
	ao.Responsiveness = (bpCfg.UprightResponsiveness or 17) * (0.55 + 0.45 * supportScale)
	ao.MaxTorque = mass * (bpCfg.UprightTorquePerMass or 460) * supportScale
	ao.Enabled = true

	self:_enforceSoftArenaBounds(root, inLobby, arenaCenterZ)
end

function PlayerController:update(dt: number)
	local char = self.Character
	local hum = self.Humanoid
	local root = self.Root
	if not char or not hum or not root or not root.Parent then
		self:_hideBallIndicators()
		return
	end

	local isPractice = self:_isPracticeMode()
	local inLobby = self:_isInLobby()
	local pitchFrozen = self:_isPitchFrozen()
	local matchPhase = (workspace:GetAttribute("MatchPhase") :: string?) or ""
	local baseFloorY = if inLobby then (Config.Lobby.Center.Y or 120) else 0
	local arenaCenterZ = if isPractice then PRACTICE_ARENA_Z else 0
	local bpCfg = Config.BipedalPhysics
	local now = os.clock()

	if inLobby or matchPhase == "Halftime" or matchPhase == "Fulltime" or matchPhase == "Waiting" then
		self:resetAbilityCooldowns()
	elseif isPractice then
		self.PowerShotReadyAt = 0
	end

	if inLobby or pitchFrozen then
		self.IsChargingShot = false
		self.IsPreloadingLoose = false
		self.PendingFirstTimeShot = nil
		self.IsPowerShot = false
		self.ActiveSkill = nil
		self.SkillImmuneUntil = 0
		self.WasPossessingBall = false
		self:_hideBallIndicators()
	end

	if pitchFrozen then
		self.CurrentVel = Vector3.zero
		self:_stepBipedalPhysics(
			dt,
			now,
			root,
			baseFloorY,
			Vector3.zero,
			16.0,
			bpCfg.StandHeight or STANDING_GROUND_Y,
			0,
			0,
			1.0,
			inLobby,
			arenaCenterZ
		)
		char:SetAttribute("MoveSpeed", 0)
		char:SetAttribute("IsSprinting", false)
		char:SetAttribute("ChargeAlpha", 0)
		self.CameraController:setShotPresentation(false, 0, false)
		self:_updateShootingModelTransparency(dt, false)
		return
	end

	if self.State ~= "Launched" and char:GetAttribute("ActiveRagdollEnabled") == true then
		if not hum.PlatformStand then
			ActiveRagdollRig.configureHumanoidForBipedal(char)
		end
	end

	local ball = self:_getActiveBall()
	local hasBall = self:_hasPossession(ball)
	local moveDir = if (self.State == "Launched" or self.State == "StandUp") then Vector3.zero else self:_getMoveInput()
	local isCharRagdolled = (char:GetAttribute("IsRagdolled") == true)

	local liveRootVel = root.AssemblyLinearVelocity
	self.CurrentVel = Vector3.new(liveRootVel.X, 0, liveRootVel.Z)

	if
		not inLobby
		and not hasBall
		and ball
		and self.State == "Free"
		and not isCharRagdolled
		and now >= self.LocalReleaseLockUntil
		and (now - self.LastClaimRequestAt) >= 0.10
		and not self.IsPreloadingLoose
		and self.PendingFirstTimeShot == nil
		and self:_isBallLoose(ball)
	then
		local bPos = ball.Position
		local flatDist = Vector3.new(bPos.X - root.Position.X, 0, bPos.Z - root.Position.Z).Magnitude
		local relY = bPos.Y - (root.Position.Y - STANDING_GROUND_Y)
		if
			flatDist <= (Config.Ball.ClaimRange or 6.0)
			and relY >= -0.5
			and relY <= (Config.Ball.ClaimMaxHeight or 6.4)
			and ball.AssemblyLinearVelocity.Magnitude <= (Config.Ball.ClaimMaxSpeed or 80)
		then
			self.LastClaimRequestAt = now
			self.Remotes.Action:FireServer("ClaimBall", { pos = root.Position })
		end
	end

	if self.FreeAnimEndTime > 0 and now >= self.FreeAnimEndTime then
		local expected = self.FreeAnimName
		self.FreeAnimName = nil
		self.FreeAnimEndTime = 0
		if expected and char:GetAttribute("AnimState") == expected then
			self:_setAnim("Idle", 0)
		end
	end

	local preloadFlatDist = 999
	if self.IsChargingShot and not inLobby then
		if self.IsPreloadingLoose then
			if hasBall then
				self.IsPreloadingLoose = false
			else
				local canKeep, dist = self:_canPreloadLooseBall(ball, (Config.Actions.PreloadMaxDistance or 26) + 2.5, 0.25)
				preloadFlatDist = dist
				if not canKeep then
					self.IsChargingShot = false
					self.IsPreloadingLoose = false
					self.IsPowerShot = false
					self:_hideTracer()
				end
			end
		elseif not hasBall then
			self.IsChargingShot = false
			self.IsPowerShot = false
			self:_hideTracer()
		end
	end

	local pending = self.PendingFirstTimeShot
	if pending and not inLobby then
		if now >= pending.ExpiresAt or self.State ~= "Free" or not ball then
			self.PendingFirstTimeShot = nil
		elseif not hasBall and not self:_isBallLoose(ball) then
			self.PendingFirstTimeShot = nil
		elseif now >= self.ActionCooldownUntil then
			if self:_executeStrike(ball, pending.ChargeAlpha, pending.CurveSign, pending.IsPower, now) then
				self.PendingFirstTimeShot = nil
				hasBall = false
			end
		end
	end

	if
		not inLobby
		and self.State == "Free"
		and ball
		and (not hasBall)
		and (self.IsPreloadingLoose or self.PendingFirstTimeShot ~= nil)
		and UserInputService:IsKeyDown(Enum.KeyCode.W)
		and not UserInputService:IsKeyDown(Enum.KeyCode.S)
	then
		moveDir = self:_getBallHomingMoveDir(ball)
	end

	local isSprinting = false
	local wantsSprint = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
	local isExhausted = now < self.ExhaustedUntil

	if self.State == "Launched" then
		if self.DriveForce and self.DriveForce.Enabled then
			self.DriveForce.Enabled = false
			self.DriveForce.Force = Vector3.zero
		end
		if self.UprightAlign and self.UprightAlign.Enabled then
			self.UprightAlign.Enabled = false
		end
		if not hum.PlatformStand then
			hum.PlatformStand = true
		end
		hum:Move(Vector3.zero, false)

		local pastMinLock = now >= self.LaunchMinEndTime
		local settledOnTurf = pastMinLock
			and (root.Position.Y <= (baseFloorY + 4.3))
			and (root.AssemblyLinearVelocity.Magnitude < 3.8)
		local fellOut = root.Position.Y < (baseFloorY - 8)

		if settledOnTurf or now >= self.StateEndTime or fellOut then
			local recoverX = math.clamp(root.Position.X, -(Config.Pitch.Width / 2) + 3, (Config.Pitch.Width / 2) - 3)
			local recoverZ = arenaCenterZ + math.clamp(root.Position.Z - arenaCenterZ, -(Config.Pitch.Length / 2) + 3, (Config.Pitch.Length / 2) - 3)
			RagdollUtil.setRagdoll(char, false)
			local startY = math.max(root.Position.Y, baseFloorY + 2.05)
			if fellOut then
				startY = baseFloorY + 2.4
			end
			root.CFrame = CFrame.new(recoverX, startY, recoverZ) * root.CFrame.Rotation
			ActiveRagdollRig.resetVelocities(char)
			self.State = "StandUp"
			self.StandUpStartTime = now
			self.StandUpDuration = self.LaunchStandUpDuration
			self.StateEndTime = now + self.LaunchStandUpDuration
			self:_setAnim("StandUp", 0)
			self:_emitFootVFX("DustPuff", 10)
		end
	elseif self.State == "StandUp" then
		self.Stamina = math.min(Config.Movement.MaxStamina, self.Stamina + (Config.Movement.StaminaRegenPerSec * 0.5) * dt)
		local u = math.clamp((now - self.StandUpStartTime) / math.max(self.StandUpDuration, 0.1), 0, 1)
		local ramp = 0.22 + 0.78 * (u * u * (3 - 2 * u))
		local standH = bpCfg.StandHeight or STANDING_GROUND_Y
		local curTargetH = 2.15 + (standH - 2.15) * ramp
		self:_stepBipedalPhysics(dt, now, root, baseFloorY, Vector3.zero, 9.0, curTargetH, 0, 0, ramp, inLobby, arenaCenterZ)
		if now >= self.StateEndTime then
			self.State = "Free"
			self.ActionCooldownUntil = now + 0.12
			self:_setAnim("Idle", 0)
		end
	elseif self.State == "Slide" then
		self.Stamina = math.min(Config.Movement.MaxStamina, self.Stamina + (Config.Movement.StaminaRegenPerSec * 0.5) * dt)
		local remain = math.max(0, self.StateEndTime - now)
		local ratio = math.clamp(remain / Config.Actions.SlideTackle.SlideDuration, 0.30, 1)
		local slideTargetVel = self.SlideDir * (Config.Actions.SlideTackle.SlideSpeed * ratio)
		self:_stepBipedalPhysics(
			dt,
			now,
			root,
			baseFloorY,
			slideTargetVel,
			10.5,
			bpCfg.SlideHeight or 1.95,
			math.rad(28),
			math.rad(-10),
			0.85,
			inLobby,
			arenaCenterZ
		)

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
		self.Stamina = math.min(Config.Movement.MaxStamina, self.Stamina + (Config.Movement.StaminaRegenPerSec * 0.5) * dt)
		self:_stepBipedalPhysics(
			dt,
			now,
			root,
			baseFloorY,
			Vector3.zero,
			5.2,
			2.10,
			math.rad(16),
			0,
			0.65,
			inLobby,
			arenaCenterZ
		)
		if now >= self.StateEndTime then
			self.State = "StandUp"
			self.StandUpStartTime = now
			self.StandUpDuration = Config.Actions.SlideTackle.StandUpDuration
			self.StateEndTime = now + Config.Actions.SlideTackle.StandUpDuration
			self:_setAnim("StandUp", 0)
		end
	elseif self.State == "Skill" then
		self.Stamina = math.min(Config.Movement.MaxStamina, self.Stamina + (Config.Movement.StaminaRegenPerSec * 0.4) * dt)
		local skill = self.ActiveSkill
		if not skill or not hasBall or now >= self.StateEndTime then
			self.ActiveSkill = nil
			self.State = "Free"
			self:_setAnim("Idle", 0)
		else
			local u = math.clamp((now - skill.StartTime) / math.max(skill.Duration, 0.05), 0, 1)
			local skillVel: Vector3
			local desiredFace = skill.ForwardDir
			local extraRoll = 0

			if skill.Name == "BallRoll" then
				local cfg = Config.Actions.Skills.BallRoll
				local latBell = math.sin(u * math.pi)
				local latSpd = (cfg.LateralSpeed or 20.0) * (0.35 + 0.85 * latBell)
				local fwdSpd = cfg.ForwardSpeed or 10.5
				skillVel = skill.RightDir * (skill.Side * latSpd) + skill.ForwardDir * fwdSpd
				desiredFace = ShotPhysics.flatUnit(skill.ForwardDir + skill.RightDir * (skill.Side * 0.22 * latBell))
				extraRoll = -skill.Side * math.rad(11) * latBell
			else
				local cfg = Config.Actions.Skills.Elastico
				local feintFrac = cfg.FeintFraction or 0.40
				if u < feintFrac then
					local p = u / feintFrac
					local feintLat = (cfg.FeintLateralSpeed or 11.5) * math.sin(p * math.pi)
					skillVel = skill.RightDir * (-skill.Side * feintLat) + skill.ForwardDir * 9.5
					desiredFace = ShotPhysics.flatUnit(skill.ForwardDir - skill.RightDir * (skill.Side * 0.28 * p))
					extraRoll = skill.Side * math.rad(14) * math.sin(p * math.pi)
				else
					if not skill.SnapEmitted then
						skill.SnapEmitted = true
						self:_emitFootVFX("GrassFlecks", 12)
					end
					local p = (u - feintFrac) / math.max(1 - feintFrac, 0.05)
					local burstEnv = 0.45 + 0.75 * math.sin(p * math.pi)
					local burstLat = (cfg.BurstLateralSpeed or 26.5) * burstEnv
					local burstFwd = (cfg.BurstForwardSpeed or 18.0) * (0.70 + 0.30 * p)
					skillVel = skill.RightDir * (skill.Side * burstLat) + skill.ForwardDir * burstFwd
					desiredFace = ShotPhysics.flatUnit(skill.ForwardDir + skill.RightDir * (skill.Side * 0.42))
					extraRoll = -skill.Side * math.rad(16) * math.sin(p * math.pi)
				end
			end

			self.FacingDir = rotateYawToward(self.FacingDir, desiredFace, 24, dt)
			self:_stepBipedalPhysics(
				dt,
				now,
				root,
				baseFloorY,
				skillVel,
				bpCfg.SkillForceGain or 16.5,
				(bpCfg.StandHeight or STANDING_GROUND_Y) - 0.10,
				math.rad(-6),
				extraRoll,
				1.05,
				inLobby,
				arenaCenterZ
			)
		end
	elseif self.State == "Action" then
		self.Stamina = math.min(Config.Movement.MaxStamina, self.Stamina + (Config.Movement.StaminaRegenPerSec * 0.5) * dt)
		self:_stepBipedalPhysics(
			dt,
			now,
			root,
			baseFloorY,
			self.CurrentVel * 0.65,
			6.5,
			bpCfg.StandHeight or STANDING_GROUND_Y,
			0,
			0,
			1.0,
			inLobby,
			arenaCenterZ
		)
		if now >= self.StateEndTime then
			self.State = "Free"
			self:_setAnim("Idle", 0)
		end
	else
		local isAirborne = not self.IsGrounded
		if wantsSprint and not isExhausted and not isAirborne and moveDir.Magnitude > 0.1 and self.Stamina > 1 then
			isSprinting = true
			self.Stamina = math.max(0, self.Stamina - Config.Movement.StaminaDrainPerSec * dt)
			if self.Stamina <= 0.1 then
				self.ExhaustedUntil = now + Config.Movement.StaminaExhaustCooldown
				isSprinting = false
			end
		else
			self.Stamina = math.min(Config.Movement.MaxStamina, self.Stamina + Config.Movement.StaminaRegenPerSec * dt)
		end

		local desiredVelXZ = Vector3.zero
		local gain = bpCfg.MoveForceGain or 11.5

		if isAirborne then
			if moveDir.Magnitude > 0.1 then
				desiredVelXZ = moveDir * self.AirMaxSpeed
			else
				desiredVelXZ = self.CurrentVel
			end
		else
			local targetSpeed = if isSprinting then Config.Movement.SprintSpeed else Config.Movement.WalkSpeed
			if hasBall then
				targetSpeed *= Config.Movement.DribbleSpeedMultiplier
			end
			if self.IsChargingShot and not self.IsPreloadingLoose then
				targetSpeed *= 0.76
			end

			desiredVelXZ = moveDir * targetSpeed

			if moveDir.Magnitude > 0.1 then
				local curSpeed = self.CurrentVel.Magnitude
				local turnDot = if curSpeed > 1.2 then self.CurrentVel.Unit:Dot(moveDir) else 1.0
				if curSpeed > 1.2 and turnDot < 0.45 then
					local cutSeverity = (0.45 - turnDot) / 1.45
					gain *= (1.0 + cutSeverity * 0.45)
					if cutSeverity > 0.60 and curSpeed > 10.0 and (now - self.LastCutFleckTime) >= 0.16 then
						self.LastCutFleckTime = now
						self:_emitFootVFX("GrassFlecks", 3)
					end
				end
			else
				gain *= 1.12
			end
		end

		local turnRate = if isAirborne then (Config.Movement.TurnResponsiveness * 0.42) else Config.Movement.TurnResponsiveness
		if self.CurrentVel.Magnitude > 0.6 or moveDir.Magnitude > 0.1 then
			local faceGoal = if self.IsChargingShot
				then self.CameraController:getPlanarForward()
				elseif moveDir.Magnitude > 0.1 then moveDir
				else self.CurrentVel.Unit
			self.FacingDir = rotateYawToward(self.FacingDir, faceGoal, turnRate, dt)
		elseif self.IsChargingShot or hasBall then
			self.FacingDir = rotateYawToward(self.FacingDir, self.CameraController:getPlanarForward(), if isAirborne then 7 else 13, dt)
		end

		self:_stepBipedalPhysics(
			dt,
			now,
			root,
			baseFloorY,
			desiredVelXZ,
			gain,
			bpCfg.StandHeight or STANDING_GROUND_Y,
			0,
			0,
			1.0,
			inLobby,
			arenaCenterZ
		)
	end

	local postVel = root.AssemblyLinearVelocity
	self.CurrentVel = Vector3.new(postVel.X, 0, postVel.Z)

	if hasBall and ball and not inLobby then
		self:_updatePossessedBall(dt, ball, root, now)
		self.WasPossessingBall = true
	else
		self.WasPossessingBall = false
		self.PrevLeftFootPos = nil
		self.PrevRightFootPos = nil
	end

	local moveSpeed = if (self.State == "Free" or self.State == "Skill") then self.CurrentVel.Magnitude else 0
	local chargeAlpha = if self.IsChargingShot and not inLobby then self:_getChargeAlpha(now) else 0
	local curveSign = if inLobby then 0 else self:_getCurveSign()

	local isShootingPose = (not inLobby) and (
		self.IsChargingShot
		or (self.State == "Action" and (
			(char:GetAttribute("AnimState") == "NormalShot")
			or (char:GetAttribute("AnimState") == "CurveShot")
			or (char:GetAttribute("AnimState") == "PowerShot")
			or (char:GetAttribute("AnimState") == "Volley")
			or (char:GetAttribute("AnimState") == "BicycleKick")
		))
	)
	self:_updateShootingModelTransparency(dt, isShootingPose)

	self.CameraController:setShotPresentation(self.IsChargingShot and not inLobby, curveSign, self.IsPowerShot and not inLobby)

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

	local aerialOption = if (self.State == "Free" and not inLobby) then self:_getAerialOption(ball) else nil
	local powerRemain = math.max(0, self.PowerShotReadyAt - now)
	local slideRemain = math.max(0, self.SlideTackleReadyAt - now)
	local pokeRemain = math.max(0, self.StandingTackleReadyAt - now)
	local skillRemain = if self.State == "Skill" then 0 else math.max(0, self.SkillReadyAt - now)
	local localImmune = math.max(0, self.SkillImmuneUntil - now)
	local serverImmuneAttr = char:GetAttribute("SkillImmuneUntil")
	local serverImmune = if typeof(serverImmuneAttr) == "number"
		then math.max(0, serverImmuneAttr - workspace:GetServerTimeNow())
		else 0
	local skillImmuneRemain = math.max(localImmune, serverImmune)

	self.HUD:updateMeters(
		self.Stamina / Config.Movement.MaxStamina,
		isExhausted,
		chargeAlpha,
		curveSign ~= 0,
		self.IsPowerShot,
		aerialOption,
		hasBall,
		powerRemain,
		slideRemain,
		pokeRemain,
		skillRemain,
		skillImmuneRemain
	)

	if ball and not inLobby then
		local h = math.max(0, ball.Position.Y - Config.Ball.Radius)
		local ringScale = math.clamp(1.9 + h * 0.15, 1.7, 4.4)
		self.BallShadow.Size = Vector3.new(0.05, ringScale, ringScale)
		self.BallShadow.CFrame = CFrame.new(ball.Position.X, 0.04, ball.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
		self.BallShadow.Color = if aerialOption == "BicycleKick"
			then Color3.fromRGB(224, 114, 42)
			elseif aerialOption == "Volley" then Color3.fromRGB(228, 184, 52)
			else Color3.fromRGB(24, 34, 44)
		self.BallShadow.Transparency = if hasBall then 1 elseif aerialOption then 0.30 else math.clamp(0.54 + h * 0.03, 0.54, 0.85)

		if skillImmuneRemain > 0.02 then
			local pulse = 0.5 + 0.5 * math.sin(now * 16)
			local shieldSize = 3.25 + 0.45 * pulse
			local isElastico = self.LastSkillName == "Elastico" or (char:GetAttribute("ActiveSkillName") == "Elastico")
			self.PossessionRing.Material = Enum.Material.Neon
			self.PossessionRing.Color = if isElastico then Color3.fromRGB(255, 206, 68) else Color3.fromRGB(72, 232, 255)
			self.PossessionRing.Size = Vector3.new(0.06, shieldSize, shieldSize)
			self.PossessionRing.CFrame = CFrame.new(root.Position.X, 0.06, root.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
			self.PossessionRing.Transparency = 0.22 + 0.14 * (1 - pulse)
		elseif hasBall then
			self.PossessionRing.Material = Enum.Material.SmoothPlastic
			self.PossessionRing.Color = Color3.fromRGB(238, 244, 250)
			self.PossessionRing.Size = Vector3.new(0.04, 2.5, 2.5)
			self.PossessionRing.CFrame = CFrame.new(ball.Position.X, 0.05, ball.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
			self.PossessionRing.Transparency = 0.55
		else
			self.PossessionRing.Transparency = 1
		end

		if self.IsChargingShot and self.State == "Free" and (hasBall or self.IsPreloadingLoose) then
			local camAim = self.CameraController:getAimDirection()
			local launchOrigin = if hasBall and (ball.Position - root.Position).Magnitude <= 5.5
				then Vector3.new(ball.Position.X, math.max(ball.Position.Y, Config.Ball.Radius + 0.06), ball.Position.Z)
				elseif hasBall then ShotPhysics.computeLaunchOrigin(root.Position, camAim)
				else ball.Position

			local isAirBall = (not hasBall) and (ball.Position.Y >= Config.Actions.Volley.MinBallY)
			local shotKind = if aerialOption == "BicycleKick"
				then "BicycleKick"
				elseif aerialOption == "Volley" or isAirBall then "Volley"
				elseif self.IsPowerShot then "PowerShot"
				elseif curveSign ~= 0 then "CurveShot"
				else "NormalShot"

			local visAlpha = 1.0
			if self.IsPreloadingLoose then
				local strikeRange = if isAirBall then Config.Actions.Volley.Range else Config.Actions.NormalShot.Range
				local maxDist = Config.Actions.PreloadMaxDistance or 26
				local proxT = math.clamp((maxDist - preloadFlatDist) / math.max(maxDist - strikeRange, 1), 0, 1)
				visAlpha = 0.14 + 0.86 * (proxT * proxT)
			end

			local vel, spin = ShotPhysics.computeShot(camAim, chargeAlpha, shotKind, curveSign, self.CurrentVel.Magnitude)
			self:_updateTracer(launchOrigin, vel, spin, chargeAlpha, self.IsPowerShot, visAlpha)
		else
			self:_hideTracer()
		end
	else
		self:_hideBallIndicators()
	end
end

return PlayerController
