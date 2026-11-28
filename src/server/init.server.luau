--!strict
-- Server entry point:
-- 1. Clears legacy scene objects & builds the expanded, mellow football stadium
-- 2. Sets up shared RemoteEvents for authoritative gameplay
-- 3. Spawns the connected athletic footballer, gliding 32-panel ball, goalkeeper, and tackle opponent
-- 4. Drives physics, possession, Normal/Curve/Power Shots, tackles, keeper, opponent, and scoring

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BallController = require(script.BallController)
local CharacterBuilder = require(script.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)
local GoalManager = require(script.GoalManager)
local GoalkeeperController = require(script.GoalkeeperController)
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

local function sendFeedback(text: string, style: string?)
	FeedbackRemote:FireAllClients(text, style or "Info")
end

local function triggerPlayerLaunch(player: Player, impulseDir: Vector3)
	LaunchPlayerRemote:FireClient(player, impulseDir)
	sendFeedback("LAUNCHED!", "Miss")
end

local ballController = BallController.new(sendFeedback, triggerPlayerLaunch)
local gkController = GoalkeeperController.new(ballController, sendFeedback)
local opponentController = OpponentController.new(sendFeedback)

local activeSlides: { [Player]: { endTime: number, dir: Vector3, hitBall: boolean, hitOpponent: boolean } } = {}

local function resetPlay()
	ballController:reset(Config.Ball.SpawnPos)
	gkController:reset()
	opponentController:reset()

	for _, player in Players:GetPlayers() do
		local char = player.Character
		if char and char.PrimaryPart then
			local spawnCF = CFrame.lookAt(Config.Ball.PlayerKickoffPos, Config.Ball.SpawnPos)
			char:PivotTo(spawnCF)
			char.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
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
		sendFeedback(if scoringSide == "Home" then "GOAL!" else "OWN GOAL!", "Goal")

		for _, player in Players:GetPlayers() do
			local char = player.Character
			if char then
				char:SetAttribute("AnimState", "Celebrate")
				char:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
			end
		end
	end,
	sendFeedback,
	resetPlay
)

local function spawnFootballer(player: Player)
	if player.Character then
		player.Character:Destroy()
	end

	local spawnCF = CFrame.lookAt(Config.Ball.PlayerKickoffPos, Config.Ball.SpawnPos)
	local rig = CharacterBuilder.createRig(player.Name, false, spawnCF, "Player")
	rig.Parent = workspace
	player.Character = rig

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		pcall(function()
			root:SetNetworkOwner(player)
		end)
	end

	ScoreUpdateRemote:FireClient(player, goalManager.HomeScore, goalManager.AwayScore, goalManager:formatTimer())
	ResetCameraRemote:FireClient(player)
end

Players.PlayerAdded:Connect(function(player: Player)
	spawnFootballer(player)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	if ballController.Owner == player then
		ballController:releasePossession(0.1)
	end
	activeSlides[player] = nil
end)

for _, player in Players:GetPlayers() do
	task.spawn(spawnFootballer, player)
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
		sendFeedback("KICKOFF RESET", "Info")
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
		local ok, shotKind = ballController:performShot(player, root, aimDir, charge, curveSign, isPowerShot, launchOrigin)
		if ok then
			if shotKind == "PowerShot" then
				sendFeedback("POWER SHOT!", "Accent")
			elseif shotKind == "CurveShot" then
				sendFeedback(if curveSign < 0 then "CURVE LEFT!" else "CURVE RIGHT!", "Info")
			end
		end
	elseif actionName == "RainbowFlick" then
		local ok, reason = ballController:performRainbowFlick(player, root, aimDir)
		if ok then
			sendFeedback("RAINBOW FLICK!", "Accent")
		elseif reason then
			FeedbackRemote:FireClient(player, reason, "Miss")
		end
	elseif actionName == "StandingTackle" then
		local hitOpp = opponentController:tryHitByTackle(root, aimDir, false)
		local hitBall = ballController:performStandingTackle(player, root, aimDir)
		if hitBall and not hitOpp then
			sendFeedback("POKE TACKLE!", "Info")
		end
	elseif actionName == "SlideTackle" then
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
		if now >= slide.endTime then
			activeSlides[player] = nil
		else
			local char = player.Character
			local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
			if root then
				if not slide.hitOpponent then
					if opponentController:tryHitByTackle(root, slide.dir, true) then
						slide.hitOpponent = true
					end
				end
				if not slide.hitBall then
					if ballController:performSlideTackleTouch(player, root, slide.dir) then
						slide.hitBall = true
						if not slide.hitOpponent then
							sendFeedback("SLIDE TACKLE!", "Info")
						end
					end
				end
			end
		end
	end

	ballController:step(clampedDt, playerList, function(player: Player)
		DribbleTouchRemote:FireClient(player)
	end, opponentController)

	gkController:step(clampedDt)
	opponentController:step(clampedDt, playerList)
	goalManager:step(clampedDt)

	if (now - lastTimerBroadcast) >= 0.5 then
		lastTimerBroadcast = now
		ScoreUpdateRemote:FireAllClients(goalManager.HomeScore, goalManager.AwayScore, goalManager:formatTimer())
	end
end)
