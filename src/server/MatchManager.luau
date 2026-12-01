--!strict
-- Authoritative 5-minute Match State Machine (2:30 per half):
-- - States: Waiting -> FirstHalf (2:30) -> Halftime (5s stats/ratings screen) ->
--   SecondHalf (2:30, swapped sides & GK teams) -> Fulltime (final stats/ratings
--   + MVP + Go to Lobby option -> auto-reset for next match)
-- - Tracks per-player Goals, Assists, Shots, Tackles, Touches, Goal Events log
--   (including shot distance in yards), and computes 1.0–10.0 Player Ratings + MVP.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local MatchManager = {}
MatchManager.__index = MatchManager

export type PlayerMatchStats = {
	Team: string, -- "Red" | "Blue" | "Lobby"
	Goals: number,
	Assists: number,
	Shots: number,
	Tackles: number,
	Touches: number,
	Participated: boolean,
}

export type GoalLogEntry = {
	ScoringTeam: string,
	ScorerName: string,
	AssistName: string?,
	IsOwnGoal: boolean,
	ClockText: string,
	HalfLabel: string,
	ShotYards: number?,
}

export type RatingRow = {
	Name: string,
	Team: string,
	Goals: number,
	Assists: number,
	Shots: number,
	Tackles: number,
	Touches: number,
	Rating: number,
}

function MatchManager.new(matchStateRemote: RemoteEvent)
	local self = setmetatable({}, MatchManager)

	self.MatchStateRemote = matchStateRemote
	self.Phase = "Waiting" -- "Waiting" | "FirstHalf" | "Halftime" | "SecondHalf" | "Fulltime"
	self.Half = 1
	self.TimeRemaining = Config.Match.HalfDuration or 150
	self.BreakRemaining = 0

	self.RedScore = 0
	self.BlueScore = 0
	self.GoalLog = {} :: { GoalLogEntry }
	self.PlayerStats = {} :: { [Player]: PlayerMatchStats }
	self.LastOverlayBroadcast = 0

	workspace:SetAttribute("MatchPhase", self.Phase)
	workspace:SetAttribute("MatchFrozen", false)
	return self
end

function MatchManager:ensurePlayer(player: Player): PlayerMatchStats
	local st = self.PlayerStats[player]
	if not st then
		st = {
			Team = "Lobby",
			Goals = 0,
			Assists = 0,
			Shots = 0,
			Tackles = 0,
			Touches = 0,
			Participated = false,
		}
		self.PlayerStats[player] = st
		player:SetAttribute("TeamSide", st.Team)
		player:SetAttribute("InLobby", true)
		player:SetAttribute("Goals", 0)
		player:SetAttribute("Assists", 0)
		player:SetAttribute("Touches", 0)
	end
	return st
end

function MatchManager:removePlayer(player: Player)
	self.PlayerStats[player] = nil
end

function MatchManager:setPlayerTeam(player: Player, teamSide: string)
	local st = self:ensurePlayer(player)
	st.Team = teamSide
	if teamSide == "Red" or teamSide == "Blue" then
		st.Participated = true
	end
	player:SetAttribute("TeamSide", teamSide)
	player:SetAttribute("InLobby", teamSide == "Lobby")
end

function MatchManager:recordTouch(player: Player)
	local st = self:ensurePlayer(player)
	st.Touches += 1
	st.Participated = true
	player:SetAttribute("Touches", st.Touches)
end

function MatchManager:recordShot(player: Player)
	local st = self:ensurePlayer(player)
	st.Shots += 1
	st.Participated = true
end

function MatchManager:recordTackle(player: Player)
	local st = self:ensurePlayer(player)
	st.Tackles += 1
	st.Participated = true
end

-- Returns which team attacks the given goal end (-1 = AwayGoal/-Z, +1 = HomeGoal/+Z).
-- 1st Half: Red attacks -Z (defends +Z), Blue attacks +Z (defends -Z).
-- 2nd Half: Swapped! Blue attacks -Z (defends +Z), Red attacks +Z (defends -Z).
function MatchManager:getAttackingTeamForGoal(goalEndSign: number): string
	if self.Half == 1 then
		return if goalEndSign < 0 then "Red" else "Blue"
	else
		return if goalEndSign < 0 then "Blue" else "Red"
	end
