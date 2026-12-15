--!strict
-- Server entry point:
-- 1. Builds the football stadium + dressing room lobby + fan-free Practice Field
-- 2. Spawns TWO Goalkeepers (GoalkeeperNorth & GoalkeeperSouth)
-- 3. Loads/saves Coins, Owned cosmetics & Loadout via PlayerDataManager, wiring
--    ActiveRagdollRig with persistent 15-assembly client network ownership,
--    post-parent gravity-balanced BipedalDriveForce stabilization, and clean
--    limb snapping on every spawn, team enter, practice enter, and kickoff reset
-- 4. Runs MatchManager, GoalCelebration, Goal Replay, and authoritative cooldowns.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ActiveRagdollRig = require(ReplicatedStorage.Shared.ActiveRagdollRig)
local BallController = require(script.BallController)
local CharacterBuilder = require(script.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local GoalManager = require(script.GoalManager)
local GoalkeeperController = require(script.GoalkeeperController)
local LobbyBuilder = require(script.LobbyBuilder)
local MatchManager = require(script.MatchManager)
local PitchBuilder = require(script.PitchBuilder)
local PlayerDataManager = require(script.PlayerDataManager)
local PracticeManager = require(script.PracticeManager)
local RagdollUtil = require(ReplicatedStorage.Shared.RagdollUtil)
local ReplayManager = require(script.ReplayManager)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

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
local MatchStateRemote = makeRemote("MatchState")
local ReplayRemote = makeRemote("ReplayEvent")
local ShopActionRemote = makeRemote("ShopAction")
local PlayerDataSyncRemote = makeRemote("PlayerDataSync")

local pitchRefs = PitchBuilder.build()
local lobbyRefs = LobbyBuilder.build()

workspace:SetAttribute("GoalCelebrationActive", false)
workspace:SetAttribute("GoalScorerUserId", 0)
workspace:SetAttribute("GoalScoringTeam", "")
workspace:SetAttribute("GoalCelebrationId", "")

local playerDataManager = PlayerDataManager.new(PlayerDataSyncRemote)
local matchManager = MatchManager.new(MatchStateRemote, function(player: Player, amount: number, reason: string)
	playerDataManager:awardCoins(player, amount, reason)
end)
local replayManager = ReplayManager.new(ReplayRemote)

type PlayerCooldowns = {
	powerShotReadyAt: number,
	standingTackleReadyAt: number,
	slideTackleReadyAt: number,
	skillReadyAt: number,
}

type ActiveSlide = {
	endTime: number,
	dir: Vector3,
	hitBall: boolean,
	hitPlayers: { [Player]: boolean },
}

type ServerRagdollState = {
	startedAt: number,
	maxEndAt: number,
}

local playerCooldowns: { [Player]: PlayerCooldowns } = {}
local playerAppearances: { [Player]: CharacterBuilder.Appearance } = {}
local ragdolledPlayers: { [Player]: ServerRagdollState } = {}

local function claimAllRigAssemblies(rig: Model, player: Player)
	ActiveRagdollRig.setNetworkOwner(rig, player)
	task.defer(function()
		if rig.Parent and player.Parent and player.Character == rig then
			ActiveRagdollRig.setNetworkOwner(rig, player)
		end
	end)
	task.delay(0.30, function()
		if rig.Parent and player.Parent and player.Character == rig then
			ActiveRagdollRig.ensureNetworkOwner(rig, player)
		end
	end)
end

local function getOrRollAppearance(player: Player): CharacterBuilder.Appearance
	local appearance = playerAppearances[player]
	if not appearance then
		appearance = CharacterBuilder.pickRandomAppearance()
		playerAppearances[player] = appearance
		player:SetAttribute("HairStyle", appearance.HairStyle)
	end
	return appearance
end

local function getCooldowns(player: Player): PlayerCooldowns
	local cd = playerCooldowns[player]
	if not cd then
		cd = {
			powerShotReadyAt = 0,
			standingTackleReadyAt = 0,
			slideTackleReadyAt = 0,
			skillReadyAt = 0,
		}
		playerCooldowns[player] = cd
	end
	return cd
end

local function resetPlayerCooldowns(player: Player)
	local cd = getCooldowns(player)
	cd.powerShotReadyAt = 0
	cd.standingTackleReadyAt = 0
	cd.slideTackleReadyAt = 0
	cd.skillReadyAt = 0
end

local function resetAllCooldowns()
	for _, cd in playerCooldowns do
		cd.powerShotReadyAt = 0
		cd.standingTackleReadyAt = 0
		cd.slideTackleReadyAt = 0
		cd.skillReadyAt = 0
	end
end

local function isPlayerSkillImmune(player: Player?): boolean
	if not player then
		return false
	end
	local char = player.Character
	if not char then
		return false
	end
	local immuneUntil = char:GetAttribute("SkillImmuneUntil")
	return typeof(immuneUntil) == "number" and workspace:GetServerTimeNow() < immuneUntil
end

local function clearSkillImmunity(player: Player)
	local char = player.Character
	if char and char.Parent then
		char:SetAttribute("SkillImmuneUntil", 0)
		char:SetAttribute("ActiveSkillName", "")
	end
end

local function clearServerRagdoll(player: Player)
	ragdolledPlayers[player] = nil
	local char = player.Character
	if char and char.Parent and char:GetAttribute("IsRagdolled") == true then
		RagdollUtil.setRagdoll(char, false)
		claimAllRigAssemblies(char, player)
	end
end

local function refreshPlayerRigAppearance(player: Player)
	local char = player.Character
	if not char or not char.Parent then
		return
	end
	local profile = playerDataManager:getProfile(player)
	local st = matchManager:ensurePlayer(player)
	local teamSide = if player:GetAttribute("PracticeMode") == true then "Blue" else st.Team
	CharacterBuilder.applyLoadout(char, profile.Loadout, teamSide)
	claimAllRigAssemblies(char, player)
end

local function isPlayerInPractice(player: Player): boolean
	return player:GetAttribute("PracticeMode") == true
end

local function isPlayerInLobby(player: Player): boolean
	if isPlayerInPractice(player) then
		return false
	end
	local st = matchManager:ensurePlayer(player)
	if st.Team == "Lobby" then
		return true
	end
	local char = player.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	return (root ~= nil) and (root.Position.Y >= 60)
end

local function getActivePitchPlayers(): { Player }
	local list: { Player } = {}
	for _, p in Players:GetPlayers() do
		if not isPlayerInLobby(p) and not isPlayerInPractice(p) then
			table.insert(list, p)
		end
	end
	return list
end

local function clearGoalCelebrationState()
	workspace:SetAttribute("GoalCelebrationActive", false)
	workspace:SetAttribute("GoalScorerUserId", 0)
	workspace:SetAttribute("GoalScoringTeam", "")
	workspace:SetAttribute("GoalCelebrationId", "")

	local nowServer = workspace:GetServerTimeNow()
	for _, player in getActivePitchPlayers() do
		local char = player.Character
		if char and char.Parent then
			if char:GetAttribute("AnimState") == "Celebrate" then
				char:SetAttribute("AnimState", "Idle")
				char:SetAttribute("AnimStartTime", nowServer)
			end
			if (char:GetAttribute("PreviewCelebration") :: string?) ~= "" then
				char:SetAttribute("PreviewCelebration", "")
			end
		end
	end
end

local function triggerTeamGoalCelebration(scorer: Player, requestedCelId: string?)
	if workspace:GetAttribute("GoalCelebrationActive") ~= true then
		return
	end
	local scorerUserId = (workspace:GetAttribute("GoalScorerUserId") :: number?) or 0
	if scorer.UserId ~= scorerUserId then
		return
	end
	local scoringTeam = (workspace:GetAttribute("GoalScoringTeam") :: string?) or ""
	if scoringTeam ~= "Red" and scoringTeam ~= "Blue" then
		return
	end

	local profile = playerDataManager:getProfile(scorer)
	local chosenCel = profile.Loadout.Celebration or "cel_default_hop"

	if typeof(requestedCelId) == "string" and requestedCelId ~= "" then
		local item = CosmeticsConfig.getItem(requestedCelId)
		if
			item
			and item.Slot == "Celebration"
			and (profile.Owned[requestedCelId] == true or CosmeticsConfig.isFreeItem(requestedCelId))
		then
			chosenCel = requestedCelId
		end
	end

	local nowServer = workspace:GetServerTimeNow()
	workspace:SetAttribute("GoalCelebrationId", chosenCel)

	for _, player in getActivePitchPlayers() do
		local st = matchManager:ensurePlayer(player)
		if st.Team == scoringTeam then
			local char = player.Character
			if char and char.Parent then
				char:SetAttribute("PreviewCelebration", chosenCel)
				char:SetAttribute("AnimState", "Celebrate")
				char:SetAttribute("AnimStartTime", nowServer)
			end
		end
	end
end

local function getLobbySpawnCF(playerIndex: number): CFrame
	local base = Config.Lobby.SpawnPos
	local slotOffset = if playerIndex <= 1 then 0 else ((playerIndex % 2 == 0 and 1 or -1) * math.floor(playerIndex / 2) * 4.5)
	local pos = Vector3.new(base.X + slotOffset, base.Y, base.Z)
	return CFrame.lookAt(pos, Vector3.new(Config.Lobby.Center.X, base.Y, Config.Lobby.Center.Z))
end

local function getPitchSpawnCF(player: Player, teamSide: string): CFrame
	local defendSign = matchManager:getTeamDefendEndSign(teamSide)
	local sideCount = 0
	for _, p in Players:GetPlayers() do
		if isPlayerInPractice(p) then
			continue
		end
		local st = matchManager.PlayerStats[p]
		if st and st.Team == teamSide then
			sideCount += 1
			if p == player then
				break
			end
		end
	end
	local slotIdx = math.max(1, sideCount)
	local slotOffset = if slotIdx <= 1 then 0 else ((slotIdx % 2 == 0 and 1 or -1) * math.floor(slotIdx / 2) * 8.0)
	local standY = Config.BipedalPhysics.StandHeight or 3.68
	local pos = Vector3.new(slotOffset, standY, defendSign * 26)
	return CFrame.lookAt(pos, Vector3.new(slotOffset * 0.25, standY, 0))
end

local function getTargetYawForCFrame(cf: CFrame): number
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function noOpFeedback(_text: string, _style: string?) end

local function sendGoalFeedback(text: string)
	for _, p in getActivePitchPlayers() do
		FeedbackRemote:FireClient(p, text, "Goal")
	end
end

local ballController: any = nil

local function triggerPlayerLaunch(player: Player, impulseDir: Vector3, launchKind: string?)
	local char = player.Character
	local now = os.clock()
	local isTackle = (launchKind == "SlideTackle")
	local maxDur = if isTackle
		then ((Config.Actions.Launch.TackleDuration or 2.25) + 0.90)
		else 3.10

	if ballController then
		ballController.PlayerPickupLockUntil[player] = math.max(
			ballController.PlayerPickupLockUntil[player] or 0,
			now + (if isTackle then 2.6 else 2.8)
		)
	end

	if char and char.Parent then
		char:SetAttribute("SkillImmuneUntil", 0)
		char:SetAttribute("ActiveSkillName", "")
		RagdollUtil.setRagdoll(char, true)
		claimAllRigAssemblies(char, player)
		ragdolledPlayers[player] = {
			startedAt = now,
			maxEndAt = now + maxDur,
		}
	end
	LaunchPlayerRemote:FireClient(player, impulseDir, launchKind)
end

PracticeManager.setLaunchPlayerCallback(triggerPlayerLaunch)

ballController = BallController.new(noOpFeedback, function(player: Player, impulseDir: Vector3)
	triggerPlayerLaunch(player, impulseDir, "BallImpact")
end, function(player: Player)
	matchManager:recordTouch(player)
end)

local gkNorth = GoalkeeperController.new(ballController, noOpFeedback, -1, "GoalkeeperNorth", matchManager:getDefendingTeamForGoal(-1))
local gkSouth = GoalkeeperController.new(ballController, noOpFeedback, 1, "GoalkeeperSouth", matchManager:getDefendingTeamForGoal(1))
local goalkeepers = { gkNorth, gkSouth }

local activeSlides: { [Player]: ActiveSlide } = {}

local function syncGoalkeeperTeams()
	gkNorth:setDefendingTeam(matchManager:getDefendingTeamForGoal(-1))
	gkSouth:setDefendingTeam(matchManager:getDefendingTeamForGoal(1))
end

local function pivotRigTo(rig: Model, targetCF: CFrame, teamSide: string, ownerPlayer: Player?)
	if rig:GetAttribute("IsRagdolled") == true then
		RagdollUtil.setRagdoll(rig, false)
	end
	rig:PivotTo(targetCF)
	ActiveRagdollRig.snapLimbsToRoot(rig)
	ActiveRagdollRig.resetVelocities(rig)
	ActiveRagdollRig.stabilizeRootAtCFrame(rig, targetCF)
	if ownerPlayer then
		claimAllRigAssemblies(rig, ownerPlayer)
	end
	rig:SetAttribute("AnimState", "Idle")
	rig:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
	rig:SetAttribute("PreviewCelebration", "")
	rig:SetAttribute("SkillImmuneUntil", 0)
	rig:SetAttribute("ActiveSkillName", "")
	rig:SetAttribute("MoveSpeed", 0)
	rig:SetAttribute("IsSprinting", false)
	rig:SetAttribute("ChargeAlpha", 0)
	rig:SetAttribute("CurveBias", 0)
	rig:SetAttribute("TeamSide", teamSide)
end

local goalManager: any = nil

local function broadcastScoreAndLobbyDisplays()
	local redScore = matchManager.RedScore
	local blueScore = matchManager.BlueScore
	local timerStr = matchManager:formatDisplayTimer()
	local clockOnly = matchManager:formatClock()
	local halfLabel = matchManager:getHalfLabel()

	ScoreUpdateRemote:FireAllClients(redScore, blueScore, timerStr, halfLabel, clockOnly)
	if goalManager then
		goalManager:updateStadiumBoard(redScore, blueScore, timerStr)
	end

	local entries = {}
	local redOnPitch: { string } = {}
	local blueOnPitch: { string } = {}
	local lobbyCount = 0

	for _, player in Players:GetPlayers() do
		local st = matchManager:ensurePlayer(player)
		local displayName = if player.DisplayName ~= "" then player.DisplayName else player.Name
		local inPractice = isPlayerInPractice(player)
		table.insert(entries, {
			Name = displayName,
			Team = if inPractice then "PRAC" else st.Team,
			Goals = st.Goals,
			Touches = st.Touches,
		})

		local inLobby = (not inPractice) and ((st.Team == "Lobby") or isPlayerInLobby(player))
		player:SetAttribute("InLobby", inLobby)

		if not inLobby and not inPractice then
			if st.Team == "Red" then
				table.insert(redOnPitch, displayName)
			elseif st.Team == "Blue" then
				table.insert(blueOnPitch, displayName)
			end
		else
			lobbyCount += 1
		end
	end

	if lobbyRefs.CenterTable then
		lobbyRefs.CenterTable:update(entries, redScore, blueScore, timerStr)
	end
	if lobbyRefs.MatchTV then
		lobbyRefs.MatchTV:update(redScore, blueScore, timerStr, redOnPitch, blueOnPitch, lobbyCount)
	end
end

local function resetPitchForKickoff(resetCameraForLobbyToo: boolean?)
	clearGoalCelebrationState()
	table.clear(activeSlides)
	syncGoalkeeperTeams()
	ballController:setFrozen(false)
	ballController:reset(Config.Ball.SpawnPos)
	for _, gk in goalkeepers do
		gk:reset()
	end
	if goalManager then
		goalManager:resetTracking()
	end
	replayManager:clearBuffer()

	local lobbyIdx = 0
	for _, player in Players:GetPlayers() do
		if isPlayerInPractice(player) then
			continue
		end
		clearServerRagdoll(player)
		clearSkillImmunity(player)
		local st = matchManager:ensurePlayer(player)
		local char = player.Character
		if st.Team == "Red" or st.Team == "Blue" then
			local spawnCF = getPitchSpawnCF(player, st.Team)
			if char then
				pivotRigTo(char, spawnCF, st.Team, player)
			end
			ResetCameraRemote:FireClient(player, getTargetYawForCFrame(spawnCF))
		elseif resetCameraForLobbyToo then
			lobbyIdx += 1
			local lobbyCF = getLobbySpawnCF(lobbyIdx)
			if char then
				pivotRigTo(char, lobbyCF, "Lobby", player)
			end
			ResetCameraRemote:FireClient(player, getTargetYawForCFrame(lobbyCF))
		end
	end

	broadcastScoreAndLobbyDisplays()
end

goalManager = GoalManager.new(
	pitchRefs,
	ballController,
	function(goalEndSign: number)
		local goalBallPos = if ballController.Ball then ballController.Ball.Position else Vector3.zero
		local shotYards = replayManager:computeCurrentShotYards(goalEndSign, goalBallPos)

		local lastTouch = ballController.LastTouchPlayer
		local prevAge = os.clock() - (ballController.PrevTouchTime or 0)
		local goalEntry = matchManager:recordGoal(
			goalEndSign,
			lastTouch,
			ballController.PrevTouchPlayer,
			prevAge,
			shotYards
		)

		local bannerText = if goalEntry.IsOwnGoal
			then string.format("%s GOAL! (OG)", string.upper(goalEntry.ScoringTeam))
			else string.format("%s GOAL!", string.upper(goalEntry.ScoringTeam))

		goalManager:triggerGoalVFX(goalEndSign, bannerText)
		sendGoalFeedback(bannerText)
		if lobbyRefs.MatchTV then
			lobbyRefs.MatchTV:triggerGoalBanner(bannerText)
		end
		broadcastScoreAndLobbyDisplays()

		local scorerPlayer: Player? = nil
		if not goalEntry.IsOwnGoal and lastTouch and lastTouch.Parent and not isPlayerInLobby(lastTouch) and not isPlayerInPractice(lastTouch) then
			local st = matchManager:ensurePlayer(lastTouch)
			if st.Team == goalEntry.ScoringTeam then
				scorerPlayer = lastTouch
			end
		end

		local celebrationDelay = 0
		if scorerPlayer then
			celebrationDelay = Config.Match.GoalCelebrationDuration or 4.5
			workspace:SetAttribute("GoalCelebrationId", "")
			workspace:SetAttribute("GoalScorerUserId", scorerPlayer.UserId)
			workspace:SetAttribute("GoalScoringTeam", goalEntry.ScoringTeam)
			workspace:SetAttribute("GoalCelebrationActive", true)
		else
			clearGoalCelebrationState()
		end

		replayManager:beginGoalCapture({
			scoringTeam = goalEntry.ScoringTeam,
			scorerName = goalEntry.ScorerName,
			assistName = goalEntry.AssistName,
			isOwnGoal = goalEntry.IsOwnGoal,
			goalEndSign = goalEndSign,
			goalZ = if goalEndSign < 0 then Config.Goal.AwayGoalZ else Config.Goal.HomeGoalZ,
			redScore = matchManager.RedScore,
			blueScore = matchManager.BlueScore,
			clockText = goalEntry.ClockText,
			halfLabel = goalEntry.HalfLabel,
			shotYards = shotYards,
		}, goalBallPos, function()
			if matchManager:isPlaying() then
				resetPitchForKickoff(false)
			end
		end, celebrationDelay, clearGoalCelebrationState)
	end
)

local function spawnFootballer(player: Player, slotIndex: number?)
	if player.Character then
		player.Character:Destroy()
	end

	local profile = playerDataManager:loadPlayer(player)
	local st = matchManager:ensurePlayer(player)
	resetPlayerCooldowns(player)
	ragdolledPlayers[player] = nil
	getOrRollAppearance(player)
	local idx = slotIndex or #Players:GetPlayers()
	local inPractice = isPlayerInPractice(player)
	local spawnCF = if inPractice
		then PracticeManager.getSpawnCF()
		elseif st.Team == "Red" or st.Team == "Blue" then getPitchSpawnCF(player, st.Team)
		else getLobbySpawnCF(idx)

	local rig = CharacterBuilder.createRig(player.Name, false, spawnCF, "Player", profile.Loadout, if inPractice then "Blue" else st.Team)
	rig:SetAttribute("SkillImmuneUntil", 0)
	rig:SetAttribute("ActiveSkillName", "")

	ActiveRagdollRig.setup(rig)

	rig.Parent = workspace
	player.Character = rig

	ActiveRagdollRig.snapLimbsToRoot(rig)
	ActiveRagdollRig.resetVelocities(rig)
	ActiveRagdollRig.stabilizeRootAtCFrame(rig, spawnCF)
	claimAllRigAssemblies(rig, player)

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local noBallHit = Instance.new("NoCollisionConstraint")
		noBallHit.Name = "NoBallRootCollision"
		noBallHit.Part0 = root
		noBallHit.Part1 = ballController.Ball
		noBallHit.Parent = root
	end

	player:SetAttribute("InLobby", (not inPractice) and (st.Team == "Lobby"))
	ResetCameraRemote:FireClient(player, getTargetYawForCFrame(spawnCF))
	broadcastScoreAndLobbyDisplays()
end

local function enterMatchOnTeam(player: Player, teamSide: string)
	PracticeManager.exitPlayer(player)
	clearServerRagdoll(player)
	clearSkillImmunity(player)
	matchManager:setPlayerTeam(player, teamSide)
	resetPlayerCooldowns(player)
	activeSlides[player] = nil

	local profile = playerDataManager:getProfile(player)
	local spawnCF = getPitchSpawnCF(player, teamSide)
	local char = player.Character
	if not char or not char.Parent then
		spawnFootballer(player, #Players:GetPlayers())
		return
	end

	CharacterBuilder.applyLoadout(char, profile.Loadout, teamSide)
	pivotRigTo(char, spawnCF, teamSide, player)
	ResetCameraRemote:FireClient(player, getTargetYawForCFrame(spawnCF))

	if matchManager:isFrozenPhase() then
		MatchStateRemote:FireClient(player, "Overlay", matchManager:buildSummaryPayload())
	end

	broadcastScoreAndLobbyDisplays()
end

local function enterPracticeMode(player: Player)
	clearServerRagdoll(player)
	clearSkillImmunity(player)
	if ballController.Owner == player then
		ballController:releasePossession(0.25)
	end
	activeSlides[player] = nil
	matchManager:setPlayerTeam(player, "Lobby")
	resetPlayerCooldowns(player)

	local profile = playerDataManager:getProfile(player)
	local char = player.Character
	if not char or not char.Parent then
		player:SetAttribute("PracticeMode", true)
		spawnFootballer(player, #Players:GetPlayers())
		return
	end

	CharacterBuilder.applyLoadout(char, profile.Loadout, "Blue")
	PracticeManager.enterPlayer(player)
	claimAllRigAssemblies(char, player)
	local spawnCF = PracticeManager.getSpawnCF()
	ResetCameraRemote:FireClient(player, getTargetYawForCFrame(spawnCF))
	MatchStateRemote:FireClient(player, "HideOverlay", {})
	ReplayRemote:FireClient(player, "Stop", {})
	replayManager:handleVoterPoolChange(getActivePitchPlayers())
	broadcastScoreAndLobbyDisplays()
end

local function exitMatchToLobby(player: Player)
	PracticeManager.exitPlayer(player)
	clearServerRagdoll(player)
	clearSkillImmunity(player)
	if ballController.Owner == player then
		ballController:releasePossession(0.25)
	end
	activeSlides[player] = nil
	matchManager:setPlayerTeam(player, "Lobby")
	resetPlayerCooldowns(player)

	local profile = playerDataManager:getProfile(player)
	local lobbyCF = getLobbySpawnCF(#Players:GetPlayers())
	local char = player.Character
	if not char or not char.Parent then
		spawnFootballer(player, #Players:GetPlayers())
		return
	end

	CharacterBuilder.applyLoadout(char, profile.Loadout, "Lobby")
	pivotRigTo(char, lobbyCF, "Lobby", player)
	ResetCameraRemote:FireClient(player, getTargetYawForCFrame(lobbyCF))
	MatchStateRemote:FireClient(player, "HideOverlay", {})
	ReplayRemote:FireClient(player, "Stop", {})

	replayManager:handleVoterPoolChange(getActivePitchPlayers())
	broadcastScoreAndLobbyDisplays()
end

LobbyActionRemote.OnServerEvent:Connect(function(player: Player, actionName: any, payload: any)
	if typeof(actionName) ~= "string" then
		return
	end

	if actionName == "SelectTeam" and typeof(payload) == "string" then
		if payload == "Red" or payload == "Blue" then
			enterMatchOnTeam(player, payload)
		end
	elseif actionName == "EnterPractice" then
		enterPracticeMode(player)
	elseif actionName == "ExitToLobby" then
		exitMatchToLobby(player)
	elseif actionName == "TogglePracticeDefender" then
		if isPlayerInPractice(player) then
			PracticeManager.toggleDefender()
		end
	elseif actionName == "SetPracticeDefender" and typeof(payload) == "boolean" then
		if isPlayerInPractice(player) then
			PracticeManager.setDefenderEnabled(payload)
		end
	end
end)

ShopActionRemote.OnServerEvent:Connect(function(player: Player, actionName: any, payload: any)
	if typeof(actionName) ~= "string" then
		return
	end

	if actionName == "RequestSync" then
		playerDataManager:syncToClient(player)
	elseif actionName == "BuyItem" and typeof(payload) == "string" then
		local ok = playerDataManager:buyItem(player, payload)
		if ok then
			refreshPlayerRigAppearance(player)
		end
	elseif actionName == "EquipItem" and typeof(payload) == "string" then
		local ok = playerDataManager:equipItem(player, payload)
		if ok then
			refreshPlayerRigAppearance(player)
		end
	elseif actionName == "BuyBundle" and typeof(payload) == "string" then
		local ok = playerDataManager:buyBundle(player, payload)
		if ok then
			refreshPlayerRigAppearance(player)
		end
	elseif actionName == "EquipBundle" and typeof(payload) == "string" then
		local ok = playerDataManager:equipBundle(player, payload)
		if ok then
			refreshPlayerRigAppearance(player)
		end
	elseif actionName == "SetJerseyNumber" and typeof(payload) == "number" then
		local ok = playerDataManager:setJerseyNumber(player, payload)
		if ok then
			refreshPlayerRigAppearance(player)
		end
	end
end)

ReplayRemote.OnServerEvent:Connect(function(player: Player, actionName: any)
	if actionName == "VoteSkip" then
		replayManager:registerSkipVote(player, getActivePitchPlayers())
	end
end)

Players.PlayerAdded:Connect(function(player: Player)
	spawnFootballer(player, #Players:GetPlayers())
end)

Players.PlayerRemoving:Connect(function(player: Player)
	PracticeManager.exitPlayer(player)
	ragdolledPlayers[player] = nil
	if ballController.Owner == player then
		ballController:releasePossession(0.1)
	end
	if ballController.LastTouchPlayer == player then
		ballController.LastTouchPlayer = nil
	end
	if ballController.PrevTouchPlayer == player then
		ballController.PrevTouchPlayer = nil
	end
	activeSlides[player] = nil
	playerCooldowns[player] = nil
	playerAppearances[player] = nil
	playerDataManager:unloadPlayer(player)
	matchManager:removePlayer(player)
	task.defer(function()
		replayManager:handleVoterPoolChange(getActivePitchPlayers())
		broadcastScoreAndLobbyDisplays()
	end)
end)

game:BindToClose(function()
	playerDataManager:saveAll()
end)

for idx, player in Players:GetPlayers() do
	task.spawn(spawnFootballer, player, idx)
end
broadcastScoreAndLobbyDisplays()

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

	local ragState = ragdolledPlayers[player]
	if ragState and typeof(stateData.animState) == "string" then
		local now = os.clock()
		if stateData.animState == "StandUp" or (stateData.animState == "Idle" and (now - ragState.startedAt) >= 1.15) then
			clearServerRagdoll(player)
		end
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

	if actionName == "TriggerCelebration" then
		local requestedId = if typeof(data.celebrationId) == "string" then data.celebrationId else nil
		triggerTeamGoalCelebration(player, requestedId)
		return
	end

	if isPlayerInPractice(player) then
		if actionName == "ResetPlay" then
			clearServerRagdoll(player)
			clearSkillImmunity(player)
		end
		PracticeManager.handleAction(player, actionName, data)
		return
	end

	local celebrationActive = workspace:GetAttribute("GoalCelebrationActive") == true

	if actionName == "ResetPlay" then
		if isPlayerInLobby(player) or replayManager:isBusy() or matchManager:isFrozenPhase() or celebrationActive then
			return
		end
		resetPitchForKickoff(false)
		return
	end

	if isPlayerInLobby(player) or replayManager:isBusy() or matchManager:isFrozenPhase() or celebrationActive then
		return
	end

	if ragdolledPlayers[player] ~= nil then
		return
	end

	local char = player.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not root then
		return
	end

	if actionName == "ClaimBall" then
		local clientPos = if typeof(data.pos) == "Vector3" then data.pos else nil
		ballController:tryClaimBall(player, root, clientPos)
		return
	end

	local now = os.clock()
	local cd = getCooldowns(player)
	local aimDir = if typeof(data.aimDir) == "Vector3" and data.aimDir.Magnitude > 0.001
		then data.aimDir.Unit
		else root.CFrame.LookVector
	local charge = if typeof(data.charge) == "number" then math.clamp(data.charge, 0, 1) else 0.5
	local pressTime = if typeof(data.pressTime) == "number" then data.pressTime else nil

	if actionName == "SkillMove" then
		if ballController.Owner ~= player then
			return
		end
		local skillName = data.skill
		if skillName ~= "BallRoll" and skillName ~= "Elastico" then
			return
		end
		local skillsCfg = Config.Actions.Skills
		local moveCfg = if skillsCfg then (if skillName == "Elastico" then skillsCfg.Elastico else skillsCfg.BallRoll) else nil
		local moveDur = if moveCfg then (moveCfg.Duration or 0.48) else 0.48
		local postCd = if skillsCfg then (skillsCfg.Cooldown or 0.5) else 0.5
		local immuneDur = if skillsCfg then (skillsCfg.ImmunityDuration or 1.0) else 1.0
		if now < (cd.skillReadyAt - 0.10) then
			return
		end
		cd.skillReadyAt = now + moveDur + postCd
		char:SetAttribute("ActiveSkillName", skillName)
		char:SetAttribute("SkillImmuneUntil", workspace:GetServerTimeNow() + immuneDur)
		return
	elseif actionName == "Shoot" then
		local aerialKind = ballController:evaluateAerialKick(player, root)
		if aerialKind then
			if ballController:performAerialKick(root, aimDir, charge, aerialKind, player, pressTime) then
				matchManager:recordShot(player)
				replayManager:markStrike(ballController.Ball.Position)
			end
			return
		end

		local curveSign = if typeof(data.curveSign) == "number" then math.clamp(math.round(data.curveSign), -1, 1) else 0
		local isPowerShot = data.isPowerShot == true
		if isPowerShot and now < (cd.powerShotReadyAt - 0.12) then
			isPowerShot = false
		end

		local launchOrigin = if typeof(data.launchOrigin) == "Vector3" then data.launchOrigin else nil
		local carryVel = if typeof(data.vel) == "Vector3" then data.vel else nil
		local ok, kickType = ballController:performShot(player, root, aimDir, charge, curveSign, isPowerShot, launchOrigin, carryVel, pressTime)
		if ok then
			replayManager:markStrike(ballController.Ball.Position)
			if kickType == "PowerShot" then
				cd.powerShotReadyAt = now + (Config.Actions.PowerShot.ReuseCooldown or 20.0)
			end
			if kickType ~= "KnockOn" then
				matchManager:recordShot(player)
			end
		end
	elseif actionName == "FlickUp" then
		local carryVel = if typeof(data.vel) == "Vector3" then data.vel else nil
		local launchOrigin = if typeof(data.launchOrigin) == "Vector3" then data.launchOrigin else nil
		if ballController:performFlickUp(player, root, aimDir, carryVel, launchOrigin, pressTime) then
			replayManager:markStrike(ballController.Ball.Position)
		end
	elseif actionName == "DribbleMove" then
		if ballController.Owner == player then
			local sideSign = if typeof(data.sideSign) == "number" then math.clamp(data.sideSign, -1, 1) else 1
			ballController:performDribbleMoveTouch(player, root, aimDir, sideSign)
		end
	elseif actionName == "StandingTackle" then
		if ballController.Owner == player or now < (cd.standingTackleReadyAt - 0.08) then
			return
		end
		cd.standingTackleReadyAt = now + (Config.Actions.StandingTackle.Cooldown or 2.5)
		if ballController:performStandingTackle(player, root, aimDir) then
			matchManager:recordTackle(player)
			replayManager:markStrike(ballController.Ball.Position)
		end
	elseif actionName == "SlideTackle" then
		if ballController.Owner == player or now < (cd.slideTackleReadyAt - 0.08) then
			return
		end
		cd.slideTackleReadyAt = now + (Config.Actions.SlideTackle.Cooldown or 5.0)
		activeSlides[player] = {
			endTime = now + Config.Actions.SlideTackle.SlideDuration,
			dir = ShotPhysics.flatUnit(aimDir),
			hitBall = false,
			hitPlayers = {},
		}
	elseif actionName == "TestLaunch" then
		if ballController.Owner == player then
			ballController:dispossess(aimDir, 24, 0.25)
		end
	end
end)

local lastTimerBroadcast = 0
local lastOwnershipGuard = 0

RunService.Heartbeat:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.05)
	local now = os.clock()
	local activePitchPlayers = getActivePitchPlayers()

	-- Lightweight 1Hz guard: ensures all 15 Active-Ragdoll assemblies stay client-owned
	if (now - lastOwnershipGuard) >= 1.0 then
		lastOwnershipGuard = now
		for _, p in Players:GetPlayers() do
			local c = p.Character
			if c and c.Parent and c:GetAttribute("ActiveRagdollEnabled") == true then
				ActiveRagdollRig.ensureNetworkOwner(c, p)
			end
		end
	end

	for player, ragState in ragdolledPlayers do
		if not player.Parent or now >= ragState.maxEndAt then
			clearServerRagdoll(player)
		end
	end

	local isReplayBusy = replayManager:isBusy()
	matchManager:step(clampedDt, #activePitchPlayers, isReplayBusy, {
		onFreeze = function()
			clearGoalCelebrationState()
			replayManager:stopReplay()
			ballController:setFrozen(true)
			table.clear(activeSlides)
			for p in ragdolledPlayers do
				clearServerRagdoll(p)
			end
		end,
		onStartHalf = function()
			resetAllCooldowns()
			resetPitchForKickoff(false)
		end,
		onSwapSidesAndStartSecondHalf = function()
			resetAllCooldowns()
			resetPitchForKickoff(false)
		end,
		onNextMatchReset = function()
			resetAllCooldowns()
			resetPitchForKickoff(false)
		end,
	})

	local shouldFreezeBall = matchManager:isFrozenPhase()
		or replayManager.IsPlayingReplay
		or replayManager.IsWaitingToStartPlayback
	if ballController.Frozen ~= shouldFreezeBall then
		ballController:setFrozen(shouldFreezeBall)
	end

	local slideHitRange = Config.Actions.SlideTackle.PlayerHitRange or 7.8

	for player, slide in activeSlides do
		if now >= slide.endTime or not player.Parent or isPlayerInLobby(player) or isPlayerInPractice(player) or shouldFreezeBall then
			activeSlides[player] = nil
		else
			local char = player.Character
			local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
			if root then
				if not slide.hitBall then
					if ballController:performSlideTackleTouch(player, root, slide.dir) then
						slide.hitBall = true
						matchManager:recordTackle(player)
						replayManager:markStrike(ballController.Ball.Position)
					end
				end

				local tacklerTeam = (player:GetAttribute("TeamSide") :: string?) or ""
				local tacklerPos = root.Position
				for _, target in activePitchPlayers do
					if target == player or slide.hitPlayers[target] then
						continue
					end
					local targetTeam = (target:GetAttribute("TeamSide") :: string?) or ""
					if tacklerTeam ~= "" and targetTeam == tacklerTeam then
						continue
					end
					if isPlayerSkillImmune(target) then
						continue
					end
					local tChar = target.Character
					local tRoot = if tChar then (tChar:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
					if not tChar or not tRoot or tChar:GetAttribute("IsRagdolled") == true or tChar:GetAttribute("AnimState") == "Launched" then
						continue
					end

					local diff = Vector3.new(tRoot.Position.X - tacklerPos.X, 0, tRoot.Position.Z - tacklerPos.Z)
					if diff.Magnitude <= slideHitRange and tRoot.Position.Y <= 7.5 then
						slide.hitPlayers[target] = true
						local awayDir = if diff.Magnitude > 0.1 then diff.Unit else slide.dir
						local launchDir = ShotPhysics.flatUnit(slide.dir * 0.72 + awayDir * 0.28)

						if ballController.Owner == target then
							ballController:dispossess(
								slide.dir,
								Config.Actions.SlideTackle.DeflectPower,
								Config.Actions.SlideTackle.Lift,
								"SLIDE TACKLE!",
								"Info"
							)
							if not slide.hitBall then
								slide.hitBall = true
								matchManager:recordTackle(player)
								replayManager:markStrike(ballController.Ball.Position)
							end
						end

						triggerPlayerLaunch(target, launchDir, "SlideTackle")
					end
				end
			end
		end
	end

	if not shouldFreezeBall then
		ballController:step(clampedDt, activePitchPlayers, function(player: Player)
			DribbleTouchRemote:FireAllClients(player.UserId)
		end, nil)

		for _, gk in goalkeepers do
			gk:step(clampedDt, activePitchPlayers)
		end

		goalManager:step(clampedDt, matchManager:isPlaying())
	end

	replayManager:step(
		clampedDt,
		ballController.Ball,
		activePitchPlayers,
		goalkeepers,
		matchManager:isPlaying() and not goalManager.GoalLock
	)

	if (now - lastTimerBroadcast) >= 0.35 then
		lastTimerBroadcast = now
		broadcastScoreAndLobbyDisplays()
	end
end)
