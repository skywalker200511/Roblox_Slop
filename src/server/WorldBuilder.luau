--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local WorldBuilder = {}

local FOLIAGE_COLORS = {
	Color3.fromRGB(46, 125, 50),
	Color3.fromRGB(56, 142, 60),
	Color3.fromRGB(67, 160, 71),
}

local function createGroundPlane(parent: Instance): Part
	local planeSize = Config.World.PlaneSize

	local plane = Instance.new("Part")
	plane.Name = "GroundPlane"
	plane.Size = planeSize
	-- Place top surface flush at Y = 0
	plane.Position = Vector3.new(0, -planeSize.Y / 2, 0)
	plane.Anchored = true
	plane.Material = Enum.Material.Grass
	plane.Color = Color3.fromRGB(75, 151, 75)
	plane.TopSurface = Enum.SurfaceType.Smooth
	plane.BottomSurface = Enum.SurfaceType.Smooth
	plane.Parent = parent

	return plane
end

local function ensureSpawnLocation(parent: Instance): SpawnLocation
	local existing = Workspace:FindFirstChildOfClass("SpawnLocation")
	if existing then
		return existing
	end

	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "SpawnLocation"
	spawnLocation.Size = Vector3.new(12, 1, 12)
	spawnLocation.Position = Vector3.new(0, 0.5, 0)
	spawnLocation.Anchored = true
	spawnLocation.Material = Enum.Material.SmoothPlastic
	spawnLocation.Color = Color3.fromRGB(163, 162, 165)
	spawnLocation.TopSurface = Enum.SurfaceType.Smooth
	spawnLocation.Parent = parent

	return spawnLocation
end

local function createTree(index: number, x: number, z: number, rng: Random): Model
	local tree = Instance.new("Model")
	tree.Name = "Tree_" .. tostring(index)

	local trunkHeight = rng:NextNumber(8, 14)
	local trunkDiameter = rng:NextNumber(1.6, 2.4)

	local trunk = Instance.new("Part")
	trunk.Name = "Trunk"
	trunk.Shape = Enum.PartType.Cylinder
	-- In Roblox, a Cylinder's length runs along its local X-axis
	trunk.Size = Vector3.new(trunkHeight, trunkDiameter, trunkDiameter)
	trunk.CFrame = CFrame.new(x, trunkHeight / 2, z) * CFrame.Angles(0, 0, math.rad(90))
	trunk.Anchored = true
	trunk.Material = Enum.Material.Wood
	trunk.Color = Color3.fromRGB(109, 76, 65)
	trunk.Parent = tree

	local baseCanopySize = rng:NextNumber(8, 12)
	local canopyColor = FOLIAGE_COLORS[rng:NextInteger(1, #FOLIAGE_COLORS)]

	-- Main canopy
	local mainCanopy = Instance.new("Part")
	mainCanopy.Name = "CanopyMain"
	mainCanopy.Shape = Enum.PartType.Ball
	mainCanopy.Size = Vector3.new(baseCanopySize, baseCanopySize, baseCanopySize)
	mainCanopy.Position = Vector3.new(x, trunkHeight + baseCanopySize * 0.25, z)
	mainCanopy.Anchored = true
	mainCanopy.Material = Enum.Material.Grass
	mainCanopy.Color = canopyColor
	mainCanopy.Parent = tree

	-- Secondary upper/offset foliage clusters for a fuller look
	for clusterIndex = 1, 2 do
		local clusterSize = baseCanopySize * rng:NextNumber(0.55, 0.75)
		local angle = rng:NextNumber(0, math.pi * 2)
		local offsetDist = baseCanopySize * 0.25

		local cluster = Instance.new("Part")
		cluster.Name = "CanopyCluster_" .. tostring(clusterIndex)
		cluster.Shape = Enum.PartType.Ball
		cluster.Size = Vector3.new(clusterSize, clusterSize, clusterSize)
		cluster.Position = Vector3.new(
			x + math.cos(angle) * offsetDist,
			trunkHeight + baseCanopySize * 0.45 + rng:NextNumber(-0.5, 1.5),
			z + math.sin(angle) * offsetDist
		)
		cluster.Anchored = true
		cluster.Material = Enum.Material.Grass
		cluster.Color = canopyColor
		cluster.Parent = tree
	end

	tree.PrimaryPart = trunk
	return tree
end

function WorldBuilder.build()
	-- Remove default Baseplate if present to avoid overlap with GroundPlane
	local defaultBaseplate = Workspace:FindFirstChild("Baseplate")
	if defaultBaseplate then
		defaultBaseplate:Destroy()
	end

	-- Clear any previous generated world
	local existingWorld = Workspace:FindFirstChild("World")
	if existingWorld then
		existingWorld:Destroy()
	end

	local worldFolder = Instance.new("Folder")
	worldFolder.Name = "World"
	worldFolder.Parent = Workspace

	createGroundPlane(worldFolder)
	ensureSpawnLocation(worldFolder)

	local treesFolder = Instance.new("Folder")
	treesFolder.Name = "Trees"
	treesFolder.Parent = worldFolder

	local rng = Random.new(Config.World.Seed)
	local halfX = (Config.World.PlaneSize.X / 2) - 10
	local halfZ = (Config.World.PlaneSize.Z / 2) - 10
	local clearRadius = Config.World.SpawnClearRadius
	local minSpacing = Config.World.MinTreeSpacing

	local placedPositions: { Vector2 } = {}
	local maxAttempts = Config.World.TreeCount * 10
	local attempts = 0

	while #placedPositions < Config.World.TreeCount and attempts < maxAttempts do
		attempts += 1
		local x = rng:NextNumber(-halfX, halfX)
		local z = rng:NextNumber(-halfZ, halfZ)
		local candidate = Vector2.new(x, z)

		-- Keep spawn area clear
		if candidate.Magnitude < clearRadius then
			continue
		end

		-- Avoid overlapping other trees
		local tooClose = false
		for _, pos in placedPositions do
			if (candidate - pos).Magnitude < minSpacing then
				tooClose = true
				break
			end
		end

		if not tooClose then
			table.insert(placedPositions, candidate)
			local tree = createTree(#placedPositions, x, z, rng)
			tree.Parent = treesFolder
		end
	end
end

return WorldBuilder
