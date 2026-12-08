--!strict
-- Server-authoritative football physics, textured Leather 32-panel ball design,
-- smooth live-server replication via continuous VectorForce aerodynamics &
-- Magnus curve (eliminating 60Hz AssemblyLinearVelocity network stutter),
-- latency-compensated shots / knock-ons / flick-ups, fast client-assisted ball
-- claims, height-aware Foot / Knee / Chest trapping, dual-GK possession,
-- anti-tunneling pitch-line rebounds, and soft goal-net twine damping.

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local BallController = {}
BallController.__index = BallController

local STANDING_ROOT_Y = 3.625

-- Builds classic 32-panel black-and-white football surface around the sphere
local function build32PanelSurface(ball: Part)
	local r = Config.Ball.Radius
	local phi = (1 + math.sqrt(5)) / 2

	local rawVerts = {
		Vector3.new(0, 1, phi),
		Vector3.new(0, -1, phi),
		Vector3.new(0, 1, -phi),
		Vector3.new(0, -1, -phi),
		Vector3.new(1, phi, 0),
		Vector3.new(-1, phi, 0),
		Vector3.new(1, -phi, 0),
		Vector3.new(-1, -phi, 0),
		Vector3.new(phi, 0, 1),
		Vector3.new(-phi, 0, 1),
		Vector3.new(phi, 0, -1),
		Vector3.new(-phi, 0, -1),
	}

	local verts: { Vector3 } = table.create(12)
	for i, v in rawVerts do
		verts[i] = v.Unit
	end

	local capOffset = r * 0.235
	local capRadius = r * 0.78
	for i, dir in verts do
		local cap = Instance.new("Part")
		cap.Name = "Pentagon_" .. tostring(i)
		cap.Shape = Enum.PartType.Ball
		cap.Size = Vector3.new(capRadius * 2, capRadius * 2, capRadius * 2)
		cap.Color = Color3.fromRGB(24, 28, 34)
		cap.Material = Enum.Material.Leather
		cap.CanCollide = false
		cap.CanQuery = false
		cap.CanTouch = false
		cap.CastShadow = false
		cap.Massless = true
		cap.CollisionGroup = "Ball"
		cap.CFrame = ball.CFrame * CFrame.new(dir * capOffset)
		cap.Parent = ball

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = ball
		weld.Part1 = cap
		weld.Parent = cap
	end

	local seamIndex = 0
	for i = 1, 12 do
		for j = i + 1, 12 do
			local chord = (verts[i] - verts[j]).Magnitude
			if chord < 1.2 then
				seamIndex += 1
				local midDir = (verts[i] + verts[j]).Unit
				local tangent = (verts[j] - verts[i]).Unit
				local seamLen = r * 0.56
				local seamPos = midDir * (r - 0.01)

				local seam = Instance.new("Part")
				seam.Name = "Seam_" .. tostring(seamIndex)
				seam.Size = Vector3.new(0.055, 0.055, seamLen)
				seam.Color = Color3.fromRGB(52, 58, 66)
				seam.Material = Enum.Material.SmoothPlastic
				seam.CanCollide = false
				seam.CanQuery = false
				seam.CanTouch = false
				seam.CastShadow = false
				seam.Massless = true
				seam.CollisionGroup = "Ball"
				seam.CFrame = ball.CFrame * CFrame.lookAt(seamPos, seamPos + tangent, midDir)
				seam.Parent = ball

				local weld = Instance.new("WeldConstraint")
				weld.Part0 = ball
				weld.Part1 = seam
				weld.Parent = seam
			end
		end
	end
end

-- Computes continuous aerodynamic + Magnus + goal-net damping force so Roblox's
-- 240Hz solver and client network interpolator glide smoothly with ZERO stutter.
local function computeAeroAndNetForce(
	pos: Vector3,
	vel: Vector3,
	spin: Vector3,
	isGrounded: boolean,
	mass: number
): Vector3
	local totalAccel = Vector3.zero

	-- 1. Magnus curve acceleration (identical math to ShotPhysics.stepAero)
	if math.abs(spin.Y) > 0.3 and vel.Magnitude > 2.5 then
		local magnusMult = if isGrounded then (Config.Ball.GroundMagnusMultiplier or 1.75) else 1.0
		local magnusAccel = spin:Cross(vel) * (Config.Ball.MagnusStrength * magnusMult * 0.025)
		totalAccel += Vector3.new(magnusAccel.X, math.clamp(magnusAccel.Y, -6, 6), magnusAccel.Z)
	end

	-- 2. Horizontal & vertical aerodynamic / turf drag
	local drag = if isGrounded then Config.Ball.GroundDrag else Config.Ball.AirDrag
	local dragY = if isGrounded then 0 else (-vel.Y * 0.04)
	totalAccel += Vector3.new(-vel.X * drag, dragY, -vel.Z * drag)

	-- 3. Soft braided-twine damping when ball pushes into either goal net
	local halfW = Config.Goal.Width * 0.5
	local height = Config.Goal.Height
	local depth = Config.Goal.Depth

	local inAway = pos.Z < Config.Goal.AwayGoalZ
		and pos.Z > (Config.Goal.AwayGoalZ - depth - 3.5)
		and math.abs(pos.X) <= (halfW + 2.2)
		and pos.Y <= (height + 1.8)
	local inHome = pos.Z > Config.Goal.HomeGoalZ
		and pos.Z < (Config.Goal.HomeGoalZ + depth + 3.5)
		and math.abs(pos.X) <= (halfW + 2.2)
		and pos.Y <= (height + 1.8)

	if inAway or inHome then
		local goalZ = if inAway then Config.Goal.AwayGoalZ else Config.Goal.HomeGoalZ
		local distPastLine = math.abs(pos.Z - goalZ)
		local nearBack = distPastLine >= (depth - 2.0)
		local nearSide = math.abs(pos.X) >= (halfW - 1.4)
		local nearTop = pos.Y >= (height - 1.4)
		if nearBack or nearSide or nearTop then
			totalAccel += Vector3.new(-vel.X * 7.5, -math.max(vel.Y, 0) * 7.5, -vel.Z * 7.5)
		end
	end

	return totalAccel * mass