end

-- Returns which team defends the given goal end (-1 = North/-Z, +1 = South/+Z).
function MatchManager:getDefendingTeamForGoal(goalEndSign: number): string
	if self.Half == 1 then
		return if goalEndSign < 0 then "Blue" else "Red"
	else
		return if goalEndSign < 0 then "Red" else "Blue"
	end
end

-- Returns the spawn side Z sign (+1 or -1) for a team in the current half.
function MatchManager:getTeamDefendEndSign(teamSide: string): number
	if self.Half == 1 then
		return if teamSide == "Red" then 1 else -1
	else
		return if teamSide == "Red" then -1 else 1
	end
end

function MatchManager:getHalfLabel(): string
	if self.Phase == "Waiting" then
		return "WAIT"
	elseif self.Phase == "FirstHalf" then
		return "1ST"
	elseif self.Phase == "Halftime" then
		return "HT"
	elseif self.Phase == "SecondHalf" then
		return "2ND"
	else
		return "FT"
	end
end

function MatchManager:formatClock(): string
	local secs = math.max(0, math.ceil(self.TimeRemaining))
	local m = math.floor(secs / 60)
	local s = secs % 60
	return string.format("%d:%02d", m, s)
end

function MatchManager:formatDisplayTimer(): string
	return string.format("%s %s", self:getHalfLabel(), self:formatClock())
end

function MatchManager:isPlaying(): boolean
	return self.Phase == "FirstHalf" or self.Phase == "SecondHalf"
end

function MatchManager:isFrozenPhase(): boolean
	return self.Phase == "Halftime" or self.Phase == "Fulltime"
end

function MatchManager:recordGoal(
	goalEndSign: number,
	lastTouchPlayer: Player?,
	prevTouchPlayer: Player?,
	prevTouchAge: number,
	shotYards: number?
): GoalLogEntry
	local scoringTeam = self:getAttackingTeamForGoal(goalEndSign)
	if scoringTeam == "Red" then
		self.RedScore += 1
	else
		self.BlueScore += 1
	end

	local scorerName = if scoringTeam == "Red" then "RED SQUAD" else "BLUE SQUAD"
	local assistName: string? = nil
	local isOwnGoal = false

	if lastTouchPlayer and lastTouchPlayer.Parent then
		local st = self:ensurePlayer(lastTouchPlayer)
		local displayName = if lastTouchPlayer.DisplayName ~= "" then lastTouchPlayer.DisplayName else lastTouchPlayer.Name
		scorerName = displayName

		if st.Team == scoringTeam then
			st.Goals += 1
			lastTouchPlayer:SetAttribute("Goals", st.Goals)

			if prevTouchPlayer and prevTouchPlayer ~= lastTouchPlayer and prevTouchPlayer.Parent and prevTouchAge <= 8.0 then
				local pSt = self:ensurePlayer(prevTouchPlayer)
				if pSt.Team == scoringTeam then
					pSt.Assists += 1
					prevTouchPlayer:SetAttribute("Assists", pSt.Assists)
					assistName = if prevTouchPlayer.DisplayName ~= "" then prevTouchPlayer.DisplayName else prevTouchPlayer.Name
				end
			end
		else
			isOwnGoal = true
		end
	end

	local entry: GoalLogEntry = {
		ScoringTeam = scoringTeam,
		ScorerName = scorerName,
		AssistName = assistName,
		IsOwnGoal = isOwnGoal,
		ClockText = self:formatClock(),
		HalfLabel = self:getHalfLabel(),
		ShotYards = shotYards,
	}
	table.insert(self.GoalLog, entry)
	return entry
end

