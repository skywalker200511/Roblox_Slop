--!strict
-- Lobby Decor Builder (Server):
-- Builds curved wall posters hugging the circular perimeter wall flush with
-- zero clipping (Task 3), plus floor stickers (scheduled for Task 4 cleanup).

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
	},
	{
		SegIdx = 6,
		Title = "NO THOUGHTS",
		Sub = "JUST TOP BINS & VIBES",
		Tag = "LOCK IN",
		BgTop = Color3.fromRGB(178, 36, 102),
		BgBot = Color3.fromRGB(64, 18, 62),
		Accent = Color3.fromRGB(255, 212, 58),
	},
	{
		SegIdx = 10,
		Title = "OHIO KEEPER AI",
		Sub = "HE ACTUALLY DIVES NOW",
		Tag = "REAL?!",
		BgTop = Color3.fromRGB(26, 118, 168),
		BgBot = Color3.fromRGB(20, 42, 92),
		Accent = Color3.fromRGB(92, 242, 142),
	},
	{
		SegIdx = 12,
		Title = "PRESS [L] FOR DRIP",
		Sub = "NO DEFAULT BOOTS ALLOWED",
		Tag = "W MANS",
		BgTop = Color3.fromRGB(168, 92, 22),
		BgBot = Color3.fromRGB(72, 28, 42),
		Accent = Color3.fromRGB(255, 224, 92),
	},
	{
		SegIdx = 19,
		Title = "SKIBIDI STRIKER",
		Sub = "MISS OPEN NET = -1000 AURA",
		Tag = "COOKED",
		BgTop = Color3.fromRGB(164, 34, 78),
		BgBot = Color3.fromRGB(56, 16, 68),
		Accent = Color3.fromRGB(64, 232, 255),
	},
	{
		SegIdx = 21,
		Title = "LET BRO COOK",
		Sub = "POWER SHOT COOLDOWN READY",
		Tag = "PRIME R9",
		BgTop = Color3.fromRGB(48, 38, 148),
		BgBot = Color3.fromRGB(24, 18, 72),
		Accent = Color3.fromRGB(255, 112, 198),
	},
	{
		SegIdx = 25,
		Title = "TOUCH GRASS?",
		Sub = "BRO WE SCORE ON IT DAILY",
		Tag = "SIGMA FC",
		BgTop = Color3.fromRGB(28, 128, 82),
		BgBot = Color3.fromRGB(18, 52, 62),
		Accent = Color3.fromRGB(255, 212, 58),
	},
	{
		SegIdx = 27,
		Title = "ONLY BANGERS",
		Sub = "CURVE SHOT + SIUUU = WIN",
		Tag = "GOATED",
		BgTop = Color3.fromRGB(142, 34, 168),
		BgBot = Color3.fromRGB(48, 18, 84),
		Accent = Color3.fromRGB(92, 242, 142),
	},
}

