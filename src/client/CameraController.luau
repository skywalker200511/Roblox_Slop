--!strict
-- Responsive Roblox close third-person + first-person action camera.
-- Locks cursor cleanly onto the viewport on click/focus when MouseLocked is
-- enabled, supports impact camera shake on heavy Power Shots, and caches
-- character parts & RaycastParams for smooth high-FPS rendering.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local CameraController = {}
CameraController.__index = CameraController

function CameraController.new()
	local self = setmetatable({}, CameraController)

	local cfg = Config.Camera
	self.Yaw = 0
	self.Pitch = math.rad(cfg.DefaultPitchDeg)
	self.TargetDistance = cfg.DefaultDistance
	self.CurrentDistance = cfg.DefaultDistance
	self.SavedThirdPersonDistance = cfg.DefaultDistance

	self.ShotCharging = false
	self.ShotCurveSign = 0
	self.ShotIsPower = false
	self.LingerUntil = 0
	self.LingerCurveSign = 0
	self.LingerIsPower = false

	self.CurrentZoomOffset = 0
	self.CurrentFov = cfg.FieldOfView
	self.CurrentLateralShift = 0
	self.CurrentRollRad = 0
	self.ExternalTransparency = 0

	self.ShakeTimeLeft = 0
	self.ShakeDuration = 0.25
	self.ShakeIntensity = 0

	self.CachedCharacter = nil :: Model?
	self.CachedParts = {} :: { BasePart }
	self.LastAppliedTransparency = -1
	self.LastRayFilterUpdate = 0
	self.RayParams = RaycastParams.new()
	self.RayParams.FilterType = Enum.RaycastFilterType.Exclude
	self.RayParams.IgnoreWater = true

	self.SmoothedFocus = Vector3.new(0, 6, 24)
	self.Initialized = false
	self.MouseLocked = true
	self.MenuOpen = false
	self.IsFirstPerson = false

	self:_bindInputs()
	return self
end

function CameraController:_enforceCursorLock()
	if self.MouseLocked and not self.MenuOpen then
		if UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
		if UserInputService.MouseIconEnabled then
			UserInputService.MouseIconEnabled = false
		end
	end
end

function CameraController:_bindInputs()
	GuiService.MenuOpened:Connect(function()
		self.MenuOpen = true
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end)

	GuiService.MenuClosed:Connect(function()
		self.MenuOpen = false
		self:_enforceCursorLock()
	end)

	UserInputService.WindowFocused:Connect(function()
		self:_enforceCursorLock()
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or self.MenuOpen then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 then
			self:_enforceCursorLock()
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
		if self.MenuOpen then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseMovement and self.MouseLocked then
			if UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
				UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
			end
			local sens = math.rad(Config.Camera.MouseSensitivity)
			self.Yaw -= input.Delta.X * sens
			self.Pitch = math.clamp(
				self.Pitch - input.Delta.Y * sens,
				math.rad(Config.Camera.MinPitchDeg),
				math.rad(Config.Camera.MaxPitchDeg)
			)
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not gameProcessed then
			local delta = input.Position.Z
			local cfg = Config.Camera
			if delta > 0 then
				if self.TargetDistance <= cfg.MinThirdPersonDistance then
					self.TargetDistance = 0
				else
					self.TargetDistance = math.max(cfg.MinThirdPersonDistance, self.TargetDistance - 2.0)
					self.SavedThirdPersonDistance = self.TargetDistance
				end
			elseif delta < 0 then
				if self.TargetDistance < cfg.MinThirdPersonDistance then
					self.TargetDistance = cfg.MinThirdPersonDistance
				else
					self.TargetDistance = math.min(cfg.MaxThirdPersonDistance, self.TargetDistance + 2.0)
				end
				self.SavedThirdPersonDistance = self.TargetDistance
			end
		end
	end)
end

function CameraController:setShotPresentation(isCharging: boolean, curveSign: number, isPowerShot: boolean)
	self.ShotCharging = isCharging
	self.ShotCurveSign = curveSign
	self.ShotIsPower = isPowerShot
end

function CameraController:setExternalTransparency(alpha: number)
	self.ExternalTransparency = math.clamp(alpha, 0, 1)
end