end

-- Anti-tunneling pitch-line rebound safety: keeps the ball strictly inside the actual
-- pitch lines while leaving both goal mouths completely open for scoring.
local function enforcePitchLineBounds(ball: Part, pos: Vector3, vel: Vector3): (Vector3, Vector3, boolean)
	local r = Config.Ball.Radius
	local limitX = (Config.Pitch.Width / 2) - r + 0.15
	local limitZ = (Config.Pitch.Length / 2) - r + 0.15
	local goalHalfW = Config.Goal.Width / 2
	local goalH = Config.Goal.Height

	local newPos = pos
	local newVel = vel
	local bounced = false

	if newPos.X < -limitX then
		newPos = Vector3.new(-limitX, newPos.Y, newPos.Z)
		newVel = Vector3.new(math.abs(newVel.X) * 0.72, newVel.Y, newVel.Z)
		bounced = true
	elseif newPos.X > limitX then
		newPos = Vector3.new(limitX, newPos.Y, newPos.Z)
		newVel = Vector3.new(-math.abs(newVel.X) * 0.72, newVel.Y, newVel.Z)
		bounced = true
	end

	local inGoalOpening = (math.abs(newPos.X) <= (goalHalfW - r * 0.35)) and (newPos.Y <= (goalH - r * 0.25))
	local insideNetVolume = (math.abs(newPos.Z) > (Config.Pitch.Length / 2))
		and (math.abs(newPos.X) <= (goalHalfW + 1.8))
		and (newPos.Y <= (goalH + 1.6))

	if not inGoalOpening and not insideNetVolume then
		if newPos.Z < -limitZ then
			newPos = Vector3.new(newPos.X, newPos.Y, -limitZ)
			newVel = Vector3.new(newVel.X, newVel.Y, math.abs(newVel.Z) * 0.72)
			bounced = true
		elseif newPos.Z > limitZ then
			newPos = Vector3.new(newPos.X, newPos.Y, limitZ)
			newVel = Vector3.new(newVel.X, newVel.Y, -math.abs(newVel.Z) * 0.72)
			bounced = true
		end
	end

	if bounced then
		ball.CFrame = CFrame.new(newPos) * ball.CFrame.Rotation
		ball.AssemblyLinearVelocity = newVel
	end

	return newPos, newVel, bounced
end

function BallController.new(
	onShotFeedback: (string, string?) -> (),
	onPlayerImpactLaunch: (Player, Vector3) -> (),
	onPlayerTouch: ((Player) -> ())?
)
	local self = setmetatable({}, BallController)

	pcall(function()
		PhysicsService:RegisterCollisionGroup("Ball")
		PhysicsService:RegisterCollisionGroup("PlayerRig")
		PhysicsService:CollisionGroupSetCollidable("Ball", "PlayerRig", false)
	end)

	local existing = Workspace:FindFirstChild("Football")
	if existing then
		existing:Destroy()
	end

	local r = Config.Ball.Radius
	local ball = Instance.new("Part")
	ball.Name = "Football"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(r * 2, r * 2, r * 2)
	ball.Position = Config.Ball.SpawnPos
	ball.Color = Color3.fromRGB(246, 248, 250)
	ball.Material = Enum.Material.Leather
	ball.TopSurface = Enum.SurfaceType.Smooth
	ball.BottomSurface = Enum.SurfaceType.Smooth
	ball.CustomPhysicalProperties = PhysicalProperties.new(0.14, 0.15, 0.64, 0.5, 0.82)
	ball.CollisionGroup = "Ball"
	ball:SetAttribute("OwnerUserId", 0)
	ball:SetAttribute("IsPossessed", false)
	ball:SetAttribute("PossessedByOpponent", false)
	ball:SetAttribute("PossessedByGK", false)
	ball:SetAttribute("TrapKind", "")
	ball:SetAttribute("TrapTime", 0)
	ball.Parent = Workspace

	pcall(function()
		ball:SetNetworkOwner(nil)
	end)

	build32PanelSurface(ball)

	-- Center attachment for smooth continuous physics forces (replicates cleanly over real ping!)
	local centerAtt = Instance.new("Attachment")
	centerAtt.Name = "CenterAttachment"
	centerAtt.Parent = ball

	local glideForce = Instance.new("VectorForce")
	glideForce.Name = "GlideGravityLift"
	glideForce.Attachment0 = centerAtt
	glideForce.RelativeTo = Enum.ActuatorRelativeTo.World
	glideForce.ApplyAtCenterOfMass = true
	glideForce.Force = Vector3.new(0, ball.AssemblyMass * Workspace.Gravity * (1 - Config.Ball.GravityScale), 0)
	glideForce.Enabled = true
	glideForce.Parent = ball

	local aeroForce = Instance.new("VectorForce")
	aeroForce.Name = "AeroMagnusForce"
	aeroForce.Attachment0 = centerAtt
	aeroForce.RelativeTo = Enum.ActuatorRelativeTo.World
	aeroForce.ApplyAtCenterOfMass = true
	aeroForce.Force = Vector3.zero
	aeroForce.Enabled = true
	aeroForce.Parent = ball

	local kickBurst = Instance.new("ParticleEmitter")
	kickBurst.Name = "KickBurst"
	kickBurst.Enabled = false
	kickBurst.Color = ColorSequence.new(Color3.fromRGB(245, 247, 250))
	kickBurst.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	kickBurst.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	kickBurst.Lifetime = NumberRange.new(0.16, 0.30)
	kickBurst.Speed = NumberRange.new(8, 18)
	kickBurst.SpreadAngle = Vector2.new(180, 180)
	kickBurst.Drag = 4.0
	kickBurst.Parent = ball

	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(0, r * 0.42, 0)
	att0.Parent = ball
	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(0, -r * 0.42, 0)
	att1.Parent = ball

	local trail = Instance.new("Trail")
	trail.Name = "ShotTrail"
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.Lifetime = 0.28
	trail.MinLength = 0.2
	trail.FaceCamera = true
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.42),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.75),
		NumberSequenceKeypoint.new(1, 0.10),
	})
	trail.Enabled = false
	trail.Parent = ball

	self.Ball = ball
	self.GlideForce = glideForce
	self.AeroForce = aeroForce
	self.Trail = trail
	self.KickBurst = kickBurst
	self.SpinVec = Vector3.zero

	self.Owner = nil :: Player?
	self.LastTouchPlayer = nil :: Player?
	self.LastTouchTime = 0
	self.PrevTouchPlayer = nil :: Player?
	self.PrevTouchTime = 0
	self.OpponentHasBall = false
	self.GKHasBall = false
	self.GKHolderModel = nil :: Model?
	self.Frozen = false
	self.PickupLockUntil = 0
	self.PlayerPickupLockUntil = {} :: { [Player]: number }
	self.LastFlicker = nil :: Player?
	self.FlickStartedAt = 0
	self.FlickSelfLockUntil = 0
	self.LastDribbleTapTime = 0
	self.LastKickTime = 0

	self.ActiveShot = false
	self.ShotReported = false
	self.PostHitReported = false
	self.LastKickWasGK = false
	self.LastShotType = ""
	self.OnShotFeedback = onShotFeedback
	self.OnPlayerImpactLaunch = onPlayerImpactLaunch
	self.OnPlayerTouch = onPlayerTouch

	ball.Touched:Connect(function(hit: BasePart)
		if not self.ActiveShot or self.PostHitReported then
			return
		end
		if hit.Name == "LeftPost" or hit.Name == "RightPost" or hit.Name == "Crossbar" then
			self.PostHitReported = true
			if self.OnShotFeedback then
				self.OnShotFeedback("OFF THE WOODWORK!", "Info")
			end
		end
	end)

	return self
