--!strict
-- Section 6: Dedicated Empty Practice Stadium & Full Practice Ball Physics (Server):
-- - Builds a standalone empty Practice Arena at Z = -1400 (pitch lines, goals,
--   rebound containment walls, Y = 92 invisible roof — ZERO goalkeepers, ZERO bots)
-- - Spawns a dedicated PracticeFootball with full gliding aero/curve physics,
--   possession handoff, normal/curve/power shots, flick-ups, volleys, and wall/roof
--   rebounds identical to the real match football
-- - Supports instant [T] drill resets (`PracticeManager.resetDrill(player)`).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local PracticeManager = {}

local ARENA_ORIGIN = Vector3.new(0, 0, -1400)
local BALL_RADIUS = Config.Ball.Radius or 0.88
local STANDING_Y = 3.65
local ROOF_Y = 92

local arenaFolder: Folder? = nil
local practiceBall: Part? = nil
local glideForce: VectorForce? = nil
local ballOwner: Player? = nil
local ballSpin = Vector3.zero
local pickupLockUntil = 0
local lastFlicker: Player? = nil
local flickStartedAt = 0
local flickLockUntil = 0

local function makeArenaPart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	CanQuery: boolean?,
	CastShadow: boolean?,
	Parent: Instance,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Anchored = true
	p.Size = props.Size
	p.CFrame = props.CFrame
	p.Color = props.Color
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Transparency = props.Transparency or 0
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	p.CanQuery = if props.CanQuery ~= nil then props.CanQuery else true
	p.CanTouch = false
	p.CastShadow = if props.CastShadow ~= nil then props.CastShadow else true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.Parent
	return p
end

local function makeArenaLine(parent: Instance, name: string, a: Vector3, b: Vector3, width: number)
	local delta = b - a
	local len = delta.Magnitude
	if len < 0.05 then
		return
	end
	local mid = (a + b) * 0.5
	makeArenaPart({
		Name = name,
		Size = Vector3.new(width, 0.14, len + width * 0.5),
		CFrame = CFrame.lookAt(mid, b),
		Color = Color3.fromRGB(246, 250, 252),
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = parent,
	})
end

local function buildPracticeGoal(parent: Instance, name: string, goalZ: number, outwardDir: number)
	local halfW = Config.Goal.Width * 0.5
	local height = Config.Goal.Height
	local depth = Config.Goal.Depth
	local thick = Config.Goal.PostThickness or 0.96
	local backZ = goalZ + outwardDir * depth
	local postColor = Color3.fromRGB(250, 252, 255)
	local postProps = PhysicalProperties.new(1, 0.2, 0.72, 1, 1)

	local gModel = Instance.new("Model")
	gModel.Name = name
	gModel.Parent = parent

	for _, sideX in { -halfW, halfW } do
		local post = makeArenaPart({
			Name = "Post",
			Size = Vector3.new(thick, height, thick),
			CFrame = CFrame.new(ARENA_ORIGIN.X + sideX, height * 0.5, ARENA_ORIGIN.Z + goalZ),
			Color = postColor,
			Material = Enum.Material.Metal,
			Parent = gModel,
		})
		post.CustomPhysicalProperties = postProps
	end

	local bar = makeArenaPart({
		Name = "Crossbar",
		Size = Vector3.new(Config.Goal.Width + thick, thick, thick),
		CFrame = CFrame.new(ARENA_ORIGIN.X, height, ARENA_ORIGIN.Z + goalZ),
		Color = postColor,
		Material = Enum.Material.Metal,
		Parent = gModel,
	})
	bar.CustomPhysicalProperties = postProps

	local netProps = PhysicalProperties.new(0.5, 1.0, 0.02, 1, 1)
	local backNet = makeArenaPart({
		Name = "BackNet",
		Size = Vector3.new(Config.Goal.Width + 2.4, height + 1.0, 0.8),
		CFrame = CFrame.new(ARENA_ORIGIN.X, (height + 1.0) * 0.5, ARENA_ORIGIN.Z + backZ + outwardDir * 1.2),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanQuery = false,
		CastShadow = false,
		Parent = gModel,
	})
	backNet.CustomPhysicalProperties = netProps
