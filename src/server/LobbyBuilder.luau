--!strict
-- Grey-Textured Circular Domed Dressing Room Lobby Builder:
-- - Medium-grey architectural dressing room (Concrete walls & dome, Slate floor,
--   Wood slats & pilasters, Fabric floor tracks) with soft light Red (-X) &
--   Blue (+X) team accents, staggered Z-fight-free circular floor/dais elevations,
--   balanced ceiling downlights, brainrot posters/props & pulsating rainbow lights,
--   and rear Showpiece pedestals.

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

local function addWallSign(
	parent: Instance,
	name: string,
	cf: CFrame,
	size: Vector3,
	bgColor: Color3,
	accentColor: Color3,
	titleText: string,
	subtitleText: string
)
	local backing = makePart({
		Name = name,
		Size = size,
		CFrame = cf,
		Color = Color3.fromRGB(92, 98, 110),
		Material = Enum.Material.Slate,
		Parent = parent,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Name = name .. "Gui"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(640, 180)
	gui.LightInfluence = 0.85
	gui.Brightness = 0.65
	gui.Parent = backing

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = bgColor
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(1, 0, 0, 14)
	bar.Position = UDim2.new(0, 0, 1, -14)
	bar.BackgroundColor3 = accentColor
	bar.BorderSizePixel = 0
	bar.Parent = frame

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.92, 0, 0.56, 0)
	title.Position = UDim2.new(0.04, 0, 0.08, 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.Text = titleText
	title.TextColor3 = Color3.fromRGB(220, 224, 232)
	title.TextScaled = true
	title.Parent = frame

	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.new(0.92, 0, 0.24, 0)
	sub.Position = UDim2.new(0.04, 0, 0.64, 0)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.GothamBold
	sub.Text = subtitleText
	sub.TextColor3 = accentColor
	sub.TextScaled = true
	sub.Parent = frame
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
			Size = Vector3.new(trimWidth, trimHeight, 0.60),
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
			Color = Color3.fromRGB(184, 190, 200),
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
		Size = Vector3.new(0.45, stripHeight, daisR * 1.92),
		Position = Vector3.new(center.X - 0.35, stripCenterY, center.Z),
		Color = cfg.RedColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = floorFolder,
	})
	makePart({
		Name = "CenterDaisBlueHalf",
		Size = Vector3.new(0.45, stripHeight, daisR * 1.92),
		Position = Vector3.new(center.X + 0.35, stripCenterY, center.Z),
		Color = cfg.BlueColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = floorFolder,
	})
end