end

function BallController:_syncGlideForce(enabled: boolean)
	self.GlideForce.Force = Vector3.new(
		0,
		self.Ball.AssemblyMass * Workspace.Gravity * (1 - Config.Ball.GravityScale),
		0
	)
	self.GlideForce.Enabled = enabled
	self.AeroForce.Enabled = enabled
	if not enabled then
		self.AeroForce.Force = Vector3.zero
	end
end

function BallController:setFrozen(frozen: boolean)
	self.Frozen = frozen
	if frozen then
		self:releasePossession(0.25)
		self.Ball.Anchored = true
		self.Ball.AssemblyLinearVelocity = Vector3.zero
		self.Ball.AssemblyAngularVelocity = Vector3.zero
		self.AeroForce.Force = Vector3.zero
		self.Trail.Enabled = false
	else
		self.Ball.Anchored = false
		self:_syncGlideForce(self.Owner == nil and not self.OpponentHasBall and not self.GKHasBall)
	end
end

function BallController:recordPlayerTouch(player: Player?)
	if not player then
		return
	end
	local now = os.clock()
	if self.LastTouchPlayer ~= nil and self.LastTouchPlayer ~= player then
		self.PrevTouchPlayer = self.LastTouchPlayer
		self.PrevTouchTime = self.LastTouchTime
	end
	self.LastTouchPlayer = player
	self.LastTouchTime = now
	if self.OnPlayerTouch then
		self.OnPlayerTouch(player)
	end
end

function BallController:setOwner(player: Player?, trapKind: string?)
	self.Owner = player
	local nowServer = workspace:GetServerTimeNow()

	if player ~= nil then
		self.OpponentHasBall = false
		self.GKHasBall = false
		self.GKHolderModel = nil
		self.Ball:SetAttribute("PossessedByOpponent", false)
		self.Ball:SetAttribute("PossessedByGK", false)
		self.Ball:SetAttribute("TrapKind", trapKind or "Foot")
		self.Ball:SetAttribute("TrapTime", nowServer)
		self:recordPlayerTouch(player)
	else
		self.Ball:SetAttribute("TrapKind", "")
		self.Ball:SetAttribute("TrapTime", 0)
	end

	self.Ball:SetAttribute("OwnerUserId", if player then player.UserId else 0)
	self.Ball:SetAttribute("IsPossessed", (player ~= nil) or self.OpponentHasBall or self.GKHasBall)

	-- Disable server flight forces while client owns ball for zero-lag foot tracking
	self:_syncGlideForce(player == nil and not self.OpponentHasBall and not self.GKHasBall)

	pcall(function()
		self.Ball:SetNetworkOwner(player)
	end)

	if player then
		self.SpinVec = Vector3.zero
		self.ActiveShot = false
		self.ShotReported = false
		self.LastKickWasGK = false
		self.Trail.Enabled = false

		if trapKind == "ChestControl" or trapKind == "KneeControl" then
			local char = player.Character
			if char then
				char:SetAttribute("AnimState", trapKind)
				char:SetAttribute("AnimStartTime", nowServer)
				char:SetAttribute("AnimDir", 0)
			end
			self.KickBurst:Emit(5)
		end
	end
end

function BallController:setOpponentPossession(active: boolean)
	self.OpponentHasBall = active
	if active then
		self.Owner = nil
		self.GKHasBall = false
		self.GKHolderModel = nil
		self.Ball:SetAttribute("OwnerUserId", 0)
		self.Ball:SetAttribute("PossessedByGK", false)
		self.Ball:SetAttribute("TrapKind", "")
		self.SpinVec = Vector3.zero
		self.ActiveShot = false
		self.ShotReported = false
		self.LastKickWasGK = false
		self.Trail.Enabled = false
	end
	self.Ball:SetAttribute("PossessedByOpponent", active)
	self.Ball:SetAttribute("IsPossessed", (self.Owner ~= nil) or active or self.GKHasBall)
	self:_syncGlideForce(self.Owner == nil and not active and not self.GKHasBall)
	pcall(function()
		self.Ball:SetNetworkOwner(nil)
	end)
