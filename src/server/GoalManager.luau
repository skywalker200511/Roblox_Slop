--!strict
-- Authoritative goal detection (with swept goal-line check so fast Power Shots
-- never skip detection), single-score lock, miss detection, scoreboard updates,
-- goal VFX, and automatic 3-second reset back to the center of the pitch.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local GoalManager = {}
GoalManager.__index = GoalManager

function GoalManager.new(
	pitchRefs: any,
	ballController: any,
	goalkeeperController: any,
	onGoalScored: (string, number, number) -> (),
	onShotResult: (string, string?) -> (),
	onResetPlay: () -> ()
)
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
	self.LastBallPos = Config.Ball.SpawnPos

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
		for pulse = 1, 6 do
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

	local ball = self.BallController.Ball
	if not ball or not ball.Parent then
		return
	end

	local pos = ball.Position
	local prevPos = self.LastBallPos
	self.LastBallPos = pos

	if self.GoalLock then
		return
	end

	local r = Config.Ball.Radius
	local halfGoalW = (Config.Goal.Width / 2) - 0.35
	local maxGoalY = Config.Goal.Height - 0.35
	local maxDepth = Config.Goal.Depth + 4.5

	local insideWidth = math.abs(pos.X) <= halfGoalW
	local belowBar = pos.Y <= maxGoalY and pos.Y >= -0.5

	-- Away Goal (Z = -190): Primary target -> increments Home score
	local awayLine = Config.Goal.AwayGoalZ - r * 0.65
	local inAwayGoal = pos.Z <= awayLine and pos.Z >= (Config.Goal.AwayGoalZ - maxDepth)
	local sweptAway = prevPos.Z > awayLine and pos.Z <= awayLine

	-- Home Goal (Z = +190): Own end -> increments Away score
	local homeLine = Config.Goal.HomeGoalZ + r * 0.65
	local inHomeGoal = pos.Z >= homeLine and pos.Z <= (Config.Goal.HomeGoalZ + maxDepth)
	local sweptHome = prevPos.Z < homeLine and pos.Z >= homeLine

	if insideWidth and belowBar and (inAwayGoal or sweptAway or inHomeGoal or sweptHome) then
		self.GoalLock = true
		self.BallController.ActiveShot = false
		self.BallController.ShotReported = true

		local isAwayGoal = inAwayGoal or sweptAway
		local scoringSide = if isAwayGoal then "Home" else "Away"
		if scoringSide == "Home" then
			self.HomeScore += 1
		else
			self.AwayScore += 1
		end

		self:updateStadiumBoard()
		self:_triggerGoalVFX(isAwayGoal)

		if self.OnGoalScored then
			self.OnGoalScored(scoringSide, self.HomeScore, self.AwayScore)
		end

		-- Auto-reset the entire scene cleanly to the middle after GoalResetDelay (3.0s)
		task.delay(Config.Match.GoalResetDelay, function()
			if self.OnResetPlay then
				self.OnResetPlay()
			end
			self.LastBallPos = Config.Ball.SpawnPos
			self.GoalLock = false
		end)
		return
	end

	-- Detect clean MISS / WIDE when an active shot passes behind the goal line outside the goal frame
	if self.BallController.ActiveShot and not self.BallController.ShotReported then
		local pastAway = pos.Z < (Config.Goal.AwayGoalZ - r - 1.2)
		local pastHome = pos.Z > (Config.Goal.HomeGoalZ + r + 1.2)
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
