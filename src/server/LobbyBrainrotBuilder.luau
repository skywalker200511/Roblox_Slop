--!strict
-- Tasks 13 & 14 (Server): Lobby "Brainrot" Atmosphere & Pulsating Rainbow Lights.
-- Adds:
-- - Task 13: Chaotic meme/brainrot wall posters, floating spinning 3D props
--   (golden balls, stars, crowns, aura plaques), playful inner-walkway floor
--   stickers, hanging brainrot marquee ticker around the center halo, and
--   drifting lobby confetti sparkles.
-- - Task 14: Pulsating rainbow neon rings around the perimeter cove, dome ribs,
--   suspended center halo, inner floor ring accents, and synchronized rainbow
--   ceiling PointLights/SpotLights animated smoothly client-side at 60 FPS.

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

local function tagRainbowPart(part: BasePart, phase: number, speed: number?, sat: number?, val: number?)
	part:SetAttribute("RainbowPart", true)
	part:SetAttribute("RainbowPhase", phase)
	part:SetAttribute("RainbowSpeed", speed or 0.22)
	part:SetAttribute("RainbowSat", sat or 0.88)
	part:SetAttribute("RainbowVal", val or 1.0)
end

local function tagRainbowLight(light: Light, phase: number, baseBrightness: number, pulseAmp: number, pulseFreq: number?)
	light:SetAttribute("RainbowLight", true)
	light:SetAttribute("RainbowPhase", phase)
	light:SetAttribute("BaseBrightness", baseBrightness)
	light:SetAttribute("PulseAmp", pulseAmp)
	light:SetAttribute("PulseFreq", pulseFreq or 3.6)
end