local function buildPerimeterWalls(parent: Instance, center: Vector3, radius: number, wallH: number, segments: number)
	local cfg = Config.Lobby
	local wallFolder = Instance.new("Folder")
	wallFolder.Name = "PerimeterWalls"
	wallFolder.Parent = parent

	local dTheta = (2 * math.pi) / segments
	local panelW = 2 * radius * math.tan(dTheta * 0.5) + 0.55
	local wallThick = 2.4

	local midGreyConcrete = Color3.fromRGB(132, 138, 148)
	local featureSlate = Color3.fromRGB(108, 114, 126)
	local warmWood = Color3.fromRGB(154, 122, 92)
	local slateTrim = Color3.fromRGB(96, 102, 114)

	for i = 0, segments - 1 do
		local theta = (i + 0.5) * dTheta
		local isBlue = (i < segments / 2)
		local isTVDoorBay = (i <= 1 or i >= segments - 2)
		local isRearBay = (i == (segments / 2 - 2) or i == (segments / 2 - 1) or i == (segments / 2) or i == (segments / 2 + 1))

		local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
		local right = Vector3.new(math.cos(theta), 0, math.sin(theta))

		local wallPos = center + radial * (radius + wallThick * 0.5) + Vector3.new(0, wallH * 0.5, 0)
		makePart({
			Name = "WallPanel_" .. tostring(i + 1),
			Size = Vector3.new(panelW, wallH + 0.5, wallThick),
			CFrame = CFrame.fromMatrix(wallPos, right, Vector3.yAxis, radial),
			Color = if isTVDoorBay then featureSlate else midGreyConcrete,
			Material = Enum.Material.Concrete,
			CanCollide = true,
			CanQuery = true,
			Parent = wallFolder,
		})

		local basePos = center + radial * (radius - 0.16) + Vector3.new(0, 0.55, 0)
		makePart({
			Name = "WallBaseboard_" .. tostring(i + 1),
			Size = Vector3.new(panelW - 0.2, 1.1, 0.35),
			CFrame = CFrame.fromMatrix(basePos, right, Vector3.yAxis, radial),
			Color = slateTrim,
			Material = Enum.Material.Slate,
			Parent = wallFolder,
		})

		local teamCol = if isBlue then cfg.BlueColor else cfg.RedColor
		local teamAccent = if isBlue then cfg.BlueAccent else cfg.RedAccent

		local cornicePos = center + radial * (radius - 0.35) + Vector3.new(0, wallH - 1.3, 0)
		makePart({
			Name = "WallCornice_" .. tostring(i + 1),
			Size = Vector3.new(panelW + 0.1, 1.8, 0.85),
			CFrame = CFrame.fromMatrix(cornicePos, right, Vector3.yAxis, radial),
			Color = if isTVDoorBay then slateTrim else teamCol,
			Material = Enum.Material.SmoothPlastic,
			Parent = wallFolder,
		})

		local covePos = center + radial * (radius - 0.65) + Vector3.new(0, wallH - 2.35, 0)
		makePart({
			Name = "WallCoveTrim_" .. tostring(i + 1),
			Size = Vector3.new(panelW - 0.4, 0.24, 0.22),
			CFrame = CFrame.fromMatrix(covePos, right, Vector3.yAxis, radial),
			Color = if isTVDoorBay then Color3.fromRGB(168, 174, 184) else teamAccent,
			Material = Enum.Material.SmoothPlastic,
			Parent = wallFolder,
		})

		if not isTVDoorBay and not isRearBay then
			local upperPos = center + radial * (radius - 0.12) + Vector3.new(0, 17.5, 0)
			makePart({
				Name = "LockerZoneUpperPanel_" .. tostring(i + 1),
				Size = Vector3.new(panelW - 1.4, 8.2, 0.24),
				CFrame = CFrame.fromMatrix(upperPos, right, Vector3.yAxis, radial),
				Color = if isBlue then Color3.fromRGB(116, 134, 156) else Color3.fromRGB(154, 118, 122),
				Material = Enum.Material.Slate,
				Parent = wallFolder,
			})
		elseif isRearBay then
			for slat = -2, 2 do
				local slatPos = center
					+ radial * (radius - 0.18)
					+ right * (slat * 1.85)
					+ Vector3.new(0, wallH * 0.48, 0)
				makePart({
					Name = "RearWoodSlat",
					Size = Vector3.new(0.65, wallH - 4.4, 0.36),
					CFrame = CFrame.fromMatrix(slatPos, right, Vector3.yAxis, radial),
					Color = warmWood,
					Material = Enum.Material.Wood,
					Parent = wallFolder,
				})
			end
		end

		local seamTheta = i * dTheta
		local skipSeam = (i == 0 or i == 1 or i == segments - 1)
		if not skipSeam then
			local sRadial = Vector3.new(math.sin(seamTheta), 0, -math.cos(seamTheta))
			local sRight = Vector3.new(math.cos(seamTheta), 0, math.sin(seamTheta))
			local isTVFramePillar = (i == 2 or i == segments - 2)
			local isCenterRearPillar = (i == segments / 2)

			local pilW = if isTVFramePillar or isCenterRearPillar then 1.9 else 0.95
			local pilD = if isTVFramePillar or isCenterRearPillar then 1.6 else 0.95
			local pilCol = if isTVFramePillar
				then slateTrim
				elseif isCenterRearPillar then Color3.fromRGB(168, 174, 184)
				else warmWood
			local pilMat = if isTVFramePillar or isCenterRearPillar then Enum.Material.Slate else Enum.Material.Wood

			local pilPos = center + sRadial * (radius - pilD * 0.42) + Vector3.new(0, wallH * 0.5, 0)
			makePart({
				Name = if isTVFramePillar then "TVBayPillar" else "WallPilaster_" .. tostring(i + 1),
				Size = Vector3.new(pilW, wallH - 0.6, pilD),
				CFrame = CFrame.fromMatrix(pilPos, sRight, Vector3.yAxis, sRadial),
				Color = pilCol,
				Material = pilMat,
				Parent = wallFolder,
			})
		end
	end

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

	local redSignPos = center + Vector3.new(-(radius - 1.1), 19.6, 0)
	addWallSign(
		wallFolder,
		"RedSideHeader",
		CFrame.lookAt(redSignPos, Vector3.new(center.X, redSignPos.Y, center.Z)),
		Vector3.new(18, 4.4, 0.4),
		Color3.fromRGB(92, 66, 70),
		cfg.RedAccent,
		"RED DRESSING ROOM",
		"HOME SQUAD  •  1 – 11"
	)

	local blueSignPos = center + Vector3.new(radius - 1.1, 19.6, 0)
	addWallSign(
		wallFolder,
		"BlueSideHeader",
		CFrame.lookAt(blueSignPos, Vector3.new(center.X, blueSignPos.Y, center.Z)),
		Vector3.new(18, 4.4, 0.4),
		Color3.fromRGB(66, 78, 96),
		cfg.BlueAccent,
		"BLUE DRESSING ROOM",
		"AWAY SQUAD  •  1 – 11"
	)

	local rearSignPos = center + Vector3.new(0, 17.5, radius - 1.6)
	addWallSign(
		wallFolder,
		"LockerRoomCrestSign",
		CFrame.lookAt(rearSignPos, Vector3.new(center.X, rearSignPos.Y, center.Z)),
		Vector3.new(20, 5.2, 0.45),
		Color3.fromRGB(76, 82, 94),
		Color3.fromRGB(218, 184, 72),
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

	local domeGreyA = Color3.fromRGB(124, 130, 140)
	local domeGreyB = Color3.fromRGB(112, 118, 128)
	local ribColor = Color3.fromRGB(88, 94, 106)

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
				local trim = makePart({
					Name = "DomeRibTrim",
					Size = Vector3.new(0.18, segLen - 0.25, 0.16),
					CFrame = CFrame.fromMatrix(midPos + inwardNormal * 0.94, rightVec, upVec, inwardNormal),
					Color = if isBlueHalf then cfg.BlueAccent elseif isRedHalf then cfg.RedAccent else Color3.fromRGB(162, 168, 178),
					Material = Enum.Material.Neon,
					Parent = domeFolder,
				})
				trim:SetAttribute("RainbowPart", true)
				trim:SetAttribute("RainbowPhase", (ribIdx / segments) + band * 0.08)
				trim:SetAttribute("RainbowSpeed", 0.20)
				trim:SetAttribute("RainbowSat", 0.85)
				trim:SetAttribute("RainbowVal", 0.92)
			end
		end
	end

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
		Color = Color3.fromRGB(204, 200, 192),
		Material = Enum.Material.SmoothPlastic,
		Parent = domeFolder,
	})

	local haloY = oculusY - 5.0
	local haloR = 13.5
	local haloSegs = 24
	local hdTheta = (2 * math.pi) / haloSegs
	local hSegW = 2 * haloR * math.tan(hdTheta * 0.5) + 0.25
	for i = 0, haloSegs - 1 do
		local theta = (i + 0.5) * hdTheta
		local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
		local right = Vector3.new(math.cos(theta), 0, math.sin(theta))
		local pos = Vector3.new(center.X, haloY, center.Z) + radial * haloR
		makePart({
			Name = "HaloFrame_" .. tostring(i + 1),
			Size = Vector3.new(hSegW, 0.85, 1.15),
			CFrame = CFrame.fromMatrix(pos, right, Vector3.yAxis, radial),
			Color = Color3.fromRGB(82, 88, 100),
			Material = Enum.Material.Slate,
			Parent = domeFolder,
		})
		makePart({
			Name = "HaloDiffuser_" .. tostring(i + 1),
			Size = Vector3.new(hSegW - 0.1, 0.22, 0.72),
			CFrame = CFrame.fromMatrix(pos + Vector3.new(0, -0.45, 0), right, Vector3.yAxis, radial),
			Color = Color3.fromRGB(224, 220, 210),
			Material = Enum.Material.SmoothPlastic,
			Parent = domeFolder,
		})
	end

	for _, rodAngle in { math.rad(45), math.rad(135), math.rad(225), math.rad(315) } do
		local rx = center.X + math.sin(rodAngle) * (oculusR - 1.4)
		local rz = center.Z - math.cos(rodAngle) * (oculusR - 1.4)
		makePart({
			Name = "HaloSuspensionRod",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(5.4, 0.22, 0.22),
			CFrame = CFrame.new(rx, haloY + 2.7, rz) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(118, 124, 136),
			Material = Enum.Material.Slate,
			Parent = domeFolder,
		})
	end
