--!strict
-- Responsive, smooth stadium follow camera that keeps the player, ball,
-- and relevant goal clearly visible without jarring shake.
-- Press V to toggle between Dynamic Attack Follow and High Broadcast View.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local CameraController = {}
CameraController.__index = CameraController

function CameraController.new()
	local self = setmetatable({}, CameraController)
	self.Mode = "Follow" -- "Follow" | "Broadcast"
	self.CurrentPos = Vector3.new(0, 18, 42)
	self.CurrentLook = Vector3.new(0, 2, -20)
	self.Initialized = false
	return self
end

function CameraController:toggleMode(): string
	self.Mode = if self.Mode == "Follow" then "Broadcast" else "Follow"
	return self.Mode
end

function CameraController:update(dt: number, character: Model?, ball: BasePart?)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end

	cam.CameraType = Enum.CameraType.Scriptable

	local root = if character then (character:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not root then
		return
	end

	local playerPos = root.Position
	local ballPos = if ball then ball.Position else playerPos
	local goalFocus = Vector3.new(0, 3, Config.Goal.AwayGoalZ)

	local desiredPos: Vector3
	local desiredLook: Vector3

	if self.Mode == "Follow" then
		-- Blend focus cleanly between player, ball, and target goal so all three stay readable
		local distToBall = (ballPos - playerPos).Magnitude
		local ballWeight = math.clamp(0.34 - (distToBall / 240) * 0.14, 0.18, 0.36)
		local anchor = playerPos:Lerp(ballPos, ballWeight)

		-- Pull camera subtly back & up as player nears the goal so keeper + net stay framed
		local goalProximity = math.clamp(1 - math.abs(playerPos.Z - Config.Goal.AwayGoalZ) / 140, 0, 1)
		local camOffsetZ = 25 + goalProximity * 4
		local camHeight = 15.5 + goalProximity * 3.5

		desiredPos = Vector3.new(
			math.clamp(anchor.X * 0.88, -76, 76),
			math.max(playerPos.Y, 3) + camHeight,
			anchor.Z + camOffsetZ
		)

		-- Look slightly ahead toward ball and target goal
		local lookTarget = anchor:Lerp(goalFocus, 0.18 + goalProximity * 0.18)
		desiredLook = Vector3.new(lookTarget.X, math.clamp(ballPos.Y * 0.35 + 2.2, 2.0, 9.0), lookTarget.Z - 8)
	else
		-- High Broadcast View: elevated wide pitch perspective
		local mid = playerPos:Lerp(ballPos, 0.42)
		desiredPos = Vector3.new(
			math.clamp(mid.X * 0.72, -68, 68),
			28,
			math.clamp(mid.Z + 38, -88, 152)
		)
		desiredLook = Vector3.new(mid.X * 0.9, 2.0, mid.Z - 14)
	end

	if not self.Initialized then
		self.CurrentPos = desiredPos
		self.CurrentLook = desiredLook
		self.Initialized = true
	else
		local posAlpha = 1 - math.exp(-7.5 * dt)
		local lookAlpha = 1 - math.exp(-10.0 * dt)
		self.CurrentPos = self.CurrentPos:Lerp(desiredPos, posAlpha)
		self.CurrentLook = self.CurrentLook:Lerp(desiredLook, lookAlpha)
	end

	cam.CFrame = CFrame.lookAt(self.CurrentPos, self.CurrentLook)
end

return CameraController
