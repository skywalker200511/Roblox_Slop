--!strict
-- Server-side Goal Replay recorder, clip broadcaster, and 75% player skip voting.
-- Continuously captures a lightweight 20Hz rolling buffer of the ball, all
-- on-pitch players, and both Goalkeepers, tracks the exact shot strike point/time
-- and net impact frame to calculate football yardage (yds) and exact 3-phase
-- slow/0.75x/slow playback duration, sanitizes out any Celebrate animation so
-- replays strictly mirror actual match action (Task 19), supports holding the
-- finalized clip during the post-goal scorer celebration window (Task 20), and
-- skips immediately when >= 75% of active pitch players vote to skip.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ReplayTiming = require(ReplicatedStorage.Shared.ReplayTiming)

local ReplayManager = {}
ReplayManager.__index = ReplayManager

export type ActorSnapshot = {
	id: string,
	pos: Vector3,
	yaw: number,
	anim: string,
	animDir: number,
	isSprinting: boolean,
	team: string,
	isGK: boolean,
	speed: number,
}

export type FrameSnapshot = {
	t: number,
	ballPos: Vector3,
	ballVel: Vector3,
	actors: { ActorSnapshot },
}

export type GoalReplayMeta = {
	scoringTeam: string,
	scorerName: string,
	assistName: string?,
	isOwnGoal: boolean,
	goalEndSign: number,
	goalZ: number,
	redScore: number,
	blueScore: number,
	clockText: string,
	halfLabel: string,
	shotYards: number?,
}

local function extractFlatYaw(cf: CFrame): number
	local look = cf.LookVector
	return math.atan2(look.X, look.Z)
end

local function sanitizeReplayAnim(rawAnim: string?): string
	if typeof(rawAnim) ~= "string" or rawAnim == "" or rawAnim == "Celebrate" then
		return "Idle"
	end
	return rawAnim
end

function ReplayManager.new(replayRemote: RemoteEvent)
	local self = setmetatable({}, ReplayManager)

	self.ReplayRemote = replayRemote
	self.Buffer = {} :: { FrameSnapshot }
	self.SampleAccum = 0
	self.RecordClock = 0

	self.LastStrikeRecordTime = -1
	self.LastStrikePos = nil :: Vector3?
	self.GoalLineRecordTime = -1
	self.GoalLinePos = nil :: Vector3?

	self.IsCapturingPostGoal = false
	self.IsWaitingToStartPlayback = false
	self.PostGoalRemaining = 0
	self.ReplayStartNotBefore = 0
	self.PendingMeta = nil :: GoalReplayMeta?
	self.PendingOnComplete = nil :: (() -> ())?
	self.PendingOnCelebrationEnd = nil :: (() -> ())?

	self.IsPlayingReplay = false
	self.ReplayEndTime = 0
	self.OnReplayComplete = nil :: (() -> ())?
	self.SkipVotes = {} :: { [Player]: boolean }
	self.EligibleVoters = {} :: { Player }

	workspace:SetAttribute("ReplayPlaying", false)
	return self
end

function ReplayManager:isBusy(): boolean
	return self.IsPlayingReplay or self.IsCapturingPostGoal or self.IsWaitingToStartPlayback
end

function ReplayManager:clearBuffer()
	table.clear(self.Buffer)
	self.SampleAccum = 0
	self.RecordClock = 0
	self.LastStrikeRecordTime = -1
	self.LastStrikePos = nil
	self.GoalLineRecordTime = -1
	self.GoalLinePos = nil
end

function ReplayManager:markStrike(strikePos: Vector3)
	if self:isBusy() then
		return
	end
	self.LastStrikeRecordTime = self.RecordClock
	self.LastStrikePos = strikePos
end

-- Computes the current shot's horizontal distance in yards from the most recent
-- strike point (or velocity-impulse fallback) to the goal line entry point.
function ReplayManager:_resolveStrikePoint(goalLineT: number): (number, Vector3?)
	local buf = self.Buffer
	local count = #buf
	if count == 0 then
		return math.max(0, goalLineT - 0.5), self.LastStrikePos
	end

	local earliestT = buf[1].t
	if
		self.LastStrikePos ~= nil
		and self.LastStrikeRecordTime >= (earliestT - 0.1)
		and self.LastStrikeRecordTime <= (goalLineT - 0.02)
	then
		return math.max(earliestT, self.LastStrikeRecordTime), self.LastStrikePos
	end

	-- Fallback: locate the largest sudden ball velocity impulse before goal crossing
	local bestDelta = 0
	local bestT = math.max(earliestT, goalLineT - 0.6)
	local bestPos: Vector3 = buf[math.max(1, count - 1)].ballPos

	for i = 2, count do
		local fPrev = buf[i - 1]
		local fCur = buf[i]
		if fCur.t > goalLineT then
			break
		end
		local dv = (fCur.ballVel - fPrev.ballVel).Magnitude
		if dv > bestDelta then
			bestDelta = dv
			bestT = fCur.t
			bestPos = fCur.ballPos
		end
	end

	if bestDelta >= 12 then
		return bestT, bestPos
	end

	-- Final fallback for walk-ins / slow dribbles across the line
	local fallbackT = math.max(earliestT, goalLineT - 0.55)
	local fallbackPos = buf[1].ballPos
	for _, f in buf do
		if f.t >= fallbackT then
			fallbackPos = f.ballPos
			break
		end
	end
	return fallbackT, fallbackPos
