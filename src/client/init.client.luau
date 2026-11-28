--!strict
-- Client bootstrap:
-- - Disables conflicting default Roblox Backpack & ControlModule cleanly
-- - Initializes centered mouse-look CameraController, HUDController, PlayerController, NetSimulator
-- - Drives 60 FPS procedural Motor6D/IK animations and dynamic goal-net cloth physics

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local CameraController = require(script.CameraController)
local HUDController = require(script.HUDController)
local NetSimulator = require(script.NetSimulator)
local PlayerController = require(script.PlayerController)
local ProceduralAnimator = require(ReplicatedStorage.Shared.ProceduralAnimator)

local localPlayer = Players.LocalPlayer

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end)

task.spawn(function()
	local playerScripts = localPlayer:WaitForChild("PlayerScripts", 5)
	if playerScripts then
		local playerModuleScript = playerScripts:WaitForChild("PlayerModule", 5)
		if playerModuleScript then
			local ok, playerModule = pcall(require, playerModuleScript)
			if ok and playerModule and playerModule.GetControls then
				local controls = playerModule:GetControls()
				if controls and controls.Disable then
					controls:Disable()
				end
			end
		end
	end
end)

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local remotes = {
	Action = remotesFolder:WaitForChild("PlayerAction") :: RemoteEvent,
	StateSync = remotesFolder:WaitForChild("PlayerStateSync") :: RemoteEvent,
	Feedback = remotesFolder:WaitForChild("FeedbackEvent") :: RemoteEvent,
	ScoreUpdate = remotesFolder:WaitForChild("ScoreUpdate") :: RemoteEvent,
	DribbleTouch = remotesFolder:WaitForChild("DribbleTouch") :: RemoteEvent,
	LaunchPlayer = remotesFolder:WaitForChild("LaunchPlayer") :: RemoteEvent,
	ResetCamera = remotesFolder:WaitForChild("ResetCamera") :: RemoteEvent,
}

local cameraController = CameraController.new()
local hudController = HUDController.new()
local netSimulator = NetSimulator.new()
local playerController = PlayerController.new({
	Action = remotes.Action,
	StateSync = remotes.StateSync,
}, cameraController, hudController)

local playerAnimator: any = nil
local gkAnimator: any = nil
local trackedGKModel: Model? = nil
local oppAnimator: any = nil
local trackedOppModel: Model? = nil

local function bindPlayerCharacter(character: Model)
	playerController:setCharacter(character)
	playerAnimator = ProceduralAnimator.new(character)
	cameraController:resetView()
end

if localPlayer.Character then
	bindPlayerCharacter(localPlayer.Character)
end
localPlayer.CharacterAdded:Connect(bindPlayerCharacter)

remotes.ScoreUpdate.OnClientEvent:Connect(function(homeScore: number, awayScore: number, timerText: string)
	hudController:updateScore(homeScore, awayScore, timerText)
end)

remotes.Feedback.OnClientEvent:Connect(function(text: string, style: string?)
	hudController:showBanner(text, style)
end)

remotes.DribbleTouch.OnClientEvent:Connect(function()
	if playerAnimator then
		playerAnimator:triggerDribbleTap()
	end
end)

remotes.LaunchPlayer.OnClientEvent:Connect(function(impulseDir: Vector3)
	playerController:triggerLaunch(impulseDir)
end)

remotes.ResetCamera.OnClientEvent:Connect(function()
	playerController:resetLocalState()
	if playerAnimator then
		playerAnimator.FeetNeedReset = true
	end
	cameraController:resetView()
end)

RunService.RenderStepped:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.05)
	local timeNow = workspace:GetServerTimeNow()

	local ball = Workspace:FindFirstChild("Football") :: BasePart?

	local gk = Workspace:FindFirstChild("Goalkeeper") :: Model?
	if gk ~= trackedGKModel then
		trackedGKModel = gk
		gkAnimator = if gk then ProceduralAnimator.new(gk) else nil
	end

	local opp = Workspace:FindFirstChild("OpponentDummy") :: Model?
	if opp ~= trackedOppModel then
		trackedOppModel = opp
		oppAnimator = if opp then ProceduralAnimator.new(opp) else nil
	end

	playerController:update(clampedDt)
	cameraController:update(clampedDt, localPlayer.Character)
	netSimulator:update(clampedDt, ball)
	hudController:updateFrame(ball, localPlayer.Character)

	if playerAnimator then
		playerAnimator:update(clampedDt, timeNow)
	end
	if gkAnimator then
		gkAnimator:update(clampedDt, timeNow)
	end
	if oppAnimator then
		oppAnimator:update(clampedDt, timeNow)
	end
end)
