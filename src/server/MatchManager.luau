--!strict
-- Authoritative 4-minute Match State Machine (2:00 real-time halves running on
-- an accelerated FIFA 90-minute clock: 2.67 real seconds per match minute = 22.5x,
-- counting up 00:00 -> 45:00 in 1ST half and 45:00 -> 90:00 in 2ND half):
-- - States: Waiting -> FirstHalf (2:00 / 00:00–45:00) -> Halftime (5s stats) ->
--   SecondHalf (2:00 / 45:00–90:00, swapped sides & GKs) -> Fulltime (final stats + MVP)
-- - Balanced FIFA Rating Formula (starts at 6.0, clamped 1.0–10.0):
--     +0.1 Completed Pass | +0.1 Shot (Off Target) | +0.2 Shot On Target
--     +0.2 Tackle         | +0.5 Assist            | +1.0 Goal
--     -0.2 Possession Lost| -0.2 Bad Pass          | -0.7 Error Leading to Opp Goal
--     -1.0 Own Goal
-- - Replicates RatingEventSeq / RatingEventDelta / RatingEventReason attributes
--   on every rating change so client HUD triggers green/red rating wave VFX.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local MatchManager = {}
MatchManager.__index = MatchManager

export type PlayerMatchStats = {
	Team: string, -- "Red" | "Blue" | "Lobby"
	Goals: number,
	Assists: number,
	Passes: number,
	BadPasses: number,
	Shots: number,
	ShotsOnTarget: number,
	Tackles: number,
	Interceptions: number,
	PossessionLost: number,
	OwnGoals: number,
	ErrorsLeadingToGoal: number,
	Touches: number,
	RatingEventSeq: number,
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
	BadPasses: number,
	Shots: number,
	ShotsOnTarget: number,
	Tackles: number,
	Interceptions: number,
	PossessionLost: number,
	OwnGoals: number,
	ErrorsLeadingToGoal: number,
	Touches: number,
	Rating: number,
}

type KickRecord = {
	Player: Player,
	Team: string,
	Time: number,
	CountedAsShot: boolean,
	OnTarget: boolean,
}

