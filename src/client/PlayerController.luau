--!strict
-- Weighty arcade football player movement with calmer walk/sprint pace,
-- deliberate turning & acceleration, subtle clumsiness on sharp direction cuts,
-- stamina/sprint, zero-lag leading-foot ball possession with smooth Chest & Knee
-- cushion drops, quick LMB tap in-stride knock-on push touches, Q/E curve
-- toggles, LMB+RMB Power Shot (20s reuse cooldown) with heavy follow-through &
-- camera shake, loose-ball shot/volley pre-loading with W ball-homing, off-ball
-- tackles (3s Slide Tackle cooldown, 1.5s Standing Poke cooldown), speed-scaled
-- Flick-Up (Space on-ball) / vertical Jump (Space off-ball & in the Lobby),
-- [T] drill reset in Practice Mode, directional kickoff facing for both halves,
-- and clean freeze during Halftime, Fulltime, Goal Celebrations, Goal Replays,
-- and the Lobby Locker Room preview.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local InputConfig = require(ReplicatedStorage.Shared.InputConfig)
local RagdollUtil = require(ReplicatedStorage.Shared.RagdollUtil)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local PlayerController = {}
PlayerController.__index = PlayerController

local STANDING_GROUND_Y = 3.625

local function rotateYawToward(currentDir: Vector3, desiredDir: Vector3, maxTurnSpeed: number, dt: number): Vector3
	local curFlat = ShotPhysics.flatUnit(currentDir)
	local desFlat = ShotPhysics.flatUnit(desiredDir)
	local dot = math.clamp(curFlat:Dot(desFlat), -1, 1)
	if dot > 0.9995 then
		return desFlat
	end
	local angle = math.acos(dot)
	local step = math.min(angle, maxTurnSpeed * dt)
	local crossY = curFlat.X * desFlat.Z - curFlat.Z * desFlat.X
	local sign = if crossY >= 0 then -1 else 1
	return (CFrame.Angles(0, sign * step, 0):VectorToWorldSpace(curFlat)).Unit
end

local function clampRootXZToPitch(x: number, z: number, centerZ: number?): (number, number)
	local cz = centerZ or 0
	local halfW = (Config.Pitch.Width / 2) - 1.2
	local halfL = (Config.Pitch.Length / 2) - 1.2
	local goalHalfW = (Config.Goal.Width / 2) - 1.2
	local goalDepth = Config.Goal.Depth

	local relX = math.clamp(x, -halfW, halfW)
	local inGoalMouth = math.abs(relX) <= goalHalfW
	local maxZ = if inGoalMouth then (halfL + goalDepth - 1.2) else halfL
	local clampedRelZ = math.clamp(z - cz, -maxZ, maxZ)
	return relX, cz + clampedRelZ
end

local function isBallPossessedByPlayer(ball: BasePart?, player: Player): boolean
	if not ball or not ball.Parent then
		return false
	end
	if ball:GetAttribute("IsPossessed") ~= true then
		return false
	end
	return (ball:GetAttribute("OwnerUserId") :: number?) == player.UserId
end

function PlayerController.new(remotes: {
	Action: RemoteEvent,
	StateSync: RemoteEvent,
	DribbleTouch: RemoteEvent?,
	LaunchPlayer: RemoteEvent?,
	ResetCamera: RemoteEvent?,
}, cameraController: any, hudController: any)
	local self = setmetatable({}, PlayerController)
	self.Remotes = remotes
	self.CameraController = cameraController
	self.HUD = hudController

	self.Character = nil :: Model?
	self.Humanoid = nil :: Humanoid?
	self.Root = nil :: BasePart?
	self.PossessionRing = nil :: Part?

	self.CurrentVel = Vector3.zero
	self.VerticalVel = 0
	self.JumpHeightOffset = 0
	self.LastJumpTime = 0
	self.LastJumpFoot = 1
	self.AirMaxSpeed = Config.Movement.JumpMaxHorizontalSpeed or 9.8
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
	self.SlideDir = Vector3.new(0, 0, -1)
	self.LaunchStartTime = 0
	self.LastSlideFleckTime = 0
	self.LastCutFleckTime = 0

	self.IsChargingShot = false
	self.IsPreloadingLoose = false
	self.PendingFirstTimeShot = nil :: {
		ChargeAlpha: number,
		CurveSign: number,
		IsPower: boolean,
		ExpiresAt: number,
	}?
	self.ChargeStartTime = 0
	self.IsPowerShot = false
	self.RmbDown = false
	self.LastRmbDownTime = 0
	self.CurveMode = "Off"
	self.DribblePhase = 0
	self.LocalReleaseLockUntil = 0
	self.ModelTransparency = 0

	self.LastSyncedAnim = ""
	self.LastSyncedAnimStart = 0
	self.LastSyncedAnimDir = 0
	self.LastSyncedSprinting = false
	self.LastSyncedSpeed = -1
	self.LastSyncedCurve = 0
	self.LastSyncTime = 0

	self.TracerFolder = nil :: Folder?
	self.TracerSegments = {} :: { Part }
	self.TracerVisible = false

	self:_buildPossessionRing()
	self:_buildTracer()
	self:_bindInputs()
	self:_bindRemotes()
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

function PlayerController:resetAbilityCooldowns()
	self.PowerShotReadyAt = 0
	self.StandingTackleReadyAt = 0
	self.SlideTackleReadyAt = 0
end

function PlayerController:setCharacter(character: Model?)
	self.Character = character
	if not character then
		self.Humanoid = nil
		self.Root = nil
		self:_hideBallIndicators()
		return
	end

	self.Humanoid = character:WaitForChild("Humanoid") :: Humanoid
	self.Root = character:WaitForChild("HumanoidRootPart") :: BasePart
	self:resetAbilityCooldowns()
	self:resetLocalState()
end

function PlayerController:resetLocalState(targetYaw: number?)
	if self.Character then
		RagdollUtil.setRagdoll(self.Character, false)
	end
	self.ModelTransparency = 0
	self.CurrentVel = Vector3.zero
	self.VerticalVel = 0
	self.JumpHeightOffset = 0
	self.LastJumpFoot = 1
	self.AirMaxSpeed = Config.Movement.JumpMaxHorizontalSpeed or 9.8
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
	self.State = "Free"
	self.IsChargingShot = false
	self.IsPreloadingLoose = false
	self.PendingFirstTimeShot = nil
	self.ChargeStartTime = 0
	self.IsPowerShot = false
	self.RmbDown = false
	self.LocalReleaseLockUntil = 0
	self.Stamina = Config.Movement.MaxStamina
	self.ExhaustedUntil = 0
	self.CurveMode = "Off"
	self.LastSyncedAnim = ""
	self.LastSyncedSpeed = -1

	if self.Character then
		self.Character:SetAttribute("IsRagdolled", false)
		self.Character:SetAttribute("AnimState", "Idle")
		self.Character:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
		self.Character:SetAttribute("AnimDir", 0)
		self.Character:SetAttribute("IsSprinting", false)
		self.Character:SetAttribute("MoveSpeed", 0)
		self.Character:SetAttribute("ChargeAlpha", 0)
		self.Character:SetAttribute("CurveBias", 0)
	end

	if self.HUD then
		self.HUD:updateCurveMode("Off")
	end
	if self.CameraController then
		self.CameraController:setShotPresentation(false, 0, false)
		self.CameraController:setExternalTransparency(0)
	end
	self:_hideBallIndicators()
end

