--!strict
-- Authoritative 4-minute Match State Machine (2:00 real-time halves running on
-- an accelerated FIFA 90-minute clock: 2.67 real seconds per match minute = 22.5x,
-- counting up 00:00 -> 45:00 in 1ST half and 45:00 -> 90:00 in 2ND half):
-- - States: Waiting -> FirstHalf (2:00 / 00:00–45:00) -> Halftime (5s stats) ->
--   SecondHalf (2:00 / 45:00–90:00, swapped sides & GKs) -> Fulltime (final stats + MVP)
-- - Publishes smooth clock interpolation attributes (MatchClockBaseSeconds,
--   MatchClockBaseTime, MatchClockSpeed, MatchClockMaxSeconds) so client scoreboards
--   tick at 60 FPS with zero network spam
-- - Tracks per-player Goals, Assists, Passes, Shots, Tackles, Interceptions,
--   Touches, Goal Events log (with FIFA minute stamps like 23' & shot yardage),
--   live 1.0–10.0 Player Ratings, and Coin rewards.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)

local MatchManager = {}
MatchManager.__index = MatchManager

export type PlayerMatchStats = {
	Team: string, -- "Red" | "Blue" | "Lobby"
	Goals: number,
	Assists: number,
	Passes: number,
	Shots: number,
	Tackles: number,
	Interceptions: number,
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
	Passes: number,
	Shots: number,
	Tackles: number,
	Interceptions: number,
	Touches: number,
	Rating: number,
}

function MatchManager.new(
	matchStateRemote: RemoteEvent,
	onAwardCoins: ((player: Player, amount: number, reason: string) -> ())?
)
	local self = setmetatable({}, MatchManager)

	self.MatchStateRemote = matchStateRemote
	self.OnAwardCoins = onAwardCoins
	self.Phase = "Waiting" -- "Waiting" | "FirstHalf" | "Halftime" | "SecondHalf" | "Fulltime"
	self.Half = 1
	self.TimeRemaining = Config.Match.HalfDuration or 120
	self.BreakRemaining = 0

	self.RedScore = 0
	self.BlueScore = 0
	self.GoalLog = {} :: { GoalLogEntry }
	self.PlayerStats = {} :: { [Player]: PlayerMatchStats }
	self.LastOverlayBroadcast = 0
	self.LastClockSyncAt = 0
	self.WasClockPaused = true

	-- Live possession chain tracking for completed passes & interceptions
	self.LastTouchPlayer = nil :: Player?
	self.LastTouchTime = 0

	workspace:SetAttribute("MatchPhase", self.Phase)
	workspace:SetAttribute("MatchFrozen", false)
	self:_syncScoreAttributes(true)
	return self
end

function MatchManager:_awardCoins(player: Player?, amount: number, reason: string)
	if player and player.Parent and amount > 0 and self.OnAwardCoins then
		self.OnAwardCoins(player, amount, reason)
	end
end

function MatchManager:_getHalfDuration(): number
	return math.max(Config.Match.HalfDuration or 120, 1)
end

function MatchManager:_getHalfMatchSeconds(): number
	return (Config.Match.HalfMatchMinutes or 45) * 60
end

-- Real-to-FIFA clock multiplier: 2700 match-seconds / 120 real-seconds = 22.5x (~2.67 real sec per match min)
function MatchManager:getClockSpeedMultiplier(): number
	return self:_getHalfMatchSeconds() / self:_getHalfDuration()
end

-- Returns elapsed FIFA match seconds across the 90-minute match (0..2700 in 1ST, 2700..5400 in 2ND)
function MatchManager:getMatchSeconds(): number
	local halfDur = self:_getHalfDuration()
	local halfMatchSec = self:_getHalfMatchSeconds()

	if self.Phase == "Waiting" then
		return 0
	elseif self.Phase == "FirstHalf" then
		local frac = math.clamp(1 - (self.TimeRemaining / halfDur), 0, 1)
		return frac * halfMatchSec
	elseif self.Phase == "Halftime" then
		return halfMatchSec
	elseif self.Phase == "SecondHalf" then
		local frac = math.clamp(1 - (self.TimeRemaining / halfDur), 0, 1)
		return halfMatchSec + frac * halfMatchSec
	else
		return halfMatchSec * 2
	end
