--!strict
-- Rocket League-style 3D Ball Landing Marker (Client):
-- Predicts the exact landing point of an airborne loose football using the
-- shared ShotPhysics aero/gravity model (including pitch-line wall rebounds and
-- invisible stadium roof rebounds) and projects a crisp ground target ring +
-- shrinking impact-timing ring flat on the turf.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local localPlayer = Players.LocalPlayer

local MARKER_SIZE = 7.4
local MARKER_Y = 0.07
local AIRBORNE_MIN_HEIGHT = 1.45 -- Height above resting ball radius before marker appears
local MAX_PREDICT_TIME = 4.6
local SIM_DT = 0.035
local RING_MAX_TIME = 2.2 -- Inner timing ring starts full at >= 2.2s and shrinks to center at 0s

-- Color progression as the ball nears touchdown
local COLOR_HIGH = Color3.fromRGB(76, 224, 255) -- Crisp cyan while high / far
local COLOR_MID = Color3.fromRGB(255, 212, 74) -- Gold as it drops into volley range
local COLOR_IMMINENT = Color3.fromRGB(132, 255, 142) -- Bright lime right before bounce

-- Build the flat turf-projected reticle part + SurfaceGui
local existing = Workspace:FindFirstChild("BallLandingMarker")
if existing then
	existing:Destroy()
end

local markerPart = Instance.new("Part")
markerPart.Name = "BallLandingMarker"
markerPart.Anchored = true
markerPart.CanCollide = false
markerPart.CanQuery = false
markerPart.CanTouch = false
markerPart.CastShadow = false
markerPart.Transparency = 1
markerPart.Size = Vector3.new(MARKER_SIZE, 0.08, MARKER_SIZE)
markerPart.CFrame = CFrame.new(0, -100, 0)
markerPart.Parent = Workspace

local surfaceGui = Instance.new("SurfaceGui")
surfaceGui.Name = "LandingReticleGui"
surfaceGui.Face = Enum.NormalId.Top
surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
surfaceGui.CanvasSize = Vector2.new(256, 256)
surfaceGui.LightInfluence = 0
surfaceGui.Brightness = 1.15
surfaceGui.AlwaysOnTop = false
surfaceGui.Enabled = false
surfaceGui.Parent = markerPart

local rootFrame = Instance.new("Frame")
rootFrame.Name = "Root"
rootFrame.Size = UDim2.fromScale(1, 1)
rootFrame.BackgroundTransparency = 1
rootFrame.Parent = surfaceGui

-- Subtle translucent turf disc so the ring stays readable on both light and dark grass stripes
local discFill = Instance.new("Frame")
discFill.Name = "DiscFill"
discFill.AnchorPoint = Vector2.new(0.5, 0.5)
discFill.Position = UDim2.fromScale(0.5, 0.5)
discFill.Size = UDim2.fromScale(0.86, 0.86)
discFill.BackgroundColor3 = COLOR_HIGH
discFill.BackgroundTransparency = 0.86
discFill.BorderSizePixel = 0
discFill.Parent = rootFrame
Instance.new("UICorner", discFill).CornerRadius = UDim.new(0.5, 0)

-- Crisp outer target ring
local outerRing = Instance.new("Frame")
outerRing.Name = "OuterRing"
outerRing.AnchorPoint = Vector2.new(0.5, 0.5)
outerRing.Position = UDim2.fromScale(0.5, 0.5)
outerRing.Size = UDim2.fromScale(0.88, 0.88)
outerRing.BackgroundTransparency = 1
outerRing.BorderSizePixel = 0
outerRing.Parent = rootFrame
Instance.new("UICorner", outerRing).CornerRadius = UDim.new(0.5, 0)

local outerStroke = Instance.new("UIStroke")
outerStroke.Color = Color3.fromRGB(246, 250, 255)
outerStroke.Thickness = 7
outerStroke.Transparency = 0.12
outerStroke.Parent = outerRing

-- Subtle 4-way cardinal tick marks on the outer ring
local tickSpecs = {
	{ pos = UDim2.fromScale(0.5, 0.08), size = UDim2.fromScale(0.035, 0.11) },
	{ pos = UDim2.fromScale(0.5, 0.92), size = UDim2.fromScale(0.035, 0.11) },
	{ pos = UDim2.fromScale(0.08, 0.5), size = UDim2.fromScale(0.11, 0.035) },
	{ pos = UDim2.fromScale(0.92, 0.5), size = UDim2.fromScale(0.11, 0.035) },
}
for idx, spec in tickSpecs do
	local tick = Instance.new("Frame")
	tick.Name = "Tick_" .. tostring(idx)
	tick.AnchorPoint = Vector2.new(0.5, 0.5)
	tick.Position = spec.pos
	tick.Size = spec.size
	tick.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	tick.BackgroundTransparency = 0.18
	tick.BorderSizePixel = 0
	tick.Parent = rootFrame
	Instance.new("UICorner", tick).CornerRadius = UDim.new(0.5, 0)
