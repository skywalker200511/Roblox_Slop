--!strict
-- Section 6: Dedicated Empty Practice Stadium & Ball/Drill Manager (Server):
-- - Builds a clean, standalone empty Practice Arena offset far from the live
--   4v4 stadium and lobby (full pitch lines, goals & nets, rebound borders,
--   and a Y = 92 invisible roof — with ZERO goalkeepers and ZERO bots)
-- - Spawns a dedicated PracticeFootball inside the practice arena so practice
--   drills never interfere with the live 4v4 match football
-- - Supports instant [T] drill resets (`resetPlayerDrill`), resetting the
--   practice ball to the center spot and placing the player cleanly behind it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local PracticeManager = {}

local ARENA_ORIGIN = Vector3.new(0, 0, -1400) -- Cleanly separated from live pitch (Z=-190..+190) and lobby (Z=700)
local BALL_RADIUS = Config.Ball.Radius or 0.88
local STANDING_Y = 3.65
local ROOF_Y = 92

local arenaFolder: Folder? = nil
local practiceBall: Part? = nil
local lastTouchPlayer: Player? = nil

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

local function createPracticeBall(parent: Instance): Part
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
	ball.CustomPhysicalProperties = PhysicalProperties.new(0.14, 0.18, 0.66, 0.5, 0.82)
	ball:SetAttribute("IsPracticeBall", true)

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
	return ball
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

	-- Ground & mowed turf stripes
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

	-- White pitch boundary & center lines
	local ox, oz = ARENA_ORIGIN.X, ARENA_ORIGIN.Z
	makeArenaLine(folder, "TouchL", Vector3.new(ox - halfW, yLine, oz - halfL), Vector3.new(ox - halfW, yLine, oz + halfL), lineW)
	makeArenaLine(folder, "TouchR", Vector3.new(ox + halfW, yLine, oz - halfL), Vector3.new(ox + halfW, yLine, oz + halfL), lineW)
	makeArenaLine(folder, "GoalLineN", Vector3.new(ox - halfW, yLine, oz - halfL), Vector3.new(ox + halfW, yLine, oz - halfL), lineW)
	makeArenaLine(folder, "GoalLineS", Vector3.new(ox - halfW, yLine, oz + halfL), Vector3.new(ox + halfW, yLine, oz + halfL), lineW)
	makeArenaLine(folder, "Halfway", Vector3.new(ox - halfW, yLine, oz), Vector3.new(ox + halfW, yLine, oz), lineW)

	-- Practice goals at both ends (no GKs!)
	buildPracticeGoal(folder, "PracticeGoalNorth", Config.Goal.AwayGoalZ, -1)
	buildPracticeGoal(folder, "PracticeGoalSouth", Config.Goal.HomeGoalZ, 1)

	-- Rebound containment walls + high invisible ceiling (Y = 92)
	local wallProps = PhysicalProperties.new(1.0, 0.25, 0.72, 1.0, 1.0)
	local borderX = halfW + lineW * 0.5 + 0.7
	local borderZ = halfL + lineW * 0.5 + 0.7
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

		local wz = makeArenaPart({
			Name = "PracticeWallZ",
			Size = Vector3.new(borderX * 2 + 2, ROOF_Y + 4, 1.4),
			CFrame = CFrame.new(ox, (ROOF_Y + 4) * 0.5, oz + s * borderZ),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
			Parent = folder,
		})
		wz.CustomPhysicalProperties = wallProps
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

	practiceBall = createPracticeBall(folder)
end

function PracticeManager.getSpawnCF(): CFrame
	ensureArenaBuilt()
	local startPos = ARENA_ORIGIN + Vector3.new(0, STANDING_Y, 24)
	local aimAt = ARENA_ORIGIN + Vector3.new(0, STANDING_Y, -90)
	return CFrame.lookAt(startPos, aimAt)
end

function PracticeManager.resetDrill(player: Player)
	ensureArenaBuilt()
	local ball = practiceBall
	if ball and ball.Parent then
		ball.Anchored = false
		ball.CFrame = CFrame.new(ARENA_ORIGIN + Vector3.new(0, BALL_RADIUS + 0.08, 0))
		ball.AssemblyLinearVelocity = Vector3.zero
		ball.AssemblyAngularVelocity = Vector3.zero
		lastTouchPlayer = nil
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
	player:SetAttribute("Goals", 0)
	player:SetAttribute("Assists", 0)
	player:SetAttribute("Passes", 0)
	player:SetAttribute("Shots", 0)
	player:SetAttribute("ShotsOnTarget", 0)
	player:SetAttribute("Tackles", 0)
	player:SetAttribute("MatchRating", 6.0)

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
	if lastTouchPlayer == player then
		lastTouchPlayer = nil
	end
