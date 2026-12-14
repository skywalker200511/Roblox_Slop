--!strict
-- Section 6: Minimal Cozy Practice Field Inside the City Environment:
-- Fan-free open Practice Field at Z = -1400, smooth PracticeFootball physics
-- with whisper-light matte trail (only on fast strikes), [T] drill reset with
-- ActiveRagdollRig limb snapping, gravity stabilization & 15-assembly network
-- ownership handoff, toggleable Practice Defender, and 1.0s timed skill immunity.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ActiveRagdollRig = require(ReplicatedStorage.Shared.ActiveRagdollRig)
local CharacterBuilder = require(script.Parent.CharacterBuilder)
local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local RagdollUtil = require(ReplicatedStorage.Shared.RagdollUtil)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local PracticeManager = {}

local ARENA_ORIGIN = Vector3.new(0, 0, -1400)
local BALL_RADIUS = Config.Ball.Radius or 0.88
local STANDING_Y = Config.BipedalPhysics.StandHeight or 3.68
local ROOF_Y = 92

Workspace:SetAttribute("PracticeDefenderEnabled", false)

type DefenderState = {
	Model: Model,
	Root: BasePart,
	Vel: Vector3,
	Facing: Vector3,
	State: string, -- "Free" | "Poke" | "Slide" | "SlideFall" | "StandUp" | "Ragdoll"
	StateEndTime: number,
	RagdollStartTime: number,
	RagdollMinEndTime: number,
	SlideDir: Vector3,
	SlideHitTarget: boolean,
	TackleReadyAt: number,
}

type PracticeSlide = {
	endTime: number,
	dir: Vector3,
	hitBall: boolean,
	hitDefender: boolean,
}

local arenaFolder: Folder? = nil
local practiceBall: Part? = nil
local practiceTrail: Trail? = nil
local glideForce: VectorForce? = nil
local aeroForce: VectorForce? = nil
local ballOwner: Player? = nil
local ballSpin = Vector3.zero
local pickupLockUntil = 0
local playerPickupLockUntil: { [Player]: number } = {}
local playerTackleGraceUntil: { [Player]: number } = {}
local playerSkillReadyAt: { [Player]: number } = {}
local lastFlicker: Player? = nil
local flickStartedAt = 0
local flickLockUntil = 0

local defenderEnabled = false
local defender: DefenderState? = nil
local activePracticeSlides: { [Player]: PracticeSlide } = {}
local onLaunchPlayer: ((player: Player, impulseDir: Vector3, launchKind: string?) -> ())? = nil

local function isPlayerSkillImmune(player: Player?): boolean
	if not player then
		return false
	end
	local char = player.Character
	if not char then
		return false
	end
	local immuneUntil = char:GetAttribute("SkillImmuneUntil")
	return typeof(immuneUntil) == "number" and Workspace:GetServerTimeNow() < immuneUntil
end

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
	Shape: Enum.PartType?,
	Parent: Instance,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Anchored = true
	if props.Shape then
		p.Shape = props.Shape
	end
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

local function makeArenaArc(
	parent: Instance,
	name: string,
	center: Vector3,
	radius: number,
	startAngle: number,
	endAngle: number,
	segments: number,
	width: number
)
	local prevPt = center + Vector3.new(math.cos(startAngle) * radius, 0, math.sin(startAngle) * radius)
	for i = 1, segments do
		local frac = i / segments
		local ang = startAngle + (endAngle - startAngle) * frac
		local nextPt = center + Vector3.new(math.cos(ang) * radius, 0, math.sin(ang) * radius)
		makeArenaLine(parent, name .. "_" .. tostring(i), prevPt, nextPt, width)
		prevPt = nextPt
	end
end

local function makeArenaSpot(parent: Instance, name: string, pos: Vector3, diameter: number)
	makeArenaPart({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.14, diameter, diameter),
		CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(246, 250, 252),
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = parent,
	})
end