end

function ReplayManager:computeCurrentShotYards(goalEndSign: number, goalEntryPos: Vector3): number
	local goalZ = if goalEndSign < 0 then Config.Goal.AwayGoalZ else Config.Goal.HomeGoalZ
	local halfW = Config.Goal.Width * 0.5
	local _, strikePos = self:_resolveStrikePoint(self.RecordClock)
	local origin = strikePos or goalEntryPos
	local clampedEntryX = math.clamp(goalEntryPos.X, -halfW, halfW)
	local flatDistStuds = Vector3.new(origin.X - clampedEntryX, 0, origin.Z - goalZ).Magnitude
	return ReplayTiming.studsToYards(flatDistStuds)
end

function ReplayManager:_captureFrame(ball: BasePart?, activePitchPlayers: { Player }, goalkeepers: { any })
	if not ball or not ball.Parent then
		return
	end

	local actors: { ActorSnapshot } = {}

	for _, player in activePitchPlayers do
		local char = player.Character
		local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		if char and root and root.Position.Y < 60 then
			table.insert(actors, {
				id = char.Name,
				pos = root.Position,
				yaw = extractFlatYaw(root.CFrame),
				anim = sanitizeReplayAnim(char:GetAttribute("AnimState") :: string?),
				animDir = (char:GetAttribute("AnimDir") :: number?) or 0,
				isSprinting = (char:GetAttribute("IsSprinting") :: boolean?) == true,
				team = (player:GetAttribute("TeamSide") :: string?) or "Blue",
				isGK = false,
				speed = (char:GetAttribute("MoveSpeed") :: number?) or 0,
			})
		end
	end

	for _, gk in goalkeepers do
		local model = gk.Model
		local root = gk.Root
		if model and model.Parent and root then
			table.insert(actors, {
				id = model.Name,
				pos = root.Position,
				yaw = extractFlatYaw(root.CFrame),
				anim = sanitizeReplayAnim(model:GetAttribute("AnimState") :: string?),
				animDir = (model:GetAttribute("AnimDir") :: number?) or 0,
				isSprinting = false,
				team = gk.DefendingTeam or "Blue",
				isGK = true,
				speed = (model:GetAttribute("MoveSpeed") :: number?) or 0,
			})
		end
	end

	table.insert(self.Buffer, {
		t = self.RecordClock,
		ballPos = ball.Position,
		ballVel = ball.AssemblyLinearVelocity,
		actors = actors,
	})

	local maxWindow = (Config.Match.ReplayBufferSeconds or 4.2) + (Config.Match.ReplayPostGoalSeconds or 1.1) + 0.5
	local minT = self.RecordClock - maxWindow
	while #self.Buffer > 2 and self.Buffer[1].t < minT do
		table.remove(self.Buffer, 1)
	end
end

function ReplayManager:beginGoalCapture(
	meta: GoalReplayMeta,
	goalBallPos: Vector3,
	onComplete: () -> (),
	minPlaybackDelay: number?,
	onCelebrationEnd: (() -> ())?
)
	if self:isBusy() then
		if onCelebrationEnd then
			onCelebrationEnd()
		end
		onComplete()
		return
	end
	self.IsCapturingPostGoal = true
	self.IsWaitingToStartPlayback = false
	self.PostGoalRemaining = Config.Match.ReplayPostGoalSeconds or 1.1
	self.ReplayStartNotBefore = os.clock() + math.max(0, minPlaybackDelay or 0)
	self.GoalLineRecordTime = self.RecordClock
	self.GoalLinePos = goalBallPos
	self.PendingMeta = meta
	self.PendingOnComplete = onComplete
	self.PendingOnCelebrationEnd = onCelebrationEnd
end

function ReplayManager:_countSkipVotes(activePitchPlayers: { Player }): (number, number)
	local total = 0
	local votes = 0
	for _, player in activePitchPlayers do
		if player.Parent then
			total += 1
			if self.SkipVotes[player] then
				votes += 1
			end
		end
	end
	return votes, total