end

local function createPracticeBall(parent: Instance): (Part, VectorForce)
	local ball = Instance.new("Part")
	ball.Name = "PracticeFootball"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(BALL_RADIUS * 2, BALL_RADIUS * 2, BALL_RADIUS * 2)
	ball.Position = ARENA_ORIGIN + Vector3.new(0, BALL_RADIUS + 0.05, 0)
	ball.Color = Color3.fromRGB(246, 248, 252)
	ball.Material = Enum.Material.Leather
	ball.TopSurface = Enum.SurfaceType.Smooth
	ball.BottomSurface = Enum.SurfaceType.Smooth
	ball.CanCollide = true
	ball.CanTouch = false
	ball.CollisionGroup = "Ball"
	ball.CustomPhysicalProperties = PhysicalProperties.new(0.14, 0.15, 0.64, 0.5, 0.82)
	ball:SetAttribute("IsPracticeBall", true)
	ball:SetAttribute("OwnerUserId", 0)
	ball:SetAttribute("IsPossessed", false)
	ball:SetAttribute("PossessedByOpponent", false)
	ball:SetAttribute("PossessedByGK", false)
	ball:SetAttribute("TrapKind", "")
	ball:SetAttribute("TrapTime", 0)

	local centerAtt = Instance.new("Attachment")
	centerAtt.Name = "CenterAttachment"
	centerAtt.Parent = ball

	local vf = Instance.new("VectorForce")
	vf.Name = "GlideGravityLift"
	vf.Attachment0 = centerAtt
	vf.RelativeTo = Enum.ActuatorRelativeTo.World
	vf.ApplyAtCenterOfMass = true
	vf.Enabled = true
	vf.Parent = ball

	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(0, BALL_RADIUS * 0.45, 0)
	att0.Parent = ball

	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(0, -BALL_RADIUS * 0.45, 0)
	att1.Parent = ball

	local trail = Instance.new("Trail")
	trail.Name = "PracticeTrail"
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.Lifetime = 0.24
	trail.MinLength = 0.15
	trail.Enabled = true
	trail.Color = ColorSequence.new(Color3.fromRGB(88, 236, 168), Color3.fromRGB(246, 250, 255))
	trail.Parent = ball

	ball.Parent = parent
	vf.Force = Vector3.new(0, ball.AssemblyMass * Workspace.Gravity * (1 - (Config.Ball.GravityScale or 0.08)), 0)
	return ball, vf
end

local function syncPracticeGlide(enabled: boolean)
	if not practiceBall or not glideForce then
		return
	end
	glideForce.Force = Vector3.new(0, practiceBall.AssemblyMass * Workspace.Gravity * (1 - (Config.Ball.GravityScale or 0.08)), 0)
	glideForce.Enabled = enabled
end

local function setPracticeOwner(player: Player?, trapKind: string?)
	if not practiceBall or not practiceBall.Parent then
		return
	end
	ballOwner = player
	if player then
		practiceBall:SetAttribute("OwnerUserId", player.UserId)
		practiceBall:SetAttribute("IsPossessed", true)
		practiceBall:SetAttribute("TrapKind", trapKind or "Foot")
		practiceBall:SetAttribute("TrapTime", Workspace:GetServerTimeNow())
		ballSpin = Vector3.zero
		syncPracticeGlide(false)
		pcall(function()
			practiceBall:SetNetworkOwner(player)
		end)
	else
		practiceBall:SetAttribute("OwnerUserId", 0)
		practiceBall:SetAttribute("IsPossessed", false)
		practiceBall:SetAttribute("TrapKind", "")
		syncPracticeGlide(true)
		pcall(function()
			practiceBall:SetNetworkOwner(nil)
		end)
	end
end