local function buildPracticeCityEnvironment(parent: Instance, halfW: number, halfL: number)
	local envFolder = Instance.new("Folder")
	envFolder.Name = "PracticeCityEnvironment"
	envFolder.Parent = parent

	local ox, oz = ARENA_ORIGIN.X, ARENA_ORIGIN.Z
	local rng = Random.new(20261211)

	makeArenaPart({
		Name = "CityParkGround",
		Size = Vector3.new(980, 4, 980),
		CFrame = CFrame.new(ox, -2.18, oz),
		Color = Color3.fromRGB(78, 124, 68),
		Material = Enum.Material.Grass,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = envFolder,
	})

	local roadInnerX = halfW + 46
	local roadInnerZ = halfL + 46
	local roadWidth = 22
	local roadCenterX = roadInnerX + roadWidth * 0.5
	local roadCenterZ = roadInnerZ + roadWidth * 0.5
	local roadSpanX = (roadCenterX + roadWidth * 0.5) * 2
	local roadSpanZ = (roadCenterZ + roadWidth * 0.5) * 2

	local asphaltCol = Color3.fromRGB(54, 58, 66)
	local sidewalkCol = Color3.fromRGB(192, 196, 204)
	local stripeCol = Color3.fromRGB(234, 236, 224)

	makeArenaPart({
		Name = "SidewalkPerimeter",
		Size = Vector3.new(roadSpanX + 20, 0.14, roadSpanZ + 20),
		CFrame = CFrame.new(ox, -0.15, oz),
		Color = sidewalkCol,
		Material = Enum.Material.Concrete,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = envFolder,
	})
	makeArenaPart({
		Name = "InnerParkGrass",
		Size = Vector3.new(roadInnerX * 2 - 8, 0.16, roadInnerZ * 2 - 8),
		CFrame = CFrame.new(ox, -0.12, oz),
		Color = Color3.fromRGB(64, 118, 58),
		Material = Enum.Material.Grass,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = envFolder,
	})

	for _, sign in { -1, 1 } do
		makeArenaPart({
			Name = "CityRoadSide",
			Size = Vector3.new(roadWidth, 0.12, roadSpanZ),
			CFrame = CFrame.new(ox + sign * roadCenterX, -0.07, oz),
			Color = asphaltCol,
			Material = Enum.Material.Asphalt,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})
		makeArenaPart({
			Name = "CityRoadEnd",
			Size = Vector3.new(roadSpanX, 0.12, roadWidth),
			CFrame = CFrame.new(ox, -0.07, oz + sign * roadCenterZ),
			Color = asphaltCol,
			Material = Enum.Material.Asphalt,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})

		for zDash = -roadInnerZ, roadInnerZ, 28 do
			makeArenaPart({
				Name = "RoadDashZ",
				Size = Vector3.new(0.7, 0.04, 12),
				CFrame = CFrame.new(ox + sign * roadCenterX, 0.0, oz + zDash),
				Color = stripeCol,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Parent = envFolder,
			})
		end
		for xDash = -roadInnerX, roadInnerX, 28 do
			makeArenaPart({
				Name = "RoadDashX",
				Size = Vector3.new(12, 0.04, 0.7),
				CFrame = CFrame.new(ox + xDash, 0.0, oz + sign * roadCenterZ),
				Color = stripeCol,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Parent = envFolder,
			})
		end
	end

	local poleDistX = halfW + 16
	local poleDistZ = halfL + 16
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local px = ox + sx * poleDistX
			local pz = oz + sz * poleDistZ
			makeArenaPart({
				Name = "TrainingLightPole",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(44, 1.3, 1.3),
				CFrame = CFrame.new(px, 22, pz) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(186, 194, 204),
				Material = Enum.Material.Metal,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Parent = envFolder,
			})
			local headPos = Vector3.new(px, 44.2, pz)
			local headCF = CFrame.lookAt(headPos, Vector3.new(ox, 10, oz))
			makeArenaPart({
				Name = "TrainingLightHead",
				Size = Vector3.new(7.5, 2.4, 1.2),
				CFrame = headCF,
				Color = Color3.fromRGB(40, 46, 56),
				Material = Enum.Material.Metal,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Parent = envFolder,
			})
			makeArenaPart({
				Name = "TrainingLightLamp",
				Size = Vector3.new(6.8, 1.7, 0.35),
				CFrame = headCF * CFrame.new(0, 0, -0.65),
				Color = Color3.fromRGB(252, 248, 236),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Parent = envFolder,
			})
		end
	end

	local treeCanopyColors = {
		Color3.fromRGB(68, 132, 62),
		Color3.fromRGB(58, 118, 54),
		Color3.fromRGB(80, 144, 68),
	}
	local function spawnTree(x: number, z: number)
		local trunkH = rng:NextNumber(8.5, 12.5)
		local canopyR = rng:NextNumber(8.5, 13.0)
		makeArenaPart({
			Name = "CityTreeTrunk",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(trunkH, 1.8, 1.8),
			CFrame = CFrame.new(x, trunkH * 0.5, z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(108, 78, 54),
			Material = Enum.Material.Wood,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})
		makeArenaPart({
			Name = "CityTreeCanopy",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(canopyR * 1.15, canopyR, canopyR * 1.15),
			CFrame = CFrame.new(x, trunkH + canopyR * 0.34, z),
			Color = treeCanopyColors[rng:NextInteger(1, #treeCanopyColors)],
			Material = Enum.Material.Grass,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})
	end

	for i = 1, 26 do
		local ang = (i / 26) * math.pi * 2
		local rx = (roadInnerX - 18) + rng:NextNumber(-6, 6)
		local rz = (roadInnerZ - 18) + rng:NextNumber(-6, 6)
		spawnTree(ox + math.cos(ang) * rx, oz + math.sin(ang) * rz)
	end

	local buildingPalette = {
		Color3.fromRGB(168, 178, 192),
		Color3.fromRGB(146, 158, 174),
		Color3.fromRGB(186, 188, 194),
		Color3.fromRGB(128, 142, 162),
		Color3.fromRGB(198, 186, 172),
		Color3.fromRGB(112, 134, 158),
	}
	local windowTint = Color3.fromRGB(186, 218, 242)
	local roofCapCol = Color3.fromRGB(78, 86, 98)

	local function spawnBuilding(bx: number, bz: number, w: number, d: number, h: number)
		local col = buildingPalette[rng:NextInteger(1, #buildingPalette)]
		local isGlassTower = h >= 82 and (rng:NextNumber() < 0.45)

		makeArenaPart({
			Name = "CityBuilding",
			Size = Vector3.new(w, h, d),
			CFrame = CFrame.new(bx, h * 0.5 - 0.1, bz),
			Color = if isGlassTower then Color3.fromRGB(118, 150, 182) else col,
			Material = if isGlassTower then Enum.Material.Glass else Enum.Material.Concrete,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})

		makeArenaPart({
			Name = "CityBuildingRoof",
			Size = Vector3.new(w * 0.72, rng:NextNumber(3.5, 8.0), d * 0.72),
			CFrame = CFrame.new(bx, h + 1.8, bz),
			Color = roofCapCol,
			Material = Enum.Material.Concrete,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})

		local bands = math.min(5, math.max(2, math.floor(h / 22)))
		for bIdx = 1, bands do
			local wy = (bIdx / (bands + 1)) * h
			makeArenaPart({
				Name = "CityWindowBand",
				Size = Vector3.new(w + 0.35, 3.2, d + 0.35),
				CFrame = CFrame.new(bx, wy, bz),
				Color = windowTint,
				Material = Enum.Material.Glass,
				Transparency = 0.22,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Parent = envFolder,
			})
		end
	end

	local innerCount = 28
	for b = 1, innerCount do
		local ang = (b / innerCount) * math.pi * 2 + rng:NextNumber(-0.04, 0.04)
		local distX = (roadCenterX + 46) + rng:NextNumber(0, 32)
		local distZ = (roadCenterZ + 46) + rng:NextNumber(0, 32)
		local w = rng:NextNumber(24, 44)
		local d = rng:NextNumber(24, 44)
		local h = rng:NextNumber(34, 86)
		spawnBuilding(ox + math.cos(ang) * distX, oz + math.sin(ang) * distZ, w, d, h)
	end

	local outerCount = 20
	for b = 1, outerCount do
		local ang = ((b + 0.5) / outerCount) * math.pi * 2 + rng:NextNumber(-0.05, 0.05)
		local distX = (roadCenterX + 108) + rng:NextNumber(0, 48)
		local distZ = (roadCenterZ + 108) + rng:NextNumber(0, 48)
		local w = rng:NextNumber(28, 52)
		local d = rng:NextNumber(28, 52)
		local h = rng:NextNumber(72, 148)
		spawnBuilding(ox + math.cos(ang) * distX, oz + math.sin(ang) * distZ, w, d, h)
	end

	for hIdx = 1, 12 do
		local ang = (hIdx / 12) * math.pi * 2
		local rx = 405 + rng:NextNumber(0, 40)
		local rz = 415 + rng:NextNumber(0, 40)
		local hillW = rng:NextNumber(160, 230)
		local hillH = rng:NextNumber(38, 72)
		makeArenaPart({
			Name = "CityHorizonHill",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(hillW, hillH, hillW * 0.72),
			CFrame = CFrame.new(ox + math.cos(ang) * rx, hillH * 0.14 - 4, oz + math.sin(ang) * rz),
			Color = if hIdx % 2 == 0 then Color3.fromRGB(98, 134, 88) else Color3.fromRGB(88, 122, 82),
			Material = Enum.Material.Grass,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = envFolder,
		})
	end
end

local function buildPracticeGoal(parent: Instance, name: string, goalZ: number, outwardDir: number)
	local ox, oz = ARENA_ORIGIN.X, ARENA_ORIGIN.Z
	local halfW = Config.Goal.Width * 0.5
	local height = Config.Goal.Height
	local depth = Config.Goal.Depth
	local thick = Config.Goal.PostThickness or 0.96
	local worldGoalZ = oz + goalZ
	local backZ = worldGoalZ + outwardDir * depth
	local midZ = worldGoalZ + outwardDir * (depth * 0.5)
	local postColor = Color3.fromRGB(250, 252, 255)
	local frameColor = Color3.fromRGB(204, 212, 220)
	local postProps = PhysicalProperties.new(1, 0.2, 0.72, 1, 1)

	local gModel = Instance.new("Model")
	gModel.Name = name
	gModel.Parent = parent

	for _, sideX in { -halfW, halfW } do
		local post = makeArenaPart({
			Name = "Post",
			Size = Vector3.new(thick, height, thick),
			CFrame = CFrame.new(ox + sideX, height * 0.5, worldGoalZ),
			Color = postColor,
			Material = Enum.Material.Metal,
			Parent = gModel,
		})
		post.CustomPhysicalProperties = postProps

		makeArenaPart({
			Name = "RearStanchion",
			Size = Vector3.new(0.42, height, 0.42),
			CFrame = CFrame.new(ox + sideX, height * 0.5, backZ),
			Color = frameColor,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CanQuery = false,
			Parent = gModel,
		})
		makeArenaPart({
			Name = "SideFrameTop",
			Size = Vector3.new(0.42, 0.42, depth),
			CFrame = CFrame.new(ox + sideX, height, midZ),
			Color = frameColor,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CanQuery = false,
			Parent = gModel,
		})
		makeArenaPart({
			Name = "SideFrameBottom",
			Size = Vector3.new(0.42, 0.42, depth),
			CFrame = CFrame.new(ox + sideX, 0.24, midZ),
			Color = frameColor,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CanQuery = false,
			Parent = gModel,
		})
	end

	local bar = makeArenaPart({
		Name = "Crossbar",
		Size = Vector3.new(Config.Goal.Width + thick, thick, thick),
		CFrame = CFrame.new(ox, height, worldGoalZ),
		Color = postColor,
		Material = Enum.Material.Metal,
		Parent = gModel,
	})
	bar.CustomPhysicalProperties = postProps

	makeArenaPart({
		Name = "BackFrameTop",
		Size = Vector3.new(Config.Goal.Width + 0.42, 0.42, 0.42),
		CFrame = CFrame.new(ox, height, backZ),
		Color = frameColor,
		Material = Enum.Material.Metal,
		CanCollide = false,
		CanQuery = false,
		Parent = gModel,
	})

	local netColor = Color3.fromRGB(242, 246, 250)
	local netMesh = Instance.new("Folder")
	netMesh.Name = "NetMesh"
	netMesh.Parent = gModel

	makeArenaPart({
		Name = "BackNetVisual",
		Size = Vector3.new(Config.Goal.Width, height, 0.14),
		CFrame = CFrame.new(ox, height * 0.5, backZ),
		Color = netColor,
		Material = Enum.Material.Fabric,
		Transparency = 0.78,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = netMesh,
	})
	makeArenaPart({
		Name = "TopNetVisual",
		Size = Vector3.new(Config.Goal.Width, 0.14, depth),
		CFrame = CFrame.new(ox, height, midZ),
		Color = netColor,
		Material = Enum.Material.Fabric,
		Transparency = 0.78,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = netMesh,
	})
	for _, sideX in { -halfW, halfW } do
		makeArenaPart({
			Name = "SideNetVisual",
			Size = Vector3.new(0.14, height, depth),
			CFrame = CFrame.new(ox + sideX, height * 0.5, midZ),
			Color = netColor,
			Material = Enum.Material.Fabric,
			Transparency = 0.78,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = netMesh,
		})
	end

	local strandThick = 0.12
	for x = -halfW + 2.5, halfW - 2.5, 3.0 do
		makeArenaPart({
			Name = "BackStrandV",
			Size = Vector3.new(strandThick, height, strandThick),
			CFrame = CFrame.new(ox + x, height * 0.5, backZ),
			Color = netColor,
			Material = Enum.Material.Fabric,
			Transparency = 0.34,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = netMesh,
		})
		makeArenaPart({
			Name = "TopStrandV",
			Size = Vector3.new(strandThick, strandThick, depth),
			CFrame = CFrame.new(ox + x, height, midZ),
			Color = netColor,
			Material = Enum.Material.Fabric,
			Transparency = 0.34,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = netMesh,
		})
	end
	for y = 2.2, height - 1.4, 2.8 do
		makeArenaPart({
			Name = "BackStrandH",
			Size = Vector3.new(Config.Goal.Width, strandThick, strandThick),
			CFrame = CFrame.new(ox, y, backZ),
			Color = netColor,
			Material = Enum.Material.Fabric,
			Transparency = 0.34,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = netMesh,
		})
		for _, sideX in { -halfW, halfW } do
			makeArenaPart({
				Name = "SideStrandH",
				Size = Vector3.new(strandThick, strandThick, depth),
				CFrame = CFrame.new(ox + sideX, y, midZ),
				Color = netColor,
				Material = Enum.Material.Fabric,
				Transparency = 0.34,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Parent = netMesh,
			})
		end
	end

	local netProps = PhysicalProperties.new(0.5, 1.0, 0.02, 1, 1)
	local backBulge = 1.6
	local sideBulge = 1.0
	local topBulge = 1.0
	local catchDepth = depth + backBulge
	local catchMidZ = worldGoalZ + outwardDir * (catchDepth * 0.5)

	local backCatch = makeArenaPart({
		Name = "BackNet",
		Size = Vector3.new(Config.Goal.Width + sideBulge * 2, height + topBulge, 0.8),
		CFrame = CFrame.new(ox, (height + topBulge) * 0.5, backZ + outwardDir * backBulge),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanQuery = false,
		CastShadow = false,
		Parent = gModel,
	})
	backCatch.CustomPhysicalProperties = netProps

	local topCatch = makeArenaPart({
		Name = "TopNet",
		Size = Vector3.new(Config.Goal.Width + sideBulge * 2, 0.6, catchDepth),
		CFrame = CFrame.new(ox, height + topBulge, catchMidZ),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanQuery = false,
		CastShadow = false,
		Parent = gModel,
	})
	topCatch.CustomPhysicalProperties = netProps

	for _, sideX in { -(halfW + sideBulge), halfW + sideBulge } do
		local sideCatch = makeArenaPart({
			Name = "SideNet",
			Size = Vector3.new(0.6, height + topBulge, catchDepth),
			CFrame = CFrame.new(ox + sideX, (height + topBulge) * 0.5, catchMidZ),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
			Parent = gModel,
		})
		sideCatch.CustomPhysicalProperties = netProps
	end
end

local function build32PanelSurface(ball: Part)
	local r = BALL_RADIUS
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
			if (verts[i] - verts[j]).Magnitude < 1.2 then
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

local function createPracticeBall(parent: Instance): (Part, VectorForce, VectorForce, Trail)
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

	ball.Parent = parent
	build32PanelSurface(ball)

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

	local af = Instance.new("VectorForce")
	af.Name = "AeroMagnusForce"
	af.Attachment0 = centerAtt
	af.RelativeTo = Enum.ActuatorRelativeTo.World
	af.ApplyAtCenterOfMass = true
	af.Force = Vector3.zero
	af.Enabled = true
	af.Parent = ball

	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(0, BALL_RADIUS * 0.28, 0)
	att0.Parent = ball

	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(0, -BALL_RADIUS * 0.28, 0)
	att1.Parent = ball

	local trail = Instance.new("Trail")
	trail.Name = "PracticeTrail"
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.Lifetime = 0.16
	trail.MinLength = 0.25
	trail.FaceCamera = true
	trail.LightEmission = 0
	trail.LightInfluence = 0.65
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.72),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.40),
		NumberSequenceKeypoint.new(1, 0.06),
	})
	trail.Enabled = false
	trail.Color = ColorSequence.new(Color3.fromRGB(246, 244, 232), Color3.fromRGB(196, 228, 204))
	trail.Parent = ball

	vf.Force = Vector3.new(0, ball.AssemblyMass * Workspace.Gravity * (1 - (Config.Ball.GravityScale or 0.08)), 0)
	return ball, vf, af, trail
end

local function computePracticeAeroForce(pos: Vector3, vel: Vector3, spin: Vector3, isGrounded: boolean, mass: number): Vector3
	local totalAccel = Vector3.zero

	if math.abs(spin.Y) > 0.3 and vel.Magnitude > 2.5 then
		local magnusMult = if isGrounded then (Config.Ball.GroundMagnusMultiplier or 1.75) else 1.0
		local magnusAccel = spin:Cross(vel) * (Config.Ball.MagnusStrength * magnusMult * 0.025)
		totalAccel += Vector3.new(magnusAccel.X, math.clamp(magnusAccel.Y, -6, 6), magnusAccel.Z)
	end

	local drag = if isGrounded then Config.Ball.GroundDrag else Config.Ball.AirDrag
	local dragY = if isGrounded then 0 else (-vel.Y * 0.04)
	totalAccel += Vector3.new(-vel.X * drag, dragY, -vel.Z * drag)

	local relZ = pos.Z - ARENA_ORIGIN.Z
	local goalHalfW = Config.Goal.Width * 0.5
	local goalH = Config.Goal.Height
	if math.abs(relZ) > (Config.Pitch.Length * 0.5) and math.abs(pos.X) <= (goalHalfW + 2.0) and pos.Y <= (goalH + 1.8) then
		totalAccel += Vector3.new(-vel.X * 6.5, -math.max(vel.Y, 0) * 6.5, -vel.Z * 6.5)
	end

	return totalAccel * mass
end

local function syncPracticeGlide(enabled: boolean)
	if not practiceBall or not glideForce or not aeroForce then
		return
	end
	glideForce.Force = Vector3.new(0, practiceBall.AssemblyMass * Workspace.Gravity * (1 - (Config.Ball.GravityScale or 0.08)), 0)
	glideForce.Enabled = enabled
	aeroForce.Enabled = enabled
	if not enabled then
		aeroForce.Force = Vector3.zero
	end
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
		if practiceTrail then
			practiceTrail.Enabled = false
		end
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

	local ox, oz = ARENA_ORIGIN.X, ARENA_ORIGIN.Z
	local halfW = Config.Pitch.Width * 0.5
	local halfL = Config.Pitch.Length * 0.5
	local lineW = Config.Pitch.LineWidth or 1.1
	local yLine = 0.03

	buildPracticeCityEnvironment(folder, halfW, halfL)

	makeArenaPart({
		Name = "PracticeApron",
		Size = Vector3.new(Config.Pitch.Width + 64, 4, Config.Pitch.Length + 64),
		CFrame = CFrame.new(ox, -2.04, oz),
		Color = Color3.fromRGB(54, 112, 50),
		Material = Enum.Material.Grass,
		CastShadow = false,
		Parent = folder,
	})

	local stripeCount = 18
	local stripeLen = Config.Pitch.Length / stripeCount
	for i = 0, stripeCount - 1 do
		local zOff = -halfL + (i + 0.5) * stripeLen
		local turf = makeArenaPart({
			Name = "PracticeTurf_" .. tostring(i + 1),
			Size = Vector3.new(Config.Pitch.Width + 12, 1.0, stripeLen),
			CFrame = CFrame.new(ox, -0.5, oz + zOff),
			Color = if i % 2 == 0 then Color3.fromRGB(78, 148, 68) else Color3.fromRGB(64, 130, 56),
			Material = Enum.Material.Grass,
			CastShadow = false,
			Parent = folder,
		})
		turf.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.50, 0.26, 1, 1)
	end

	local linesFolder = Instance.new("Folder")
	linesFolder.Name = "PracticeMarkings"
	linesFolder.Parent = folder

	makeArenaLine(linesFolder, "TouchL", Vector3.new(ox - halfW, yLine, oz - halfL), Vector3.new(ox - halfW, yLine, oz + halfL), lineW)
	makeArenaLine(linesFolder, "TouchR", Vector3.new(ox + halfW, yLine, oz - halfL), Vector3.new(ox + halfW, yLine, oz + halfL), lineW)
	makeArenaLine(linesFolder, "GoalLineN", Vector3.new(ox - halfW, yLine, oz - halfL), Vector3.new(ox + halfW, yLine, oz - halfL), lineW)
	makeArenaLine(linesFolder, "GoalLineS", Vector3.new(ox - halfW, yLine, oz + halfL), Vector3.new(ox + halfW, yLine, oz + halfL), lineW)
	makeArenaLine(linesFolder, "Halfway", Vector3.new(ox - halfW, yLine, oz), Vector3.new(ox + halfW, yLine, oz), lineW)

	local centerR = Config.Pitch.CenterCircleRadius or 34
	makeArenaArc(linesFolder, "CenterCircle", Vector3.new(ox, yLine, oz), centerR, 0, math.pi * 2, 32, lineW)
	makeArenaSpot(linesFolder, "CenterSpot", Vector3.new(ox, yLine, oz), 2.4)

	local penHalfW = (Config.Pitch.PenaltyBoxWidth or 126) * 0.5
	local penDepth = Config.Pitch.PenaltyBoxDepth or 56
	local goalBoxHalfW = (Config.Pitch.GoalBoxWidth or 64) * 0.5
	local goalBoxDepth = Config.Pitch.GoalBoxDepth or 22
	local penSpotDist = Config.Pitch.PenaltySpotDistance or 38
	local penArcR = Config.Pitch.PenaltyArcRadius or 28
	local cornerR = Config.Pitch.CornerArcRadius or 7.0

	for _, endSign in { -1, 1 } do
		local goalLineZ = oz + endSign * halfL
		local inward = -endSign
		local penFrontZ = goalLineZ + inward * penDepth
		local boxFrontZ = goalLineZ + inward * goalBoxDepth
		local penSpotZ = goalLineZ + inward * penSpotDist

		makeArenaLine(linesFolder, "PenBoxL", Vector3.new(ox - penHalfW, yLine, goalLineZ), Vector3.new(ox - penHalfW, yLine, penFrontZ), lineW)
		makeArenaLine(linesFolder, "PenBoxR", Vector3.new(ox + penHalfW, yLine, goalLineZ), Vector3.new(ox + penHalfW, yLine, penFrontZ), lineW)
		makeArenaLine(linesFolder, "PenBoxF", Vector3.new(ox - penHalfW, yLine, penFrontZ), Vector3.new(ox + penHalfW, yLine, penFrontZ), lineW)

		makeArenaLine(linesFolder, "GoalBoxL", Vector3.new(ox - goalBoxHalfW, yLine, goalLineZ), Vector3.new(ox - goalBoxHalfW, yLine, boxFrontZ), lineW)
		makeArenaLine(linesFolder, "GoalBoxR", Vector3.new(ox + goalBoxHalfW, yLine, goalLineZ), Vector3.new(ox + goalBoxHalfW, yLine, boxFrontZ), lineW)
		makeArenaLine(linesFolder, "GoalBoxF", Vector3.new(ox - goalBoxHalfW, yLine, boxFrontZ), Vector3.new(ox + goalBoxHalfW, yLine, boxFrontZ), lineW)

		makeArenaSpot(linesFolder, "PenaltySpot", Vector3.new(ox, yLine, penSpotZ), 1.8)
		local dzArc = penDepth - penSpotDist
		if penArcR > dzArc then
			local halfSpan = math.acos(math.clamp(dzArc / penArcR, -1, 1))
			local midAng = if inward > 0 then (math.pi * 0.5) else (-math.pi * 0.5)
			makeArenaArc(linesFolder, "PenaltyArc", Vector3.new(ox, yLine, penSpotZ), penArcR, midAng - halfSpan, midAng + halfSpan, 14, lineW)
		end

		for _, xSign in { -1, 1 } do
			local cx = ox + xSign * halfW
			local cz = goalLineZ
			local startA: number
			if xSign < 0 and endSign < 0 then
				startA = 0
			elseif xSign > 0 and endSign < 0 then
				startA = math.pi * 0.5
			elseif xSign > 0 and endSign > 0 then
				startA = math.pi
			else
				startA = math.pi * 1.5
			end
			makeArenaArc(linesFolder, "CornerArc", Vector3.new(cx, yLine, cz), cornerR, startA, startA + math.pi * 0.5, 8, lineW)
		end
	end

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
	local boardH = 2.6
	local boardCol = Color3.fromRGB(34, 62, 54)
	local railCol = Color3.fromRGB(236, 244, 240)

	for _, s in { -1, 1 } do
		makeArenaPart({
			Name = "TrainingSideBoard",
			Size = Vector3.new(0.8, boardH, borderZ * 2),
			CFrame = CFrame.new(ox + s * borderX, boardH * 0.5, oz),
			Color = boardCol,
			CanCollide = false,
			CanQuery = false,
			Parent = folder,
		})
		makeArenaPart({
			Name = "TrainingSideRail",
			Size = Vector3.new(0.95, 0.26, borderZ * 2),
			CFrame = CFrame.new(ox + s * borderX, boardH + 0.12, oz),
			Color = railCol,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CanQuery = false,
			Parent = folder,
		})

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

		for _, xSign in { -1, 1 } do
			makeArenaPart({
				Name = "TrainingEndBoard",
				Size = Vector3.new(wingSpan, boardH, 0.8),
				CFrame = CFrame.new(ox + xSign * wingCenter, boardH * 0.5, oz + s * borderZ),
				Color = boardCol,
				CanCollide = false,
				CanQuery = false,
				Parent = folder,
			})
			makeArenaPart({
				Name = "TrainingEndRail",
				Size = Vector3.new(wingSpan, 0.26, 0.95),
				CFrame = CFrame.new(ox + xSign * wingCenter, boardH + 0.12, oz + s * borderZ),
				Color = railCol,
				Material = Enum.Material.Metal,
				CanCollide = false,
				CanQuery = false,
				Parent = folder,
			})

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

	practiceBall, glideForce, aeroForce, practiceTrail = createPracticeBall(folder)
