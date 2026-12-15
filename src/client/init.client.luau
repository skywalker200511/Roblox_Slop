--!strict
-- Client bootstrap:
-- - Disables conflicting default Roblox Backpack & ControlModule cleanly
-- - Initializes CameraController, HUDController, LockerRoomController,
--   ShowpieceController, GoalCelebrationController, CelebrationVFXController,
--   LobbyAtmosphereController, MatchSummaryController, ReplayController,
--   PlayerController, NetSimulator, LobbyTVController, LobbyDoorController,
--   SkillMoveAnimator, and ActiveRagdollRig
-- - Isolates every RenderStepped subsystem via `safeStep` so an error in one
--   controller can NEVER block LobbyDoorController, CameraController, or
--   Active-Ragdoll stepping animations!

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local ActiveRagdollRig = require(ReplicatedStorage.Shared.ActiveRagdollRig)
local CameraController = require(script.CameraController)
local CelebrationVFXController = require(script.CelebrationVFXController)
local Config = require(ReplicatedStorage.Shared.Config)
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
local SkillMoveAnimator = require(script.SkillMoveAnimator)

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
local skillMoveAnimator = SkillMoveAnimator.new()
local playerController = PlayerController.new({
	Action = remotes.Action,
	StateSync = remotes.StateSync,
}, cameraController, hudController)

local _ = matchSummaryController

