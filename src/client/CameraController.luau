--!strict
-- Responsive close 3rd-person + 1st-person action camera:
-- - Locks cursor cleanly to center on join (`MouseLocked = true`, `LockCenter`),
--   supports Alt unlock + right-click drag look (`LockCurrentPosition`),
--   and matches WASD movement 1:1 with exact `Yaw`/`Pitch` (zero lookAt drift).
-- - Cushions vertical focus tracking so grounded bipedal stride bob & landings
--   feel smooth and comfortable without jitter.
-- - Provides `setMouseLocked`, `setMouseLock`, and `setCursorUnlocked` aliases
--   so Locker Room, Showpiece, Side Picker, Match Summary, and Goal Celebration
--   modals unlock/restore the cursor reliably without errors.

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
	self.IsFirstPerson = false
	self.LastThirdPersonDistance = cfg.DefaultDistance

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

	self.OverrideActive = false
	self.ExternalCursorUnlock = false

	self.CachedCharacter = nil :: Model?
	self.CachedParts = {} :: { BasePart }
	self.CachedVisuals = {} :: { Instance }
	self.DescendantAddedConn = nil :: RBXScriptConnection?
	self.DescendantRemovingConn = nil :: RBXScriptConnection?
	self.CacheDirty = false
	self.LastAppliedTransparency = -1
	self.LastHiddenExtras = false
	self.LastRayFilterUpdate = 0
	self.RayParams = RaycastParams.new()
	self.RayParams.FilterType = Enum.RaycastFilterType.Exclude
	self.RayParams.IgnoreWater = true

	self.SmoothedFocus = Vector3.new(0, 6, 24)
	self.Initialized = false
	self.MouseLocked = true
	self.MenuOpen = false
	self.RightClickLooking = false
	self.LastRightDragPos = nil :: Vector2?

	self:_bindInputs()
	return self
end

function CameraController:_stopRightClickLook(restoreDefaultBehavior: boolean?)
	if not self.RightClickLooking then
		return
	end
	self.RightClickLooking = false
	self.LastRightDragPos = nil
	if restoreDefaultBehavior and (not self.MouseLocked or self.ExternalCursorUnlock) then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

function CameraController:_enforceCursorLock()
	if self.MenuOpen or self.OverrideActive then
		return
	end

	if self.ExternalCursorUnlock then
		if UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		if not UserInputService.MouseIconEnabled then
			UserInputService.MouseIconEnabled = true
		end
		return
	end

	if self.MouseLocked then
		if UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
		if UserInputService.MouseIconEnabled then
			UserInputService.MouseIconEnabled = false
		end
	elseif self.RightClickLooking then
		if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
			if UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCurrentPosition then
				UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
			end
		else
			self:_stopRightClickLook(true)
		end
	end
end

function CameraController:_applyLookDelta(dx: number, dy: number)
	if dx == 0 and dy == 0 then
		return
	end
	local sens = math.rad(Config.Camera.MouseSensitivity)
	self.Yaw -= dx * sens
	self.Pitch = math.clamp(
		self.Pitch - dy * sens,
		math.rad(Config.Camera.MinPitchDeg),
		math.rad(Config.Camera.MaxPitchDeg)
	)
end