-- =========================================================================
-- TASK 13: BRAINROT WALL POSTERS, FLOOR STICKERS, FLOATING 3D PROPS & TICKER
-- =========================================================================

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

		-- Neon glowing rainbow backing frame
		local frameBack = makePart({
			Name = "PosterFrame_" .. tostring(idx),
			Size = Vector3.new(9.1, 5.1, 0.22),
			CFrame = cf * CFrame.new(0, 0, 0.08),
			Color = spec.Accent,
			Material = Enum.Material.Neon,
			Parent = folder,
		})
		tagRainbowPart(frameBack, (idx - 1) / #BRAINROT_POSTERS, 0.16, 0.85, 0.95)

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
		gui.LightInfluence = 0.25
		gui.Brightness = 1.05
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

	-- InnerWalkway top is +0.036; place sticker plates cleanly at +0.046 (zero Z-fighting)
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
		gui.LightInfluence = 0.45
		gui.Brightness = 0.95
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

local function buildFloatingBrainrotProps(parent: Instance, center: Vector3)
	local folder = Instance.new("Folder")
	folder.Name = "BrainrotFloatingProps"
	folder.Parent = parent

	-- 6 high-altitude floating & spinning meme trophies / balls / aura plaques around the room
	local propSpecs = {
		{ AngleDeg = 42, Radius = 25, Height = 15.5, Kind = "GoldenBall", Label = "GOLDEN SLOP" },
		{ AngleDeg = 102, Radius = 26, Height = 16.8, Kind = "AuraPlaque", Label = "+999 AURA" },
		{ AngleDeg = 162, Radius = 24, Height = 15.2, Kind = "StarCrown", Label = "GOAT STATUS" },
		{ AngleDeg = 202, Radius = 24, Height = 15.8, Kind = "GoldenBall", Label = "TOP BINS" },
		{ AngleDeg = 258, Radius = 26, Height = 16.5, Kind = "AuraPlaque", Label = "W MANS FC" },
		{ AngleDeg = 318, Radius = 25, Height = 15.4, Kind = "StarCrown", Label = "SIGMA DRIP" },
	}

	for idx, spec in propSpecs do
		local rad = math.rad(spec.AngleDeg)
		local pos = Vector3.new(
			center.X + math.sin(rad) * spec.Radius,
			center.Y + spec.Height,
			center.Z - math.cos(rad) * spec.Radius
		)

		local propPart: Part
		if spec.Kind == "GoldenBall" then
			propPart = makePart({
				Name = "FloatingGoldBall_" .. tostring(idx),
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(2.8, 2.8, 2.8),
				CFrame = CFrame.new(pos),
				Color = Color3.fromRGB(255, 212, 58),
				Material = Enum.Material.Neon,
				Parent = folder,
			})
			tagRainbowPart(propPart, (idx - 1) / #propSpecs, 0.20, 0.72, 1.0)
		elseif spec.Kind == "StarCrown" then
			propPart = makePart({
				Name = "FloatingStarBlock_" .. tostring(idx),
				Size = Vector3.new(2.2, 2.2, 2.2),
				CFrame = CFrame.new(pos) * CFrame.Angles(math.rad(35), math.rad(45), 0),
				Color = Color3.fromRGB(255, 92, 178),
				Material = Enum.Material.Neon,
				Parent = folder,
			})
			tagRainbowPart(propPart, (idx - 1) / #propSpecs + 0.35, 0.24, 0.85, 1.0)
		else
			propPart = makePart({
				Name = "FloatingAuraPlaque_" .. tostring(idx),
				Size = Vector3.new(5.6, 1.8, 0.32),
				CFrame = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z)),
				Color = Color3.fromRGB(36, 22, 78),
				Material = Enum.Material.SmoothPlastic,
				Parent = folder,
			})

			for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
				local gui = Instance.new("SurfaceGui")
				gui.Face = face
				gui.CanvasSize = Vector2.new(360, 120)
				gui.LightInfluence = 0.2
				gui.Brightness = 1.1
				gui.Parent = propPart

				local bg = Instance.new("Frame")
				bg.Size = UDim2.fromScale(1, 1)
				bg.BackgroundColor3 = Color3.fromRGB(48, 24, 98)
				bg.BorderSizePixel = 0
				bg.Parent = gui
				Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 18)
				local st = Instance.new("UIStroke")
				st.Color = Color3.fromRGB(255, 212, 58)
				st.Thickness = 6
				st.Parent = bg

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.fromScale(0.92, 0.82)
				lbl.Position = UDim2.fromScale(0.04, 0.09)
				lbl.BackgroundTransparency = 1
				lbl.Font = Enum.Font.GothamBlack
				lbl.Text = "⚡ " .. spec.Label .. " ⚡"
				lbl.TextColor3 = Color3.fromRGB(255, 224, 96)
				lbl.TextScaled = true
				lbl.Parent = bg
			end
		end

		propPart:SetAttribute("BrainrotFloat", true)
		propPart:SetAttribute("BaseX", pos.X)
		propPart:SetAttribute("BaseY", pos.Y)
		propPart:SetAttribute("BaseZ", pos.Z)
		propPart:SetAttribute("FloatPhase", idx * 1.15)
		propPart:SetAttribute("SpinSpeed", if spec.Kind == "AuraPlaque" then 0.55 else 1.25)
		propPart:SetAttribute("BobAmp", 0.75)

		-- Subtle sparkle emitter on each floating trophy
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "PropSparkles"
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 92)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(64, 224, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 92, 178)),
		})
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.24), NumberSequenceKeypoint.new(1, 0.03) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.6, 1.2)
		pe.Rate = 4
		pe.Speed = NumberRange.new(0.8, 2.0)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.LightEmission = 0.55
		pe.Parent = propPart
	end
end

