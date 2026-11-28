--!strict
-- Main server orchestrator for the Roblox_Slop Arcade Football sandbox.
-- Manages pitch setup, custom athletic footballer rigs, ball physics, GK,
-- tackle opponent dummy, goal scoring, and authoritative action handling.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local BallController = require(script.BallController)
local CharacterBuilder = require(script.CharacterBuilder)
local GoalManager = require(script.GoalManager)
local GoalkeeperController = require(script.GoalkeeperController)
local OpponentController = require(script.OpponentController)
local PitchBuilder = require(script.PitchBuilder)

Players.CharacterAutoLoads = false

local remotesFolder = ReplicatedStorage:FindFirstChild("FootballRemotes")
if remotesFolder then
	remotesFolder:Destroy()
end
remotesFolder = Instance.new("Folder")
remotesFolder.Name = "FootballRemotes"
remotesFolder.Parent = ReplicatedStorage

local function makeRemote(name: string): RemoteEvent
	local re = Instance.new("RemoteEvent")
	re.Name = name
	re.Parent = remotesFolder
	return re
end

local actionRemote = makeRemote("Action")
local stateSyncRemote = makeRemote("StateSync")
local feedbackRemote = makeRemote("Feedback")
local matchStateRemote = makeRemote("MatchState")
local playerLaunchRemote = makeRemote("PlayerLaunch")

local pitchRefs = PitchBuilder.build()

local function broadcastFeedback(text: string, style: string?)
	feedbackRemote:FireAllClients({
		text = text,
		style = style or "Info",
	})
end

local function onPlayerImpactLaunch(player: Player, impulseDir: Vector3)
	playerLaunchRemote:FireClient(player, { dir = impulseDir })
	broadcastFeedback("LAUNCHED BY SHOT!", "Miss")
end

local ballController = BallController.new(broadcastFeedback, onPlayerImpactLaunch)
local gkController = GoalkeeperController.new(broadcastFeedback)
local opponentController = OpponentController.new(broadcastFeedback)

local function spawnCustomCharacter(player: Player, spawnCF: CFrame)
	if player.Character then
		player.Character:Destroy()
	end

	local rig = CharacterBuilder.createRig(player.Name, false, spawnCF)
	rig.Parent = Workspace
	player.Character = rig

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		pcall(function()
			root:SetNetworkOwner(player)
		end)
	end
end

local function getKickoffCFrame(index: number): CFrame
	local base = Config.Ball.PlayerKickoffPos
	local xOffset = (index - 1) * 5
	local pos = Vector3.new(base.X + xOffset, base.Y, base.Z)
	return CFrame.lookAt(pos, Vector3.new(pos.X, pos.Y, Config.Goal.AwayGoalZ))
end

local function resetAllPlayersForKickoff()
	for idx, player in Players:GetPlayers() do
		local cf = getKickoffCFrame(idx)
		local char = player.Character
		local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		if char and root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.CFrame = cf
			char:SetAttribute("AnimState", "Idle")
			char:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
			char:SetAttribute("MoveSpeed", 0)
			char:SetAttribute("ChargeAlpha", 0)
			char:SetAttribute("CurveBias", 0)
		else
			spawnCustomCharacter(player, cf)
		end
	end
end

local function resetPlay()
	ballController:reset(Config.Ball.SpawnPos)
	gkController:reset()
	opponentController:reset()
	resetAllPlayersForKickoff()
	broadcastFeedback("PLAY RESET", "Info")
end

local goalManager = GoalManager.new(pitchRefs, matchStateRemote, feedbackRemote, function()
	ballController:reset(Config.Ball.SpawnPos)
	gkController:reset()
	opponentController:reset()
	resetAllPlayersForKickoff()
end)

Players.PlayerAdded:Connect(function(player: Player)
	local idx = #Players:GetPlayers()
	spawnCustomCharacter(player, getKickoffCFrame(idx))
	task.defer(function()
		goalManager:sendState(player)
	end)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	if ballController.Owner == player then
		ballController:releasePossession(0.1)
	end
	if player.Character then
		player.Character:Destroy()
	end
end)

for idx, player in Players:GetPlayers() do
	spawnCustomCharacter(player, getKickoffCFrame(idx))
	goalManager:sendState(player)
end

stateSyncRemote.OnServerEvent:Connect(function(player: Player, data: any)
	if typeof(data) ~= "table" then
		return
	end
	local char = player.Character
	if not char then
		return
	end
	if typeof(data.animState) == "string" then
		char:SetAttribute("AnimState", data.animState)
	end
	if typeof(data.animStartTime) == "number" then
		char:SetAttribute("AnimStartTime", data.animStartTime)
	end
	if typeof(data.animDir) == "number" then
		char:SetAttribute("AnimDir", data.animDir)
	end
	if typeof(data.isSprinting) == "boolean" then
		char:SetAttribute("IsSprinting", data.isSprinting)
	end
	if typeof(data.moveSpeed) == "number" then
		char:SetAttribute("MoveSpeed", math.clamp(data.moveSpeed, 0, 80))
	end
	if typeof(data.chargeAlpha) == "number" then
		char:SetAttribute("ChargeAlpha", math.clamp(data.chargeAlpha, 0, 1))
	end
	if typeof(data.curveBias) == "number" then
		char:SetAttribute("CurveBias", math.clamp(data.curveBias, -1, 1))
	end
end)

