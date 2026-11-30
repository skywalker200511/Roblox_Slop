--!strict
-- Client bootstrap:
-- - Disables conflicting default Roblox Backpack & ControlModule cleanly
-- - Initializes centered mouse-look CameraController, HUDController (wired to
--   ExitToLobby), PlayerController, NetSimulator, live LobbyTVController, and
--   LobbyDoorController
-- - Drives 60 FPS procedural Motor6D/IK animations for ALL players (local + remote
--   friends), Goalkeeper, and OpponentDummy, plus dynamic goal-net cloth physics

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local CameraController = require(script.CameraController)
local HUDController = require(script.HUDController)
local LobbyDoorController = require(script.LobbyDoorController)
local LobbyTVController = require(script.LobbyTVController)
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
	LobbyAction = remotesFolder:WaitForChild("LobbyAction") :: RemoteEvent,
}

local cameraController = CameraController.new()
local hudController = HUDController.new(function()
	remotes.LobbyAction:FireServer("ExitToLobby", {})
end)
local netSimulator = NetSimulator.new()
local lobbyTVController = LobbyTVController.new()
local lobbyDoorController = LobbyDoorController.new(remotes.LobbyAction, cameraController)
local playerController = PlayerController.new({
	Action = remotes.Action,
	StateSync = remotes.StateSync,
}, cameraController, hudController)

-- Unified rig animator map covering LocalPlayer, all remote Players, Goalkeeper, and OpponentDummy
local rigAnimators: { [Model]: any } = {}

local function ensureAnimator(model: Model?): any
	if not model or not model.Parent then
		return nil
	end
	local existing = rigAnimators[model]
	if existing then
		return existing
	end
	local animator = ProceduralAnimator.new(model)
	rigAnimators[model] = animator
	return animator
end

local function unbindCharacter(character: Model?)
	if character then
		rigAnimators[character] = nil
	end
end

local function bindPlayer(player: Player)
	local function onCharacterAdded(character: Model)
		ensureAnimator(character)
		if player == localPlayer then
			playerController:setCharacter(character)
			cameraController:resetView()
		end
	end

	local function onCharacterRemoving(character: Model)
		unbindCharacter(character)
		if player == localPlayer then
			playerController:setCharacter(nil)
		end
	end

	if player.Character then
		onCharacterAdded(player.Character)
	end
	player.CharacterAdded:Connect(onCharacterAdded)
	player.CharacterRemoving:Connect(onCharacterRemoving)
end

for _, player in Players:GetPlayers() do
	bindPlayer(player)
end

Players.PlayerAdded:Connect(bindPlayer)

Players.PlayerRemoving:Connect(function(player: Player)
	unbindCharacter(player.Character)
end)

local function syncTrackedRigs()
	for model in rigAnimators do
		if not model.Parent then
			rigAnimators[model] = nil
		end
	end

	for _, player in Players:GetPlayers() do
		local char = player.Character
		if char and char.Parent then
			ensureAnimator(char)
		end
	end

	local gk = Workspace:FindFirstChild("Goalkeeper")
	if gk and gk:IsA("Model") then
		ensureAnimator(gk)
	end
	local opp = Workspace:FindFirstChild("OpponentDummy")
	if opp and opp:IsA("Model") then
		ensureAnimator(opp)
	end
end

syncTrackedRigs()
local lastRigScan = os.clock()

remotes.ScoreUpdate.OnClientEvent:Connect(function(homeScore: number, awayScore: number, timerText: string)
	hudController:updateScore(homeScore, awayScore, timerText)
end)

remotes.Feedback.OnClientEvent:Connect(function(text: string, style: string?)
	hudController:showBanner(text, style)
end)

remotes.DribbleTouch.OnClientEvent:Connect(function(dribblerUserId: number?)
	local targetChar: Model? = nil
	if typeof(dribblerUserId) == "number" then
		local targetPlayer = Players:GetPlayerByUserId(dribblerUserId)
		targetChar = if targetPlayer then targetPlayer.Character else nil
	else
		targetChar = localPlayer.Character
	end

	if targetChar then
		local anim = rigAnimators[targetChar]
		if anim then
			anim:triggerDribbleTap()
		end
	end
end)

remotes.LaunchPlayer.OnClientEvent:Connect(function(impulseDir: Vector3)
	playerController:triggerLaunch(impulseDir)
end)

remotes.ResetCamera.OnClientEvent:Connect(function()
	playerController:resetLocalState()
	local char = localPlayer.Character
	if char and rigAnimators[char] then
		rigAnimators[char].FeetNeedReset = true
	end
	cameraController:resetView()
end)

RunService.RenderStepped:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.05)
	local now = os.clock()
	local timeNow = workspace:GetServerTimeNow()

	if (now - lastRigScan) >= 0.5 then
		lastRigScan = now
		syncTrackedRigs()
	end

	local ball = Workspace:FindFirstChild("Football") :: BasePart?

	playerController:update(clampedDt)
	cameraController:update(clampedDt, localPlayer.Character)
	netSimulator:update(clampedDt, ball)
	hudController:updateFrame(ball, localPlayer.Character)
	lobbyTVController:update(clampedDt)
	lobbyDoorController:update(clampedDt)

	for model, animator in rigAnimators do
		if model.Parent then
			animator:update(clampedDt, timeNow)
		else
			rigAnimators[model] = nil
		end
	end
end)