local function ensureArenaBuilt()
	if arenaFolder and arenaFolder.Parent and practiceBall and practiceBall.Parent then
		return
	end

	local old = Workspace:FindFirstChild("PracticeArena")
	if old then
		old:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "PracticeArena"
	folder.Parent = Workspace
	arenaFolder = folder

	local halfW = Config.Pitch.Width * 0.5
	local halfL = Config.Pitch.Length * 0.5
	local lineW = Config.Pitch.LineWidth or 1.1
	local yLine = 0.03

	makeArenaPart({
		Name = "PracticeApron",
		Size = Vector3.new(Config.Pitch.Width + 90, 4, Config.Pitch.Length + 90),
		CFrame = CFrame.new(ARENA_ORIGIN.X, -2.04, ARENA_ORIGIN.Z),
		Color = Color3.fromRGB(54, 112, 50),
		Material = Enum.Material.Grass,
		CastShadow = false,
		Parent = folder,
	})

	local stripeCount = 18
	local stripeLen = Config.Pitch.Length / stripeCount
	for i = 0, stripeCount - 1 do
		local zOff = -halfL + (i + 0.5) * stripeLen
		makeArenaPart({
			Name = "PracticeTurf_" .. tostring(i + 1),
			Size = Vector3.new(Config.Pitch.Width + 12, 1.0, stripeLen),
			CFrame = CFrame.new(ARENA_ORIGIN.X, -0.5, ARENA_ORIGIN.Z + zOff),
			Color = if i % 2 == 0 then Color3.fromRGB(78, 148, 68) else Color3.fromRGB(64, 130, 56),
			Material = Enum.Material.Grass,
			CastShadow = false,
			Parent = folder,
		})
	end

	local ox, oz = ARENA_ORIGIN.X, ARENA_ORIGIN.Z
	makeArenaLine(folder, "TouchL", Vector3.new(ox - halfW, yLine, oz - halfL), Vector3.new(ox - halfW, yLine, oz + halfL), lineW)
	makeArenaLine(folder, "TouchR", Vector3.new(ox + halfW, yLine, oz - halfL), Vector3.new(ox + halfW, yLine, oz + halfL), lineW)
	makeArenaLine(folder, "GoalLineN", Vector3.new(ox - halfW, yLine, oz - halfL), Vector3.new(ox + halfW, yLine, oz - halfL), lineW)
	makeArenaLine(folder, "GoalLineS", Vector3.new(ox - halfW, yLine, oz + halfL), Vector3.new(ox + halfW, yLine, oz + halfL), lineW)
	makeArenaLine(folder, "Halfway", Vector3.new(ox - halfW, yLine, oz), Vector3.new(ox + halfW, yLine, oz), lineW)

	buildPracticeGoal(folder, "PracticeGoalNorth", Config.Goal.AwayGoalZ, -1)
	buildPracticeGoal(folder, "PracticeGoalSouth", Config.Goal.HomeGoalZ, 1)

	local wallProps = PhysicalProperties.new(1.0, 0.25, 0.72, 1.0, 1.0)
	local borderX = halfW + lineW * 0.5 + 0.7
	local borderZ = halfL + lineW * 0.5 + 0.7
	local goalHalfW = Config.Goal.Width * 0.5
	local goalH = Config.Goal.Height
	local wingInner = goalHalfW + 0.35
	local wingSpan = borderX - wingInner
	local wingCenter = (borderX + wingInner) * 0.5

	for _, s in { -1, 1 } do
		local wx = makeArenaPart({
			Name = "PracticeWallX",
			Size = Vector3.new(1.4, ROOF_Y + 4, borderZ * 2 + 2),
			CFrame = CFrame.new(ox + s * borderX, (ROOF_Y + 4) * 0.5, oz),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
			Parent = folder,
		})
		wx.CustomPhysicalProperties = wallProps

		-- Goal-line wings + over-crossbar wall (keeps goal mouths completely open!)
		for _, xSign in { -1, 1 } do
			local ww = makeArenaPart({
				Name = "PracticeGoalWingWall",
				Size = Vector3.new(wingSpan + 0.6, ROOF_Y + 4, 1.4),
				CFrame = CFrame.new(ox + xSign * wingCenter, (ROOF_Y + 4) * 0.5, oz + s * borderZ),
				Color = Color3.fromRGB(255, 255, 255),
				Transparency = 1,
				CanQuery = false,
				CastShadow = false,
				Parent = folder,
			})
			ww.CustomPhysicalProperties = wallProps
		end
		local overH = (ROOF_Y + 4) - (goalH + 0.5)
		local ow = makeArenaPart({
			Name = "PracticeOverCrossbarWall",
			Size = Vector3.new(Config.Goal.Width + 1.0, overH, 1.4),
			CFrame = CFrame.new(ox, goalH + 0.5 + overH * 0.5, oz + s * borderZ),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
			Parent = folder,
		})
		ow.CustomPhysicalProperties = wallProps
	end

	local roof = makeArenaPart({
		Name = "PracticeInvisibleRoof",
		Size = Vector3.new(borderX * 2 + 8, 4.0, borderZ * 2 + 8),
		CFrame = CFrame.new(ox, ROOF_Y + 2.0, oz),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanQuery = false,
		CastShadow = false,
		Parent = folder,
	})
	roof.CustomPhysicalProperties = wallProps

	practiceBall, glideForce = createPracticeBall(folder)