function PlayerController:_buildPossessionRing()
	local folder = Workspace:FindFirstChild("ClientIndicators")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ClientIndicators"
		folder.Parent = Workspace
	end

	local ring = Instance.new("Part")
	ring.Name = "PossessionRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(116, 178, 255)
	ring.Transparency = 1
	ring.Size = Vector3.new(0.08, 3.3, 3.3)
	ring.CFrame = CFrame.new(0, -100, 0) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = folder
	self.PossessionRing = ring
end

function PlayerController:_buildTracer()
	local folder = Workspace:FindFirstChild("ClientIndicators")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ClientIndicators"
		folder.Parent = Workspace
	end

	local tracerFolder = Instance.new("Folder")
	tracerFolder.Name = "ShotTracer"
	tracerFolder.Parent = folder

	local segCount = Config.Tracer.SegmentCount
	local thick = Config.Tracer.Thickness
	for i = 1, segCount do
		local seg = Instance.new("Part")
		seg.Name = "TracerSeg_" .. tostring(i)
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.CastShadow = false
		seg.Material = Enum.Material.Neon
		seg.Color = Color3.fromRGB(246, 248, 252)
		seg.Transparency = 1
		seg.Size = Vector3.new(thick, thick, 1)
		seg.CFrame = CFrame.new(0, -100, 0)
		seg.Parent = tracerFolder
		table.insert(self.TracerSegments, seg)
	end

	self.TracerFolder = tracerFolder
end

function PlayerController:_hideTracer()
	if not self.TracerVisible then
		return
	end
	self.TracerVisible = false
	for _, seg in self.TracerSegments do
		seg.Transparency = 1
	end
end

function PlayerController:_hideBallIndicators()
	if self.PossessionRing then
		self.PossessionRing.Transparency = 1
	end
	self:_hideTracer()
end

function PlayerController:_emitFootVFX(emitterName: string, count: number)
	if not self.Root then
		return
	end
	local att = self.Root:FindFirstChild("FootVFXAttachment")
	if not att then
		return
	end
	local emitter = att:FindFirstChild(emitterName) :: ParticleEmitter?
	if emitter then
		emitter:Emit(count)
	end
end

function PlayerController:_setAnim(animState: string, animDir: number)
	if not self.Character then
		return
	end
	local nowServer = workspace:GetServerTimeNow()
	self.Character:SetAttribute("AnimState", animState)
	self.Character:SetAttribute("AnimStartTime", nowServer)
	self.Character:SetAttribute("AnimDir", animDir)
	self.LastSyncedAnim = animState
	self.LastSyncedAnimStart = nowServer
	self.LastSyncedAnimDir = animDir
end

function PlayerController:_getCurveSign(): number
	if self.CurveMode == "Left" then
		return -1
	elseif self.CurveMode == "Right" then
		return 1
	end
	return 0
end

function PlayerController:_setCurveMode(nextMode: string)
	self.CurveMode = nextMode
	if self.HUD then
		self.HUD:updateCurveMode(nextMode)
	end
	if self.Character then
		self.Character:SetAttribute("CurveBias", self:_getCurveSign())
	end
end

function PlayerController:_getMoveInput(): (Vector3, number)
	local forward = self.CameraController:getPlanarForward()
	local right = self.CameraController:getPlanarRight()

	local moveZ = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then
		moveZ += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then
		moveZ -= 1
	end

	local moveX = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		moveX += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		moveX -= 1
	end

	local raw = forward * moveZ + right * moveX
	if raw.Magnitude > 0.001 then
		return raw.Unit, math.clamp(raw.Magnitude, 0, 1)
	end
	return Vector3.zero, 0
end

function PlayerController:_hasPossession(ball: BasePart?): boolean
	if self:_isPracticeMode() then
		return false
	end
	if not ball or os.clock() < self.LocalReleaseLockUntil or self:_isInLobby() or self:_isPitchFrozen() then
		return false
	end
	return ball:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId
end

function PlayerController:_isBallLoose(ball: BasePart?): boolean
	if not ball or not ball.Parent then
		return false
	end
	return ball:GetAttribute("IsPossessed") ~= true
		and ball:GetAttribute("PossessedByOpponent") ~= true
		and ball:GetAttribute("PossessedByGK") ~= true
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
	local maxDist = maxDistOverride or Config.Actions.PreloadMaxDistance
	if flatDist > maxDist then
		return false, flatDist
	end
	local toBallFlat = Vector3.new(ball.Position.X - self.Root.Position.X, 0, ball.Position.Z - self.Root.Position.Z)
	if toBallFlat.Magnitude < 0.25 then
		return true, flatDist
	end
	local lookFlat = ShotPhysics.flatUnit(self.CameraController:getPlanarForward())
	local dot = lookFlat:Dot(toBallFlat.Unit)
	local minDot = minDotOverride or Config.Actions.PreloadLookDot
	return dot >= minDot, flatDist
end

function PlayerController:_getBallHomingMoveDir(ball: BasePart): Vector3
	if not self.Root then
		return Vector3.zero
	end
	local root = self.Root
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

	local desiredDir = toTarget.Unit
	local lookFlat = ShotPhysics.flatUnit(self.CameraController:getPlanarForward())
	local blended = lookFlat * 0.22 + desiredDir * 0.78
	if blended.Magnitude < 0.001 then
		return desiredDir
	end
	return blended.Unit
end

function PlayerController:_getAerialOption(ball: BasePart?): string?
	if not self.Root or not ball or self:_hasPossession(ball) or self:_isInLobby() or self:_isPitchFrozen() then
		return nil
	end
	local ballPos = ball.Position
	local ballY = ballPos.Y - Config.Ball.Radius
	local flatDist = Vector3.new(ballPos.X - self.Root.Position.X, 0, ballPos.Z - self.Root.Position.Z).Magnitude

	local bikeCfg = Config.Actions.BicycleKick
	local volleyCfg = Config.Actions.Volley
	local forward = ShotPhysics.flatUnit(self.FacingDir)
	local toBallFlat = Vector3.new(ballPos.X - self.Root.Position.X, 0, ballPos.Z - self.Root.Position.Z)
	local forwardDot = if toBallFlat.Magnitude > 0.25 then forward:Dot(toBallFlat.Unit) else 0
	local nearestGoalZ = if self.Root.Position.Z < 0 then Config.Goal.AwayGoalZ else Config.Goal.HomeGoalZ
	local toGoal = ShotPhysics.flatUnit(Vector3.new(0, 0, nearestGoalZ) - self.Root.Position)
	local facingGoalDot = forward:Dot(toGoal)

	local inBikeHeight = ballY >= bikeCfg.MinBallY and ballY <= bikeCfg.MaxBallY
	if flatDist <= bikeCfg.Range and inBikeHeight and forwardDot >= 0.05 and facingGoalDot <= 0.42 then
		return "BicycleKick"
	end

	local inVolleyHeight = ballY >= volleyCfg.MinBallY and ballY <= volleyCfg.MaxBallY
	if flatDist <= volleyCfg.Range and inVolleyHeight and forwardDot >= 0.15 then
		return "Volley"
	end

	return nil
end