local RATING_WEIGHTS = {
	Base = 6.0,
	Pass = 0.1,
	ShotOffTarget = 0.1,
	ShotOnTarget = 0.2,
	Tackle = 0.2,
	Assist = 0.5,
	Goal = 1.0,
	PossessionLost = -0.2,
	BadPass = -0.2,
	ErrorLeadingToGoal = -0.7,
	OwnGoal = -1.0,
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

	-- Live possession / pass / turnover tracking
	self.LastTouchPlayer = nil :: Player?
	self.LastTouchTime = 0
	self.LastKick = nil :: KickRecord?
	self.LastPossLostPlayer = nil :: Player?
	self.LastPossLostTime = 0
	self.LastErrorPlayer = nil :: Player?
	self.LastErrorTeam = ""
	self.LastErrorTime = 0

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

-- Balanced FIFA rating formula (1.0–10.0)
function MatchManager:_computeSingleRating(
	st: PlayerMatchStats,
	includeResultBonus: boolean,
	winner: string
): number
	local shotsOff = math.max(0, st.Shots - st.ShotsOnTarget)
	local raw = RATING_WEIGHTS.Base
		+ st.Passes * RATING_WEIGHTS.Pass
		+ shotsOff * RATING_WEIGHTS.ShotOffTarget
		+ st.ShotsOnTarget * RATING_WEIGHTS.ShotOnTarget
		+ st.Tackles * RATING_WEIGHTS.Tackle
		+ st.Assists * RATING_WEIGHTS.Assist
		+ st.Goals * RATING_WEIGHTS.Goal
		+ st.PossessionLost * RATING_WEIGHTS.PossessionLost
		+ st.BadPasses * RATING_WEIGHTS.BadPass
		+ st.ErrorsLeadingToGoal * RATING_WEIGHTS.ErrorLeadingToGoal
		+ st.OwnGoals * RATING_WEIGHTS.OwnGoal

	if includeResultBonus and winner ~= "Draw" then
		if st.Team == winner then
			raw += 0.3
		elseif st.Team == "Red" or st.Team == "Blue" then
			raw -= 0.2
		end
	end

	return math.clamp(math.floor(raw * 10 + 0.5) / 10, 1.0, 10.0)
end

function MatchManager:_syncPlayerAttributes(
	player: Player,
	ratingDelta: number?,
	ratingReason: string?
)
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
	player:SetAttribute("BadPasses", st.BadPasses)
	player:SetAttribute("Shots", st.Shots)
	player:SetAttribute("ShotsOnTarget", st.ShotsOnTarget)
	player:SetAttribute("Tackles", st.Tackles)
	player:SetAttribute("Interceptions", st.Interceptions)
	player:SetAttribute("PossessionLost", st.PossessionLost)
	player:SetAttribute("OwnGoals", st.OwnGoals)
	player:SetAttribute("ErrorsLeadingToGoal", st.ErrorsLeadingToGoal)
	player:SetAttribute("Touches", st.Touches)
	player:SetAttribute("MatchRating", rating)

	if ratingDelta ~= nil and math.abs(ratingDelta) >= 0.01 then
		st.RatingEventSeq += 1
		player:SetAttribute("RatingEventDelta", ratingDelta)
		player:SetAttribute("RatingEventReason", ratingReason or "")
		player:SetAttribute("RatingEventSeq", st.RatingEventSeq)
	end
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

-- Evaluates the current football trajectory right after a kick to classify
-- whether it is a Shot On Target, Off-Target Shot, or Pass/Clearance.
function MatchManager:_classifyKickTrajectory(teamSide: string): (boolean, boolean)
	if teamSide ~= "Red" and teamSide ~= "Blue" then
		return false, false
	end

	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	if not ball then
		return true, false
	end

	local origin = ball.Position
	local vel = ball.AssemblyLinearVelocity
	local attackSign = -self:getTeamDefendEndSign(teamSide) -- -1 = AwayGoal (-190), +1 = HomeGoal (+190)
	local goalZ = if attackSign < 0 then Config.Goal.AwayGoalZ else Config.Goal.HomeGoalZ

	local velTowardGoal = vel.Z * attackSign
	if velTowardGoal <= 4.0 then
		return false, false
	end

	local halfW = Config.Goal.Width * 0.5
	local goalH = Config.Goal.Height
	local rawSpinY = math.clamp(ball.AssemblyAngularVelocity.Y / 0.75, -55, 55)
	local points = ShotPhysics.sampleTrajectory(origin, vel, Vector3.new(0, rawSpinY, 0), 3.6, 36)

	for i = 1, #points - 1 do
		local p0 = points[i]
		local p1 = points[i + 1]
		local d0 = (goalZ - p0.Z) * attackSign
		local d1 = (goalZ - p1.Z) * attackSign
		if d0 >= 0 and d1 <= 0 then
			local span = math.max(d0 - d1, 0.001)
			local frac = math.clamp(d0 / span, 0, 1)
			local hitPos = p0:Lerp(p1, frac)
			local absX = math.abs(hitPos.X)

			if absX <= (halfW + 0.65) and hitPos.Y >= 0 and hitPos.Y <= (goalH + 0.65) then
				return true, true -- Shot On Target (+0.2)
			elseif absX <= (halfW + 24.0) and hitPos.Y <= (goalH + 16.0) then
				return true, false -- Shot Off Target (+0.1)
			end
			return false, false
		end
	end

	-- Close-range low shot that may roll slightly short due to turf drag
	local distToGoalZ = (goalZ - origin.Z) * attackSign
	if distToGoalZ > 0 and distToGoalZ <= 95 and velTowardGoal >= 18 then
		local tGoal = distToGoalZ / velTowardGoal
		local projX = math.abs(origin.X + vel.X * tGoal)
		if projX <= (halfW + 14.0) then
			return true, false
		end
	end

	return false, false
end

function MatchManager:ensurePlayer(player: Player): PlayerMatchStats
	local st = self.PlayerStats[player]
	if not st then
		st = {
			Team = "Lobby",
			Goals = 0,
			Assists = 0,
			Passes = 0,
			BadPasses = 0,
			Shots = 0,
			ShotsOnTarget = 0,
			Tackles = 0,
			Interceptions = 0,
			PossessionLost = 0,
			OwnGoals = 0,
			ErrorsLeadingToGoal = 0,
			Touches = 0,
			RatingEventSeq = 0,
			Participated = false,
		}
		self.PlayerStats[player] = st
		player:SetAttribute("TeamSide", st.Team)
		player:SetAttribute("InLobby", true)
		player:SetAttribute("RatingEventSeq", 0)
		player:SetAttribute("RatingEventDelta", 0)
		player:SetAttribute("RatingEventReason", "")
		self:_syncPlayerAttributes(player)
	end
	return st
end

function MatchManager:removePlayer(player: Player)
	if self.LastTouchPlayer == player then
		self.LastTouchPlayer = nil
		self.LastTouchTime = 0
	end
	if self.LastKick and self.LastKick.Player == player then
		self.LastKick = nil
	end
	if self.LastPossLostPlayer == player then
		self.LastPossLostPlayer = nil
	end
	if self.LastErrorPlayer == player then
		self.LastErrorPlayer = nil
		self.LastErrorTeam = ""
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

	local prev = self.LastTouchPlayer
	if prev ~= nil and prev ~= player and prev.Parent and (now - self.LastTouchTime) <= 7.5 then
		local prevSt = self.PlayerStats[prev]
		if prevSt and (st.Team == "Red" or st.Team == "Blue") and (prevSt.Team == "Red" or prevSt.Team == "Blue") then
			local kickRec = self.LastKick
			local prevKickedRecently = (kickRec ~= nil)
				and (kickRec.Player == prev)
				and ((now - kickRec.Time) <= 6.5)

			if prevSt.Team == st.Team then
				-- Completed pass to a teammate (+0.1)
				if prevKickedRecently and kickRec and kickRec.CountedAsShot and not kickRec.OnTarget then
					-- Reclassify a low/angled pass near goal from Shot -> Pass without double-awarding +0.1
					prevSt.Shots = math.max(0, prevSt.Shots - 1)
					prevSt.Passes += 1
					self:_syncPlayerAttributes(prev)
				else
					prevSt.Passes += 1
					self:_syncPlayerAttributes(prev, RATING_WEIGHTS.Pass, "PASS")
				end
				self.LastKick = nil
			else
				-- Ball changed from opposing team to this player
				st.Interceptions += 1
				if prevKickedRecently then
					-- Opposing player intercepted prev's pass/kick (don't penalize on-target shots blocked/deflected)
					if not (kickRec and kickRec.OnTarget) then
						prevSt.BadPasses += 1
						self:_syncPlayerAttributes(prev, RATING_WEIGHTS.BadPass, "BAD PASS")
						self.LastErrorPlayer = prev
						self.LastErrorTeam = prevSt.Team
						self.LastErrorTime = now
					end
					self.LastKick = nil
				else
					-- Prev lost possession while dribbling (guard against double-charging if recordTackle already fired)
					local alreadyCharged = (self.LastPossLostPlayer == prev) and ((now - self.LastPossLostTime) <= 1.2)
					if not alreadyCharged then
						prevSt.PossessionLost += 1
						self.LastPossLostPlayer = prev
						self.LastPossLostTime = now
						self:_syncPlayerAttributes(prev, RATING_WEIGHTS.PossessionLost, "POSS LOST")
						self.LastErrorPlayer = prev
						self.LastErrorTeam = prevSt.Team
						self.LastErrorTime = now
					end
				end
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
	local now = os.clock()
	st.Participated = true

	local isShot, isOnTarget = self:_classifyKickTrajectory(st.Team)
	self.LastKick = {
		Player = player,
		Team = st.Team,
		Time = now,
		CountedAsShot = isShot,
		OnTarget = isOnTarget,
	}

	if isOnTarget then
		st.Shots += 1
		st.ShotsOnTarget += 1
		self:_syncPlayerAttributes(player, RATING_WEIGHTS.ShotOnTarget, "ON TARGET")
	elseif isShot then
		st.Shots += 1
		self:_syncPlayerAttributes(player, RATING_WEIGHTS.ShotOffTarget, "SHOT")
	else
		-- Pass/clearance attempt: rating updates when received (+0.1 PASS) or intercepted (-0.2 BAD PASS)
		self:_syncPlayerAttributes(player)
	end
