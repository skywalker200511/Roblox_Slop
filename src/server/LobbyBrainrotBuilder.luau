--!strict
-- Lobby Decor Builder (Server):
-- Builds wall posters and floor stickers while keeping the dressing room ceiling
-- clean and free of hanging colorful/rainbow neon light fixtures (Task 1).

local LobbyBrainrotBuilder = {}

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	Shape: Enum.PartType?,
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
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then
		p.Shape = props.Shape
	end
	p.Parent = props.Parent
	return p
end

local BRAINROT_POSTERS: {
	{
		SegIdx: number,
		Title: string,
		Sub: string,
		Tag: string,
		BgTop: Color3,
		BgBot: Color3,
		Accent: Color3,
		TiltDeg: number,
	}
} = {
	{
		SegIdx = 4,
		Title = "CERTIFIED SLOP FC",
		Sub = "100% PURE BALL KNOWLEDGE",
		Tag = "+9999 AURA",
		BgTop = Color3.fromRGB(98, 28, 152),
		BgBot = Color3.fromRGB(36, 18, 86),
		Accent = Color3.fromRGB(64, 224, 255),
		TiltDeg = -3.5,
	},
	{
		SegIdx = 6,
		Title = "NO THOUGHTS",
		Sub = "JUST TOP BINS & VIBES",
		Tag = "LOCK IN",
		BgTop = Color3.fromRGB(178, 36, 102),
		BgBot = Color3.fromRGB(64, 18, 62),
		Accent = Color3.fromRGB(255, 212, 58),
		TiltDeg = 2.8,
	},
	{
		SegIdx = 10,
		Title = "OHIO KEEPER AI",
		Sub = "HE ACTUALLY DIVES NOW",
		Tag = "REAL?!",
		BgTop = Color3.fromRGB(26, 118, 168),
		BgBot = Color3.fromRGB(20, 42, 92),
		Accent = Color3.fromRGB(92, 242, 142),
		TiltDeg = -2.4,
	},
	{
		SegIdx = 12,
		Title = "PRESS [L] FOR DRIP",
		Sub = "NO DEFAULT BOOTS ALLOWED",
		Tag = "W MANS",
		BgTop = Color3.fromRGB(168, 92, 22),
		BgBot = Color3.fromRGB(72, 28, 42),
		Accent = Color3.fromRGB(255, 224, 92),
		TiltDeg = 3.2,
	},
	{
		SegIdx = 19,
		Title = "SKIBIDI STRIKER",
		Sub = "MISS OPEN NET = -1000 AURA",
		Tag = "COOKED",
		BgTop = Color3.fromRGB(164, 34, 78),
		BgBot = Color3.fromRGB(56, 16, 68),
		Accent = Color3.fromRGB(64, 232, 255),
		TiltDeg = 3.4,
	},
	{
		SegIdx = 21,
		Title = "LET BRO COOK",
		Sub = "POWER SHOT COOLDOWN READY",
		Tag = "PRIME R9",
		BgTop = Color3.fromRGB(48, 38, 148),
		BgBot = Color3.fromRGB(24, 18, 72),
		Accent = Color3.fromRGB(255, 112, 198),
		TiltDeg = -3.0,
	},
	{
		SegIdx = 25,
		Title = "TOUCH GRASS?",
		Sub = "BRO WE SCORE ON IT DAILY",
		Tag = "SIGMA FC",
		BgTop = Color3.fromRGB(28, 128, 82),
		BgBot = Color3.fromRGB(18, 52, 62),
		Accent = Color3.fromRGB(255, 212, 58),
		TiltDeg = 2.6,
	},
	{
		SegIdx = 27,
		Title = "ONLY BANGERS",
		Sub = "CURVE SHOT + SIUUU = WIN",
		Tag = "GOATED",
		BgTop = Color3.fromRGB(142, 34, 168),
		BgBot = Color3.fromRGB(48, 18, 84),
		Accent = Color3.fromRGB(92, 242, 142),
		TiltDeg = -3.2,
	},
}

