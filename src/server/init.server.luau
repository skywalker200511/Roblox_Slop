--!strict
-- Server entry point:
-- 1. Clears legacy scene objects & builds the football stadium + circular domed
--    dressing room lobby (shell, numbered lockers/props, center info table,
--    huge live TV, and illuminated ENTER doorway)
-- 2. Sets up shared RemoteEvents under ReplicatedStorage.Remotes (including LobbyAction)
-- 3. Spawns connected footballers starting in the dressing room lobby ("Lobby")
--    with Red/Blue kit support, pitch teleport on SelectTeam, and safe ExitToLobby
--    possession release + lobby return

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BallController = require(script.BallController)
local CharacterBuilder = require(script.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)
local GoalManager = require(script.GoalManager)
local GoalkeeperController = require(script.GoalkeeperController)
local LobbyBuilder = require(script.LobbyBuilder)
local OpponentController = require(script.OpponentController)
local PitchBuilder = require(script.PitchBuilder)

Players.CharacterAutoLoads = false

local existingRemotes = ReplicatedStorage:FindFirstChild("Remotes")
if existingRemotes then
	existingRemotes:Destroy()
end

local remotesFolder = Instance.new("Folder")
remotesFolder.Name = "Remotes"
remotesFolder.Parent = ReplicatedStorage

local function makeRemote(name: string): RemoteEvent
	local re = Instance.new("RemoteEvent")
	re.Name = name
	re.Parent = remotesFolder
	return re
end

local ActionRemote = makeRemote("PlayerAction")
local StateSyncRemote = makeRemote("PlayerStateSync")
local FeedbackRemote = makeRemote("FeedbackEvent")
local ScoreUpdateRemote = makeRemote("ScoreUpdate")
local DribbleTouchRemote = makeRemote("DribbleTouch")
local LaunchPlayerRemote = makeRemote("LaunchPlayer")
local ResetCameraRemote = makeRemote("ResetCamera")
local LobbyActionRemote = makeRemote("LobbyAction")

local pitchRefs = PitchBuilder.build()
local lobbyRefs = LobbyBuilder.build()

type PlayerStats = {
	Team: string, -- "Red" | "Blue" | "Lobby"
	Goals: number,
	Touches: number,
}

local playerStats: { [Player]: PlayerStats } = {}

local JERSEY_PART_NAMES: { [string]: boolean } = {
	JerseyChestUpper = true,
	JerseyShoulderL = true,
	JerseyShoulderR = true,
	JerseyTorsoMid = true,
	JerseyWaistHem = true,
	SleeveL = true,
	SleeveR = true,
}

local function applyTeamKitToRig(rig: Model?, teamSide: string)
	if not rig or not rig.Parent then
		return
	end
	local jerseyColor = if teamSide == "Red"
		then Color3.fromRGB(208, 44, 52)
		elseif teamSide == "Blue" then Color3.fromRGB(30, 96, 214)
		else Color3.fromRGB(68, 76, 92)

	for _, desc in rig:GetDescendants() do
		if desc:IsA("BasePart") and JERSEY_PART_NAMES[desc.Name] then
			desc.Color = jerseyColor
		end
	end
	rig:SetAttribute("TeamSide", teamSide)
end

local function isPlayerInLobby(player: Player): boolean
	local stats = playerStats[player]
	if stats and stats.Team == "Lobby" then
		return true
	end
	local char = player.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	return (root ~= nil) and (root.Position.Y >= 60)
end

local function getLobbySpawnCF(playerIndex: number): CFrame
	local base = Config.Lobby.SpawnPos
	local slotOffset = if playerIndex <= 1 then 0 else ((playerIndex % 2 == 0 and 1 or -1) * math.floor(playerIndex / 2) * 4.5)
	local pos = Vector3.new(base.X + slotOffset, base.Y, base.Z)
	return CFrame.lookAt(pos, Vector3.new(Config.Lobby.Center.X, base.Y, Config.Lobby.Center.Z - 14))
end

