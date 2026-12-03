--!strict
-- Builds the 3D Lobby Showpiece Pedestals and dressed 3D footballer mannequins
-- in the open rear showcase arc (+Z) of the circular dressing room (Tasks 15–17
-- + Lobby Polish Task 7):
--   Common    = 196 deg (rear-left, STREET BALLER)
--   Legendary = 180 deg (elevated rear-center centerpiece, BALLON D'OR GOAT)
--   Epic      = 164 deg (rear-right, NIGHT PHANTOM)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterBuilder = require(script.Parent.CharacterBuilder)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)

local LobbyShowpieceBuilder = {}

local SLOT_ANGLES_DEG: { [string]: number } = {
	Common = 196,
	Legendary = 180,
	Epic = 164,
}

local RARITY_ACCENTS: { [string]: Color3 } = {
	Common = Color3.fromRGB(92, 242, 142),
	Rare = Color3.fromRGB(64, 224, 255),
	Epic = Color3.fromRGB(255, 92, 178),
	Legendary = Color3.fromRGB(255, 212, 58),
}

local STANDING_ROOT_OFFSET_Y = 3.60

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

-- Task 7: Spawn and fully dress the 3D bundle mannequin on its pedestal stage.
-- Anchors ONLY HumanoidRootPart while keeping limbs and welded cosmetics unanchored
-- (Massless = true) so Roblox's Motor6D + WeldConstraint solver immediately assembles
-- the rig onto the pedestal and ProceduralAnimator drives live idle poses at 60 FPS.
-- Calls CharacterBuilder.applyLoadout() AFTER parenting into Workspace so hair, facial
-- hair, sleeves, socks, boots, accessories, jersey number, and VFX all render properly.
local function spawnMannequinOnStage(
	parent: Instance,
	bundle: CosmeticsConfig.ShowpieceBundle,
	stageTopY: number,
	standPos: Vector3,
	center: Vector3
): Model
	local rootY = stageTopY + STANDING_ROOT_OFFSET_Y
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

	-- Parent into Workspace first so CharacterBuilder.applyLoadout() runs cleanly
	-- and Motor6D/WeldConstraints resolve directly at the pedestal position.
	rig.Parent = parent
	CharacterBuilder.applyLoadout(rig, bundle.DisplayLoadout, bundle.TeamPreview)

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
	local floorY = center.Y + 0.064 -- Cleans above FloorTrack (+0.062)

	local basePos = Vector3.new(
		center.X + radial.X * radius,
		floorY,
		center.Z + radial.Z * radius
	)
	-- Look inward toward the center of the dressing room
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

	-- 1. Solid stepped circular pedestal (Legendary center sits slightly higher as the centerpiece)
	local lowerH = if isLegendary then 0.90 else 0.70
	local upperH = if isLegendary then 0.80 elseif isEpic then 0.70 else 0.65
	local totalStageH = lowerH + upperH
	local stageTopY = floorY + totalStageH
	local baseDiam = if isLegendary then 7.8 else 7.2
	local topDiam = if isLegendary then 6.2 else 5.8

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

	makePart({
		Name = "PedestalGlowRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.18, baseDiam - 0.65, baseDiam - 0.65),
		CFrame = CFrame.new(basePos.X, floorY + lowerH + 0.09, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = accent,
		Material = Enum.Material.Neon,
		Parent = model,
	})

	local stageTop = makePart({
		Name = "PedestalStage",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(upperH, topDiam, topDiam),
		CFrame = CFrame.new(basePos.X, floorY + lowerH + upperH * 0.5, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = if isLegendary then Color3.fromRGB(46, 32, 26) elseif isEpic then Color3.fromRGB(42, 24, 68) else Color3.fromRGB(34, 30, 58),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})
	stageTop:SetAttribute("MannequinStandY", stageTopY)

	-- Extra top halo rim + rising sparkle aura on Epic & Legendary pedestals
	if isLegendary or isEpic then
		makePart({
			Name = "PedestalTopTrimRing",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.10, topDiam + 0.22, topDiam + 0.22),
			CFrame = CFrame.new(basePos.X, stageTopY - 0.05, basePos.Z) * CFrame.Angles(0, 0, math.rad(90)),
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

	-- 2. Dressed 3D Showpiece Mannequin standing upright on the stage
	spawnMannequinOnStage(model, bundle, stageTopY, basePos, center)

	-- Soft accent spotlight illuminating the mannequin & pedestal
	local spotHolder = makePart({
		Name = "ShowpieceSpotAnchor",
		Size = Vector3.new(0.4, 0.4, 0.4),
		CFrame = CFrame.new(basePos.X, floorY + 13.0, basePos.Z),
		Color = accent,
		Transparency = 1,
		Parent = model,
	})
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Bottom
	spot.Color = accent:Lerp(Color3.fromRGB(255, 255, 255), 0.55)
	spot.Brightness = if isLegendary then 2.1 else 1.6
	spot.Range = 20
	spot.Angle = 55
	spot.Shadows = false
	spot.Parent = spotHolder

	-- 3. Overhead Showpiece Tier Placard (floating cleanly above the mannequin's head)
	local signPart = makePart({
		Name = "ShowpiecePlacard",
		Size = Vector3.new(if isLegendary then 7.4 else 6.8, 2.15, 0.24),
		CFrame = podiumCF * CFrame.new(0, totalStageH + 8.6, 0.35),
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

	-- 4. Walk-Up Floor Trigger Pad directly in front of the pedestal
	local padCF = podiumCF * CFrame.new(0, 0.06, -5.2)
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
		CFrame = padCF * CFrame.new(0, 0.01, -1.52),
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