end

-- =============================================================================
-- PRACTICE DEFENDER MANAGEMENT
-- =============================================================================
local function getActivePracticePlayers(): { Player }
	local list: { Player } = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("PracticeMode") == true and p:GetAttribute("InLobby") ~= true then
			local c = p.Character
			local r = if c then (c:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
			if r and math.abs(r.Position.Z - ARENA_ORIGIN.Z) < 260 then
				table.insert(list, p)
			end
		end
	end
	return list
end

local function setDefenderAnim(def: DefenderState, animName: string, animDir: number?)
	if not def.Model or not def.Model.Parent then
		return
	end
	def.Model:SetAttribute("AnimState", animName)
	def.Model:SetAttribute("AnimStartTime", Workspace:GetServerTimeNow())
	def.Model:SetAttribute("AnimDir", animDir or 0)
end

local function emitDefenderVFX(def: DefenderState, emitterName: string, count: number)
	if not def.Root or not def.Root.Parent then
		return
	end
	local att = def.Root:FindFirstChild("FootVFXAttachment")
	if att then
		local pe = att:FindFirstChild(emitterName) :: ParticleEmitter?
		if pe then
			pe:Emit(math.min(count, 6))
		end
	end
end

local function clearDefenderRagdoll(def: DefenderState)
	if def.Model and def.Model.Parent and def.Model:GetAttribute("IsRagdolled") == true then
		RagdollUtil.setRagdoll(def.Model, false)
	end
	if def.Root and def.Root.Parent then
		def.Root.Anchored = true
		def.Root.AssemblyLinearVelocity = Vector3.zero
		def.Root.AssemblyAngularVelocity = Vector3.zero
	end
end

local function getDefenderSpawnCF(): CFrame
	local startPos = ARENA_ORIGIN + Vector3.new(0, STANDING_Y, -26)
	local lookAt = ARENA_ORIGIN + Vector3.new(0, STANDING_Y, 24)
	return CFrame.lookAt(startPos, lookAt)
end

local function destroyDefender()
	if defender then
		clearDefenderRagdoll(defender)
		if defender.Model and defender.Model.Parent then
			defender.Model:Destroy()
		end
		defender = nil
	end
end

local function spawnDefender(): DefenderState
	ensureArenaBuilt()
	destroyDefender()

	local loadout = CosmeticsConfig.cloneDefaultLoadout()
	loadout.SkinColor = "skin_tan"
	loadout.HairStyle = "hair_fade"
	loadout.HairColor = "hcol_black"
	loadout.BootColor = "bcol_black"
	loadout.BootPattern = "bpat_stripes"
	loadout.JerseyNumber = 4

	local spawnCF = getDefenderSpawnCF()
	local rig = CharacterBuilder.createRig("PracticeDefender", false, spawnCF, "DEFENDER", loadout, "Red")
	rig:SetAttribute("TeamSide", "Red")
	rig:SetAttribute("IsPracticeDefender", true)
	rig.Parent = arenaFolder or Workspace

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true

	if practiceBall and practiceBall.Parent then
		local nc = Instance.new("NoCollisionConstraint")
		nc.Name = "NoPracticeBallCollision"
		nc.Part0 = root
		nc.Part1 = practiceBall
		nc.Parent = root
	end

	local flatLook = ShotPhysics.flatUnit(spawnCF.LookVector)
	local state: DefenderState = {
		Model = rig,
		Root = root,
		Vel = Vector3.zero,
		Facing = flatLook,
		State = "Free",
		StateEndTime = 0,
		RagdollStartTime = 0,
		RagdollMinEndTime = 0,
		SlideDir = flatLook,
		SlideHitTarget = false,
		TackleReadyAt = os.clock() + 1.2,
	}
	setDefenderAnim(state, "Idle", 0)
	defender = state
	return state
end

local function resetDefenderPosition()
	if not defenderEnabled then
		destroyDefender()
		return
	end
	if not defender or not defender.Model.Parent then
		spawnDefender()
		return
	end
	local def = defender :: DefenderState
	clearDefenderRagdoll(def)
	local cf = getDefenderSpawnCF()
	def.Root.CFrame = cf
	def.Vel = Vector3.zero
	def.Facing = ShotPhysics.flatUnit(cf.LookVector)
	def.State = "Free"
	def.StateEndTime = 0
	def.SlideHitTarget = false
	def.TackleReadyAt = os.clock() + 1.4
	def.Model:SetAttribute("MoveSpeed", 0)
	def.Model:SetAttribute("IsSprinting", false)
	setDefenderAnim(def, "Idle", 0)
end

local function launchDefenderRagdoll(def: DefenderState, launchDir: Vector3, now: number)
	if def.State == "Ragdoll" then
		return
	end
	local launchCfg = Config.Actions.Launch
	local dir = ShotPhysics.flatUnit(launchDir)
	local rightAxis = dir:Cross(Vector3.yAxis)
	rightAxis = if rightAxis.Magnitude > 0.01 then rightAxis.Unit else Vector3.new(1, 0, 0)

	def.State = "Ragdoll"
	def.RagdollStartTime = now
	def.RagdollMinEndTime = now + (launchCfg.TackleMinDuration or 1.15)
	def.StateEndTime = now + (launchCfg.TackleDuration or 2.25)
	def.Vel = Vector3.zero
	def.Model:SetAttribute("MoveSpeed", 0)
	def.Model:SetAttribute("IsSprinting", false)

	local launchVel = dir * (launchCfg.TackleHorizontalSpeed or 52)
		+ Vector3.new(0, launchCfg.TackleUpwardSpeed or 42, 0)
	local yawSpin = (if math.random() < 0.5 then -1 else 1) * 10.5
	local tumbleSpin = rightAxis * 13.5 + Vector3.new(0, yawSpin, 0)

	def.Root.Anchored = false
	pcall(function()
		def.Root:SetNetworkOwner(nil)
	end)
	setDefenderAnim(def, "Launched", 0)
	emitDefenderVFX(def, "DustPuff", 5)
	RagdollUtil.setRagdoll(def.Model, true, launchVel, tumbleSpin)
end

local function clampPracticeXZ(x: number, z: number): (number, number)
	local halfW = (Config.Pitch.Width * 0.5) - 2.2
	local halfL = (Config.Pitch.Length * 0.5) - 2.2
	return math.clamp(x, -halfW, halfW), ARENA_ORIGIN.Z + math.clamp(z - ARENA_ORIGIN.Z, -halfL, halfL)
end

local function stepPracticeDefender(dt: number, now: number, practicePlayers: { Player })
	if not defenderEnabled or #practicePlayers == 0 then
		if defender then
			destroyDefender()
		end
		return
	end

	if not defender or not defender.Model.Parent then
		spawnDefender()
	end
	local def = defender
	if not def or not def.Model.Parent then
		return
	end

	if def.State == "Ragdoll" then
		local pastMin = now >= def.RagdollMinEndTime
		local settled = pastMin
			and (def.Root.Position.Y <= 4.3)
			and (def.Root.AssemblyLinearVelocity.Magnitude < 3.8)
		local fellOut = def.Root.Position.Y < -8

		if settled or now >= def.StateEndTime or fellOut then
			local rx, rz = clampPracticeXZ(def.Root.Position.X, def.Root.Position.Z)
			clearDefenderRagdoll(def)
			local recoverPos = Vector3.new(rx, STANDING_Y, rz)
			def.Root.CFrame = CFrame.lookAt(recoverPos, recoverPos + def.Facing)
			def.State = "StandUp"
			def.StateEndTime = now + (Config.Actions.Launch.TackleStandUpDuration or 0.55)
			setDefenderAnim(def, "StandUp", 0)
			emitDefenderVFX(def, "DustPuff", 4)
		end
		return
	end

	local targetPlayer: Player? = nil
	local targetRoot: BasePart? = nil
	local targetDist = math.huge
	local defPos = def.Root.Position

	for _, p in practicePlayers do
		local c = p.Character
		local r = if c then (c:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		if r then
			local d = Vector3.new(r.Position.X - defPos.X, 0, r.Position.Z - defPos.Z).Magnitude
			if d < targetDist then
				targetDist = d
				targetPlayer = p
				targetRoot = r
			end
		end
	end

	if def.State == "Slide" then
		local slideCfg = Config.Actions.SlideTackle
		local remain = math.max(0, def.StateEndTime - now)
		local ratio = math.clamp(remain / math.max(slideCfg.SlideDuration, 0.1), 0.25, 1)
		def.Vel = def.SlideDir * (30 * ratio)
		def.Facing = def.SlideDir

		if not def.SlideHitTarget and targetPlayer and targetRoot then
			local tChar = targetPlayer.Character
			local alreadyRag = tChar ~= nil and (tChar:GetAttribute("IsRagdolled") == true or tChar:GetAttribute("AnimState") == "Launched")
			if not alreadyRag and not isPlayerSkillImmune(targetPlayer) then
				local diff = Vector3.new(targetRoot.Position.X - defPos.X, 0, targetRoot.Position.Z - defPos.Z)
				if diff.Magnitude <= 6.8 and targetRoot.Position.Y <= 7.5 then
					def.SlideHitTarget = true
					local awayDir = if diff.Magnitude > 0.1 then diff.Unit else def.SlideDir
					local launchDir = ShotPhysics.flatUnit(def.SlideDir * 0.72 + awayDir * 0.28)

					if ballOwner == targetPlayer and practiceBall and practiceBall.Parent then
						setPracticeOwner(nil)
						local knockVel = (def.SlideDir + Vector3.new(0, 0.08, 0)).Unit * (slideCfg.DeflectPower or 20)
						practiceBall.AssemblyLinearVelocity = knockVel
						pickupLockUntil = now + 0.35
					end

					playerPickupLockUntil[targetPlayer] = now + 2.6
					playerTackleGraceUntil[targetPlayer] = now + 3.4
					if onLaunchPlayer then
						onLaunchPlayer(targetPlayer, launchDir, "SlideTackle")
					end
				end
			end
		end

		if now >= def.StateEndTime then
			def.State = "SlideFall"
			def.StateEndTime = now + (slideCfg.FallDuration or 0.30)
			setDefenderAnim(def, "Fall", 0)
			emitDefenderVFX(def, "DustPuff", 4)
		end
	elseif def.State == "SlideFall" then
		def.Vel *= math.exp(-6 * dt)
		if now >= def.StateEndTime then
			def.State = "StandUp"
			def.StateEndTime = now + (Config.Actions.SlideTackle.StandUpDuration or 0.42)
			setDefenderAnim(def, "StandUp", 0)
		end
	elseif def.State == "Poke" then
		def.Vel *= math.exp(-8 * dt)
		if now >= def.StateEndTime then
			def.State = "Free"
			setDefenderAnim(def, "Idle", 0)
		end
	elseif def.State == "StandUp" then
		def.Vel = Vector3.zero
		if now >= def.StateEndTime then
			def.State = "Free"
			setDefenderAnim(def, "Idle", 0)
		end
	else
		if targetPlayer and targetRoot then
			local tChar = targetPlayer.Character
			local targetIsRagdolled = tChar ~= nil
				and (tChar:GetAttribute("IsRagdolled") == true
					or tChar:GetAttribute("AnimState") == "Launched"
					or tChar:GetAttribute("AnimState") == "StandUp")

			local tVel = targetRoot.AssemblyLinearVelocity
			local leadTime = math.clamp(targetDist / 30, 0, 0.25)
			local chaseX = targetRoot.Position.X + tVel.X * leadTime
			local chaseZ = targetRoot.Position.Z + tVel.Z * leadTime
			local toTarget = Vector3.new(chaseX - defPos.X, 0, chaseZ - defPos.Z)
			local flatDir = if toTarget.Magnitude > 0.1 then toTarget.Unit else def.Facing

			if targetIsRagdolled then
				local holdVel = if targetDist < 10 then -flatDir * 6.5 else Vector3.zero
				def.Vel = def.Vel:Lerp(holdVel, 1 - math.exp(-7 * dt))
				def.Facing = ShotPhysics.flatUnit(def.Facing:Lerp(flatDir, 1 - math.exp(-10 * dt)))
				def.Model:SetAttribute("IsSprinting", false)
			else
				local canTackle = (now >= def.TackleReadyAt)
					and (now >= (playerTackleGraceUntil[targetPlayer] or 0))
					and (targetRoot.Position.Y <= 7.0)

				if canTackle and targetDist <= 11.5 then
					local wantSlide = (targetDist >= 5.2) or (math.random() < 0.62)
					if wantSlide then
						def.State = "Slide"
						def.StateEndTime = now + (Config.Actions.SlideTackle.SlideDuration or 0.46)
						def.SlideDir = flatDir
						def.Facing = flatDir
						def.SlideHitTarget = false
						def.TackleReadyAt = now + 3.2
						setDefenderAnim(def, "SlideTackle", 0)
						emitDefenderVFX(def, "GrassFlecks", 5)
					elseif targetDist <= 6.2 then
						def.State = "Poke"
						def.StateEndTime = now + 0.45
						def.Facing = flatDir
						def.Vel = flatDir * 17
						def.TackleReadyAt = now + 2.2
						setDefenderAnim(def, "StandingTackle", 0)
						emitDefenderVFX(def, "GrassFlecks", 4)

						if ballOwner == targetPlayer and not isPlayerSkillImmune(targetPlayer) and practiceBall and practiceBall.Parent then
							setPracticeOwner(nil)
							practiceBall.AssemblyLinearVelocity = (flatDir + Vector3.new(0, 0.05, 0)).Unit * 16
							pickupLockUntil = now + 0.25
							playerPickupLockUntil[targetPlayer] = now + 0.70
						end
					end
				end

				if def.State == "Free" then
					local sprintSpd = 15.6
					local pressSpd = 13.4
					local desiredSpd = if targetDist > 12 then sprintSpd elseif targetDist > 3.6 then pressSpd else 0
					local desiredVel = flatDir * desiredSpd
					def.Vel = def.Vel:Lerp(desiredVel, 1 - math.exp(-8 * dt))
					def.Facing = ShotPhysics.flatUnit(def.Facing:Lerp(flatDir, 1 - math.exp(-12 * dt)))
					def.Model:SetAttribute("IsSprinting", targetDist > 12 and def.Vel.Magnitude > 13.0)
				end
			end
		else
			def.Vel *= math.exp(-8 * dt)
			def.Model:SetAttribute("IsSprinting", false)
		end
	end

	local nx, nz = clampPracticeXZ(defPos.X + def.Vel.X * dt, defPos.Z + def.Vel.Z * dt)
	local finalPos = Vector3.new(nx, STANDING_Y, nz)
	def.Root.CFrame = CFrame.lookAt(finalPos, finalPos + def.Facing)
	def.Model:SetAttribute("MoveSpeed", def.Vel.Magnitude)
end

-- =============================================================================
-- PUBLIC API
-- =============================================================================
function PracticeManager.setLaunchPlayerCallback(cb: (player: Player, impulseDir: Vector3, launchKind: string?) -> ())
	onLaunchPlayer = cb
end

function PracticeManager.setDefenderEnabled(enabled: boolean)
	defenderEnabled = enabled
	Workspace:SetAttribute("PracticeDefenderEnabled", enabled)
	if enabled then
		if #getActivePracticePlayers() > 0 then
			spawnDefender()
		end
	else
		destroyDefender()
	end
end

function PracticeManager.toggleDefender()
	PracticeManager.setDefenderEnabled(not defenderEnabled)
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
	playerPickupLockUntil[player] = 0
	playerSkillReadyAt[player] = 0
	playerTackleGraceUntil[player] = os.clock() + 1.2
	activePracticeSlides[player] = nil
	lastFlicker = nil

	if practiceBall and practiceBall.Parent then
		practiceBall.Anchored = false
		practiceBall.CFrame = CFrame.new(ARENA_ORIGIN + Vector3.new(0, BALL_RADIUS + 0.08, 0))
		practiceBall.AssemblyLinearVelocity = Vector3.zero
		practiceBall.AssemblyAngularVelocity = Vector3.zero
		if aeroForce then
			aeroForce.Force = Vector3.zero
		end
		if practiceTrail then
			practiceTrail.Enabled = false
		end
	end

	local char = player.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if char and root then
		if char:GetAttribute("IsRagdolled") == true then
			RagdollUtil.setRagdoll(char, false)
		end
		local cf = PracticeManager.getSpawnCF()
		char:PivotTo(cf)
		ActiveRagdollRig.snapLimbsToRoot(char)
		ActiveRagdollRig.resetVelocities(char)
		ActiveRagdollRig.stabilizeRootAtCFrame(char, cf)
		ActiveRagdollRig.setNetworkOwner(char, player)
		char:SetAttribute("AnimState", "Idle")
		char:SetAttribute("AnimStartTime", Workspace:GetServerTimeNow())
		char:SetAttribute("SkillImmuneUntil", 0)
		char:SetAttribute("ActiveSkillName", "")
		char:SetAttribute("MoveSpeed", 0)
		char:SetAttribute("IsSprinting", false)
		char:SetAttribute("ChargeAlpha", 0)
	end

	if defenderEnabled then
		resetDefenderPosition()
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
		ActiveRagdollRig.snapLimbsToRoot(char)
		ActiveRagdollRig.resetVelocities(char)
		ActiveRagdollRig.stabilizeRootAtCFrame(char, cf)
		ActiveRagdollRig.setNetworkOwner(char, player)
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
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
		char:SetAttribute("SkillImmuneUntil", 0)
		char:SetAttribute("ActiveSkillName", "")
	end

	PracticeManager.resetDrill(player)
end

function PracticeManager.exitPlayer(player: Player)
	player:SetAttribute("PracticeMode", false)
	playerPickupLockUntil[player] = nil
	playerTackleGraceUntil[player] = nil
	playerSkillReadyAt[player] = nil
	activePracticeSlides[player] = nil
	local char = player.Character
	if char and char.Parent then
		char:SetAttribute("SkillImmuneUntil", 0)
		char:SetAttribute("ActiveSkillName", "")
	end
	if ballOwner == player then
		setPracticeOwner(nil)
	end
	if #getActivePracticePlayers() == 0 then
		destroyDefender()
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

	if char and (char:GetAttribute("IsRagdolled") == true or char:GetAttribute("AnimState") == "Launched") then
		return
	end

	local now = os.clock()

	if actionName == "SkillMove" then
		if ballOwner ~= player then
			return
		end
		local skillName = data.skill
		if skillName ~= "BallRoll" and skillName ~= "Elastico" then
			return
		end
		local skillsCfg = Config.Actions.Skills
		local moveCfg = if skillsCfg then (if skillName == "Elastico" then skillsCfg.Elastico else skillsCfg.BallRoll) else nil
		local moveDur = if moveCfg then (moveCfg.Duration or 0.48) else 0.48
		local postCd = if skillsCfg then (skillsCfg.Cooldown or 0.5) else 0.5
		local immuneDur = if skillsCfg then (skillsCfg.ImmunityDuration or 1.0) else 1.0
		if now < ((playerSkillReadyAt[player] or 0) - 0.10) then
			return
		end
		playerSkillReadyAt[player] = now + moveDur + postCd
		if char then
			char:SetAttribute("ActiveSkillName", skillName)
			char:SetAttribute("SkillImmuneUntil", Workspace:GetServerTimeNow() + immuneDur)
		end
		return
	end

	if actionName == "ClaimBall" then
		if ballOwner ~= nil or now < pickupLockUntil or now < (playerPickupLockUntil[player] or 0) then
			return
		end
		local pos = ball.Position
		local vel = ball.AssemblyLinearVelocity
		local serverFlatDist = Vector3.new(pos.X - root.Position.X, 0, pos.Z - root.Position.Z).Magnitude
		local relY = pos.Y - (root.Position.Y - 3.68)
		if serverFlatDist <= 11.5 and relY >= -0.5 and relY <= (Config.Ball.ClaimMaxHeight or 6.4) and vel.Magnitude <= (Config.Ball.ClaimMaxSpeed or 80) then
			local trapKind = if relY >= (Config.Ball.ChestControlMinHeight or 3.75)
				then "ChestControl"
				elseif relY >= (Config.Ball.KneeControlMinHeight or 2.05) then "KneeControl"
				else "Foot"
			setPracticeOwner(player, trapKind)
		end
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
	local pressTime = if typeof(data.pressTime) == "number" then data.pressTime else nil

	if actionName == "Shoot" then
		local dist = (ball.Position - root.Position).Magnitude
		local isOwner = (ballOwner == player)
		if not isOwner and dist > 15.0 then
			return
		end

		local shotKind = if isPowerShot
			then "PowerShot"
			elseif curveSign ~= 0 then "CurveShot"
			else "NormalShot"
		local vel, spin = ShotPhysics.computeShot(aimDir, charge, shotKind, curveSign, flatSpeed)
		local origin = if typeof(data.launchOrigin) == "Vector3" and (data.launchOrigin - root.Position).Magnitude <= 11.5
			then data.launchOrigin
			else ShotPhysics.computeLaunchOrigin(root.Position, aimDir)

		if isOwner and pressTime then
			local netLag = math.clamp(Workspace:GetServerTimeNow() - pressTime, 0, 0.20)
			local leadDt = netLag + 0.025
			if leadDt > 0.005 then
				local advPos, advVel, advSpin = ShotPhysics.advanceFreeBall(origin, vel, spin, leadDt)
				local limX = (Config.Pitch.Width * 0.5) - BALL_RADIUS - 0.1
				local limZ = (Config.Pitch.Length * 0.5) - 2.0
				origin = Vector3.new(
					math.clamp(advPos.X, -limX, limX),
					math.max(advPos.Y, BALL_RADIUS + 0.04),
					ARENA_ORIGIN.Z + math.clamp(advPos.Z - ARENA_ORIGIN.Z, -limZ, limZ)
				)
				vel = advVel
				spin = advSpin
			end
		end

		setPracticeOwner(nil)
		pickupLockUntil = now + 0.34
		ball.CFrame = CFrame.new(origin) * ball.CFrame.Rotation
		ball.AssemblyLinearVelocity = vel
		ballSpin = spin
		if practiceTrail then
			practiceTrail.Enabled = vel.Magnitude >= 36
		end
		local flatVel = Vector3.new(vel.X, 0, vel.Z)
		local fSpd = flatVel.Magnitude
		local rollAng = if fSpd > 0.5
			then Vector3.yAxis:Cross(flatVel / fSpd) * (fSpd / BALL_RADIUS)
			else Vector3.zero
		ball.AssemblyAngularVelocity = rollAng + Vector3.new(0, spin.Y * 0.75, 0)
		if aeroForce then
			local isG = origin.Y <= (BALL_RADIUS + 0.16) and math.abs(vel.Y) < 2.2
			aeroForce.Force = computePracticeAeroForce(origin, vel, spin, isG, ball.AssemblyMass)
		end
	elseif actionName == "FlickUp" then
		local dist = (ball.Position - root.Position).Magnitude
		if ballOwner ~= player and dist > 9.5 then
			return
		end
		local vel, spin = ShotPhysics.computeFlickUp(aimDir, carryVel)
		local origin = if typeof(data.launchOrigin) == "Vector3" and (data.launchOrigin - root.Position).Magnitude <= 11.5
			then data.launchOrigin
			else Vector3.new(ball.Position.X, math.max(ball.Position.Y, BALL_RADIUS + 0.42), ball.Position.Z)

		local netLag = if pressTime then math.clamp(Workspace:GetServerTimeNow() - pressTime, 0, 0.25) else 0
		local leadDt = netLag + (Config.Actions.FlickUp.ServerLeadBuffer or 0.065)
		if leadDt > 0.005 then
			origin, vel, spin = ShotPhysics.advanceFreeBall(origin, vel, spin, leadDt)
		end

		setPracticeOwner(nil)
		pickupLockUntil = now + 0.35
		lastFlicker = player
		flickStartedAt = now - netLag
		flickLockUntil = now + 2.0
		ball.CFrame = CFrame.new(origin) * ball.CFrame.Rotation
		ball.AssemblyLinearVelocity = vel
		ballSpin = spin
		if practiceTrail then
			practiceTrail.Enabled = false
		end
		ball.AssemblyAngularVelocity = spin * 0.75
		if aeroForce then
			aeroForce.Force = computePracticeAeroForce(origin, vel, spin, false, ball.AssemblyMass)
		end
	elseif actionName == "StandingTackle" then
		local cfg = Config.Actions.StandingTackle
		local flatDir = ShotPhysics.flatUnit(aimDir)
		if ballOwner ~= player and not isPlayerSkillImmune(ballOwner) and (ball.Position - root.Position).Magnitude <= (cfg.Range + 1.5) and ball.Position.Y <= 4.6 then
			setPracticeOwner(nil)
			ball.AssemblyLinearVelocity = (flatDir + Vector3.new(0, cfg.Lift, 0)).Unit * cfg.PokePower
			pickupLockUntil = now + 0.25
		end
	elseif actionName == "SlideTackle" then
		activePracticeSlides[player] = {
			endTime = now + (Config.Actions.SlideTackle.SlideDuration or 0.46),
			dir = ShotPhysics.flatUnit(aimDir),
			hitBall = false,
			hitDefender = false,
		}
	end
end

RunService.Heartbeat:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.05)
	local now = os.clock()
	local practicePlayers = getActivePracticePlayers()

	stepPracticeDefender(clampedDt, now, practicePlayers)

	local slideHitRange = Config.Actions.SlideTackle.PlayerHitRange or 7.8
	for player, slide in activePracticeSlides do
		if now >= slide.endTime or not player.Parent or player:GetAttribute("PracticeMode") ~= true then
			activePracticeSlides[player] = nil
		else
			local char = player.Character
			local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
			if root then
				if not slide.hitBall and practiceBall and practiceBall.Parent and ballOwner ~= player and not isPlayerSkillImmune(ballOwner) then
					if (practiceBall.Position - root.Position).Magnitude <= (Config.Actions.SlideTackle.Range + 1.5) and practiceBall.Position.Y <= 4.6 then
						slide.hitBall = true
						setPracticeOwner(nil)
						practiceBall.AssemblyLinearVelocity = (slide.dir + Vector3.new(0, Config.Actions.SlideTackle.Lift, 0)).Unit * Config.Actions.SlideTackle.DeflectPower
						pickupLockUntil = now + 0.25
					end
				end

				if not slide.hitDefender and defender and defender.Model.Parent and defender.State ~= "Ragdoll" then
					local diff = Vector3.new(defender.Root.Position.X - root.Position.X, 0, defender.Root.Position.Z - root.Position.Z)
					if diff.Magnitude <= slideHitRange then
						slide.hitDefender = true
						local awayDir = if diff.Magnitude > 0.1 then diff.Unit else slide.dir
						local launchDir = ShotPhysics.flatUnit(slide.dir * 0.72 + awayDir * 0.28)
						launchDefenderRagdoll(defender, launchDir, now)
					end
				end
			end
		end
	end

	local ball = practiceBall
	if not ball or not ball.Parent then
		return
	end

	if ballOwner ~= nil then
		local oChar = ballOwner.Character
		local oRag = oChar ~= nil and (oChar:GetAttribute("IsRagdolled") == true or oChar:GetAttribute("AnimState") == "Launched")
		if not ballOwner.Parent or ballOwner:GetAttribute("PracticeMode") ~= true or oRag then
			setPracticeOwner(nil)
		end
		return
	end

	local pos = ball.Position
	local vel = ball.AssemblyLinearVelocity
	if practiceTrail and practiceTrail.Enabled and vel.Magnitude < 32 then
		practiceTrail.Enabled = false
	end

	local isGrounded = (pos.Y <= (BALL_RADIUS + 0.16)) and (math.abs(vel.Y) < 2.2)
	local spinDecay = if isGrounded then Config.Ball.SpinDecayGround else Config.Ball.SpinDecayAir
	ballSpin *= math.exp(-spinDecay * clampedDt)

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
	end

	if bounced then
		ball.CFrame = CFrame.new(pos) * ball.CFrame.Rotation
		ball.AssemblyLinearVelocity = vel
	elseif aeroForce then
		local flatSpd = Vector3.new(vel.X, 0, vel.Z).Magnitude
		if isGrounded and flatSpd > 0.01 and flatSpd < 0.35 then
			aeroForce.Force = Vector3.zero
			ball.AssemblyLinearVelocity = Vector3.new(0, vel.Y, 0)
		else
			aeroForce.Force = computePracticeAeroForce(pos, vel, ballSpin, isGrounded, ball.AssemblyMass)
		end
	end

	if now < pickupLockUntil then
		return
	end

	for _, p in practicePlayers do
		if now < (playerPickupLockUntil[p] or 0) then
			continue
		end
		local c = p.Character
		local r = if c then (c:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		if not c or not r then
			continue
		end
		local animState = (c:GetAttribute("AnimState") :: string?) or "Idle"
		if c:GetAttribute("IsRagdolled") == true or animState == "Launched" or animState == "StandUp" or animState == "SlideTackle" then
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
		local relY = pos.Y - (r.Position.Y - 3.68)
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