local function getPitchSpawnCF(player: Player, teamSide: string): CFrame
	local base = Config.Ball.PlayerKickoffPos
	local sideCount = 0
	for _, p in Players:GetPlayers() do
		local st = playerStats[p]
		if st and st.Team == teamSide then
			sideCount += 1
			if p == player then
				break
			end
		end
	end
	local slotIdx = math.max(1, sideCount)
	local teamX = if teamSide == "Red" then -7 else 7
	local slotOffset = if slotIdx <= 1 then 0 else ((slotIdx % 2 == 0 and 1 or -1) * math.floor(slotIdx / 2) * 5.5)
	local pos = Vector3.new(base.X + teamX + slotOffset, base.Y, base.Z)
	return CFrame.lookAt(pos, Config.Ball.SpawnPos)
end

local function ensurePlayerStats(player: Player): PlayerStats
	local stats = playerStats[player]
	if not stats then
		stats = {
			Team = "Lobby",
			Goals = 0,
			Touches = 0,
		}
		playerStats[player] = stats
		player:SetAttribute("TeamSide", stats.Team)
		player:SetAttribute("InLobby", true)
		player:SetAttribute("Goals", stats.Goals)
		player:SetAttribute("Touches", stats.Touches)
	end
	return stats
end

local function recordPlayerTouch(player: Player)
	local stats = ensurePlayerStats(player)
	stats.Touches += 1
	player:SetAttribute("Touches", stats.Touches)
end

local function noOpFeedback(_text: string, _style: string?) end

local function sendGoalFeedback(text: string)
	FeedbackRemote:FireAllClients(text, "Goal")
end

local function triggerPlayerLaunch(player: Player, impulseDir: Vector3)
	LaunchPlayerRemote:FireClient(player, impulseDir)
end

local ballController = BallController.new(noOpFeedback, triggerPlayerLaunch, recordPlayerTouch)
local gkController = GoalkeeperController.new(ballController, noOpFeedback)
local opponentController = OpponentController.new(noOpFeedback)

local activeSlides: { [Player]: { endTime: number, dir: Vector3, hitBall: boolean, hitOpponent: boolean } } = {}

local function pivotRigTo(rig: Model, targetCF: CFrame, teamSide: string)
	rig:PivotTo(targetCF)
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	rig:SetAttribute("AnimState", "Idle")
	rig:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
	rig:SetAttribute("MoveSpeed", 0)
	rig:SetAttribute("IsSprinting", false)
	rig:SetAttribute("ChargeAlpha", 0)
	rig:SetAttribute("TeamSide", teamSide)
end

local function resetPlay()
	ballController:reset(Config.Ball.SpawnPos)
	gkController:reset()
	opponentController:reset()

	local pitchIdx = 0
	local lobbyIdx = 0
	for _, player in Players:GetPlayers() do
		local stats = ensurePlayerStats(player)
		local char = player.Character
		if stats.Team == "Red" or stats.Team == "Blue" then
			pitchIdx += 1
			if char then
				pivotRigTo(char, getPitchSpawnCF(player, stats.Team), stats.Team)
			end
		else
			lobbyIdx += 1
			if char then
				pivotRigTo(char, getLobbySpawnCF(lobbyIdx), "Lobby")
			end
		end
		ResetCameraRemote:FireClient(player)
	end
	local _ = pitchIdx
end

local goalManager: any = nil

