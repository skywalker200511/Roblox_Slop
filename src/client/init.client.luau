--!strict
-- Client bootstrap:
-- - Disables conflicting default Roblox Backpack & ControlModule cleanly
-- - Initializes CameraController, HUDController (wired to ExitToLobby),
--   LockerRoomController (Lobby Locker Room / Shop UI + 3D Orbit Preview Camera),
--   ShowpieceController (Lobby Showpiece walk-up bundle inspect & buy modal),
--   GoalCelebrationController (Post-goal scorer camera focus, G tap & Hold-G Emote Wheel),
--   CelebrationVFXController (Knee Slide turf spray + Legendary celebration VFX),
--   LobbyAtmosphereController (Brainrot floating props/ticker + pulsating rainbow lights),
--   MatchSummaryController (Halftime 5s & Fulltime stats/ratings + Go to Lobby),
--   ReplayController (cinematic 3D goal replays + 75% skip voting),
--   PlayerController, NetSimulator, LobbyTVController, and LobbyDoorController
-- - Balances indoor lighting in the lobby so rainbow pulsating lights & textures
--   pop cleanly without washing out, and restores full stadium daylight on pitch
-- - Toggles Legendary Boot Trails/Particles cleanly while sprinting (and previews
--   Legendary boot particles in the Locker Room Boots tab & on Legendary Showpieces)
-- - Drives 60 FPS procedural Motor6D/IK animations for ALL players (local + remote),
--   showpiece mannequins, and BOTH Goalkeepers (GoalkeeperNorth & GoalkeeperSouth)

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local CameraController = require(script.CameraController)
local CelebrationVFXController = require(script.CelebrationVFXController)
local GoalCelebrationController = require(script.GoalCelebrationController)
local HUDController = require(script.HUDController)
local LobbyAtmosphereController = require(script.LobbyAtmosphereController)
local LobbyDoorController = require(script.LobbyDoorController)
local LobbyTVController = require(script.LobbyTVController)
local LockerRoomController = require(script.LockerRoomController)
local MatchSummaryController = require(script.MatchSummaryController)
local NetSimulator = require(script.NetSimulator)
local PlayerController = require(script.PlayerController)
local ProceduralAnimator = require(ReplicatedStorage.Shared.ProceduralAnimator)
local ReplayController = require(script.ReplayController)
local ShowpieceController = require(script.ShowpieceController)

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
	ShopAction = remotesFolder:WaitForChild("ShopAction") :: RemoteEvent,
	PlayerDataSync = remotesFolder:WaitForChild("PlayerDataSync") :: RemoteEvent,
}

local cameraController = CameraController.new()
local hudController = HUDController.new(function()
	remotes.LobbyAction:FireServer("ExitToLobby", {})
end)
local netSimulator = NetSimulator.new()
local lobbyTVController = LobbyTVController.new()
local lobbyDoorController = LobbyDoorController.new(remotes.LobbyAction, cameraController)
local lobbyAtmosphereController = LobbyAtmosphereController.new()
local lockerRoomController = LockerRoomController.new(remotes.ShopAction, remotes.PlayerDataSync, cameraController)
local showpieceController = ShowpieceController.new(remotes.ShopAction, remotes.PlayerDataSync, cameraController)
local goalCelebrationController = GoalCelebrationController.new(cameraController, remotes.Action, remotes.PlayerDataSync)
local celebrationVFXController = CelebrationVFXController.new(cameraController)
local matchSummaryController = MatchSummaryController.new(remotes.MatchState, remotes.LobbyAction, cameraController)
local replayController = ReplayController.new(remotes.ReplayEvent, cameraController)
local playerController = PlayerController.new({
	Action = remotes.Action,
	StateSync = remotes.StateSync,
}, cameraController, hudController)

local _ = matchSummaryController

