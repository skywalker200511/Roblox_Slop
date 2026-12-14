--!strict
-- Smooth centered 3rd-person / 1st-person mouse-look camera with cushioned
-- vertical focus tracking (so grounded bipedal physics bob & landings feel
-- weighty and comfortable without jitter), directional yaw resets, cursor lock
-- control for UI modals, camera override yield during Replays/Locker/Celebration,
-- impact shake on Power Shots & tackles, dual-GK raycast filter, and full-body
-- hiding in first-person view.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local CameraController = {}
CameraController.__index = CameraController

function CameraController.new()
	local self = setmetatable({}, CameraController)
	self.Yaw = 0
	self.Pitch = math.rad(Config.Camera.DefaultPitchDeg)
	self.TargetDistance = Config.Camera.DefaultDistance
	self.CurrentDistance = Config.Camera.DefaultDistance
	self.SavedThirdPersonDistance = Config.Camera.DefaultDistance
	self.IsFirstPerson = false
	self.MouseLocked = false
	self.RightClickLooking = false
	self.ExternalCursorUnlock = false
	self.OverrideActive = false
	self.Initialized = false
	self.CurrentCamPos = Vector3.zero
	self.SmoothedFocusPos = Vector3.zero
	self.FocusInitialized = false

	self.ShotZoomOffset = 0
	self.TargetShotZoomOffset = 0
	self.ShotFovOffset = 0
	self.TargetShotFovOffset = 0
	self.CurveShiftX = 0
	self.TargetCurveShiftX = 0
	self.CurrentRollRad = 0
	self.TargetRollRad = 0
	self.ShotLingerUntil = 0
	self.LingerCurveSign = 0
	self.LingerIsPower = false
	self.ExternalTransparency = 0

	self.ShakeAmp = 0
	self.ShakeDuration = 0
	self.ShakeStart = 0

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

	self:_bindInput()
	return self
end

function CameraController:_applyMouseLockState()
	if self.ExternalCursorUnlock then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		return
	end
	if self.MouseLocked or self.RightClickLooking then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		UserInputService.MouseIconEnabled = false
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

function CameraController:_startRightClickLook()
	if self.MouseLocked or self.ExternalCursorUnlock or self.OverrideActive then
		return
	end
	self.RightClickLooking = true
	self:_applyMouseLockState()
end

function CameraController:_stopRightClickLook(forceUnlock: boolean?)
	if forceUnlock or self.RightClickLooking then
		self.RightClickLooking = false
		self:_applyMouseLockState()
	end
end

function CameraController:_bindInput()
	UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
		if self.OverrideActive or self.ExternalCursorUnlock then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseMovement then
			if self.MouseLocked or self.RightClickLooking then
				local sens = Config.Camera.MouseSensitivity * 0.01
				self.Yaw -= input.Delta.X * sens
				self.Pitch = math.clamp(
					self.Pitch - input.Delta.Y * sens,
					math.rad(Config.Camera.MinPitchDeg),
					math.rad(Config.Camera.MaxPitchDeg)
				)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not gameProcessed then
			local delta = input.Position.Z
			local nextDist = self.TargetDistance - delta * 2.2
			if nextDist <= Config.Camera.FirstPersonThreshold then
				self.TargetDistance = 0
			elseif self.TargetDistance <= Config.Camera.FirstPersonThreshold and delta < 0 then
				self.TargetDistance = math.max(Config.Camera.MinThirdPersonDistance, self.SavedThirdPersonDistance)
			else
				self.TargetDistance = math.clamp(
					nextDist,
					Config.Camera.MinThirdPersonDistance,
					Config.Camera.MaxThirdPersonDistance
				)
				self.SavedThirdPersonDistance = self.TargetDistance
			end
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or self.OverrideActive or self.ExternalCursorUnlock then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			self:_startRightClickLook()
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			self:_stopRightClickLook(false)
		end
	end)

	UserInputService.WindowFocusReleased:Connect(function()
		self.MouseLocked = false
		self:_stopRightClickLook(true)
	end)

	GuiService.MenuOpened:Connect(function()
		self.MouseLocked = false
		self:_stopRightClickLook(true)
	end)
end

function CameraController:setCursorUnlocked(unlocked: boolean)
	self.ExternalCursorUnlock = unlocked
	if unlocked then
		self.MouseLocked = false
		self.RightClickLooking = false
	end
	self:_applyMouseLockState()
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
		self.FocusInitialized = false
	end