function CameraController:_bindInputs()
	GuiService.MenuOpened:Connect(function()
		self.MenuOpen = true
		self:_stopRightClickLook(false)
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

	UserInputService.WindowFocusReleased:Connect(function()
		self:_stopRightClickLook(true)
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or self.MenuOpen or self.OverrideActive or self.ExternalCursorUnlock then
			return
		end

		if self.MouseLocked then
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 then
				self:_enforceCursorLock()
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			self.RightClickLooking = true
			self.LastRightDragPos = Vector2.new(input.Position.X, input.Position.Y)
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			self:_stopRightClickLook(not self.OverrideActive)
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
		if self.MenuOpen or self.OverrideActive or self.ExternalCursorUnlock then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseMovement then
			if self.MouseLocked then
				if UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
					UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
				end
				self:_applyLookDelta(input.Delta.X, input.Delta.Y)
			elseif self.RightClickLooking then
				if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
					self:_stopRightClickLook(true)
					return
				end
				if UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCurrentPosition then
					UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
				end
				local dx = input.Delta.X
				local dy = input.Delta.Y
				local curPos = Vector2.new(input.Position.X, input.Position.Y)
				if dx == 0 and dy == 0 and self.LastRightDragPos then
					dx = curPos.X - self.LastRightDragPos.X
					dy = curPos.Y - self.LastRightDragPos.Y
				end
				self.LastRightDragPos = curPos
				self:_applyLookDelta(dx, dy)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not gameProcessed then
			local cfg = Config.Camera
			local nextDist = self.TargetDistance - input.Position.Z * 1.6
			if nextDist < cfg.MinThirdPersonDistance then
				self.TargetDistance = 0
			else
				self.TargetDistance = math.clamp(nextDist, cfg.MinThirdPersonDistance, cfg.MaxThirdPersonDistance)
				self.LastThirdPersonDistance = self.TargetDistance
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

function CameraController:setOverrideActive(active: boolean)
	self.OverrideActive = active
	if active then
		self:_stopRightClickLook(false)
		if self.CachedCharacter and self.CachedCharacter.Parent then
			self:_applyTransparencyValue(self.CachedCharacter, 0, false)
		end
	else
		self.LastAppliedTransparency = -1
		self.Initialized = false
	end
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
			self.LastThirdPersonDistance,
			Config.Camera.MinThirdPersonDistance,
			Config.Camera.MaxThirdPersonDistance
		)
		return "3rd Person"
	else
		self.LastThirdPersonDistance = self.TargetDistance
		self.TargetDistance = 0
		return "1st Person"
	end
end

function CameraController:setCursorUnlocked(unlocked: boolean)
	self.ExternalCursorUnlock = unlocked
	self:_stopRightClickLook(false)
	if unlocked then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	else
		self:_enforceCursorLock()
	end
end

function CameraController:setMouseLocked(locked: boolean)
	self.MouseLocked = locked
	self:_stopRightClickLook(false)
	if locked and not self.ExternalCursorUnlock then
		self:_enforceCursorLock()
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

-- Alias for callers using setMouseLock
function CameraController:setMouseLock(locked: boolean)
	self:setMouseLocked(locked)
end

function CameraController:toggleMouseLock(): boolean
	if self.ExternalCursorUnlock then
		return false
	end
	self:setMouseLocked(not self.MouseLocked)
	return self.MouseLocked
end

function CameraController:resetView(targetYaw: number?)
	local cfg = Config.Camera
	self.Yaw = if typeof(targetYaw) == "number" then targetYaw else 0
	self.Pitch = math.rad(cfg.DefaultPitchDeg)
	self.ShotCharging = false
	self.ShotCurveSign = 0
	self.ShotIsPower = false
	self.LingerUntil = 0
	self.CurrentLateralShift = 0
	self.CurrentRollRad = 0
	self.ExternalTransparency = 0
	self.ShakeTimeLeft = 0
	self.ShakeIntensity = 0
	self.LastAppliedTransparency = -1
	self.Initialized = false
	self:_stopRightClickLook(false)
	self:_enforceCursorLock()
end

function CameraController:getAimDirection(): Vector3
	local rotCF = CFrame.Angles(0, self.Yaw, 0) * CFrame.Angles(self.Pitch, 0, 0)
	return rotCF.LookVector.Unit
end

function CameraController:getPlanarForward(): Vector3
	local rotCF = CFrame.Angles(0, self.Yaw, 0)
	return rotCF.LookVector
end

function CameraController:getPlanarRight(): Vector3
	local rotCF = CFrame.Angles(0, self.Yaw, 0)
	return rotCF.RightVector
end

local function isExtraHideableVisual(inst: Instance): boolean
	return inst:IsA("SurfaceGui")
		or inst:IsA("BillboardGui")
		or inst:IsA("ParticleEmitter")
		or inst:IsA("Trail")
		or inst:IsA("Beam")
		or inst:IsA("Decal")
		or inst:IsA("Texture")
end

function CameraController:_rebuildCharacterCache(character: Model)
	local parts: { BasePart } = {}
	local visuals: { Instance } = {}
	for _, desc in character:GetDescendants() do
		if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" then
			table.insert(parts, desc)
		elseif isExtraHideableVisual(desc) then
			table.insert(visuals, desc)
		end
	end
	self.CachedParts = parts
	self.CachedVisuals = visuals
	self.CacheDirty = false
	self.LastAppliedTransparency = -1
end

function CameraController:_cacheCharacterParts(character: Model)
	if self.CachedCharacter == character then
		if self.CacheDirty then
			self:_rebuildCharacterCache(character)
		end
		return
	end

	if self.DescendantAddedConn then
		self.DescendantAddedConn:Disconnect()
		self.DescendantAddedConn = nil
	end
	if self.DescendantRemovingConn then
		self.DescendantRemovingConn:Disconnect()
		self.DescendantRemovingConn = nil
	end

	self.CachedCharacter = character
	self:_rebuildCharacterCache(character)

	self.DescendantAddedConn = character.DescendantAdded:Connect(function(desc: Instance)
		if (desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart") or isExtraHideableVisual(desc) then
			self.CacheDirty = true
		end
	end)
	self.DescendantRemovingConn = character.DescendantRemoving:Connect(function(desc: Instance)
		if (desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart") or isExtraHideableVisual(desc) then
			self.CacheDirty = true
		end
	end)
end

function CameraController:_applyTransparencyValue(character: Model, targetMod: number, hideExtras: boolean)
	self:_cacheCharacterParts(character)
	if math.abs(targetMod - self.LastAppliedTransparency) < 0.002 and hideExtras == self.LastHiddenExtras then
		return
	end
	self.LastAppliedTransparency = targetMod
	self.LastHiddenExtras = hideExtras

	for _, part in self.CachedParts do
		if part.Parent then
			part.LocalTransparencyModifier = targetMod
		end
	end

	for _, vis in self.CachedVisuals do
		if not vis.Parent then
			continue
		end
		if vis:IsA("Decal") or vis:IsA("Texture") then
			if hideExtras then
				if vis:GetAttribute("_fpOrigTransp") == nil then
					vis:SetAttribute("_fpOrigTransp", vis.Transparency)
				end
				vis.Transparency = 1
			else
				local orig = vis:GetAttribute("_fpOrigTransp")
				if typeof(orig) == "number" then
					vis.Transparency = orig
					vis:SetAttribute("_fpOrigTransp", nil)
				end
			end
		elseif
			vis:IsA("SurfaceGui")
			or vis:IsA("BillboardGui")
			or vis:IsA("ParticleEmitter")
			or vis:IsA("Trail")
			or vis:IsA("Beam")
		then
			local toggleObj = vis :: any
			if hideExtras then
				if vis:GetAttribute("_fpOrigEnabled") == nil then
					vis:SetAttribute("_fpOrigEnabled", toggleObj.Enabled == true)
				end
				toggleObj.Enabled = false
			else
				local orig = vis:GetAttribute("_fpOrigEnabled")
				if orig ~= nil then
					toggleObj.Enabled = orig == true
					vis:SetAttribute("_fpOrigEnabled", nil)
				end
			end
		end
	end
end

function CameraController:_applyCharacterTransparency(character: Model, hideFullBody: boolean)
	local targetMod = if hideFullBody then 1 else self.ExternalTransparency
	local hideExtras = hideFullBody or targetMod >= 0.99
	self:_applyTransparencyValue(character, targetMod, hideExtras)
end

function CameraController:_refreshRayFilter(character: Model, now: number)
	if (now - self.LastRayFilterUpdate) < 0.75 and self.CachedCharacter == character then
		return
	end
	self.LastRayFilterUpdate = now

	local ignoreList: { Instance } = { character }
	for _, name in {
		"Football",
		"PracticeFootball",
		"ClientIndicators",
		"Goalkeeper",
		"GoalkeeperNorth",
		"GoalkeeperSouth",
		"OpponentDummy",
	} do
		local obj = Workspace:FindFirstChild(name)
		if obj then
			table.insert(ignoreList, obj)
		end
	end
	local practiceArena = Workspace:FindFirstChild("PracticeArena")
	if practiceArena then
		local pBall = practiceArena:FindFirstChild("PracticeFootball")
		if pBall then
			table.insert(ignoreList, pBall)
		end
		local pDef = practiceArena:FindFirstChild("PracticeDefender")
		if pDef then
			table.insert(ignoreList, pDef)
		end
	end
	local stadium = Workspace:FindFirstChild("Stadium")
	if stadium then
		local walls = stadium:FindFirstChild("PitchBorderWalls")
		if walls then
			table.insert(ignoreList, walls)
		end
	end
	self.RayParams.FilterDescendantsInstances = ignoreList
end

function CameraController:update(dt: number, character: Model?)
	if self.OverrideActive then
		return
	end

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
	local lingering = now < self.LingerUntil

	local activeShot = self.ShotCharging or lingering
	local activePower = if self.ShotCharging then self.ShotIsPower else (lingering and self.LingerIsPower)
	local activeCurve = if self.ShotCharging
		then self.ShotCurveSign
		elseif lingering then self.LingerCurveSign
		else self.ShotCurveSign

	local targetZoom = 0
	local targetFov = cfg.FieldOfView
	local targetShift = 0
	local targetRollDeg = 0

	if activeShot then
		targetZoom = if activePower then cfg.PowerShotZoomIn else cfg.ShotZoomIn
		targetFov = cfg.FieldOfView + (if activePower then cfg.PowerShotFovDelta else cfg.ShotFovDelta)
		if activeCurve ~= 0 then
			targetShift = activeCurve * cfg.CurveShootShift
			targetRollDeg = -activeCurve * cfg.CurveShootRollDeg
		end
	elseif activeCurve ~= 0 then
		targetShift = activeCurve * cfg.CurveIdleShift
		targetRollDeg = -activeCurve * cfg.CurveIdleRollDeg
	end

	local presAlpha = 1 - math.exp(-10 * dt)
	self.CurrentZoomOffset += (targetZoom - self.CurrentZoomOffset) * presAlpha
	self.CurrentFov += (targetFov - self.CurrentFov) * presAlpha
	self.CurrentLateralShift += (targetShift - self.CurrentLateralShift) * presAlpha
	self.CurrentRollRad += (math.rad(targetRollDeg) - self.CurrentRollRad) * presAlpha
	cam.FieldOfView = self.CurrentFov

	self.CurrentDistance += (self.TargetDistance - self.CurrentDistance) * (1 - math.exp(-16 * dt))
	local inFirstPerson = self.CurrentDistance <= cfg.FirstPersonThreshold
	local hideFullBody = inFirstPerson or self.CurrentDistance <= 2.4
	self.IsFirstPerson = inFirstPerson
	self:_applyCharacterTransparency(character, hideFullBody)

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
	if not self.Initialized or (targetFocus - self.SmoothedFocus).Magnitude > 16 then
		self.SmoothedFocus = targetFocus
		self.Initialized = true
	else
		local horizRate = cfg.FocusHorizontalSmoothness or 28
		local vertRate = if inFirstPerson then 18 else (cfg.FocusVerticalSmoothness or 12)
		local hAlpha = 1 - math.exp(-horizRate * dt)
		local vAlpha = 1 - math.exp(-vertRate * dt)
		self.SmoothedFocus = Vector3.new(
			self.SmoothedFocus.X + (targetFocus.X - self.SmoothedFocus.X) * hAlpha,
			self.SmoothedFocus.Y + (targetFocus.Y - self.SmoothedFocus.Y) * vAlpha,
			self.SmoothedFocus.Z + (targetFocus.Z - self.SmoothedFocus.Z) * hAlpha
		)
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

	local minCamY = if root.Position.Y >= 60 then ((Config.Lobby.Center.Y or 120) + 1.35) else 1.35
	if finalCamPos.Y < minCamY then
		finalCamPos = Vector3.new(finalCamPos.X, minCamY, finalCamPos.Z)
	end

	-- Exact Yaw/Pitch orientation so WASD always matches the camera view 1:1
	cam.CFrame = CFrame.new(finalCamPos + shakeOffset) * finalRot
end

return CameraController