end

local function buildCeilingLamp(
	parent: Instance,
	name: string,
	pos: Vector3,
	domeRoofY: number,
	canDiameter: number,
	emitLight: boolean,
	spotBrightness: number,
	spotRange: number,
	spotAngle: number
)
	local warmColor = Color3.fromRGB(248, 242, 232)
	local housingColor = Color3.fromRGB(76, 82, 94)
	local lensColor = Color3.fromRGB(232, 228, 218)

	local stemLen = math.max(0.6, domeRoofY - (pos.Y + 0.55))
	makePart({
		Name = name .. "_Stem",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(stemLen, 0.24, 0.24),
		CFrame = CFrame.new(pos.X, pos.Y + 0.55 + stemLen * 0.5, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = housingColor,
		Material = Enum.Material.Slate,
		Parent = parent,
	})

	makePart({
		Name = name .. "_Canopy",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.32, 0.95, 0.95),
		CFrame = CFrame.new(pos.X, domeRoofY - 0.12, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = housingColor,
		Material = Enum.Material.Slate,
		Parent = parent,
	})

	makePart({
		Name = name .. "_Housing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.15, canDiameter, canDiameter),
		CFrame = CFrame.new(pos.X, pos.Y, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = housingColor,
		Material = Enum.Material.Slate,
		Parent = parent,
	})

	makePart({
		Name = name .. "_Lens",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.24, canDiameter * 0.82, canDiameter * 0.82),
		CFrame = CFrame.new(pos.X, pos.Y - 0.54, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = lensColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = parent,
	})

	if emitLight then
		local emitter = makePart({
			Name = name .. "_Emitter",
			Size = Vector3.new(0.5, 0.2, 0.5),
			Position = Vector3.new(pos.X, pos.Y - 0.72, pos.Z),
			Color = lensColor,
			Transparency = 1,
			Parent = parent,
		})

		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Bottom
		spot.Color = warmColor
		spot.Brightness = spotBrightness
		spot.Range = spotRange
		spot.Angle = spotAngle
		spot.Shadows = false
		spot.Parent = emitter
	end
end

local function buildInteriorLighting(parent: Instance, center: Vector3, radius: number, wallH: number, domeH: number)
	local lightFolder = Instance.new("Folder")
	lightFolder.Name = "Lighting"
	lightFolder.Parent = parent

	local phiMax = math.rad(78)
	local oculusY = center.Y + wallH + domeH * math.sin(phiMax)
	local haloY = oculusY - 5.0
	local warmColor = Color3.fromRGB(248, 242, 232)

	local function domeRoofYAtRadius(r: number): number
		local cosPhi = math.clamp(r / radius, 0, 1)
		local sinPhi = math.sqrt(math.max(0, 1 - cosPhi * cosPhi))
		return center.Y + wallH + domeH * sinPhi
	end

	-- 1. Center Halo Downlight + gentle dome fill
	local centerEmitter = makePart({
		Name = "CenterHaloMainEmitter",
		Size = Vector3.new(1, 0.4, 1),
		Position = Vector3.new(center.X, haloY - 0.6, center.Z),
		Color = warmColor,
		Transparency = 1,
		Parent = lightFolder,
	})
	local centerSpot = Instance.new("SpotLight")
	centerSpot.Face = Enum.NormalId.Bottom
	centerSpot.Color = warmColor
	centerSpot.Brightness = 0.85
	centerSpot.Range = 60
	centerSpot.Angle = 110
	centerSpot.Shadows = false
	centerSpot.Parent = centerEmitter

	local centerFill = Instance.new("PointLight")
	centerFill.Color = warmColor
	centerFill.Brightness = 0.32
	centerFill.Range = 54
	centerFill.Shadows = false
	centerFill.Parent = centerEmitter

	-- 2. Inner Ceiling Ring: 8 fixtures suspended at +28.5, 4 alternating active downlights
	local innerR = 25.0
	local innerY = center.Y + 28.5
	local innerRoofY = domeRoofYAtRadius(innerR)
	for i = 0, 7 do
		local angle = (i + 0.5) * (math.pi * 2 / 8)
		local px = center.X + math.sin(angle) * innerR
		local pz = center.Z - math.cos(angle) * innerR
		buildCeilingLamp(
			lightFolder,
			"InnerCeilingLamp_" .. tostring(i + 1),
			Vector3.new(px, innerY, pz),
			innerRoofY,
			2.6,
			(i % 2 == 0),
			0.62,
			56,
			100
		)
	end

	-- 3. Outer Locker Ring: 12 fixtures suspended at +23.0, 6 alternating active downlights
	local outerR = 44.5
	local outerY = center.Y + 23.0
	local outerRoofY = domeRoofYAtRadius(outerR)
	for i = 0, 11 do
		local angle = (i + 0.5) * (math.pi * 2 / 12)
		local px = center.X + math.sin(angle) * outerR
		local pz = center.Z - math.cos(angle) * outerR
		buildCeilingLamp(
			lightFolder,
			"OuterCeilingLamp_" .. tostring(i + 1),
			Vector3.new(px, outerY, pz),
			outerRoofY,
			2.2,
			(i % 2 == 0),
			0.58,
			50,
			105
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