function PlayerController:triggerLaunch(impulseDir: Vector3)
	if self:_isInLobby() or self:_isPracticeMode() or self:_isPitchFrozen() or not self.Character or not self.Root or not self.Humanoid then
		return
	end
	if self.State == "Launched" then
		return
	end

	local char = self.Character :: Model
	local root = self.Root :: BasePart
	local hum = self.Humanoid :: Humanoid

	self.CurrentVel = Vector3.zero
	self.VerticalVel = 0
	self.JumpHeightOffset = 0
	self.IsChargingShot = false
	self.IsPreloadingLoose = false
	self.PendingFirstTimeShot = nil
	self.IsPowerShot = false
	self.ActiveJumpAnim = nil
	self.FreeAnimName = nil
	self.FreeAnimEndTime = 0
	self:_hideTracer()
	self.State = "Launched"
	self.LaunchStartTime = os.clock()
	self.StateEndTime = self.LaunchStartTime + Config.Actions.Launch.HighImpactBallSpeed / 40
	self.ActionCooldownUntil = self.StateEndTime + 0.45

	self.CameraController:setShotPresentation(false, 0, false)
	self.ModelTransparency = 0
	self.CameraController:setExternalTransparency(0)

	local dir = ShotPhysics.flatUnit(impulseDir)
	local launchCfg = Config.Actions.Launch
	local launchVel = dir * launchCfg.HorizontalSpeed + Vector3.new(0, launchCfg.UpwardSpeed, 0)
	local tumbleSpin = Vector3.new(
		(math.random() - 0.5) * 14,
		(math.random() - 0.5) * 16,
		(math.random() - 0.5) * 14
	)

	char:SetAttribute("AnimState", "Launched")
	char:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
	char:SetAttribute("MoveSpeed", launchVel.Magnitude)
	char:SetAttribute("IsSprinting", false)
	char:SetAttribute("ChargeAlpha", 0)

	hum:Move(Vector3.zero, false)
	RagdollUtil.setRagdoll(char, true, launchVel, tumbleSpin)
end

function PlayerController:_triggerStandingTackle(now: number)
	if not self.Root or self:_isInLobby() or self:_isPracticeMode() or self:_isPitchFrozen() then
		return
	end
	if now < self.StandingTackleReadyAt then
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
	self.FreeAnimName = nil
	self.FreeAnimEndTime = 0
	self:_hideTracer()
	self.State = "Action"
	self.StateEndTime = now + cfg.ActiveTime + cfg.RecoveryTime
	self.ActionCooldownUntil = self.StateEndTime
	self.StandingTackleReadyAt = now + (cfg.Cooldown or 1.5)
	self.CurrentVel = tackleDir * cfg.LungeSpeed
	self:_setAnim("StandingTackle", 0)
	self:_emitFootVFX("GrassFlecks", 8)
	self.Remotes.Action:FireServer("StandingTackle", { aimDir = tackleDir })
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

	local hasBall = self:_hasPossession(ball)
	if not hasBall then
		local canStrikeLoose, dist = self:_canPreloadLooseBall(ball, 28.0, 0.50)
		if not canStrikeLoose then
			return false
		end
		if dist > 8.2 then
			self.PendingFirstTimeShot = {
				ChargeAlpha = chargeAlpha,
				CurveSign = curveSign,
				IsPower = isPower,
				ExpiresAt = now + (Config.Actions.FirstTimeQueueWindow or 1.15),
			}
			self.State = "Free"
			self:_setAnim("Idle", 0)
			return true
		end
	end

	local aerial = self:_getAerialOption(ball)
	if aerial == "BicycleKick" then
		self.ActiveJumpAnim = nil
		self.FreeAnimName = nil
		self.FreeAnimEndTime = 0
		self.State = "Action"
		self.StateEndTime = now + Config.Actions.BicycleKick.RecoveryTime
		self.ActionCooldownUntil = self.StateEndTime
		self.CurrentVel = flatAim * 6
		self:_setAnim("BicycleKick", 0)
		self:_emitFootVFX("GrassFlecks", 10)
		self.Remotes.Action:FireServer("Shoot", {
			aimDir = camAimDir,
			charge = math.max(chargeAlpha, 0.65),
			curveSign = 0,
			isPowerShot = false,
		})
		if self.CurveMode ~= "Off" then
			self:_setCurveMode("Off")
		end
		return true
	elseif aerial == "Volley" then
		self.ActiveJumpAnim = nil
		self.FreeAnimName = nil
		self.FreeAnimEndTime = 0
		self.State = "Action"
		self.StateEndTime = now + Config.Actions.Volley.RecoveryTime
		self.ActionCooldownUntil = self.StateEndTime
		self.CurrentVel = flatAim * 8
		self:_setAnim("Volley", 0)
		self:_emitFootVFX("GrassFlecks", 8)
		self.Remotes.Action:FireServer("Shoot", {
			aimDir = camAimDir,
			charge = math.max(chargeAlpha, 0.55),
			curveSign = 0,
			isPowerShot = false,
		})
		if self.CurveMode ~= "Off" then
			self:_setCurveMode("Off")
		end
		return true
	end

	if not hasBall then
		local canKickNow, _ = self:_canPreloadLooseBall(ball, 8.2, 0.45)
		if not canKickNow then
			return false
		end
	end

	local flatCarry = Vector3.new(self.CurrentVel.X, 0, self.CurrentVel.Z)
	local playerSpeed = flatCarry.Magnitude
	local knockOnMax = Config.Actions.KnockOnMaxCharge or 0.16
	local isKnockOn = hasBall and (not isPower) and (chargeAlpha <= knockOnMax)

	local launchOrigin: Vector3
	if isKnockOn then
		local leadForward = Config.Ball.FootLeadForward + 0.55 + math.min(playerSpeed * 0.08, 1.25)
		local limitX = (Config.Pitch.Width / 2) - Config.Ball.Radius - 0.1
		local limitZ = (Config.Pitch.Length / 2) - Config.Ball.Radius - 0.1
		launchOrigin = Vector3.new(
			math.clamp(self.Root.Position.X + flatAim.X * leadForward, -limitX, limitX),
			Config.Ball.Radius + 0.06,
			math.clamp(self.Root.Position.Z + flatAim.Z * leadForward, -limitZ, limitZ)
		)
	elseif hasBall then
		launchOrigin = ShotPhysics.computeLaunchOrigin(self.Root.Position, camAimDir)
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

		local glideForce = ball:FindFirstChild("GlideGravityLift")
		if glideForce and glideForce:IsA("VectorForce") then
			glideForce.Force = Vector3.new(
				0,
				ball.AssemblyMass * Workspace.Gravity * (1 - Config.Ball.GravityScale),
				0
			)
			glideForce.Enabled = true
		end
		ball.CFrame = CFrame.new(launchOrigin) * ball.CFrame.Rotation
		ball.AssemblyLinearVelocity = predVel
		local predFlat = Vector3.new(predVel.X, 0, predVel.Z)
		local predSpeed = predFlat.Magnitude
		local rollAng = if predSpeed > 0.5
			then Vector3.yAxis:Cross(predFlat / predSpeed) * (predSpeed / Config.Ball.Radius)
			else Vector3.zero
		ball.AssemblyAngularVelocity = rollAng + Vector3.new(0, predSpin.Y * 0.75, 0)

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

	if isPower then
		self.State = "Action"
		self.StateEndTime = now + 0.46
		self.ActionCooldownUntil = now + Config.Actions.PowerShot.Cooldown
		self.PowerShotReadyAt = now + (Config.Actions.PowerShot.ReuseCooldown or 20.0)
		self.CurrentVel = flatAim * 11
		self.CameraController:triggerShake(0.42, 0.28)
		self:_setAnim("PowerShot", 0)
		self:_emitFootVFX("GrassFlecks", 14)
	elseif curveSign ~= 0 then
		self.State = "Action"
		self.StateEndTime = now + 0.36
		self.ActionCooldownUntil = now + Config.Actions.CurveShot.Cooldown
		self.CurrentVel = flatAim * 6.5
		self.CameraController:triggerShake(0.14, 0.14)
		self:_setAnim("CurveShot", curveSign)
		self:_emitFootVFX("GrassFlecks", 8)
	else
		self.State = "Action"
		self.StateEndTime = now + 0.30
		self.ActionCooldownUntil = now + Config.Actions.NormalShot.Cooldown
		self.CurrentVel = flatAim * 5.5
		self.CameraController:triggerShake(0.10, 0.12)
		self:_setAnim("NormalShot", 0)
		self:_emitFootVFX("GrassFlecks", 7)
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
	local wasCharging = self.IsChargingShot
	self.IsChargingShot = false
	self:_hideTracer()

	if not wasCharging then
		self.IsPreloadingLoose = false
		self.IsPowerShot = false
		return
	end

	local now = os.clock()
	local rawHeld = math.max(0, now - self.ChargeStartTime)
	local chargeAlpha = math.clamp(rawHeld / Config.Actions.ChargeFillTime, 0.08, 1.0)
	local curveSign = self:_getCurveSign()
	local isPower = self.IsPowerShot
	local wasLoosePreload = self.IsPreloadingLoose
	self.IsPreloadingLoose = false
	self.IsPowerShot = false

	if not self.Root or self.State ~= "Free" or self:_isInLobby() or self:_isPitchFrozen() then
		return
	end

	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	if not ball then
		return
	end

	local hasBall = self:_hasPossession(ball)
	if not hasBall and not wasLoosePreload then
		return
	end
	if not hasBall and self:_getAerialOption(ball) == nil then
		local canStrike, dist = self:_canPreloadLooseBall(ball, 28.0, 0.50)
		if not canStrike then
			return
		end
		if dist > 8.2 then
			self.PendingFirstTimeShot = {
				ChargeAlpha = chargeAlpha,
				CurveSign = curveSign,
				IsPower = isPower and (now >= self.PowerShotReadyAt),
				ExpiresAt = now + (Config.Actions.FirstTimeQueueWindow or 1.15),
			}
			return
		end
	end

	self:_executeStrike(ball, chargeAlpha, curveSign, isPower, now)