function CameraController:pulseShotLinger(curveSign: number, isPowerShot: boolean)
	self.LingerUntil = os.clock() + (if isPowerShot then 0.30 else 0.22)
	self.LingerCurveSign = curveSign
	self.LingerIsPower = isPowerShot
end

function CameraController:triggerShake(intensity: number, duration: number)
	self.ShakeIntensity = math.max(self.ShakeIntensity, intensity)
	self.ShakeDuration = math.max(duration, 0.05)
	self.ShakeTimeLeft = self.ShakeDuration
end

function CameraController:toggleViewMode(): string
	if self.TargetDistance <= Config.Camera.FirstPersonThreshold then
		self.TargetDistance = math.clamp(
			self.SavedThirdPersonDistance,
			Config.Camera.MinThirdPersonDistance,
			Config.Camera.MaxThirdPersonDistance
		)
		return "Third-Person"
	else
		self.SavedThirdPersonDistance = self.TargetDistance
		self.TargetDistance = 0
		return "First-Person"
	end
end

function CameraController:toggleMouseLock(): boolean
	self.MouseLocked = not self.MouseLocked
	if self.MouseLocked then
		self:_enforceCursorLock()
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
	return self.MouseLocked
end

function CameraController:resetView()
	self.Yaw = 0
	self.Pitch = math.rad(Config.Camera.DefaultPitchDeg)
	self.LingerUntil = 0
	self.CurrentLateralShift = 0
	self.CurrentRollRad = 0
	self.ExternalTransparency = 0
	self.ShakeTimeLeft = 0
	self.ShakeIntensity = 0
	self.LastAppliedTransparency = -1
	self.Initialized = false
	self:_enforceCursorLock()
end

function CameraController:getAimDirection(): Vector3
	local rotCF = CFrame.Angles(0, self.Yaw, 0) * CFrame.Angles(self.Pitch, 0, 0)
	return rotCF.LookVector
end

function CameraController:getPlanarForward(): Vector3
	local rotCF = CFrame.Angles(0, self.Yaw, 0)
	return rotCF.LookVector
end

function CameraController:getPlanarRight(): Vector3
	local rotCF = CFrame.Angles(0, self.Yaw, 0)
	return rotCF.RightVector
end

function CameraController:_cacheCharacterParts(character: Model)
	if self.CachedCharacter == character then
		return
	end
	self.CachedCharacter = character
	self.LastAppliedTransparency = -1
	local parts: { BasePart } = {}
	for _, desc in character:GetDescendants() do
		if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" then
			table.insert(parts, desc)
		end
	end
	self.CachedParts = parts
end

function CameraController:_applyCharacterTransparency(character: Model, inFirstPerson: boolean)
	self:_cacheCharacterParts(character)
	local targetMod = if inFirstPerson then 1 else self.ExternalTransparency
	if math.abs(targetMod - self.LastAppliedTransparency) < 0.002 then
		return
	end
	self.LastAppliedTransparency = targetMod
	for _, part in self.CachedParts do
		part.LocalTransparencyModifier = targetMod
	end
end

function CameraController:_refreshRayFilter(character: Model, now: number)
	if (now - self.LastRayFilterUpdate) < 1.0 and self.CachedCharacter == character then
		return
	end
	self.LastRayFilterUpdate = now
	local ignoreList: { Instance } = { character }
	local ball = Workspace:FindFirstChild("Football")
	if ball then
		table.insert(ignoreList, ball)
	end
	local gk = Workspace:FindFirstChild("Goalkeeper")
	if gk then
		table.insert(ignoreList, gk)
	end
	local opp = Workspace:FindFirstChild("OpponentDummy")
	if opp then
		table.insert(ignoreList, opp)
	end
	local clientInd = Workspace:FindFirstChild("ClientIndicators")
	if clientInd then
		table.insert(ignoreList, clientInd)
	end
	self.RayParams.FilterDescendantsInstances = ignoreList
end

