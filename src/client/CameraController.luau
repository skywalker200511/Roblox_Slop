--!strict
-- Responsive Roblox close third-person + first-person action camera.
-- Locks cursor cleanly onto the viewport on click/focus when MouseLocked is
-- enabled, supports right-click drag look when unlocked with Alt (Task 18),
-- directional yaw resets (for side swaps & team spawns), deterministic cursor
-- lock control for UI modals, camera override yield during cinematic Goal
-- Replays & Locker Room preview, impact shake on Power Shots, dual-GK raycast
-- filter, and cached character transparency updates.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local CameraController = {}
CameraController.__index = CameraController

local function isPartInPlayers(part: BasePart): boolean
	local cur: Instance? = part
	while cur and cur ~= Workspace do
		if cur:IsA("Model") and game:GetService("Players"):GetPlayerFromCharacter(cur) ~= nil then
			return true
		end
		cur = cur.Parent
	end
	return false
end

local function isIgnorablePart(part: BasePart): boolean
	if part.Transparency >= 0.99 then
		return true
	end
	if part.Name == "BallShadow" or part.Name == "PossessionRing" then
		return true
	end
	if part.Name == "ClientIndicators" or part:FindFirstAncestor("ClientIndicators") then
		return true
	end
	if part.Name == "Goalkeeper" or part:FindFirstAncestor("Goalkeeper") then
		return true
	end
	if part.Name == "GoalkeeperNorth" or part:FindFirstAncestor("GoalkeeperNorth") then
		return true
	end
	if part.Name == "GoalkeeperSouth" or part:FindFirstAncestor("GoalkeeperSouth") then
		return true
	end
	if isPartInPlayers(part) then
		return true
	end
	return false
end

function CameraController.new()
	local self = setmetatable({}, CameraController)

	local cfg = Config.Camera
	self.Yaw = 0
	self.Pitch = math.rad(cfg.DefaultPitchDeg)
	self.TargetDistance = cfg.DefaultDistance
	self.CurrentDistance = cfg.DefaultDistance
	self.CamPos = Vector3.zero
	self.CamLook = Vector3.zero
	self.ShakeIntensity = 0
	self.ShakeSeed = math.random() * 100
	self.LastAppliedTransparency = -1
	self.OverrideActive = false
	self.IsChargingShot = false
	self.CurveSign = 0
	self.IsPowerShot = false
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
	if restoreDefaultBehavior and not self.MouseLocked then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

function CameraController:_enforceCursorLock()
	if self.MenuOpen or self.OverrideActive then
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
		self:_stopRightClickLook(false)
		self:_enforceCursorLock()
	end)

	UserInputService.WindowFocused:Connect(function()
		self:_stopRightClickLook(false)
		self:_enforceCursorLock()
	end)

	UserInputService.WindowFocusReleased:Connect(function()
		self:_stopRightClickLook(true)
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or self.MenuOpen or self.OverrideActive then
			return
		end

		if self.MouseLocked then
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 then
				self:_enforceCursorLock()
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			-- Alt-unlocked right-click drag look: anchor cursor at current position so
			-- MouseMovement delivers smooth infinite look deltas just like native Roblox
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
		if self.MenuOpen or self.OverrideActive then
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
				self.TargetDistance = if self.TargetDistance <= cfg.MinThirdPersonDistance then 0 else cfg.MinThirdPersonDistance
			else
				self.TargetDistance = math.clamp(nextDist, cfg.MinThirdPersonDistance, cfg.MaxThirdPersonDistance)
			end
		end
	end)
end

function CameraController:setOverrideActive(active: boolean)
	self.OverrideActive = active
	if active then
		self:_stopRightClickLook(false)
	else
		self.LastAppliedTransparency = -1
		self.Initialized = false
	end
end

function CameraController:setShotPresentation(isCharging: boolean, curveSign: number, isPowerShot: boolean)
	self.IsChargingShot = isCharging
	self.CurveSign = curveSign
	self.IsPowerShot = isPowerShot
end

function CameraController:toggleViewMode()
	local cfg = Config.Camera
	if self.TargetDistance <= cfg.FirstPersonThreshold then
		self.TargetDistance = cfg.DefaultDistance
	else
		self.TargetDistance = 0
	end
end