end

function BallController:setGKPossession(active: boolean, holderModel: Model?)
	if not active and holderModel ~= nil and self.GKHolderModel ~= nil and self.GKHolderModel ~= holderModel then
		return
	end

	self.GKHasBall = active
	self.GKHolderModel = if active then holderModel else nil

	if active then
		self.Owner = nil
		self.OpponentHasBall = false
		self.Ball:SetAttribute("OwnerUserId", 0)
		self.Ball:SetAttribute("PossessedByOpponent", false)
		self.Ball:SetAttribute("TrapKind", "")
		self.SpinVec = Vector3.zero
		self.ActiveShot = false
		self.ShotReported = true
		self.LastKickWasGK = false
		self.Trail.Enabled = false
	end
	self.Ball:SetAttribute("PossessedByGK", active)
	self.Ball:SetAttribute("IsPossessed", (self.Owner ~= nil) or self.OpponentHasBall or active)
	self:_syncGlideForce(self.Owner == nil and not self.OpponentHasBall and not active)
	pcall(function()
		self.Ball:SetNetworkOwner(nil)
	end)
end

function BallController:releasePossession(pickupLockSec: number?)
	self.OpponentHasBall = false
	self.GKHasBall = false
	self.GKHolderModel = nil
	self.Ball:SetAttribute("PossessedByOpponent", false)
	self.Ball:SetAttribute("PossessedByGK", false)
	self.Ball:SetAttribute("TrapKind", "")
	if self.Owner ~= nil then
		self:setOwner(nil)
	else
		self.Ball:SetAttribute("IsPossessed", false)
		self:_syncGlideForce(true)
		pcall(function()
			self.Ball:SetNetworkOwner(nil)
		end)
	end
	if pickupLockSec and pickupLockSec > 0 then
		self.PickupLockUntil = math.max(self.PickupLockUntil, os.clock() + pickupLockSec)
	end
end

function BallController:dropOnJump(player: Player, carryVel: Vector3?)
	if self.Owner ~= player then
		return
	end
	self:releasePossession(0.12)
	self.PlayerPickupLockUntil[player] = os.clock() + 0.65

	local flatCarry = if carryVel then Vector3.new(carryVel.X, 0, carryVel.Z) else Vector3.zero
	if flatCarry.Magnitude > 28 then
		flatCarry = flatCarry.Unit * 28
	end
	self.Ball.AssemblyLinearVelocity = flatCarry * 0.80
	self.SpinVec = Vector3.zero
	self.ActiveShot = false
	self.Trail.Enabled = false
end

function BallController:setTrailColor(color: Color3, enabled: boolean)
	self.Trail.Color = ColorSequence.new(color)
	self.Trail.Enabled = enabled
end

function BallController:reset(position: Vector3?)
	self:releasePossession(0.15)
	local pos = position or Config.Ball.SpawnPos
	self.Ball.CFrame = CFrame.new(pos)
	self.Ball.AssemblyLinearVelocity = Vector3.zero
	self.Ball.AssemblyAngularVelocity = Vector3.zero
	self.AeroForce.Force = Vector3.zero
	self.SpinVec = Vector3.zero
	self.ActiveShot = false
	self.ShotReported = false
	self.PostHitReported = false
	self.LastKickWasGK = false
	self.LastShotType = ""
	self.LastKickTime = 0
	self.LastTouchPlayer = nil
	self.LastTouchTime = 0
	self.PrevTouchPlayer = nil
	self.PrevTouchTime = 0
	self.LastFlicker = nil
	self.FlickStartedAt = 0
	self.FlickSelfLockUntil = 0
	table.clear(self.PlayerPickupLockUntil)
	self:setTrailColor(Color3.fromRGB(255, 255, 255), false)
end

function BallController:_validateLaunchOrigin(
	root: BasePart,
	aimDir: Vector3,
	clientOrigin: Vector3?,
	minY: number
): Vector3
	local fallback = ShotPhysics.computeLaunchOrigin(root.Position, aimDir)
	local origin = fallback
	if clientOrigin and (clientOrigin - root.Position).Magnitude <= 11.5 then
		origin = clientOrigin
	end

	local limitX = (Config.Pitch.Width / 2) - Config.Ball.Radius - 0.1
	local limitZ = (Config.Pitch.Length / 2) - Config.Ball.Radius - 0.1
	return Vector3.new(
		math.clamp(origin.X, -limitX, limitX),
		math.max(origin.Y, minY),
		math.clamp(origin.Z, -limitZ, limitZ)
	)
end

function BallController:applyKick(
	velocity: Vector3,
	spin: Vector3,
	trailColor: Color3,
	shotType: string,
	isGK: boolean?,
	burstCount: number?,
	originPos: Vector3?,
	showTrail: boolean?
)
	self:releasePossession(if shotType == "KnockOn" then 0.22 else 0.32)
	local ball = self.Ball
	if originPos then
		ball.CFrame = CFrame.new(originPos) * ball.CFrame.Rotation
	end
	ball.AssemblyLinearVelocity = velocity
	self.SpinVec = spin

	local hasHorizontalSpin = (math.abs(spin.X) > 0.1) or (math.abs(spin.Z) > 0.1)
	if hasHorizontalSpin then
		ball.AssemblyAngularVelocity = spin * 0.75
	else
		local flatVel = Vector3.new(velocity.X, 0, velocity.Z)
		local flatSpeed = flatVel.Magnitude
		local rollAng = if flatSpeed > 0.5
			then Vector3.yAxis:Cross(flatVel / flatSpeed) * (flatSpeed / Config.Ball.Radius)
			else Vector3.zero
		ball.AssemblyAngularVelocity = rollAng + Vector3.new(0, spin.Y * 0.75, 0)
	end

	-- Prime AeroMagnusForce immediately on the launch frame so curve starts smoothly at t=0
	local launchPos = ball.Position
	local isGrounded = launchPos.Y <= (Config.Ball.Radius + 0.16) and math.abs(velocity.Y) < 2.2
	self.AeroForce.Force = computeAeroAndNetForce(launchPos, velocity, spin, isGrounded, ball.AssemblyMass)

	self.LastKickTime = os.clock()
	self.ActiveShot = not isGK and shotType ~= "FlickUp" and shotType ~= "Poke" and shotType ~= "KnockOn"
	self.ShotReported = false
	self.PostHitReported = false
	self.LastKickWasGK = if isGK then true else false
	self.LastShotType = shotType
	self:setTrailColor(trailColor, if showTrail ~= nil then showTrail else true)
	self.KickBurst:Emit(burstCount or 9)
