--!strict
-- Server entry point:
-- 1. Clears legacy scene objects & builds the football stadium + circular domed dressing room lobby
-- 2. Sets up shared RemoteEvents under ReplicatedStorage.Remotes
-- 3. Spawns connected mannequin footballers (offset cleanly for multiplayer,
--    with NoCollisionConstraint between HumanoidRootPart and Football so
--    flicked/aerial balls never clip or bounce backward off the root box),
--    32-panel ball, reactive goalkeeper, and practice tackle opponent
-- 4. Drives physics, possession, latency-compensated in-stride knock-ons &
--    speed-scaled flick-ups, Normal/Curve/Power Shots, tackles (disabled in
--    possession), keeper, opponent, and Goal-only celebration notifications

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

local pitchRefs = PitchBuilder.build()
local _lobbyRefs = LobbyBuilder.build()

local function noOpFeedback(_text: string, _style: string?) end

local function sendGoalFeedback(text: string)
	FeedbackRemote:FireAllClients(text, "Goal")
end

local function triggerPlayerLaunch(player: Player, impulseDir: Vector3)
	LaunchPlayerRemote:FireClient(player, impulseDir)
end

local ballController = BallController.new(noOpFeedback, triggerPlayerLaunch)
local gkController = GoalkeeperController.new(ballController, noOpFeedback)
local opponentController = OpponentController.new(noOpFeedback)

local activeSlides: { [Player]: { endTime: number, dir: Vector3, hitBall: boolean, hitOpponent: boolean } } = {}

local function getKickoffSpawnCF(playerIndex: number): CFrame
	local base = Config.Ball.PlayerKickoffPos
	local slotOffset = if playerIndex <= 1 then 0 else ((playerIndex % 2 == 0 and 1 or -1) * math.floor(playerIndex / 2) * 6)
	local pos = Vector3.new(base.X + slotOffset, base.Y, base.Z)
	return CFrame.lookAt(pos, Config.Ball.SpawnPos)
end

local function resetPlay()
	ballController:reset(Config.Ball.SpawnPos)
	gkController:reset()
	opponentController:reset()

	for idx, player in Players:GetPlayers() do
		local char = player.Character
		if char and char.PrimaryPart then
			local spawnCF = getKickoffSpawnCF(idx)
			char:PivotTo(spawnCF)
			char.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
			char.PrimaryPart.AssemblyAngularVelocity = Vector3.zero
			char:SetAttribute("AnimState", "Idle")
			char:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
		end
		ResetCameraRemote:FireClient(player)
	end
end

local goalManager = GoalManager.new(
	pitchRefs,
	ballController,
	gkController,
	function(scoringSide: string, homeScore: number, awayScore: number)
		ScoreUpdateRemote:FireAllClients(homeScore, awayScore, goalManager:formatTimer())
		sendGoalFeedback(if scoringSide == "Home" then "GOAL!" else "OWN GOAL!")

		for _, player in Players:GetPlayers() do
			local char = player.Character
			if char then
				char:SetAttribute("AnimState", "Celebrate")
				char:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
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

	local idx = slotIndex or #Players:GetPlayers()
	local spawnCF = getKickoffSpawnCF(idx)
	local rig = CharacterBuilder.createRig(player.Name, false, spawnCF, "Player")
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

	ScoreUpdateRemote:FireClient(player, goalManager.HomeScore, goalManager.AwayScore, goalManager:formatTimer())
	ResetCameraRemote:FireClient(player)
end

Players.PlayerAdded:Connect(function(player: Player)
	spawnFootballer(player, #Players:GetPlayers())
end)

Players.PlayerRemoving:Connect(function(player: Player)
	if ballController.Owner == player then
		ballController:releasePossession(0.1)
	end
	activeSlides[player] = nil
end)

for idx, player in Players:GetPlayers() do
	task.spawn(spawnFootballer, player, idx)
end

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
		goalManager.GoalLock = false
		resetPlay()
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
			ballController:performAerialKick(root, aimDir, charge, aerialKind)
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

	local now = os.clock()
	for player, slide in activeSlides do
		if now >= slide.endTime or not player.Parent then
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

	ballController:step(clampedDt, playerList, function(player: Player)
		DribbleTouchRemote:FireAllClients(player.UserId)
	end, opponentController)

	gkController:step(clampedDt)
	opponentController:step(clampedDt, playerList)
	goalManager:step(clampedDt)

	if (now - lastTimerBroadcast) >= 0.5 then
		lastTimerBroadcast = now
		ScoreUpdateRemote:FireAllClients(goalManager.HomeScore, goalManager.AwayScore, goalManager:formatTimer())
	end
end)