end

function PracticeManager.getSpawnCF(): CFrame
	ensureArenaBuilt()
	local startPos = ARENA_ORIGIN + Vector3.new(0, STANDING_Y, 24)
	local aimAt = ARENA_ORIGIN + Vector3.new(0, STANDING_Y, -90)
	return CFrame.lookAt(startPos, aimAt)
end

function PracticeManager.resetDrill(player: Player)
	ensureArenaBuilt()
	setPracticeOwner(nil)
	ballSpin = Vector3.zero
	pickupLockUntil = os.clock() + 0.15
	lastFlicker = nil

	if practiceBall and practiceBall.Parent then
		practiceBall.Anchored = false
		practiceBall.CFrame = CFrame.new(ARENA_ORIGIN + Vector3.new(0, BALL_RADIUS + 0.08, 0))
		practiceBall.AssemblyLinearVelocity = Vector3.zero
		practiceBall.AssemblyAngularVelocity = Vector3.zero
	end

	local char = player.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if char and root then
		local cf = PracticeManager.getSpawnCF()
		char:PivotTo(cf)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		char:SetAttribute("AnimState", "Idle")
		char:SetAttribute("AnimStartTime", Workspace:GetServerTimeNow())
		char:SetAttribute("MoveSpeed", 0)
		char:SetAttribute("IsSprinting", false)
		char:SetAttribute("ChargeAlpha", 0)
	end
end

function PracticeManager.enterPlayer(player: Player)
	ensureArenaBuilt()
	player:SetAttribute("PracticeMode", true)
	player:SetAttribute("InLobby", false)
	player:SetAttribute("TeamSide", "Blue")

	local char = player.Character
	if char and char.Parent then
		local cf = PracticeManager.getSpawnCF()
		char:PivotTo(cf)
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			if practiceBall and not root:FindFirstChild("NoPracticeBallCollision") then
				local nc = Instance.new("NoCollisionConstraint")
				nc.Name = "NoPracticeBallCollision"
				nc.Part0 = root
				nc.Part1 = practiceBall
				nc.Parent = root
			end
		end
		char:SetAttribute("TeamSide", "Blue")
		char:SetAttribute("AnimState", "Idle")
		char:SetAttribute("AnimStartTime", Workspace:GetServerTimeNow())
	end

	PracticeManager.resetDrill(player)
end

function PracticeManager.exitPlayer(player: Player)
	player:SetAttribute("PracticeMode", false)
	if ballOwner == player then
		setPracticeOwner(nil)
	end
end