function MatchManager:computePlayerRatings(includeResultBonus: boolean): ({ RatingRow }, RatingRow?)
	local rows: { RatingRow } = {}

	local winner = "Draw"
	if self.RedScore > self.BlueScore then
		winner = "Red"
	elseif self.BlueScore > self.RedScore then
		winner = "Blue"
	end

	for _, player in Players:GetPlayers() do
		local st = self.PlayerStats[player]
		if st and (st.Participated or st.Team == "Red" or st.Team == "Blue") then
			local raw = 6.0
				+ st.Goals * 1.35
				+ st.Assists * 0.75
				+ math.min(st.Shots, 8) * 0.22
				+ math.min(st.Tackles, 6) * 0.35
				+ math.min(st.Touches, 25) * 0.04

			if includeResultBonus and winner ~= "Draw" then
				if st.Team == winner then
					raw += 0.45
				elseif st.Team == "Red" or st.Team == "Blue" then
					raw -= 0.20
				end
			end

			local rating = math.clamp(math.floor(raw * 10 + 0.5) / 10, 4.5, 10.0)
			table.insert(rows, {
				Name = if player.DisplayName ~= "" then player.DisplayName else player.Name,
				Team = st.Team,
				Goals = st.Goals,
				Assists = st.Assists,
				Shots = st.Shots,
				Tackles = st.Tackles,
				Touches = st.Touches,
				Rating = rating,
			})
		end
	end

	table.sort(rows, function(a: RatingRow, b: RatingRow): boolean
		if a.Rating ~= b.Rating then
			return a.Rating > b.Rating
		end
		if a.Goals ~= b.Goals then
			return a.Goals > b.Goals
		end
		return a.Name < b.Name
	end)

	local mvp = if #rows > 0 then rows[1] else nil
	return rows, mvp
end

function MatchManager:buildSummaryPayload(): { [string]: any }
	local isFulltime = (self.Phase == "Fulltime")
	local ratings, mvp = self:computePlayerRatings(isFulltime)

	local redShots, blueShots = 0, 0
	local redTackles, blueTackles = 0, 0
	local redTouches, blueTouches = 0, 0

	for _, r in ratings do
		if r.Team == "Red" then
			redShots += r.Shots
			redTackles += r.Tackles
			redTouches += r.Touches
		elseif r.Team == "Blue" then
			blueShots += r.Shots
			blueTackles += r.Tackles
			blueTouches += r.Touches
		end
	end

	local winnerText = "DRAW"
	if self.RedScore > self.BlueScore then
		winnerText = "RED WINS!"
	elseif self.BlueScore > self.RedScore then
		winnerText = "BLUE WINS!"
	end

	return {
		phase = self.Phase,
		half = self.Half,
		redScore = self.RedScore,
		blueScore = self.BlueScore,
		countdown = math.max(0, math.ceil(self.BreakRemaining)),
		winnerText = winnerText,
		goals = self.GoalLog,
		ratings = ratings,
		mvp = mvp,
		teamStats = {
			redShots = redShots,
			blueShots = blueShots,
			redTackles = redTackles,
			blueTackles = blueTackles,
			redTouches = redTouches,
			blueTouches = blueTouches,
		},
	}
end

function MatchManager:broadcastOverlay()
	self.MatchStateRemote:FireAllClients("Overlay", self:buildSummaryPayload())
end

function MatchManager:hideOverlay()
	self.MatchStateRemote:FireAllClients("HideOverlay", {
		phase = self.Phase,
		half = self.Half,
	})
end

function MatchManager:resetMatchStats(keepActiveTeams: boolean)
	self.RedScore = 0
	self.BlueScore = 0
	table.clear(self.GoalLog)
	self.Half = 1
	self.TimeRemaining = Config.Match.HalfDuration or 150
	self.BreakRemaining = 0

	for player, st in self.PlayerStats do
		st.Goals = 0
		st.Assists = 0
		st.Shots = 0
		st.Tackles = 0
		st.Touches = 0
		st.Participated = keepActiveTeams and (st.Team == "Red" or st.Team == "Blue")
		if player.Parent then
			player:SetAttribute("Goals", 0)
			player:SetAttribute("Assists", 0)
			player:SetAttribute("Touches", 0)
		end
	end
end