end

-- Shrinking inner countdown ring (contracts cleanly to the bullseye as ball lands)
local innerRing = Instance.new("Frame")
innerRing.Name = "InnerTimingRing"
innerRing.AnchorPoint = Vector2.new(0.5, 0.5)
innerRing.Position = UDim2.fromScale(0.5, 0.5)
innerRing.Size = UDim2.fromScale(0.82, 0.82)
innerRing.BackgroundTransparency = 1
innerRing.BorderSizePixel = 0
innerRing.Parent = rootFrame
Instance.new("UICorner", innerRing).CornerRadius = UDim.new(0.5, 0)

local innerStroke = Instance.new("UIStroke")
innerStroke.Color = COLOR_HIGH
innerStroke.Thickness = 6
innerStroke.Transparency = 0.08
innerStroke.Parent = innerRing

-- Center landing bullseye dot
local centerDot = Instance.new("Frame")
centerDot.Name = "CenterDot"
centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
centerDot.Position = UDim2.fromScale(0.5, 0.5)
centerDot.Size = UDim2.fromScale(0.14, 0.14)
centerDot.BackgroundColor3 = COLOR_HIGH
centerDot.BackgroundTransparency = 0.05
centerDot.BorderSizePixel = 0
centerDot.Parent = rootFrame
Instance.new("UICorner", centerDot).CornerRadius = UDim.new(0.5, 0)

local function isLocalOnPitch(): boolean
	if localPlayer:GetAttribute("InLobby") == true then
		return false
	end
	if localPlayer:GetAttribute("LockerRoomOpen") == true or localPlayer:GetAttribute("ShowpieceModalOpen") == true then
		return false
	end
	if
		Workspace:GetAttribute("ReplayPlaying") == true
		or Workspace:GetAttribute("MatchFrozen") == true
		or Workspace:GetAttribute("GoalCelebrationActive") == true
	then
		return false
	end
	local char = localPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if root and root.Position.Y >= 60 then
		return false
	end
	return true
end

-- Integrates the airborne football forward using the exact ShotPhysics aero/gravity
-- equations plus pitch-line wall & invisible roof rebounds to find touchdown (X, Z, tHit).
local function predictLandingPoint(ball: BasePart): (Vector3?, number)
	local r = Config.Ball.Radius
	local floorY = r + 0.02
	local halfW = Config.Pitch.Width * 0.5
	local halfL = Config.Pitch.Length * 0.5
	local limitX = halfW - r + 0.15
	local limitZ = halfL - r + 0.15
	local goalHalfW = Config.Goal.Width * 0.5
	local goalH = Config.Goal.Height
	local roofY = (Workspace:GetAttribute("StadiumRoofY") :: number?) or 92
	local maxBallY = roofY - r

	local pos = ball.Position
	local vel = ball.AssemblyLinearVelocity
	-- Recover curve spinY from replicated angular velocity (BallController applies spin.Y * 0.75)
	local rawSpinY = math.clamp(ball.AssemblyAngularVelocity.Y / 0.75, -55, 55)
	local spin = Vector3.new(0, rawSpinY, 0)

	local effGravity = Workspace.Gravity * Config.Ball.GravityScale
	local elapsed = 0
	local maxSteps = math.ceil(MAX_PREDICT_TIME / SIM_DT)

	for _ = 1, maxSteps do
		local prevPos = pos
		vel, spin = ShotPhysics.stepAero(vel, spin, false, SIM_DT)
		vel -= Vector3.new(0, effGravity * SIM_DT, 0)
		pos += vel * SIM_DT
		elapsed += SIM_DT

		-- Invisible stadium roof rebound
		if pos.Y > maxBallY then
			pos = Vector3.new(pos.X, maxBallY, pos.Z)
			if vel.Y > 0 then
				vel = Vector3.new(vel.X, -math.abs(vel.Y) * 0.76, vel.Z)
			end
		end

		-- Left / Right touchline rebounds
		if pos.X < -limitX then
			pos = Vector3.new(-limitX, pos.Y, pos.Z)
			vel = Vector3.new(math.abs(vel.X) * 0.72, vel.Y, vel.Z)
		elseif pos.X > limitX then
			pos = Vector3.new(limitX, pos.Y, pos.Z)
			vel = Vector3.new(-math.abs(vel.X) * 0.72, vel.Y, vel.Z)
		end

		-- Goal-line rebounds (leave goal mouth open)
		local inGoalOpening = (math.abs(pos.X) <= (goalHalfW - r * 0.35)) and (pos.Y <= (goalH - r * 0.25))
		if not inGoalOpening then
			if pos.Z < -limitZ then
				pos = Vector3.new(pos.X, pos.Y, -limitZ)
				vel = Vector3.new(vel.X, vel.Y, math.abs(vel.Z) * 0.72)
			elseif pos.Z > limitZ then
				pos = Vector3.new(pos.X, pos.Y, limitZ)
				vel = Vector3.new(vel.X, vel.Y, -math.abs(vel.Z) * 0.72)
			end
		end

		-- Touchdown intersection
		if pos.Y <= floorY and vel.Y <= 0 then
			local dy = prevPos.Y - pos.Y
			local frac = if dy > 0.0001 then math.clamp((prevPos.Y - floorY) / dy, 0, 1) else 1
			local hitPos = prevPos:Lerp(pos, frac)
			local hitTime = math.max(0, elapsed - SIM_DT * (1 - frac))
			return Vector3.new(hitPos.X, MARKER_Y, hitPos.Z), hitTime
		end
	end

	return Vector3.new(pos.X, MARKER_Y, pos.Z), elapsed