local function refreshLobbyDisplays()
	local entries = {}
	local redOnPitch: { string } = {}
	local blueOnPitch: { string } = {}
	local lobbyCount = 0

	for _, player in Players:GetPlayers() do
		local stats = ensurePlayerStats(player)
		local displayName = if player.DisplayName ~= "" then player.DisplayName else player.Name
		table.insert(entries, {
			Name = displayName,
			Team = stats.Team,
			Goals = stats.Goals,
			Touches = stats.Touches,
		})

		local inLobby = (stats.Team == "Lobby") or isPlayerInLobby(player)
		player:SetAttribute("InLobby", inLobby)

		if not inLobby then
			if stats.Team == "Red" then
				table.insert(redOnPitch, displayName)
			elseif stats.Team == "Blue" then
				table.insert(blueOnPitch, displayName)
			end
		else
			lobbyCount += 1
		end
	end

	local homeScore = if goalManager then goalManager.HomeScore else 0
	local awayScore = if goalManager then goalManager.AwayScore else 0
	local timerText = if goalManager then goalManager:formatTimer() else "00:00"

	if lobbyRefs.CenterTable then
		lobbyRefs.CenterTable:update(entries, homeScore, awayScore, timerText)
	end
	if lobbyRefs.MatchTV then
		lobbyRefs.MatchTV:update(homeScore, awayScore, timerText, redOnPitch, blueOnPitch, lobbyCount)
	end
end

goalManager = GoalManager.new(
	pitchRefs,
	ballController,
	gkController,
	function(scoringSide: string, homeScore: number, awayScore: number)
		if scoringSide == "Home" and ballController.LastTouchPlayer then
			local scorer = ballController.LastTouchPlayer
			if scorer.Parent then
				local stats = ensurePlayerStats(scorer)
				stats.Goals += 1
				scorer:SetAttribute("Goals", stats.Goals)
			end
		end

		local goalBannerText = if scoringSide == "Home" then "GOAL!" else "OWN GOAL!"
		ScoreUpdateRemote:FireAllClients(homeScore, awayScore, goalManager:formatTimer())
		sendGoalFeedback(goalBannerText)
		if lobbyRefs.MatchTV then
			lobbyRefs.MatchTV:triggerGoalBanner(goalBannerText)
		end
		refreshLobbyDisplays()

		for _, player in Players:GetPlayers() do
			if not isPlayerInLobby(player) then
				local char = player.Character
				if char then
					char:SetAttribute("AnimState", "Celebrate")
					char:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
				end
			end
		end
	end,
	noOpFeedback,
	resetPlay
)

local function spawnFootballer(player: Player, slotIndex: number?)
	if player.Character then
		player.Character:Destroy()
	end

	local stats = ensurePlayerStats(player)
	local idx = slotIndex or #Players:GetPlayers()
	local spawnCF = if stats.Team == "Red" or stats.Team == "Blue"
		then getPitchSpawnCF(player, stats.Team)
		else getLobbySpawnCF(idx)

	local rig = CharacterBuilder.createRig(player.Name, false, spawnCF, "Player")
	applyTeamKitToRig(rig, stats.Team)
	rig.Parent = workspace
	player.Character = rig

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		pcall(function()
			root:SetNetworkOwner(player)
		end)
		local noBallHit = Instance.new("NoCollisionConstraint")
		noBallHit.Name = "NoBallRootCollision"
		noBallHit.Part0 = root
		noBallHit.Part1 = ballController.Ball
		noBallHit.Parent = root
	end

	player:SetAttribute("InLobby", stats.Team == "Lobby")
	ScoreUpdateRemote:FireClient(player, goalManager.HomeScore, goalManager.AwayScore, goalManager:formatTimer())
	ResetCameraRemote:FireClient(player)
	refreshLobbyDisplays()
end