-- Task 3: Curved multi-segment wall posters hugging the circular perimeter wall
-- flush with zero clipping and pixel-exact clipped SurfaceGui alignment.
local function buildBrainrotPosters(parent: Instance, center: Vector3, radius: number, segments: number)
	local folder = Instance.new("Folder")
	folder.Name = "BrainrotPosters"
	folder.Parent = parent

	local dTheta = (2 * math.pi) / segments
	local frontRadius = radius - 0.56
	local thickness = 0.22
	local centerR = frontRadius + thickness * 0.5
	local arcWidth = 8.4
	local posterH = 4.4
	local segCount = 4
	local totalAngle = arcWidth / frontRadius
	local dA = totalAngle / segCount
	local segW = 2 * frontRadius * math.tan(dA * 0.5) + 0.010

	local totalCanvasW = 560
	local segCanvasW = math.floor(totalCanvasW / segCount) -- 140px per slice
	local canvasH = 290

	for idx, spec in BRAINROT_POSTERS do
		local centerTheta = (spec.SegIdx + 0.5) * dTheta
		local posterModel = Instance.new("Model")
		posterModel.Name = "CurvedPoster_" .. tostring(idx)
		posterModel.Parent = folder

		for k = 0, segCount - 1 do
			local theta = centerTheta - totalAngle * 0.5 + (k + 0.5) * dA
			local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
			local pos = Vector3.new(
				center.X + radial.X * centerR,
				center.Y + 17.6,
				center.Z + radial.Z * centerR
			)
			local cf = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))

			local board = makePart({
				Name = "PosterSeg_" .. tostring(k + 1),
				Size = Vector3.new(segW, posterH, thickness),
				CFrame = cf,
				Color = Color3.fromRGB(68, 74, 86),
				Material = Enum.Material.Slate,
				Parent = posterModel,
			})

			local gui = Instance.new("SurfaceGui")
			gui.Name = "BrainrotPosterGui_" .. tostring(k + 1)
			gui.Face = Enum.NormalId.Front
			gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
			gui.CanvasSize = Vector2.new(segCanvasW, canvasH)
			gui.LightInfluence = 0.65
			gui.Brightness = 0.90
			gui.ClipsDescendants = true
			gui.Parent = board

			local clipRoot = Instance.new("Frame")
			clipRoot.Size = UDim2.fromScale(1, 1)
			clipRoot.BackgroundTransparency = 1
			clipRoot.BorderSizePixel = 0
			clipRoot.ClipsDescendants = true
			clipRoot.Parent = gui

			local bg = Instance.new("Frame")
			bg.Size = UDim2.new(0, totalCanvasW, 0, canvasH)
			bg.Position = UDim2.new(0, -k * segCanvasW, 0, 0)
			bg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			bg.BorderSizePixel = 0
			bg.Parent = clipRoot

			local grad = Instance.new("UIGradient")
			grad.Rotation = 115
			grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, spec.BgTop),
				ColorSequenceKeypoint.new(1, spec.BgBot),
			})
			grad.Parent = bg

			-- Inner border bars (clipped reliably per curved slice)
			local bThick = 7
			local borderSpecs = {
				{ Size = UDim2.new(1, 0, 0, bThick), Pos = UDim2.new(0, 0, 0, 0) },
				{ Size = UDim2.new(1, 0, 0, bThick), Pos = UDim2.new(0, 0, 1, -bThick) },
				{ Size = UDim2.new(0, bThick, 1, 0), Pos = UDim2.new(0, 0, 0, 0) },
				{ Size = UDim2.new(0, bThick, 1, 0), Pos = UDim2.new(1, -bThick, 0, 0) },
			}
			for _, bs in borderSpecs do
				local bar = Instance.new("Frame")
				bar.Size = bs.Size
				bar.Position = bs.Pos
				bar.BackgroundColor3 = spec.Accent
				bar.BorderSizePixel = 0
				bar.Parent = bg
			end

			local tagPill = Instance.new("TextLabel")
			tagPill.Size = UDim2.new(0, 192, 0, 42)
			tagPill.Position = UDim2.new(0.5, -96, 0, 20)
			tagPill.BackgroundColor3 = spec.Accent
			tagPill.BorderSizePixel = 0
			tagPill.Font = Enum.Font.GothamBlack
			tagPill.Text = "★ " .. spec.Tag .. " ★"
			tagPill.TextColor3 = Color3.fromRGB(20, 16, 38)
			tagPill.TextSize = 22
			tagPill.Parent = bg
			Instance.new("UICorner", tagPill).CornerRadius = UDim.new(0, 10)

			local titleLbl = Instance.new("TextLabel")
			titleLbl.Size = UDim2.new(1, -40, 0, 92)
			titleLbl.Position = UDim2.new(0, 20, 0, 78)
			titleLbl.BackgroundTransparency = 1
			titleLbl.Font = Enum.Font.GothamBlack
			titleLbl.Text = spec.Title
			titleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
			titleLbl.TextSize = 48
			titleLbl.Parent = bg

			local subLbl = Instance.new("TextLabel")
			subLbl.Size = UDim2.new(1, -44, 0, 44)
			subLbl.Position = UDim2.new(0, 22, 0, 192)
			subLbl.BackgroundTransparency = 1
			subLbl.Font = Enum.Font.GothamBlack
			subLbl.Text = spec.Sub
			subLbl.TextColor3 = spec.Accent
			subLbl.TextSize = 26
			subLbl.Parent = bg
		end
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