function CameraController:update(dt: number, character: Model?)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end

	cam.CameraType = Enum.CameraType.Scriptable
	self:_enforceCursorLock()

	local root = if character then (character:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not root or not character then
		return
	end

	local cfg = Config.Camera
	local now = os.clock()
	local isLingering = now < self.LingerUntil
	local activeShoot = self.ShotCharging or isLingering
	local activePower = if self.ShotCharging then self.ShotIsPower elseif isLingering then self.LingerIsPower else false
	local activeCurve = if self.ShotCurveSign ~= 0
		then self.ShotCurveSign
		elseif isLingering then self.LingerCurveSign
		else 0

	local targetZoom = 0
	local targetFov = cfg.FieldOfView
	if activeShoot then
		targetZoom = if activePower then cfg.PowerShotZoomIn else cfg.ShotZoomIn
		targetFov = cfg.FieldOfView + (if activePower then cfg.PowerShotFovDelta else cfg.ShotFovDelta)
	end

	local targetLateral = 0
	local targetRollDeg = 0
	if activeCurve ~= 0 then
		targetLateral = activeCurve * (if activeShoot then cfg.CurveShootShift else cfg.CurveIdleShift)
		targetRollDeg = -activeCurve * (if activeShoot then cfg.CurveShootRollDeg else cfg.CurveIdleRollDeg)
	end

	local fxAlpha = 1 - math.exp(-12 * dt)
	self.CurrentZoomOffset += (targetZoom - self.CurrentZoomOffset) * fxAlpha
	self.CurrentFov += (targetFov - self.CurrentFov) * fxAlpha
	self.CurrentLateralShift += (targetLateral - self.CurrentLateralShift) * fxAlpha
	self.CurrentRollRad += (math.rad(targetRollDeg) - self.CurrentRollRad) * fxAlpha

	cam.FieldOfView = self.CurrentFov

	self.CurrentDistance += (self.TargetDistance - self.CurrentDistance) * (1 - math.exp(-16 * dt))
	local inFirstPerson = self.CurrentDistance <= cfg.FirstPersonThreshold
	self.IsFirstPerson = inFirstPerson
	self:_applyCharacterTransparency(character, inFirstPerson)

	local baseRot = CFrame.Angles(0, self.Yaw, 0) * CFrame.Angles(self.Pitch, 0, 0)
	local angledRot = baseRot * CFrame.Angles(0, 0, self.CurrentRollRad)

	local shakeOffset = Vector3.zero
	local shakeRoll = 0
	if self.ShakeTimeLeft > 0 then
		self.ShakeTimeLeft = math.max(0, self.ShakeTimeLeft - dt)
		local decay = (self.ShakeTimeLeft / self.ShakeDuration) ^ 2
		local t = now * 52
		local amp = self.ShakeIntensity * decay
		shakeOffset = baseRot.RightVector * (math.sin(t) * amp)
			+ baseRot.UpVector * (math.cos(t * 1.37) * amp * 0.75)
		shakeRoll = math.sin(t * 1.15) * math.rad(1.8) * decay
	else
		self.ShakeIntensity = 0
	end
	local finalRot = angledRot * CFrame.Angles(0, 0, shakeRoll)

	local targetFocus = root.Position + Vector3.new(0, if inFirstPerson then cfg.FirstPersonEyeHeight else cfg.FocusHeight, 0)
	if not self.Initialized then
		self.SmoothedFocus = targetFocus
		self.Initialized = true
	else
		local followAlpha = 1 - math.exp(-cfg.FollowSmoothness * dt)
		self.SmoothedFocus = self.SmoothedFocus:Lerp(targetFocus, followAlpha)
	end

	if inFirstPerson then
		cam.CFrame = CFrame.new(self.SmoothedFocus + shakeOffset) * finalRot
		return
	end

	local effectiveDist = math.max(5.8, self.CurrentDistance - self.CurrentZoomOffset)
	local totalRightOffset = cfg.ShoulderOffset + self.CurrentLateralShift
	local pivot = self.SmoothedFocus + baseRot.RightVector * totalRightOffset
	local desiredCamPos = pivot - baseRot.LookVector * effectiveDist

	self:_refreshRayFilter(character, now)
	local offsetVec = desiredCamPos - pivot
	local rayResult = Workspace:Raycast(pivot, offsetVec, self.RayParams)
	local finalCamPos = desiredCamPos
	if rayResult then
		local safeDist = math.max(1.5, rayResult.Distance - 0.7)
		finalCamPos = pivot + offsetVec.Unit * safeDist
	end

	if finalCamPos.Y < 1.35 then
		finalCamPos = Vector3.new(finalCamPos.X, 1.35, finalCamPos.Z)
	end

	cam.CFrame = CFrame.new(finalCamPos + shakeOffset) * finalRot
end

return CameraController
