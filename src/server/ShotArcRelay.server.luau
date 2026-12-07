--!strict
-- Server-side Teammate Shot Arc Relay:
-- Creates ReplicatedStorage.Remotes.ShotArcSync and forwards live shot-charge
-- telemetry strictly to teammates on the SAME squad (Red or Blue), keeping
-- opposing players completely blind to your aim and curve.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local shotArcRemote = remotesFolder:FindFirstChild("ShotArcSync") :: RemoteEvent?
if not shotArcRemote then
	local re = Instance.new("RemoteEvent")
	re.Name = "ShotArcSync"
	re.Parent = remotesFolder
	shotArcRemote = re
end

local activeChargers: { [Player]: string } = {}
local lastSendAt: { [Player]: number } = {}

local function getPitchTeam(player: Player): string?
	if player:GetAttribute("InLobby") == true then
		return nil
	end
	local team = player:GetAttribute("TeamSide")
	if team == "Red" or team == "Blue" then
		return team
	end
	return nil
end

local function broadcastToTeammates(sender: Player, teamSide: string, payload: { [string]: any })
	local remote = shotArcRemote :: RemoteEvent
	for _, other in Players:GetPlayers() do
		if other == sender or not other.Parent then
			continue
		end
		if getPitchTeam(other) == teamSide then
			remote:FireClient(other, payload)
		end
	end
end

local function clearCharger(player: Player)
	local prevTeam = activeChargers[player]
	if prevTeam then
		activeChargers[player] = nil
		broadcastToTeammates(player, prevTeam, {
			userId = player.UserId,
			active = false,
		})
	end
end

(shotArcRemote :: RemoteEvent).OnServerEvent:Connect(function(player: Player, data: any)
	if typeof(data) ~= "table" then
		return
	end

	local teamSide = getPitchTeam(player)
	local matchFrozen = workspace:GetAttribute("MatchFrozen") == true
		or workspace:GetAttribute("ReplayPlaying") == true
		or workspace:GetAttribute("GoalCelebrationActive") == true

	if data.active ~= true or not teamSide or matchFrozen then
		clearCharger(player)
		return
	end

	local now = os.clock()
	local prevT = lastSendAt[player] or 0
	if (now - prevT) < 0.032 then
		return
	end
	lastSendAt[player] = now

	local aimDir = data.aimDir
	local origin = data.origin
	local charge = data.charge
	if typeof(aimDir) ~= "Vector3" or aimDir.Magnitude < 0.001 then
		return
	end
	if typeof(origin) ~= "Vector3" or typeof(charge) ~= "number" then
		return
	end

	-- Sanity-clamp values so malformed payloads can never render broken arcs
	local clampedCharge = math.clamp(charge, 0, 1)
	local curveSign = if typeof(data.curveSign) == "number"
		then math.clamp(math.round(data.curveSign), -1, 1)
		else 0
	local isPower = data.isPower == true
	local speed = if typeof(data.speed) == "number" then math.clamp(data.speed, 0, 40) else 0

	-- If team changed mid-charge, clear old team first
	local oldTeam = activeChargers[player]
	if oldTeam and oldTeam ~= teamSide then
		clearCharger(player)
	end
	activeChargers[player] = teamSide

	broadcastToTeammates(player, teamSide, {
		userId = player.UserId,
		team = teamSide,
		active = true,
		origin = origin,
		aimDir = aimDir.Unit,
		charge = clampedCharge,
		curveSign = curveSign,
		isPower = isPower,
		speed = speed,
	})
end)

Players.PlayerRemoving:Connect(function(player: Player)
	clearCharger(player)
	lastSendAt[player] = nil
end)
