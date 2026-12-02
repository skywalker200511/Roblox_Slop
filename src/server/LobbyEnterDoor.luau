--!strict
-- Grey-Textured "ENTER" Stadium Tunnel Doorway & Walk-On Floor Trigger Pad:
-- Mounted directly beneath the huge MatchTV on the -Z feature wall:
-- - Slate & concrete tunnel portal with soft Red (-X) and soft Blue (+X) trims
-- - Textured "ENTER" overhead lintel sign + walk-on EnterDoorTrigger pad

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local LobbyEnterDoor = {}
LobbyEnterDoor.__index = LobbyEnterDoor

export type EnterDoorRefs = {
	Model: Model,
	TriggerPad: Part,
}

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	CanQuery: boolean?,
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
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = props.CFrame
	p.Parent = props.Parent
	return p
end

function LobbyEnterDoor.build(lobbyRoot: Folder, doorMountCF: CFrame): EnterDoorRefs
	local cfg = Config.Lobby

	local model = Instance.new("Model")
	model.Name = "EnterDoor"
	model.Parent = lobbyRoot

	local floorY = -4.8
	local portalW = 10.6
	local portalH = 8.4
	local pillarW = 1.05
	local pillarD = 1.45

	local slatePortal = Color3.fromRGB(96, 102, 114)
	local greyTrim = Color3.fromRGB(138, 144, 156)
	local tunnelRecess = Color3.fromRGB(72, 82, 86)
	local enterEmerald = Color3.fromRGB(84, 178, 122)

	local redSideSign = 1
	local blueSideSign = -1

	for _, side in {
		{ Name = "RedPillar", Sign = redSideSign, TrimCol = cfg.RedColor },
		{ Name = "BluePillar", Sign = blueSideSign, TrimCol = cfg.BlueColor },
	} do
		makePart({
			Name = side.Name,
			Size = Vector3.new(pillarW, portalH + 1.4, pillarD),
			CFrame = doorMountCF * CFrame.new(side.Sign * (portalW * 0.5 + pillarW * 0.5), floorY + (portalH + 1.4) * 0.5, -0.25),
			Color = slatePortal,
			Material = Enum.Material.Slate,
			CanCollide = true,
			CanQuery = true,
			Parent = model,
		})

		makePart({
			Name = side.Name .. "Trim",
			Size = Vector3.new(0.18, portalH + 0.6, 0.22),
			CFrame = doorMountCF * CFrame.new(side.Sign * (portalW * 0.5 + 0.04), floorY + (portalH + 0.6) * 0.5, -0.96),
			Color = side.TrimCol,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end

	local lintelY = floorY + portalH + 0.85
	makePart({
		Name = "DoorLintel",
		Size = Vector3.new(portalW + pillarW * 2 + 0.6, 1.75, pillarD + 0.35),
		CFrame = doorMountCF * CFrame.new(0, lintelY, -0.35),
		Color = slatePortal,
		Material = Enum.Material.Slate,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	makePart({
		Name = "LintelTopTrim",
		Size = Vector3.new(portalW + pillarW * 2 + 0.7, 0.16, pillarD + 0.42),
		CFrame = doorMountCF * CFrame.new(0, lintelY + 0.92, -0.35),
		Color = greyTrim,
		Material = Enum.Material.Slate,
		Parent = model,
	})
	makePart({
		Name = "LintelBottomTrim",
		Size = Vector3.new(portalW - 0.2, 0.14, 0.22),
		CFrame = doorMountCF * CFrame.new(0, floorY + portalH - 0.04, -0.88),
		Color = enterEmerald,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local signPart = makePart({
		Name = "EnterSignPlate",
		Size = Vector3.new(portalW - 0.4, 1.42, 0.16),
		CFrame = doorMountCF * CFrame.new(0, lintelY, -1.24),
		Color = Color3.fromRGB(74, 80, 92),
		Material = Enum.Material.Slate,
		Parent = model,
	})

	local signGui = Instance.new("SurfaceGui")
	signGui.Name = "EnterSignGui"
	signGui.Face = Enum.NormalId.Front
	signGui.CanvasSize = Vector2.new(640, 110)
	signGui.LightInfluence = 0.85
	signGui.Brightness = 0.70
	signGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	signGui.Parent = signPart

	local signFrame = Instance.new("Frame")
	signFrame.Size = UDim2.fromScale(1, 1)
	signFrame.BackgroundColor3 = Color3.fromRGB(72, 78, 90)
	signFrame.BorderSizePixel = 0
	signFrame.Parent = signGui

	local signStroke = Instance.new("UIStroke")
	signStroke.Color = enterEmerald
	signStroke.Thickness = 3
	signStroke.Parent = signFrame

	local enterTitle = Instance.new("TextLabel")
	enterTitle.Size = UDim2.new(1, 0, 0.64, 0)
	enterTitle.Position = UDim2.new(0, 0, 0.04, 0)
	enterTitle.BackgroundTransparency = 1
	enterTitle.Font = Enum.Font.GothamBlack
	enterTitle.Text = "ENTER"
	enterTitle.TextColor3 = enterEmerald
	enterTitle.TextSize = 58
	enterTitle.Parent = signFrame

	local enterSub = Instance.new("TextLabel")
	enterSub.Size = UDim2.new(1, 0, 0.28, 0)
	enterSub.Position = UDim2.new(0, 0, 0.68, 0)
	enterSub.BackgroundTransparency = 1
	enterSub.Font = Enum.Font.GothamBold
	enterSub.Text = "PITCH TUNNEL  •  CHOOSE RED OR BLUE"
	enterSub.TextColor3 = Color3.fromRGB(216, 222, 232)
	enterSub.TextSize = 20
	enterSub.Parent = signFrame

	local tunnelBack = makePart({
		Name = "TunnelBackdrop",
		Size = Vector3.new(portalW, portalH, 0.28),
		CFrame = doorMountCF * CFrame.new(0, floorY + portalH * 0.5, 0.12),
		Color = tunnelRecess,
		Material = Enum.Material.Concrete,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	local portalGui = Instance.new("SurfaceGui")
	portalGui.Name = "TunnelPortalGui"
	portalGui.Face = Enum.NormalId.Front
	portalGui.CanvasSize = Vector2.new(600, 480)
	portalGui.LightInfluence = 0.85
	portalGui.Brightness = 0.72
	portalGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	portalGui.Parent = tunnelBack

	local pBg = Instance.new("Frame")
	pBg.Size = UDim2.fromScale(1, 1)
	pBg.BackgroundColor3 = Color3.fromRGB(68, 76, 84)
	pBg.BorderSizePixel = 0
	pBg.Parent = portalGui

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(64, 70, 80)),
		ColorSequenceKeypoint.new(0.65, Color3.fromRGB(68, 86, 78)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(76, 118, 88)),
	})
	grad.Parent = pBg

	for ring = 1, 3 do
		local inset = ring * 0.11
		local arch = Instance.new("Frame")
		arch.Size = UDim2.fromScale(1 - inset * 2, 1 - inset * 1.6)
		arch.Position = UDim2.fromScale(inset, inset * 0.8)
		arch.BackgroundTransparency = 1
		arch.BorderSizePixel = 0
		arch.Parent = pBg
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(148, 186, 162)
		st.Transparency = 0.30 + ring * 0.16
		st.Thickness = 3
		st.Parent = arch
	end

	local portalPrompt = Instance.new("TextLabel")
	portalPrompt.Size = UDim2.new(0.84, 0, 0, 56)
	portalPrompt.Position = UDim2.new(0.08, 0, 0.44, 0)
	portalPrompt.BackgroundTransparency = 1
	portalPrompt.Font = Enum.Font.GothamBlack
	portalPrompt.Text = "STEP ON PAD TO ENTER"
	portalPrompt.TextColor3 = Color3.fromRGB(224, 230, 238)
	portalPrompt.TextSize = 30
	portalPrompt.Parent = pBg

	local padW = portalW + 0.4
	local padD = 4.6
	local padCF = doorMountCF * CFrame.new(0, floorY + 0.11, -2.9)

	local triggerPad = makePart({
		Name = "EnterDoorTrigger",
		Size = Vector3.new(padW, 0.14, padD),
		CFrame = padCF,
		Color = Color3.fromRGB(92, 98, 110),
		Material = Enum.Material.Slate,
		CanCollide = false,
		CanQuery = true,
		Parent = model,
	})
	triggerPad:SetAttribute("IsEnterDoorTrigger", true)

	makePart({
		Name = "PadTrimRed",
		Size = Vector3.new(0.24, 0.16, padD),
		CFrame = padCF * CFrame.new(redSideSign * (padW * 0.5 - 0.12), 0.02, 0),
		Color = cfg.RedColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "PadTrimBlue",
		Size = Vector3.new(0.24, 0.16, padD),
		CFrame = padCF * CFrame.new(blueSideSign * (padW * 0.5 - 0.12), 0.02, 0),
		Color = cfg.BlueColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "PadTrimFront",
		Size = Vector3.new(padW - 0.48, 0.16, 0.22),
		CFrame = padCF * CFrame.new(0, 0.02, -(padD * 0.5 - 0.11)),
		Color = enterEmerald,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local padGui = Instance.new("SurfaceGui")
	padGui.Name = "PadLabelGui"
	padGui.Face = Enum.NormalId.Top
	padGui.CanvasSize = Vector2.new(520, 220)
	padGui.LightInfluence = 0.85
	padGui.Brightness = 0.70
	padGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	padGui.Parent = triggerPad

	local padLbl = Instance.new("TextLabel")
	padLbl.Size = UDim2.fromScale(1, 1)
	padLbl.BackgroundTransparency = 1
	padLbl.Font = Enum.Font.GothamBlack
	padLbl.Text = "▲  ENTER MATCH  ▲"
	padLbl.TextColor3 = enterEmerald
	padLbl.TextSize = 36
	padLbl.Parent = padGui

	return {
		Model = model,
		TriggerPad = triggerPad,
	}
end

return LobbyEnterDoor