end

function ReplayManager:_broadcastSkipProgress(activePitchPlayers: { Player })
	local votes, total = self:_countSkipVotes(activePitchPlayers)
	local threshold = Config.Match.ReplaySkipThreshold or 0.75
	local needed = math.max(1, math.ceil(total * threshold))
	self.ReplayRemote:FireAllClients("SkipProgress", {
		votes = votes,
		total = total,
		needed = needed,
		threshold = threshold,
	})
end

function ReplayManager:_detectNetImpactTime(
	clipFrames: { FrameSnapshot },
	goalLineT: number,
	goalZ: number
): number
	local rawDuration = clipFrames[#clipFrames].t
	local goalDepth = Config.Goal.Depth
	local halfW = Config.Goal.Width * 0.5

	local entrySpeed = 0
	for _, f in clipFrames do
		if f.t >= goalLineT then
			entrySpeed = f.ballVel.Magnitude
			break
		end
	end

	for _, f in clipFrames do
		if f.t >= goalLineT then
			local pastLine = math.abs(f.ballPos.Z - goalZ)
			local nearBackNet = pastLine >= (goalDepth * 0.62)
			local nearSideNet = math.abs(f.ballPos.X) >= (halfW - 1.8) and pastLine >= 2.0
			local slowedByNet = entrySpeed > 18 and f.ballVel.Magnitude <= (entrySpeed * 0.62) and (f.t - goalLineT) >= 0.08
			if nearBackNet or nearSideNet or slowedByNet then
				return math.clamp(f.t, goalLineT + 0.05, math.max(goalLineT + 0.05, rawDuration - 0.15))
			end
		end
	end

	return math.clamp(goalLineT + 0.18, goalLineT, math.max(goalLineT, rawDuration - 0.15))
end

function ReplayManager:_startPlayback(activePitchPlayers: { Player })
	local meta = self.PendingMeta
	local onComplete = self.PendingOnComplete
	local onCelebEnd = self.PendingOnCelebrationEnd
	local goalLineRecordT = self.GoalLineRecordTime
	local goalLinePos = self.GoalLinePos

	self.IsCapturingPostGoal = false
	self.IsWaitingToStartPlayback = false
	self.PendingMeta = nil
	self.PendingOnComplete = nil
	self.PendingOnCelebrationEnd = nil

	if onCelebEnd then
		onCelebEnd()
	end

	if not meta or #self.Buffer < 8 or #activePitchPlayers == 0 then
		self:clearBuffer()
		if onComplete then
			onComplete()
		end
		return
	end

	local effectiveGoalLineT = if goalLineRecordT > 0
		then goalLineRecordT
		else (self.Buffer[#self.Buffer].t - (Config.Match.ReplayPostGoalSeconds or 1.1))

	local strikeRecordT, strikePos = self:_resolveStrikePoint(effectiveGoalLineT)

	-- Trim excess dead buildup so the clip starts cleanly ~1.05s before the strike
	local preLead = Config.Match.ReplayPreStrikeLead or 1.05
	local trimStartT = strikeRecordT - preLead
	local startIdx = 1
	while startIdx < (#self.Buffer - 6) and self.Buffer[startIdx + 1].t <= trimStartT do
		startIdx += 1
	end

	local firstT = self.Buffer[startIdx].t
	local clipCount = #self.Buffer - startIdx + 1
	local clipFrames: { FrameSnapshot } = table.create(clipCount)
	for i = 1, clipCount do
		local src = self.Buffer[startIdx + i - 1]
		clipFrames[i] = {
			t = src.t - firstT,
			ballPos = src.ballPos,
			ballVel = src.ballVel,
			actors = src.actors,
		}
	end

	local rawDuration = clipFrames[clipCount].t
	local strikeT = math.clamp(strikeRecordT - firstT, 0.25, math.max(0.25, rawDuration - 0.5))
	local goalLineT = math.clamp(effectiveGoalLineT - firstT, strikeT + 0.10, math.max(strikeT + 0.10, rawDuration - 0.15))
	local netT = self:_detectNetImpactTime(clipFrames, goalLineT, meta.goalZ)

	-- Compute exact football yardage from strike point to goal-line entry
	local entryPos = goalLinePos or clipFrames[clipCount].ballPos
	local originPos = strikePos or clipFrames[1].ballPos
	local halfW = Config.Goal.Width * 0.5
	local clampedEntryX = math.clamp(entryPos.X, -halfW, halfW)
	local flatDistStuds = Vector3.new(originPos.X - clampedEntryX, 0, originPos.Z - meta.goalZ).Magnitude
	local shotYards = meta.shotYards or ReplayTiming.studsToYards(flatDistStuds)
	meta.shotYards = shotYards

	-- Integrate exact real-world playback duration matching the client's 3-phase speed curve
	local playbackDuration = ReplayTiming.computePlaybackDuration(rawDuration, strikeT, netT)

	self.IsPlayingReplay = true
	self.ReplayEndTime = os.clock() + playbackDuration
	self.OnReplayComplete = onComplete
	table.clear(self.SkipVotes)
	self.EligibleVoters = activePitchPlayers
	workspace:SetAttribute("ReplayPlaying", true)

	local threshold = Config.Match.ReplaySkipThreshold or 0.75
	local needed = math.max(1, math.ceil(#activePitchPlayers * threshold))

	self.ReplayRemote:FireAllClients("Start", {
		frames = clipFrames,
		rawDuration = rawDuration,
		playbackDuration = playbackDuration,
		strikeTime = strikeT,
		goalLineTime = goalLineT,
		netTime = netT,
		shotYards = shotYards,
		meta = meta,
		votes = 0,
		total = #activePitchPlayers,
		needed = needed,
		threshold = threshold,
	})
end

function ReplayManager:stopReplay()
	if not self:isBusy() then
		return
	end
	local cb = self.OnReplayComplete or self.PendingOnComplete
	local onCelebEnd = self.PendingOnCelebrationEnd
	self.IsPlayingReplay = false
	self.IsCapturingPostGoal = false
	self.IsWaitingToStartPlayback = false
	self.OnReplayComplete = nil
	self.PendingOnComplete = nil
	self.PendingOnCelebrationEnd = nil
	self.PendingMeta = nil
	table.clear(self.SkipVotes)
	self:clearBuffer()
	workspace:SetAttribute("ReplayPlaying", false)
	if onCelebEnd then
		onCelebEnd()
	end
	self.ReplayRemote:FireAllClients("Stop", {})
	if cb then
		cb()
	end
end

function ReplayManager:registerSkipVote(player: Player, activePitchPlayers: { Player })
	if not self.IsPlayingReplay then
		return
	end
	local isActive = false
	for _, p in activePitchPlayers do
		if p == player then
			isActive = true
			break
		end
	end
	if not isActive then
		return
	end

	if self.SkipVotes[player] then
		return
	end
	self.SkipVotes[player] = true

	local votes, total = self:_countSkipVotes(activePitchPlayers)
	local threshold = Config.Match.ReplaySkipThreshold or 0.75
	if total == 0 or (votes / total) >= threshold then
		self:stopReplay()
	else
		self:_broadcastSkipProgress(activePitchPlayers)
	end
end

function ReplayManager:handleVoterPoolChange(activePitchPlayers: { Player })
	if not self.IsPlayingReplay then
		return
	end
	local votes, total = self:_countSkipVotes(activePitchPlayers)
	local threshold = Config.Match.ReplaySkipThreshold or 0.75
	if total == 0 or (votes / total) >= threshold then
		self:stopReplay()
	else
		self:_broadcastSkipProgress(activePitchPlayers)
	end
end

function ReplayManager:step(
	dt: number,
	ball: BasePart?,
	activePitchPlayers: { Player },
	goalkeepers: { any },
	isRecordingAllowed: boolean
)
	if self.IsPlayingReplay then
		if os.clock() >= self.ReplayEndTime then
			self:stopReplay()
		end
		return
	end

	if self.IsWaitingToStartPlayback then
		if os.clock() >= self.ReplayStartNotBefore then
			self:_startPlayback(activePitchPlayers)
		end
		return
	end

	local sampleInterval = Config.Match.ReplaySampleInterval or 0.05

	if self.IsCapturingPostGoal then
		self.RecordClock += dt
		self.SampleAccum += dt
		if self.SampleAccum >= sampleInterval then
			self.SampleAccum = 0
			self:_captureFrame(ball, activePitchPlayers, goalkeepers)
		end

		self.PostGoalRemaining -= dt
		if self.PostGoalRemaining <= 0 then
			self.IsCapturingPostGoal = false
			if os.clock() >= self.ReplayStartNotBefore then
				self:_startPlayback(activePitchPlayers)
			else
				-- Hold finalized replay clip until the post-goal celebration window ends
				self.IsWaitingToStartPlayback = true
			end
		end
		return
	end

	if not isRecordingAllowed then
		return
	end

	self.RecordClock += dt
	self.SampleAccum += dt
	if self.SampleAccum >= sampleInterval then
		self.SampleAccum = 0
		self:_captureFrame(ball, activePitchPlayers, goalkeepers)
	end
end

return ReplayManager