end

local cachedBall: BasePart? = nil
local smoothedPos: Vector3? = nil
local isVisible = false

local function hideMarker()
	if isVisible then
		isVisible = false
		surfaceGui.Enabled = false
		smoothedPos = nil
	end
end

RunService.RenderStepped:Connect(function(dt: number)
	if not isLocalOnPitch() then
		hideMarker()
		return
	end

	if not cachedBall or not cachedBall.Parent then
		local found = Workspace:FindFirstChild("Football")
		cachedBall = if found and found:IsA("BasePart") then found else nil
	end

	local ball = cachedBall
	if not ball or ball.Anchored or ball:GetAttribute("IsPossessed") == true then
		hideMarker()
		return
	end

	local pos = ball.Position
	local vel = ball.AssemblyLinearVelocity
	local r = Config.Ball.Radius
	local halfL = Config.Pitch.Length * 0.5

	-- Hide when ball is sitting inside a goal net or rolling along the turf
	if math.abs(pos.Z) > (halfL + 1.0) then
		hideMarker()
		return
	end

	local heightAboveTurf = pos.Y - r
	local isAirborne = (heightAboveTurf >= AIRBORNE_MIN_HEIGHT) or (heightAboveTurf >= 0.85 and vel.Y > 3.5)
	if not isAirborne then
		hideMarker()
		return
	end

	local landingPos, timeToLand = predictLandingPoint(ball)
	if not landingPos then
		hideMarker()
		return
	end

	local clampedDt = math.clamp(dt, 1 / 240, 0.05)
	if not smoothedPos or not isVisible then
		smoothedPos = landingPos
	else
		local alpha = 1 - math.exp(-28 * clampedDt)
		smoothedPos = smoothedPos:Lerp(landingPos, alpha)
	end

	local finalPos = smoothedPos :: Vector3
	markerPart.CFrame = CFrame.new(finalPos)

	-- Inner timing ring contracts cleanly from outer edge (0.84) down to bullseye (0.16)
	local timeAlpha = math.clamp(timeToLand / RING_MAX_TIME, 0, 1)
	local innerScale = 0.16 + 0.68 * timeAlpha
	innerRing.Size = UDim2.fromScale(innerScale, innerScale)

	-- Color ramps Cyan -> Gold -> Bright Lime right before touchdown
	local accentColor: Color3
	if timeToLand <= 0.40 then
		local u = math.clamp(timeToLand / 0.40, 0, 1)
		accentColor = COLOR_IMMINENT:Lerp(COLOR_MID, u)
	elseif timeToLand <= 1.15 then
		local u = math.clamp((timeToLand - 0.40) / 0.75, 0, 1)
		accentColor = COLOR_MID:Lerp(COLOR_HIGH, u)
	else
		accentColor = COLOR_HIGH
	end

	innerStroke.Color = accentColor
	centerDot.BackgroundColor3 = accentColor
	discFill.BackgroundColor3 = accentColor

	-- Gentle fade-in right above the threshold so small hops don't pop harshly
	local fadeAlpha = math.clamp((heightAboveTurf - 0.85) / 1.15, 0.25, 1)
	outerStroke.Transparency = 1 - (0.88 * fadeAlpha)
	innerStroke.Transparency = 1 - (0.92 * fadeAlpha)
	centerDot.BackgroundTransparency = 1 - (0.95 * fadeAlpha)
	discFill.BackgroundTransparency = 1 - (0.15 * fadeAlpha)

	if not isVisible then
		isVisible = true
		surfaceGui.Enabled = true
	end
end)
