--!strict
-- Client bootstrap:
-- - Disables default Roblox controls/animate scripts so our custom physics &
--   ProceduralAnimator drive every character (local player, remote friends, and both GKs)
-- - Connects CameraController (with Shift/Alt mouse-lock + right-click drag orbit +
--   post-goal scorer celebration focus), PlayerController, HUDController,
--   LobbyDoorController (walk-on ENTER side picker), LockerRoomController (right-side
--   Locker Room [L] + left-side Item Shop [B] with floating logos),
--   ShowpieceController (rear-lobby bundle showpiece pedestals),
--   MatchSummaryController (Halftime/Fulltime stats + ratings + coins),
--   GoalCelebrationController (G tap trigger + G hold radial emote wheel),
--   ReplayController (cinematic 3-phase speed goal replays + yardage + 75% skip),
--   and LobbyAtmosphereController (hovering 3D showpiece mannequins).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ProceduralAnimator = require(ReplicatedStorage.Shared.ProceduralAnimator)
local CameraController = require(script.CameraController)
local GoalCelebrationController = require(script.GoalCelebrationController)
local HUDController = require(script.HUDController)
local LobbyAtmosphereController = require(script.LobbyAtmosphereController)
local LobbyDoorController = require(script.LobbyDoorController)
local LockerRoomController = require(script.LockerRoomController)
local MatchSummaryController = require(script.MatchSummaryController)
local NetSimulator = require(script.NetSimulator)
local PlayerController = require(script.PlayerController)
local ReplayController = require(script.ReplayController)
local ShowpieceController = require(script.ShowpieceController)

local localPlayer = Players.LocalPlayer

task.spawn(function()
	local playerScripts = localPlayer:WaitForChild("PlayerScripts")
	local playerModule = playerScripts:FindFirstChild("PlayerModule")
	if playerModule and playerModule:IsA("ModuleScript") then
		pcall(function()
			local pm = require(playerModule) :: any
			if pm and pm.GetControls then
				pm:GetControls():Disable()
			end
		end)
	end
end)

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local ActionRemote = remotesFolder:WaitForChild("PlayerAction") :: RemoteEvent
local StateSyncRemote = remotesFolder:WaitForChild("PlayerStateSync") :: RemoteEvent
local FeedbackRemote = remotesFolder:WaitForChild("FeedbackEvent") :: RemoteEvent
local ScoreUpdateRemote = remotesFolder:WaitForChild("ScoreUpdate") :: RemoteEvent
local DribbleTouchRemote = remotesFolder:WaitForChild("DribbleTouch") :: RemoteEvent
local LaunchPlayerRemote = remotesFolder:WaitForChild("LaunchPlayer") :: RemoteEvent
local ResetCameraRemote = remotesFolder:WaitForChild("ResetCamera") :: RemoteEvent
local LobbyActionRemote = remotesFolder:WaitForChild("LobbyAction") :: RemoteEvent
local MatchStateRemote = remotesFolder:WaitForChild("MatchState") :: RemoteEvent
local ReplayRemote = remotesFolder:WaitForChild("ReplayEvent") :: RemoteEvent
local ShopActionRemote = remotesFolder:WaitForChild("ShopAction") :: RemoteEvent
local PlayerDataSyncRemote = remotesFolder:WaitForChild("PlayerDataSync") :: RemoteEvent

local cameraController = CameraController.new()
local hudController = HUDController.new(function()
	LobbyActionRemote:FireServer("ExitToLobby")
end)
local lobbyDoorController = LobbyDoorController.new(LobbyActionRemote, cameraController)
local lockerRoomController = LockerRoomController.new(ShopActionRemote, PlayerDataSyncRemote, cameraController)
local showpieceController = ShowpieceController.new(ShopActionRemote, PlayerDataSyncRemote, cameraController)
local goalCelebrationController = GoalCelebrationController.new(ActionRemote, PlayerDataSyncRemote, cameraController)
local lobbyAtmosphereController = LobbyAtmosphereController.new()
local matchSummaryController = MatchSummaryController.new(MatchStateRemote, LobbyActionRemote, cameraController)
local replayController = ReplayController.new(ReplayRemote, cameraController)
local netSimulator = NetSimulator.new()
local playerController = PlayerController.new({
	Action = ActionRemote,
	StateSync = StateSyncRemote,
}, cameraController, hudController)