function CameraController:isFirstPerson(): boolean
	return self.CurrentDistance <= Config.Camera.FirstPersonThreshold
end

function CameraController:getFlatLookVector(): Vector3
	local look = Vector3.new(
		-math.sin(self.Yaw) * math.cos(self.Pitch),
		0,
		-math.cos(self.Yaw) * math.cos(self.Pitch)
	)
	if look.Magnitude < 0.001 then
		return Vector3.new(0, 0, -1)
	end
	return look.Unit
end

function CameraController:getAimVector(): Vector3
	local aim = Vector3.new(
		-math.sin(self.Yaw) * math.cos(self.Pitch),
		math.sin(self.Pitch),
		-math.cos(self.Yaw) * math.cos(self.Pitch)
	)
	if aim.Magnitude < 0.001 then
		return Vector3.new(0, 0, -1)
	end
	return aim.Unit
end

function CameraController:setMouseLocked(locked: boolean)
	self.MouseLocked = locked
	self:_stopRightClickLook(false)
	if locked then
		self:_enforceCursorLock()
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

function CameraController:toggleMouseLock()
	self:setMouseLocked(not self.MouseLocked)
end

function CameraController:triggerShake(intensity: number, duration: number?)
	local _ = duration
	self.ShakeIntensity = math.max(self.ShakeIntensity, intensity)
end

function CameraController:_setCharacterTransparency(character: Model?, transparency: number)
	if not character then
		return
	end
	local isFirstPerson = (transparency >= 0.99)
	for _, obj in character:GetDescendants() do
		if obj:IsA("BasePart") and obj.Name ~= "HumanoidRootPart" then
			if isFirstPerson then
				-- Hide every character limb, joint, hair, facial hair, and accessory in
				-- first-person so eyebrows, hair, sleeves, and arms never block the view.
				obj.LocalTransparencyModifier = 1
			else
				obj.LocalTransparencyModifier = transparency
			end
		end
	end
end

function CameraController:resetView(targetYaw: number?)
	local cfg = Config.Camera
	self.Yaw = if typeof(targetYaw) == "number" then targetYaw else 0
	self.Pitch = math.rad(cfg.DefaultPitchDeg)
	self.TargetDistance = cfg.DefaultDistance
	self.CurrentDistance = cfg.DefaultDistance
	self.IsChargingShot = false
	self.CurveSign = 0
	self.IsPowerShot = false
	self.ShakeIntensity = 0
	self.LastAppliedTransparency = -1
	self.Initialized = false
	self:_stopRightClickLook(false)
	self:_enforceCursorLock()
end

