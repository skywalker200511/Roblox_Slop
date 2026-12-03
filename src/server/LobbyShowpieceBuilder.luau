--!strict
-- Builds the 3D Lobby Showpiece Pedestals and larger, hovering 3D footballer
-- mannequins in the open rear showcase arc (+Z) of the circular dressing room:
--   Common    = 196 deg (rear-left, STREET BALLER)
--   Legendary = 180 deg (elevated rear-center centerpiece, BALLON D'OR GOAT)
--   Epic      = 164 deg (rear-right, NIGHT PHANTOM)
-- Pedestal cylinders are stacked strictly sequentially with zero coplanar top
-- faces (fixing material Z-fighting), and mannequins scale up (1.35x / 1.42x)
-- and hover cleanly above the pedestal so boots/shoes are clearly visible.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterBuilder = require(script.Parent.CharacterBuilder)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)

local LobbyShowpieceBuilder = {}

local SLOT_ANGLES_DEG: { [string]: number } = {
	Common = 196,
	Legendary = 180,
	Epic = 164,
}

local SLOT_PHASE: { [string]: number } = {
	Common = 0.0,
	Legendary = 2.1,
	Epic = 4.2,
}

local RARITY_ACCENTS: { [string]: Color3 } = {
	Common = Color3.fromRGB(92, 242, 142),
	Rare = Color3.fromRGB(64, 224, 255),
	Epic = Color3.fromRGB(255, 92, 178),
	Legendary = Color3.fromRGB(255, 212, 58),
}

-- Distance from HumanoidRootPart center to boot sole bottom at 1.0x rig scale
local ROOT_TO_SOLE_Y = 3.45

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	CanQuery: boolean?,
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
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then
		p.Shape = props.Shape
	end
	p.CFrame = props.CFrame
	p.Parent = props.Parent
	return p
end

-- Spawns, dresses, scales up, and hovers the 3D bundle mannequin cleanly above
-- the pedestal stage so boots, socks, kit, and accessories read clearly.
local function spawnMannequinOnStage(
	parent: Instance,
	bundle: CosmeticsConfig.ShowpieceBundle,
	stageTopY: number,
	standPos: Vector3,
	center: Vector3,
	mannequinScale: number,
	hoverClearance: number
): Model
	local rootY = stageTopY + (ROOT_TO_SOLE_Y * mannequinScale) + hoverClearance
	local lookTarget = Vector3.new(center.X, rootY, center.Z)
	local standCF = CFrame.lookAt(Vector3.new(standPos.X, rootY, standPos.Z), lookTarget)

	local rig = CharacterBuilder.createRig(
		"ShowpieceMannequin_" .. bundle.Rarity,
		false,
		standCF,
		bundle.Name,
		bundle.DisplayLoadout,
		bundle.TeamPreview
	)

	pcall(function()
		rig.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end)

	local hum = rig:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end

	rig:SetAttribute("IsShowpieceMannequin", true)
	rig:SetAttribute("BundleId", bundle.Id)
	rig:SetAttribute("BundleRarity", bundle.Rarity)
	rig:SetAttribute("AnimState", "Idle")
	rig:SetAttribute("AnimStartTime", workspace:GetServerTimeNow())
	rig:SetAttribute("PreviewCelebration", "")
	rig:SetAttribute("MoveSpeed", 0)
	rig:SetAttribute("IsSprinting", false)
	rig:SetAttribute("ChargeAlpha", 0)
	rig:SetAttribute("ShowpieceBaseY", rootY)
	rig:SetAttribute("ShowpieceHoverAmp", 0.26)
	rig:SetAttribute("ShowpiecePhase", SLOT_PHASE[bundle.Rarity] or 0)

	-- Parent into Workspace first so CharacterBuilder.applyLoadout() dresses the
	-- entire rig cleanly, then scale up and pivot onto the hovering showcase CFrame.
	rig.Parent = parent
	CharacterBuilder.applyLoadout(rig, bundle.DisplayLoadout, bundle.TeamPreview)

	pcall(function()
		rig:ScaleTo(mannequinScale)
	end)
	rig:PivotTo(standCF)

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CFrame = standCF
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end

	for _, desc in rig:GetDescendants() do
		if desc:IsA("BasePart") then
			local isRoot = (desc == root)
			desc.Anchored = isRoot
			desc.Massless = not isRoot
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
			desc.CastShadow = false
		end
	end

	return rig
end

