--!strict
-- Authoritative goal detection (swept goal-line check so fast Power Shots never
-- tunnel), single-score lock, stadium scoreboard & floodlight/confetti goal VFX,
-- and clean handoff to MatchManager for side-aware Red/Blue scoring & replays.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local GoalManager = {}
GoalManager.__index = GoalManager

function GoalManager.new(
	pitchRefs: any,
	ballController: any,
	onGoalDetected: (goalEndSign: number) -> ()
)
	local self = setmetatable({}, GoalManager)
	self.PitchRefs = pitchRefs
	self.BallController = ballController
	self.OnGoalDetected = onGoalDetected

	self.GoalLock = false
	self.LastBallPos = if ballController.Ball then ballController.Ball.Position else Config.Ball.SpawnPos
	return self
end

function GoalManager:updateStadiumBoard(redScore: number, blueScore: number, timerText: string)
	if self.PitchRefs.ScoreTextLabel then
		self.PitchRefs.ScoreTextLabel.Text = string.format("RED %d  -  %d BLUE", redScore, blueScore)
	end
	if self.PitchRefs.TimerTextLabel then
		self.PitchRefs.TimerTextLabel.Text = timerText
	end
end

function GoalManager:triggerGoalVFX(goalEndSign: number, bannerText: string)
	local isAwayGoal = (goalEndSign < 0)
	local goalLights = if isAwayGoal then self.PitchRefs.AwayGoalLights else self.PitchRefs.HomeGoalLights
	local emitters = if isAwayGoal then self.PitchRefs.AwayGoalEmitters else self.PitchRefs.HomeGoalEmitters
	local floodlightLamps = self.PitchRefs.StadiumFloodlightLamps or {}
	local floodlightLights = self.PitchRefs.StadiumFloodlightLights or {}

	if emitters then
		for _, emitter in emitters do
			emitter:Emit(55)
		end
	end

	if self.PitchRefs.BannerTextLabel then
		self.PitchRefs.BannerTextLabel.Text = bannerText
		self.PitchRefs.BannerTextLabel.Visible = true
	end

	task.delay(0.38, function()
		if emitters then
			for _, emitter in emitters do
				emitter:Emit(35)
			end
		end
	end)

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

function GoalManager:resetTracking()
	self.GoalLock = false
	if self.BallController.Ball then
		self.LastBallPos = self.BallController.Ball.Position
	end
end

function GoalManager:step(_dt: number, canScore: boolean)
	local ball = self.BallController.Ball
	if not ball or not ball.Parent then
		return
	end

	local pos = ball.Position
	local prevPos = self.LastBallPos
	self.LastBallPos = pos

	if self.GoalLock or not canScore or self.BallController.Frozen then
		return
	end

	local r = Config.Ball.Radius
	local halfGoalW = (Config.Goal.Width * 0.5) - (r * 0.35)
	local maxGoalY = Config.Goal.Height - (r * 0.25)
	local maxDepth = Config.Goal.Depth + 4.5

	local insideWidth = math.abs(pos.X) <= halfGoalW
	local belowBar = pos.Y <= maxGoalY and pos.Y >= -0.5

	local awayLine = Config.Goal.AwayGoalZ - r * 0.65
	local inAwayGoal = pos.Z <= awayLine and pos.Z >= (Config.Goal.AwayGoalZ - maxDepth)
	local sweptAway = prevPos.Z > awayLine and pos.Z <= awayLine

	local homeLine = Config.Goal.HomeGoalZ + r * 0.65
	local inHomeGoal = pos.Z >= homeLine and pos.Z <= (Config.Goal.HomeGoalZ + maxDepth)
	local sweptHome = prevPos.Z < homeLine and pos.Z >= homeLine

	if insideWidth and belowBar and ((inAwayGoal or sweptAway) or (inHomeGoal or sweptHome)) then
		self.GoalLock = true
		self.BallController.ActiveShot = false
		self.BallController.ShotReported = true
		local goalEndSign = if (inAwayGoal or sweptAway) then -1 else 1
		if self.OnGoalDetected then
			self.OnGoalDetected(goalEndSign)
		end
		return
	end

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