end

function BallController:dispossess(knockDir: Vector3, power: number, lift: number, feedbackText: string?, feedbackStyle: string?)
	local previousOwner = self.Owner
	self:releasePossession(0.26)
	if previousOwner then
		self.PlayerPickupLockUntil[previousOwner] = os.clock() + 0.75
	end
	local dir = ShotPhysics.flatUnit(knockDir)
	local vel = (dir + Vector3.new(0, lift, 0)).Unit * power
	self.Ball.AssemblyLinearVelocity = vel
	self.SpinVec = Vector3.zero
	self.ActiveShot = false
	self.ShotReported = true
	self:setTrailColor(Color3.fromRGB(240, 224, 96), power >= 22)
	self.KickBurst:Emit(7)
	if feedbackText and self.OnShotFeedback then
		self.OnShotFeedback(feedbackText, feedbackStyle or "Info")
	end
end

function BallController:performShot(
	player: Player,
	root: BasePart,
	cameraAimDir: Vector3,
	chargeAlpha: number,
	curveSign: number,
	isPowerShot: boolean,
	clientOrigin: Vector3?,
	carryVel: Vector3?,
	pressTime: number?
): (boolean, string)
	if self.GKHasBall or self.Frozen then
		return false, "Locked"
	end

	local isOwner = (self.Owner == player)
	local isCurve = (curveSign ~= 0)
	local maxRange = if isPowerShot
		then Config.Actions.PowerShot.Range
		elseif isCurve then Config.Actions.CurveShot.Range
		else Config.Actions.NormalShot.Range
	-- Allow slight latency margin on loose-ball first-time strikes on published servers
	local dist = (self.Ball.Position - root.Position).Magnitude
	if not isOwner and dist > (maxRange + 3.0) then
		return false, "OutOfRange"
	end

	local launchPos: Vector3? = nil
	if isOwner then
		launchPos = self:_validateLaunchOrigin(root, cameraAimDir, clientOrigin, Config.Ball.Radius + 0.04)
	end

	local shotKind = if isPowerShot
		then "PowerShot"
		elseif isCurve then "CurveShot"
		else "NormalShot"

	local char = player.Character
	local attrSpeed = if char then ((char:GetAttribute("MoveSpeed") :: number?) or 0) else 0
	local carrySpeed = if carryVel then Vector3.new(carryVel.X, 0, carryVel.Z).Magnitude else attrSpeed
	local moveSpeed = math.min(carrySpeed, (Config.Movement.SprintSpeed or 17.2) + 1.5)

	local vel, spin = ShotPhysics.computeShot(cameraAimDir, chargeAlpha, shotKind, curveSign, moveSpeed)
	local errorRad = ShotPhysics.computeErrorAngleRad(chargeAlpha, shotKind, moveSpeed)
	vel = ShotPhysics.applyShotError(vel, errorRad)

	local knockOnMax = Config.Actions.KnockOnMaxCharge or 0.16
	local isKnockOn = isOwner and (not isPowerShot) and (chargeAlpha <= knockOnMax)

	-- Latency-compensate ALL possessed shots (Knock-On, Normal, Curve, Power) so
	-- server ownership handoff matches the client's 0ms local prediction seamlessly!
	if isOwner and launchPos and pressTime then
		local netLag = math.clamp(workspace:GetServerTimeNow() - pressTime, 0, if isKnockOn then 0.25 else 0.18)
		local extraBuf = if isKnockOn then (Config.Actions.KnockOnServerLeadBuffer or 0.055) else 0.025
		local leadDt = netLag + extraBuf
		if leadDt > 0.005 then
			local advPos, advVel, advSpin = ShotPhysics.advanceFreeBall(launchPos, vel, spin, leadDt)
			local limitX = (Config.Pitch.Width / 2) - Config.Ball.Radius - 0.1
			-- Keep advanced shot safely inside goal lines so close-range shots never skip past GK/goal detection
			local limitZ = (Config.Pitch.Length / 2) - (if isKnockOn then (Config.Ball.Radius + 0.1) else 3.5)
			launchPos = Vector3.new(
				math.clamp(advPos.X, -limitX, limitX),
				math.max(advPos.Y, Config.Ball.Radius + 0.04),
				math.clamp(advPos.Z, -limitZ, limitZ)
			)
			vel = advVel
			spin = advSpin
		end
	end

	local trailCol = if isPowerShot
		then Color3.fromRGB(245, 162, 52)
		elseif isCurve then Color3.fromRGB(92, 192, 245)
		else Color3.fromRGB(246, 248, 252)

	local kickType = if isKnockOn then "KnockOn" else shotKind
	self:recordPlayerTouch(player)
	self:applyKick(
		vel,
		spin,
		trailCol,
		kickType,
		false,
		if isPowerShot then 16 elseif isKnockOn then 5 else 9,
		launchPos,
		not isKnockOn
	)

	if isKnockOn then
		local selfLock = Config.Actions.KnockOnSelfLock or 0.45
		self.PlayerPickupLockUntil[player] = os.clock() + selfLock
	end

	return true, kickType
end

