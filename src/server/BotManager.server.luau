--!strict
-- Section 5: 4v4 Autonomous AI Bot Manager (Server):
-- - Dynamically fills Red and Blue teams up to 4 outfielders per side (4v4)
--   whenever at least 1 human player is on the pitch, yielding slots cleanly as
--   human players join and backfilling when players return to the lobby
-- - Builds full CharacterBuilder footballers with randomized hairstyles, skin
--   tones, boots, and squad numbers
-- - Drives role-based 4v4 football AI:
--     * Tactical formation spacing (ST, LW, RW, DEF) with automatic 2nd-half side flip
--     * Ball pressing, off-ball runs, dribbling, and obstacle/teammate separation
--     * Passing to open human & bot teammates (prioritizing open human teammates!)
--     * Aimed normal & curved shooting on goal with live TeammateArc preview attributes
--     * Vertical jumping to contest lofted / aerial balls
--     * Standing & slide tackles on defense
--     * Clean freeze & kickoff formation resets on goals, halftime, fulltime & replays.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CharacterBuilder = require(script.Parent.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local TEAM_SIZE = 4
local STANDING_Y = 3.65

local BOT_NAMES = {
	"KAI",
	"MATEO",
	"LUCAS",
	"ENZO",
	"NOAH",
	"LEO",
	"THEO",
	"SANTI",
	"DIEGO",
	"MARCO",
	"RAFA",
	"NICO",
}

local ROLES = { "ST", "LW", "RW", "DEF" }

-- Role anchors in normalized pitch space (attackSign = +1 means attacking +Z, -1 means attacking -Z)
local ROLE_OFFSETS: { [string]: { AttackZ: number, DefendZ: number, X: number } } = {
	ST = { AttackZ = 108, DefendZ = 18, X = 0 },
	LW = { AttackZ = 78, DefendZ = -18, X = -58 },
	RW = { AttackZ = 78, DefendZ = -18, X = 58 },
	DEF = { AttackZ = -24, DefendZ = -112, X = 0 },
}

local SKIN_IDS = {
	"skin_fair",
	"skin_light_warm",
	"skin_olive",
	"skin_tan",
	"skin_golden_brown",
	"skin_medium_brown",
	"skin_deep_brown",
	"skin_espresso",
}

local HAIR_IDS = {
	"hair_buzzcut",
	"hair_fade",
	"hair_curlytop",
	"hair_spiky",
	"hair_slickback",
	"hair_mullet",
	"hair_mohawk",
	"hair_manbun",
	"hair_afro",
	"hair_braids",
}

local HAIR_COL_IDS = {
	"hcol_black",
	"hcol_espresso",
	"hcol_chestnut",
	"hcol_warm_brown",
	"hcol_dirty_blonde",
	"hcol_auburn",
}

local BOOT_COL_IDS = {
	"bcol_white",
	"bcol_black",
	"bcol_soft_red",
	"bcol_soft_blue",
	"bcol_orange",
	"bcol_lime",
	"bcol_ice",
}

local BOOT_PAT_IDS = {
	"bpat_solid",
	"bpat_stripes",
	"bpat_half",
	"bpat_heel_counter",
}

type BotAgent = {
	Id: string,
	DisplayName: string,
	Team: string,
	Role: string,
	RoleIndex: number,
	Model: Model,
	Root: BasePart,
	Vel: Vector3,
	Facing: Vector3,
	VerticalVel: number,
	JumpOffset: number,
	State: string, -- "Free" | "ChargeKick" | "Action" | "Slide"
	StateEndTime: number,
	SlideDir: Vector3,
	JumpCooldownUntil: number,
	TackleCooldownUntil: number,
	KickCooldownUntil: number,
	HasBall: boolean,
	DribbleStartTime: number,
	-- Pending charged kick (shows live TeammateArc before releasing)
	ChargeStartTime: number,
	ChargeDuration: number,
	PendingAimDir: Vector3,
	PendingCharge: number,
	PendingCurveSign: number,
	PendingIsPower: boolean,
	PendingIsPass: boolean,
	-- Live stats for TAB scoreboard
	Passes: number,
	Shots: number,
	ShotsOnTarget: number,
	Tackles: number,
	Goals: number,
	Assists: number,
	Rating: number,
}

local rng = Random.new()
local botCounter = 0
local bots: { BotAgent } = {}
local lastRosterCheck = 0
local lastMatchHalf = ""
local wasFrozenOrReplay = false
local ballBotOwner: BotAgent? = nil
local ballBotLockUntil = 0

local existingFolder = Workspace:FindFirstChild("MatchBots")
if existingFolder then
	existingFolder:Destroy()
end
local botsFolder = Instance.new("Folder")
botsFolder.Name = "MatchBots"
botsFolder.Parent = Workspace

local function pickRandom(list: { string }): string
	return list[rng:NextInteger(1, #list)]
end

local function makeRandomBotLoadout(jerseyNum: number): CosmeticsConfig.PlayerLoadout
	local loadout = CosmeticsConfig.cloneDefaultLoadout()
	loadout.SkinColor = pickRandom(SKIN_IDS)
	loadout.HairStyle = pickRandom(HAIR_IDS)
	loadout.HairColor = pickRandom(HAIR_COL_IDS)
	loadout.BootColor = pickRandom(BOOT_COL_IDS)
	loadout.BootPattern = pickRandom(BOOT_PAT_IDS)
	loadout.JerseyNumber = jerseyNum
	return loadout
end

-- Matches MatchManager half-aware attacking direction:
-- 1ST Half: Red attacks -Z (-1), Blue attacks +Z (+1)
-- 2ND Half: Red attacks +Z (+1), Blue attacks -Z (-1)
local function getAttackSignForTeam(teamSide: string): number
	local halfLabel = (Workspace:GetAttribute("MatchHalfLabel") :: string?) or "1ST"
	local isSecond = (halfLabel == "2ND")
	if not isSecond then
		return if teamSide == "Red" then -1 else 1
	else
		return if teamSide == "Red" then 1 else -1
	end
end

local function getKickoffSpawnCF(teamSide: string, roleIndex: number): CFrame
	local defendSign = -getAttackSignForTeam(teamSide)
	local xSpread = { 0, -34, 34, 0 }
	local zDepth = { 26, 42, 42, 74 }
	local idx = math.clamp(roleIndex, 1, 4)
	local pos = Vector3.new(xSpread[idx], STANDING_Y, defendSign * zDepth[idx])
	local lookTarget = Vector3.new(pos.X * 0.2, STANDING_Y, 0)
	return CFrame.lookAt(pos, lookTarget)
end

local function syncBotStatAttributes(bot: BotAgent)
	local m = bot.Model
	if not m or not m.Parent then
		return
	end
	local raw = 6.0
		+ bot.Passes * 0.1
		+ math.max(0, bot.Shots - bot.ShotsOnTarget) * 0.1
		+ bot.ShotsOnTarget * 0.2
		+ bot.Tackles * 0.2
		+ bot.Assists * 0.5
		+ bot.Goals * 1.0
	bot.Rating = math.clamp(math.floor(raw * 10 + 0.5) / 10, 1.0, 10.0)

	m:SetAttribute("Goals", bot.Goals)
	m:SetAttribute("Assists", bot.Assists)
	m:SetAttribute("Passes", bot.Passes)
	m:SetAttribute("Shots", bot.Shots)
	m:SetAttribute("ShotsOnTarget", bot.ShotsOnTarget)
	m:SetAttribute("Tackles", bot.Tackles)
	m:SetAttribute("MatchRating", bot.Rating)
end

local function clearBotArc(bot: BotAgent)
	if bot.Model and bot.Model.Parent then
		bot.Model:SetAttribute("ArcActive", false)
	end
end

local function setBotAnim(bot: BotAgent, animName: string, animDir: number?)
	if not bot.Model or not bot.Model.Parent then
		return
	end
	bot.Model:SetAttribute("AnimState", animName)
	bot.Model:SetAttribute("AnimStartTime", Workspace:GetServerTimeNow())
	bot.Model:SetAttribute("AnimDir", animDir or 0)
end

local function releaseBallFromBot(bot: BotAgent, ball: BasePart?)
	if ballBotOwner == bot then
		ballBotOwner = nil
	end
	bot.HasBall = false
	if ball and ball.Parent then
		if ball:GetAttribute("BotOwnerName") == bot.Id then
			ball:SetAttribute("BotOwnerName", "")
			ball:SetAttribute("BotOwnerTeam", "")
		end
	end
end

local function spawnBot(teamSide: string, roleIndex: number): BotAgent
	botCounter += 1
	local role = ROLES[math.clamp(roleIndex, 1, #ROLES)]
	local nameIdx = ((botCounter - 1) % #BOT_NAMES) + 1
	local displayName = BOT_NAMES[nameIdx] .. " [BOT]"
	local botId = string.format("Bot_%s_%d", teamSide, botCounter)
	local jerseyNum = rng:NextInteger(2, 99)
	local spawnCF = getKickoffSpawnCF(teamSide, roleIndex)
	local loadout = makeRandomBotLoadout(jerseyNum)

	local rig = CharacterBuilder.createRig(botId, false, spawnCF, displayName, loadout, teamSide)
	rig:SetAttribute("IsBot", true)
	rig:SetAttribute("BotDisplayName", displayName)
	rig:SetAttribute("BotRole", role)
	rig:SetAttribute("TeamSide", teamSide)
	rig:SetAttribute("ArcActive", false)
	rig.Parent = botsFolder

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true

	-- Prevent HumanoidRootPart collider from randomly bumping the football
	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	if ball then
		local nc = Instance.new("NoCollisionConstraint")
		nc.Name = "NoBallRootCollision"
		nc.Part0 = root
		nc.Part1 = ball
		nc.Parent = root
	end

	local flatLook = ShotPhysics.flatUnit(spawnCF.LookVector)
	local agent: BotAgent = {
		Id = botId,
		DisplayName = displayName,
		Team = teamSide,
		Role = role,
		RoleIndex = roleIndex,
		Model = rig,
		Root = root,
		Vel = Vector3.zero,
		Facing = flatLook,
		VerticalVel = 0,
		JumpOffset = 0,
		State = "Free",
		StateEndTime = 0,
		SlideDir = flatLook,
		JumpCooldownUntil = 0,
		TackleCooldownUntil = 0,
		KickCooldownUntil = 0,
		HasBall = false,
		DribbleStartTime = 0,
		ChargeStartTime = 0,
		ChargeDuration = 0.35,
		PendingAimDir = flatLook,
		PendingCharge = 0.45,
		PendingCurveSign = 0,
		PendingIsPower = false,
		PendingIsPass = false,
		Passes = 0,
		Shots = 0,
		ShotsOnTarget = 0,
		Tackles = 0,
		Goals = 0,
		Assists = 0,
		Rating = 6.0,
	}

	syncBotStatAttributes(agent)
	table.insert(bots, agent)
	return agent
end

local function destroyBot(index: number)
	local bot = bots[index]
	if not bot then
		return
	end
	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	releaseBallFromBot(bot, ball)
	if bot.Model and bot.Model.Parent then
		bot.Model:Destroy()
	end
	table.remove(bots, index)
end

local function destroyAllBots()
	for i = #bots, 1, -1 do
		destroyBot(i)
	end
	ballBotOwner = nil
end

local function resetAllBotsToKickoff()
	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	for _, bot in bots do
		releaseBallFromBot(bot, ball)
		clearBotArc(bot)
		local cf = getKickoffSpawnCF(bot.Team, bot.RoleIndex)
		bot.Root.CFrame = cf
		bot.Vel = Vector3.zero
		bot.VerticalVel = 0
		bot.JumpOffset = 0
		bot.Facing = ShotPhysics.flatUnit(cf.LookVector)
		bot.State = "Free"
		bot.StateEndTime = 0
		bot.Model:SetAttribute("MoveSpeed", 0)
		bot.Model:SetAttribute("IsSprinting", false)
		bot.Model:SetAttribute("ChargeAlpha", 0)
		setBotAnim(bot, "Idle", 0)
	end
end

local function getHumanPitchPlayers(): ({ Player }, { Player })
	local redHumans: { Player } = {}
	local blueHumans: { Player } = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InLobby") == true then
			continue
		end
		local char = p.Character
		local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		if not root or root.Position.Y >= 60 then
			continue
		end
		local team = p:GetAttribute("TeamSide")
		if team == "Red" then
			table.insert(redHumans, p)
		elseif team == "Blue" then
			table.insert(blueHumans, p)
		end
	end
	return redHumans, blueHumans
end

local function reconcile4v4Roster()
	local redHumans, blueHumans = getHumanPitchPlayers()
	local totalHumans = #redHumans + #blueHumans
	local phase = (Workspace:GetAttribute("MatchPhase") :: string?) or "Waiting"

	if totalHumans == 0 or phase == "Waiting" then
		if #bots > 0 then
			destroyAllBots()
		end
		return
	end

	local desiredRedBots = math.max(0, TEAM_SIZE - #redHumans)
	local desiredBlueBots = math.max(0, TEAM_SIZE - #blueHumans)

	local function balanceSide(teamSide: string, desiredCount: number)
		local sideIndices: { number } = {}
		local usedRoles: { [number]: boolean } = {}
		for i, b in bots do
			if b.Team == teamSide then
				table.insert(sideIndices, i)
				usedRoles[b.RoleIndex] = true
			end
		end

		-- Trim excess bots if humans joined this side
		while #sideIndices > desiredCount do
			local removeIdx = sideIndices[#sideIndices]
			table.remove(sideIndices)
			destroyBot(removeIdx)
		end

		-- Spawn missing bots up to 4v4
		while #sideIndices < desiredCount do
			local nextRoleIdx = 1
			for r = 1, TEAM_SIZE do
				if not usedRoles[r] then
					nextRoleIdx = r
					break
				end
			end
			usedRoles[nextRoleIdx] = true
			spawnBot(teamSide, nextRoleIdx)
			table.insert(sideIndices, #bots)
		end
	end

	balanceSide("Red", desiredRedBots)
	balanceSide("Blue", desiredBlueBots)
end

local function clampPitchXZ(x: number, z: number): (number, number)
	local halfW = (Config.Pitch.Width * 0.5) - 2.5
	local halfL = (Config.Pitch.Length * 0.5) - 2.5
	return math.clamp(x, -halfW, halfW), math.clamp(z, -halfL, halfL)
end

local function applyBotKickToBall(
	bot: BotAgent,
	ball: BasePart,
	aimDir: Vector3,
	charge: number,
	curveSign: number,
	isPower: boolean,
	isPass: boolean
)
	releaseBallFromBot(bot, ball)
	clearBotArc(bot)

	local shotKind = if isPower
		then "PowerShot"
		elseif curveSign ~= 0 then "CurveShot"
		else "NormalShot"

	local vel, spin = ShotPhysics.computeShot(aimDir, charge, shotKind, curveSign, bot.Vel.Magnitude)
	local errRad = ShotPhysics.computeErrorAngleRad(charge, shotKind, bot.Vel.Magnitude)
	vel = ShotPhysics.applyShotError(vel, errRad * 0.75)

	local launchOrigin = ShotPhysics.computeLaunchOrigin(bot.Root.Position, aimDir)
	local limX = (Config.Pitch.Width * 0.5) - Config.Ball.Radius - 0.2
	local limZ = (Config.Pitch.Length * 0.5) - Config.Ball.Radius - 0.2
	launchOrigin = Vector3.new(
		math.clamp(launchOrigin.X, -limX, limX),
		math.max(launchOrigin.Y, Config.Ball.Radius + 0.08),
		math.clamp(launchOrigin.Z, -limZ, limZ)
	)

	-- Ensure GlideGravityLift is active on the server-owned football
	local glideForce = ball:FindFirstChild("GlideGravityLift")
	if glideForce and glideForce:IsA("VectorForce") then
		glideForce.Force = Vector3.new(0, ball.AssemblyMass * Workspace.Gravity * (1 - Config.Ball.GravityScale), 0)
		glideForce.Enabled = true
	end

	ball.CFrame = CFrame.new(launchOrigin) * ball.CFrame.Rotation
	ball.AssemblyLinearVelocity = vel
	local flatVel = Vector3.new(vel.X, 0, vel.Z)
	local flatSpd = flatVel.Magnitude
	local rollAng = if flatSpd > 0.5
		then Vector3.yAxis:Cross(flatVel / flatSpd) * (flatSpd / Config.Ball.Radius)
		else Vector3.zero
	ball.AssemblyAngularVelocity = rollAng + Vector3.new(0, spin.Y * 0.75, 0)

	ball:SetAttribute("LastBotKicker", bot.DisplayName)
	ball:SetAttribute("LastBotTeam", bot.Team)

	local animName = if isPower then "PowerShot" elseif curveSign ~= 0 then "CurveShot" else "NormalShot"
	setBotAnim(bot, animName, curveSign)
	bot.State = "Action"
	bot.StateEndTime = os.clock() + 0.36
	bot.KickCooldownUntil = os.clock() + 0.65
	ballBotLockUntil = os.clock() + 0.35

	if isPass then
		bot.Passes += 1
	else
		bot.Shots += 1
		-- Estimate on-target for bot stats
		local attackSign = getAttackSignForTeam(bot.Team)
		local goalZ = if attackSign < 0 then Config.Goal.AwayGoalZ else Config.Goal.HomeGoalZ
		local dz = (goalZ - launchOrigin.Z) * attackSign
		if dz > 0 and vel.Z * attackSign > 8 then
			local tHit = dz / (vel.Z * attackSign)
			local projX = math.abs(launchOrigin.X + vel.X * tHit)
			if projX <= (Config.Goal.Width * 0.5 + 1.0) then
				bot.ShotsOnTarget += 1
			end
		end
	end
	syncBotStatAttributes(bot)
end

-- Finds the best open teammate (strongly preferring open human teammates!)
local function findBestPassTarget(bot: BotAgent, redHumans: { Player }, blueHumans: { Player }): (Vector3?, number)
	local attackSign = getAttackSignForTeam(bot.Team)
	local myPos = bot.Root.Position
	local bestPos: Vector3? = nil
	local bestScore = -999
	local bestDist = 0

	local function evaluateCandidate(pos: Vector3, vel: Vector3, isHuman: boolean)
		local toTarget = Vector3.new(pos.X - myPos.X, 0, pos.Z - myPos.Z)
		local dist = toTarget.Magnitude
		if dist < 18 or dist > 135 then
			return
		end

		local forwardGain = (pos.Z - myPos.Z) * attackSign
		local leadPos = pos + Vector3.new(vel.X, 0, vel.Z) * math.clamp(dist / 75, 0.15, 0.55)

		-- Check if an opponent is sitting right in the passing lane
		local laneBlocked = false
		local dir = toTarget.Unit
		for _, other in bots do
			if other.Team ~= bot.Team then
				local toOpp = Vector3.new(other.Root.Position.X - myPos.X, 0, other.Root.Position.Z - myPos.Z)
				local along = toOpp:Dot(dir)
				if along > 4 and along < (dist - 4) then
					local perp = (toOpp - dir * along).Magnitude
					if perp < 7.5 then
						laneBlocked = true
						break
					end
				end
			end
		end
		if laneBlocked then
			return
		end

		local score = forwardGain * 0.85 - math.abs(dist - 58) * 0.35 + (if isHuman then 42 else 0)
		if score > bestScore then
			bestScore = score
			bestPos = leadPos
			bestDist = dist
		end
	end

	local friendlyHumans = if bot.Team == "Red" then redHumans else blueHumans
	for _, p in friendlyHumans do
		local char = p.Character
		local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		if root then
			evaluateCandidate(root.Position, root.AssemblyLinearVelocity, true)
		end
	end

	for _, mate in bots do
		if mate ~= bot and mate.Team == bot.Team then
			evaluateCandidate(mate.Root.Position, mate.Vel, false)
		end
	end

	if bestScore < -15 then
		return nil, 0
	end
	return bestPos, bestDist
end

local function beginBotChargedKick(
	bot: BotAgent,
	aimDir: Vector3,
	charge: number,
	curveSign: number,
	isPower: boolean,
	isPass: boolean,
	now: number
)
	bot.State = "ChargeKick"
	bot.ChargeStartTime = now
	bot.ChargeDuration = if isPass then 0.28 else 0.42
	bot.StateEndTime = now + bot.ChargeDuration
	bot.PendingAimDir = aimDir.Unit
	bot.PendingCharge = math.clamp(charge, 0.18, 0.96)
	bot.PendingCurveSign = curveSign
	bot.PendingIsPower = isPower
	bot.PendingIsPass = isPass
	bot.Facing = ShotPhysics.flatUnit(aimDir)
end

RunService.Heartbeat:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.05)
	local now = os.clock()

	if (now - lastRosterCheck) >= 0.75 then
		lastRosterCheck = now
		reconcile4v4Roster()
	end

	if #bots == 0 then
		return
	end

	local halfLabel = (Workspace:GetAttribute("MatchHalfLabel") :: string?) or "1ST"
	if lastMatchHalf ~= "" and halfLabel ~= lastMatchHalf and (halfLabel == "1ST" or halfLabel == "2ND") then
		resetAllBotsToKickoff()
	end
	lastMatchHalf = halfLabel

	local isFrozen = Workspace:GetAttribute("MatchFrozen") == true
		or Workspace:GetAttribute("ReplayPlaying") == true
		or Workspace:GetAttribute("GoalCelebrationActive") == true

	if isFrozen then
		if not wasFrozenOrReplay then
			wasFrozenOrReplay = true
			local ball = Workspace:FindFirstChild("Football") :: BasePart?
			for _, bot in bots do
				releaseBallFromBot(bot, ball)
				clearBotArc(bot)
				bot.Vel = Vector3.zero
				bot.Model:SetAttribute("MoveSpeed", 0)
				bot.Model:SetAttribute("IsSprinting", false)
				bot.Model:SetAttribute("ChargeAlpha", 0)
			end
		end
		return
	elseif wasFrozenOrReplay then
		wasFrozenOrReplay = false
		resetAllBotsToKickoff()
	end

	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	if not ball or not ball.Parent then
		return
	end

	local ballPos = ball.Position
	local ballVel = ball.AssemblyLinearVelocity
	local humanPossessed = (ball:GetAttribute("IsPossessed") == true)
	local gkPossessed = (ball:GetAttribute("PossessedByGK") == true)

	-- If a human or GK claimed the ball, immediately yield bot possession
	if (humanPossessed or gkPossessed) and ballBotOwner ~= nil then
		releaseBallFromBot(ballBotOwner, ball)
	end

	-- Determine possessing team for tactical attack/defense shift
	local possessingTeam = ""
	if humanPossessed then
		local uid = (ball:GetAttribute("OwnerUserId") :: number?) or 0
		local ownerP = if uid ~= 0 then Players:GetPlayerByUserId(uid) else nil
		if ownerP then
			possessingTeam = (ownerP:GetAttribute("TeamSide") :: string?) or ""
		end
	elseif ballBotOwner then
		possessingTeam = ballBotOwner.Team
	end

	-- Pick the single closest bot per team to press/chase the ball
	local closestRedBot: BotAgent? = nil
	local closestRedDist = math.huge
	local closestBlueBot: BotAgent? = nil
	local closestBlueDist = math.huge

	for _, bot in bots do
		local d = Vector3.new(ballPos.X - bot.Root.Position.X, 0, ballPos.Z - bot.Root.Position.Z).Magnitude
		if bot.Team == "Red" and d < closestRedDist then
			closestRedDist = d
			closestRedBot = bot
		elseif bot.Team == "Blue" and d < closestBlueDist then
			closestBlueDist = d
			closestBlueBot = bot
		end
	end

	local redHumans, blueHumans = getHumanPitchPlayers()
	local walkSpd = (Config.Movement.WalkSpeed or 12.2) * 0.94
	local sprintSpd = (Config.Movement.SprintSpeed or 17.2) * 0.93
	local dribbleSpd = sprintSpd * (Config.Movement.DribbleSpeedMultiplier or 0.89)

	for _, bot in bots do
		local pos = bot.Root.Position
		local attackSign = getAttackSignForTeam(bot.Team)
		local oppGoalZ = if attackSign < 0 then Config.Goal.AwayGoalZ else Config.Goal.HomeGoalZ
		local isPresser = (bot == closestRedBot or bot == closestBlueBot)

		-- 1. Check if bot can claim a loose ball
		local distToBallFlat = Vector3.new(ballPos.X - pos.X, 0, ballPos.Z - pos.Z).Magnitude
		if
			not humanPossessed
			and not gkPossessed
			and ballBotOwner == nil
			and now >= ballBotLockUntil
			and now >= bot.KickCooldownUntil
			and bot.State == "Free"
			and distToBallFlat <= 4.8
			and ballPos.Y <= 4.4
			and ballVel.Magnitude <= 68
		then
			ballBotOwner = bot
			bot.HasBall = true
			bot.DribbleStartTime = now
			ball:SetAttribute("BotOwnerName", bot.Id)
			ball:SetAttribute("BotOwnerTeam", bot.Team)
		end

		-- 2. Vertical Jump physics (bots jump to contest lofted / aerial balls!)
		if
			bot.State == "Free"
			and not bot.HasBall
			and bot.JumpOffset <= 0.02
			and now >= bot.JumpCooldownUntil
			and isPresser
			and distToBallFlat <= 7.5
			and ballPos.Y >= 3.4
			and ballPos.Y <= 11.5
		then
			bot.VerticalVel = Config.Movement.JumpVelocity or 19.0
			bot.JumpCooldownUntil = now + 1.35
			setBotAnim(bot, if bot.Vel.Magnitude > 2.8 then "JumpRun" else "JumpStand", 1)
		end

		if bot.JumpOffset > 0 or bot.VerticalVel ~= 0 then
			local jumpGrav = Config.Movement.JumpGravity or 58
			bot.JumpOffset += bot.VerticalVel * clampedDt
			bot.VerticalVel -= jumpGrav * clampedDt
			if bot.JumpOffset <= 0 then
				bot.JumpOffset = 0
				bot.VerticalVel = 0
				if bot.State == "Free" then
					setBotAnim(bot, "Idle", 0)
				end
			end
		end

		-- 3. Handle active ChargeKick / Action / Slide states
		if bot.State == "ChargeKick" then
			if not bot.HasBall or ballBotOwner ~= bot then
				bot.State = "Free"
				clearBotArc(bot)
				bot.Model:SetAttribute("ChargeAlpha", 0)
			else
				local chargeProgress = math.clamp((now - bot.ChargeStartTime) / math.max(bot.ChargeDuration, 0.05), 0, 1)
				local curCharge = bot.PendingCharge * (0.35 + 0.65 * chargeProgress)
				bot.Model:SetAttribute("ChargeAlpha", curCharge)

				-- Publish live TeammateArc attributes so human teammates see this bot's pass/shot arc!
				local arcOrigin = ShotPhysics.computeLaunchOrigin(pos, bot.PendingAimDir)
				bot.Model:SetAttribute("ArcActive", true)
				bot.Model:SetAttribute("ArcOrigin", arcOrigin)
				bot.Model:SetAttribute("ArcAimDir", bot.PendingAimDir)
				bot.Model:SetAttribute("ArcCharge", curCharge)
				bot.Model:SetAttribute("ArcCurveSign", bot.PendingCurveSign)
				bot.Model:SetAttribute("ArcIsPower", bot.PendingIsPower)

				-- Slow glide while winding up
				bot.Vel *= math.exp(-7 * clampedDt)
				if now >= bot.StateEndTime then
					bot.Model:SetAttribute("ChargeAlpha", 0)
					applyBotKickToBall(
						bot,
						ball,
						bot.PendingAimDir,
						bot.PendingCharge,
						bot.PendingCurveSign,
						bot.PendingIsPower,
						bot.PendingIsPass
					)
				end
			end
		elseif bot.State == "Slide" then
			local remain = math.max(0, bot.StateEndTime - now)
			local ratio = math.clamp(remain / 0.46, 0.25, 1)
			bot.Vel = bot.SlideDir * (24 * ratio)
			bot.Facing = bot.SlideDir

			-- Slide tackle ball contact against loose or bot-owned ball
			if not humanPossessed and not gkPossessed and distToBallFlat <= 5.2 and ballPos.Y <= 2.6 then
				if ballBotOwner ~= nil and ballBotOwner.Team ~= bot.Team then
					releaseBallFromBot(ballBotOwner, ball)
					bot.Tackles += 1
					syncBotStatAttributes(bot)
				end
				if ballBotOwner == nil then
					ball.AssemblyLinearVelocity = bot.SlideDir * 24 + Vector3.new(0, 3.5, 0)
					ballBotLockUntil = now + 0.30
				end
			end

			if now >= bot.StateEndTime then
				bot.State = "Free"
				setBotAnim(bot, "Idle", 0)
			end
		elseif bot.State == "Action" then
			bot.Vel *= math.exp(-8 * clampedDt)
			if now >= bot.StateEndTime then
				bot.State = "Free"
				setBotAnim(bot, "Idle", 0)
			end
		else
			-- 4. Free AI Decision Tree (On-Ball vs Off-Ball)
			local targetPos: Vector3
			local desiredSpeed = walkSpd
			local wantsSprint = false

			if bot.HasBall and ballBotOwner == bot then
				-- ON-BALL DECISION: Shoot, Pass to open teammate, or Dribble toward goal
				local distToGoalZ = (oppGoalZ - pos.Z) * attackSign
				local goalTarget = Vector3.new(rng:NextNumber(-12, 12), 4.2, oppGoalZ)
				local toGoal = goalTarget - pos
				local distToGoal = Vector3.new(toGoal.X, 0, toGoal.Z).Magnitude
				local heldTime = now - bot.DribbleStartTime

				-- Find closest opposing defender
				local nearestOppDist = 999
				for _, other in bots do
					if other.Team ~= bot.Team then
						local od = (other.Root.Position - pos).Magnitude
						if od < nearestOppDist then
							nearestOppDist = od
						end
					end
				end
				local oppHumans = if bot.Team == "Red" then blueHumans else redHumans
				for _, hp in oppHumans do
					local hc = hp.Character
					local hr = if hc then (hc:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
					if hr then
						local od = (hr.Position - pos).Magnitude
						if od < nearestOppDist then
							nearestOppDist = od
						end
					end
				end

				-- A. Shoot if in shooting range (< 88 studs from goal)
				if distToGoalZ > 8 and distToGoal <= 88 and heldTime >= 0.45 then
					local aimFlat = ShotPhysics.flatUnit(toGoal)
					local loft = math.clamp(0.10 + (distToGoal / 140) * 0.16, 0.10, 0.26)
					local aimDir = (aimFlat + Vector3.new(0, loft, 0)).Unit
					local charge = math.clamp(0.45 + (distToGoal / 110) * 0.45, 0.45, 0.90)
					local curveSign = if math.abs(pos.X) > 22 then (if pos.X > 0 then -1 else 1) else 0
					beginBotChargedKick(bot, aimDir, charge, curveSign, false, false, now)
				else
					-- B. Pass if pressured or held > 1.3s and a good teammate (esp. human!) is open
					local shouldLookForPass = (nearestOppDist < 15.0 and heldTime >= 0.35) or (heldTime >= 1.45)
					local passTarget, passDist = if shouldLookForPass
						then findBestPassTarget(bot, redHumans, blueHumans)
						else nil, 0

					if passTarget then
						local toPass = Vector3.new(passTarget.X - pos.X, 0, passTarget.Z - pos.Z)
						local aimFlat = ShotPhysics.flatUnit(toPass)
						local loft = if passDist > 75 then 0.18 else 0.03
						local aimDir = (aimFlat + Vector3.new(0, loft, 0)).Unit
						local charge = math.clamp(0.24 + (passDist / 135) * 0.48, 0.24, 0.76)
						beginBotChargedKick(bot, aimDir, charge, 0, false, true, now)
					end
				end

				-- C. Otherwise dribble toward goal with slight lane weaving
				targetPos = Vector3.new(math.clamp(pos.X * 0.72, -62, 62), STANDING_Y, oppGoalZ - attackSign * 14)
				desiredSpeed = dribbleSpd
				wantsSprint = true
			elseif isPresser and (possessingTeam ~= bot.Team) then
				-- DEFENDING PRESSER: Intercept / chase the ball and tackle if close
				local leadTime = math.clamp(distToBallFlat / 28, 0, 0.35)
				targetPos = Vector3.new(ballPos.X + ballVel.X * leadTime, STANDING_Y, ballPos.Z + ballVel.Z * leadTime)
				desiredSpeed = sprintSpd
				wantsSprint = distToBallFlat > 6.5

				if
					distToBallFlat <= 6.2
					and ballPos.Y <= 2.5
					and now >= bot.TackleCooldownUntil
					and (ballBotOwner ~= nil and ballBotOwner.Team ~= bot.Team)
				then
					local tackleDir = ShotPhysics.flatUnit(Vector3.new(ballPos.X - pos.X, 0, ballPos.Z - pos.Z))
					bot.TackleCooldownUntil = now + 2.8
					if distToBallFlat > 4.2 and rng:NextNumber() < 0.45 then
						bot.State = "Slide"
						bot.StateEndTime = now + 0.44
						bot.SlideDir = tackleDir
						setBotAnim(bot, "SlideTackle", 0)
					else
						bot.State = "Action"
						bot.StateEndTime = now + 0.36
						bot.Facing = tackleDir
						setBotAnim(bot, "StandingTackle", 0)
						releaseBallFromBot(ballBotOwner, ball)
						ball.AssemblyLinearVelocity = tackleDir * 20 + Vector3.new(0, 2.5, 0)
						ballBotLockUntil = now + 0.30
						bot.Tackles += 1
						syncBotStatAttributes(bot)
					end
				end
			else
				-- OFF-BALL TACTICAL POSITIONING (role-based attack/defense runs)
				local roleDef = ROLE_OFFSETS[bot.Role] or ROLE_OFFSETS.ST
				local teamHasBall = (possessingTeam == bot.Team)
				local baseZ = if teamHasBall then roleDef.AttackZ else roleDef.DefendZ
				local ballBiasZ = (ballPos.Z * attackSign) * 0.38
				local targetZ = math.clamp((baseZ + ballBiasZ) * attackSign, -162, 162)
				local targetX = math.clamp(roleDef.X + ballPos.X * 0.28, -98, 98)

				targetPos = Vector3.new(targetX, STANDING_Y, targetZ)
				local distToSpot = Vector3.new(targetPos.X - pos.X, 0, targetPos.Z - pos.Z).Magnitude
				if distToSpot > 22 then
					desiredSpeed = sprintSpd * 0.92
					wantsSprint = true
				elseif distToSpot > 5.5 then
					desiredSpeed = walkSpd * 1.05
				else
					desiredSpeed = 0
				end
			end

			-- Smooth movement + separation steering so bots never stack on top of each other
			if bot.State == "Free" then
				local toTarget = Vector3.new(targetPos.X - pos.X, 0, targetPos.Z - pos.Z)
				local desiredVel = if toTarget.Magnitude > 1.8 and desiredSpeed > 0.1
					then toTarget.Unit * desiredSpeed
					else Vector3.zero

				-- Soft teammate/opponent spacing repulsion
				local sep = Vector3.zero
				for _, other in bots do
					if other ~= bot then
						local diff = Vector3.new(pos.X - other.Root.Position.X, 0, pos.Z - other.Root.Position.Z)
						local d = diff.Magnitude
						if d > 0.05 and d < 7.5 then
							sep += diff.Unit * ((7.5 - d) * 1.6)
						end
					end
				end
				desiredVel += sep
				if desiredVel.Magnitude > sprintSpd then
					desiredVel = desiredVel.Unit * sprintSpd
				end

				local accelAlpha = 1 - math.exp(-7.5 * clampedDt)
				bot.Vel = bot.Vel:Lerp(desiredVel, accelAlpha)

				local faceGoal = if bot.Vel.Magnitude > 1.5
					then ShotPhysics.flatUnit(bot.Vel)
					else ShotPhysics.flatUnit(Vector3.new(ballPos.X - pos.X, 0, ballPos.Z - pos.Z))
				bot.Facing = ShotPhysics.flatUnit(bot.Facing:Lerp(faceGoal, 1 - math.exp(-10 * clampedDt)))
				bot.Model:SetAttribute("IsSprinting", wantsSprint and bot.Vel.Magnitude > (walkSpd * 1.05))
			end
		end

		-- 5. Apply kinematic root motion & update MoveSpeed
		local nx, nz = clampPitchXZ(pos.X + bot.Vel.X * clampedDt, pos.Z + bot.Vel.Z * clampedDt)
		local finalPos = Vector3.new(nx, STANDING_Y + bot.JumpOffset, nz)
		bot.Root.CFrame = CFrame.lookAt(finalPos, finalPos + bot.Facing)
		bot.Model:SetAttribute("MoveSpeed", bot.Vel.Magnitude)

		-- 6. Keep possessed ball cleanly at the dribbling bot's leading foot
		if bot.HasBall and ballBotOwner == bot and not humanPossessed and not gkPossessed then
			local leadDist = Config.Ball.FootLeadForward + 0.35
			local bx = math.clamp(finalPos.X + bot.Facing.X * leadDist, -(Config.Pitch.Width * 0.5) + 1.2, (Config.Pitch.Width * 0.5) - 1.2)
			local bz = math.clamp(finalPos.Z + bot.Facing.Z * leadDist, -(Config.Pitch.Length * 0.5) + 1.2, (Config.Pitch.Length * 0.5) - 1.2)
			local targetBallPos = Vector3.new(bx, Config.Ball.Radius + 0.04, bz)
			ball.CFrame = CFrame.new(ball.Position:Lerp(targetBallPos, 1 - math.exp(-26 * clampedDt))) * ball.CFrame.Rotation
			ball.AssemblyLinearVelocity = Vector3.new(bot.Vel.X, 0, bot.Vel.Z)
			local bSpd = bot.Vel.Magnitude
			if bSpd > 0.5 then
				ball.AssemblyAngularVelocity = Vector3.yAxis:Cross(bot.Vel.Unit) * (bSpd / Config.Ball.Radius)
			end
		end
	end
end)
