--!strict
-- Familiar, responsive Roblox close third-person + first-person action camera.
-- - Smooth mouse-look rotation around the player (yaw & pitch)
-- - Supports both Close Third-Person (default 12.5 studs) and First-Person (V or scroll wheel)
-- - Identical 3D mouse-look aim direction in both views
-- - Raycast anti-clipping against walls, posts, and ground; zero overhead lock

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
	self.Yaw = 0 -- 0 rad faces -Z (toward Away/Target Goal)
	self.Pitch = math.rad(cfg.DefaultPitchDeg)
	self.TargetDistance = cfg.DefaultDistance
	self.CurrentDistance = cfg.DefaultDistance
	self.SavedThirdPersonDistance = cfg.DefaultDistance

	self.SmoothedFocus = Vector3.new(0, 6, 22)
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
				-- Zoom in smoothly; cross threshold straight into First-Person
				if self.TargetDistance <= cfg.MinThirdPersonDistance then
					self.TargetDistance = 0
				else
					self.TargetDistance = math.max(cfg.MinThirdPersonDistance, self.TargetDistance - 2.0)
					self.SavedThirdPersonDistance = self.TargetDistance
				end
			elseif delta < 0 then
				-- Zoom out smoothly into close third-person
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
	self.Initialized = false
end

-- Exact 3D camera forward aim direction (identical in Third-Person and First-Person)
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
	cam.FieldOfView = Config.Camera.FieldOfView

	-- Keep mouse locked smoothly when active so mouse-look and RMB curve shot never conflict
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
	local rotCF = CFrame.Angles(0, self.Yaw, 0) * CFrame.Angles(self.Pitch, 0, 0)

	-- Smooth zoom distance
	self.CurrentDistance += (self.TargetDistance - self.CurrentDistance) * (1 - math.exp(-16 * dt))
	local inFirstPerson = self.CurrentDistance <= cfg.FirstPersonThreshold
	self.IsFirstPerson = inFirstPerson
	self:_applyFirstPersonTransparency(character, inFirstPerson)

	-- Smooth follow pivot aimed at player's upper body (zero lag, zero abrupt jumps)
	local targetFocus = root.Position + Vector3.new(0, if inFirstPerson then cfg.FirstPersonEyeHeight else cfg.FocusHeight, 0)
	if not self.Initialized then
		self.SmoothedFocus = targetFocus
		self.Initialized = true
	else
		local followAlpha = 1 - math.exp(-cfg.FollowSmoothness * dt)
		self.SmoothedFocus = self.SmoothedFocus:Lerp(targetFocus, followAlpha)
	end

	if inFirstPerson then
		-- First-person view right at eye level using exact same mouse-look rotation
		cam.CFrame = CFrame.new(self.SmoothedFocus) * rotCF
		return
	end

	-- Third-person close action camera behind and slightly above player, slight shoulder offset
	local shoulderPivot = self.SmoothedFocus + rotCF.RightVector * cfg.ShoulderOffset
	local desiredCamPos = shoulderPivot - rotCF.LookVector * self.CurrentDistance

	-- Raycast anti-clipping against stadium walls, stands, and goal posts
	local ignoreList: { Instance } = { character }
	local ball = Workspace:FindFirstChild("Football")
	if ball then
		table.insert(ignoreList, ball)
	end
	local gk = Workspace:FindFirstChild("Goalkeeper")
	if gk then
		table.insert(ignoreList, gk)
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

	-- Never clip below grass surface
	if finalCamPos.Y < 1.35 then
		finalCamPos = Vector3.new(finalCamPos.X, 1.35, finalCamPos.Z)
	end

	-- Keep camera orientation aligned strictly with mouse-look aim so crosshair = exact aim
	cam.CFrame = CFrame.new(finalCamPos) * rotCF
end

return CameraController