end

-- Simple self-contained practice ball physics (dribbling, kicks, flicks & ceiling/wall bounds)
RunService.Heartbeat:Connect(function(dt: number)
	if not practiceBall or not practiceBall.Parent then
		return
	end
	local clampedDt = math.min(dt, 0.05)

	local pos = practiceBall.Position
	local vel = practiceBall.AssemblyLinearVelocity

	-- Check nearby practice players for smooth leading-foot dribbling
	local closestPlayer: Player? = nil
	local closestRoot: BasePart? = nil
	local bestDist = 4.6

	for _, p in game:GetService("Players"):GetPlayers() do
		if p:GetAttribute("PracticeMode") == true and p:GetAttribute("InLobby") ~= true then
			local c = p.Character
			local r = if c then (c:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
			if r and math.abs(r.Position.Z - ARENA_ORIGIN.Z) < 260 then
				local spd = Vector3.new(r.AssemblyLinearVelocity.X, 0, r.AssemblyLinearVelocity.Z).Magnitude
				local d = Vector3.new(pos.X - r.Position.X, 0, pos.Z - r.Position.Z).Magnitude
				if d <= bestDist and pos.Y <= 3.6 and vel.Magnitude < 24 and spd >= 0.4 then
					bestDist = d
					closestPlayer = p
					closestRoot = r
				end
			end
		end
	end

	if closestPlayer and closestRoot then
		lastTouchPlayer = closestPlayer
		local rVel = closestRoot.AssemblyLinearVelocity
		local flatVel = Vector3.new(rVel.X, 0, rVel.Z)
		local look = if flatVel.Magnitude > 1.2
			then flatVel.Unit
			else Vector3.new(closestRoot.CFrame.LookVector.X, 0, closestRoot.CFrame.LookVector.Z).Unit
		if look.Magnitude < 0.01 then
			look = Vector3.new(0, 0, -1)
		end

		local targetPos = Vector3.new(
			closestRoot.Position.X + look.X * 2.15,
			BALL_RADIUS + 0.03,
			closestRoot.Position.Z + look.Z * 2.15
		)
		practiceBall.CFrame = CFrame.new(pos:Lerp(targetPos, 1 - math.exp(-32 * clampedDt))) * practiceBall.CFrame.Rotation
		practiceBall.AssemblyLinearVelocity = Vector3.new(flatVel.X, 0, flatVel.Z)
		if flatVel.Magnitude > 0.5 then
			practiceBall.AssemblyAngularVelocity = Vector3.yAxis:Cross(flatVel.Unit) * (flatVel.Magnitude / BALL_RADIUS)
		end
		return
	end

	-- Gentle gliding gravity + ceiling/wall containment inside PracticeArena
	local gravLift = practiceBall.AssemblyMass * Workspace.Gravity * (1 - (Config.Ball.GravityScale or 0.08))
	practiceBall:ApplyImpulse(Vector3.new(0, gravLift * clampedDt, 0))

	local curPos = practiceBall.Position
	local curVel = practiceBall.AssemblyLinearVelocity
	local maxY = ROOF_Y - BALL_RADIUS
	local halfW = (Config.Pitch.Width * 0.5) - BALL_RADIUS
	local halfL = (Config.Pitch.Length * 0.5) - BALL_RADIUS

	if curPos.Y > maxY then
		practiceBall.CFrame = CFrame.new(curPos.X, maxY, curPos.Z) * practiceBall.CFrame.Rotation
		if curVel.Y > 0 then
			practiceBall.AssemblyLinearVelocity = Vector3.new(curVel.X, -math.abs(curVel.Y) * 0.76, curVel.Z)
		end
	elseif math.abs(curPos.X - ARENA_ORIGIN.X) > halfW or math.abs(curPos.Z - ARENA_ORIGIN.Z) > halfL then
		local cx = math.clamp(curPos.X, ARENA_ORIGIN.X - halfW, ARENA_ORIGIN.X + halfW)
		local cz = math.clamp(curPos.Z, ARENA_ORIGIN.Z - halfL, ARENA_ORIGIN.Z + halfL)
		practiceBall.CFrame = CFrame.new(cx, math.max(curPos.Y, BALL_RADIUS + 0.04), cz) * practiceBall.CFrame.Rotation
	end
end)

return PracticeManager