end

function PlayerController:_tryFlickUp(now: number, ball: BasePart?)
	if not self.Root or now < self.ActionCooldownUntil or self:_isInLobby() or self:_isPitchFrozen() then
		return
	end
	local onGround = (self.JumpHeightOffset <= 0.05) and (math.abs(self.VerticalVel) < 0.5)
	if not onGround then
		return
	end

	local cfg = Config.Actions.FlickUp
	local flatCarry = Vector3.new(self.CurrentVel.X, 0, self.CurrentVel.Z)
	local playerSpeed = flatCarry.Magnitude
	local flickVel, flickSpin, flickDir = ShotPhysics.computeFlickUp(self.FacingDir, flatCarry)

	self.FacingDir = flickDir
	self.IsChargingShot = false
	self.IsPreloadingLoose = false
	self.IsPowerShot = false
	self.PendingFirstTimeShot = nil
	self:_hideTracer()

	local leadForward = Config.Ball.FootLeadForward + 0.60 + math.min(playerSpeed * 0.11, 1.75)
	local limitX = (Config.Pitch.Width / 2) - Config.Ball.Radius - 0.1
	local limitZ = (Config.Pitch.Length / 2) - Config.Ball.Radius - 0.1
	local launchOrigin = Vector3.new(
		math.clamp(self.Root.Position.X + flickDir.X * leadForward, -limitX, limitX),
		Config.Ball.Radius + 0.42,
		math.clamp(self.Root.Position.Z + flickDir.Z * leadForward, -limitZ, limitZ)
	)

	self.LocalReleaseLockUntil = now + 0.85
	self.ActionCooldownUntil = now + (cfg.Cooldown or 0.50)
	self.FreeAnimName = "FlickUp"
	self.FreeAnimEndTime = now + 0.34
	self:_setAnim("FlickUp", 0)
	self:_emitFootVFX("GrassFlecks", 6)

	if ball then
		local glideForce = ball:FindFirstChild("GlideGravityLift")
		if glideForce and glideForce:IsA("VectorForce") then
			glideForce.Force = Vector3.new(
				0,
				ball.AssemblyMass * Workspace.Gravity * (1 - Config.Ball.GravityScale),
				0
			)
			glideForce.Enabled = true
		end
		ball.CFrame = CFrame.new(launchOrigin) * ball.CFrame.Rotation
		ball.AssemblyLinearVelocity = flickVel
		ball.AssemblyAngularVelocity = flickSpin * 0.75
	end

	self.Remotes.Action:FireServer("FlickUp", {
		aimDir = flickDir,
		vel = flatCarry,
		launchOrigin = launchOrigin,
		pressTime = workspace:GetServerTimeNow(),
	})
end