function MatchManager:startFirstHalf(onStartHalf: () -> ())
	self.Phase = "FirstHalf"
	self.Half = 1
	self.TimeRemaining = Config.Match.HalfDuration or 150
	workspace:SetAttribute("MatchPhase", self.Phase)
	workspace:SetAttribute("MatchFrozen", false)
	self:hideOverlay()
	onStartHalf()
end

function MatchManager:enterHalftime(onFreeze: () -> ())
	self.Phase = "Halftime"
	self.TimeRemaining = 0
	self.BreakRemaining = Config.Match.HalftimeDuration or 5.0
	self.LastOverlayBroadcast = os.clock()
	workspace:SetAttribute("MatchPhase", self.Phase)
	workspace:SetAttribute("MatchFrozen", true)
	onFreeze()
	self:broadcastOverlay()
end

function MatchManager:startSecondHalf(onSwapAndKickoff: () -> ())
	self.Phase = "SecondHalf"
	self.Half = 2
	self.TimeRemaining = Config.Match.HalfDuration or 150
	workspace:SetAttribute("MatchPhase", self.Phase)
	workspace:SetAttribute("MatchFrozen", false)
	self:hideOverlay()
	onSwapAndKickoff()
end

function MatchManager:enterFulltime(onFreeze: () -> ())
	self.Phase = "Fulltime"
	self.TimeRemaining = 0
	self.BreakRemaining = Config.Match.FulltimeDuration or 15.0
	self.LastOverlayBroadcast = os.clock()
	workspace:SetAttribute("MatchPhase", self.Phase)
	workspace:SetAttribute("MatchFrozen", true)
	onFreeze()
	self:broadcastOverlay()
end

function MatchManager:step(
	dt: number,
	activePitchCount: number,
	isReplayBusy: boolean,
	callbacks: {
		onFreeze: () -> (),
		onStartHalf: () -> (),
		onSwapSidesAndStartSecondHalf: () -> (),
		onNextMatchReset: () -> (),
	}
)
	if self.Phase == "Waiting" then
		if activePitchCount > 0 then
			self:resetMatchStats(true)
			self:startFirstHalf(callbacks.onStartHalf)
		end
		return
	end

	-- If everyone left the pitch to the lobby, cleanly pause & reset back to Waiting
	if activePitchCount == 0 and self.Phase ~= "Waiting" then
		self.Phase = "Waiting"
		self:resetMatchStats(false)
		workspace:SetAttribute("MatchPhase", self.Phase)
		workspace:SetAttribute("MatchFrozen", false)
		self:hideOverlay()
		callbacks.onNextMatchReset()
		return
	end

	if self.Phase == "FirstHalf" then
		if not isReplayBusy then
			self.TimeRemaining = math.max(0, self.TimeRemaining - dt)
			if self.TimeRemaining <= 0 then
				self:enterHalftime(callbacks.onFreeze)
			end
		end
	elseif self.Phase == "Halftime" then
		self.BreakRemaining = math.max(0, self.BreakRemaining - dt)
		local now = os.clock()
		if (now - self.LastOverlayBroadcast) >= 0.4 then
			self.LastOverlayBroadcast = now
			self:broadcastOverlay()
		end
		if self.BreakRemaining <= 0 then
			self:startSecondHalf(callbacks.onSwapSidesAndStartSecondHalf)
		end
	elseif self.Phase == "SecondHalf" then
		if not isReplayBusy then
			self.TimeRemaining = math.max(0, self.TimeRemaining - dt)
			if self.TimeRemaining <= 0 then
				self:enterFulltime(callbacks.onFreeze)
			end
		end
	elseif self.Phase == "Fulltime" then
		self.BreakRemaining = math.max(0, self.BreakRemaining - dt)
		local now = os.clock()
		if (now - self.LastOverlayBroadcast) >= 0.4 then
			self.LastOverlayBroadcast = now
			self:broadcastOverlay()
		end
		if self.BreakRemaining <= 0 then
			self:resetMatchStats(true)
			self:startFirstHalf(callbacks.onNextMatchReset)
		end
	end
end

return MatchManager