end

function CameraController:setMouseLock(locked: boolean)
	if self.ExternalCursorUnlock then
		self.MouseLocked = false
		self:_applyMouseLockState()
		return
	end
	self.MouseLocked = locked
	if locked then
		self.RightClickLooking = false
	end
	self:_applyMouseLockState()
end

function CameraController:toggleMouseLock()
	if self.ExternalCursorUnlock then
		return
	end
	self:setMouseLock(not self.MouseLocked)
end

function CameraController:toggleViewMode()
	if self.TargetDistance <= Config.Camera.FirstPersonThreshold then
		self.TargetDistance = math.max(Config.Camera.MinThirdPersonDistance, self.SavedThirdPersonDistance)
	else
		self.SavedThirdPersonDistance = self.TargetDistance
		self.TargetDistance = 0
	end
end

function CameraController:resetView(targetYaw: number?)
	self.Yaw = if typeof(targetYaw) == "number" then targetYaw else 0
	self.Pitch = math.rad(Config.Camera.DefaultPitchDeg)
	self.Initialized = false
	self.FocusInitialized = false
	self.ShotLingerUntil = 0
	self.TargetShotZoomOffset = 0
	self.TargetShotFovOffset = 0
	self.TargetCurveShiftX = 0
	self.TargetRollRad = 0
	self.ExternalTransparency = 0
end

function CameraController:setExternalTransparency(alpha: number)
	self.ExternalTransparency = math.clamp(alpha, 0, 0.92)
end

function CameraController:setShotPresentation(isCharging: boolean, curveSign: number, isPowerShot: boolean)
	local cfg = Config.Camera
	local now = os.clock()
	local lingering = now < self.ShotLingerUntil

	local activeCurve = if isCharging
		then curveSign
		elseif lingering then self.LingerCurveSign
		else curveSign
	local activePower = if isCharging then isPowerShot elseif lingering then self.LingerIsPower else false

	if isCharging or lingering then
		self.TargetShotZoomOffset = if activePower then cfg.PowerShotZoomIn else cfg.ShotZoomIn
		self.TargetShotFovOffset = if activePower then cfg.PowerShotFovDelta else cfg.ShotFovDelta
		self.TargetCurveShiftX = activeCurve * cfg.CurveShootShift
		self.TargetRollRad = math.rad(-activeCurve * cfg.CurveShootRollDeg)
	else
		self.TargetShotZoomOffset = 0
		self.TargetShotFovOffset = 0
		self.TargetCurveShiftX = activeCurve * cfg.CurveIdleShift
		self.TargetRollRad = math.rad(-activeCurve * cfg.CurveIdleRollDeg)
	end
end

function CameraController:pulseShotLinger(curveSign: number, isPowerShot: boolean)
	self.LingerCurveSign = curveSign
	self.LingerIsPower = isPowerShot
	self.ShotLingerUntil = os.clock() + (if isPowerShot then 0.34 else 0.22)
end

