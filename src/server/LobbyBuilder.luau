--!strict
-- Grey-Textured Circular Domed Dressing Room Lobby Builder:
-- - Medium-grey architectural dressing room (smooth 64-segment solid curved Concrete
--   walls & dome, Slate floor, Fabric floor tracks) with distinct vibrant Red (-X) &
--   Blue (+X) team halves, staggered Z-fight-free circular floor/dais elevations,
--   flush curved wall headers (zero clipping), balanced low-overlap matte indoor
--   lighting, and rear Showpiece pedestals.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local LobbyBrainrotBuilder = require(script.Parent.LobbyBrainrotBuilder)
local LobbyCenterTable = require(script.Parent.LobbyCenterTable)
local LobbyEnterDoor = require(script.Parent.LobbyEnterDoor)
local LobbyMatchTV = require(script.Parent.LobbyMatchTV)
local LobbyPropsBuilder = require(script.Parent.LobbyPropsBuilder)
local LobbyShowpieceBuilder = require(script.Parent.LobbyShowpieceBuilder)

local LobbyBuilder = {}

export type LobbyRefs = {
	Root: Folder,
	Center: Vector3,
	Radius: number,
	WallHeight: number,
	DomeHeight: number,
	CenterTablePos: Vector3,
	CenterTable: any,
	MatchTV: any,
	EnterDoor: any,
	TVMountCF: CFrame,
	DoorMountCF: CFrame,
	RedLockerIndices: { number },
	BlueLockerIndices: { number },
}

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame?,
	Position: Vector3?,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	CanQuery: boolean?,
	CanTouch: boolean?,
	CastShadow: boolean?,
	Shape: Enum.PartType?,
	Parent: Instance,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Size = props.Size
	p.Anchored = true
	p.Color = props.Color
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Reflectance = 0
	p.Transparency = props.Transparency or 0
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else false
	p.CanQuery = if props.CanQuery ~= nil then props.CanQuery else false
	p.CanTouch = if props.CanTouch ~= nil then props.CanTouch else false
	p.CastShadow = if props.CastShadow ~= nil then props.CastShadow else false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then
		p.Shape = props.Shape
	end
	if props.CFrame then
		p.CFrame = props.CFrame
	elseif props.Position then
		p.Position = props.Position
	end
	p.Parent = props.Parent
	return p
end