local function enterMatchOnTeam(player: Player, teamSide: string)
	local stats = ensurePlayerStats(player)
	stats.Team = teamSide
	player:SetAttribute("TeamSide", teamSide)
	player:SetAttribute("InLobby", false)
	activeSlides[player] = nil

	local char = player.Character
	if not char or not char.Parent then
		spawnFootballer(player, #Players:GetPlayers())
		return
	end

	applyTeamKitToRig(char, teamSide)
	pivotRigTo(char, getPitchSpawnCF(player, teamSide), teamSide)
	ResetCameraRemote:FireClient(player)
	refreshLobbyDisplays()
end

local function exitMatchToLobby(player: Player)
	if ballController.Owner == player then
		ballController:releasePossession(0.25)
	end
	activeSlides[player] = nil

	local stats = ensurePlayerStats(player)
	stats.Team = "Lobby"
	player:SetAttribute("TeamSide", "Lobby")
	player:SetAttribute("InLobby", true)

	local char = player.Character
	if not char or not char.Parent then
		spawnFootballer(player, #Players:GetPlayers())
		return
	end

	applyTeamKitToRig(char, "Lobby")
	pivotRigTo(char, getLobbySpawnCF(#Players:GetPlayers()), "Lobby")
	ResetCameraRemote:FireClient(player)
	refreshLobbyDisplays()
end

LobbyActionRemote.OnServerEvent:Connect(function(player: Player, actionName: any, payload: any)
	if typeof(actionName) ~= "string" then
		return
	end

	if actionName == "SelectTeam" then
		if payload == "Red" or payload == "Blue" then
			enterMatchOnTeam(player, payload)
		end
	elseif actionName == "ExitToLobby" then
		exitMatchToLobby(player)
	end
end)

Players.PlayerAdded:Connect(function(player: Player)
	spawnFootballer(player, #Players:GetPlayers())
end)

Players.PlayerRemoving:Connect(function(player: Player)
	if ballController.Owner == player then
		ballController:releasePossession(0.1)
	end
	if ballController.LastTouchPlayer == player then
		ballController.LastTouchPlayer = nil
	end
	activeSlides[player] = nil
	playerStats[player] = nil
	task.defer(refreshLobbyDisplays)
end)

for idx, player in Players:GetPlayers() do
	task.spawn(spawnFootballer, player, idx)
end
refreshLobbyDisplays()

StateSyncRemote.OnServerEvent:Connect(function(player: Player, stateData: any)
	if typeof(stateData) ~= "table" then
		return
	end
	local char = player.Character
	if not char then
		return
	end
	if char:GetAttribute("AnimState") == "Celebrate" and stateData.animState == "Idle" then
		return
	end

	if typeof(stateData.animState) == "string" then
		char:SetAttribute("AnimState", stateData.animState)
	end
	if typeof(stateData.animStartTime) == "number" then
		char:SetAttribute("AnimStartTime", stateData.animStartTime)
	end
	if typeof(stateData.animDir) == "number" then
		char:SetAttribute("AnimDir", stateData.animDir)
	end
	if typeof(stateData.isSprinting) == "boolean" then
		char:SetAttribute("IsSprinting", stateData.isSprinting)
	end
	if typeof(stateData.moveSpeed) == "number" then
		char:SetAttribute("MoveSpeed", stateData.moveSpeed)
	end
	if typeof(stateData.chargeAlpha) == "number" then
		char:SetAttribute("ChargeAlpha", stateData.chargeAlpha)
	end
	if typeof(stateData.curveBias) == "number" then
		char:SetAttribute("CurveBias", stateData.curveBias)
	end
end)

ActionRemote.OnServerEvent:Connect(function(player: Player, actionName: any, payload: any)
	if typeof(actionName) ~= "string" then
		return
	end
	local data = if typeof(payload) == "table" then payload else {}

	if actionName == "GKDiveLeft" then
		gkController:triggerDive("Left")
		return
	elseif actionName == "GKDiveRight" then
		gkController:triggerDive("Right")
		return
	elseif actionName == "GKLongBall" then
		gkController:triggerLongBall()
		return
	elseif actionName == "ResetPlay" then
		if isPlayerInLobby(player) then
			return
		end
		goalManager.GoalLock = false
		resetPlay()
		return
	end

	if isPlayerInLobby(player) then
		return
	end

	local char = player.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not root then
		return
	end

	local aimDir = if typeof(data.aimDir) == "Vector3" and data.aimDir.Magnitude > 0.001
		then data.aimDir.Unit
		else root.CFrame.LookVector
	local charge = if typeof(data.charge) == "number" then math.clamp(data.charge, 0, 1) else 0.5

	if actionName == "Shoot" then
		local aerialKind = ballController:evaluateAerialKick(player, root)
		if aerialKind then
			ballController:performAerialKick(root, aimDir, charge, aerialKind, player)
			return
		end

		local curveSign = if typeof(data.curveSign) == "number" then math.clamp(math.round(data.curveSign), -1, 1) else 0
		local isPowerShot = data.isPowerShot == true
		local launchOrigin = if typeof(data.launchOrigin) == "Vector3" then data.launchOrigin else nil
		local carryVel = if typeof(data.vel) == "Vector3" then data.vel else nil
		local pressTime = if typeof(data.pressTime) == "number" then data.pressTime else nil
		ballController:performShot(player, root, aimDir, charge, curveSign, isPowerShot, launchOrigin, carryVel, pressTime)
	elseif actionName == "FlickUp" then
		local carryVel = if typeof(data.vel) == "Vector3" then data.vel else nil
		local launchOrigin = if typeof(data.launchOrigin) == "Vector3" then data.launchOrigin else nil
		local pressTime = if typeof(data.pressTime) == "number" then data.pressTime else nil
		ballController:performFlickUp(player, root, aimDir, carryVel, launchOrigin, pressTime)
	elseif actionName == "DribbleMove" then
		if ballController.Owner == player then
			local sideSign = if typeof(data.sideSign) == "number" then math.clamp(data.sideSign, -1, 1) else 1
			ballController:performDribbleMoveTouch(player, root, aimDir, sideSign)
		end
	elseif actionName == "StandingTackle" then
		if ballController.Owner == player then
			return
		end
		local hitOpp = opponentController:tryHitByTackle(root, aimDir, false)
		local hitBall = ballController:performStandingTackle(player, root, aimDir)
		if hitOpp and not hitBall and ballController.OpponentHasBall then
			ballController:dispossess(aimDir, Config.Actions.StandingTackle.PokePower, Config.Actions.StandingTackle.Lift)
		end
	elseif actionName == "SlideTackle" then
		if ballController.Owner == player then
			return
		end
		activeSlides[player] = {
			endTime = os.clock() + Config.Actions.SlideTackle.SlideDuration,
			dir = aimDir,
			hitBall = false,
			hitOpponent = false,
		}
	elseif actionName == "TestLaunch" then
		if ballController.Owner == player then
			ballController:dispossess(aimDir, 24, 0.25)
		end
	end
end)

local lastTimerBroadcast = 0

RunService.Heartbeat:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.05)
	local playerList = Players:GetPlayers()

	local activePitchPlayers: { Player } = {}
	for _, p in playerList do
		if not isPlayerInLobby(p) then
			table.insert(activePitchPlayers, p)
		else
			activeSlides[p] = nil
		end
	end

	local now = os.clock()
	for player, slide in activeSlides do
		if now >= slide.endTime or not player.Parent or isPlayerInLobby(player) then
			activeSlides[player] = nil
		else
			local char = player.Character
			local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
			if root then
				if not slide.hitOpponent then
					if opponentController:tryHitByTackle(root, slide.dir, true) then
						slide.hitOpponent = true
						if ballController.OpponentHasBall and not slide.hitBall then
							ballController:dispossess(slide.dir, Config.Actions.SlideTackle.DeflectPower, Config.Actions.SlideTackle.Lift)
							slide.hitBall = true
						end
					end
				end
				if not slide.hitBall then
					if ballController:performSlideTackleTouch(player, root, slide.dir) then
						slide.hitBall = true
					end
				end
			end
		end
	end

	ballController:step(clampedDt, activePitchPlayers, function(player: Player)
		DribbleTouchRemote:FireAllClients(player.UserId)
	end, opponentController)

	gkController:step(clampedDt)
	opponentController:step(clampedDt, activePitchPlayers)
	goalManager:step(clampedDt)

	if (now - lastTimerBroadcast) >= 0.5 then
		lastTimerBroadcast = now
		ScoreUpdateRemote:FireAllClients(goalManager.HomeScore, goalManager.AwayScore, goalManager:formatTimer())
		refreshLobbyDisplays()
	end
end)