end

function MatchManager:_computeSingleRating(
	st: PlayerMatchStats,
	includeResultBonus: boolean,
	winner: string
): number
	local raw = 6.0
		+ st.Goals * 1.35
		+ st.Assists * 0.75
		+ math.min(st.Passes, 15) * 0.14
		+ math.min(st.Shots, 8) * 0.22
		+ math.min(st.Tackles, 6) * 0.35
		+ math.min(st.Interceptions, 6) * 0.25
		+ math.min(st.Touches, 25) * 0.04

	if includeResultBonus and winner ~= "Draw" then
		if st.Team == winner then
			raw += 0.45
		elseif st.Team == "Red" or st.Team == "Blue" then
			raw -= 0.20
		end
	end

	return math.clamp(math.floor(raw * 10 + 0.5) / 10, 4.5, 10.0)
end

function MatchManager:_syncPlayerAttributes(player: Player)
	if not player.Parent then
		return
	end
	local st = self.PlayerStats[player]
	if not st then
		return
	end

	local rating = self:_computeSingleRating(st, false, "Draw")
	player:SetAttribute("Goals", st.Goals)
	player:SetAttribute("Assists", st.Assists)
	player:SetAttribute("Passes", st.Passes)
	player:SetAttribute("Shots", st.Shots)
	player:SetAttribute("Tackles", st.Tackles)
	player:SetAttribute("Interceptions", st.Interceptions)
	player:SetAttribute("Touches", st.Touches)
	player:SetAttribute("MatchRating", rating)
end

function MatchManager:_syncScoreAttributes(isClockPaused: boolean?)
	local paused = if isClockPaused ~= nil then isClockPaused else (not self:isPlaying())
	local halfMatchSec = self:_getHalfMatchSeconds()
	local maxSec = if self.Phase == "FirstHalf" or self.Phase == "Halftime" or self.Phase == "Waiting"
		then halfMatchSec
		else (halfMatchSec * 2)
	local rate = if (self:isPlaying() and not paused) then self:getClockSpeedMultiplier() else 0

	workspace:SetAttribute("RedScore", self.RedScore)
	workspace:SetAttribute("BlueScore", self.BlueScore)
	workspace:SetAttribute("MatchHalfLabel", self:getHalfLabel())
	workspace:SetAttribute("MatchClockText", self:formatClock())
	workspace:SetAttribute("MatchClockBaseSeconds", self:getMatchSeconds())
	workspace:SetAttribute("MatchClockBaseTime", workspace:GetServerTimeNow())
	workspace:SetAttribute("MatchClockSpeed", rate)
	workspace:SetAttribute("MatchClockMaxSeconds", maxSec)
end

function MatchManager:ensurePlayer(player: Player): PlayerMatchStats
	local st = self.PlayerStats[player]
	if not st then
		st = {
			Team = "Lobby",
			Goals = 0,
			Assists = 0,
			Passes = 0,
			Shots = 0,
			Tackles = 0,
			Interceptions = 0,
			Touches = 0,
			Participated = false,
		}
		self.PlayerStats[player] = st
		player:SetAttribute("TeamSide", st.Team)
		player:SetAttribute("InLobby", true)
		self:_syncPlayerAttributes(player)
	end
	return st
end

function MatchManager:removePlayer(player: Player)
	if self.LastTouchPlayer == player then
		self.LastTouchPlayer = nil
		self.LastTouchTime = 0
	end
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
	self:_syncPlayerAttributes(player)
end

function MatchManager:recordTouch(player: Player)
	local st = self:ensurePlayer(player)
	local now = os.clock()

	-- Detect completed passes (teammate -> teammate) and interceptions (opponent -> player)
	local prev = self.LastTouchPlayer
	if prev ~= nil and prev ~= player and prev.Parent and (now - self.LastTouchTime) <= 8.0 then
		local prevSt = self.PlayerStats[prev]
		if prevSt and (st.Team == "Red" or st.Team == "Blue") then
			if prevSt.Team == st.Team then
				prevSt.Passes += 1
				self:_syncPlayerAttributes(prev)
			elseif prevSt.Team == "Red" or prevSt.Team == "Blue" then
				st.Interceptions += 1
			end
		end
	end

	self.LastTouchPlayer = player
	self.LastTouchTime = now

	st.Touches += 1
	st.Participated = true
	self:_syncPlayerAttributes(player)