function PracticeManager.handleAction(player: Player, actionName: string, data: { [string]: any })
	ensureArenaBuilt()
	if actionName == "ResetPlay" then
		PracticeManager.resetDrill(player)
		return
	end

	local ball = practiceBall
	local char = player.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not ball or not ball.Parent or not root then
		return
	end

	local aimDir = if typeof(data.aimDir) == "Vector3" and data.aimDir.Magnitude > 0.001
		then data.aimDir.Unit
		else root.CFrame.LookVector
	local charge = if typeof(data.charge) == "number" then math.clamp(data.charge, 0, 1) else 0.5
	local curveSign = if typeof(data.curveSign) == "number" then math.clamp(math.round(data.curveSign), -1, 1) else 0
	local isPowerShot = data.isPowerShot == true
	local carryVel = if typeof(data.vel) == "Vector3" then data.vel else Vector3.zero
	local flatSpeed = Vector3.new(carryVel.X, 0, carryVel.Z).Magnitude

	if actionName == "Shoot" then
		local dist = (ball.Position - root.Position).Magnitude
		if ballOwner ~= player and dist > 14.0 then
			return
		end

		local shotKind = if isPowerShot
			then "PowerShot"
			elseif curveSign ~= 0 then "CurveShot"
			else "NormalShot"
		local vel, spin = ShotPhysics.computeShot(aimDir, charge, shotKind, curveSign, flatSpeed)
		local origin = if typeof(data.launchOrigin) == "Vector3" and (data.launchOrigin - root.Position).Magnitude <= 10
			then data.launchOrigin
			else ShotPhysics.computeLaunchOrigin(root.Position, aimDir)

		setPracticeOwner(nil)
		pickupLockUntil = os.clock() + 0.34
		ball.CFrame = CFrame.new(origin) * ball.CFrame.Rotation
		ball.AssemblyLinearVelocity = vel
		ballSpin = spin
		local flatVel = Vector3.new(vel.X, 0, vel.Z)
		local fSpd = flatVel.Magnitude
		local rollAng = if fSpd > 0.5
			then Vector3.yAxis:Cross(flatVel / fSpd) * (fSpd / BALL_RADIUS)
			else Vector3.zero
		ball.AssemblyAngularVelocity = rollAng + Vector3.new(0, spin.Y * 0.75, 0)
	elseif actionName == "FlickUp" then
		local dist = (ball.Position - root.Position).Magnitude
		if ballOwner ~= player and dist > 9.0 then
			return
		end
		local vel, spin = ShotPhysics.computeFlickUp(aimDir, carryVel)
		local origin = if typeof(data.launchOrigin) == "Vector3" and (data.launchOrigin - root.Position).Magnitude <= 10
			then data.launchOrigin
			else Vector3.new(ball.Position.X, math.max(ball.Position.Y, BALL_RADIUS + 0.42), ball.Position.Z)

		setPracticeOwner(nil)
		pickupLockUntil = os.clock() + 0.35
		lastFlicker = player
		flickStartedAt = os.clock()
		flickLockUntil = flickStartedAt + 2.0
		ball.CFrame = CFrame.new(origin) * ball.CFrame.Rotation
		ball.AssemblyLinearVelocity = vel
		ballSpin = spin
		ball.AssemblyAngularVelocity = spin * 0.75
	end
end