-- Task 3: Builds a multi-segment curved wall banner that follows the circular
-- dressing room wall radius flush with zero clipping, slicing one continuous
-- pixel-exact SurfaceGui seamlessly across all arc segments.
local function addCurvedWallSign(
	parent: Instance,
	name: string,
	center: Vector3,
	centerTheta: number,
	frontRadius: number,
	heightY: number,
	arcWidth: number,
	bannerHeight: number,
	segCount: number,
	bgColor: Color3,
	accentColor: Color3,
	titleText: string,
	subtitleText: string
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local thickness = 0.24
	local totalAngle = arcWidth / frontRadius
	local dA = totalAngle / segCount
	local segW = 2 * frontRadius * math.tan(dA * 0.5) + 0.012
	local centerR = frontRadius + thickness * 0.5

	local totalCanvasW = 720
	local segCanvasW = math.floor(totalCanvasW / segCount)
	local canvasH = 192

	for k = 0, segCount - 1 do
		local theta = centerTheta - totalAngle * 0.5 + (k + 0.5) * dA
		local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
		local segPos = Vector3.new(
			center.X + radial.X * centerR,
			center.Y + heightY,
			center.Z + radial.Z * centerR
		)
		local segCF = CFrame.lookAt(segPos, Vector3.new(center.X, center.Y + heightY, center.Z))

		local segPart = makePart({
			Name = name .. "_Seg_" .. tostring(k + 1),
			Size = Vector3.new(segW, bannerHeight, thickness),
			CFrame = segCF,
			Color = Color3.fromRGB(82, 88, 100),
			Material = Enum.Material.Slate,
			Parent = model,
		})

		local gui = Instance.new("SurfaceGui")
		gui.Name = name .. "Gui_" .. tostring(k + 1)
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(segCanvasW, canvasH)
		gui.LightInfluence = 0.65
		gui.Brightness = 0.85
		gui.ClipsDescendants = true
		gui.Parent = segPart

		local clipRoot = Instance.new("Frame")
		clipRoot.Size = UDim2.fromScale(1, 1)
		clipRoot.BackgroundTransparency = 1
		clipRoot.BorderSizePixel = 0
		clipRoot.ClipsDescendants = true
		clipRoot.Parent = gui

		local frame = Instance.new("Frame")
		frame.Size = UDim2.new(0, totalCanvasW, 0, canvasH)
		frame.Position = UDim2.new(0, -k * segCanvasW, 0, 0)
		frame.BackgroundColor3 = bgColor
		frame.BorderSizePixel = 0
		frame.Parent = clipRoot

		-- Crisp matte top, bottom, and side frame trims (clipped cleanly per slice)
		local topTrim = Instance.new("Frame")
		topTrim.Size = UDim2.new(1, 0, 0, 5)
		topTrim.Position = UDim2.new(0, 0, 0, 0)
		topTrim.BackgroundColor3 = Color3.fromRGB(220, 226, 238)
		topTrim.BorderSizePixel = 0
		topTrim.Parent = frame

		local bar = Instance.new("Frame")
		bar.Size = UDim2.new(1, 0, 0, 14)
		bar.Position = UDim2.new(0, 0, 1, -14)
		bar.BackgroundColor3 = accentColor
		bar.BorderSizePixel = 0
		bar.Parent = frame

		for _, xPos in { 0, totalCanvasW - 6 } do
			local sideTrim = Instance.new("Frame")
			sideTrim.Size = UDim2.new(0, 6, 1, 0)
			sideTrim.Position = UDim2.new(0, xPos, 0, 0)
			sideTrim.BackgroundColor3 = accentColor
			sideTrim.BorderSizePixel = 0
			sideTrim.Parent = frame
		end

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, -48, 0, 96)
		title.Position = UDim2.new(0, 24, 0, 18)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBlack
		title.Text = titleText
		title.TextColor3 = Color3.fromRGB(250, 252, 255)
		title.TextSize = 54
		title.Parent = frame

		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, -48, 0, 40)
		sub.Position = UDim2.new(0, 24, 0, 120)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.GothamBold
		sub.Text = subtitleText
		sub.TextColor3 = accentColor
		sub.TextSize = 26
		sub.Parent = frame
	end
end