local animators: { [Model]: any } = {}
local playerAnimators: { [number]: any } = {}

local function registerRig(model: Model?, ownerUserId: number?)
	if not model or not model.Parent then
		return
	end
	if not model:FindFirstChild("HumanoidRootPart") then
		return
	end
	if not animators[model] then
		animators[model] = ProceduralAnimator.new(model)
	end
	if ownerUserId then
		playerAnimators[ownerUserId] = animators[model]
	end
end

local function unregisterRig(model: Model?)
	if not model then
		return
	end
	local anim = animators[model]
	if anim then
		animators[model] = nil
		for uid, mapped in playerAnimators do
			if mapped == anim then
				playerAnimators[uid] = nil
			end
		end
	end
end

local function bindPlayerCharacter(player: Player, char: Model)
	if player == localPlayer then
		cameraController:setCharacter(char)
		playerController:setCharacter(char)
	end
	registerRig(char, player.UserId)

	char.AncestryChanged:Connect(function(_, parent)
		if not parent then
			unregisterRig(char)
		end
	end)
end

local function watchPlayer(player: Player)
	if player.Character then
		bindPlayerCharacter(player, player.Character)
	end
	player.CharacterAdded:Connect(function(char: Model)
		bindPlayerCharacter(player, char)
	end)
end

for _, player in Players:GetPlayers() do
	watchPlayer(player)
end
Players.PlayerAdded:Connect(watchPlayer)

local function scanNPCs()
	for _, npcName in { "GoalkeeperNorth", "GoalkeeperSouth", "Goalkeeper" } do
		local npc = Workspace:FindFirstChild(npcName)
		if npc and npc:IsA("Model") then
			registerRig(npc, nil)
		end
	end
end

scanNPCs()
Workspace.ChildAdded:Connect(function(child: Instance)
	if child:IsA("Model") and (child.Name == "GoalkeeperNorth" or child.Name == "GoalkeeperSouth" or child.Name == "Goalkeeper") then
		task.defer(scanNPCs)
	end
end)

FeedbackRemote.OnClientEvent:Connect(function(text: string, style: string?)
	hudController:showBanner(text, style)
end)

ScoreUpdateRemote.OnClientEvent:Connect(function(
	redScore: number,
	blueScore: number,
	timerStr: string,
	halfLabel: string?,
	clockOnly: string?
)
	hudController:updateScore(redScore, blueScore, timerStr, halfLabel, clockOnly)
end)

DribbleTouchRemote.OnClientEvent:Connect(function(userId: number)
	local anim = playerAnimators[userId]
	if anim then
		anim:triggerDribbleTap()
	end
end)

LaunchPlayerRemote.OnClientEvent:Connect(function(impulseDir: Vector3, launchKind: any)
	if typeof(impulseDir) == "Vector3" then
		local kindStr = if typeof(launchKind) == "string" then launchKind else nil
		playerController:triggerLaunch(impulseDir, kindStr)
	end
end)

ResetCameraRemote.OnClientEvent:Connect(function(targetYaw: number?)
	cameraController:resetToDefault(targetYaw)
	playerController:resetLocalState(targetYaw)
end)

local lastNPCScan = 0

RunService:BindToRenderStep("ArcadeFootballCore", Enum.RenderPriority.Character.Value + 1, function(dt: number)
	local clampedDt = math.min(dt, 0.05)
	local now = os.clock()
	local nowServer = workspace:GetServerTimeNow()

	if (now - lastNPCScan) >= 1.5 then
		lastNPCScan = now
		scanNPCs()
	end

	playerController:update(clampedDt)
	lobbyDoorController:update(clampedDt)
	lockerRoomController:update(clampedDt)
	showpieceController:update(clampedDt)
	goalCelebrationController:update(clampedDt)
	lobbyAtmosphereController:update(clampedDt)
	replayController:update(clampedDt)

	for model, animator in animators do
		if model.Parent then
			animator:update(clampedDt, nowServer)
		else
			unregisterRig(model)
		end
	end

	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	netSimulator:update(clampedDt, ball)
	cameraController:update(clampedDt)
	hudController:updateFrame(ball, localPlayer.Character)
end)
