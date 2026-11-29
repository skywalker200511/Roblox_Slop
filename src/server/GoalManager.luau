--!strict
-- Authoritative goal detection (with swept goal-line check so fast Power Shots
-- never skip detection), single-score lock, scoreboard updates, stadium light
-- flashes + multi-cannon confetti celebration VFX, and automatic 3-second reset.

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
	local goalLights = if isAwayGoal then self.PitchRefs.AwayGoalLights else self.PitchRefs.HomeGoalLights
	local emitters = if isAwayGoal then self.PitchRefs.AwayGoalEmitters else self.PitchRefs.HomeGoalEmitters
	local floodlightLamps = self.PitchRefs.StadiumFloodlightLamps or {}
	local floodlightLights = self.PitchRefs.StadiumFloodlightLights or {}

	-- Initial confetti cannon burst across left, center, and right of the goal
	if emitters then
		for _, emitter in emitters do
			emitter:Emit(55)
		end
	end

	if self.PitchRefs.BannerTextLabel then
		self.PitchRefs.BannerTextLabel.Text = if isAwayGoal then "GOAL!" else "OWN GOAL!"
		self.PitchRefs.BannerTextLabel.Visible = true
	end

	-- Second confetti wave mid-celebration
	task.delay(0.38, function()
		if emitters then
			for _, emitter in emitters do
				emitter:Emit(35)
			end
		end
	end)

	-- Pulse goal lights + all 4 stadium corner floodlight towers
	local goldFlash = Color3.fromRGB(255, 224, 86)
	local whiteFlash = Color3.fromRGB(255, 255, 255)
	local restLampColor = Color3.fromRGB(252, 250, 240)

	task.spawn(function()
		for pulse = 1, 10 do
			local bright = (pulse % 2 == 1)
			for _, light in goalLights do
				light.Brightness = if bright then 12 else 2.0
			end
			for _, lamp in floodlightLamps do
				lamp.Material = if bright then Enum.Material.Neon else Enum.Material.SmoothPlastic
				lamp.Color = if bright then (if pulse % 4 == 1 then goldFlash else whiteFlash) else restLampColor
			end
			for _, tLight in floodlightLights do
				tLight.Brightness = if bright then 8 else 1.5
			end
			task.wait(0.24)
		end

		for _, light in goalLights do
			light.Brightness = 0
		end
		for _, lamp in floodlightLamps do
			lamp.Material = Enum.Material.SmoothPlastic
			lamp.Color = restLampColor
		end
		for _, tLight in floodlightLights do
			tLight.Brightness = 0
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

	local awayLine = Config.Goal.AwayGoalZ - r * 0.65
	local inAwayGoal = pos.Z <= awayLine and pos.Z >= (Config.Goal.AwayGoalZ - maxDepth)
	local sweptAway = prevPos.Z > awayLine and pos.Z <= awayLine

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

		task.delay(Config.Match.GoalResetDelay, function()
			if self.OnResetPlay then
				self.OnResetPlay()
			end
			self.LastBallPos = Config.Ball.SpawnPos
			self.GoalLock = false
		end)
		return
	end

	-- Silently clear active-shot tracking if shot goes past goal line outside the posts
	if self.BallController.ActiveShot and not self.BallController.ShotReported then
		local pastAway = pos.Z < (Config.Goal.AwayGoalZ - r - 1.2)
		local pastHome = pos.Z > (Config.Goal.HomeGoalZ + r + 1.2)
		if pastAway or pastHome then
			self.BallController.ShotReported = true
			self.BallController.ActiveShot = false
		end
	end
end

return GoalManager