RunService.Heartbeat:Connect(function(dt: number)
	local ball = practiceBall
	if not ball or not ball.Parent then
		return
	end

	local clampedDt = math.min(dt, 0.05)
	local now = os.clock()

	if ballOwner ~= nil then
		if not ballOwner.Parent or ballOwner:GetAttribute("PracticeMode") ~= true then
			setPracticeOwner(nil)
		end
		return
	end

	-- Aerodynamics, Magnus curve & wall/roof rebounds for loose practice ball
	local pos = ball.Position
	local vel = ball.AssemblyLinearVelocity
	local isGrounded = (pos.Y <= (BALL_RADIUS + 0.16)) and (math.abs(vel.Y) < 2.4)
	vel, ballSpin = ShotPhysics.stepAero(vel, ballSpin, isGrounded, clampedDt)

	local maxY = ROOF_Y - BALL_RADIUS
	local halfW = (Config.Pitch.Width * 0.5) - BALL_RADIUS + 0.15
	local halfL = (Config.Pitch.Length * 0.5) - BALL_RADIUS + 0.15
	local goalHalfW = Config.Goal.Width * 0.5
	local goalH = Config.Goal.Height
	local bounced = false

	if pos.Y > maxY then
		pos = Vector3.new(pos.X, maxY, pos.Z)
		if vel.Y > 0 then
			vel = Vector3.new(vel.X, -math.abs(vel.Y) * 0.76, vel.Z)
		end
		bounced = true
	end

	if pos.X < -halfW then
		pos = Vector3.new(-halfW, pos.Y, pos.Z)
		vel = Vector3.new(math.abs(vel.X) * 0.72, vel.Y, vel.Z)
		bounced = true
	elseif pos.X > halfW then
		pos = Vector3.new(halfW, pos.Y, pos.Z)
		vel = Vector3.new(-math.abs(vel.X) * 0.72, vel.Y, vel.Z)
		bounced = true
	end

	local relZ = pos.Z - ARENA_ORIGIN.Z
	local inGoalOpening = (math.abs(pos.X) <= (goalHalfW - BALL_RADIUS * 0.35)) and (pos.Y <= (goalH - BALL_RADIUS * 0.25))
	local insideNet = math.abs(relZ) > (Config.Pitch.Length * 0.5) and math.abs(pos.X) <= (goalHalfW + 1.8) and pos.Y <= (goalH + 1.6)
	if not inGoalOpening and not insideNet then
		if relZ < -halfL then
			pos = Vector3.new(pos.X, pos.Y, ARENA_ORIGIN.Z - halfL)
			vel = Vector3.new(vel.X, vel.Y, math.abs(vel.Z) * 0.72)
			bounced = true
		elseif relZ > halfL then
			pos = Vector3.new(pos.X, pos.Y, ARENA_ORIGIN.Z + halfL)
			vel = Vector3.new(vel.X, vel.Y, -math.abs(vel.Z) * 0.72)
			bounced = true
		end
	elseif insideNet then
		vel *= math.exp(-3.5 * clampedDt)
	end

	if bounced then
		ball.CFrame = CFrame.new(pos) * ball.CFrame.Rotation
	end
	ball.AssemblyLinearVelocity = vel

	if now < pickupLockUntil then
		return
	end

	-- Claim loose practice ball when a practice player runs onto it
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("PracticeMode") ~= true or p:GetAttribute("InLobby") == true then
			continue
		end
		local c = p.Character
		local r = if c then (c:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		if not r or math.abs(r.Position.Z - ARENA_ORIGIN.Z) > 260 then
			continue
		end
		if p == lastFlicker and now < flickLockUntil then
			local flickAge = now - flickStartedAt
			local airborne = pos.Y > (BALL_RADIUS + 0.45)
			if flickAge < 0.85 or (airborne and vel.Y > -3.5) then
				continue
			end
		end

		local flatDist = Vector3.new(pos.X - r.Position.X, 0, pos.Z - r.Position.Z).Magnitude
		local relY = pos.Y - (r.Position.Y - 3.625)
		if flatDist <= (Config.Ball.ClaimRange or 6.0) and relY >= -0.5 and relY <= (Config.Ball.ClaimMaxHeight or 6.4) and vel.Magnitude <= (Config.Ball.ClaimMaxSpeed or 80) then
			local trapKind = if relY >= (Config.Ball.ChestControlMinHeight or 3.75)
				then "ChestControl"
				elseif relY >= (Config.Ball.KneeControlMinHeight or 2.05) then "KneeControl"
				else "Foot"
			setPracticeOwner(p, trapKind)
			return
		end
	end
end)

return PracticeManager