local function buildBrainrotPosters(parent: Instance, center: Vector3, radius: number, segments: number)
	local folder = Instance.new("Folder")
	folder.Name = "BrainrotPosters"
	folder.Parent = parent

	local dTheta = (2 * math.pi) / segments

	for idx, spec in BRAINROT_POSTERS do
		local theta = (spec.SegIdx + 0.5) * dTheta
		local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
		local pos = center + radial * (radius - 0.85) + Vector3.new(0, 17.6, 0)
		local cf = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z)) * CFrame.Angles(0, 0, math.rad(spec.TiltDeg))

		-- Clean matte frame backing (no Neon rainbow glow)
		makePart({
			Name = "PosterFrame_" .. tostring(idx),
			Size = Vector3.new(9.0, 5.0, 0.22),
			CFrame = cf * CFrame.new(0, 0, 0.08),
			Color = Color3.fromRGB(68, 74, 86),
			Material = Enum.Material.Slate,
			Parent = folder,
		})

		local board = makePart({
			Name = "PosterBoard_" .. tostring(idx),
			Size = Vector3.new(8.5, 4.5, 0.26),
			CFrame = cf,
			Color = spec.BgBot,
			Material = Enum.Material.SmoothPlastic,
			Parent = folder,
		})

		local gui = Instance.new("SurfaceGui")
		gui.Name = "BrainrotPosterGui"
		gui.Face = Enum.NormalId.Front
		gui.CanvasSize = Vector2.new(540, 290)
		gui.LightInfluence = 0.65
		gui.Brightness = 0.90
		gui.Parent = board

		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		bg.BorderSizePixel = 0
		bg.Parent = gui

		local grad = Instance.new("UIGradient")
		grad.Rotation = 115
		grad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, spec.BgTop),
			ColorSequenceKeypoint.new(1, spec.BgBot),
		})
		grad.Parent = bg

		local stroke = Instance.new("UIStroke")
		stroke.Color = spec.Accent
		stroke.Thickness = 6
		stroke.Parent = bg

		local tagPill = Instance.new("TextLabel")
		tagPill.Size = UDim2.new(0, 180, 0, 42)
		tagPill.Position = UDim2.new(0.5, -90, 0, 18)
		tagPill.BackgroundColor3 = spec.Accent
		tagPill.BorderSizePixel = 0
		tagPill.Font = Enum.Font.GothamBlack
		tagPill.Text = "★ " .. spec.Tag .. " ★"
		tagPill.TextColor3 = Color3.fromRGB(20, 16, 38)
		tagPill.TextSize = 22
		tagPill.Rotation = -2
		tagPill.Parent = bg
		Instance.new("UICorner", tagPill).CornerRadius = UDim.new(0, 10)

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Size = UDim2.new(0.92, 0, 0, 94)
		titleLbl.Position = UDim2.new(0.04, 0, 0, 74)
		titleLbl.BackgroundTransparency = 1
		titleLbl.Font = Enum.Font.GothamBlack
		titleLbl.Text = spec.Title
		titleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
		titleLbl.TextScaled = true
		titleLbl.Parent = bg
		local titleOut = Instance.new("UIStroke")
		titleOut.Color = Color3.fromRGB(16, 12, 34)
		titleOut.Thickness = 4
		titleOut.Parent = titleLbl

		local subLbl = Instance.new("TextLabel")
		subLbl.Size = UDim2.new(0.90, 0, 0, 46)
		subLbl.Position = UDim2.new(0.05, 0, 0, 190)
		subLbl.BackgroundTransparency = 1
		subLbl.Font = Enum.Font.GothamBlack
		subLbl.Text = spec.Sub
		subLbl.TextColor3 = spec.Accent
		subLbl.TextScaled = true
		subLbl.Parent = bg
	end
end

local function buildFloorStickers(parent: Instance, center: Vector3)
	local folder = Instance.new("Folder")
	folder.Name = "BrainrotFloorStickers"
	folder.Parent = parent

	local stickers = {
		{ AngleDeg = 35, Radius = 24.5, Text = "+1000 AURA", Sub = "KEEP WALKING", Color = Color3.fromRGB(255, 212, 58) },
		{ AngleDeg = 128, Radius = 24.5, Text = "LOCK IN BRO", Sub = "MATCHDAY", Color = Color3.fromRGB(64, 224, 255) },
		{ AngleDeg = 232, Radius = 24.5, Text = "SLOP FC", Sub = "PRIME ERA", Color = Color3.fromRGB(255, 92, 178) },
		{ AngleDeg = 325, Radius = 24.5, Text = "TOP BINS ONLY", Sub = "NO SKIES", Color = Color3.fromRGB(92, 242, 142) },
	}

	local stickerY = center.Y + 0.046
	for idx, st in stickers do
		local rad = math.rad(st.AngleDeg)
		local pos = Vector3.new(center.X + math.sin(rad) * st.Radius, stickerY, center.Z - math.cos(rad) * st.Radius)
		local cf = CFrame.lookAt(pos, Vector3.new(center.X, stickerY, center.Z))

		local plate = makePart({
			Name = "FloorSticker_" .. tostring(idx),
			Size = Vector3.new(6.8, 0.014, 3.2),
			CFrame = cf,
			Color = Color3.fromRGB(30, 22, 60),
			Material = Enum.Material.SmoothPlastic,
			Parent = folder,
		})

		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Top
		gui.CanvasSize = Vector2.new(440, 200)
		gui.LightInfluence = 0.60
		gui.Brightness = 0.90
		gui.Parent = plate

		local frame = Instance.new("Frame")
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundColor3 = Color3.fromRGB(32, 22, 66)
		frame.BorderSizePixel = 0
		frame.Parent = gui
		Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 24)
		local stroke = Instance.new("UIStroke")
		stroke.Color = st.Color
		stroke.Thickness = 8
		stroke.Parent = frame

		local mainLbl = Instance.new("TextLabel")
		mainLbl.Size = UDim2.new(0.92, 0, 0.56, 0)
		mainLbl.Position = UDim2.new(0.04, 0, 0.10, 0)
		mainLbl.BackgroundTransparency = 1
		mainLbl.Font = Enum.Font.GothamBlack
		mainLbl.Text = "★ " .. st.Text .. " ★"
		mainLbl.TextColor3 = st.Color
		mainLbl.TextScaled = true
		mainLbl.Parent = frame

		local subLbl = Instance.new("TextLabel")
		subLbl.Size = UDim2.new(0.88, 0, 0.26, 0)
		subLbl.Position = UDim2.new(0.06, 0, 0.66, 0)
		subLbl.BackgroundTransparency = 1
		subLbl.Font = Enum.Font.GothamBold
		subLbl.Text = st.Sub
		subLbl.TextColor3 = Color3.fromRGB(236, 242, 255)
		subLbl.TextScaled = true
		subLbl.Parent = frame
	end
end

function LobbyBrainrotBuilder.build(
	lobbyRoot: Folder,
	center: Vector3,
	radius: number,
	_wallH: number,
	_domeH: number,
	segments: number
)
	local brainrotRoot = Instance.new("Folder")
	brainrotRoot.Name = "LobbyBrainrotAndLights"
	brainrotRoot.Parent = lobbyRoot

	buildBrainrotPosters(brainrotRoot, center, radius, segments)
	buildFloorStickers(brainrotRoot, center)
end

return LobbyBrainrotBuilder