-- Balanced indoor lobby lighting so pulsating rainbow lights & posters pop cleanly,
-- switching back to full daylight stadium lighting when stepping onto the pitch.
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
		Lighting.Brightness = 0.36
		Lighting.Ambient = Color3.fromRGB(78, 82, 98)
		Lighting.OutdoorAmbient = Color3.fromRGB(64, 68, 84)
		Lighting.EnvironmentDiffuseScale = 0.14
		Lighting.EnvironmentSpecularScale = 0
		Lighting.ExposureCompensation = 0.0
	else
		Lighting.Brightness = 2.4
		Lighting.Ambient = Color3.fromRGB(118, 134, 152)
		Lighting.OutdoorAmbient = Color3.fromRGB(136, 154, 174)
		Lighting.EnvironmentDiffuseScale = 0.80
		Lighting.EnvironmentSpecularScale = 0.38
		Lighting.ExposureCompensation = 0.04
	end
end

local function applyBootVFXState(rig: Model, showTrail: boolean, showParticles: boolean)
	for _, legName in { "LeftLowerLeg", "RightLowerLeg" } do
		local leg = rig:FindFirstChild(legName)
		if leg then
			for _, desc in leg:GetDescendants() do
				if desc:GetAttribute("LegendaryBootVFX") == true then
					if desc:IsA("Trail") then
						if desc.Enabled ~= showTrail then
							desc.Enabled = showTrail
						end
					elseif desc:IsA("ParticleEmitter") then
						if desc.Enabled ~= showParticles then
							desc.Enabled = showParticles
						end
					end
				end
			end
		end
	end
end

-- Enables Legendary boot trails & turf spark particles while moving fast / sprinting,
-- plus previews particles in the Locker Room Boots tab and on Showpiece mannequins.
local function syncLegendaryBootVFX()
	for _, player in Players:GetPlayers() do
		local char = player.Character
		if not char or not char.Parent then
			continue
		end
		local speed = (char:GetAttribute("MoveSpeed") :: number?) or 0
		local isSprinting = (char:GetAttribute("IsSprinting") :: boolean?) == true
		local previewingBoots = (player == localPlayer)
			and (localPlayer:GetAttribute("LockerRoomOpen") == true)
			and (localPlayer:GetAttribute("LockerPreviewTab") == "Boots")

		local showTrail = isSprinting or speed >= 10.5
		local showParticles = showTrail or previewingBoots
		applyBootVFXState(char, showTrail, showParticles)
	end

	local lobbyFolder = Workspace:FindFirstChild("LobbyDressingRoom")
	local showpiecesFolder = if lobbyFolder then lobbyFolder:FindFirstChild("Showpieces") else nil
	if showpiecesFolder then
		for _, desc in showpiecesFolder:GetDescendants() do
			if desc:IsA("Model") and desc:GetAttribute("IsShowpieceMannequin") == true then
				applyBootVFXState(desc, false, true)
			end
		end
	end
end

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

	local lobbyFolder = Workspace:FindFirstChild("LobbyDressingRoom")
	local showpiecesFolder = if lobbyFolder then lobbyFolder:FindFirstChild("Showpieces") else nil
	if showpiecesFolder then
		for _, desc in showpiecesFolder:GetDescendants() do
			if desc:IsA("Model") and desc:GetAttribute("IsShowpieceMannequin") == true then
				ensureAnimator(desc)
			end
		end
	end
end

syncTrackedRigs()
syncEnvironmentLighting()
local lastRigScan = os.clock()
local lastVfxScan = os.clock()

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

	if (now - lastVfxScan) >= 0.08 then
		lastVfxScan = now
		syncLegendaryBootVFX()
	end

	syncEnvironmentLighting()

	local realBall = Workspace:FindFirstChild("Football") :: BasePart?
	local activeNetBall = replayController:getReplayBall() or realBall

	playerController:update(clampedDt)
	goalCelebrationController:update(clampedDt)
	replayController:update(clampedDt, timeNow)
	cameraController:update(clampedDt, localPlayer.Character)
	lockerRoomController:update(clampedDt)
	showpieceController:update(clampedDt)
	celebrationVFXController:update(clampedDt, timeNow)
	lobbyAtmosphereController:update(clampedDt)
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