function CameraController:update(dt: number, character: Model?)
	if self.OverrideActive then
		self:_setCharacterTransparency(character, 0)
		return
	end

	self:_enforceCursorLock()

	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	if cam.CameraType ~= Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Scriptable
	end

	if not character or not character.Parent then
		self:_setCharacterTransparency(character, 0)
		return
	end

	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		self:_setCharacterTransparency(character, 0)
		return
	end

	local cfg = Config.Camera
	local distAlpha = 1 - math.exp(-cfg.FollowSmoothness * dt)
	self.CurrentDistance += (self.TargetDistance - self.CurrentDistance) * distAlpha

	local isFirstPerson = self.CurrentDistance <= cfg.FirstPersonThreshold
	local focusPos = root.Position + Vector3.new(0, if isFirstPerson then cfg.FirstPersonEyeHeight else cfg.FocusHeight, 0)

	local cosP = math.cos(self.Pitch)
	local sinP = math.sin(self.Pitch)
	local sinY = math.sin(self.Yaw)
	local cosY = math.cos(self.Yaw)

	local forward = Vector3.new(-sinY * cosP, sinP, -cosY * cosP)
	if forward.Magnitude < 0.001 then
		forward = Vector3.new(0, 0, -1)
	else
		forward = forward.Unit
	end

	local desiredPos: Vector3
	local desiredLook: Vector3

	if isFirstPerson then
		local t = math.clamp(self.CurrentDistance / math.max(cfg.FirstPersonThreshold, 0.01), 0, 1)
		local eyeOffset = forward * (0.38 + t * 0.45)
		desiredPos = focusPos + eyeOffset
		desiredLook = desiredPos + forward * 40
	else
		local right = Vector3.new(cosY, 0, -sinY)
		local desiredDist = self.CurrentDistance
		if self.IsChargingShot then
			desiredDist -= if self.IsPowerShot then cfg.PowerShotZoomIn else cfg.ShotZoomIn
		end
		desiredDist = math.max(cfg.FirstPersonThreshold + 0.5, desiredDist)

		local shoulderShift = right * cfg.ShoulderOffset
		local curveShiftAmt = 0
		if self.CurveSign ~= 0 then
			local shiftCfg = if self.IsChargingShot then cfg.CurveShootShift else cfg.CurveIdleShift
			curveShiftAmt = self.CurveSign * (shiftCfg or 0)
		end

		local pivot = focusPos + shoulderShift + right * curveShiftAmt
		local candidatePos = pivot - forward * desiredDist
		if candidatePos.Y < root.Position.Y - 1.2 then
			candidatePos = Vector3.new(candidatePos.X, root.Position.Y - 1.2, candidatePos.Z)
		end

		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		local filterList: { Instance } = { character }
		local ball = Workspace:FindFirstChild("Football")
		if ball then
			table.insert(filterList, ball)
		end
		for _, desc in Workspace:GetDescendants() do
			if desc:IsA("BasePart") and isIgnorablePart(desc) then
				table.insert(filterList, desc)
			end
		end
		rayParams.FilterDescendantsInstances = filterList

		local rayDir = candidatePos - pivot
		local rayLen = rayDir.Magnitude
		if rayLen > 0.05 then
			local hit = Workspace:Raycast(pivot, rayDir.Unit * rayLen, rayParams)
			if hit then
				local safeDist = math.max(cfg.FirstPersonThreshold + 0.4, hit.Distance - 0.65)
				candidatePos = pivot + rayDir.Unit * safeDist
			end
		end

		desiredPos = candidatePos
		desiredLook = pivot + forward * 24
	end

	if not self.Initialized then
		self.CamPos = desiredPos
		self.CamLook = desiredLook
		self.Initialized = true
	else
		local posAlpha = 1 - math.exp(-cfg.FollowSmoothness * dt)
		local lookAlpha = 1 - math.exp(-(cfg.FollowSmoothness * 1.15) * dt)
		self.CamPos = self.CamPos:Lerp(desiredPos, posAlpha)
		self.CamLook = self.CamLook:Lerp(desiredLook, lookAlpha)
	end

	local shakeOffset = Vector3.zero
	if self.ShakeIntensity > 0.001 then
		local t = os.clock() * 42 + self.ShakeSeed
		shakeOffset = Vector3.new(
			math.sin(t * 1.7) * self.ShakeIntensity,
			math.cos(t * 2.1) * self.ShakeIntensity * 0.75,
			math.sin(t * 1.3) * self.ShakeIntensity * 0.5
		)
		self.ShakeIntensity = math.max(0, self.ShakeIntensity - dt * 2.6)
	end

	local targetFov = cfg.FieldOfView
	if not isFirstPerson and self.IsChargingShot then
		targetFov += if self.IsPowerShot then (cfg.PowerShotFovDelta or 0) else (cfg.ShotFovDelta or 0)
	end
	local fovAlpha = 1 - math.exp(-12 * dt)
	cam.FieldOfView += (targetFov - cam.FieldOfView) * fovAlpha

	local finalPos = self.CamPos + shakeOffset
	local finalCf = CFrame.lookAt(finalPos, self.CamLook + shakeOffset)
	if not isFirstPerson and self.CurveSign ~= 0 then
		local rollCfg = if self.IsChargingShot then cfg.CurveShootRollDeg else cfg.CurveIdleRollDeg
		local rollRad = math.rad(-self.CurveSign * (rollCfg or 0))
		finalCf *= CFrame.Angles(0, 0, rollRad)
	end
	cam.CFrame = finalCf

	local targetTransp = 0
	if isFirstPerson then
		targetTransp = 1
	elseif self.CurrentDistance < 4.5 then
		targetTransp = math.clamp(1 - ((self.CurrentDistance - 1.8) / 2.7), 0, 0.72)
	end

	if math.abs(targetTransp - self.LastAppliedTransparency) > 0.01 or isFirstPerson then
		self.LastAppliedTransparency = targetTransp
		self:_setCharacterTransparency(character, targetTransp)
	end
end

return CameraController