end

function MatchManager:recordShot(player: Player)
	local st = self:ensurePlayer(player)
	st.Shots += 1
	st.Participated = true
	self:_syncPlayerAttributes(player)
end

function MatchManager:recordTackle(player: Player)
	local st = self:ensurePlayer(player)
	st.Tackles += 1
	st.Participated = true
	self:_syncPlayerAttributes(player)
	self:_awardCoins(player, CosmeticsConfig.CoinRewards.Tackle, "Tackle")
end

function MatchManager:getAttackingTeamForGoal(goalEndSign: number): string
	if self.Half == 1 then
		return if goalEndSign < 0 then "Red" else "Blue"
	else
		return if goalEndSign < 0 then "Blue" else "Red"
	end
end

function MatchManager:getDefendingTeamForGoal(goalEndSign: number): string
	if self.Half == 1 then
		return if goalEndSign < 0 then "Blue" else "Red"
	else
		return if goalEndSign < 0 then "Red" else "Blue"
	end
end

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

-- FIFA-style accelerated running clock: 00:00 -> 45:00 (1ST) -> 90:00 (2ND)
function MatchManager:formatClock(): string
	local totalSec = math.max(0, math.floor(self:getMatchSeconds()))
	local m = math.floor(totalSec / 60)
	local s = totalSec % 60
	return string.format("%02d:%02d", m, s)
end

-- FIFA-style match minute stamp for goal logs & replays (e.g. "23'", "78'")
function MatchManager:formatGoalMinute(): string
	local halfMins = Config.Match.HalfMatchMinutes or 45
	local totalSec = self:getMatchSeconds()
	local rawMin = math.floor(totalSec / 60) + 1
	local clamped = if self.Half == 1
		then math.clamp(rawMin, 1, halfMins)
		else math.clamp(rawMin, halfMins + 1, halfMins * 2)
	return string.format("%d'", clamped)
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

	self.LastTouchPlayer = nil
	self.LastTouchTime = 0

	local scorerName = if scoringTeam == "Red" then "RED SQUAD" else "BLUE SQUAD"
	local assistName: string? = nil
	local isOwnGoal = false

	if lastTouchPlayer and lastTouchPlayer.Parent then
		local st = self:ensurePlayer(lastTouchPlayer)
		local displayName = if lastTouchPlayer.DisplayName ~= "" then lastTouchPlayer.DisplayName else lastTouchPlayer.Name
		scorerName = displayName

		if st.Team == scoringTeam then
			st.Goals += 1
			self:_syncPlayerAttributes(lastTouchPlayer)
			self:_awardCoins(lastTouchPlayer, CosmeticsConfig.CoinRewards.Goal, "Goal")

			if prevTouchPlayer and prevTouchPlayer ~= lastTouchPlayer and prevTouchPlayer.Parent and prevTouchAge <= 8.0 then
				local pSt = self:ensurePlayer(prevTouchPlayer)
				if pSt.Team == scoringTeam then
					pSt.Assists += 1
					self:_syncPlayerAttributes(prevTouchPlayer)
					assistName = if prevTouchPlayer.DisplayName ~= "" then prevTouchPlayer.DisplayName else prevTouchPlayer.Name
					self:_awardCoins(prevTouchPlayer, CosmeticsConfig.CoinRewards.Assist, "Assist")
				end
			end
		else
			isOwnGoal = true
		end
	end

	-- Pause clock immediately on goal celebration / replay window
	self.WasClockPaused = true
	self:_syncScoreAttributes(true)

	local entry: GoalLogEntry = {
		ScoringTeam = scoringTeam,
		ScorerName = scorerName,
		AssistName = assistName,
		IsOwnGoal = isOwnGoal,
		ClockText = self:formatGoalMinute(),
		HalfLabel = self:getHalfLabel(),
		ShotYards = shotYards,
	}
	table.insert(self.GoalLog, entry)
	return entry