function BallController:performFlickUp(
	player: Player,
	root: BasePart,
	facingDir: Vector3,
	carryVel: Vector3?,
	clientOrigin: Vector3?,
	pressTime: number?
): (boolean, string?)
	if self.GKHasBall or self.Frozen then
		return false, nil
	end
	local cfg = Config.Actions.FlickUp
	local ballPos = self.Ball.Position
	local isOwner = (self.Owner == player)
	local dist = (ballPos - root.Position).Magnitude

	if not isOwner and dist > (cfg.Range + 2.0) then
		return false, "Move closer to the ball"
	end
	if not isOwner and ballPos.Y > cfg.MaxGroundBallY then
		return false, "Ball must be low/on the ground"
	end

	local velocity, spin, dir = ShotPhysics.computeFlickUp(facingDir, carryVel or root.AssemblyLinearVelocity)

	local launchPos: Vector3
	if isOwner then
		launchPos = self:_validateLaunchOrigin(root, dir, clientOrigin, Config.Ball.Radius + 0.42)
	else
		launchPos = Vector3.new(ballPos.X, math.max(ballPos.Y, Config.Ball.Radius + 0.42), ballPos.Z)
	end

	local netLag = 0
	if pressTime then
		netLag = math.clamp(workspace:GetServerTimeNow() - pressTime, 0, 0.25)
	end
	local leadDt = netLag + (cfg.ServerLeadBuffer or 0.065)
	if leadDt > 0.005 then
		launchPos, velocity, spin = ShotPhysics.advanceFreeBall(launchPos, velocity, spin, leadDt)
		local limitX = (Config.Pitch.Width / 2) - Config.Ball.Radius - 0.1
		local limitZ = (Config.Pitch.Length / 2) - Config.Ball.Radius - 0.1
		launchPos = Vector3.new(
			math.clamp(launchPos.X, -limitX, limitX),
			math.max(launchPos.Y, Config.Ball.Radius + 0.12),
			math.clamp(launchPos.Z, -limitZ, limitZ)
		)
	end

	local now = os.clock()
	self:recordPlayerTouch(player)
	self:applyKick(velocity, spin, Color3.fromRGB(142, 224, 255), "FlickUp", false, 8, launchPos)
	self.LastFlicker = player
	self.FlickStartedAt = now - netLag
	self.FlickSelfLockUntil = now + 2.2
	return true, nil
end

function BallController:performDribbleMoveTouch(player: Player, root: BasePart, moveDir: Vector3, sideSign: number)
	if self.Owner ~= player or self.GKHasBall or self.Frozen then
		return
	end
	local cfg = Config.Actions.DribbleMove
	local fwd = ShotPhysics.flatUnit(moveDir)
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	local snapPos = root.Position + fwd * cfg.BallForwardSnap + right * (sideSign * cfg.BallSideSnap)
	local limitX = (Config.Pitch.Width / 2) - Config.Ball.Radius - 0.1
	local limitZ = (Config.Pitch.Length / 2) - Config.Ball.Radius - 0.1
	self.Ball.CFrame = CFrame.new(
		math.clamp(snapPos.X, -limitX, limitX),
		Config.Ball.Radius + 0.04,
		math.clamp(snapPos.Z, -limitZ, limitZ)
	) * self.Ball.CFrame.Rotation
	self.KickBurst:Emit(5)
end

function BallController:evaluateAerialKick(player: Player, root: BasePart): (string?, boolean)
	if self.Owner == player or self.GKHasBall or self.Frozen then
		return nil, false
	end

	local ballPos = self.Ball.Position
	local flatDist = Vector3.new(ballPos.X - root.Position.X, 0, ballPos.Z - root.Position.Z).Magnitude
	local ballY = ballPos.Y

	local volleyCfg = Config.Actions.Volley
	local bikeCfg = Config.Actions.BicycleKick
	if ballY < volleyCfg.MinBallY then
		return nil, false
	end

	local forward = ShotPhysics.flatUnit(root.CFrame.LookVector)
	local toBallFlat = Vector3.new(ballPos.X - root.Position.X, 0, ballPos.Z - root.Position.Z)
	local forwardDot = if toBallFlat.Magnitude > 0.25 then forward:Dot(toBallFlat.Unit) else 0
	local nearestGoalZ = if root.Position.Z < 0 then Config.Goal.AwayGoalZ else Config.Goal.HomeGoalZ
	local toGoal = ShotPhysics.flatUnit(Vector3.new(0, 0, nearestGoalZ) - root.Position)
	local facingGoalDot = forward:Dot(toGoal)

	local inBikeHeight = ballY >= bikeCfg.MinBallY and ballY <= bikeCfg.MaxBallY
	local inBikeRange = flatDist <= (bikeCfg.Range + 2.0)
	local overhead = (forwardDot <= 0.35) or (facingGoalDot <= -0.15) or (ballY >= 4.2 and flatDist <= 6.2)

	if inBikeHeight and inBikeRange and overhead then
		return "BicycleKick", true
	end
	if ballY >= volleyCfg.MinBallY and ballY <= volleyCfg.MaxBallY and flatDist <= (volleyCfg.Range + 2.0) then
		return "Volley", false
	end

	return nil, false
end

function BallController:performAerialKick(
	root: BasePart,
	cameraAimDir: Vector3,
	chargeAlpha: number,
	kickKind: string,
	player: Player?
): boolean
	if self.GKHasBall or self.Frozen then
		return false
	end
	local vel, spin = ShotPhysics.computeShot(cameraAimDir, chargeAlpha, kickKind, 0)
	local errorRad = ShotPhysics.computeErrorAngleRad(chargeAlpha, kickKind, 0)
	vel = ShotPhysics.applyShotError(vel, errorRad)

	self:recordPlayerTouch(player)

	if kickKind == "BicycleKick" then
		self:applyKick(vel, spin, Color3.fromRGB(240, 128, 56), "BicycleKick", false, 14)
		if self.OnShotFeedback then
			self.OnShotFeedback("BICYCLE KICK!", "Accent")
		end
	else
		self:applyKick(vel, spin, Color3.fromRGB(242, 196, 72), "Volley", false, 11)
		if self.OnShotFeedback then
			self.OnShotFeedback("VOLLEY!", "Accent")
		end
	end
	return true
end