function PlayerController:_tryJump(now: number)
	if not self.Root or self:_isPitchFrozen() or self:_isShowpieceOpen() then
		return
	end
	local onGround = (self.JumpHeightOffset <= 0.05) and (math.abs(self.VerticalVel) < 0.5)
	local mCfg = Config.Movement
	local jumpCd = mCfg.JumpCooldown or 0.42
	if not onGround or (now - self.LastJumpTime) < jumpCd then
		return
	end

	local preJumpVel = Vector3.new(self.CurrentVel.X, 0, self.CurrentVel.Z)
	local preJumpSpeed = preJumpVel.Magnitude
	local isMovingJump = preJumpSpeed > 2.8

	self.LastJumpTime = now
	self.FreeAnimName = nil
	self.FreeAnimEndTime = 0
	self:_emitFootVFX("DustPuff", 6)

	if isMovingJump then
		local carryFactor = mCfg.JumpHorizontalCarry or 0.56
		local maxAirSpeed = mCfg.JumpMaxHorizontalSpeed or 9.8
		local launchHorizSpeed = math.min(preJumpSpeed * carryFactor, maxAirSpeed)
		self.CurrentVel = preJumpVel.Unit * launchHorizSpeed
		self.AirMaxSpeed = math.max(launchHorizSpeed, 4.8)
		self.VerticalVel = mCfg.JumpVelocity or 19.0

		self.LastJumpFoot = -self.LastJumpFoot
		self.ActiveJumpAnim = "JumpRun"
		self:_setAnim("JumpRun", self.LastJumpFoot)
	else
		self.CurrentVel = preJumpVel * 0.45
		self.AirMaxSpeed = mCfg.JumpStandingMaxAirSpeed or 4.0
		self.VerticalVel = mCfg.StandingJumpVelocity or 20.0

		self.ActiveJumpAnim = "JumpStand"
		self:_setAnim("JumpStand", 0)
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

		-- [T] Reset drill in Practice Mode
		if input.KeyCode == Enum.KeyCode.T and self:_isPracticeMode() then
			self:resetLocalState()
			self.Remotes.Action:FireServer("ResetPlay", {})
			return
		end

		if self:_isPitchFrozen() then
			return
		end

		if InputConfig.matchesInput("Jump", input) then
			if self.Root and self.Humanoid and self.State == "Free" and not self:_isShowpieceOpen() then
				local now = os.clock()
				if self:_isInLobby() or self:_isPracticeMode() then
					self:_tryJump(now)
				else
					local ball = Workspace:FindFirstChild("Football") :: BasePart?
					if self:_hasPossession(ball) then
						self:_tryFlickUp(now, ball)
					else
						self:_tryJump(now)
					end
				end
			end
			return
		end

		if self:_isInLobby() then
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

		if InputConfig.matchesInput("NormalShot", input) then
			if self.State ~= "Free" then
				return
			end
			local ball = Workspace:FindFirstChild("Football") :: BasePart?
			local hasBall = self:_hasPossession(ball)
			if now < self.ActionCooldownUntil then
				return
			end
			local isPowerChord = (self.RmbDown or ((now - self.LastRmbDownTime) <= 0.16))
				and (now >= self.PowerShotReadyAt)
			if hasBall then
				self.IsChargingShot = true
				self.IsPreloadingLoose = false
				self.IsPowerShot = isPowerChord
				self.ChargeStartTime = now
			elseif not self:_isPracticeMode() then
				local canPreload, _ = self:_canPreloadLooseBall(ball)
				if canPreload then
					self.IsChargingShot = true
					self.IsPreloadingLoose = true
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

		if InputConfig.matchesInput("CurveLeftToggle", input) then
			local nextMode = if self.CurveMode == "Left" then "Off" else "Left"
			self:_setCurveMode(nextMode)
			return
		elseif InputConfig.matchesInput("CurveRightToggle", input) then
			local nextMode = if self.CurveMode == "Right" then "Off" else "Right"
			self:_setCurveMode(nextMode)
			return
		end

		if InputConfig.matchesInput("StandingTackle", input) then
			local ball = Workspace:FindFirstChild("Football") :: BasePart?
			if self:_hasPossession(ball) or now < self.ActionCooldownUntil or now < self.StandingTackleReadyAt then
				return
			end
			self:_triggerStandingTackle(now)
			return
		end

		if InputConfig.matchesInput("SlideTackle", input) then
			local ball = Workspace:FindFirstChild("Football") :: BasePart?
			if self:_hasPossession(ball) or now < self.ActionCooldownUntil or now < self.SlideTackleReadyAt then
				return
			end
			local cfg = Config.Actions.SlideTackle
			local moveDir = self:_getMoveInput()
			local slideDir = if moveDir.Magnitude > 0.1 then moveDir else self.CameraController:getPlanarForward()
			self.FacingDir = slideDir
			self.IsChargingShot = false
			self.IsPreloadingLoose = false
			self.PendingFirstTimeShot = nil
			self.IsPowerShot = false
			self.ActiveJumpAnim = nil
			self.FreeAnimName = nil
			self.FreeAnimEndTime = 0
			self:_hideTracer()
			self.State = "Slide"
			self.StateEndTime = now + cfg.SlideDuration
			self.SlideTackleReadyAt = now + (cfg.Cooldown or 3.0)
			self.LastSlideFleckTime = now
			self:_setAnim("SlideTackle", 0)
			self:_emitFootVFX("GrassFlecks", 14)
			self.Remotes.Action:FireServer("SlideTackle", { aimDir = slideDir })
			return
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if InputConfig.matchesInput("PowerShotMod", input) then
			self.RmbDown = false
			if not self.IsChargingShot then
				self.IsPowerShot = false
			end
		elseif InputConfig.matchesInput("NormalShot", input) then
			if self.IsChargingShot then
				self:_releaseShot()
			end
		end
	end)
end

function PlayerController:_bindRemotes()
	if self.Remotes.DribbleTouch then
		self.Remotes.DribbleTouch.OnClientEvent:Connect(function(ownerUserId: any)
			if ownerUserId == Players.LocalPlayer.UserId then
				self.DribblePhase += 1.45
			end
		end)
	end

	if self.Remotes.LaunchPlayer then
		self.Remotes.LaunchPlayer.OnClientEvent:Connect(function(impulseDir: Vector3)
			if typeof(impulseDir) == "Vector3" then
				self:triggerLaunch(impulseDir)
			end
		end)
	end

	if self.Remotes.ResetCamera then
		self.Remotes.ResetCamera.OnClientEvent:Connect(function(targetYaw: any)
			local yawNum = if typeof(targetYaw) == "number" then targetYaw else nil
			self:resetLocalState(yawNum)
			if self.CameraController then
				self.CameraController:resetView(yawNum)
			end
		end)
	end
end

function PlayerController:_updatePossessedBall(dt: number, ball: BasePart, root: BasePart)
	local flatVel = Vector3.new(self.CurrentVel.X, 0, self.CurrentVel.Z)
	local pSpeed = flatVel.Magnitude
	local leadDir = if pSpeed > 1.2 then flatVel.Unit else ShotPhysics.flatUnit(self.FacingDir)
	local rightDir = Vector3.new(-leadDir.Z, 0, leadDir.X)

	if pSpeed > 1.5 then
		self.DribblePhase += dt * (4.2 + pSpeed * 0.20)
	end

	local sideWeave = if pSpeed > 1.5
		then math.sin(self.DribblePhase) * Config.Ball.FootSideOffset
		else 0
	local forwardDist = Config.Ball.FootLeadForward + math.min(pSpeed * 0.015, 0.45)

	local limitX = (Config.Pitch.Width / 2) - Config.Ball.Radius - 0.05
	local rawX = root.Position.X + leadDir.X * forwardDist + rightDir.X * sideWeave
	local targetX = math.clamp(rawX, -limitX, limitX)

	local inGoalMouthX = math.abs(targetX) <= ((Config.Goal.Width / 2) - Config.Ball.Radius - 0.35)
	local limitZ = if inGoalMouthX
		then (Config.Pitch.Length / 2) + Config.Goal.Depth - Config.Ball.Radius
		else (Config.Pitch.Length / 2) - Config.Ball.Radius - 0.05
	local rawZ = root.Position.Z + leadDir.Z * forwardDist + rightDir.Z * sideWeave
	local targetZ = math.clamp(rawZ, -limitZ, limitZ)
	local targetPos = Vector3.new(targetX, Config.Ball.Radius + 0.02, targetZ)

	local followAlpha = 1 - math.exp(-36 * dt)
	ball.CFrame = CFrame.new(ball.Position:Lerp(targetPos, followAlpha)) * ball.CFrame.Rotation
	ball.AssemblyLinearVelocity = Vector3.new(flatVel.X, 0, flatVel.Z)

	if pSpeed > 0.4 then
		local rollAxis = Vector3.yAxis:Cross(leadDir)
		local rollSpeed = pSpeed / Config.Ball.Radius
		ball.AssemblyAngularVelocity = rollAxis * rollSpeed
	else
		ball.AssemblyAngularVelocity = Vector3.zero
	end
end

function PlayerController:_stepVerticalMotion(dt: number, groundY: number): number
	if self.JumpHeightOffset > 0 or self.VerticalVel ~= 0 then
		local wasAirborne = self.JumpHeightOffset > 0.08
		local jumpGrav = Config.Movement.JumpGravity or 58
		self.JumpHeightOffset += self.VerticalVel * dt
		self.VerticalVel -= jumpGrav * dt

		if self.JumpHeightOffset <= 0 then
			if wasAirborne then
				self:_emitFootVFX("DustPuff", 4)
			end
			self.JumpHeightOffset = 0
			self.VerticalVel = 0
		end
	end
	return groundY + self.JumpHeightOffset
end

function PlayerController:_updateShootingModelTransparency(dt: number, active: boolean)
	local targetAlpha = if active then 0.72 else 0.0
	local rate = if active then 18 else 12
	self.ModelTransparency += (targetAlpha - self.ModelTransparency) * (1 - math.exp(-rate * dt))
	if math.abs(self.ModelTransparency - targetAlpha) < 0.01 then
		self.ModelTransparency = targetAlpha
	end
	if self.CameraController then
		self.CameraController:setExternalTransparency(self.ModelTransparency)
	end
