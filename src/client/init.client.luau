--!strict
-- Client bootstrapper for the Roblox_Slop Arcade Football sandbox.
-- Wires camera, HUD, player movement/actions, procedural rig animation,
-- goal net physics, and server remote events cleanly.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Config = require(SharedFolder:WaitForChild("Config"))
local ProceduralAnimator = require(SharedFolder:WaitForChild("ProceduralAnimator"))

local CameraController = require(script:WaitForChild("CameraController"))
local HUDController = require(script:WaitForChild("HUDController"))
local NetSimulator = require(script:WaitForChild("NetSimulator"))
local PlayerController = require(script:WaitForChild("PlayerController"))

local remotesFolder = ReplicatedStorage:WaitForChild("FootballRemotes")
local actionRemote = remotesFolder:WaitForChild("Action") :: RemoteEvent
local stateSyncRemote = remotesFolder:WaitForChild("StateSync") :: RemoteEvent
local feedbackRemote = remotesFolder:WaitForChild("Feedback") :: RemoteEvent
local matchStateRemote = remotesFolder:WaitForChild("MatchState") :: RemoteEvent
local playerLaunchRemote = remotesFolder:WaitForChild("PlayerLaunch") :: RemoteEvent

local cameraController = CameraController.new()
local hudController = HUDController.new(function(actionName: string)
	if actionName == "ResetPlay" then
		actionRemote:FireServer("ResetPlay", {})
	elseif actionName == "GKDiveLeft" then
		actionRemote:FireServer("GKDiveLeft", {})
	elseif actionName == "GKDiveRight" then
		actionRemote:FireServer("GKDiveRight", {})
	elseif actionName == "GKLongBall" then
		actionRemote:FireServer("GKLongBall", {})
	end
end)

local playerController = PlayerController.new({
	Action = actionRemote,
	StateSync = stateSyncRemote,
}, cameraController, hudController)

local netSimulator = NetSimulator.new()

local animators: { [Model]: any } = {}
local localAnimator: any = nil

local function trackCharacter(model: Model)
	if not animators[model] then
		animators[model] = ProceduralAnimator.new(model)
	end
	return animators[model]
end

local localPlayer = Players.LocalPlayer

local function attachLocalCharacter(char: Model?)
	if not char then
		localAnimator = nil
		playerController:setCharacter(nil)
		return
	end
	localAnimator = trackCharacter(char)
	playerController:setCharacter(char)
	cameraController:resetView()
end

if localPlayer.Character then
	attachLocalCharacter(localPlayer.Character)
end

localPlayer.CharacterAdded:Connect(function(char: Model)
	attachLocalCharacter(char)
end)

localPlayer.CharacterRemoving:Connect(function(char: Model)
	animators[char] = nil
	if localAnimator and localAnimator.Character == char then
		localAnimator = nil
	end
	playerController:setCharacter(nil)
end)

task.spawn(function()
	while true do
		task.wait(1.0)
		local currentChar = localPlayer.Character
		if currentChar and currentChar.Parent and currentChar ~= playerController.Character then
			attachLocalCharacter(currentChar)
		end
	end
end)

local function scanNpcRigs()
	for model, _ in animators do
		if not model.Parent or model == localPlayer.Character then
			animators[model] = nil
		end
	end
	local gk = Workspace:FindFirstChild("Goalkeeper")
	if gk and gk:IsA("Model") then
		trackCharacter(gk)
	end
	local opp = Workspace:FindFirstChild("OpponentDummy")
	if opp and opp:IsA("Model") then
		trackCharacter(opp)
	end
end

scanNpcRigs()
local lastNpcScan = os.clock()

feedbackRemote.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	if payload.dribbleTap == true then
		if localAnimator and localAnimator.triggerDribbleTap then
			localAnimator:triggerDribbleTap()
		end
		return
	end
	if typeof(payload.text) == "string" then
		hudController:showBanner(payload.text, if typeof(payload.style) == "string" then payload.style else "Info")
	end
end)

matchStateRemote.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	hudController:updateMatchState(payload)
	if payload.event == "Reset" or payload.event == "Goal" then
		playerController:resetLocalState()
		if localAnimator then
			localAnimator.FeetNeedReset = true
		end
	end
end)

playerLaunchRemote.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) == "table" and typeof(payload.dir) == "Vector3" then
		playerController:triggerLaunch(payload.dir)
		hudController:showBanner("LAUNCHED BY SHOT!", "Miss")
	end
end)

-- Drive movement, camera, and ball indicators on RenderStepped; move HumanoidRootPart
-- cleanly on client (since the local player owns HumanoidRootPart physics) so WASD
-- always moves reliably even if Humanoid state or HipHeight is finicky.
RunService.RenderStepped:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.05)
	local now = os.clock()
	local timeNow = workspace:GetServerTimeNow()

	if (now - lastNpcScan) >= 1.5 then
		lastNpcScan = now
		scanNpcRigs()
	end

	playerController:update(clampedDt)
	cameraController:update(clampedDt, localPlayer.Character)

	for model, animator in animators do
		if model.Parent then
			animator:update(clampedDt, timeNow)
		end
	end

	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	netSimulator:update(clampedDt, ball)
end)

local _ = Config