end

function MatchManager:computePlayerRatings(includeResultBonus: boolean): ({ RatingRow }, RatingRow?, Player?)
	local entries: { { row: RatingRow, player: Player } } = {}

	local winner = "Draw"
	if self.RedScore > self.BlueScore then
		winner = "Red"
	elseif self.BlueScore > self.RedScore then
		winner = "Blue"
	end

	for _, player in Players:GetPlayers() do
		local st = self.PlayerStats[player]
		if st and (st.Participated or st.Team == "Red" or st.Team == "Blue") then
			local rating = self:_computeSingleRating(st, includeResultBonus, winner)
			table.insert(entries, {
				player = player,
				row = {
					Name = if player.DisplayName ~= "" then player.DisplayName else player.Name,
					Team = st.Team,
					Goals = st.Goals,
					Assists = st.Assists,
					Passes = st.Passes,
					Shots = st.Shots,
					Tackles = st.Tackles,
					Interceptions = st.Interceptions,
					Touches = st.Touches,
					Rating = rating,
				},
			})
		end
	end

	table.sort(entries, function(a, b): boolean
		if a.row.Rating ~= b.row.Rating then
			return a.row.Rating > b.row.Rating
		end
		if a.row.Goals ~= b.row.Goals then
			return a.row.Goals > b.row.Goals
		end
		return a.row.Name < b.row.Name
	end)

	local rows: { RatingRow } = table.create(#entries)
	for i, e in entries do
		rows[i] = e.row
	end

	local mvpRow = if #entries > 0 then entries[1].row else nil
	local mvpPlayer = if #entries > 0 then entries[1].player else nil
	return rows, mvpRow, mvpPlayer
end

function MatchManager:buildSummaryPayload(): { [string]: any }
	local isFulltime = (self.Phase == "Fulltime")
	local ratings, mvp = self:computePlayerRatings(isFulltime)

	local redShots, blueShots = 0, 0
	local redPasses, bluePasses = 0, 0
	local redTackles, blueTackles = 0, 0
	local redTouches, blueTouches = 0, 0

	for _, r in ratings do
		if r.Team == "Red" then
			redShots += r.Shots
			redPasses += r.Passes
			redTackles += r.Tackles
			redTouches += r.Touches
		elseif r.Team == "Blue" then
			blueShots += r.Shots
			bluePasses += r.Passes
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
			redPasses = redPasses,
			bluePasses = bluePasses,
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
	self.TimeRemaining = self:_getHalfDuration()
	self.BreakRemaining = 0
	self.LastTouchPlayer = nil
	self.LastTouchTime = 0
	self.WasClockPaused = true

	for player, st in self.PlayerStats do
		st.Goals = 0
		st.Assists = 0
		st.Passes = 0
		st.Shots = 0
		st.Tackles = 0
		st.Interceptions = 0
		st.Touches = 0
		st.Participated = keepActiveTeams and (st.Team == "Red" or st.Team == "Blue")
		if player.Parent then
			self:_syncPlayerAttributes(player)
		end
	end

	self:_syncScoreAttributes(true)
end

function MatchManager:startFirstHalf(onStartHalf: () -> ())
	self.Phase = "FirstHalf"
	self.Half = 1
	self.TimeRemaining = self:_getHalfDuration()
	self.LastTouchPlayer = nil
	self.LastTouchTime = 0
	self.WasClockPaused = false
	self.LastClockSyncAt = os.clock()
	workspace:SetAttribute("MatchPhase", self.Phase)
	workspace:SetAttribute("MatchFrozen", false)
	self:_syncScoreAttributes(false)
	self:hideOverlay()
	onStartHalf()
end

function MatchManager:enterHalftime(onFreeze: () -> ())
	self.Phase = "Halftime"
	self.TimeRemaining = 0
	self.BreakRemaining = Config.Match.HalftimeDuration or 5.0
	self.LastOverlayBroadcast = os.clock()
	self.WasClockPaused = true
	workspace:SetAttribute("MatchPhase", self.Phase)
	workspace:SetAttribute("MatchFrozen", true)
	self:_syncScoreAttributes(true)
	onFreeze()
	self:broadcastOverlay()
end

function MatchManager:startSecondHalf(onSwapAndKickoff: () -> ())
	self.Phase = "SecondHalf"
	self.Half = 2
	self.TimeRemaining = self:_getHalfDuration()
	self.LastTouchPlayer = nil
	self.LastTouchTime = 0
	self.WasClockPaused = false
	self.LastClockSyncAt = os.clock()
	workspace:SetAttribute("MatchPhase", self.Phase)
	workspace:SetAttribute("MatchFrozen", false)
	self:_syncScoreAttributes(false)
	self:hideOverlay()
	onSwapAndKickoff()
end

function MatchManager:enterFulltime(onFreeze: () -> ())
	self.Phase = "Fulltime"
	self.TimeRemaining = 0
	self.BreakRemaining = Config.Match.FulltimeDuration or 15.0
	self.LastOverlayBroadcast = os.clock()
	self.WasClockPaused = true
	workspace:SetAttribute("MatchPhase", self.Phase)
	workspace:SetAttribute("MatchFrozen", true)
	self:_syncScoreAttributes(true)
	onFreeze()

	-- Award Match Completed (+20) to all participating players and MVP Bonus (+10) to top rating
	local _, _, mvpPlayer = self:computePlayerRatings(true)
	for _, player in Players:GetPlayers() do
		local st = self.PlayerStats[player]
		if st and (st.Participated or st.Team == "Red" or st.Team == "Blue") then
			self:_awardCoins(player, CosmeticsConfig.CoinRewards.MatchCompleted, "Match Completed")
		end
	end
	if mvpPlayer then
		self:_awardCoins(mvpPlayer, CosmeticsConfig.CoinRewards.MVPBonus, "Match MVP")
	end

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

	if activePitchCount == 0 and self.Phase ~= "Waiting" then
		self.Phase = "Waiting"
		self:resetMatchStats(false)
		workspace:SetAttribute("MatchPhase", self.Phase)
		workspace:SetAttribute("MatchFrozen", false)
		self:_syncScoreAttributes(true)
		self:hideOverlay()
		callbacks.onNextMatchReset()
		return
	end

	local now = os.clock()

	if self.Phase == "FirstHalf" then
		if isReplayBusy ~= self.WasClockPaused then
			self.WasClockPaused = isReplayBusy
			self.LastClockSyncAt = now
			self:_syncScoreAttributes(isReplayBusy)
		end

		if not isReplayBusy then
			self.TimeRemaining = math.max(0, self.TimeRemaining - dt)
			if (now - self.LastClockSyncAt) >= 0.5 then
				self.LastClockSyncAt = now
				self:_syncScoreAttributes(false)
			end
			if self.TimeRemaining <= 0 then
				self:enterHalftime(callbacks.onFreeze)
			end
		end
	elseif self.Phase == "Halftime" then
		self.BreakRemaining = math.max(0, self.BreakRemaining - dt)
		if (now - self.LastOverlayBroadcast) >= 0.4 then
			self.LastOverlayBroadcast = now
			self:broadcastOverlay()
		end
		if self.BreakRemaining <= 0 then
			self:startSecondHalf(callbacks.onSwapSidesAndStartSecondHalf)
		end
	elseif self.Phase == "SecondHalf" then
		if isReplayBusy ~= self.WasClockPaused then
			self.WasClockPaused = isReplayBusy
			self.LastClockSyncAt = now
			self:_syncScoreAttributes(isReplayBusy)
		end

		if not isReplayBusy then
			self.TimeRemaining = math.max(0, self.TimeRemaining - dt)
			if (now - self.LastClockSyncAt) >= 0.5 then
				self.LastClockSyncAt = now
				self:_syncScoreAttributes(false)
			end
			if self.TimeRemaining <= 0 then
				self:enterFulltime(callbacks.onFreeze)
			end
		end
	elseif self.Phase == "Fulltime" then
		self.BreakRemaining = math.max(0, self.BreakRemaining - dt)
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