local activeSlides: { [Player]: { dir: Vector3, untilTime: number, touchedBall: boolean, hitOpponent: boolean } } = {}

actionRemote.OnServerEvent:Connect(function(player: Player, actionName: any, payload: any)
	if typeof(actionName) ~= "string" then
		return
	end
	local data = if typeof(payload) == "table" then payload else {}

	if actionName == "ResetPlay" then
		resetPlay()
		return
	elseif actionName == "GKDiveLeft" then
		gkController:triggerManualDive(-1)
		return
	elseif actionName == "GKDiveRight" then
		gkController:triggerManualDive(1)
		return
	elseif actionName == "GKLongBall" then
		gkController:triggerLongBall(ballController, Players:GetPlayers())
		return
	end

	local char = player.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not char or not root then
		return
	end

	local aimDir = if typeof(data.aimDir) == "Vector3" and data.aimDir.Magnitude > 0.01
		then data.aimDir.Unit
		else root.CFrame.LookVector
	local charge = if typeof(data.charge) == "number" then math.clamp(data.charge, 0, 1) else 0.5
	local curveSign = if typeof(data.curveSign) == "number" then data.curveSign else 0
	local isPowerShot = data.isPowerShot == true
	local launchOrigin = if typeof(data.launchOrigin) == "Vector3" then data.launchOrigin else nil

	if actionName == "Shoot" then
		local aerialKind = ballController:evaluateAerialKick(player, root)
		if aerialKind then
			ballController:performAerialKick(root, aimDir, charge, aerialKind)
			return
		end

		local ok, kind = ballController:performShot(player, root, aimDir, charge, curveSign, isPowerShot, launchOrigin)
		if ok then
			if kind == "PowerShot" then
				broadcastFeedback(if curveSign ~= 0 then "POWER CURVE!" else "POWER SHOT!", "Accent")
			elseif kind == "CurveShot" then
				broadcastFeedback(if curveSign < 0 then "CURVE LEFT!" else "CURVE RIGHT!", "Info")
			end
		end
	elseif actionName == "FlickUp" then
		local ok, reason = ballController:performFlickUp(player, root, aimDir)
		if ok then
			broadcastFeedback("FLICK UP!", "Accent")
		elseif reason then
			feedbackRemote:FireClient(player, { text = reason, style = "Info" })
		end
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
		local touchedBall = ballController:performStandingTackle(player, root, aimDir)
		if hitOpp and not touchedBall and ballController.OpponentHasBall then
			ballController:dispossess(aimDir, Config.Actions.StandingTackle.PokePower, Config.Actions.StandingTackle.Lift, "BALL STOLEN!", "Info")
		end
	elseif actionName == "SlideTackle" then
		if ballController.Owner == player then
			return
		end
		local hitOpp = opponentController:tryHitByTackle(root, aimDir, true)
		local touchedBall = ballController:performSlideTackleTouch(player, root, aimDir)
		if hitOpp and not touchedBall and ballController.OpponentHasBall then
			ballController:dispossess(aimDir, Config.Actions.SlideTackle.DeflectPower, Config.Actions.SlideTackle.Lift, "SLIDE STEAL!", "Accent")
			touchedBall = true
		end
		activeSlides[player] = {
			dir = aimDir,
			untilTime = os.clock() + Config.Actions.SlideTackle.SlideDuration,
			touchedBall = touchedBall,
			hitOpponent = hitOpp,
		}
	elseif actionName == "TestLaunch" then
		if ballController.Owner == player then
			ballController:dispossess(aimDir, 22, 0.25)
		end
	end
end)

RunService.Heartbeat:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.05)
	local players = Players:GetPlayers()
	local now = os.clock()

	for player, slide in activeSlides do
		if now >= slide.untilTime or not player.Parent then
			activeSlides[player] = nil
		else
			local char = player.Character
			local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
			if root then
				if not slide.hitOpponent then
					if opponentController:tryHitByTackle(root, slide.dir, true) then
						slide.hitOpponent = true
						if ballController.OpponentHasBall and not slide.touchedBall then
							ballController:dispossess(slide.dir, Config.Actions.SlideTackle.DeflectPower, Config.Actions.SlideTackle.Lift, "SLIDE STEAL!", "Accent")
							slide.touchedBall = true
						end
					end
				end
				if not slide.touchedBall then
					if ballController:performSlideTackleTouch(player, root, slide.dir) then
						slide.touchedBall = true
					end
				end
			end
		end
	end

	ballController:step(clampedDt, players, function(owner: Player)
		feedbackRemote:FireClient(owner, { dribbleTap = true })
	end, opponentController)

	gkController:step(clampedDt, ballController)
	opponentController:step(clampedDt, players)
	goalManager:step(clampedDt, ballController, players)
end)
