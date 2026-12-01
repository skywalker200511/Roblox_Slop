--!strict
-- Client bootstrap:
-- - Disables conflicting default Roblox Backpack & ControlModule cleanly
-- - Initializes CameraController, HUDController (wired to ExitToLobby),
--   MatchSummaryController (Halftime 5s & Fulltime stats/ratings + Go to Lobby),
--   ReplayController (cinematic 3D goal replays + 75% skip voting),
--   PlayerController, NetSimulator, LobbyTVController, and LobbyDoorController
-- - Switches Lighting cleanly between matte indoor dressing room lighting (zero
--   specular/outdoor sky glow on the player) and daylight stadium lighting on pitch
-- - Drives 60 FPS procedural Motor6D/IK animations for ALL players (local + remote)
--   and BOTH Goalkeepers (GoalkeeperNorth & GoalkeeperSouth)

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local CameraController = require(script.CameraController)
local HUDController = require(script.HUDController)
local LobbyDoorController = require(script.LobbyDoorController)
local LobbyTVController = require(script.LobbyTVController)
local MatchSummaryController = require(script.MatchSummaryController)
local NetSimulator = require(script.NetSimulator)
local PlayerController = require(script.PlayerController)
local ProceduralAnimator = require(ReplicatedStorage.Shared.ProceduralAnimator)
local ReplayController = require(script.ReplayController)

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
	MatchState = remotesFolder:WaitForChild("MatchState") :: RemoteEvent,
	ReplayEvent = remotesFolder:WaitForChild("ReplayEvent") :: RemoteEvent,
}

local cameraController = CameraController.new()
local hudController = HUDController.new(function()
	remotes.LobbyAction:FireServer("ExitToLobby", {})
end)
local netSimulator = NetSimulator.new()
local lobbyTVController = LobbyTVController.new()
local lobbyDoorController = LobbyDoorController.new(remotes.LobbyAction, cameraController)
local matchSummaryController = MatchSummaryController.new(remotes.MatchState, remotes.LobbyAction, cameraController)
local replayController = ReplayController.new(remotes.ReplayEvent, cameraController)
local playerController = PlayerController.new({
	Action = remotes.Action,
	StateSync = remotes.StateSync,
}, cameraController, hudController)

local _ = matchSummaryController

-- Keep character & surfaces completely matte inside the enclosed dressing room,
-- and restore full daylight stadium lighting when out on the pitch.
local lastLightingLobbyMode: boolean? = nil
local function syncEnvironmentLighting()
	local char = localPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	local inLobby = (localPlayer:GetAttribute("InLobby") == true)
		or (root ~= nil and root.Position.Y >= 60)

	if inLobby == lastLightingLobbyMode then
		return
	end
	lastLightingLobbyMode = inLobby

	if inLobby then
		Lighting.Brightness = 0.85
		Lighting.Ambient = Color3.fromRGB(78, 82, 90)
		Lighting.OutdoorAmbient = Color3.fromRGB(64, 68, 76)
		Lighting.EnvironmentDiffuseScale = 0.15
		Lighting.EnvironmentSpecularScale = 0
		Lighting.ExposureCompensation = -0.10
	else
		Lighting.Brightness = 2.4
		Lighting.Ambient = Color3.fromRGB(118, 134, 152)
		Lighting.OutdoorAmbient = Color3.fromRGB(136, 154, 174)
		Lighting.EnvironmentDiffuseScale = 0.80
		Lighting.EnvironmentSpecularScale = 0.38
		Lighting.ExposureCompensation = 0.04
	end
end

-- Unified rig animator map covering LocalPlayer, all remote Players, and both Goalkeepers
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

	for _, npcName in { "GoalkeeperNorth", "GoalkeeperSouth", "Goalkeeper", "OpponentDummy" } do
		local npc = Workspace:FindFirstChild(npcName)
		if npc and npc:IsA("Model") then
			ensureAnimator(npc)
		end
	end
end

syncTrackedRigs()
syncEnvironmentLighting()
local lastRigScan = os.clock()

remotes.ScoreUpdate.OnClientEvent:Connect(function(
	redScore: number,
	blueScore: number,
	timerStr: string,
	halfLabel: string?,
	clockOnly: string?
)
	hudController:updateScore(redScore, blueScore, timerStr, halfLabel, clockOnly)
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

remotes.ResetCamera.OnClientEvent:Connect(function(targetYaw: number?)
	playerController:resetLocalState(targetYaw)
	local char = localPlayer.Character
	if char and rigAnimators[char] then
		rigAnimators[char].FeetNeedReset = true
	end
	cameraController:resetView(targetYaw)
end)

RunService.RenderStepped:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.05)
	local now = os.clock()
	local timeNow = workspace:GetServerTimeNow()

	if (now - lastRigScan) >= 0.5 then
		lastRigScan = now
		syncTrackedRigs()
	end

	syncEnvironmentLighting()

	local realBall = Workspace:FindFirstChild("Football") :: BasePart?
	local activeNetBall = replayController:getReplayBall() or realBall

	playerController:update(clampedDt)
	replayController:update(clampedDt, timeNow)
	cameraController:update(clampedDt, localPlayer.Character)
	netSimulator:update(clampedDt, activeNetBall)
	hudController:updateFrame(realBall, localPlayer.Character)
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
