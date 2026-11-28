--!strict
-- Server entry point:
-- 1. Clears legacy scene objects & builds the football stadium, pitch, goals, and scoreboard
-- 2. Creates shared RemoteEvents for client-server action validation
-- 3. Spawns the lean custom footballer rig, football, and test goalkeeper
-- 4. Runs authoritative physics, shooting, tackling, goalkeeper, and scoring loops

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BallController = require(script.BallController)
local CharacterBuilder = require(script.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)
local GoalManager = require(script.GoalManager)
local GoalkeeperController = require(script.GoalkeeperController)
local PitchBuilder = require(script.PitchBuilder)

-- Disable default bulky Roblox avatars so we spawn our lean athletic footballer
Players.CharacterAutoLoads = false

-- Create Remotes folder in ReplicatedStorage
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

-- Step 1: Clear old scene and build fresh stadium + pitch
local pitchRefs = PitchBuilder.build()

-- Helper to broadcast UI feedback banner
local function sendFeedback(text: string, style: string?)
	FeedbackRemote:FireAllClients(text, style or "Info")
end

-- Helper to trigger a safe arcade launch on a player
local function triggerPlayerLaunch(player: Player, impulseDir: Vector3)
	LaunchPlayerRemote:FireClient(player, impulseDir)
	sendFeedback("LAUNCHED!", "Miss")
end

-- Step 2: Create ball and goalkeeper controllers
local ballController = BallController.new(sendFeedback, triggerPlayerLaunch)
local gkController = GoalkeeperController.new(ballController, sendFeedback)

-- Track active server-side slide tackles so the ball can be swept mid-slide
local activeSlides: { [Player]: { endTime: number, dir: Vector3, hitBall: boolean } } = {}

local function resetPlay()
	ballController:reset(Config.Ball.SpawnPos)
	gkController:reset()

	for _, player in Players:GetPlayers() do
		local char = player.Character
		if char and char.PrimaryPart then
			local spawnCF = CFrame.lookAt(Config.Ball.PlayerKickoffPos, Config.Ball.SpawnPos)
			char:PivotTo(spawnCF)
			char.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
			char:SetAttribute("AnimState", "Idle")
			char:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
		end
	end
end

-- Step 3: Create GoalManager
local goalManager = GoalManager.new(
	pitchRefs,
	ballController,
	gkController,
	function(scoringSide: string, homeScore: number, awayScore: number)
		ScoreUpdateRemote:FireAllClients(homeScore, awayScore, goalManager:formatTimer())
		sendFeedback(if scoringSide == "Home" then "GOAL!" else "OWN GOAL!", "Goal")

		-- Play goal celebration animation on the player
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

-- Spawn custom lean athletic footballer for each joining player
local function spawnFootballer(player: Player)
	if player.Character then
		player.Character:Destroy()
	end

	local spawnCF = CFrame.lookAt(Config.Ball.PlayerKickoffPos, Config.Ball.SpawnPos)
	local rig = CharacterBuilder.createRig(player.Name, false, spawnCF)
	rig.Parent = workspace
	player.Character = rig

	-- Ensure player owns their character root for ultra-responsive movement
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		pcall(function()
			root:SetNetworkOwner(player)
		end)
	end

	-- Sync current scoreboard immediately
	ScoreUpdateRemote:FireClient(player, goalManager.HomeScore, goalManager.AwayScore, goalManager:formatTimer())
end

Players.PlayerAdded:Connect(function(player: Player)
	spawnFootballer(player)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	activeSlides[player] = nil
end)

for _, player in Players:GetPlayers() do
	task.spawn(spawnFootballer, player)
end

-- Lightweight animation/locomotion state sync from client
StateSyncRemote.OnServerEvent:Connect(function(player: Player, stateData: any)
	if typeof(stateData) ~= "table" then
		return
	end
	local char = player.Character
	if not char then
		return
	end
	-- Do not let locomotion sync overwrite active celebration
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

-- Authoritative gameplay actions (shots, skills, tackles, goalkeeper tests, reset)
ActionRemote.OnServerEvent:Connect(function(player: Player, actionName: any, payload: any)
	if typeof(actionName) ~= "string" then
		return
	end
	local data = if typeof(payload) == "table" then payload else {}

	-- Goalkeeper & utility test controls work regardless of player position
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

	local aimDir = if typeof(data.aimDir) == "Vector3" then data.aimDir else root.CFrame.LookVector
	local charge = if typeof(data.charge) == "number" then math.clamp(data.charge, 0, 1) else 0.5

	if actionName == "NormalShot" then
		-- Check whether the ball is airborne for Volley or Bicycle Kick first
		local aerialKind = ballController:evaluateAerialKick(root, aimDir)
		if aerialKind then
			ballController:performAerialKick(root, aimDir, charge, aerialKind)
			return
		end

		-- Otherwise perform standard grounded shot after brief wind-up
		task.delay(Config.Actions.NormalShot.WindupTime, function()
			if root and root.Parent then
				ballController:performNormalShot(root, aimDir, charge)
			end
		end)
	elseif actionName == "CurveShot" then
		local curveSign = if typeof(data.curveSign) == "number" then math.clamp(data.curveSign, -1, 1) else 0
		task.delay(Config.Actions.CurveShot.WindupTime, function()
			if root and root.Parent then
				local ok = ballController:performCurveShot(root, aimDir, charge, curveSign)
				if ok then
					sendFeedback(if curveSign < 0 then "CURVE LEFT!" elseif curveSign > 0 then "CURVE RIGHT!" else "CURVE SHOT!", "Info")
				end
			end
		end)
	elseif actionName == "RainbowFlick" then
		local ok, reason = ballController:performRainbowFlick(root, aimDir)
		if ok then
			sendFeedback("RAINBOW FLICK!", "Accent")
		elseif reason then
			FeedbackRemote:FireClient(player, reason, "Miss")
		end
	elseif actionName == "StandingTackle" then
		local hit = ballController:performStandingTackle(root, aimDir)
		if hit then
			sendFeedback("POKE TACKLE!", "Info")
		end
	elseif actionName == "SlideTackle" then
		activeSlides[player] = {
			endTime = os.clock() + Config.Actions.SlideTackle.SlideDuration,
			dir = aimDir,
			hitBall = false,
		}
	end
end)

-- Main simulation loop
local lastTimerBroadcast = 0

RunService.Heartbeat:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.05)
	local playerList = Players:GetPlayers()

	-- Check active slide tackles for ball deflection
	local now = os.clock()
	for player, slide in activeSlides do
		if now >= slide.endTime then
			activeSlides[player] = nil
		elseif not slide.hitBall then
			local char = player.Character
			local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
			if root and ballController:performSlideTackleTouch(root, slide.dir) then
				slide.hitBall = true
				sendFeedback("SLIDE TACKLE!", "Info")
			end
		end
	end

	ballController:step(clampedDt, playerList, function(player: Player)
		DribbleTouchRemote:FireClient(player)
	end)

	gkController:step(clampedDt)
	goalManager:step(clampedDt)

	-- Broadcast timer update once per second
	if (now - lastTimerBroadcast) >= 0.5 then
		lastTimerBroadcast = now
		ScoreUpdateRemote:FireAllClients(goalManager.HomeScore, goalManager.AwayScore, goalManager:formatTimer())
	end
end)
