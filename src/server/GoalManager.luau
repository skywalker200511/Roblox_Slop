--!strict
-- Authoritative goal detection (ball must fully cross the goal line inside
-- posts and below crossbar), single-score lock, miss detection, scoreboard
-- updates, goal VFX, and automatic kickoff reset.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local GoalManager = {}
GoalManager.__index = GoalManager

function GoalManager.new(pitchRefs: any, ballController: any, goalkeeperController: any, onGoalScored: (string, number, number) -> (), onShotResult: (string, string?) -> (), onResetPlay: () -> ())
	local self = setmetatable({}, GoalManager)
	self.PitchRefs = pitchRefs
	self.BallController = ballController
	self.GoalkeeperController = goalkeeperController
	self.OnGoalScored = onGoalScored
	self.OnShotResult = onShotResult
	self.OnResetPlay = onResetPlay

	self.HomeScore = 0
	self.AwayScore = 0
	self.MatchElapsed = 0
	self.GoalLock = false

	self:updateStadiumBoard()
	return self
end

function GoalManager:formatTimer(): string
	local totalSec = math.floor(self.MatchElapsed)
	local mins = math.floor(totalSec / 60)
	local secs = totalSec % 60
	return string.format("%02d:%02d", mins, secs)
end

function GoalManager:updateStadiumBoard()
	if self.PitchRefs.ScoreTextLabel then
		self.PitchRefs.ScoreTextLabel.Text = string.format("HOME  %d  -  %d  AWAY", self.HomeScore, self.AwayScore)
	end
	if self.PitchRefs.TimerTextLabel then
		self.PitchRefs.TimerTextLabel.Text = self:formatTimer()
	end
end

function GoalManager:_triggerGoalVFX(isAwayGoal: boolean)
	local lights = if isAwayGoal then self.PitchRefs.AwayGoalLights else self.PitchRefs.HomeGoalLights
	local emitter = if isAwayGoal then self.PitchRefs.AwayGoalEmitter else self.PitchRefs.HomeGoalEmitter

	if emitter then
		emitter:Emit(65)
	end
	if self.PitchRefs.BannerTextLabel then
		self.PitchRefs.BannerTextLabel.Visible = true
	end

	task.spawn(function()
		for pulse = 1, 5 do
			for _, light in lights do
				light.Brightness = if pulse % 2 == 1 then 6 else 1.5
			end
			task.wait(0.24)
		end
		for _, light in lights do
			light.Brightness = 0
		end
		if self.PitchRefs.BannerTextLabel then
			self.PitchRefs.BannerTextLabel.Visible = false
		end
	end)
end

function GoalManager:step(dt: number)
	self.MatchElapsed += dt
	self:updateStadiumBoard()

	if self.GoalLock then
		return
	end

	local ball = self.BallController.Ball
	if not ball or not ball.Parent then
		return
	end

	local pos = ball.Position
	local r = Config.Ball.Radius
	local halfGoalW = (Config.Goal.Width / 2) - 0.45
	local maxGoalY = Config.Goal.Height - 0.45

	local insideWidth = math.abs(pos.X) <= halfGoalW
	local belowBar = pos.Y <= maxGoalY and pos.Y >= 0

	-- Away Goal (Z = -120): Player's primary attack target -> increments Home score
	local fullyPastAwayLine = pos.Z <= (Config.Goal.AwayGoalZ - r)
	-- Home Goal (Z = +120): Own end -> increments Away score
	local fullyPastHomeLine = pos.Z >= (Config.Goal.HomeGoalZ + r)

	if insideWidth and belowBar and (fullyPastAwayLine or fullyPastHomeLine) then
		self.GoalLock = true
		self.BallController.ActiveShot = false
		self.BallController.ShotReported = true

		local scoringSide = if fullyPastAwayLine then "Home" else "Away"
		if scoringSide == "Home" then
			self.HomeScore += 1
		else
			self.AwayScore += 1
		end

		self:updateStadiumBoard()
		self:_triggerGoalVFX(fullyPastAwayLine)

		if self.OnGoalScored then
			self.OnGoalScored(scoringSide, self.HomeScore, self.AwayScore)
		end

		task.delay(Config.Match.GoalResetDelay, function()
			if self.OnResetPlay then
				self.OnResetPlay()
			end
			self.GoalLock = false
		end)
		return
	end

	-- Detect clean MISS / WIDE when an active shot passes behind the goal line outside the goal frame
	if self.BallController.ActiveShot and not self.BallController.ShotReported then
		local pastAway = pos.Z < (Config.Goal.AwayGoalZ - r - 1.0)
		local pastHome = pos.Z > (Config.Goal.HomeGoalZ + r + 1.0)
		if pastAway or pastHome then
			self.BallController.ShotReported = true
			self.BallController.ActiveShot = false
			local msg = if pos.Y > maxGoalY and insideWidth then "OVER THE BAR!" else "WIDE / MISS"
			if self.OnShotResult then
				self.OnShotResult(msg, "Miss")
			end
		end
	end
end

return GoalManager