function BallController:performStandingTackle(player: Player, root: BasePart, aimDir: Vector3): boolean
	if self.Owner == player or self.GKHasBall or self.Frozen then
		return false
	end

	local cfg = Config.Actions.StandingTackle
	local dist = (self.Ball.Position - root.Position).Magnitude
	if dist > (cfg.Range + 1.8) or self.Ball.Position.Y > 4.6 then
		return false
	end

	self:recordPlayerTouch(player)

	local dir = ShotPhysics.flatUnit(aimDir)
	if self.Owner ~= nil or self.OpponentHasBall then
		self:dispossess(dir, cfg.PokePower, cfg.Lift, "TACKLE WON!", "Info")
	else
		local vel = (dir + Vector3.new(0, cfg.Lift, 0)).Unit * cfg.PokePower
		self:applyKick(vel, Vector3.zero, Color3.fromRGB(120, 210, 240), "Poke", false, 6)
	end
	return true
end

function BallController:performSlideTackleTouch(player: Player, root: BasePart, slideDir: Vector3): boolean
	if self.Owner == player or self.GKHasBall or self.Frozen then
		return false
	end

	local cfg = Config.Actions.SlideTackle
	local dist = (self.Ball.Position - root.Position).Magnitude
	if dist > (cfg.Range + 1.8) or self.Ball.Position.Y > 4.6 then
		return false
	end

	self:recordPlayerTouch(player)

	local dir = ShotPhysics.flatUnit(slideDir)
	if self.Owner ~= nil or self.OpponentHasBall then
		self:dispossess(dir, cfg.DeflectPower, cfg.Lift, "SLIDE TACKLE!", "Info")
	else
		local vel = (dir + Vector3.new(0, cfg.Lift, 0)).Unit * cfg.DeflectPower
		self:applyKick(vel, Vector3.zero, Color3.fromRGB(240, 148, 86), "SlideTackle", false, 10)
	end
	return true
end

function BallController:launchFromGoalkeeper(originPos: Vector3, clearDir: Vector3)
	local dir = ShotPhysics.flatUnit(clearDir)
	local vel = dir * Config.Goalkeeper.ClearPower + Vector3.new(0, Config.Goalkeeper.ClearUpward, 0)
	local rightAxis = dir:Cross(Vector3.yAxis)
	self:applyKick(vel, -rightAxis * 10, Color3.fromRGB(168, 224, 96), "GKClear", true, 9, originPos)
	self.PickupLockUntil = math.max(self.PickupLockUntil, os.clock() + 0.45)
end

function BallController:launchFromGoalkeeperVelocity(originPos: Vector3, velocity: Vector3, spin: Vector3?)
	local flatDir = ShotPhysics.flatUnit(velocity)
	local rightAxis = flatDir:Cross(Vector3.yAxis)
	self:applyKick(velocity, spin or (-rightAxis * 8), Color3.fromRGB(168, 224, 96), "GKClear", true, 9, originPos)
	self.PickupLockUntil = math.max(self.PickupLockUntil, os.clock() + 0.45)
end

-- Fast client-assisted claim: cuts ball-pickup latency in half on published live
-- servers while keeping strict server-side distance, height, speed & lock checks.
function BallController:tryClaimBall(player: Player, root: BasePart, clientPos: Vector3?): boolean
	if self.Frozen or self.Owner ~= nil or self.OpponentHasBall or self.GKHasBall then
		return false
	end
	local now = os.clock()
	if now < self.PickupLockUntil then
		return false
	end
	local playerLock = self.PlayerPickupLockUntil[player]
	if playerLock and now < playerLock then
		return false
	end

	local char = player.Character
	if not char then
		return false
	end
	local animState = (char:GetAttribute("AnimState") :: string?) or "Idle"
	if
		animState == "SlideTackle"
		or animState == "Fall"
		or animState == "Launched"
		or animState == "LandRoll"
		or animState == "StandUp"
		or animState == "NormalShot"
		or animState == "CurveShot"
		or animState == "PowerShot"
		or animState == "Volley"
		or animState == "BicycleKick"
	then
		return false
	end

	local pos = self.Ball.Position
	local vel = self.Ball.AssemblyLinearVelocity
	if vel.Magnitude > Config.Ball.ClaimMaxSpeed then
		return false
	end

	local playerFeetY = root.Position.Y - STANDING_ROOT_Y
	local relY = pos.Y - playerFeetY
	if relY < -0.5 or relY > Config.Ball.ClaimMaxHeight then
		return false
	end

	if player == self.LastFlicker and now < self.FlickSelfLockUntil then
		local flickAge = now - self.FlickStartedAt
		local airborne = pos.Y > (Config.Ball.Radius + 0.45)
		if flickAge < 0.85 or (airborne and (vel.Y > -3.5 or relY > 4.4)) then
			return false
		end
	end

	-- Server-authoritative distance check with generous network-latency tolerance
	local serverFlatDist = Vector3.new(pos.X - root.Position.X, 0, pos.Z - root.Position.Z).Magnitude
	local checkPos = if clientPos and (clientPos - root.Position).Magnitude <= 9.0 then clientPos else root.Position
	local flatDist = Vector3.new(pos.X - checkPos.X, 0, pos.Z - checkPos.Z).Magnitude

	local kneeMinY = Config.Ball.KneeControlMinHeight or 2.05
	local chestMinY = Config.Ball.ChestControlMinHeight or 3.75
	local effectiveRange = if relY >= kneeMinY then (Config.Ball.AerialClaimRange or 5.4) else Config.Ball.ClaimRange

	if flatDist <= (effectiveRange + 1.2) and serverFlatDist <= (effectiveRange + 5.5) then
		local trapKind = if relY >= chestMinY
			then "ChestControl"
			elseif relY >= kneeMinY then "KneeControl"
			else "Foot"
		self:setOwner(player, trapKind)
		return true
	end

	return false
end

