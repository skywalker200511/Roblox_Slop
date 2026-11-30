--!strict
-- Circular Domed Dressing Room Lobby Builder:
-- - Task 1: 112-stud-diameter circular room, split Red (-X) & Blue (+X) floor &
--   walls, 6-tier ribbed dome ceiling with oculus halo, and interior lighting
-- - Task 2: Traditional numbered lockers (1–11 per side), hanging numbered jerseys,
--   sculpted football boots, benches, folded kits/towels, warm cubby lighting, and
--   sideline tactical boards, ball racks & hydration coolers via LobbyPropsBuilder
-- - Task 3: Circular center table with 4 angled 360-degree live Player Info
--   consoles via LobbyCenterTable
-- - Task 4: Huge match-end broadcast TV screen with live ongoing match feed via
--   LobbyMatchTV (mounted above the Task 5 ENTER doorway)
-- - Task 5: Illuminated "ENTER" tunnel doorway & walk-on trigger pad via
--   LobbyEnterDoor directly beneath the huge TV

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local LobbyCenterTable = require(script.Parent.LobbyCenterTable)
local LobbyEnterDoor = require(script.Parent.LobbyEnterDoor)
local LobbyMatchTV = require(script.Parent.LobbyMatchTV)
local LobbyPropsBuilder = require(script.Parent.LobbyPropsBuilder)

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
		Color = Color3.fromRGB(22, 26, 34),
		Material = Enum.Material.Metal,
		Parent = parent,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Name = name .. "Gui"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(640, 180)
	gui.LightInfluence = 0.15
	gui.Parent = backing

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = bgColor
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(1, 0, 0, 12)
	bar.Position = UDim2.new(0, 0, 1, -12)
	bar.BackgroundColor3 = accentColor
	bar.BorderSizePixel = 0
	bar.Parent = frame

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.92, 0, 0.56, 0)
	title.Position = UDim2.new(0.04, 0, 0.08, 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.Text = titleText
	title.TextColor3 = Color3.fromRGB(248, 250, 254)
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
		Color = Color3.fromRGB(32, 36, 44),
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
		local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
		local right = Vector3.new(math.cos(theta), 0, math.sin(theta))

		local rMidOut = (outerInnerR + outerOuterR) * 0.5
		local outWidth = 2 * outerOuterR * math.tan(dTheta * 0.5) + 0.35
		local outDepth = outerOuterR - outerInnerR
		local outPos = center + radial * rMidOut + Vector3.new(0, 0.025, 0)
		makePart({
			Name = (if isBlue then "Blue" else "Red") .. "FloorTrack_" .. tostring(i + 1),
			Size = Vector3.new(outWidth, 0.05, outDepth),
			CFrame = CFrame.fromMatrix(outPos, right, Vector3.yAxis, -radial),
			Color = if isBlue then cfg.BlueFloorTint else cfg.RedFloorTint,
			Material = Enum.Material.Fabric,
			Parent = floorFolder,
		})

		local trimWidth = 2 * outerInnerR * math.tan(dTheta * 0.5) + 0.25
		local trimPos = center + radial * (outerInnerR - 0.30) + Vector3.new(0, 0.04, 0)
		makePart({
			Name = (if isBlue then "Blue" else "Red") .. "FloorRingLine_" .. tostring(i + 1),
			Size = Vector3.new(trimWidth, 0.06, 0.60),
			CFrame = CFrame.fromMatrix(trimPos, right, Vector3.yAxis, -radial),
			Color = if isBlue then cfg.BlueColor else cfg.RedColor,
			Material = Enum.Material.SmoothPlastic,
			Parent = floorFolder,
		})

		local rMidIn = (innerInnerR + innerOuterR) * 0.5
		local inWidth = 2 * innerOuterR * math.tan(dTheta * 0.5) + 0.35
		local inDepth = innerOuterR - innerInnerR
		local inPos = center + radial * rMidIn + Vector3.new(0, 0.015, 0)
		makePart({
			Name = "InnerWalkway_" .. tostring(i + 1),
			Size = Vector3.new(inWidth, 0.03, inDepth),
			CFrame = CFrame.fromMatrix(inPos, right, Vector3.yAxis, -radial),
			Color = if i % 2 == 0 then Color3.fromRGB(38, 42, 52) else Color3.fromRGB(34, 38, 46),
			Material = Enum.Material.SmoothPlastic,
			Parent = floorFolder,
		})
	end

	local daisR = cfg.CenterDaisRadius
	local halfSpan = (radius - 1.2) - (daisR + 0.6)
	local divCenterOffset = daisR + 0.6 + halfSpan * 0.5
	for _, zSign in { -1, 1 } do
		makePart({
			Name = if zSign < 0 then "CenterDividerNorth" else "CenterDividerSouth",
			Size = Vector3.new(0.70, 0.08, halfSpan),
			Position = center + Vector3.new(0, 0.045, zSign * divCenterOffset),
			Color = Color3.fromRGB(236, 240, 246),
			Material = Enum.Material.SmoothPlastic,
			Parent = floorFolder,
		})
	end

	makePart({
		Name = "CenterDaisRim",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.14, (daisR + 0.8) * 2, (daisR + 0.8) * 2),
		CFrame = CFrame.new(center.X, center.Y + 0.07, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(214, 220, 230),
		Material = Enum.Material.Metal,
		Parent = floorFolder,
	})
	makePart({
		Name = "CenterDaisPad",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.18, daisR * 2, daisR * 2),
		CFrame = CFrame.new(center.X, center.Y + 0.09, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(26, 30, 38),
		Material = Enum.Material.Marble,
		Parent = floorFolder,
	})

	makePart({
		Name = "CenterDaisRedHalf",
		Size = Vector3.new(0.45, 0.20, daisR * 1.92),
		Position = center + Vector3.new(-0.35, 0.10, 0),
		Color = cfg.RedColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = floorFolder,
	})
	makePart({
		Name = "CenterDaisBlueHalf",
		Size = Vector3.new(0.45, 0.20, daisR * 1.92),
		Position = center + Vector3.new(0.35, 0.10, 0),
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

	local darkSlate = Color3.fromRGB(36, 40, 48)
	local featureSlate = Color3.fromRGB(24, 28, 36)
	local flutedWood = Color3.fromRGB(116, 86, 62)
	local matteBlack = Color3.fromRGB(22, 26, 32)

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
			Color = if isTVDoorBay then featureSlate else darkSlate,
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
			Color = matteBlack,
			Material = Enum.Material.Metal,
			Parent = wallFolder,
		})

		local teamCol = if isBlue then cfg.BlueColor else cfg.RedColor
		local teamAccent = if isBlue then cfg.BlueAccent else cfg.RedAccent

		local cornicePos = center + radial * (radius - 0.35) + Vector3.new(0, wallH - 1.3, 0)
		makePart({
			Name = "WallCornice_" .. tostring(i + 1),
			Size = Vector3.new(panelW + 0.1, 1.8, 0.85),
			CFrame = CFrame.fromMatrix(cornicePos, right, Vector3.yAxis, radial),
			Color = if isTVDoorBay then matteBlack else teamCol,
			Material = Enum.Material.SmoothPlastic,
			Parent = wallFolder,
		})

		local covePos = center + radial * (radius - 0.65) + Vector3.new(0, wallH - 2.35, 0)
		makePart({
			Name = "WallCoveLight_" .. tostring(i + 1),
			Size = Vector3.new(panelW - 0.4, 0.24, 0.22),
			CFrame = CFrame.fromMatrix(covePos, right, Vector3.yAxis, radial),
			Color = if isTVDoorBay then Color3.fromRGB(238, 244, 252) else teamAccent,
			Material = Enum.Material.Neon,
			Parent = wallFolder,
		})

		if not isTVDoorBay and not isRearBay then
			local upperPos = center + radial * (radius - 0.12) + Vector3.new(0, 17.5, 0)
			makePart({
				Name = "LockerZoneUpperPanel_" .. tostring(i + 1),
				Size = Vector3.new(panelW - 1.4, 8.2, 0.24),
				CFrame = CFrame.fromMatrix(upperPos, right, Vector3.yAxis, radial),
				Color = if isBlue then Color3.fromRGB(30, 44, 70) else Color3.fromRGB(64, 32, 38),
				Material = Enum.Material.SmoothPlastic,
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
					Color = flutedWood,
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
				then matteBlack
				elseif isCenterRearPillar then Color3.fromRGB(224, 230, 238)
				else flutedWood
			local pilMat = if isTVFramePillar or isCenterRearPillar then Enum.Material.Metal else Enum.Material.Wood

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
		Color = Color3.fromRGB(20, 24, 32),
		Material = Enum.Material.SmoothPlastic,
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
		Color3.fromRGB(48, 20, 24),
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
		Color3.fromRGB(20, 34, 58),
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
		Color3.fromRGB(24, 28, 36),
		Color3.fromRGB(238, 198, 72),
		"MATCHDAY LOCKER ROOM",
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

	local shellDark = Color3.fromRGB(28, 32, 40)
	local shellMid = Color3.fromRGB(34, 38, 48)
	local ribColor = Color3.fromRGB(20, 24, 30)

	for band = 1, bands do
		local phi0 = ((band - 1) / bands) * phiMax
		local phi1 = (band / bands) * phiMax

		local r0 = radius * math.cos(phi0)
		local y0 = wallH + domeH * math.sin(phi0)
		local r1 = radius * math.cos(phi1)
		local y1 = wallH + domeH * math.sin(phi1)

		local panelW = 2 * r0 * math.tan(dTheta * 0.5) + 0.70
		local bandColor = if band % 2 == 0 then shellMid else shellDark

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
				Material = Enum.Material.Metal,
				Parent = domeFolder,
			})

			if band <= 4 and not isCenterSeam then
				makePart({
					Name = "DomeRibStrip",
					Size = Vector3.new(0.16, segLen - 0.25, 0.14),
					CFrame = CFrame.fromMatrix(midPos + inwardNormal * 0.94, rightVec, upVec, inwardNormal),
					Color = if isBlueHalf then cfg.BlueAccent elseif isRedHalf then cfg.RedAccent else Color3.fromRGB(240, 244, 250),
					Material = Enum.Material.Neon,
					Parent = domeFolder,
				})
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
		Color = Color3.fromRGB(22, 26, 34),
		Material = Enum.Material.Metal,
		Parent = domeFolder,
	})

	makePart({
		Name = "DomeOculusDiffuser",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, (oculusR - 0.5) * 2, (oculusR - 0.5) * 2),
		CFrame = CFrame.new(center.X, oculusY + 0.25, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(246, 248, 255),
		Material = Enum.Material.Neon,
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
			Color = Color3.fromRGB(24, 28, 36),
			Material = Enum.Material.Metal,
			Parent = domeFolder,
		})
		makePart({
			Name = "HaloGlow_" .. tostring(i + 1),
			Size = Vector3.new(hSegW - 0.1, 0.22, 0.72),
			CFrame = CFrame.fromMatrix(pos + Vector3.new(0, -0.45, 0), right, Vector3.yAxis, radial),
			Color = Color3.fromRGB(255, 250, 238),
			Material = Enum.Material.Neon,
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
			Color = Color3.fromRGB(72, 80, 92),
			Material = Enum.Material.Metal,
			Parent = domeFolder,
		})
	end