local function buildPodiumForBundle(
	parent: Instance,
	center: Vector3,
	bundle: CosmeticsConfig.ShowpieceBundle
)
	local isLegendary = (bundle.Rarity == "Legendary")
	local isEpic = (bundle.Rarity == "Epic")
	local angleDeg = SLOT_ANGLES_DEG[bundle.Rarity] or 196
	local theta = math.rad(angleDeg)
	local radius = 44.5
	local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
	-- Clears both FloorTrack (+0.062) and CenterDividerSouth (+0.114) cleanly
	local floorY = center.Y + 0.12

	local basePos = Vector3.new(
		center.X + radial.X * radius,
		floorY,
		center.Z + radial.Z * radius
	)
	local podiumCF = CFrame.lookAt(basePos, Vector3.new(center.X, floorY, center.Z))
	local accent = RARITY_ACCENTS[bundle.Rarity] or Color3.fromRGB(92, 242, 142)

	local model = Instance.new("Model")
	model.Name = "Showpiece_" .. bundle.Id
	model:SetAttribute("BundleId", bundle.Id)
	model:SetAttribute("BundleRarity", bundle.Rarity)
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end)
	model.Parent = parent

	-- 1. Strictly non-overlapping stepped pedestal layers (ZERO coplanar faces / Z-fighting)
	local lowerH = if isLegendary then 0.80 else 0.64
	local glowRingH = 0.16
	local upperH = if isLegendary then 0.72 elseif isEpic then 0.64 else 0.58
	local totalStageH = lowerH + glowRingH + upperH
	local stageTopY = floorY + totalStageH
	local baseDiam = if isLegendary then 8.2 else 7.4
	local glowDiam = baseDiam - 0.55
	local topDiam = if isLegendary then 6.5 else 6.0

	-- Layer 1: Solid lower plinth
	makePart({
		Name = "PedestalLower",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(lowerH, baseDiam, baseDiam),
		CFrame = CFrame.new(basePos.X, floorY + lowerH * 0.5, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = if isLegendary then Color3.fromRGB(64, 44, 34) elseif isEpic then Color3.fromRGB(58, 32, 86) else Color3.fromRGB(48, 42, 76),
		Material = Enum.Material.Slate,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	-- Layer 2: Mid glowing neon ring sitting strictly between PedestalLower and PedestalStage
	local glowCenterY = floorY + lowerH + glowRingH * 0.5
	makePart({
		Name = "PedestalGlowRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(glowRingH, glowDiam, glowDiam),
		CFrame = CFrame.new(basePos.X, glowCenterY, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = accent,
		Material = Enum.Material.Neon,
		Parent = model,
	})

	-- Layer 3: Upper stage cylinder sitting strictly on top of PedestalGlowRing
	local stageCenterY = floorY + lowerH + glowRingH + upperH * 0.5
	local stageTop = makePart({
		Name = "PedestalStage",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(upperH, topDiam, topDiam),
		CFrame = CFrame.new(basePos.X, stageCenterY, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = if isLegendary then Color3.fromRGB(46, 32, 26) elseif isEpic then Color3.fromRGB(42, 24, 68) else Color3.fromRGB(34, 30, 58),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})
	stageTop:SetAttribute("MannequinStandY", stageTopY)

	-- Side collar trim ring positioned strictly BELOW stageTopY (-0.08 clearance) so
	-- the top of PedestalStage is 100% pure SmoothPlastic with zero Z-fighting.
	if isLegendary or isEpic then
		local trimH = 0.12
		makePart({
			Name = "PedestalTopTrimRing",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(trimH, topDiam + 0.24, topDiam + 0.24),
			CFrame = CFrame.new(basePos.X, stageTopY - 0.14, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = accent,
			Material = Enum.Material.Neon,
			Parent = model,
		})

		local auraPart = makePart({
			Name = "PedestalAuraEmitter",
			Size = Vector3.new(topDiam * 0.72, 0.2, topDiam * 0.72),
			CFrame = CFrame.new(basePos.X, stageTopY + 0.15, basePos.Z),
			Color = accent,
			Transparency = 1,
			Parent = model,
		})
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "TierAuraSparkles"
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, accent),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 246, 200)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, if isLegendary then 0.22 else 0.16),
			NumberSequenceKeypoint.new(1, 0.02),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Lifetime = NumberRange.new(1.2, 2.2)
		pe.Rate = if isLegendary then 10 else 6
		pe.Speed = NumberRange.new(1.2, 2.6)
		pe.EmissionDirection = Enum.NormalId.Top
		pe.SpreadAngle = Vector2.new(18, 18)
		pe.LightEmission = 0.65
		pe.Parent = auraPart
	end

	-- 2. Bigger, hovering dressed 3D Showpiece Mannequin above the pedestal
	local mannequinScale = if isLegendary then 1.42 else 1.35
	local hoverClearance = if isLegendary then 1.35 else 1.25
	spawnMannequinOnStage(model, bundle, stageTopY, basePos, center, mannequinScale, hoverClearance)

	-- Soft accent spotlight illuminating the hovering mannequin & boots
	local spotHolder = makePart({
		Name = "ShowpieceSpotAnchor",
		Size = Vector3.new(0.4, 0.4, 0.4),
		CFrame = CFrame.new(basePos.X, stageTopY + 15.5, basePos.Z),
		Color = accent,
		Transparency = 1,
		Parent = model,
	})
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Bottom
	spot.Color = accent:Lerp(Color3.fromRGB(255, 255, 255), 0.60)
	spot.Brightness = if isLegendary then 1.35 else 1.05
	spot.Range = 24
	spot.Angle = 58
	spot.Shadows = false
	spot.Parent = spotHolder

	-- 3. Overhead Showpiece Tier Placard (positioned cleanly above the taller hovering mannequin)
	local placardHeightAboveStage = if isLegendary then 12.6 else 12.0
	local signPart = makePart({
		Name = "ShowpiecePlacard",
		Size = Vector3.new(if isLegendary then 7.6 else 7.0, 2.15, 0.24),
		CFrame = podiumCF * CFrame.new(0, totalStageH + placardHeightAboveStage, 0.35),
		Color = Color3.fromRGB(28, 22, 56),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Name = "ShowpiecePlacardGui"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(540, 170)
	gui.LightInfluence = 0.20
	gui.Brightness = 1.05
	gui.Parent = signPart

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = if isLegendary then Color3.fromRGB(58, 34, 24) elseif isEpic then Color3.fromRGB(52, 22, 76) else Color3.fromRGB(32, 22, 66)
	bg.BorderSizePixel = 0
	bg.Parent = gui
	Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 16)

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 6
	stroke.Parent = bg

	local tierLbl = Instance.new("TextLabel")
	tierLbl.Size = UDim2.new(0.92, 0, 0.26, 0)
	tierLbl.Position = UDim2.new(0.04, 0, 0.08, 0)
	tierLbl.BackgroundTransparency = 1
	tierLbl.Font = Enum.Font.GothamBlack
	tierLbl.Text = string.format("★ %s STYLE SHOWPIECE ★", string.upper(bundle.Rarity))
	tierLbl.TextColor3 = accent
	tierLbl.TextScaled = true
	tierLbl.Parent = bg

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(0.92, 0, 0.38, 0)
	nameLbl.Position = UDim2.new(0.04, 0, 0.34, 0)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBlack
	nameLbl.Text = bundle.Name
	nameLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	nameLbl.TextScaled = true
	nameLbl.Parent = bg

	local priceLbl = Instance.new("TextLabel")
	priceLbl.Size = UDim2.new(0.92, 0, 0.22, 0)
	priceLbl.Position = UDim2.new(0.04, 0, 0.74, 0)
	priceLbl.BackgroundTransparency = 1
	priceLbl.Font = Enum.Font.GothamBold
	priceLbl.Text = string.format("%d COINS  (SAVE %d!)  •  STEP ON PAD", bundle.FullPrice, math.max(0, bundle.OriginalTotal - bundle.FullPrice))
	priceLbl.TextColor3 = Color3.fromRGB(255, 212, 58)
	priceLbl.TextScaled = true
	priceLbl.Parent = bg

	-- 4. Walk-Up Floor Trigger Pad directly in front of the pedestal (clear of CenterDividerSouth)
	local padCF = podiumCF * CFrame.new(0, 0.06, -5.4)
	local triggerPad = makePart({
		Name = "ShowpieceTrigger",
		Size = Vector3.new(5.4, 0.12, 3.2),
		CFrame = padCF,
		Color = Color3.fromRGB(36, 30, 66),
		Material = Enum.Material.Slate,
		CanCollide = false,
		CanQuery = true,
		Parent = model,
	})
	triggerPad:SetAttribute("IsShowpieceTrigger", true)
	triggerPad:SetAttribute("BundleId", bundle.Id)

	makePart({
		Name = "TriggerPadTrim",
		Size = Vector3.new(5.55, 0.14, 0.18),
		CFrame = padCF * CFrame.new(0, 0.02, -1.52),
		Color = accent,
		Material = Enum.Material.Neon,
		Parent = model,
	})

	local padGui = Instance.new("SurfaceGui")
	padGui.Name = "ShowpiecePadGui"
	padGui.Face = Enum.NormalId.Top
	padGui.CanvasSize = Vector2.new(380, 180)
	padGui.LightInfluence = 0.25
	padGui.Brightness = 1.0
	padGui.Parent = triggerPad

	local padLbl = Instance.new("TextLabel")
	padLbl.Size = UDim2.fromScale(1, 1)
	padLbl.BackgroundTransparency = 1
	padLbl.Font = Enum.Font.GothamBlack
	padLbl.Text = "★ INSPECT / BUY ★"
	padLbl.TextColor3 = accent
	padLbl.TextSize = 32
	padLbl.Parent = padGui
end

function LobbyShowpieceBuilder.build(lobbyRoot: Folder, center: Vector3)
	local folder = Instance.new("Folder")
	folder.Name = "Showpieces"
	folder.Parent = lobbyRoot

	for _, bundle in CosmeticsConfig.ShowpieceBundles do
		buildPodiumForBundle(folder, center, bundle)
	end
end

return LobbyShowpieceBuilder