function CameraController:triggerShake(amplitude: number, duration: number)
	self.ShakeAmp = math.max(self.ShakeAmp, amplitude)
	self.ShakeDuration = math.max(duration, 0.05)
	self.ShakeStart = os.clock()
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

	local camera = Workspace.CurrentCamera
	if not camera or not character then
		return
	end

	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end

	local cfg = Config.Camera
	local now = os.clock()

	if self.RightClickLooking and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		self:_stopRightClickLook(true)
	end

	local presAlpha = 1 - math.exp(-12 * dt)
	self.ShotZoomOffset += (self.TargetShotZoomOffset - self.ShotZoomOffset) * presAlpha
	self.ShotFovOffset += (self.TargetShotFovOffset - self.ShotFovOffset) * presAlpha
	self.CurveShiftX += (self.TargetCurveShiftX - self.CurveShiftX) * presAlpha
	self.CurrentRollRad += (self.TargetRollRad - self.CurrentRollRad) * presAlpha

	self.CurrentDistance += (self.TargetDistance - self.CurrentDistance) * (1 - math.exp(-16 * dt))
	local inFirstPerson = self.CurrentDistance <= cfg.FirstPersonThreshold
	local hideFullBody = inFirstPerson or self.CurrentDistance <= 2.4
	self.IsFirstPerson = inFirstPerson
	self:_applyCharacterTransparency(character, hideFullBody)

	local baseRot = CFrame.Angles(0, self.Yaw, 0) * CFrame.Angles(self.Pitch, 0, 0)
	local angledRot = baseRot * CFrame.Angles(0, 0, self.CurrentRollRad)

	local shakeOffset = Vector3.zero
	if self.ShakeAmp > 0.001 then
		local elapsed = now - self.ShakeStart
		if elapsed >= self.ShakeDuration then
			self.ShakeAmp = 0
		else
			local decay = (1 - elapsed / self.ShakeDuration) ^ 2
			local freq = 42
			shakeOffset = Vector3.new(
				math.sin(elapsed * freq * 1.13) * self.ShakeAmp * decay,
				math.cos(elapsed * freq * 0.91) * self.ShakeAmp * decay * 0.7,
				0
			)
		end
	end

	-- Split horizontal / vertical focus smoothing so bipedal physics stride bob &
	-- landing compression read smoothly without camera micro-jitter.
	local rawTargetY = if inFirstPerson
		then (root.Position.Y + cfg.FirstPersonEyeHeight)
		else (root.Position.Y + cfg.FocusHeight)
	local rawFocus = Vector3.new(root.Position.X, rawTargetY, root.Position.Z)

	if not self.FocusInitialized or (rawFocus - self.SmoothedFocusPos).Magnitude > 14 then
		self.SmoothedFocusPos = rawFocus
		self.FocusInitialized = true
	else
		local horizRate = cfg.FocusHorizontalSmoothness or 28
		local vertRate = if inFirstPerson then 18 else (cfg.FocusVerticalSmoothness or 12)
		local hAlpha = 1 - math.exp(-horizRate * dt)
		local vAlpha = 1 - math.exp(-vertRate * dt)
		self.SmoothedFocusPos = Vector3.new(
			self.SmoothedFocusPos.X + (rawFocus.X - self.SmoothedFocusPos.X) * hAlpha,
			self.SmoothedFocusPos.Y + (rawFocus.Y - self.SmoothedFocusPos.Y) * vAlpha,
			self.SmoothedFocusPos.Z + (rawFocus.Z - self.SmoothedFocusPos.Z) * hAlpha
		)
	end

	if inFirstPerson then
		local eyePos = self.SmoothedFocusPos + angledRot:VectorToWorldSpace(shakeOffset)
		camera.CFrame = CFrame.new(eyePos) * angledRot
		camera.FieldOfView = cfg.FieldOfView + 6 + self.ShotFovOffset * 0.45
		self.CurrentCamPos = eyePos
		self.Initialized = true
		return
	end

	local focusPos = self.SmoothedFocusPos
	local lookVec = baseRot.LookVector
	local rightVec = baseRot.RightVector

	local effectiveDist = math.max(cfg.MinThirdPersonDistance - 2.6, self.CurrentDistance - self.ShotZoomOffset)
	local desiredPos = focusPos - lookVec * effectiveDist + rightVec * (cfg.ShoulderOffset + self.CurveShiftX)

	self:_refreshRayFilter(character, now)
	local rayResult = Workspace:Raycast(focusPos, desiredPos - focusPos, self.RayParams)
	if rayResult then
		desiredPos = rayResult.Position - (desiredPos - focusPos).Unit * 0.45
	end

	local minCamY = if root.Position.Y >= 60 then ((Config.Lobby.Center.Y or 120) + 1.2) else 1.2
	if desiredPos.Y < minCamY then
		desiredPos = Vector3.new(desiredPos.X, minCamY, desiredPos.Z)
	end

	if not self.Initialized or (desiredPos - self.CurrentCamPos).Magnitude > 18 then
		self.CurrentCamPos = desiredPos
		self.Initialized = true
	else
		local followAlpha = 1 - math.exp(-cfg.FollowSmoothness * dt)
		self.CurrentCamPos = self.CurrentCamPos:Lerp(desiredPos, followAlpha)
	end

	local finalPos = self.CurrentCamPos + angledRot:VectorToWorldSpace(shakeOffset)
	local lookTarget = focusPos + lookVec * 38 + rightVec * (self.CurveShiftX * 0.42)
	camera.CFrame = CFrame.lookAt(finalPos, lookTarget) * CFrame.Angles(0, 0, self.CurrentRollRad)
	camera.FieldOfView = cfg.FieldOfView + self.ShotFovOffset
end

return CameraController