-- Strictly layered floor elevations (relative to center.Y) to eliminate all Z-fighting:
--   MainFloorSlab top:   +0.000
--   InnerWalkway top:    +0.030 (odd) / +0.036 (even)
--   FloorTrack top:      +0.056 (odd) / +0.062 (even)
--   FloorRingLine top:   +0.084 (odd) / +0.090 (even)
--   CenterDividers top:  +0.114
--   CenterDaisRim top:   +0.154
--   CenterDaisPad top:   +0.210
--   CenterDaisStrips:    +0.242
local function buildFloor(parent: Instance, center: Vector3, radius: number, segments: number)
	local cfg = Config.Lobby
	local floorFolder = Instance.new("Folder")
	floorFolder.Name = "Floor"
	floorFolder.Parent = parent

	local baseFloor = makePart({
		Name = "MainFloorSlab",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2.0, radius * 2 + 4, radius * 2 + 4),
		CFrame = CFrame.new(center.X, center.Y - 1.0, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(118, 124, 134),
		Material = Enum.Material.Concrete,
		CanCollide = true,
		CanQuery = true,
		Parent = floorFolder,
	})
	baseFloor.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.45, 0.1, 1, 1)

	local dTheta = (2 * math.pi) / segments
	local outerInnerR = 35.5
	local outerOuterR = radius - 0.6
	local innerInnerR = cfg.CenterDaisRadius + 1.2
	local innerOuterR = outerInnerR - 0.6

	for i = 0, segments - 1 do
		local theta = (i + 0.5) * dTheta
		local isBlue = (i < segments / 2)
		local parityStep = if i % 2 == 0 then 0.006 else 0.0
		local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
		local right = Vector3.new(math.cos(theta), 0, math.sin(theta))

		-- Inner slate walkway wedges (staggered even/odd height eliminates corner Z-fighting)
		local inHeight = 0.030 + parityStep
		local rMidIn = (innerInnerR + innerOuterR) * 0.5
		local inWidth = 2 * innerOuterR * math.tan(dTheta * 0.5) + 0.35
		local inDepth = innerOuterR - innerInnerR
		local inPos = center + radial * rMidIn + Vector3.new(0, inHeight * 0.5, 0)
		makePart({
			Name = "InnerWalkway_" .. tostring(i + 1),
			Size = Vector3.new(inWidth, inHeight, inDepth),
			CFrame = CFrame.fromMatrix(inPos, right, Vector3.yAxis, -radial),
			Color = if i % 2 == 0 then Color3.fromRGB(130, 136, 146) else Color3.fromRGB(122, 128, 138),
			Material = Enum.Material.Slate,
			Parent = floorFolder,
		})

		-- Outer Red/Blue fabric floor tracks
		local outHeight = 0.056 + parityStep
		local rMidOut = (outerInnerR + outerOuterR) * 0.5
		local outWidth = 2 * outerOuterR * math.tan(dTheta * 0.5) + 0.35
		local outDepth = outerOuterR - outerInnerR
		local outPos = center + radial * rMidOut + Vector3.new(0, outHeight * 0.5, 0)
		makePart({
			Name = (if isBlue then "Blue" else "Red") .. "FloorTrack_" .. tostring(i + 1),
			Size = Vector3.new(outWidth, outHeight, outDepth),
			CFrame = CFrame.fromMatrix(outPos, right, Vector3.yAxis, -radial),
			Color = if isBlue then cfg.BlueFloorTint else cfg.RedFloorTint,
			Material = Enum.Material.Fabric,
			Parent = floorFolder,
		})

		-- Team accent ring line between inner walkway and outer locker track
		local trimHeight = 0.084 + parityStep
		local trimWidth = 2 * outerInnerR * math.tan(dTheta * 0.5) + 0.25
		local trimPos = center + radial * (outerInnerR - 0.30) + Vector3.new(0, trimHeight * 0.5, 0)
		makePart({
			Name = (if isBlue then "Blue" else "Red") .. "FloorRingLine_" .. tostring(i + 1),
			Size = Vector3.new(trimWidth, trimHeight, 0.72),
			CFrame = CFrame.fromMatrix(trimPos, right, Vector3.yAxis, -radial),
			Color = if isBlue then cfg.BlueColor else cfg.RedColor,
			Material = Enum.Material.SmoothPlastic,
			Parent = floorFolder,
		})
	end

	-- North/South team-split floor divider cleanly above all radial rings
	local daisR = cfg.CenterDaisRadius
	local halfSpan = (radius - 1.2) - (daisR + 0.6)
	local divCenterOffset = daisR + 0.6 + halfSpan * 0.5
	local divHeight = 0.114
	for _, zSign in { -1, 1 } do
		makePart({
			Name = if zSign < 0 then "CenterDividerNorth" else "CenterDividerSouth",
			Size = Vector3.new(0.70, divHeight, halfSpan),
			Position = center + Vector3.new(0, divHeight * 0.5, zSign * divCenterOffset),
			Color = Color3.fromRGB(224, 230, 240),
			Material = Enum.Material.SmoothPlastic,
			Parent = floorFolder,
		})
	end

	-- Stepped center dais cylinders with generous vertical separation
	local rimHeight = 0.154
	makePart({
		Name = "CenterDaisRim",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(rimHeight, (daisR + 0.8) * 2, (daisR + 0.8) * 2),
		CFrame = CFrame.new(center.X, center.Y + rimHeight * 0.5, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(154, 162, 174),
		Material = Enum.Material.Slate,
		Parent = floorFolder,
	})

	local padHeight = 0.210
	makePart({
		Name = "CenterDaisPad",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(padHeight, daisR * 2, daisR * 2),
		CFrame = CFrame.new(center.X, center.Y + padHeight * 0.5, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(138, 144, 156),
		Material = Enum.Material.Concrete,
		Parent = floorFolder,
	})

	-- Red/Blue dais accent strips seated cleanly on top of CenterDaisPad
	local stripHeight = 0.032
	local stripCenterY = center.Y + padHeight + stripHeight * 0.5
	makePart({
		Name = "CenterDaisRedHalf",
		Size = Vector3.new(0.55, stripHeight, daisR * 1.92),
		Position = Vector3.new(center.X - 0.38, stripCenterY, center.Z),
		Color = cfg.RedColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = floorFolder,
	})
	makePart({
		Name = "CenterDaisBlueHalf",
		Size = Vector3.new(0.55, stripHeight, daisR * 1.92),
		Position = Vector3.new(center.X + 0.38, stripCenterY, center.Z),
		Color = cfg.BlueColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = floorFolder,
	})
end

-- Task 2: Seamless 64-segment solid curved perimeter wall with strictly right-handed
-- orientations (det = +1, fixing inside-out face culling / sky gaps) and zero protruding
-- wall pillars or vertical rear slats.
local function buildPerimeterWalls(parent: Instance, center: Vector3, radius: number, wallH: number, _segments: number)
	local cfg = Config.Lobby
	local wallFolder = Instance.new("Folder")
	wallFolder.Name = "PerimeterWalls"
	wallFolder.Parent = parent

	local wallSegs = 64
	local dTheta = (2 * math.pi) / wallSegs
	local wallThick = 2.6
	local wallPanelW = 2 * (radius + wallThick) * math.tan(dTheta * 0.5) + 0.45
	local trimPanelW = 2 * radius * math.tan(dTheta * 0.5) + 0.35

	local midGreyConcrete = Color3.fromRGB(132, 138, 148)
	local featureSlate = Color3.fromRGB(108, 114, 126)
	local rearSlate = Color3.fromRGB(116, 122, 134)
	local slateTrim = Color3.fromRGB(96, 102, 114)

	for i = 0, wallSegs - 1 do
		local theta = (i + 0.5) * dTheta
		local isBlue = (i < wallSegs / 2)
		local isTVDoorBay = (i <= 3 or i >= wallSegs - 4)
		local isRearBay = (i >= wallSegs / 2 - 4 and i <= wallSegs / 2 + 3)

		-- Strictly right-handed basis: right x Y = -radial (det = +1 so inner faces render solidly)
		local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
		local right = Vector3.new(math.cos(theta), 0, math.sin(theta))
		local parityOffset = if i % 2 == 0 then 0.008 else 0.0

		-- 1. Solid continuous curved perimeter wall (floor-to-dome airtight overlap)
		local wallPos = center + radial * (radius + wallThick * 0.5 + parityOffset) + Vector3.new(0, wallH * 0.5 + 0.25, 0)
		makePart({
			Name = "WallPanel_" .. tostring(i + 1),
			Size = Vector3.new(wallPanelW, wallH + 1.6, wallThick),
			CFrame = CFrame.fromMatrix(wallPos, right, Vector3.yAxis, -radial),
			Color = if isTVDoorBay then featureSlate elseif isRearBay then rearSlate else midGreyConcrete,
			Material = Enum.Material.Concrete,
			CanCollide = true,
			CanQuery = true,
			Parent = wallFolder,
		})

		-- 2. Continuous curved floor baseboard
		local basePos = center + radial * (radius - 0.14 + parityOffset) + Vector3.new(0, 0.55, 0)
		makePart({
			Name = "WallBaseboard_" .. tostring(i + 1),
			Size = Vector3.new(trimPanelW, 1.1, 0.32),
			CFrame = CFrame.fromMatrix(basePos, right, Vector3.yAxis, -radial),
			Color = slateTrim,
			Material = Enum.Material.Slate,
			Parent = wallFolder,
		})

		-- 3. Continuous curved upper cornice & vibrant team accent trim
		local teamCol = if isBlue then cfg.BlueColor else cfg.RedColor
		local teamAccent = if isBlue then cfg.BlueAccent else cfg.RedAccent

		local cornicePos = center + radial * (radius - 0.34 + parityOffset) + Vector3.new(0, wallH - 1.3, 0)
		makePart({
			Name = "WallCornice_" .. tostring(i + 1),
			Size = Vector3.new(trimPanelW, 1.9, 0.78),
			CFrame = CFrame.fromMatrix(cornicePos, right, Vector3.yAxis, -radial),
			Color = if isTVDoorBay then slateTrim else teamCol,
			Material = Enum.Material.SmoothPlastic,
			Parent = wallFolder,
		})

		local covePos = center + radial * (radius - 0.62 + parityOffset) + Vector3.new(0, wallH - 2.38, 0)
		makePart({
			Name = "WallCoveTrim_" .. tostring(i + 1),
			Size = Vector3.new(trimPanelW, 0.30, 0.24),
			CFrame = CFrame.fromMatrix(covePos, right, Vector3.yAxis, -radial),
			Color = if isTVDoorBay then Color3.fromRGB(168, 174, 184) else teamAccent,
			Material = Enum.Material.SmoothPlastic,
			Parent = wallFolder,
		})

		-- 4. Continuous curved upper accent band above locker height (distinct rich Red / Blue)
		if not isTVDoorBay and not isRearBay then
			local upperPos = center + radial * (radius - 0.10 + parityOffset) + Vector3.new(0, 17.5, 0)
			makePart({
				Name = "LockerZoneUpperBand_" .. tostring(i + 1),
				Size = Vector3.new(trimPanelW, 8.2, 0.22),
				CFrame = CFrame.fromMatrix(upperPos, right, Vector3.yAxis, -radial),
				Color = if isBlue then Color3.fromRGB(36, 98, 192) else Color3.fromRGB(178, 42, 50),
				Material = Enum.Material.Slate,
				Parent = wallFolder,
			})
		end
	end

	-- Flat recessed matte backing inside the -Z TV/Door bay (cleanly backed by the curved wall)
	local featureZ = center.Z - radius + 2.6
	makePart({
		Name = "TVDoorFeatureWall",
		Size = Vector3.new(41.5, wallH - 2.4, 1.4),
		Position = Vector3.new(center.X, center.Y + (wallH - 2.4) * 0.5, featureZ),
		Color = Color3.fromRGB(112, 118, 128),
		Material = Enum.Material.Concrete,
		CanCollide = true,
		CanQuery = true,
		Parent = wallFolder,
	})

	-- Task 3: Curved wall headers hugging the perimeter wall cleanly with distinct Red / Blue colors
	local bannerFrontR = radius - 0.58
	addCurvedWallSign(
		wallFolder,
		"RedSideHeader",
		center,
		math.pi * 1.5, -- -X Red side wall
		bannerFrontR,
		19.4,
		18.5,
		4.4,
		6,
		Color3.fromRGB(154, 26, 36),
		Color3.fromRGB(255, 168, 174),
		"RED DRESSING ROOM",
		"HOME SQUAD  •  1 – 11"
	)

	addCurvedWallSign(
		wallFolder,
		"BlueSideHeader",
		center,
		math.pi * 0.5, -- +X Blue side wall
		bannerFrontR,
		19.4,
		18.5,
		4.4,
		6,
		Color3.fromRGB(20, 76, 166),
		Color3.fromRGB(152, 214, 255),
		"BLUE DRESSING ROOM",
		"AWAY SQUAD  •  1 – 11"
	)

	addCurvedWallSign(
		wallFolder,
		"LockerRoomCrestSign",
		center,
		math.pi, -- +Z Rear showcase wall
		bannerFrontR,
		19.2,
		20.5,
		4.8,
		6,
		Color3.fromRGB(70, 76, 90),
		Color3.fromRGB(228, 192, 76),
		"SLOP FC LOCKER ROOM",
		"PICK YOUR SIDE AT THE TUNNEL"
	)
end

local function buildDomeCeiling(parent: Instance, center: Vector3, radius: number, wallH: number, domeH: number, segments: number)
	local cfg = Config.Lobby
	local domeFolder = Instance.new("Folder")
	domeFolder.Name = "DomeCeiling"
	domeFolder.Parent = parent

	local dTheta = (2 * math.pi) / segments
	local bands = 6
	local phiMax = math.rad(78)

	local domeGreyA = Color3.fromRGB(132, 138, 148)
	local domeGreyB = Color3.fromRGB(122, 128, 138)
	local ribColor = Color3.fromRGB(92, 98, 110)

	for band = 1, bands do
		local phi0 = ((band - 1) / bands) * phiMax
		local phi1 = (band / bands) * phiMax

		local r0 = radius * math.cos(phi0)
		local y0 = wallH + domeH * math.sin(phi0)
		local r1 = radius * math.cos(phi1)
		local y1 = wallH + domeH * math.sin(phi1)

		local panelW = 2 * r0 * math.tan(dTheta * 0.5) + 0.70
		local bandColor = if band % 2 == 0 then domeGreyB else domeGreyA

		for i = 0, segments - 1 do
			local theta = (i + 0.5) * dTheta
			local p0 = center + Vector3.new(r0 * math.sin(theta), y0, -r0 * math.cos(theta))
			local p1 = center + Vector3.new(r1 * math.sin(theta), y1, -r1 * math.cos(theta))
			local midPos = (p0 + p1) * 0.5
			local slantLen = (p1 - p0).Magnitude + 0.65

			local upVec = (p1 - p0).Unit
			local rightVec = Vector3.new(math.cos(theta), 0, math.sin(theta))
			local inwardNormal = rightVec:Cross(upVec).Unit

			makePart({
				Name = string.format("DomePanel_B%d_%d", band, i + 1),
				Size = Vector3.new(panelW, slantLen, 1.5),
				CFrame = CFrame.fromMatrix(midPos - inwardNormal * 0.75, rightVec, upVec, inwardNormal),
				Color = bandColor,
				Material = Enum.Material.Concrete,
				Parent = domeFolder,
			})
		end
	end

	-- Clean matte structural dome ribs with vibrant Red/Blue accent trim
	for ribIdx = 0, segments - 1, 2 do
		local seamTheta = ribIdx * dTheta
		local rightVec = Vector3.new(math.cos(seamTheta), 0, math.sin(seamTheta))
		local isCenterSeam = (ribIdx == 0 or ribIdx == segments / 2)
		local isBlueHalf = (ribIdx > 0 and ribIdx < segments / 2)
		local isRedHalf = (ribIdx > segments / 2)

		for band = 1, bands do
			local phi0 = ((band - 1) / bands) * phiMax
			local phi1 = (band / bands) * phiMax
			local r0 = (radius - 0.35) * math.cos(phi0)
			local y0 = wallH + domeH * math.sin(phi0)
			local r1 = (radius - 0.35) * math.cos(phi1)
			local y1 = wallH + domeH * math.sin(phi1)

			local p0 = center + Vector3.new(r0 * math.sin(seamTheta), y0, -r0 * math.cos(seamTheta))
			local p1 = center + Vector3.new(r1 * math.sin(seamTheta), y1, -r1 * math.cos(seamTheta))
			local midPos = (p0 + p1) * 0.5
			local segLen = (p1 - p0).Magnitude + 0.35
			local upVec = (p1 - p0).Unit
			local inwardNormal = rightVec:Cross(upVec).Unit

			makePart({
				Name = string.format("DomeRib_%d_%d", ribIdx, band),
				Size = Vector3.new(if isCenterSeam then 1.35 else 0.90, segLen, 1.15),
				CFrame = CFrame.fromMatrix(midPos + inwardNormal * 0.35, rightVec, upVec, inwardNormal),
				Color = ribColor,
				Material = Enum.Material.Slate,
				Parent = domeFolder,
			})

			if band <= 4 and not isCenterSeam then
				makePart({
					Name = "DomeRibTrim",
					Size = Vector3.new(0.22, segLen - 0.25, 0.16),
					CFrame = CFrame.fromMatrix(midPos + inwardNormal * 0.94, rightVec, upVec, inwardNormal),
					Color = if isBlueHalf then cfg.BlueColor elseif isRedHalf then cfg.RedColor else Color3.fromRGB(168, 174, 184),
					Material = Enum.Material.SmoothPlastic,
					Parent = domeFolder,
				})
			end
		end
	end

	-- Clean flush central oculus skylight at the dome apex (no hanging chandelier rods)
	local oculusR = radius * math.cos(phiMax) + 0.6
	local oculusY = center.Y + wallH + domeH * math.sin(phiMax)

	makePart({
		Name = "DomeOculusCap",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2, (oculusR + 1.4) * 2, (oculusR + 1.4) * 2),
		CFrame = CFrame.new(center.X, oculusY + 0.9, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(96, 102, 114),
		Material = Enum.Material.Slate,
		Parent = domeFolder,
	})

	makePart({
		Name = "DomeOculusPanel",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, (oculusR - 0.5) * 2, (oculusR - 0.5) * 2),
		CFrame = CFrame.new(center.X, oculusY + 0.25, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(238, 240, 244),
		Material = Enum.Material.SmoothPlastic,
		Parent = domeFolder,
	})
end

-- Balanced, low-overlap neutral-white flush ceiling illumination so the dressing
-- room reads cleanly without additive hotspots making the player character glow.
local function buildInteriorLighting(parent: Instance, center: Vector3, radius: number, wallH: number, domeH: number)
	local lightFolder = Instance.new("Folder")
	lightFolder.Name = "Lighting"
	lightFolder.Parent = parent

	local phiMax = math.rad(78)
	local oculusY = center.Y + wallH + domeH * math.sin(phiMax)
	local neutralLight = Color3.fromRGB(246, 244, 238)

	local function domeRoofYAtRadius(r: number): number
		local cosPhi = math.clamp(r / radius, 0, 1)
		local sinPhi = math.sqrt(math.max(0, 1 - cosPhi * cosPhi))
		return center.Y + wallH + domeH * sinPhi
	end

	local function addCeilingEmitter(
		name: string,
		pos: Vector3,
		spotBrightness: number,
		spotRange: number,
		spotAngle: number,
		fillBrightness: number,
		fillRange: number
	)
		local emitter = makePart({
			Name = name,
			Size = Vector3.new(0.5, 0.2, 0.5),
			Position = pos,
			Color = neutralLight,
			Transparency = 1,
			Parent = lightFolder,
		})

		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Bottom
		spot.Color = neutralLight
		spot.Brightness = spotBrightness
		spot.Range = spotRange
		spot.Angle = spotAngle
		spot.Shadows = false
		spot.Parent = emitter

		if fillBrightness > 0 then
			local fill = Instance.new("PointLight")
			fill.Color = neutralLight
			fill.Brightness = fillBrightness
			fill.Range = fillRange
			fill.Shadows = false
			fill.Parent = emitter
		end
	end

	-- 1. Central apex skylight downlight + gentle dome fill
	addCeilingEmitter(
		"CenterApexLight",
		Vector3.new(center.X, oculusY - 1.2, center.Z),
		0.70,
		56,
		112,
		0.22,
		50
	)

	-- 2. Inner ring: 6 flush downlights (no stacked PointLights) evenly lighting walkway & table
	local innerR = 23.0
	local innerY = domeRoofYAtRadius(innerR) - 1.6
	for i = 0, 5 do
		local angle = (i + 0.5) * (math.pi * 2 / 6)
		local px = center.X + math.sin(angle) * innerR
		local pz = center.Z - math.cos(angle) * innerR
		addCeilingEmitter(
			"InnerRoomLight_" .. tostring(i + 1),
			Vector3.new(px, innerY, pz),
			0.42,
			50,
			96,
			0,
			0
		)
	end

	-- 3. Outer perimeter ring: 8 flush downlights illuminating lockers, TV wall & rear showpieces
	local outerR = 42.5
	local outerY = domeRoofYAtRadius(outerR) - 1.6
	for i = 0, 7 do
		local angle = (i + 0.5) * (math.pi * 2 / 8)
		local px = center.X + math.sin(angle) * outerR
		local pz = center.Z - math.cos(angle) * outerR
		addCeilingEmitter(
			"OuterRoomLight_" .. tostring(i + 1),
			Vector3.new(px, outerY, pz),
			0.45,
			46,
			98,
			0,
			0
		)
	end
end

function LobbyBuilder.build(): LobbyRefs
	local existing = Workspace:FindFirstChild("LobbyDressingRoom")
	if existing then
		existing:Destroy()
	end

	local cfg = Config.Lobby
	local center = cfg.Center
	local radius = cfg.Radius
	local wallH = cfg.WallHeight
	local domeH = cfg.DomeHeight
	local segments = cfg.Segments

	local root = Instance.new("Folder")
	root.Name = "LobbyDressingRoom"
	root.Parent = Workspace

	buildFloor(root, center, radius, segments)
	buildPerimeterWalls(root, center, radius, wallH, segments)
	buildDomeCeiling(root, center, radius, wallH, domeH, segments)
	buildInteriorLighting(root, center, radius, wallH, domeH)
	LobbyBrainrotBuilder.build(root, center, radius, wallH, domeH, segments)
	LobbyShowpieceBuilder.build(root, center)

	local blueIndices: { number } = {}
	for idx = 3, 13 do
		table.insert(blueIndices, idx)
	end
	local redIndices: { number } = {}
	for idx = 18, 28 do
		table.insert(redIndices, idx)
	end

	LobbyPropsBuilder.build(root, center, radius, segments, redIndices, blueIndices)

	local centerTablePos = center + Vector3.new(0, 0.21, 0)
	local centerTable = LobbyCenterTable.build(root, centerTablePos)

	local featureFrontZ = center.Z - radius + 3.4
	local tvMountCF = CFrame.lookAt(
		Vector3.new(center.X, center.Y + 17.4, featureFrontZ),
		Vector3.new(center.X, center.Y + 17.4, center.Z)
	)
	local matchTV = LobbyMatchTV.build(root, tvMountCF)

	local doorMountCF = CFrame.lookAt(
		Vector3.new(center.X, center.Y + 4.8, featureFrontZ),
		Vector3.new(center.X, center.Y + 4.8, center.Z)
	)
	local enterDoor = LobbyEnterDoor.build(root, doorMountCF)

	return {
		Root = root,
		Center = center,
		Radius = radius,
		WallHeight = wallH,
		DomeHeight = domeH,
		CenterTablePos = centerTablePos,
		CenterTable = centerTable,
		MatchTV = matchTV,
		EnterDoor = enterDoor,
		TVMountCF = tvMountCF,
		DoorMountCF = doorMountCF,
		RedLockerIndices = redIndices,
		BlueLockerIndices = blueIndices,
	}
end

return LobbyBuilder