end

function PlayerController:_updateTracer(
	origin: Vector3,
	velocity: Vector3,
	spin: Vector3,
	chargeRatio: number,
	isPower: boolean,
	visAlpha: number?
)
	local points = ShotPhysics.sampleTrajectory(
		origin,
		velocity,
		spin,
		Config.Tracer.PreviewDuration,
		Config.Tracer.SegmentCount
	)

	local lineColor: Color3
	if isPower then
		lineColor = Color3.fromRGB(255, 132, 42)
	elseif chargeRatio < 0.45 then
		lineColor = Color3.fromRGB(92, 224, 255):Lerp(Color3.fromRGB(120, 245, 156), chargeRatio / 0.45)
	elseif chargeRatio < 0.78 then
		lineColor = Color3.fromRGB(120, 245, 156):Lerp(Color3.fromRGB(255, 208, 64), (chargeRatio - 0.45) / 0.33)
	else
		lineColor = Color3.fromRGB(255, 208, 64):Lerp(Color3.fromRGB(255, 76, 128), (chargeRatio - 0.78) / 0.22)
	end

	local scaleFactor = (if isPower then 1.38 else (0.85 + 0.45 * chargeRatio)) * (Config.Tracer.Thickness / 0.22)
	local mult = math.clamp(visAlpha or 1, 0, 1)
	local baseStart = Config.Tracer.StartTransparency
	local baseEnd = Config.Tracer.EndTransparency
	local count = #self.TracerSegments

	for i, seg in ipairs(self.TracerSegments) do
		local p0 = points[i]
		local p1 = points[i + 1]
		if p0 and p1 then
			local delta = p1 - p0
			local len = delta.Magnitude
			if len > 0.04 then
				local mid = (p0 + p1) * 0.5
				local frac = (i - 1) / math.max(count - 1, 1)
				local segTransp = baseStart + (baseEnd - baseStart) * frac
				seg.Size = Vector3.new(scaleFactor, scaleFactor, len)
				seg.CFrame = CFrame.lookAt(mid, p1)
				seg.Color = lineColor
				seg.Transparency = math.clamp(1 - ((1 - segTransp) * mult), 0, 1)
			else
				seg.Transparency = 1
			end
		else
			seg.Transparency = 1
		end
	end

	self.TracerVisible = true
end

function PlayerController:_syncAttributes(now: number, char: Model, moveDir: Vector3, isSprinting: boolean, chargeAlpha: number)
	local speed = self.CurrentVel.Magnitude
	char:SetAttribute("MoveSpeed", speed)
	char:SetAttribute("IsSprinting", isSprinting and speed > 1.0)
	char:SetAttribute("ChargeAlpha", chargeAlpha)
	char:SetAttribute("CurveBias", self:_getCurveSign())

	local desiredAnim = "Idle"
	local desiredDir = 0

	if self.State == "Slide" then
		desiredAnim = "SlideTackle"
		desiredDir = 0
	elseif self.State == "SlideFall" then
		desiredAnim = "Fall"
		desiredDir = 0
	elseif self.State == "Launched" then
		desiredAnim = "Launched"
		desiredDir = 0
	elseif self.State == "StandUp" then
		desiredAnim = "StandUp"
		desiredDir = 0
	elseif self.State == "Action" then
		local cur = (char:GetAttribute("AnimState") :: string?) or "Idle"
		desiredAnim = cur
		desiredDir = (char:GetAttribute("AnimDir") :: number?) or 0
	elseif self.FreeAnimEndTime > 0 and now < self.FreeAnimEndTime and self.FreeAnimName then
		desiredAnim = self.FreeAnimName
		desiredDir = (char:GetAttribute("AnimDir") :: number?) or 0
	elseif self.JumpHeightOffset > 0.08 or self.VerticalVel > 1.0 then
		desiredAnim = self.ActiveJumpAnim or (if speed > 2.8 then "JumpRun" else "JumpStand")
		desiredDir = self.LastJumpFoot
	elseif speed > 1.2 then
		local fwd = ShotPhysics.flatUnit(self.FacingDir)
		local right = Vector3.new(-fwd.Z, 0, fwd.X)
		local moveUnit = if moveDir.Magnitude > 0.1 then moveDir else self.CurrentVel.Unit
		local forwardDot = fwd:Dot(moveUnit)
		local sideDot = right:Dot(moveUnit)

		if isSprinting then
			desiredAnim = "Sprint"
			desiredDir = 0
		elseif forwardDot < -0.45 then
			desiredAnim = "JogBack"
			desiredDir = 0
		elseif math.abs(sideDot) > 0.58 and math.abs(sideDot) > math.abs(forwardDot) then
			desiredAnim = if sideDot < 0 then "StrafeLeft" else "StrafeRight"
			desiredDir = if sideDot < 0 then -1 else 1
		else
			desiredAnim = "Jog"
			desiredDir = 0
		end
	else
		self.ActiveJumpAnim = nil
		desiredAnim = "Idle"
		desiredDir = 0
	end

	local curAttrAnim = (char:GetAttribute("AnimState") :: string?) or "Idle"
	if desiredAnim ~= self.LastSyncedAnim or (desiredAnim == "Idle" and curAttrAnim == "Celebrate") then
		self:_setAnim(desiredAnim, desiredDir)
	end

	local speedDelta = math.abs(speed - self.LastSyncedSpeed)
	local sprintingBool = isSprinting and speed > 1.0
	local curveSign = self:_getCurveSign()
	if
		speedDelta > 0.6
		or sprintingBool ~= self.LastSyncedSprinting
		or curveSign ~= self.LastSyncedCurve
		or (now - self.LastSyncTime) >= 0.12
	then
		self.LastSyncedSpeed = speed
		self.LastSyncedSprinting = sprintingBool
		self.LastSyncedCurve = curveSign
		self.LastSyncTime = now
		self.Remotes.StateSync:FireServer({
			animState = desiredAnim,
			animStartTime = self.LastSyncedAnimStart,
			animDir = desiredDir,
			isSprinting = sprintingBool,
			moveSpeed = speed,
			chargeAlpha = chargeAlpha,
			curveBias = curveSign,
		})
	end
end