end

local function buildInteriorLighting(parent: Instance, center: Vector3, radius: number, wallH: number, domeH: number)
	local cfg = Config.Lobby
	local lightFolder = Instance.new("Folder")
	lightFolder.Name = "Lighting"
	lightFolder.Parent = parent

	local apexAnchor = makePart({
		Name = "ApexLightAnchor",
		Size = Vector3.new(1, 1, 1),
		Position = center + Vector3.new(0, wallH + domeH - 6.5, 0),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		Parent = lightFolder,
	})
	local apexLight = Instance.new("PointLight")
	apexLight.Color = Color3.fromRGB(255, 250, 240)
	apexLight.Brightness = 1.65
	apexLight.Range = 60
	apexLight.Shadows = false
	apexLight.Parent = apexAnchor

	local ringR = radius * 0.58
	local ringY = center.Y + wallH + domeH * 0.42
	for i = 0, 7 do
		local angle = (i + 0.5) * (math.pi * 2 / 8)
		local px = center.X + math.sin(angle) * ringR
		local pz = center.Z - math.cos(angle) * ringR

		local can = makePart({
			Name = "DomeDownlightCan_" .. tostring(i + 1),
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1.2, 2.2, 2.2),
			CFrame = CFrame.new(px, ringY, pz) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(22, 26, 34),
			Material = Enum.Material.Metal,
			Parent = lightFolder,
		})
		makePart({
			Name = "DomeDownlightLens_" .. tostring(i + 1),
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.24, 1.7, 1.7),
			CFrame = CFrame.new(px, ringY - 0.58, pz) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(255, 250, 236),
			Material = Enum.Material.Neon,
			Parent = lightFolder,
		})

		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Left
		spot.Color = Color3.fromRGB(255, 248, 236)
		spot.Brightness = 1.85
		spot.Range = 54
		spot.Angle = 110
		spot.Shadows = false
		spot.Parent = can
	end

	for _, side in {
		{ name = "RedWash", x = -radius * 0.72, z = -16, color = cfg.RedAccent },
		{ name = "RedWashRear", x = -radius * 0.72, z = 16, color = cfg.RedAccent },
		{ name = "BlueWash", x = radius * 0.72, z = -16, color = cfg.BlueAccent },
		{ name = "BlueWashRear", x = radius * 0.72, z = 16, color = cfg.BlueAccent },
	} do
		local washAnchor = makePart({
			Name = side.name,
			Size = Vector3.new(1, 1, 1),
			Position = center + Vector3.new(side.x, wallH - 3.5, side.z),
			Color = side.color,
			Transparency = 1,
			Parent = lightFolder,
		})
		local washLight = Instance.new("PointLight")
		washLight.Color = side.color
		washLight.Brightness = 0.75
		washLight.Range = 42
		washLight.Shadows = false
		washLight.Parent = washAnchor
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

	-- Exact architectural anchors exposed for Tasks 2–6:
	-- Blue locker bays: segments 3..13 (11 numbered lockers 1–11 on +X half)
	-- Red locker bays: segments 18..28 (11 numbered lockers 1–11 on -X half)
	local blueIndices: { number } = {}
	for idx = 3, 13 do
		table.insert(blueIndices, idx)
	end
	local redIndices: { number } = {}
	for idx = 18, 28 do
		table.insert(redIndices, idx)
	end

	-- Task 2: Populate numbered lockers (1–11), jerseys, boots, benches, and sideline props
	LobbyPropsBuilder.build(root, center, radius, segments, redIndices, blueIndices)

	-- Task 3: Circular center table with 4 angled 360-degree live Player Info consoles
	local centerTablePos = center + Vector3.new(0, 0.18, 0)
	local centerTable = LobbyCenterTable.build(root, centerTablePos)

	-- Task 4: Huge match-end broadcast TV screen mounted above the Task 5 ENTER doorway
	local featureFrontZ = center.Z - radius + 3.4
	local tvMountCF = CFrame.lookAt(
		Vector3.new(center.X, center.Y + 17.4, featureFrontZ),
		Vector3.new(center.X, center.Y + 17.4, center.Z)
	)
	local matchTV = LobbyMatchTV.build(root, tvMountCF)

	-- Task 5: Illuminated "ENTER" doorway & walk-on trigger pad directly below the TV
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
