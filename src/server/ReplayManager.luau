--!strict
-- Server-side Goal Replay recorder, clip broadcaster, and 75% player skip voting.
-- Continuously captures a lightweight 20Hz rolling buffer of the ball, all
-- on-pitch players, and both Goalkeepers (~4.2s pre-goal + ~1.1s post-goal),
-- plays the cinematic replay for on-pitch players, and immediately skips when
-- >= 75% of active pitch players vote to skip.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local ReplayManager = {}
ReplayManager.__index = ReplayManager

export type ActorSnapshot = {
	id: string,
	pos: Vector3,
	yaw: number,
	anim: string,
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
}

local function extractFlatYaw(cf: CFrame): number
	local look = cf.LookVector
	return math.atan2(look.X, look.Z)
end

function ReplayManager.new(replayRemote: RemoteEvent)
	local self = setmetatable({}, ReplayManager)

	self.ReplayRemote = replayRemote
	self.Buffer = {} :: { FrameSnapshot }
	self.SampleAccum = 0
	self.RecordClock = 0

	self.IsCapturingPostGoal = false
	self.PostGoalRemaining = 0
	self.PendingMeta = nil :: GoalReplayMeta?
	self.PendingOnComplete = nil :: (() -> ())?

	self.IsPlayingReplay = false
	self.ReplayEndTime = 0
	self.OnReplayComplete = nil :: (() -> ())?
	self.SkipVotes = {} :: { [Player]: boolean }
	self.EligibleVoters = {} :: { Player }

	return self
end

function ReplayManager:clearBuffer()
	table.clear(self.Buffer)
	self.SampleAccum = 0
	self.RecordClock = 0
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
				anim = (char:GetAttribute("AnimState") :: string?) or "Idle",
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
				anim = (model:GetAttribute("AnimState") :: string?) or "Idle",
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

function ReplayManager:beginGoalCapture(meta: GoalReplayMeta, onComplete: () -> ())
	if self.IsPlayingReplay or self.IsCapturingPostGoal then
		onComplete()
		return
	end
	self.IsCapturingPostGoal = true
	self.PostGoalRemaining = Config.Match.ReplayPostGoalSeconds or 1.1
	self.PendingMeta = meta
	self.PendingOnComplete = onComplete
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

function ReplayManager:_startPlayback(activePitchPlayers: { Player })
	local meta = self.PendingMeta
	local onComplete = self.PendingOnComplete
	self.IsCapturingPostGoal = false
	self.PendingMeta = nil
	self.PendingOnComplete = nil

	if not meta or #self.Buffer < 8 or #activePitchPlayers == 0 then
		self:clearBuffer()
		if onComplete then
			onComplete()
		end
		return
	end

	-- Normalize frame timestamps so frame[1].t == 0
	local firstT = self.Buffer[1].t
	local clipFrames: { FrameSnapshot } = table.create(#self.Buffer)
	for i, frame in self.Buffer do
		clipFrames[i] = {
			t = frame.t - firstT,
			ballPos = frame.ballPos,
			ballVel = frame.ballVel,
			actors = frame.actors,
		}
	end

	local rawDuration = clipFrames[#clipFrames].t
	-- Slow-motion stretches the final ~1.8s of the clip by ~2.1x, so add ~1.9s playback headroom
	local playbackDuration = math.clamp(rawDuration + 1.9, 3.8, 7.6)

	self.IsPlayingReplay = true
	self.ReplayEndTime = os.clock() + playbackDuration
	self.OnReplayComplete = onComplete
	table.clear(self.SkipVotes)
	self.EligibleVoters = activePitchPlayers

	local threshold = Config.Match.ReplaySkipThreshold or 0.75
	local needed = math.max(1, math.ceil(#activePitchPlayers * threshold))

	self.ReplayRemote:FireAllClients("Start", {
		frames = clipFrames,
		rawDuration = rawDuration,
		playbackDuration = playbackDuration,
		meta = meta,
		votes = 0,
		total = #activePitchPlayers,
		needed = needed,
		threshold = threshold,
	})
end

function ReplayManager:stopReplay()
	if not self.IsPlayingReplay and not self.IsCapturingPostGoal then
		return
	end
	local cb = self.OnReplayComplete or self.PendingOnComplete
	self.IsPlayingReplay = false
	self.IsCapturingPostGoal = false
	self.OnReplayComplete = nil
	self.PendingOnComplete = nil
	self.PendingMeta = nil
	table.clear(self.SkipVotes)
	self:clearBuffer()
	self.ReplayRemote:FireAllClients("Stop", {})
	if cb then
		cb()
	end
end

function ReplayManager:registerSkipVote(player: Player, activePitchPlayers: { Player })
	if not self.IsPlayingReplay then
		return
	end
	-- Only on-pitch players can vote to skip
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
			self:_startPlayback(activePitchPlayers)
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