function PlayerController:update(dt: number)
	local char = self.Character
	local root = self.Root
	local hum = self.Humanoid
	if not char or not char.Parent or not root or not hum then
		self:_hideBallIndicators()
		return
	end

	local now = os.clock()
	local isPractice = self:_isPracticeMode()
	local inLobby = self:_isInLobby()
	local pitchFrozen = self:_isPitchFrozen()
	local lobbyBaseY = (Config.Lobby.Center.Y or 120) + STANDING_GROUND_Y
	local baseGroundY = if inLobby then lobbyBaseY else STANDING_GROUND_Y
	local arenaCenterZ = if isPractice then -1400 else 0

	if inLobby or pitchFrozen or isPractice then
		self:resetAbilityCooldowns()
	end

	if inLobby or pitchFrozen then
		self.IsChargingShot = false
		self.IsPreloadingLoose = false
		self.PendingFirstTimeShot = nil
		self.IsPowerShot = false
		self:_hideBallIndicators()
	end

	if pitchFrozen then
		self.CurrentVel = Vector3.zero
		self.VerticalVel = 0
		self.JumpHeightOffset = 0
		if inLobby and self:_isLockerOpen() and root.Position.Y > (baseGroundY + 0.05) then
			local groundedPos = Vector3.new(root.Position.X, baseGroundY, root.Position.Z)
			root.CFrame = CFrame.lookAt(groundedPos, groundedPos + self.FacingDir)
		end
		root.AssemblyLinearVelocity = Vector3.zero
		char:SetAttribute("MoveSpeed", 0)
		char:SetAttribute("IsSprinting", false)
		char:SetAttribute("ChargeAlpha", 0)
		self.CameraController:setShotPresentation(false, 0, false)
		self:_updateShootingModelTransparency(dt, false)
		return
	end

	if self.State ~= "Launched" then
		if hum.PlatformStand then
			hum.PlatformStand = false
		end
		if hum.AutoRotate then
			hum.AutoRotate = false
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

	local ball = if isPractice
		then (Workspace:FindFirstChild("PracticeFootball") :: BasePart?)
		else (Workspace:FindFirstChild("Football") :: BasePart?)
	local hasBall = self:_hasPossession(ball)
	local moveDir = self:_getMoveInput()

	if self.IsChargingShot and not hasBall and not self.IsPreloadingLoose then
		self.IsChargingShot = false
		self.IsPowerShot = false
		self:_hideTracer()
	end

	if self.State == "Action" then
		if now >= self.StateEndTime then
			self.State = "Free"
		end
	elseif self.State == "Slide" then
		if now >= self.StateEndTime then
			self.State = "SlideFall"
			self.StateEndTime = now + Config.Actions.SlideTackle.FallDuration
			self:_setAnim("Fall", 0)
		end
	elseif self.State == "SlideFall" then
		if now >= self.StateEndTime then
			self.State = "StandUp"
			self.StateEndTime = now + Config.Actions.SlideTackle.StandUpDuration
			self:_setAnim("StandUp", 0)
		end
	elseif self.State == "Launched" then
		local elapsedLaunch = now - self.LaunchStartTime
		local settledOnTurf = (elapsedLaunch >= 0.85)
			and (root.Position.Y <= 3.8)
			and (root.AssemblyLinearVelocity.Magnitude < 5.5)

		if settledOnTurf or now >= self.StateEndTime then
			local recoverX, recoverZ = clampRootXZToPitch(root.Position.X, root.Position.Z, arenaCenterZ)
			local recoverPos = Vector3.new(recoverX, STANDING_GROUND_Y, recoverZ)
			RagdollUtil.setRagdoll(char, false)
			self.VerticalVel = 0
			self.JumpHeightOffset = 0
			root.CFrame = CFrame.lookAt(recoverPos, recoverPos + self.FacingDir)
			self.State = "StandUp"
			self.StateEndTime = now + Config.Actions.Launch.StandUpDuration
			self.ActionCooldownUntil = self.StateEndTime + 0.25
			char:SetAttribute("IsRagdolled", false)
			self:_setAnim("StandUp", 0)
		end
	elseif self.State == "StandUp" then
		if now >= self.StateEndTime then
			self.State = "Free"
		end
	end

	if self.PendingFirstTimeShot and not isPractice then
		if now >= self.PendingFirstTimeShot.ExpiresAt then
			self.PendingFirstTimeShot = nil
		elseif ball and not hasBall then
			local canStrikeNow, distNow = self:_canPreloadLooseBall(ball, 28.0, 0.45)
			if not canStrikeNow then
				self.PendingFirstTimeShot = nil
			elseif distNow <= 8.2 then
				local queued = self.PendingFirstTimeShot
				self.PendingFirstTimeShot = nil
				self:_executeStrike(ball, queued.ChargeAlpha, queued.CurveSign, queued.IsPower, now)
			end
		end
	end

	if self.IsChargingShot and self.IsPreloadingLoose and ball and not hasBall and self.State == "Free" then
		local stillValid, _ = self:_canPreloadLooseBall(ball, 30.0, 0.42)
		if not stillValid then
			self.IsChargingShot = false
			self.IsPreloadingLoose = false
			self.IsPowerShot = false
			self:_hideTracer()
		end
	end

	local isExhausted = now < self.ExhaustedUntil
	local wantsSprint = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
	local isSprinting = wantsSprint and (not isExhausted) and (self.Stamina > 0.5) and (moveDir.Magnitude > 0.1)

	local chargeAlpha = 0
	if self.IsChargingShot then
		local rawHeld = math.max(0, now - self.ChargeStartTime)
		chargeAlpha = math.clamp(rawHeld / Config.Actions.ChargeFillTime, 0.08, 1.0)
	end

	if self.State == "Launched" then
		self._updateShootingModelTransparency(dt, false)
		self.CameraController:setShotPresentation(false, 0, false)
		self.HUD:updateMeters(
			self.Stamina / Config.Movement.MaxStamina,
			isExhausted,
			0,
			false,
			false,
			nil,
			false,
			math.max(0, self.PowerShotReadyAt - now),
			math.max(0, self.SlideTackleReadyAt - now),
			math.max(0, self.StandingTackleReadyAt - now)
		)
		self:_hideTracer()
		return
	end

	if self.State == "Free" then
		if isSprinting then
			self.Stamina = math.max(0, self.Stamina - Config.Movement.StaminaDrainPerSec * dt)
			if self.Stamina <= 0 then
				self.ExhaustedUntil = now + Config.Movement.StaminaExhaustCooldown
			end
		else
			self.Stamina = math.min(Config.Movement.MaxStamina, self.Stamina + Config.Movement.StaminaRegenPerSec * dt)
		end

		local effectiveMoveDir = moveDir
		local isHomingBall = false
		if self.IsChargingShot and self.IsPreloadingLoose and ball and not hasBall and moveDir.Magnitude < 0.1 then
			local homeDir = self:_getBallHomingMoveDir(ball)
			if homeDir.Magnitude > 0.1 then
				effectiveMoveDir = homeDir
				isHomingBall = true
			end
		end

		local isAirborne = self.JumpHeightOffset > 0.05 or math.abs(self.VerticalVel) > 0.5
		local targetSpeed = if isSprinting then Config.Movement.SprintSpeed else Config.Movement.WalkSpeed
		if hasBall then
			targetSpeed *= Config.Movement.DribbleSpeedMultiplier
		end
		if self.IsChargingShot then
			targetSpeed *= 0.76
		end

		if isAirborne then
			local airAccel = Config.Movement.JumpAirControlAccel or 11
			if effectiveMoveDir.Magnitude > 0.1 then
				local targetAirVel = effectiveMoveDir * self.AirMaxSpeed
				local diff = targetAirVel - self.CurrentVel
				local maxStep = airAccel * dt
				if diff.Magnitude <= maxStep then
					self.CurrentVel = targetAirVel
				else
					self.CurrentVel += diff.Unit * maxStep
				end
			else
				self.CurrentVel *= math.exp(-2.2 * dt)
			end
		else
			local targetVel = effectiveMoveDir * targetSpeed
			local rate = Config.Movement.Deceleration

			if effectiveMoveDir.Magnitude > 0.1 then
				local curSpeed = self.CurrentVel.Magnitude
				local turnDot = if curSpeed > 1.0 then self.CurrentVel.Unit:Dot(effectiveMoveDir) else 1.0

				if curSpeed > 1.0 and turnDot < 0.55 then
					local cutSeverity = (0.55 - turnDot) / 1.55
					self.CurrentVel *= math.exp(-(7.5 + cutSeverity * 10.5) * dt)
					if cutSeverity > 0.65 and curSpeed > 10.5 and (now - self.LastCutFleckTime) >= 0.14 then
						self.LastCutFleckTime = now
						self:_emitFootVFX("GrassFlecks", 3)
					end
				end

				rate = Config.Movement.Acceleration * (if turnDot < 0.25 then 1.45 else 1.0)
			end

			local diff = targetVel - self.CurrentVel
			local maxStep = rate * dt
			if diff.Magnitude <= maxStep then
				self.CurrentVel = targetVel
			else
				self.CurrentVel += diff.Unit * maxStep
			end
		end

		local desiredFace = self.FacingDir
		if self.CurrentVel.Magnitude > 0.3 then
			local faceGoal = if self.IsChargingShot and not isHomingBall
				then self.CameraController:getPlanarForward()
				elseif effectiveMoveDir.Magnitude > 0.1 then effectiveMoveDir
				else self.CurrentVel.Unit
			local turnRate = if isAirborne then (Config.Movement.TurnResponsiveness * 0.45) else Config.Movement.TurnResponsiveness
			desiredFace = rotateYawToward(self.FacingDir, faceGoal, turnRate, dt)
			self.FacingDir = desiredFace
		elseif self.IsChargingShot or hasBall then
			desiredFace = rotateYawToward(self.FacingDir, self.CameraController:getPlanarForward(), if isAirborne then 7 else 13, dt)
			self.FacingDir = desiredFace
		end

		local nextY = self:_stepVerticalMotion(dt, baseGroundY)
		local nx, nz = if inLobby
			then (root.Position.X + self.CurrentVel.X * dt), (root.Position.Z + self.CurrentVel.Z * dt)
			else clampRootXZToPitch(root.Position.X + self.CurrentVel.X * dt, root.Position.Z + self.CurrentVel.Z * dt, arenaCenterZ)
		local finalPos = Vector3.new(nx, nextY, nz)
		root.CFrame = CFrame.lookAt(finalPos, finalPos + desiredFace)
		root.AssemblyLinearVelocity = Vector3.new(self.CurrentVel.X, self.VerticalVel, self.CurrentVel.Z)
	else
		self.Stamina = math.min(Config.Movement.MaxStamina, self.Stamina + (Config.Movement.StaminaRegenPerSec * 0.5) * dt)
		if self.State == "Slide" then
			local remain = math.max(0, self.StateEndTime - now)
			local ratio = math.clamp(remain / Config.Actions.SlideTackle.SlideDuration, 0.25, 1)
			local slideVel = self.SlideDir * (Config.Actions.SlideTackle.SlideSpeed * ratio)
			self.CurrentVel = slideVel
			local nextY = self:_stepVerticalMotion(dt, baseGroundY)
			local nx, nz = clampRootXZToPitch(root.Position.X + slideVel.X * dt, root.Position.Z + slideVel.Z * dt, arenaCenterZ)
			local finalPos = Vector3.new(nx, nextY, nz)
			root.CFrame = CFrame.lookAt(finalPos, finalPos + self.FacingDir)
			root.AssemblyLinearVelocity = Vector3.new(slideVel.X, self.VerticalVel, slideVel.Z)

			if (now - self.LastSlideFleckTime) >= 0.08 then
				self.LastSlideFleckTime = now
				self:_emitFootVFX("GrassFlecks", 4)
			end
		elseif self.State == "Action" then
			self.CurrentVel *= math.exp(-6 * dt)
			local nextY = self:_stepVerticalMotion(dt, baseGroundY)
			local nx, nz = clampRootXZToPitch(root.Position.X + self.CurrentVel.X * dt, root.Position.Z + self.CurrentVel.Z * dt, arenaCenterZ)
			local finalPos = Vector3.new(nx, nextY, nz)
			root.CFrame = CFrame.lookAt(finalPos, finalPos + self.FacingDir)
			root.AssemblyLinearVelocity = Vector3.new(self.CurrentVel.X, self.VerticalVel, self.CurrentVel.Z)
		else
			self.CurrentVel *= math.exp(-8 * dt)
			local nextY = self:_stepVerticalMotion(dt, baseGroundY)
			local nx, nz = if inLobby
				then (root.Position.X + self.CurrentVel.X * dt), (root.Position.Z + self.CurrentVel.Z * dt)
				else clampRootXZToPitch(root.Position.X + self.CurrentVel.X * dt, root.Position.Z + self.CurrentVel.Z * dt, arenaCenterZ)
			local finalPos = Vector3.new(nx, nextY, nz)
			root.CFrame = CFrame.lookAt(finalPos, finalPos + self.FacingDir)
			root.AssemblyLinearVelocity = Vector3.new(self.CurrentVel.X, self.VerticalVel, self.CurrentVel.Z)
		end
	end

	local curveSign = self:_getCurveSign()
	local showShootingFade = not inLobby and ((self.IsChargingShot and self.State == "Free") or (self.State == "Action" and self.ModelTransparency > 0.02))
	self:_updateShootingModelTransparency(dt, showShootingFade)

	local showCamZoom = not inLobby and (self.IsChargingShot and self.State == "Free")
	self.CameraController:setShotPresentation(showCamZoom, curveSign, self.IsPowerShot)

	if ball and hasBall and not inLobby and not isPractice then
		self:_updatePossessedBall(dt, ball, root)
		if self.PossessionRing then
			self.PossessionRing.Position = Vector3.new(ball.Position.X, 0.06, ball.Position.Z)
			self.PossessionRing.Transparency = 0.25
		end
	elseif self.PossessionRing then
		self.PossessionRing.Transparency = 1
	end

	if self.IsChargingShot and self.State == "Free" and not inLobby and not isPractice then
		local camAim = self.CameraController:getAimDirection()
		local launchOrigin = if hasBall
			then ShotPhysics.computeLaunchOrigin(root.Position, camAim)
			else (if ball then ball.Position else ShotPhysics.computeLaunchOrigin(root.Position, camAim))

		local shotKind = if self.IsPowerShot
			then "PowerShot"
			elseif curveSign ~= 0 then "CurveShot"
			else "NormalShot"

		local visAlpha = 1.0
		if not hasBall and ball then
			local flatDist = Vector3.new(ball.Position.X - root.Position.X, 0, ball.Position.Z - root.Position.Z).Magnitude
			local maxPreload = Config.Actions.PreloadMaxDistance
			local proxT = math.clamp(1 - (flatDist / math.max(maxPreload, 1)), 0, 1)
			visAlpha = 0.14 + 0.86 * (proxT * proxT)
		end

		local vel, spin = ShotPhysics.computeShot(camAim, chargeAlpha, shotKind, curveSign, self.CurrentVel.Magnitude)
		self:_updateTracer(launchOrigin, vel, spin, chargeAlpha, self.IsPowerShot, visAlpha)
	else
		self:_hideTracer()
	end

	local aerialOption = if (self.State == "Free" and not inLobby and not isPractice) then self:_getAerialOption(ball) else nil
	local powerRemain = math.max(0, self.PowerShotReadyAt - now)
	local slideRemain = math.max(0, self.SlideTackleReadyAt - now)
	local pokeRemain = math.max(0, self.StandingTackleReadyAt - now)

	self.HUD:updateMeters(
		self.Stamina / Config.Movement.MaxStamina,
		isExhausted,
		if isPractice then 0 else chargeAlpha,
		curveSign ~= 0,
		self.IsPowerShot,
		aerialOption,
		hasBall,
		powerRemain,
		slideRemain,
		pokeRemain
	)

	if ball and not inLobby and not isPractice then
		self.HUD:updateFrame(ball, char)
	else
		self.HUD:updateFrame(nil, char)
	end

	self:_syncAttributes(now, char, moveDir, isSprinting, chargeAlpha)
end

return PlayerController
