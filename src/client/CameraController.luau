--!strict
-- Familiar, responsive Roblox close third-person + first-person action camera
-- with dynamic shot zoom-in and curve-direction camera shift/angle framing:
-- - Smooth mouse-look rotation around the player (yaw & pitch)
-- - Zooms in smoothly when preparing/selecting a shot (extra zoom on Power Shot)
-- - Shifts camera to the left/right & angles subtly when curving Left/Right
-- - Keeps getAimDirection() strictly aligned to mouse-look in both 3rd & 1st person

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

	-- Dynamic shot zoom & curve camera angle state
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

	self.SmoothedFocus = Vector3.new(0, 6, 24)
	self.Initialized = false
	self.MouseLocked = true
	self.MenuOpen = false
	self.IsFirstPerson = false

	self:_bindInputs()
	return self
end

function CameraController:_bindInputs()
	GuiService.MenuOpened:Connect(function()
		self.MenuOpen = true
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end)

	GuiService.MenuClosed:Connect(function()
		self.MenuOpen = false
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
		if self.MenuOpen then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseMovement and self.MouseLocked then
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

-- Called every frame by PlayerController to drive smooth shot zoom & curve camera framing
function CameraController:setShotPresentation(isCharging: boolean, curveSign: number, isPowerShot: boolean)
	self.ShotCharging = isCharging
	self.ShotCurveSign = curveSign
	self.ShotIsPower = isPowerShot
end

-- Brief smooth follow-through linger right after a shot is struck
function CameraController:pulseShotLinger(curveSign: number, isPowerShot: boolean)
	self.LingerUntil = os.clock() + (if isPowerShot then 0.30 else 0.22)
	self.LingerCurveSign = curveSign
	self.LingerIsPower = isPowerShot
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
	if not self.MouseLocked then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
	return self.MouseLocked
end

function CameraController:resetView()
	self.Yaw = 0
	self.Pitch = math.rad(Config.Camera.DefaultPitchDeg)
	self.LingerUntil = 0
	self.Initialized = false
end

-- Exact 3D camera forward aim direction (unaffected by decorative curve roll/shift)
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

function CameraController:_applyFirstPersonTransparency(character: Model, hide: boolean)
	local targetMod = if hide then 1 else 0
	for _, desc in character:GetDescendants() do
		if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" then
			if desc.LocalTransparencyModifier ~= targetMod then
				desc.LocalTransparencyModifier = targetMod
			end
		end
	end
end

function CameraController:update(dt: number, character: Model?)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end

	cam.CameraType = Enum.CameraType.Scriptable

	if self.MouseLocked and not self.MenuOpen then
		if UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
		if UserInputService.MouseIconEnabled then
			UserInputService.MouseIconEnabled = false
		end
	end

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

	-- Compute dynamic shot zoom-in, FOV tightening, lateral curve shift, and subtle angle tilt
	local targetZoom = 0
	local targetFov = cfg.FieldOfView
	if activeShoot then
		targetZoom = if activePower then cfg.PowerShotZoomIn else cfg.ShotZoomIn
		targetFov = cfg.FieldOfView + (if activePower then cfg.PowerShotFovDelta else cfg.ShotFovDelta)
	end

	local targetLateral = 0
	local targetRollDeg = 0
	if activeCurve ~= 0 then
		-- Curving Left (-1) shifts camera to the left (-X) & tilts subtly; Right (+1) shifts right (+X)
		targetLateral = activeCurve * (if activeShoot then cfg.CurveShootShift else cfg.CurveIdleShift)
		targetRollDeg = -activeCurve * (if activeShoot then cfg.CurveShootRollDeg else cfg.CurveIdleRollDeg)
	end

	local fxAlpha = 1 - math.exp(-11 * dt)
	self.CurrentZoomOffset += (targetZoom - self.CurrentZoomOffset) * fxAlpha
	self.CurrentFov += (targetFov - self.CurrentFov) * fxAlpha
	self.CurrentLateralShift += (targetLateral - self.CurrentLateralShift) * fxAlpha
	self.CurrentRollRad += (math.rad(targetRollDeg) - self.CurrentRollRad) * fxAlpha

	cam.FieldOfView = self.CurrentFov

	-- Smooth base zoom distance
	self.CurrentDistance += (self.TargetDistance - self.CurrentDistance) * (1 - math.exp(-16 * dt))
	local inFirstPerson = self.CurrentDistance <= cfg.FirstPersonThreshold
	self.IsFirstPerson = inFirstPerson
	self:_applyFirstPersonTransparency(character, inFirstPerson)

	local baseRot = CFrame.Angles(0, self.Yaw, 0) * CFrame.Angles(self.Pitch, 0, 0)
	local angledRot = baseRot * CFrame.Angles(0, 0, self.CurrentRollRad)

	local targetFocus = root.Position + Vector3.new(0, if inFirstPerson then cfg.FirstPersonEyeHeight else cfg.FocusHeight, 0)
	if not self.Initialized then
		self.SmoothedFocus = targetFocus
		self.Initialized = true
	else
		local followAlpha = 1 - math.exp(-cfg.FollowSmoothness * dt)
		self.SmoothedFocus = self.SmoothedFocus:Lerp(targetFocus, followAlpha)
	end

	if inFirstPerson then
		cam.CFrame = CFrame.new(self.SmoothedFocus) * angledRot
		return
	end

	-- Apply shot zoom-in (clamped safely so third-person never accidentally enters head)
	local effectiveDist = math.max(5.8, self.CurrentDistance - self.CurrentZoomOffset)
	-- Apply base shoulder offset + curve lateral shift (left when curving left, right when curving right)
	local totalRightOffset = cfg.ShoulderOffset + self.CurrentLateralShift
	local shoulderPivot = self.SmoothedFocus + baseRot.RightVector * totalRightOffset
	local desiredCamPos = shoulderPivot - baseRot.LookVector * effectiveDist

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

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = ignoreList
	rayParams.IgnoreWater = true

	local offsetVec = desiredCamPos - shoulderPivot
	local rayResult = Workspace:Raycast(shoulderPivot, offsetVec, rayParams)
	local finalCamPos = desiredCamPos
	if rayResult then
		local safeDist = math.max(1.5, rayResult.Distance - 0.7)
		finalCamPos = shoulderPivot + offsetVec.Unit * safeDist
	end

	if finalCamPos.Y < 1.35 then
		finalCamPos = Vector3.new(finalCamPos.X, 1.35, finalCamPos.Z)
	end

	cam.CFrame = CFrame.new(finalCamPos) * angledRot
end

return CameraController