local loggedStepErrors: { [string]: boolean } = {}
local function safeStep(label: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		local key = label .. ":" .. tostring(err)
		if not loggedStepErrors[key] then
			loggedStepErrors[key] = true
			warn(string.format("[ClientRender %s] %s", label, tostring(err)))
		end
	end
end

local CENTER_TABLE_RADIUS = 7.4
local PLAYER_BODY_CLEARANCE = 1.45
local CENTER_TABLE_SOLID_DIST = CENTER_TABLE_RADIUS + PLAYER_BODY_CLEARANCE

local function resolveLobbyCenterTableCollision()
	local char = localPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not char or not root then
		return
	end

	local inLobby = (localPlayer:GetAttribute("InLobby") == true) or (root.Position.Y >= 60)
	if not inLobby then
		return
	end
	if localPlayer:GetAttribute("LockerRoomOpen") == true or localPlayer:GetAttribute("ShowpieceModalOpen") == true then
		return
	end

	local center = Config.Lobby.Center
	local dx = root.Position.X - center.X
	local dz = root.Position.Z - center.Z
	local distSq = dx * dx + dz * dz
	if distSq >= (CENTER_TABLE_SOLID_DIST * CENTER_TABLE_SOLID_DIST) then
		return
	end

	local outX = 0
	local outZ = 1
	if distSq > 1e-6 then
		local dist = math.sqrt(distSq)
		outX = dx / dist
		outZ = dz / dist
	end

	local clampedPos = Vector3.new(
		center.X + outX * CENTER_TABLE_SOLID_DIST,
		root.Position.Y,
		center.Z + outZ * CENTER_TABLE_SOLID_DIST
	)
	root.CFrame = CFrame.new(clampedPos) * root.CFrame.Rotation

	local pc: any = playerController
	if typeof(pc.CurrentVel) == "Vector3" then
		local cv: Vector3 = pc.CurrentVel
		local radialDot = cv.X * outX + cv.Z * outZ
		if radialDot < 0 then
			local nextVel = Vector3.new(cv.X - outX * radialDot, cv.Y, cv.Z - outZ * radialDot)
			pc.CurrentVel = nextVel
			local curVelY = root.AssemblyLinearVelocity.Y
			root.AssemblyLinearVelocity = Vector3.new(nextVel.X, curVelY, nextVel.Z)
			char:SetAttribute("MoveSpeed", Vector3.new(nextVel.X, 0, nextVel.Z).Magnitude)
		end
	end
end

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
		Lighting.Brightness = 0.45
		Lighting.Ambient = Color3.fromRGB(108, 112, 120)
		Lighting.OutdoorAmbient = Color3.fromRGB(92, 96, 104)
		Lighting.EnvironmentDiffuseScale = 0.16
		Lighting.EnvironmentSpecularScale = 0
		Lighting.ExposureCompensation = -0.04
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
		if model == localPlayer.Character and model:GetAttribute("ActiveRagdollEnabled") == true then
			ActiveRagdollRig.attachToAnimator(model, existing)
		end
		return existing
	end
	local animator = ProceduralAnimator.new(model)
	if model == localPlayer.Character and model:GetAttribute("ActiveRagdollEnabled") == true then
		ActiveRagdollRig.attachToAnimator(model, animator)
	end
	rigAnimators[model] = animator
	return animator
end

local function unbindCharacter(character: Model?)
	if character then
		rigAnimators[character] = nil
		ActiveRagdollRig.unbindClientRig(character)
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
			ActiveRagdollRig.unbindClientRig(model)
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

	local practiceArena = Workspace:FindFirstChild("PracticeArena")
	if practiceArena then
		local practiceDefender = practiceArena:FindFirstChild("PracticeDefender")
		if practiceDefender and practiceDefender:IsA("Model") then
			ensureAnimator(practiceDefender)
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

remotes.LaunchPlayer.OnClientEvent:Connect(function(impulseDir: Vector3, launchKind: any)
	if typeof(impulseDir) == "Vector3" then
		local kindStr = if typeof(launchKind) == "string" then launchKind else nil
		playerController:triggerLaunch(impulseDir, kindStr)
	end
end)

remotes.ResetCamera.OnClientEvent:Connect(function(targetYaw: number?)
	playerController:resetLocalState(targetYaw)
	local char = localPlayer.Character
	if char then
		ActiveRagdollRig.snapLimbsToRoot(char)
		ActiveRagdollRig.resetVelocities(char)
		if rigAnimators[char] then
			rigAnimators[char].FeetNeedReset = true
		end
	end
	cameraController:resetView(targetYaw)
end)

RunService.RenderStepped:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.05)
	local now = os.clock()
	local timeNow = workspace:GetServerTimeNow()

	if (now - lastRigScan) >= 0.5 then
		lastRigScan = now
		safeStep("SyncRigs", syncTrackedRigs)
	end

	if (now - lastVfxScan) >= 0.08 then
		lastVfxScan = now
		safeStep("BootVFX", syncLegendaryBootVFX)
	end

	safeStep("Lighting", syncEnvironmentLighting)

	local realBall = Workspace:FindFirstChild("Football") :: BasePart?
	local activeNetBall = replayController:getReplayBall() or realBall

	safeStep("PlayerController", function()
		playerController:update(clampedDt)
		resolveLobbyCenterTableCollision()
	end)
	safeStep("GoalCelebration", function()
		goalCelebrationController:update(clampedDt)
	end)
	safeStep("Replay", function()
		replayController:update(clampedDt, timeNow)
	end)
	safeStep("Camera", function()
		cameraController:update(clampedDt, localPlayer.Character)
	end)
	safeStep("LockerRoom", function()
		lockerRoomController:update(clampedDt)
	end)
	safeStep("Showpiece", function()
		showpieceController:update(clampedDt)
	end)
	safeStep("CelebrationVFX", function()
		celebrationVFXController:update(clampedDt, timeNow)
	end)
	safeStep("LobbyAtmosphere", function()
		lobbyAtmosphereController:update(clampedDt)
	end)
	safeStep("NetSimulator", function()
		netSimulator:update(clampedDt, activeNetBall)
	end)
	safeStep("HUD", function()
		hudController:updateFrame(realBall, localPlayer.Character)
	end)
	safeStep("LobbyTV", function()
		lobbyTVController:update(clampedDt)
	end)
	safeStep("LobbyDoor", function()
		lobbyDoorController:update(clampedDt)
	end)

	safeStep("RigAnimators", function()
		local localChar = localPlayer.Character
		for model, animator in rigAnimators do
			if model.Parent then
				local isActiveRagdoll = (model:GetAttribute("ActiveRagdollEnabled") == true)
				if isActiveRagdoll then
					if model == localChar then
						ActiveRagdollRig.attachToAnimator(model, animator)
						if skillMoveAnimator:isActive(model, timeNow) then
							skillMoveAnimator:apply(model, animator, clampedDt, timeNow)
						else
							animator:update(clampedDt, timeNow)
						end
						ActiveRagdollRig.driveMuscles(model, animator, clampedDt, timeNow)
					end
				else
					if skillMoveAnimator:isActive(model, timeNow) then
						skillMoveAnimator:apply(model, animator, clampedDt, timeNow)
					else
						animator:update(clampedDt, timeNow)
					end
				end
			else
				rigAnimators[model] = nil
				ActiveRagdollRig.unbindClientRig(model)
			end
		end
	end)
end)