function BallController:step(dt: number, players: { Player }, onDribbleTouch: (Player) -> (), opponentController: any?)
	local ball = self.Ball
	if not ball or not ball.Parent or self.Frozen then
		return
	end

	local now = os.clock()

	-- 1. Possessed state: client owns network authority for zero-lag foot tracking
	if self.Owner ~= nil then
		local owner = self.Owner
		local char = owner.Character
		local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		if not owner.Parent or not char or not root then
			self:releasePossession(0.15)
		else
			local animState = (char:GetAttribute("AnimState") :: string?) or "Idle"
			if animState == "Launched" or animState == "LandRoll" then
				local looseDir = ShotPhysics.flatUnit(root.CFrame.LookVector)
				self:dispossess(looseDir, 14, 0.08)
				return
			end

			local moveSpeed = (char:GetAttribute("MoveSpeed") :: number?) or 0
			if moveSpeed > 2.0 and (now - self.LastDribbleTapTime) >= Config.Ball.PossessionDribbleTapInterval then
				self.LastDribbleTapTime = now
				if onDribbleTouch then
					onDribbleTouch(owner)
				end
			end
			return
		end
	end

	if self.OpponentHasBall or self.GKHasBall then
		return
	end

	-- 2. Free-ball smooth continuous physics via VectorForce (ZERO velocity-overwrite stutter!)
	local vel = ball.AssemblyLinearVelocity
	local pos = ball.Position
	local isGrounded = pos.Y <= (Config.Ball.Radius + 0.16) and math.abs(vel.Y) < 2.2

	local spinDecay = if isGrounded then Config.Ball.SpinDecayGround else Config.Ball.SpinDecayAir
	self.SpinVec *= math.exp(-spinDecay * dt)

	local bounced: boolean
	pos, vel, bounced = enforcePitchLineBounds(ball, pos, vel)

	local flatSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	if isGrounded and flatSpeed > 0.01 and flatSpeed < 0.35 then
		self.AeroForce.Force = Vector3.zero
		ball.AssemblyLinearVelocity = Vector3.new(0, vel.Y, 0)
	elseif not bounced then
		self.AeroForce.Force = computeAeroAndNetForce(pos, vel, self.SpinVec, isGrounded, ball.AssemblyMass)
	end

	if self.Trail.Enabled and vel.Magnitude < 24 then
		self.Trail.Enabled = false
	end

	local maxBoundX = (Config.Pitch.Width / 2) + 40
	local maxBoundZ = (Config.Pitch.Length / 2) + 40
	if pos.Y < -12 or math.abs(pos.X) > maxBoundX or math.abs(pos.Z) > maxBoundZ then
		self:reset()
		return
	end

	-- 3. Pickup / claim check for loose ball
	if now < self.PickupLockUntil then
		return
	end

	if opponentController and opponentController:canClaimBall(pos, vel) then
		self:setOpponentPossession(true)
		return
	end

	local kneeMinY = Config.Ball.KneeControlMinHeight or 2.05
	local chestMinY = Config.Ball.ChestControlMinHeight or 3.75
	local aerialClaimRange = Config.Ball.AerialClaimRange or 5.4

	for _, player in players do
		local char = player.Character
		if not char then
			continue
		end
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			continue
		end

		local playerLock = self.PlayerPickupLockUntil[player]
		if playerLock and now < playerLock then
			continue
		end

		local animState = (char:GetAttribute("AnimState") :: string?) or "Idle"
		local isLocked = animState == "SlideTackle"
			or animState == "Fall"
			or animState == "Launched"
			or animState == "LandRoll"
			or animState == "StandUp"
			or animState == "NormalShot"
			or animState == "CurveShot"
			or animState == "PowerShot"
			or animState == "Volley"
			or animState == "BicycleKick"

		local delta = pos - root.Position
		local flatDelta = Vector3.new(delta.X, 0, delta.Z)
		local flatDist = flatDelta.Magnitude

		if self.LastKickWasGK and vel.Magnitude >= Config.Actions.Launch.HighImpactBallSpeed and delta.Magnitude <= 3.4 and not isLocked then
			self.LastKickWasGK = false
			ball.AssemblyLinearVelocity = -vel * 0.35 + Vector3.new(0, 14, 0)
			self.SpinVec = Vector3.zero
			if self.OnPlayerImpactLaunch then
				self.OnPlayerImpactLaunch(player, ShotPhysics.flatUnit(vel))
			end
			return
		end

		if isLocked then
			continue
		end

		local playerFeetY = root.Position.Y - STANDING_ROOT_Y
		local relY = pos.Y - playerFeetY

		if player == self.LastFlicker and now < self.FlickSelfLockUntil then
			local flickAge = now - self.FlickStartedAt
			local airborne = pos.Y > (Config.Ball.Radius + 0.45)
			if flickAge < 0.85 or (airborne and (vel.Y > -3.5 or relY > 4.4)) then
				continue
			end
		end

		local effectiveRange = if relY >= kneeMinY then aerialClaimRange else Config.Ball.ClaimRange

		if flatDist <= effectiveRange and relY >= -0.5 and relY <= Config.Ball.ClaimMaxHeight and vel.Magnitude <= Config.Ball.ClaimMaxSpeed then
			local trapKind = if relY >= chestMinY
				then "ChestControl"
				elseif relY >= kneeMinY then "KneeControl"
				else "Foot"

			self:setOwner(player, trapKind)

			if trapKind == "Foot" and relY > 1.25 and onDribbleTouch then
				onDribbleTouch(player)
			end
			return
		end

		if flatDist <= Config.Ball.BodyDeflectRadius and math.abs(delta.Y) <= 3.4 and vel.Magnitude > Config.Ball.ClaimMaxSpeed then
			local outDir = if flatDist > 0.1 then flatDelta.Unit else ShotPhysics.flatUnit(root.CFrame.LookVector)
			ball.AssemblyLinearVelocity = outDir * math.clamp(vel.Magnitude * 0.42, 16, 36) + Vector3.new(0, 8, 0)
			self.SpinVec *= 0.2
			return
		end
	end
end

return BallController