end

function MatchManager:recordTackle(player: Player)
	local st = self:ensurePlayer(player)
	local now = os.clock()
	st.Tackles += 1
	st.Participated = true
	self:_syncPlayerAttributes(player, RATING_WEIGHTS.Tackle, "TACKLE")
	self:_awardCoins(player, CosmeticsConfig.CoinRewards.Tackle, "Tackle")

	-- If an opposing player was actively holding/dribbling the ball, charge Possession Lost (-0.2)
	local prev = self.LastTouchPlayer
	if prev ~= nil and prev ~= player and prev.Parent and (now - self.LastTouchTime) <= 4.0 then
		local prevSt = self.PlayerStats[prev]
		if prevSt and prevSt.Team ~= st.Team and (prevSt.Team == "Red" or prevSt.Team == "Blue") then
			local prevKicked = (self.LastKick ~= nil)
				and (self.LastKick.Player == prev)
				and ((now - self.LastKick.Time) <= 0.45)
			local alreadyCharged = (self.LastPossLostPlayer == prev) and ((now - self.LastPossLostTime) <= 1.2)
			if not prevKicked and not alreadyCharged then
				prevSt.PossessionLost += 1
				self.LastPossLostPlayer = prev
				self.LastPossLostTime = now
				self:_syncPlayerAttributes(prev, RATING_WEIGHTS.PossessionLost, "POSS LOST")
				self.LastErrorPlayer = prev
				self.LastErrorTeam = prevSt.Team
				self.LastErrorTime = now
			end
		end
	end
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
	local now = os.clock()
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
			-- Legitimate Goal (+1.0)
			st.Goals += 1
			self:_syncPlayerAttributes(lastTouchPlayer, RATING_WEIGHTS.Goal, "GOAL")
			self:_awardCoins(lastTouchPlayer, CosmeticsConfig.CoinRewards.Goal, "Goal")

			local chargedErrorPlayer: Player? = nil
			if prevTouchPlayer and prevTouchPlayer ~= lastTouchPlayer and prevTouchPlayer.Parent and prevTouchAge <= 8.0 then
				local pSt = self:ensurePlayer(prevTouchPlayer)
				if pSt.Team == scoringTeam then
					-- Teammate Assist (+0.5)
					pSt.Assists += 1
					self:_syncPlayerAttributes(prevTouchPlayer, RATING_WEIGHTS.Assist, "ASSIST")
					assistName = if prevTouchPlayer.DisplayName ~= "" then prevTouchPlayer.DisplayName else prevTouchPlayer.Name
					self:_awardCoins(prevTouchPlayer, CosmeticsConfig.CoinRewards.Assist, "Assist")
				elseif pSt.Team == "Red" or pSt.Team == "Blue" then
					-- Pass / turnover directly assisted an opponent goal (-0.7)
					pSt.ErrorsLeadingToGoal += 1
					chargedErrorPlayer = prevTouchPlayer
					self:_syncPlayerAttributes(prevTouchPlayer, RATING_WEIGHTS.ErrorLeadingToGoal, "ERROR GOAL")
				end
			end

			-- Fallback: if a recent bad pass / turnover directly preceded this goal without another opponent touch
			if
				chargedErrorPlayer == nil
				and self.LastErrorPlayer ~= nil
				and self.LastErrorPlayer.Parent
				and self.LastErrorTeam ~= scoringTeam
				and (self.LastErrorTeam == "Red" or self.LastErrorTeam == "Blue")
				and (now - self.LastErrorTime) <= 7.0
			then
				local errSt = self.PlayerStats[self.LastErrorPlayer]
				if errSt then
					errSt.ErrorsLeadingToGoal += 1
					self:_syncPlayerAttributes(self.LastErrorPlayer, RATING_WEIGHTS.ErrorLeadingToGoal, "ERROR GOAL")
				end
			end
		else
			-- Own Goal (-1.0)
			isOwnGoal = true
			st.OwnGoals += 1
			self:_syncPlayerAttributes(lastTouchPlayer, RATING_WEIGHTS.OwnGoal, "OWN GOAL")
		end
	end

	self.LastTouchPlayer = nil
	self.LastTouchTime = 0
	self.LastKick = nil
	self.LastErrorPlayer = nil
	self.LastErrorTeam = ""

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
					BadPasses = st.BadPasses,
					Shots = st.Shots,
					ShotsOnTarget = st.ShotsOnTarget,
					Tackles = st.Tackles,
					Interceptions = st.Interceptions,
					PossessionLost = st.PossessionLost,
					OwnGoals = st.OwnGoals,
					ErrorsLeadingToGoal = st.ErrorsLeadingToGoal,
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
	self.LastKick = nil
	self.LastPossLostPlayer = nil
	self.LastPossLostTime = 0
	self.LastErrorPlayer = nil
	self.LastErrorTeam = ""
	self.LastErrorTime = 0
	self.WasClockPaused = true

	for player, st in self.PlayerStats do
		st.Goals = 0
		st.Assists = 0
		st.Passes = 0
		st.BadPasses = 0
		st.Shots = 0
		st.ShotsOnTarget = 0
		st.Tackles = 0
		st.Interceptions = 0
		st.PossessionLost = 0
		st.OwnGoals = 0
		st.ErrorsLeadingToGoal = 0
		st.Touches = 0
		st.RatingEventSeq = 0
		st.Participated = keepActiveTeams and (st.Team == "Red" or st.Team == "Blue")
		if player.Parent then
			player:SetAttribute("RatingEventSeq", 0)
			player:SetAttribute("RatingEventDelta", 0)
			player:SetAttribute("RatingEventReason", "")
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
	self.LastKick = nil
	self.LastErrorPlayer = nil
	self.LastErrorTeam = ""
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
	self.LastKick = nil
	self.LastErrorPlayer = nil
	self.LastErrorTeam = ""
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