local function buildOverheadBrainrotTicker(parent: Instance, center: Vector3, wallH: number, domeH: number)
	local folder = Instance.new("Folder")
	folder.Name = "BrainrotOverheadTicker"
	folder.Parent = parent

	local phiMax = math.rad(78)
	local oculusY = center.Y + wallH + domeH * math.sin(phiMax)
	local haloY = oculusY - 5.0
	local tickerY = haloY - 1.9
	local tickerR = 13.8

	-- 4 large floating marquee panels hanging just beneath the suspended halo
	for i = 0, 3 do
		local angle = i * (math.pi * 0.5)
		local radial = Vector3.new(math.sin(angle), 0, -math.cos(angle))
		local pos = Vector3.new(center.X, tickerY, center.Z) + radial * tickerR
		local cf = CFrame.lookAt(pos, Vector3.new(center.X, tickerY, center.Z)) * CFrame.Angles(0, math.pi, 0)

		local panel = makePart({
			Name = "BrainrotTickerPanel_" .. tostring(i + 1),
			Size = Vector3.new(16.5, 2.2, 0.26),
			CFrame = cf,
			Color = Color3.fromRGB(28, 18, 62),
			Material = Enum.Material.SmoothPlastic,
			Parent = folder,
		})
		panel:SetAttribute("BrainrotTickerPanel", true)
		panel:SetAttribute("TickerOffset", i)

		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Name = "TickerGui_" .. face.Name
			gui.Face = face
			gui.CanvasSize = Vector2.new(820, 110)
			gui.LightInfluence = 0.15
			gui.Brightness = 1.15
			gui.Parent = panel

			local bg = Instance.new("Frame")
			bg.Size = UDim2.fromScale(1, 1)
			bg.BackgroundColor3 = Color3.fromRGB(32, 18, 72)
			bg.BorderSizePixel = 0
			bg.Parent = gui
			Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 14)

			local st = Instance.new("UIStroke")
			st.Name = "TickerStroke"
			st.Color = Color3.fromRGB(64, 224, 255)
			st.Thickness = 5
			st.Parent = bg

			local lbl = Instance.new("TextLabel")
			lbl.Name = "TickerText"
			lbl.Size = UDim2.fromScale(0.94, 0.80)
			lbl.Position = UDim2.fromScale(0.03, 0.10)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.GothamBlack
			lbl.Text = "★ ROBLOX SLOP FC  •  +9999 AURA LOBBY ★"
			lbl.TextColor3 = Color3.fromRGB(255, 224, 82)
			lbl.TextScaled = true
			lbl.Parent = bg
		end
	end

	-- Gentle ambient rainbow confetti drifting down from the overhead halo
	local confettiEmitterPart = makePart({
		Name = "LobbyConfettiCloud",
		Size = Vector3.new(26, 0.5, 26),
		CFrame = CFrame.new(center.X, haloY - 1.2, center.Z),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		Parent = folder,
	})
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "AmbientBrainrotConfetti"
	pe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, Color3.fromRGB(255, 92, 178)),
		ColorSequenceKeypoint.new(0.33, Color3.fromRGB(64, 224, 255)),
		ColorSequenceKeypoint.new(0.66, Color3.fromRGB(255, 212, 58)),
		ColorSequenceKeypoint.new(1.0, Color3.fromRGB(92, 242, 142)),
	})
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.24),
		NumberSequenceKeypoint.new(0.75, 0.20),
		NumberSequenceKeypoint.new(1, 0.04),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.20),
		NumberSequenceKeypoint.new(0.85, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Lifetime = NumberRange.new(4.5, 7.5)
	pe.Rate = 12
	pe.Speed = NumberRange.new(1.0, 2.4)
	pe.EmissionDirection = Enum.NormalId.Bottom
	pe.SpreadAngle = Vector2.new(30, 30)
	pe.Acceleration = Vector3.new(0, -0.5, 0)
	pe.RotSpeed = NumberRange.new(-120, 120)
	pe.Rotation = NumberRange.new(0, 360)
	pe.LightEmission = 0.40
	pe.Parent = confettiEmitterPart
end

-- =========================================================================
-- TASK 14: PULSATING RAINBOW LIGHTS ALL OVER THE LOBBY
-- =========================================================================

local function buildPulsatingRainbowLights(
	parent: Instance,
	center: Vector3,
	radius: number,
	wallH: number,
	domeH: number,
	segments: number
)
	local folder = Instance.new("Folder")
	folder.Name = "PulsatingRainbowLights"
	folder.Parent = parent

	local dTheta = (2 * math.pi) / segments

	-- 1. Full 360-degree Upper Perimeter Rainbow LED Wave Strip (32 neon tubes)
	local coveWidth = 2 * (radius - 0.85) * math.tan(dTheta * 0.5) + 0.12
	for i = 0, segments - 1 do
		local theta = (i + 0.5) * dTheta
		local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
		local right = Vector3.new(math.cos(theta), 0, math.sin(theta))
		local phase = i / segments

		-- Upper cornice neon rainbow wave bar
		local upperPos = center + radial * (radius - 0.92) + Vector3.new(0, wallH - 2.65, 0)
		local upperTube = makePart({
			Name = "RainbowCoveTube_" .. tostring(i + 1),
			Size = Vector3.new(coveWidth, 0.34, 0.28),
			CFrame = CFrame.fromMatrix(upperPos, right, Vector3.yAxis, radial),
			Color = Color3.fromHSV(phase, 0.90, 1.0),
			Material = Enum.Material.Neon,
			Parent = folder,
		})
		tagRainbowPart(upperTube, phase, 0.24, 0.90, 1.0)

		-- Lower baseboard subtle rainbow neon strip (every other segment for crisp arcade rhythm)
		if i % 2 == 0 then
			local floorRingR = 35.15
			local floorW = 2 * floorRingR * math.tan(dTheta * 0.5) + 0.08
			local floorPos = center + radial * floorRingR + Vector3.new(0, 0.102, 0)
			local floorStrip = makePart({
				Name = "RainbowFloorAccent_" .. tostring(i + 1),
				Size = Vector3.new(floorW * 0.82, 0.022, 0.22),
				CFrame = CFrame.fromMatrix(floorPos, right, Vector3.yAxis, -radial),
				Color = Color3.fromHSV(phase, 0.85, 0.95),
				Material = Enum.Material.Neon,
				Parent = folder,
			})
			tagRainbowPart(floorStrip, phase + 0.5, 0.22, 0.85, 0.95)
		end
	end

	-- 2. Suspended Center Halo Rainbow Neon Ring (24 segments) + Pulsing Center Wash Light
	local phiMax = math.rad(78)
	local oculusY = center.Y + wallH + domeH * math.sin(phiMax)
	local haloY = oculusY - 5.0
	local haloR = 13.5
	local haloSegs = 24
	local hdTheta = (2 * math.pi) / haloSegs
	local hSegW = 2 * haloR * math.tan(hdTheta * 0.5) + 0.14

	for i = 0, haloSegs - 1 do
		local theta = (i + 0.5) * hdTheta
		local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
		local right = Vector3.new(math.cos(theta), 0, math.sin(theta))
		local pos = Vector3.new(center.X, haloY - 0.62, center.Z) + radial * haloR
		local phase = i / haloSegs

		local haloTube = makePart({
			Name = "RainbowHaloTube_" .. tostring(i + 1),
			Size = Vector3.new(hSegW, 0.28, 0.48),
			CFrame = CFrame.fromMatrix(pos, right, Vector3.yAxis, radial),
			Color = Color3.fromHSV(phase, 0.90, 1.0),
			Material = Enum.Material.Neon,
			Parent = folder,
		})
		tagRainbowPart(haloTube, phase, 0.30, 0.90, 1.0)
	end

	local centerPulseAnchor = makePart({
		Name = "RainbowCenterLightAnchor",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(center.X, haloY - 1.4, center.Z),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		Parent = folder,
	})
	local centerSpot = Instance.new("SpotLight")
	centerSpot.Name = "RainbowCenterSpot"
	centerSpot.Face = Enum.NormalId.Bottom
	centerSpot.Color = Color3.fromHSV(0, 0.78, 1.0)
	centerSpot.Brightness = 1.05
	centerSpot.Range = 58
	centerSpot.Angle = 120
	centerSpot.Shadows = false
	centerSpot.Parent = centerPulseAnchor
	tagRainbowLight(centerSpot, 0.0, 0.75, 0.55, 3.2)

	-- 3. Inner Ring (8) & Outer Ring (8) Pulsating Rainbow Ceiling Orbs + PointLights/SpotLights
	local innerR = 25.0
	local innerY = center.Y + 26.8
	for i = 0, 7 do
		local angle = (i + 0.5) * (math.pi * 2 / 8)
		local phase = i / 8
		local pos = Vector3.new(center.X + math.sin(angle) * innerR, innerY, center.Z - math.cos(angle) * innerR)

		local orb = makePart({
			Name = "RainbowInnerOrb_" .. tostring(i + 1),
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.55, 1.55, 1.55),
			CFrame = CFrame.new(pos),
			Color = Color3.fromHSV(phase, 0.90, 1.0),
			Material = Enum.Material.Neon,
			Parent = folder,
		})
		tagRainbowPart(orb, phase, 0.26, 0.88, 1.0)

		local spot = Instance.new("SpotLight")
		spot.Name = "RainbowInnerSpot"
		spot.Face = Enum.NormalId.Bottom
		spot.Color = Color3.fromHSV(phase, 0.72, 1.0)
		spot.Brightness = 0.85
		spot.Range = 52
		spot.Angle = 105
		spot.Shadows = false
		spot.Parent = orb
		tagRainbowLight(spot, phase, 0.55, 0.55, 4.0)
	end

	local outerR = 44.5
	local outerY = center.Y + 21.4
	for i = 0, 7 do
		local angle = (i + 0.25) * (math.pi * 2 / 8)
		local phase = (i / 8) + 0.5
		local pos = Vector3.new(center.X + math.sin(angle) * outerR, outerY, center.Z - math.cos(angle) * outerR)

		local orb = makePart({
			Name = "RainbowOuterOrb_" .. tostring(i + 1),
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.35, 1.35, 1.35),
			CFrame = CFrame.new(pos),
			Color = Color3.fromHSV(phase % 1, 0.90, 1.0),
			Material = Enum.Material.Neon,
			Parent = folder,
		})
		tagRainbowPart(orb, phase, 0.22, 0.88, 1.0)

		local ptLight = Instance.new("PointLight")
		ptLight.Name = "RainbowOuterPoint"
		ptLight.Color = Color3.fromHSV(phase % 1, 0.70, 1.0)
		ptLight.Brightness = 0.65
		ptLight.Range = 36
		ptLight.Shadows = false
		ptLight.Parent = orb
		tagRainbowLight(ptLight, phase, 0.42, 0.42, 3.4)
	end

	-- 4. Vertical Pulsating Rainbow Pillar Strips along 8 evenly spaced wall pilasters
	for i = 0, 7 do
		local segIdx = i * 4
		if segIdx ~= 0 then -- Keep center TV/Door seam clean
			local seamTheta = segIdx * dTheta
			local radial = Vector3.new(math.sin(seamTheta), 0, -math.cos(seamTheta))
			local right = Vector3.new(math.cos(seamTheta), 0, math.sin(seamTheta))
			local pos = center + radial * (radius - 1.15) + Vector3.new(0, wallH * 0.52, 0)
			local phase = i / 8

			local strip = makePart({
				Name = "RainbowPillarStrip_" .. tostring(i + 1),
				Size = Vector3.new(0.24, wallH - 5.2, 0.20),
				CFrame = CFrame.fromMatrix(pos, right, Vector3.yAxis, radial),
				Color = Color3.fromHSV(phase, 0.90, 1.0),
				Material = Enum.Material.Neon,
				Parent = folder,
			})
			tagRainbowPart(strip, phase, 0.28, 0.90, 1.0)
		end
	end
end

function LobbyBrainrotBuilder.build(
	lobbyRoot: Folder,
	center: Vector3,
	radius: number,
	wallH: number,
	domeH: number,
	segments: number
)
	local brainrotRoot = Instance.new("Folder")
	brainrotRoot.Name = "LobbyBrainrotAndLights"
	brainrotRoot.Parent = lobbyRoot

	buildBrainrotPosters(brainrotRoot, center, radius, segments)
	buildFloorStickers(brainrotRoot, center)
	buildFloatingBrainrotProps(brainrotRoot, center)
	buildOverheadBrainrotTicker(brainrotRoot, center, wallH, domeH)
	buildPulsatingRainbowLights(brainrotRoot, center, radius, wallH, domeH, segments)
end

return LobbyBrainrotBuilder
