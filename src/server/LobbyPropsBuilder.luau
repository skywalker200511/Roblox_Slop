--!strict
-- Builds dressing room lockers, benches, side tables, tactic boards,
-- water/hydration stations, and decorative props along the Red (-X)
-- and Blue (+X) sides of the circular lobby, with solid collision
-- volumes on benches, lockers, and side props so players cannot walk
-- through solid dressing room furniture.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local LobbyPropsBuilder = {}

local function makeProp(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	Parent: Instance,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Size = props.Size
	p.CFrame = props.CFrame
	p.Anchored = true
	p.Color = props.Color
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Reflectance = 0
	p.Transparency = props.Transparency or 0
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.Parent
	return p
end

local function buildLockerUnit(
	parent: Instance,
	name: string,
	cf: CFrame,
	teamColor: Color3,
	accentColor: Color3,
	slotNum: number
)
	local unit = Instance.new("Model")
	unit.Name = name
	unit.Parent = parent

	local bodyCol = Color3.fromRGB(104, 110, 122)
	local benchCol = Color3.fromRGB(148, 116, 86)
	local doorCol = teamColor:Lerp(Color3.fromRGB(130, 136, 148), 0.35)

	-- Solid locker cabinet base & backing
	makeProp({
		Name = "CabinetBack",
		Size = Vector3.new(4.2, 10.5, 0.45),
		CFrame = cf * CFrame.new(0, 5.25, -1.25),
		Color = bodyCol,
		Material = Enum.Material.Slate,
		Parent = unit,
	})
	makeProp({
		Name = "SideDividerL",
		Size = Vector3.new(0.28, 10.5, 2.3),
		CFrame = cf * CFrame.new(-2.0, 5.25, -0.15),
		Color = bodyCol,
		Material = Enum.Material.Slate,
		Parent = unit,
	})
	makeProp({
		Name = "SideDividerR",
		Size = Vector3.new(0.28, 10.5, 2.3),
		CFrame = cf * CFrame.new(2.0, 5.25, -0.15),
		Color = bodyCol,
		Material = Enum.Material.Slate,
		Parent = unit,
	})
	makeProp({
		Name = "UpperCubbyDoor",
		Size = Vector3.new(3.7, 2.2, 0.24),
		CFrame = cf * CFrame.new(0, 9.2, 0.88),
		Color = doorCol,
		Material = Enum.Material.Slate,
		Parent = unit,
	})
	makeProp({
		Name = "LowerCubbyDoor",
		Size = Vector3.new(3.7, 2.0, 0.24),
		CFrame = cf * CFrame.new(0, 1.1, 0.88),
		Color = doorCol,
		Material = Enum.Material.Slate,
		Parent = unit,
	})
	makeProp({
		Name = "HeaderStripe",
		Size = Vector3.new(3.7, 0.22, 0.14),
		CFrame = cf * CFrame.new(0, 7.9, 0.96),
		Color = accentColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = unit,
	})

	-- Solid dressing room bench seat + legs in front of locker
	makeProp({
		Name = "BenchSeat",
		Size = Vector3.new(4.1, 0.42, 1.45),
		CFrame = cf * CFrame.new(0, 1.95, 2.55),
		Color = benchCol,
		Material = Enum.Material.Wood,
		Parent = unit,
	})
	for _, lx in { -1.65, 1.65 } do
		makeProp({
			Name = if lx < 0 then "BenchLegL" else "BenchLegR",
			Size = Vector3.new(0.26, 1.75, 1.25),
			CFrame = cf * CFrame.new(lx, 0.88, 2.55),
			Color = Color3.fromRGB(84, 90, 102),
			Material = Enum.Material.Slate,
			Parent = unit,
		})
	end

	-- Squad number badge above cubby
	local badgePart = makeProp({
		Name = "SquadNumberBadge",
		Size = Vector3.new(1.1, 0.72, 0.14),
		CFrame = cf * CFrame.new(0, 7.25, 0.98),
		Color = Color3.fromRGB(36, 42, 54),
		Material = Enum.Material.Slate,
		CanCollide = false,
		Parent = unit,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(128, 84)
	gui.Parent = badgePart

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = tostring(slotNum)
	lbl.TextColor3 = accentColor
	lbl.TextScaled = true
	lbl.Parent = gui
end

local function buildSideTable(parent: Instance, name: string, cf: CFrame, accentColor: Color3)
	local tbl = Instance.new("Model")
	tbl.Name = name
	tbl.Parent = parent

	makeProp({
		Name = "TableTop",
		Size = Vector3.new(3.6, 0.34, 2.2),
		CFrame = cf * CFrame.new(0, 3.1, 0),
		Color = Color3.fromRGB(148, 116, 86),
		Material = Enum.Material.Wood,
		Parent = tbl,
	})
	makeProp({
		Name = "TableTrim",
		Size = Vector3.new(3.68, 0.10, 2.28),
		CFrame = cf * CFrame.new(0, 2.92, 0),
		Color = accentColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = tbl,
	})
	for _, sx in { -1.45, 1.45 } do
		for _, sz in { -0.82, 0.82 } do
			makeProp({
				Name = "TableLeg",
				Size = Vector3.new(0.24, 2.9, 0.24),
				CFrame = cf * CFrame.new(sx, 1.45, sz),
				Color = Color3.fromRGB(84, 90, 102),
				Material = Enum.Material.Slate,
				Parent = tbl,
			})
		end
	end
end

function LobbyPropsBuilder.build(
	parent: Instance,
	center: Vector3,
	radius: number,
	segments: number,
	redIndices: { number },
	blueIndices: { number }
)
	local cfg = Config.Lobby
	local propsFolder = Instance.new("Folder")
	propsFolder.Name = "DressingRoomProps"
	propsFolder.Parent = parent

	local dTheta = (2 * math.pi) / segments

	for idx, segIndex in blueIndices do
		local theta = (segIndex + 0.5) * dTheta
		local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
		local pos = center + radial * (radius - 1.55)
		local cf = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))
		buildLockerUnit(propsFolder, "BlueLocker_" .. tostring(idx), cf, cfg.BlueColor, cfg.BlueAccent, idx)
	end

	for idx, segIndex in redIndices do
		local theta = (segIndex + 0.5) * dTheta
		local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
		local pos = center + radial * (radius - 1.55)
		local cf = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))
		buildLockerUnit(propsFolder, "RedLocker_" .. tostring(idx), cf, cfg.RedColor, cfg.RedAccent, idx)
	end

	-- Solid side tables & hydration dispensers on both team sides
	local blueSideCF = CFrame.lookAt(center + Vector3.new(38, 0, -14), center)
	buildSideTable(propsFolder, "BlueSideTable", blueSideCF, cfg.BlueAccent)

	local redSideCF = CFrame.lookAt(center + Vector3.new(-38, 0, -14), center)
	buildSideTable(propsFolder, "RedSideTable", redSideCF, cfg.RedAccent)

	local blueCoolerCF = CFrame.lookAt(center + Vector3.new(38, 0, 14), center)
	makeProp({
		Name = "BlueHydrationStand",
		Size = Vector3.new(2.2, 4.4, 2.2),
		CFrame = blueCoolerCF * CFrame.new(0, 2.2, 0),
		Color = Color3.fromRGB(92, 102, 118),
		Material = Enum.Material.Slate,
		Parent = propsFolder,
	})
	makeProp({
		Name = "BlueCoolerTop",
		Size = Vector3.new(1.8, 0.35, 1.8),
		CFrame = blueCoolerCF * CFrame.new(0, 4.55, 0),
		Color = cfg.BlueColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = propsFolder,
	})

	local redCoolerCF = CFrame.lookAt(center + Vector3.new(-38, 0, 14), center)
	makeProp({
		Name = "RedHydrationStand",
		Size = Vector3.new(2.2, 4.4, 2.2),
		CFrame = redCoolerCF * CFrame.new(0, 2.2, 0),
		Color = Color3.fromRGB(92, 102, 118),
		Material = Enum.Material.Slate,
		Parent = propsFolder,
	})
	makeProp({
		Name = "RedCoolerTop",
		Size = Vector3.new(1.8, 0.35, 1.8),
		CFrame = redCoolerCF * CFrame.new(0, 4.55, 0),
		Color = cfg.RedColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = propsFolder,
	})
end

return LobbyPropsBuilder
