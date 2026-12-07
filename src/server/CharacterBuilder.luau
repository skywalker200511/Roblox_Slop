--!strict
-- Builds a coherent, lean ~6.8-stud athletic footballer rig with full articulated
-- joints (Waist, Neck, Shoulders, Elbows, Wrists/Hands, Hips, Knees, Ankles/Feet),
-- dual-cap seamless joint transitions, multi-part sculpted football cleats with
-- flat soleplates & studs, paired BallSocketConstraint ragdoll sockets, and live
-- zero-respawn 3D cosmetic rendering via CharacterBuilder.applyLoadout():
-- - 8 Skin tones & 6 Facial Hair styles
-- - 17 Sculpted Hairstyles (including Legendary Ember/Frost/Solar VFX) & 10 Hair Colors
-- - Live 1–99 Jersey Numbers, 5 Sleeve/Collar fits, 3 Sock fits
-- - 12 Boot Colors × 13 Boot Patterns (including Legendary sprint trails)
-- - 17 Head, Arm, Neck & Leg Accessories (including Legendary glints/auras)

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)

local CharacterBuilder = {}

export type KitColors = {
	Jersey: Color3,
	JerseyAccent: Color3,
	Shorts: Color3,
	Socks: Color3,
	Skin: Color3,
	Hair: Color3,
	Boots: Color3,
	Gloves: Color3?,
	NumberText: string,
}

export type Appearance = {
	HairStyle: string,
	HairColor: Color3,
}

local GK_HAIR_STYLES = {
	"hair_buzzcut",
	"hair_fade",
	"hair_bald",
	"hair_curlytop",
	"hair_spiky",
	"hair_slickback",
	"hair_mohawk",
	"hair_braids",
}

local GK_HAIR_COLORS = {
	Color3.fromRGB(24, 22, 22),
	Color3.fromRGB(46, 34, 26),
	Color3.fromRGB(78, 52, 34),
	Color3.fromRGB(112, 78, 48),
	Color3.fromRGB(172, 136, 78),
	Color3.fromRGB(122, 54, 34),
}

local hairRng = Random.new()

function CharacterBuilder.pickRandomAppearance(): Appearance
	return {
		HairStyle = GK_HAIR_STYLES[hairRng:NextInteger(1, #GK_HAIR_STYLES)],
		HairColor = GK_HAIR_COLORS[hairRng:NextInteger(1, #GK_HAIR_COLORS)],
	}
end

local PLAYER_KIT: KitColors = {
	Jersey = Color3.fromRGB(98, 158, 224),
	JerseyAccent = Color3.fromRGB(246, 248, 255),
	Shorts = Color3.fromRGB(24, 34, 54),
	Socks = Color3.fromRGB(246, 248, 255),
	Skin = Color3.fromRGB(218, 174, 138),
	Hair = Color3.fromRGB(34, 28, 24),
	Boots = Color3.fromRGB(232, 236, 242),
	Gloves = nil,
	NumberText = "10",
}

local GK_KIT: KitColors = {
	Jersey = Color3.fromRGB(192, 214, 72),
	JerseyAccent = Color3.fromRGB(24, 30, 40),
	Shorts = Color3.fromRGB(24, 30, 40),
	Socks = Color3.fromRGB(192, 214, 72),
	Skin = Color3.fromRGB(194, 148, 112),
	Hair = Color3.fromRGB(26, 22, 20),
	Boots = Color3.fromRGB(98, 158, 224),
	Gloves = Color3.fromRGB(248, 250, 252),
	NumberText = "1",
}

local function ensureCollisionGroups()
	pcall(function()
		PhysicsService:RegisterCollisionGroup("Ball")
	end)
	pcall(function()
		PhysicsService:RegisterCollisionGroup("Character")
	end)
	pcall(function()
		PhysicsService:CollisionGroupSetCollidable("Ball", "Character", false)
	end)
end

local function makeBodyPart(
	name: string,
	size: Vector3,
	color: Color3,
	parent: Instance,
	canCollide: boolean?,
	meshType: Enum.MeshType?,
	meshScale: Vector3?,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Reflectance = 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = if canCollide ~= nil then canCollide else false
	p.Massless = (name ~= "HumanoidRootPart")
	p.CollisionGroup = "Character"
	p.CustomPhysicalProperties = PhysicalProperties.new(0.85, 0.42, 0.10, 1.0, 1.0)
	if meshType then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = meshType
		if meshScale then
			mesh.Scale = meshScale
		end
		mesh.Parent = p
	end
	p.Parent = parent
	return p
end

local function weldVisual(
	part0: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	shape: Enum.PartType?,
	meshType: Enum.MeshType?,
	material: Enum.Material?,
	isDynamic: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Reflectance = 0
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CollisionGroup = "Character"
	if isDynamic then
		p:SetAttribute("CosmeticDynamic", true)
	end
	if shape then
		p.Shape = shape
	elseif meshType then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = meshType
		mesh.Parent = p
	end
	p.CFrame = part0.CFrame * offset
	p.Parent = part0

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = part0
	weld.Part1 = p
	weld.Parent = p
	return p
end

local function createMotor(name: string, part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame): Motor6D
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = c0
	m.C1 = c1
	m.Parent = part0
	return m
end

local function createNoCollision(part0: BasePart, part1: BasePart)
	local nc = Instance.new("NoCollisionConstraint")
	nc.Part0 = part0
	nc.Part1 = part1
	nc.Parent = part0
end

local function createRagdollJoint(
	name: string,
	part0: BasePart,
	part1: BasePart,
	c0: CFrame,
	c1: CFrame,
	upperAngleDeg: number,
	twistAngleDeg: number
): BallSocketConstraint
	local att0 = Instance.new("Attachment")
	att0.Name = name .. "Att0"
	att0.CFrame = c0
	att0.Parent = part0

	local att1 = Instance.new("Attachment")
	att1.Name = name .. "Att1"
	att1.CFrame = c1
	att1.Parent = part1

	local socket = Instance.new("BallSocketConstraint")
	socket.Name = "Ragdoll_" .. name
	socket.Attachment0 = att0
	socket.Attachment1 = att1
	socket.LimitsEnabled = true
	socket.UpperAngle = upperAngleDeg
	socket.TwistLimitsEnabled = true
	socket.TwistLowerAngle = -twistAngleDeg
	socket.TwistUpperAngle = twistAngleDeg
	socket.Restitution = 0.06
	socket.Enabled = false
	socket.Parent = part0

	createNoCollision(part0, part1)
	return socket
end

local function makeDynamicAttachment(parent: BasePart, name: string, pos: Vector3): Attachment
	local att = Instance.new("Attachment")
	att.Name = name
	att.Position = pos
	att:SetAttribute("CosmeticDynamic", true)
	att.Parent = parent
	return att
end

local function addLegendaryHairVFX(head: BasePart, vfxKind: string)
	local att = makeDynamicAttachment(head, "LegendaryHairVFX", Vector3.new(0, 0.58, 0.04))
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "HairVFXEmitter"
	pe:SetAttribute("CosmeticDynamic", true)
	pe.LightInfluence = 0.25
	pe.LockedToPart = false

	if vfxKind == "HairEmber" then
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 186, 68)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(232, 92, 42)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(160, 48, 30)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.14),
			NumberSequenceKeypoint.new(1, 0.02),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Lifetime = NumberRange.new(0.45, 0.85)
		pe.Rate = 10
		pe.Speed = NumberRange.new(1.0, 2.2)
		pe.SpreadAngle = Vector2.new(28, 28)
		pe.Acceleration = Vector3.new(0, 2.8, 0)
		pe.LightEmission = 0.45
	elseif vfxKind == "HairFrost" then
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(204, 238, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(122, 194, 242)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.24),
			NumberSequenceKeypoint.new(1, 0.08),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Lifetime = NumberRange.new(0.55, 1.0)
		pe.Rate = 8
		pe.Speed = NumberRange.new(0.5, 1.3)
		pe.SpreadAngle = Vector2.new(55, 55)
		pe.Acceleration = Vector3.new(0, -0.6, 0)
		pe.LightEmission = 0.25
	else -- HairSolar
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 232, 140)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(232, 178, 52)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.16),
			NumberSequenceKeypoint.new(1, 0.03),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Lifetime = NumberRange.new(0.5, 0.95)
		pe.Rate = 9
		pe.Speed = NumberRange.new(0.8, 1.8)
		pe.SpreadAngle = Vector2.new(40, 40)
		pe.Acceleration = Vector3.new(0, 1.6, 0)
		pe.LightEmission = 0.40
	end

	pe.Parent = att
end

-- Sculpted procedural hairstyles anchored cleanly to the (1.10 x 1.20 x 1.12)
-- ellipsoid head, keeping the face & eyes (-Z, Y=0.06) completely unobstructed.
local function buildHairStyle(head: BasePart, styleId: string, hairColor: Color3, skinColor: Color3, isDynamic: boolean)
	local browColor = hairColor:Lerp(Color3.fromRGB(28, 24, 22), 0.35)
	weldVisual(head, "LeftBrow", Vector3.new(0.20, 0.055, 0.08), CFrame.new(-0.23, 0.205, -0.495) * CFrame.Angles(0, math.rad(14), math.rad(-5)), browColor, nil, nil, nil, isDynamic)
	weldVisual(head, "RightBrow", Vector3.new(0.20, 0.055, 0.08), CFrame.new(0.23, 0.205, -0.495) * CFrame.Angles(0, math.rad(-14), math.rad(5)), browColor, nil, nil, nil, isDynamic)

	if styleId == "hair_bald" or styleId == "Bald" then
		return
	end

	local fadeColor = hairColor:Lerp(skinColor, 0.42)
	local goldColor = Color3.fromRGB(218, 178, 62)

	if styleId == "hair_buzzcut" or styleId == "BuzzCut" then
		weldVisual(head, "HairBuzzCrown", Vector3.new(1.12, 0.80, 1.06), CFrame.new(0, 0.23, 0.07), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairBuzzBack", Vector3.new(0.98, 0.72, 0.70), CFrame.new(0, -0.02, 0.25), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
	elseif styleId == "hair_fade" or styleId == "Fade" or styleId == "hair_frosted_fade" then
		local isFrosted = (styleId == "hair_frosted_fade")
		local tipColor = if isFrosted then Color3.fromRGB(224, 206, 152) else hairColor
		weldVisual(head, "HairFadeLower", Vector3.new(1.10, 0.66, 1.04), CFrame.new(0, 0.27, 0.08), fadeColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairFadeTop", Vector3.new(0.92, 0.42, 0.96), CFrame.new(0, 0.50, -0.02) * CFrame.Angles(math.rad(6), 0, 0), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairFadeFront", Vector3.new(0.76, 0.24, 0.42), CFrame.new(0, 0.56, -0.33) * CFrame.Angles(math.rad(16), 0, 0), tipColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairFadeBack", Vector3.new(0.86, 0.44, 0.54), CFrame.new(0, 0.34, 0.30), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		if isFrosted then
			local tips = {
				Vector3.new(-0.22, 0.64, -0.14),
				Vector3.new(0.0, 0.68, -0.08),
				Vector3.new(0.22, 0.64, -0.14),
				Vector3.new(-0.14, 0.64, 0.14),
				Vector3.new(0.14, 0.64, 0.14),
			}
			for idx, pos in tips do
				weldVisual(head, "HairFrostTip_" .. tostring(idx), Vector3.new(0.26, 0.22, 0.26), CFrame.new(pos), tipColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
			end
		end
	elseif styleId == "hair_mohawk" or styleId == "Mohawk" or styleId == "hair_ember_mohawk" then
		local isEmber = (styleId == "hair_ember_mohawk")
		local tipCol = if isEmber then Color3.fromRGB(236, 112, 52) else hairColor
		weldVisual(head, "HairMohawkBase", Vector3.new(0.32, 0.72, 1.08), CFrame.new(0, 0.28, 0.06), fadeColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		local segments = {
			{ Size = Vector3.new(0.24, 0.44, 0.32), Pos = Vector3.new(0, 0.64, -0.30), Pitch = -22 },
			{ Size = Vector3.new(0.26, 0.52, 0.34), Pos = Vector3.new(0, 0.72, -0.08), Pitch = -8 },
			{ Size = Vector3.new(0.26, 0.50, 0.34), Pos = Vector3.new(0, 0.69, 0.14), Pitch = 14 },
			{ Size = Vector3.new(0.24, 0.42, 0.30), Pos = Vector3.new(0, 0.54, 0.36), Pitch = 38 },
			{ Size = Vector3.new(0.21, 0.36, 0.26), Pos = Vector3.new(0, 0.30, 0.50), Pitch = 64 },
			{ Size = Vector3.new(0.18, 0.28, 0.22), Pos = Vector3.new(0, 0.04, 0.54), Pitch = 82 },
		}
		for idx, seg in segments do
			weldVisual(
				head,
				"HairMohawkFin_" .. tostring(idx),
				seg.Size,
				CFrame.new(seg.Pos) * CFrame.Angles(math.rad(seg.Pitch), 0, 0),
				if isEmber and idx <= 4 then hairColor:Lerp(tipCol, 0.55) else hairColor,
				nil,
				Enum.MeshType.Head,
				Enum.Material.Fabric,
				isDynamic
			)
		end
		if isEmber then
			addLegendaryHairVFX(head, "HairEmber")
		end
	elseif styleId == "hair_braids" or styleId == "Braids" or styleId == "hair_gold_braids" then
		local isGoldCuff = (styleId == "hair_gold_braids")
		weldVisual(head, "HairBraidBase", Vector3.new(1.12, 0.74, 1.06), CFrame.new(0, 0.24, 0.06), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)

		local topLanes = { -0.34, -0.17, 0.0, 0.17, 0.34 }
		for idx, xOff in topLanes do
			local dropY = 0.06 * (1 - math.abs(xOff) / 0.42)
			weldVisual(
				head,
				"HairCornrow_" .. tostring(idx),
				Vector3.new(0.15, 0.92, 0.15),
				CFrame.new(xOff, 0.53 + dropY, 0.04) * CFrame.Angles(math.rad(86), 0, math.rad(-xOff * 28)),
				hairColor,
				nil,
				Enum.MeshType.Head,
				Enum.Material.Fabric,
				isDynamic
			)
			local tailZ = 0.56 - math.abs(xOff) * 0.24
			local tailY = -0.02 - (idx % 2) * 0.05
			weldVisual(
				head,
				"HairBraidTail_" .. tostring(idx),
				Vector3.new(0.14, 0.78, 0.14),
				CFrame.new(xOff * 1.08, tailY, tailZ) * CFrame.Angles(math.rad(14), 0, math.rad(xOff * 24)),
				hairColor,
				nil,
				Enum.MeshType.Head,
				Enum.Material.Fabric,
				isDynamic
			)
			weldVisual(
				head,
				"HairBraidBand_" .. tostring(idx),
				Vector3.new(0.16, if isGoldCuff then 0.10 else 0.06, 0.16),
				CFrame.new(xOff * 1.16, tailY - 0.30, tailZ + 0.08) * CFrame.Angles(math.rad(14), 0, math.rad(xOff * 24)),
				goldColor,
				nil,
				Enum.MeshType.Head,
				if isGoldCuff then Enum.Material.Metal else Enum.Material.SmoothPlastic,
				isDynamic
			)
			if isGoldCuff then
				weldVisual(
					head,
					"HairBraidMidCuff_" .. tostring(idx),
					Vector3.new(0.17, 0.09, 0.17),
					CFrame.new(xOff * 1.11, tailY + 0.04, tailZ + 0.02) * CFrame.Angles(math.rad(14), 0, math.rad(xOff * 24)),
					goldColor,
					nil,
					Enum.MeshType.Head,
					Enum.Material.Metal,
					isDynamic
				)
			end
		end

		for _, side in { -1, 1 } do
			weldVisual(
				head,
				if side < 0 then "HairSideBraidL" else "HairSideBraidR",
				Vector3.new(0.14, 0.64, 0.14),
				CFrame.new(side * 0.50, 0.04, 0.28) * CFrame.Angles(math.rad(16), 0, math.rad(side * 12)),
				hairColor,
				nil,
				Enum.MeshType.Head,
				Enum.Material.Fabric,
				isDynamic
			)
		end
	elseif styleId == "hair_dreadlocks" or styleId == "hair_frost_locs" then
		local isFrost = (styleId == "hair_frost_locs")
		local locTipColor = if isFrost then Color3.fromRGB(164, 218, 246) else hairColor:Lerp(Color3.fromRGB(168, 128, 84), 0.25)
		weldVisual(head, "HairLocsBase", Vector3.new(1.16, 0.78, 1.12), CFrame.new(0, 0.28, 0.06), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)

		local locRing = {
			{ x = -0.48, z = -0.10, ry = 18, rz = 16, len = 0.72 },
			{ x = 0.48, z = -0.10, ry = -18, rz = -16, len = 0.72 },
			{ x = -0.52, z = 0.18, ry = 14, rz = 14, len = 0.84 },
			{ x = 0.52, z = 0.18, ry = -14, rz = -14, len = 0.84 },
			{ x = -0.36, z = 0.46, ry = 16, rz = 8, len = 0.90 },
			{ x = 0.36, z = 0.46, ry = -16, rz = -8, len = 0.90 },
			{ x = -0.14, z = 0.56, ry = 18, rz = 3, len = 0.94 },
			{ x = 0.14, z = 0.56, ry = -18, rz = -3, len = 0.94 },
			{ x = 0.00, z = 0.58, ry = 18, rz = 0, len = 0.96 },
		}
		for idx, loc in locRing do
			local cf = CFrame.new(loc.x, 0.08, loc.z) * CFrame.Angles(math.rad(16), 0, math.rad(loc.rz))
			weldVisual(head, "HairLoc_" .. tostring(idx), Vector3.new(0.20, loc.len, 0.20), cf, hairColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, isDynamic)
			if isFrost then
				weldVisual(head, "HairLocTip_" .. tostring(idx), Vector3.new(0.21, 0.22, 0.21), cf * CFrame.new(0, -loc.len * 0.36, 0), locTipColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, isDynamic)
			end
		end
		for i = -2, 2 do
			weldVisual(
				head,
				"HairLocCrown_" .. tostring(i + 3),
				Vector3.new(0.22, 0.64, 0.22),
				CFrame.new(i * 0.19, 0.58, 0.02) * CFrame.Angles(math.rad(72), 0, math.rad(-i * 12)),
				if isFrost and (i == 0 or math.abs(i) == 2) then locTipColor else hairColor,
				nil,
				Enum.MeshType.Head,
				Enum.Material.Fabric,
				isDynamic
			)
		end
		if isFrost then
			addLegendaryHairVFX(head, "HairFrost")
		end
	elseif styleId == "hair_slickback" or styleId == "hair_solar_flow" then
		local isSolar = (styleId == "hair_solar_flow")
		local flowColor = if isSolar then hairColor:Lerp(Color3.fromRGB(232, 186, 68), 0.35) else hairColor
		weldVisual(head, "HairFlowBase", Vector3.new(1.13, 0.74, 1.08), CFrame.new(0, 0.26, 0.08), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairFlowSweepTop", Vector3.new(1.00, 0.38, 1.06), CFrame.new(0, 0.52, 0.08) * CFrame.Angles(math.rad(-14), 0, 0), flowColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairFlowBack", Vector3.new(1.04, 0.66, 0.72), CFrame.new(0, 0.18, 0.34) * CFrame.Angles(math.rad(14), 0, 0), flowColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		for _, side in { -1, 1 } do
			weldVisual(head, if side < 0 then "HairFlowSideL" else "HairFlowSideR", Vector3.new(0.26, 0.42, 0.74), CFrame.new(side * 0.48, 0.34, 0.14) * CFrame.Angles(math.rad(-12), math.rad(side * -10), 0), flowColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		end
		if isSolar then
			weldVisual(head, "HairSolarCrownAccent", Vector3.new(0.96, 0.10, 0.98), CFrame.new(0, 0.56, 0.04), goldColor, nil, Enum.MeshType.Sphere, Enum.Material.Metal, isDynamic)
			addLegendaryHairVFX(head, "HairSolar")
		end
	elseif styleId == "hair_mullet" then
		weldVisual(head, "HairMulletFade", Vector3.new(1.08, 0.62, 1.00), CFrame.new(0, 0.28, 0.06), fadeColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairMulletTop", Vector3.new(0.92, 0.42, 0.96), CFrame.new(0, 0.52, -0.02), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairMulletBackUpper", Vector3.new(0.96, 0.64, 0.54), CFrame.new(0, 0.22, 0.40), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairMulletBackTail", Vector3.new(0.86, 0.62, 0.42), CFrame.new(0, -0.14, 0.48) * CFrame.Angles(math.rad(14), 0, 0), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
	elseif styleId == "hair_manbun" then
		weldVisual(head, "HairBunFade", Vector3.new(1.08, 0.62, 1.02), CFrame.new(0, 0.26, 0.08), fadeColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairBunCrown", Vector3.new(1.04, 0.46, 1.02), CFrame.new(0, 0.46, 0.06) * CFrame.Angles(math.rad(-8), 0, 0), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairBunTie", Vector3.new(0.32, 0.14, 0.32), CFrame.new(0, 0.68, 0.28) * CFrame.Angles(math.rad(24), 0, 0), Color3.fromRGB(36, 40, 48), nil, Enum.MeshType.Head, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairBunKnot", Vector3.new(0.46, 0.42, 0.46), CFrame.new(0, 0.80, 0.34), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
	elseif styleId == "hair_curlytop" or styleId == "CurlyTop" then
		weldVisual(head, "HairCurlyFade", Vector3.new(1.09, 0.64, 1.04), CFrame.new(0, 0.26, 0.08), fadeColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		local curls = {
			{ Size = Vector3.new(0.46, 0.40, 0.44), Pos = Vector3.new(0.00, 0.66, -0.04) },
			{ Size = Vector3.new(0.42, 0.36, 0.42), Pos = Vector3.new(-0.26, 0.60, -0.18) },
			{ Size = Vector3.new(0.42, 0.36, 0.42), Pos = Vector3.new(0.26, 0.60, -0.18) },
			{ Size = Vector3.new(0.40, 0.34, 0.38), Pos = Vector3.new(0.00, 0.60, -0.34) },
			{ Size = Vector3.new(0.38, 0.34, 0.38), Pos = Vector3.new(-0.34, 0.50, 0.08) },
			{ Size = Vector3.new(0.38, 0.34, 0.38), Pos = Vector3.new(0.34, 0.50, 0.08) },
			{ Size = Vector3.new(0.44, 0.38, 0.42), Pos = Vector3.new(0.00, 0.58, 0.24) },
			{ Size = Vector3.new(0.36, 0.34, 0.36), Pos = Vector3.new(-0.24, 0.46, 0.32) },
			{ Size = Vector3.new(0.36, 0.34, 0.36), Pos = Vector3.new(0.24, 0.46, 0.32) },
			{ Size = Vector3.new(0.32, 0.28, 0.32), Pos = Vector3.new(-0.18, 0.50, -0.38) },
			{ Size = Vector3.new(0.32, 0.28, 0.32), Pos = Vector3.new(0.18, 0.50, -0.38) },
		}
		for idx, c in curls do
			weldVisual(head, "HairCurl_" .. tostring(idx), c.Size, CFrame.new(c.Pos), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		end
	elseif styleId == "hair_spiky" or styleId == "Spiky" then
		weldVisual(head, "HairSpikyBase", Vector3.new(1.12, 0.74, 1.06), CFrame.new(0, 0.24, 0.07), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		weldVisual(head, "HairSpikyBack", Vector3.new(0.98, 0.66, 0.68), CFrame.new(0, 0.02, 0.26), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		local spikes = {
			{ Size = Vector3.new(0.24, 0.46, 0.24), Pos = Vector3.new(0.00, 0.68, -0.26), Rot = Vector3.new(-28, 0, 0) },
			{ Size = Vector3.new(0.22, 0.42, 0.22), Pos = Vector3.new(-0.26, 0.62, -0.20), Rot = Vector3.new(-24, 0, 22) },
			{ Size = Vector3.new(0.22, 0.42, 0.22), Pos = Vector3.new(0.26, 0.62, -0.20), Rot = Vector3.new(-24, 0, -22) },
			{ Size = Vector3.new(0.26, 0.48, 0.26), Pos = Vector3.new(0.00, 0.72, 0.02), Rot = Vector3.new(-6, 0, 0) },
			{ Size = Vector3.new(0.22, 0.40, 0.22), Pos = Vector3.new(-0.30, 0.58, 0.08), Rot = Vector3.new(6, 0, 28) },
			{ Size = Vector3.new(0.22, 0.40, 0.22), Pos = Vector3.new(0.30, 0.58, 0.08), Rot = Vector3.new(6, 0, -28) },
			{ Size = Vector3.new(0.24, 0.42, 0.24), Pos = Vector3.new(0.00, 0.62, 0.28), Rot = Vector3.new(26, 0, 0) },
		}
		for idx, sp in spikes do
			weldVisual(
				head,
				"HairSpike_" .. tostring(idx),
				sp.Size,
				CFrame.new(sp.Pos) * CFrame.Angles(math.rad(sp.Rot.X), math.rad(sp.Rot.Y), math.rad(sp.Rot.Z)),
				hairColor,
				nil,
				Enum.MeshType.Head,
				Enum.Material.Fabric,
				isDynamic
			)
		end
	elseif styleId == "hair_afro" or styleId == "Afro" then
		weldVisual(head, "HairAfroMain", Vector3.new(1.42, 1.04, 1.34), CFrame.new(0, 0.40, 0.12), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		local puffs = {
			{ Size = Vector3.new(0.66, 0.58, 0.64), Pos = Vector3.new(-0.46, 0.46, 0.06) },
			{ Size = Vector3.new(0.66, 0.58, 0.64), Pos = Vector3.new(0.46, 0.46, 0.06) },
			{ Size = Vector3.new(0.72, 0.54, 0.66), Pos = Vector3.new(0.00, 0.72, 0.06) },
			{ Size = Vector3.new(0.68, 0.62, 0.62), Pos = Vector3.new(0.00, 0.24, 0.44) },
			{ Size = Vector3.new(0.58, 0.52, 0.54), Pos = Vector3.new(-0.34, 0.28, 0.36) },
			{ Size = Vector3.new(0.58, 0.52, 0.54), Pos = Vector3.new(0.34, 0.28, 0.36) },
		}
		for idx, pf in puffs do
			weldVisual(head, "HairAfroPuff_" .. tostring(idx), pf.Size, CFrame.new(pf.Pos), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
		end
	else
		weldVisual(head, "HairDefaultCrop", Vector3.new(1.12, 0.78, 1.06), CFrame.new(0, 0.25, 0.07), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, isDynamic)
	end
end

local function buildFacialHair(head: BasePart, facialId: string, hairColor: Color3, skinColor: Color3)
	if facialId == "facial_clean" then
		return
	end
	local beardColor = hairColor:Lerp(Color3.fromRGB(24, 20, 18), 0.18)
	local stubbleColor = hairColor:Lerp(skinColor, 0.52)

	if facialId == "facial_stubble" then
		weldVisual(head, "FacialStubbleJaw", Vector3.new(0.96, 0.44, 0.88), CFrame.new(0, -0.34, -0.14), stubbleColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, true)
	elseif facialId == "facial_mustache" then
		weldVisual(head, "FacialMustacheL", Vector3.new(0.24, 0.09, 0.12), CFrame.new(-0.10, -0.16, -0.52) * CFrame.Angles(0, math.rad(14), math.rad(-10)), beardColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, true)
		weldVisual(head, "FacialMustacheR", Vector3.new(0.24, 0.09, 0.12), CFrame.new(0.10, -0.16, -0.52) * CFrame.Angles(0, math.rad(-14), math.rad(10)), beardColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, true)
	elseif facialId == "facial_goatee" then
		weldVisual(head, "FacialGoateeStache", Vector3.new(0.36, 0.09, 0.12), CFrame.new(0, -0.16, -0.52), beardColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, true)
		weldVisual(head, "FacialGoateeChin", Vector3.new(0.36, 0.30, 0.28), CFrame.new(0, -0.39, -0.40), beardColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, true)
	elseif facialId == "facial_short_beard" then
		weldVisual(head, "FacialShortStache", Vector3.new(0.42, 0.09, 0.12), CFrame.new(0, -0.16, -0.52), beardColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, true)
		weldVisual(head, "FacialShortJaw", Vector3.new(0.98, 0.48, 0.88), CFrame.new(0, -0.34, -0.14), beardColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, true)
		weldVisual(head, "FacialShortChin", Vector3.new(0.48, 0.28, 0.32), CFrame.new(0, -0.42, -0.36), beardColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, true)
	elseif facialId == "facial_full_beard" then
		weldVisual(head, "FacialFullStache", Vector3.new(0.46, 0.11, 0.14), CFrame.new(0, -0.16, -0.52), beardColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, true)
		weldVisual(head, "FacialFullJaw", Vector3.new(1.06, 0.58, 0.94), CFrame.new(0, -0.35, -0.15), beardColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, true)
		weldVisual(head, "FacialFullChin", Vector3.new(0.58, 0.40, 0.42), CFrame.new(0, -0.46, -0.34), beardColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric, true)
	end
end

local function buildBootVFX(boot: BasePart, vfxKind: string)
	local a0 = makeDynamicAttachment(boot, "BootTrailA0", Vector3.new(0, -0.06, 0.38))
	local a1 = makeDynamicAttachment(boot, "BootTrailA1", Vector3.new(0, 0.14, 0.38))

	local trail = Instance.new("Trail")
	trail.Name = "LegendaryBootTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.FaceCamera = true
	trail.Lifetime = 0.26
	trail.MinLength = 0.12
	trail.Enabled = false
	trail:SetAttribute("CosmeticDynamic", true)
	trail:SetAttribute("LegendaryBootVFX", true)

	local pe = Instance.new("ParticleEmitter")
	pe.Name = "LegendaryBootParticles"
	pe.Enabled = false
	pe.LightInfluence = 0.25
	pe:SetAttribute("CosmeticDynamic", true)
	pe:SetAttribute("LegendaryBootVFX", true)

	if vfxKind == "BootBlaze" then
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 174, 58)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(218, 72, 36)),
		})
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
		trail.LightEmission = 0.45
		pe.Color = trail.Color
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0.03) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.22, 0.44)
		pe.Rate = 18
		pe.Speed = NumberRange.new(1.5, 4.0)
		pe.SpreadAngle = Vector2.new(35, 35)
		pe.Acceleration = Vector3.new(0, 3.5, 0)
		pe.LightEmission = 0.45
	elseif vfxKind == "BootVolt" then
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(118, 224, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(238, 224, 72)),
		})
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.30), NumberSequenceKeypoint.new(1, 1) })
		trail.LightEmission = 0.55
		pe.Color = trail.Color
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.14), NumberSequenceKeypoint.new(1, 0.02) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.18, 0.34)
		pe.Rate = 20
		pe.Speed = NumberRange.new(2.5, 5.5)
		pe.SpreadAngle = Vector2.new(55, 55)
		pe.LightEmission = 0.55
	elseif vfxKind == "BootFrost" then
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(196, 236, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(118, 188, 236)),
		})
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.42), NumberSequenceKeypoint.new(1, 1) })
		trail.LightEmission = 0.25
		pe.Color = trail.Color
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.26), NumberSequenceKeypoint.new(1, 0.08) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.28, 0.55)
		pe.Rate = 16
		pe.Speed = NumberRange.new(1.0, 2.8)
		pe.SpreadAngle = Vector2.new(45, 45)
		pe.Acceleration = Vector3.new(0, 1.2, 0)
		pe.LightEmission = 0.25
	else -- BootGold
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(246, 210, 96)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(214, 164, 42)),
		})
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.36), NumberSequenceKeypoint.new(1, 1) })
		trail.LightEmission = 0.38
		pe.Color = trail.Color
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.16), NumberSequenceKeypoint.new(1, 0.03) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.26, 0.52)
		pe.Rate = 16
		pe.Speed = NumberRange.new(1.2, 3.2)
		pe.SpreadAngle = Vector2.new(40, 40)
		pe.Acceleration = Vector3.new(0, 1.8, 0)
		pe.LightEmission = 0.38
	end

	trail.Parent = boot
	pe.Parent = a0
end

-- Sculpted multi-part football cleat mounted cleanly on the articulated LeftFoot / RightFoot:
-- - Low-profile knitted ankle collar wrapping the ankle socket (Y = +0.12, Z = +0.14)
-- - Contoured heel cup, arched midfoot upper, sloped instep with laces, and tapered toe box
-- - Flat rigid soleplate (bottom at Y = -0.14) + 6 visible athletic cleat studs (bottom at Y = -0.19)
-- - Total ankle-pivot-to-stud-bottom drop is an exact 0.31 studs for clean ground planting.
local function buildBootOnFoot(
	footPart: BasePart,
	sideSign: number,
	bootColor: Color3,
	secondaryColor: Color3,
	patternId: string
)
	local goldColor = Color3.fromRGB(224, 184, 66)
	local darkSole = Color3.fromRGB(28, 32, 40)
	local carbonDark = Color3.fromRGB(46, 52, 62)
	local bootName = if sideSign < 0 then "LeftBoot" else "RightBoot"

	local actualUpper = bootColor
	local actualAccent = secondaryColor
	local toeUpperColor = bootColor
	local heelCupColor = bootColor:Lerp(darkSole, 0.14)
	local collarColor = bootColor:Lerp(secondaryColor, 0.35)
	local laceColor = secondaryColor
	local upperMat = Enum.Material.Leather
	local heelMat = Enum.Material.Leather
	local soleColor = darkSole
	local soleMat = Enum.Material.SmoothPlastic
	local studColor = Color3.fromRGB(224, 228, 236)
	local studMat = Enum.Material.Metal

	if patternId == "bpat_mismatched" then
		actualUpper = if sideSign < 0 then Config.Lobby.RedColor else Config.Lobby.BlueColor
		actualAccent = Color3.fromRGB(246, 248, 252)
		toeUpperColor = actualUpper
		heelCupColor = actualUpper:Lerp(darkSole, 0.18)
		collarColor = actualAccent
		laceColor = actualAccent
		studColor = actualAccent
	elseif patternId == "bpat_golden_boots" then
		actualUpper = goldColor
		actualAccent = Color3.fromRGB(255, 242, 184)
		toeUpperColor = goldColor
		heelCupColor = Color3.fromRGB(198, 152, 38)
		collarColor = actualAccent
		laceColor = Color3.fromRGB(255, 248, 212)
		upperMat = Enum.Material.Metal
		heelMat = Enum.Material.Metal
		soleColor = Color3.fromRGB(186, 138, 28)
		soleMat = Enum.Material.Metal
		studColor = actualAccent
	elseif patternId == "bpat_gold_sole" then
		heelCupColor = goldColor
		heelMat = Enum.Material.Metal
		soleColor = goldColor
		soleMat = Enum.Material.Metal
		studColor = Color3.fromRGB(252, 232, 152)
	elseif patternId == "bpat_half" then
		toeUpperColor = actualAccent
		laceColor = actualUpper
	elseif patternId == "bpat_heel_counter" then
		heelCupColor = actualAccent
		collarColor = actualAccent
		studColor = actualAccent
	elseif patternId == "bpat_carbon" then
		actualAccent = carbonDark
		heelCupColor = carbonDark
		heelMat = Enum.Material.Slate
		collarColor = carbonDark
		soleColor = Color3.fromRGB(34, 38, 46)
		studColor = secondaryColor
	elseif patternId == "bpat_blaze_runners" then
		actualAccent = Color3.fromRGB(255, 136, 42)
		heelCupColor = Color3.fromRGB(196, 52, 28)
		collarColor = actualAccent
		laceColor = Color3.fromRGB(255, 206, 78)
		soleColor = Color3.fromRGB(186, 56, 26)
		studColor = Color3.fromRGB(255, 194, 62)
	elseif patternId == "bpat_volt_phantoms" then
		actualAccent = Color3.fromRGB(96, 224, 255)
		heelCupColor = Color3.fromRGB(28, 52, 92)
		collarColor = actualAccent
		laceColor = Color3.fromRGB(238, 230, 72)
		soleColor = Color3.fromRGB(218, 212, 54)
		studColor = actualAccent
	elseif patternId == "bpat_frost_striders" then
		actualAccent = Color3.fromRGB(184, 234, 255)
		heelCupColor = Color3.fromRGB(118, 192, 240)
		collarColor = Color3.fromRGB(232, 248, 255)
		laceColor = Color3.fromRGB(238, 250, 255)
		soleColor = Color3.fromRGB(92, 168, 224)
		studColor = Color3.fromRGB(224, 246, 255)
	end

	-- 1. Core midfoot cleat upper (anchor for VFX & pattern trims)
	local boot = weldVisual(
		footPart,
		bootName,
		Vector3.new(0.42, 0.22, 0.44),
		CFrame.new(0, 0.01, -0.02),
		actualUpper,
		nil,
		nil,
		upperMat,
		true
	)

	-- 2. Sculpted rounded heel cup (wraps around the rear of the foot, bottom at Y = -0.10)
	weldVisual(
		boot,
		"BootHeelCupBase",
		Vector3.new(0.43, 0.22, 0.30),
		CFrame.new(0, 0.00, 0.22),
		heelCupColor,
		nil,
		Enum.MeshType.Sphere,
		heelMat,
		true
	)

	-- 3. Low-profile knitted ankle collar hugging the ankle socket cleanly
	weldVisual(
		boot,
		"BootAnkleCollar",
		Vector3.new(0.41, 0.13, 0.40),
		CFrame.new(0, 0.13, 0.16),
		collarColor,
		nil,
		Enum.MeshType.Head,
		Enum.Material.Fabric,
		true
	)

	-- 4. Tapered low-profile strike toe box (sleek rounded front, bottom flush with soleplate)
	weldVisual(
		boot,
		"BootToeBox",
		Vector3.new(0.40, 0.16, 0.38),
		CFrame.new(0, -0.03, -0.26),
		toeUpperColor,
		nil,
		Enum.MeshType.Sphere,
		upperMat,
		true
	)

	-- 5. Sloped forefoot instep / tongue + crisp cross-laces
	local instep = weldVisual(
		boot,
		"BootInstep",
		Vector3.new(0.32, 0.12, 0.34),
		CFrame.new(0, 0.06, -0.09) * CFrame.Angles(math.rad(-22), 0, 0),
		toeUpperColor:Lerp(actualUpper, 0.5),
		nil,
		Enum.MeshType.Sphere,
		upperMat,
		true
	)
	for i = -1, 1 do
		weldVisual(
			instep,
			"BootLace_" .. tostring(i + 2),
			Vector3.new(0.20, 0.026, 0.036),
			CFrame.new(0, 0.052, i * 0.075),
			laceColor,
			nil,
			nil,
			Enum.Material.Fabric,
			true
		)
	end

	-- 6. Flat rigid soleplate (heel-to-toe chassis, flat bottom at boot-local Y = -0.15 -> foot-local Y = -0.14)
	weldVisual(
		boot,
		"BootSoleMain",
		Vector3.new(0.40, 0.05, 0.62),
		CFrame.new(0, -0.125, 0.03),
		soleColor,
		nil,
		nil,
		soleMat,
		true
	)
	weldVisual(
		boot,
		"BootSoleToe",
		Vector3.new(0.36, 0.05, 0.24),
		CFrame.new(0, -0.125, -0.29),
		soleColor,
		nil,
		Enum.MeshType.Head,
		soleMat,
		true
	)

	-- 7. Six sculpted athletic cleat studs (4 forefoot + 2 heel, bottom at foot-local Y = -0.19)
	local studPositions = {
		Vector3.new(-0.12, -0.175, -0.31),
		Vector3.new(0.12, -0.175, -0.31),
		Vector3.new(-0.13, -0.175, -0.13),
		Vector3.new(0.13, -0.175, -0.13),
		Vector3.new(-0.12, -0.175, 0.24),
		Vector3.new(0.12, -0.175, 0.24),
	}
	for idx, sPos in studPositions do
		weldVisual(
			boot,
			"BootStud_" .. tostring(idx),
			Vector3.new(0.055, 0.055, 0.055),
			CFrame.new(sPos),
			studColor,
			nil,
			Enum.MeshType.Head,
			studMat,
			true
		)
	end

	-- 8. Pattern-specific surface detailing across all 13 Boot Patterns
	if patternId == "bpat_stripes" or patternId == "bpat_blaze_runners" then
		for _, flank in { -1, 1 } do
			for i = -1, 1 do
				weldVisual(
					boot,
					"BootStripe_" .. tostring(flank) .. "_" .. tostring(i + 2),
					Vector3.new(0.03, 0.17, 0.065),
					CFrame.new(flank * 0.212, -0.01, i * 0.12 - 0.02) * CFrame.Angles(math.rad(24), 0, 0),
					actualAccent,
					nil,
					nil,
					Enum.Material.SmoothPlastic,
					true
				)
			end
		end
	elseif patternId == "bpat_half" then
		weldVisual(
			boot,
			"BootSplitSeam",
			Vector3.new(0.435, 0.20, 0.045),
			CFrame.new(0, -0.01, -0.12),
			actualUpper:Lerp(Color3.fromRGB(255, 255, 255), 0.45),
			nil,
			nil,
			Enum.Material.SmoothPlastic,
			true
		)
	elseif patternId == "bpat_heel_counter" or patternId == "bpat_gold_sole" or patternId == "bpat_frost_striders" then
		local trimCol = if patternId == "bpat_gold_sole" then goldColor else actualAccent
		local trimMat = if patternId == "bpat_gold_sole" then Enum.Material.Metal else Enum.Material.SmoothPlastic
		weldVisual(
			boot,
			"BootHeelClip",
			Vector3.new(0.445, 0.11, 0.24),
			CFrame.new(0, -0.04, 0.22),
			trimCol,
			nil,
			nil,
			trimMat,
			true
		)
	elseif patternId == "bpat_camo" then
		local camoA = actualUpper:Lerp(Color3.fromRGB(58, 68, 52), 0.55)
		local camoB = actualUpper:Lerp(Color3.fromRGB(98, 92, 72), 0.48)
		weldVisual(boot, "BootCamo1", Vector3.new(0.435, 0.12, 0.20), CFrame.new(0, 0.02, -0.15) * CFrame.Angles(0, math.rad(10), 0), camoA, nil, nil, Enum.Material.Fabric, true)
		weldVisual(boot, "BootCamo2", Vector3.new(0.435, 0.12, 0.22), CFrame.new(0, -0.03, 0.11) * CFrame.Angles(0, math.rad(-12), 0), camoB, nil, nil, Enum.Material.Fabric, true)
		weldVisual(boot, "BootCamo3", Vector3.new(0.30, 0.09, 0.18), CFrame.new(0, 0.08, 0.02), camoA, nil, nil, Enum.Material.Fabric, true)
	elseif patternId == "bpat_lightning" or patternId == "bpat_volt_phantoms" then
		local outerX = sideSign * 0.215
		weldVisual(boot, "BootBoltA", Vector3.new(0.035, 0.075, 0.26), CFrame.new(outerX, 0.03, -0.10) * CFrame.Angles(math.rad(-22), 0, 0), actualAccent, nil, nil, Enum.Material.SmoothPlastic, true)
		weldVisual(boot, "BootBoltB", Vector3.new(0.035, 0.075, 0.24), CFrame.new(outerX, -0.02, 0.09) * CFrame.Angles(math.rad(26), 0, 0), actualAccent, nil, nil, Enum.Material.SmoothPlastic, true)
	elseif patternId == "bpat_carbon" then
		weldVisual(boot, "BootCarbonCage", Vector3.new(0.44, 0.14, 0.48), CFrame.new(0, -0.04, 0.04), carbonDark, nil, nil, Enum.Material.Slate, true)
		weldVisual(boot, "BootCarbonTrim", Vector3.new(0.445, 0.045, 0.56), CFrame.new(0, 0.04, -0.02), secondaryColor, nil, nil, Enum.Material.SmoothPlastic, true)
	elseif patternId == "bpat_mismatched" then
		local outerX = sideSign * 0.215
		weldVisual(boot, "BootMismatchSwoosh", Vector3.new(0.03, 0.07, 0.38), CFrame.new(outerX, 0.00, -0.02) * CFrame.Angles(math.rad(-10), 0, 0), actualAccent, nil, nil, Enum.Material.SmoothPlastic, true)
	elseif patternId == "bpat_golden_boots" then
		for _, flank in { -1, 1 } do
			weldVisual(boot, "BootGoldSwoosh_" .. tostring(flank), Vector3.new(0.03, 0.065, 0.38), CFrame.new(flank * 0.215, 0.00, -0.02) * CFrame.Angles(math.rad(-10), 0, 0), actualAccent, nil, nil, Enum.Material.Metal, true)
		end
	end

	local patItem = CosmeticsConfig.getItem(patternId)
	if patItem and patItem.VFX then
		buildBootVFX(boot, patItem.VFX)
	end
end

local function styleArticulatedHand(hand: BasePart?, color: Color3, material: Enum.Material)
	if not hand then
		return
	end
	hand.Color = color
	hand.Material = material
	for _, child in hand:GetChildren() do
		if child:IsA("BasePart") then
			child.Color = color
			child.Material = material
		end
	end
end

local function buildAccessories(
	rig: Model,
	loadout: CosmeticsConfig.PlayerLoadout,
	teamColor: Color3,
	skinColor: Color3
)
	local head = rig:FindFirstChild("Head") :: BasePart?
	local upperTorso = rig:FindFirstChild("UpperTorso") :: BasePart?
	local leftUpperArm = rig:FindFirstChild("LeftUpperArm") :: BasePart?
	local leftLowerArm = rig:FindFirstChild("LeftLowerArm") :: BasePart?
	local rightLowerArm = rig:FindFirstChild("RightLowerArm") :: BasePart?
	local leftLowerLeg = rig:FindFirstChild("LeftLowerLeg") :: BasePart?
	local rightLowerLeg = rig:FindFirstChild("RightLowerLeg") :: BasePart?

	local goldColor = Color3.fromRGB(224, 184, 66)
	local carbonDark = Color3.fromRGB(42, 46, 54)
	local tapeWhite = Color3.fromRGB(238, 240, 244)

	-- 1. HEADWEAR
	if head then
		local accHead = loadout.AccessoryHead
		if accHead == "acchead_thin_band" then
			weldVisual(head, "AccThinBand", Vector3.new(1.13, 0.11, 1.13), CFrame.new(0, 0.27, 0), tapeWhite, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		elseif accHead == "acchead_sweatband" then
			weldVisual(head, "AccSweatband", Vector3.new(1.15, 0.24, 1.15), CFrame.new(0, 0.28, 0), teamColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		elseif accHead == "acchead_face_mask" or accHead == "acchead_phantom_mask" then
			local isPhantom = (accHead == "acchead_phantom_mask")
			local maskCol = if isPhantom then Color3.fromRGB(30, 34, 42) else carbonDark
			weldVisual(head, "AccMaskBridge", Vector3.new(0.92, 0.20, 0.36), CFrame.new(0, 0.04, -0.44), maskCol, nil, Enum.MeshType.Sphere, Enum.Material.Slate, true)
			weldVisual(head, "AccMaskCheekL", Vector3.new(0.32, 0.24, 0.24), CFrame.new(-0.28, -0.06, -0.46), maskCol, nil, Enum.MeshType.Sphere, Enum.Material.Slate, true)
			weldVisual(head, "AccMaskCheekR", Vector3.new(0.32, 0.24, 0.24), CFrame.new(0.28, -0.06, -0.46), maskCol, nil, Enum.MeshType.Sphere, Enum.Material.Slate, true)
			weldVisual(head, "AccMaskStrap", Vector3.new(1.13, 0.08, 1.12), CFrame.new(0, 0.06, 0.02), maskCol, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
			if isPhantom then
				weldVisual(head, "AccPhantomGlintL", Vector3.new(0.18, 0.06, 0.08), CFrame.new(-0.23, 0.07, -0.56), Color3.fromRGB(132, 206, 248), nil, nil, Enum.Material.SmoothPlastic, true)
				weldVisual(head, "AccPhantomGlintR", Vector3.new(0.18, 0.06, 0.08), CFrame.new(0.23, 0.07, -0.56), Color3.fromRGB(132, 206, 248), nil, nil, Enum.Material.SmoothPlastic, true)
				local att = makeDynamicAttachment(head, "PhantomMaskVFX", Vector3.new(0, 0.06, -0.52))
				local pe = Instance.new("ParticleEmitter")
				pe.Name = "PhantomWisp"
				pe:SetAttribute("CosmeticDynamic", true)
				pe.Color = ColorSequence.new(Color3.fromRGB(118, 188, 236), Color3.fromRGB(54, 66, 86))
				pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.14), NumberSequenceKeypoint.new(1, 0.02) })
				pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
				pe.Lifetime = NumberRange.new(0.35, 0.65)
				pe.Rate = 6
				pe.Speed = NumberRange.new(0.4, 1.0)
				pe.SpreadAngle = Vector2.new(35, 35)
				pe.Parent = att
			end
		elseif accHead == "acchead_visor" then
			weldVisual(head, "AccVisorLens", Vector3.new(0.92, 0.28, 0.34), CFrame.new(0, 0.07, -0.45), Color3.fromRGB(36, 54, 78), nil, Enum.MeshType.Sphere, Enum.Material.SmoothPlastic, true)
			weldVisual(head, "AccVisorStrap", Vector3.new(1.13, 0.10, 1.12), CFrame.new(0, 0.07, 0.02), carbonDark, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		elseif accHead == "acchead_crown_band" then
			weldVisual(head, "AccCrownBand", Vector3.new(1.15, 0.16, 1.15), CFrame.new(0, 0.30, 0), goldColor, nil, Enum.MeshType.Head, Enum.Material.Metal, true)
			for i = -1, 1 do
				weldVisual(head, "AccCrownPoint_" .. tostring(i + 2), Vector3.new(0.14, 0.22, 0.10), CFrame.new(i * 0.22, 0.42, -0.50) * CFrame.Angles(math.rad(-14), 0, 0), goldColor, nil, Enum.MeshType.Head, Enum.Material.Metal, true)
			end
			local att = makeDynamicAttachment(head, "CrownBandVFX", Vector3.new(0, 0.46, 0))
			local pe = Instance.new("ParticleEmitter")
			pe.Name = "CrownSparkles"
			pe:SetAttribute("CosmeticDynamic", true)
			pe.Color = ColorSequence.new(Color3.fromRGB(255, 232, 134), goldColor)
			pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(1, 0.02) })
			pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
			pe.Lifetime = NumberRange.new(0.45, 0.85)
			pe.Rate = 8
			pe.Speed = NumberRange.new(0.6, 1.4)
			pe.SpreadAngle = Vector2.new(50, 50)
			pe.Acceleration = Vector3.new(0, 1.4, 0)
			pe.LightEmission = 0.45
			pe.Parent = att
		end
	end

	-- 2. ARMWEAR & ARTICULATED HANDS
	local accArms = loadout.AccessoryArms
	local wearingGloves = (accArms == "accarm_gloves")
	local handColor = if wearingGloves then Color3.fromRGB(46, 50, 58) else skinColor
	local handMat = if wearingGloves then Enum.Material.Fabric else Enum.Material.SmoothPlastic

	for _, armPart in { leftLowerArm, rightLowerArm } do
		if armPart then
			local handName = if armPart == leftLowerArm then "LeftHand" else "RightHand"
			local hand = armPart:FindFirstChild(handName) :: BasePart?
			styleArticulatedHand(hand, handColor, handMat)
		end
	end

	if accArms == "accarm_wrist_tape" then
		if leftLowerArm then
			weldVisual(leftLowerArm, "AccWristTapeL", Vector3.new(0.40, 0.22, 0.40), CFrame.new(0, -0.44, 0), tapeWhite, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		end
		if rightLowerArm then
			weldVisual(rightLowerArm, "AccWristTapeR", Vector3.new(0.40, 0.22, 0.40), CFrame.new(0, -0.44, 0), tapeWhite, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		end
	elseif accArms == "accarm_forearm_sleeve" and rightLowerArm then
		weldVisual(rightLowerArm, "AccForearmSleeveR", Vector3.new(0.42, 0.98, 0.42), CFrame.new(0, 0.04, 0), carbonDark, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
	elseif accArms == "accarm_captain" and leftUpperArm then
		weldVisual(leftUpperArm, "AccCaptainBand", Vector3.new(0.51, 0.24, 0.51), CFrame.new(0, -0.10, 0), goldColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		weldVisual(leftUpperArm, "AccCaptainStripe", Vector3.new(0.52, 0.06, 0.52), CFrame.new(0, -0.10, 0), Color3.fromRGB(32, 36, 44), nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
	elseif accArms == "accarm_gold_bands" then
		if leftLowerArm then
			weldVisual(leftLowerArm, "AccGoldWristL", Vector3.new(0.41, 0.22, 0.41), CFrame.new(0, -0.44, 0), goldColor, nil, Enum.MeshType.Head, Enum.Material.Metal, true)
		end
		if rightLowerArm then
			weldVisual(rightLowerArm, "AccGoldWristR", Vector3.new(0.41, 0.22, 0.41), CFrame.new(0, -0.44, 0), goldColor, nil, Enum.MeshType.Head, Enum.Material.Metal, true)
		end
	elseif accArms == "accarm_gold_captain" and leftUpperArm then
		local band = weldVisual(leftUpperArm, "AccGoldCaptainBand", Vector3.new(0.52, 0.26, 0.52), CFrame.new(0, -0.10, 0), goldColor, nil, Enum.MeshType.Head, Enum.Material.Metal, true)
		local att = makeDynamicAttachment(band, "GoldArmbandVFX", Vector3.new(0, 0, 0))
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "ArmbandShimmer"
		pe:SetAttribute("CosmeticDynamic", true)
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 232, 134), goldColor)
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.10), NumberSequenceKeypoint.new(1, 0.02) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.4, 0.75)
		pe.Rate = 7
		pe.Speed = NumberRange.new(0.5, 1.2)
		pe.SpreadAngle = Vector2.new(45, 45)
		pe.Acceleration = Vector3.new(0, 1.5, 0)
		pe.LightEmission = 0.42
		pe.Parent = att
	end

	-- 3. NECKWEAR
	if upperTorso and loadout.AccessoryNeck == "accneck_snood" then
		weldVisual(upperTorso, "AccNeckSnood", Vector3.new(0.76, 0.36, 0.76), CFrame.new(0, 0.80, 0), carbonDark, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
	end

	-- 4. LEG TAPE (cleanly seated above the articulated ankle joint)
	if loadout.AccessoryLegs == "accleg_ankle_tape" then
		if leftLowerLeg then
			weldVisual(leftLowerLeg, "AccAnkleTapeL", Vector3.new(0.46, 0.20, 0.46), CFrame.new(0, -0.50, 0), tapeWhite, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		end
		if rightLowerLeg then
			weldVisual(rightLowerLeg, "AccAnkleTapeR", Vector3.new(0.46, 0.20, 0.46), CFrame.new(0, -0.50, 0), tapeWhite, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		end
	end
end

-- Live zero-respawn cosmetic & team kit updater for player rigs
function CharacterBuilder.applyLoadout(rig: Model, loadout: CosmeticsConfig.PlayerLoadout, teamSide: string)
	if not rig or not rig.Parent then
		return
	end

	-- 1. Remove previous dynamic cosmetic welds, attachments & emitters
	for _, desc in rig:GetDescendants() do
		if desc:GetAttribute("CosmeticDynamic") == true then
			desc:Destroy()
		end
	end

	local lCfg = Config.Lobby
	local jerseyColor = if teamSide == "Red"
		then lCfg.RedColor
		elseif teamSide == "Blue" then lCfg.BlueColor
		else Color3.fromRGB(132, 142, 158)
	local jerseyAccent = Color3.fromRGB(246, 248, 255)
	local shortsColor = if teamSide == "Red"
		then Color3.fromRGB(48, 28, 32)
		elseif teamSide == "Blue" then Color3.fromRGB(24, 34, 54)
		else Color3.fromRGB(42, 46, 56)

	local skinItem = CosmeticsConfig.getItem(loadout.SkinColor)
	local skinColor = if skinItem and skinItem.Color then skinItem.Color else PLAYER_KIT.Skin

	local hairColItem = CosmeticsConfig.getItem(loadout.HairColor)
	local hairColor = if hairColItem and hairColItem.Color then hairColItem.Color else PLAYER_KIT.Hair

	local bootColItem = CosmeticsConfig.getItem(loadout.BootColor)
	local bootColor = if bootColItem and bootColItem.Color then bootColItem.Color else PLAYER_KIT.Boots
	local bootSecondary = if bootColItem and bootColItem.SecondaryColor then bootColItem.SecondaryColor else Color3.fromRGB(48, 54, 66)

	local lowerTorso = rig:FindFirstChild("LowerTorso") :: BasePart?
	local upperTorso = rig:FindFirstChild("UpperTorso") :: BasePart?
	local head = rig:FindFirstChild("Head") :: BasePart?
	local leftUpperArm = rig:FindFirstChild("LeftUpperArm") :: BasePart?
	local leftLowerArm = rig:FindFirstChild("LeftLowerArm") :: BasePart?
	local rightUpperArm = rig:FindFirstChild("RightUpperArm") :: BasePart?
	local rightLowerArm = rig:FindFirstChild("RightLowerArm") :: BasePart?
	local leftUpperLeg = rig:FindFirstChild("LeftUpperLeg") :: BasePart?
	local leftLowerLeg = rig:FindFirstChild("LeftLowerLeg") :: BasePart?
	local rightUpperLeg = rig:FindFirstChild("RightUpperLeg") :: BasePart?
	local rightLowerLeg = rig:FindFirstChild("RightLowerLeg") :: BasePart?
	local leftFoot = if leftLowerLeg then (leftLowerLeg:FindFirstChild("LeftFoot") :: BasePart?) else nil
	local rightFoot = if rightLowerLeg then (rightLowerLeg:FindFirstChild("RightFoot") :: BasePart?) else nil

	-- 2. Apply skin tone to base limbs & skin joint caps
	for _, p in { head, leftUpperArm, leftLowerArm, rightUpperArm, rightLowerArm, leftUpperLeg, rightUpperLeg } do
		if p then
			p.Color = skinColor
		end
	end
	if upperTorso then
		local neckCol = upperTorso:FindFirstChild("NeckColumn") :: BasePart?
		if neckCol then
			neckCol.Color = skinColor
		end
	end
	if leftLowerArm then
		local wc = leftLowerArm:FindFirstChild("WristCapL") :: BasePart?
		if wc then
			wc.Color = skinColor
		end
	end
	if rightLowerArm then
		local wc = rightLowerArm:FindFirstChild("WristCapR") :: BasePart?
		if wc then
			wc.Color = skinColor
		end
	end
	if leftUpperLeg then
		local knee = leftUpperLeg:FindFirstChild("KneeCapL") :: BasePart?
		if knee then
			knee.Color = skinColor
		end
		local sl = leftUpperLeg:FindFirstChild("ShortLegL") :: BasePart?
		if sl then
			sl.Color = shortsColor
		end
		local hc = leftUpperLeg:FindFirstChild("HipCapL") :: BasePart?
		if hc then
			hc.Color = shortsColor
		end
	end
	if rightUpperLeg then
		local knee = rightUpperLeg:FindFirstChild("KneeCapR") :: BasePart?
		if knee then
			knee.Color = skinColor
		end
		local sr = rightUpperLeg:FindFirstChild("ShortLegR") :: BasePart?
		if sr then
			sr.Color = shortsColor
		end
		local hc = rightUpperLeg:FindFirstChild("HipCapR") :: BasePart?
		if hc then
			hc.Color = shortsColor
		end
	end

	-- 3. Apply team kit colors to torso, shorts & sockets
	if lowerTorso then
		lowerTorso.Color = shortsColor
		for _, childName in { "HipSocketL", "HipSocketR" } do
			local p = lowerTorso:FindFirstChild(childName) :: BasePart?
			if p then
				p.Color = shortsColor
			end
		end
		local wb = lowerTorso:FindFirstChild("WaistBridge") :: BasePart?
		if wb then
			wb.Color = jerseyColor
		end
	end

	if upperTorso then
		upperTorso.Color = jerseyColor
		for _, childName in { "ShoulderSocketL", "ShoulderSocketR" } do
			local p = upperTorso:FindFirstChild(childName) :: BasePart?
			if p then
				p.Color = jerseyColor
			end
		end
		local numPlate = upperTorso:FindFirstChild("NumberPlate") :: BasePart?
		if numPlate then
			local gui = numPlate:FindFirstChild("JerseyNumber") :: SurfaceGui?
			local lbl = if gui then (gui:FindFirstChildOfClass("TextLabel") :: TextLabel?) else nil
			if lbl then
				lbl.Text = tostring(math.clamp(math.floor(loadout.JerseyNumber or 10), 1, 99))
			end
		end
	end

	if leftUpperArm then
		local cap = leftUpperArm:FindFirstChild("ShoulderCapL") :: BasePart?
		if cap then
			cap.Color = jerseyColor
		end
	end
	if rightUpperArm then
		local cap = rightUpperArm:FindFirstChild("ShoulderCapR") :: BasePart?
		if cap then
			cap.Color = jerseyColor
		end
	end

	-- 4. Sleeves & Collar Fit (with dual elbow caps synced seamlessly)
	local sleeveStyle = loadout.SleeveStyle
	local elbowColor = skinColor
	local elbowMat = Enum.Material.SmoothPlastic
	if sleeveStyle == "sleeve_long" then
		elbowColor = jerseyColor
		elbowMat = Enum.Material.Fabric
		if leftUpperArm then
			weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.48, 1.20, 0.48), CFrame.new(0, 0.02, 0), jerseyColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		end
		if rightUpperArm then
			weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.48, 1.20, 0.48), CFrame.new(0, 0.02, 0), jerseyColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		end
		if leftLowerArm then
			weldVisual(leftLowerArm, "LongSleeveL", Vector3.new(0.42, 0.88, 0.42), CFrame.new(0, 0.12, 0), jerseyColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		end
		if rightLowerArm then
			weldVisual(rightLowerArm, "LongSleeveR", Vector3.new(0.42, 0.88, 0.42), CFrame.new(0, 0.12, 0), jerseyColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		end
	else
		if leftUpperArm then
			weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.49, 0.62, 0.49), CFrame.new(0, 0.30, 0), jerseyColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		end
		if rightUpperArm then
			weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.49, 0.62, 0.49), CFrame.new(0, 0.30, 0), jerseyColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
		end

		if sleeveStyle == "sleeve_comp_black" or sleeveStyle == "sleeve_comp_white" then
			local compCol = if sleeveStyle == "sleeve_comp_white" then Color3.fromRGB(232, 236, 242) else Color3.fromRGB(30, 34, 42)
			elbowColor = compCol
			elbowMat = Enum.Material.Fabric
			if leftUpperArm then
				weldVisual(leftUpperArm, "UndersleeveUpperL", Vector3.new(0.44, 0.72, 0.44), CFrame.new(0, -0.26, 0), compCol, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
			end
			if rightUpperArm then
				weldVisual(rightUpperArm, "UndersleeveUpperR", Vector3.new(0.44, 0.72, 0.44), CFrame.new(0, -0.26, 0), compCol, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
			end
			if leftLowerArm then
				weldVisual(leftLowerArm, "UndersleeveLowerL", Vector3.new(0.40, 0.90, 0.40), CFrame.new(0, 0.10, 0), compCol, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
			end
			if rightLowerArm then
				weldVisual(rightLowerArm, "UndersleeveLowerR", Vector3.new(0.40, 0.90, 0.40), CFrame.new(0, 0.10, 0), compCol, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
			end
		elseif sleeveStyle == "sleeve_retro_collar" and upperTorso then
			weldVisual(upperTorso, "RetroCollarFlapL", Vector3.new(0.38, 0.14, 0.48), CFrame.new(-0.28, 0.76, -0.14) * CFrame.Angles(math.rad(18), 0, math.rad(16)), jerseyAccent, nil, nil, Enum.Material.Fabric, true)
			weldVisual(upperTorso, "RetroCollarFlapR", Vector3.new(0.38, 0.14, 0.48), CFrame.new(0.28, 0.76, -0.14) * CFrame.Angles(math.rad(18), 0, math.rad(-16)), jerseyAccent, nil, nil, Enum.Material.Fabric, true)
			weldVisual(upperTorso, "RetroPlacket", Vector3.new(0.14, 0.36, 0.08), CFrame.new(0, 0.56, -0.44), jerseyAccent, nil, nil, Enum.Material.Fabric, true)
		end
	end

	if leftUpperArm then
		local el = leftUpperArm:FindFirstChild("ElbowCapL") :: BasePart?
		if el then
			el.Color = elbowColor
			el.Material = elbowMat
		end
	end
	if rightUpperArm then
		local er = rightUpperArm:FindFirstChild("ElbowCapR") :: BasePart?
		if er then
			er.Color = elbowColor
			er.Material = elbowMat
		end
	end
	if leftLowerArm then
		local fel = leftLowerArm:FindFirstChild("ForearmElbowCapL") :: BasePart?
		if fel then
			fel.Color = elbowColor
			fel.Material = elbowMat
		end
	end
	if rightLowerArm then
		local fer = rightLowerArm:FindFirstChild("ForearmElbowCapR") :: BasePart?
		if fer then
			fer.Color = elbowColor
			fer.Material = elbowMat
		end
	end

	-- 5. Sock Style (with articulated ShinKneeCap & AnkleCap synced cleanly)
	local sockStyle = loadout.SockStyle
	local whiteSock = Color3.fromRGB(246, 248, 255)
	for _, leg in { leftLowerLeg, rightLowerLeg } do
		if leg then
			local isLeft = (leg == leftLowerLeg)
			local shinCap = leg:FindFirstChild(if isLeft then "ShinKneeCapL" else "ShinKneeCapR") :: BasePart?
			local ankleCap = leg:FindFirstChild(if isLeft then "AnkleCapL" else "AnkleCapR") :: BasePart?

			if sockStyle == "sock_lowcut" then
				leg.Color = skinColor
				leg.Material = Enum.Material.SmoothPlastic
				if shinCap then
					shinCap.Color = skinColor
					shinCap.Material = Enum.Material.SmoothPlastic
				end
				if ankleCap then
					ankleCap.Color = whiteSock
					ankleCap.Material = Enum.Material.Fabric
				end
				weldVisual(leg, "LowSockCuff", Vector3.new(0.46, 0.42, 0.46), CFrame.new(0, -0.40, 0), whiteSock, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
				weldVisual(leg, "LowSockRim", Vector3.new(0.47, 0.09, 0.47), CFrame.new(0, -0.20, 0), jerseyColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
			elseif sockStyle == "sock_grip" then
				leg.Color = whiteSock
				leg.Material = Enum.Material.Fabric
				if shinCap then
					shinCap.Color = jerseyColor
					shinCap.Material = Enum.Material.Fabric
				end
				if ankleCap then
					ankleCap.Color = whiteSock
					ankleCap.Material = Enum.Material.Fabric
				end
				weldVisual(leg, "GripUpperSleeve", Vector3.new(0.47, 0.80, 0.47), CFrame.new(0, 0.24, 0), jerseyColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
				weldVisual(leg, "GripSeparationTape", Vector3.new(0.48, 0.14, 0.48), CFrame.new(0, -0.22, 0), whiteSock, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
			else
				leg.Color = whiteSock
				leg.Material = Enum.Material.Fabric
				if shinCap then
					shinCap.Color = jerseyColor
					shinCap.Material = Enum.Material.Fabric
				end
				if ankleCap then
					ankleCap.Color = whiteSock
					ankleCap.Material = Enum.Material.Fabric
				end
				weldVisual(leg, "SockTrim", Vector3.new(0.47, 0.18, 0.47), CFrame.new(0, 0.56, 0), jerseyColor, nil, Enum.MeshType.Head, Enum.Material.Fabric, true)
			end
		end
	end

	-- 6. Multi-part sculpted cleats mounted onto the articulated LeftFoot / RightFoot parts
	if leftFoot then
		buildBootOnFoot(leftFoot, -1, bootColor, bootSecondary, loadout.BootPattern)
	elseif leftLowerLeg then
		buildBootOnFoot(leftLowerLeg, -1, bootColor, bootSecondary, loadout.BootPattern)
	end
	if rightFoot then
		buildBootOnFoot(rightFoot, 1, bootColor, bootSecondary, loadout.BootPattern)
	elseif rightLowerLeg then
		buildBootOnFoot(rightLowerLeg, 1, bootColor, bootSecondary, loadout.BootPattern)
	end

	-- 7. Hairstyle + Facial Hair
	if head then
		buildHairStyle(head, loadout.HairStyle, hairColor, skinColor, true)
		buildFacialHair(head, loadout.FacialHair, hairColor, skinColor)
	end

	-- 8. Accessories
	buildAccessories(rig, loadout, jerseyColor, skinColor)

	rig:SetAttribute("TeamSide", teamSide)
	rig:SetAttribute("HairStyle", loadout.HairStyle)
	rig:SetAttribute("Celebration", loadout.Celebration)
end

local function attachMovementVFX(root: BasePart)
	local footAttachment = Instance.new("Attachment")
	footAttachment.Name = "FootVFXAttachment"
	footAttachment.Position = Vector3.new(0, -3.1, 0)
	footAttachment.Parent = root

	local grassFlecks = Instance.new("ParticleEmitter")
	grassFlecks.Name = "GrassFlecks"
	grassFlecks.Enabled = false
	grassFlecks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(96, 174, 78)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(64, 134, 58)),
	})
	grassFlecks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.24),
		NumberSequenceKeypoint.new(1, 0.06),
	})
	grassFlecks.Lifetime = NumberRange.new(0.32, 0.58)
	grassFlecks.Speed = NumberRange.new(7, 16)
	grassFlecks.SpreadAngle = Vector2.new(65, 50)
	grassFlecks.Acceleration = Vector3.new(0, -38, 0)
	grassFlecks.Drag = 1.6
	grassFlecks.Parent = footAttachment

	local dustPuff = Instance.new("ParticleEmitter")
	dustPuff.Name = "DustPuff"
	dustPuff.Enabled = false
	dustPuff.Color = ColorSequence.new(Color3.fromRGB(224, 220, 208))
	dustPuff.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	dustPuff.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.40),
		NumberSequenceKeypoint.new(1, 1.25),
	})
	dustPuff.Lifetime = NumberRange.new(0.28, 0.52)
	dustPuff.Speed = NumberRange.new(4, 10)
	dustPuff.SpreadAngle = Vector2.new(80, 35)
	dustPuff.Acceleration = Vector3.new(0, 4, 0)
	dustPuff.Drag = 3.0
	dustPuff.Parent = footAttachment
end

-- Builds a sculpted articulated hand (palm + subtle thumb & fingers) on a real Wrist Motor6D
local function createArticulatedHand(
	lowerArm: BasePart,
	handName: string,
	sideSign: number,
	isGloved: boolean,
	handColor: Color3,
	handMat: Enum.Material
): Part
	local palmSize = if isGloved then Vector3.new(0.32, 0.36, 0.40) else Vector3.new(0.22, 0.30, 0.30)
	local hand = makeBodyPart(handName, palmSize, handColor, lowerArm, false, Enum.MeshType.Sphere, Vector3.new(1.0, 1.05, 1.05), handMat)

	local fingerSize = if isGloved then Vector3.new(0.28, 0.24, 0.32) else Vector3.new(0.18, 0.20, 0.24)
	weldVisual(hand, "Fingers", fingerSize, CFrame.new(0, -0.14, -0.04) * CFrame.Angles(math.rad(12), 0, 0), handColor, nil, Enum.MeshType.Sphere, handMat)

	local thumbSize = if isGloved then Vector3.new(0.18, 0.20, 0.20) else Vector3.new(0.12, 0.16, 0.14)
	-- Thumb sits on the inward/front side of each palm
	local thumbX = -sideSign * (if isGloved then 0.14 else 0.10)
	weldVisual(hand, "Thumb", thumbSize, CFrame.new(thumbX, -0.02, -0.12) * CFrame.Angles(math.rad(-18), 0, math.rad(sideSign * 22)), handColor, nil, Enum.MeshType.Sphere, handMat)

	return hand
end

function CharacterBuilder.createRig(
	name: string,
	isGoalkeeper: boolean,
	spawnCF: CFrame,
	displayName: string?,
	loadoutOrAppearance: any?,
	teamSide: string?
): Model
	ensureCollisionGroups()
	local kit = if isGoalkeeper then GK_KIT else PLAYER_KIT

	local model = Instance.new("Model")
	model.Name = name

	local root = makeBodyPart("HumanoidRootPart", Vector3.new(1.65, 1.95, 0.95), Color3.fromRGB(255, 255, 255), model, true)
	root.Transparency = 1
	root.CFrame = spawnCF
	root.CustomPhysicalProperties = PhysicalProperties.new(1.0, 0.3, 0.0, 1.0, 1.0)
	attachMovementVFX(root)

	local lowerTorso = makeBodyPart("LowerTorso", Vector3.new(1.48, 0.78, 0.84), kit.Shorts, model, false, nil, nil, Enum.Material.Fabric)
	local upperTorso = makeBodyPart("UpperTorso", Vector3.new(1.64, 1.48, 0.88), kit.Jersey, model, false, nil, nil, Enum.Material.Fabric)
	local head = makeBodyPart("Head", Vector3.new(1.10, 1.20, 1.12), kit.Skin, model, false, Enum.MeshType.Sphere)

	-- Cleanly proportioned arms (tapered upper/lower segments seated into dual spherical joint caps)
	local leftUpperArm = makeBodyPart("LeftUpperArm", Vector3.new(0.43, 1.18, 0.43), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.02, 1))
	local leftLowerArm = makeBodyPart("LeftLowerArm", Vector3.new(0.36, 1.12, 0.36), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.02, 1))
	local rightUpperArm = makeBodyPart("RightUpperArm", Vector3.new(0.43, 1.18, 0.43), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.02, 1))
	local rightLowerArm = makeBodyPart("RightLowerArm", Vector3.new(0.36, 1.12, 0.36), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.02, 1))

	-- Cleanly proportioned legs: lower leg length (1.42) ends right at the ankle socket so it never pokes through shoes
	local leftUpperLeg = makeBodyPart("LeftUpperLeg", Vector3.new(0.54, 1.54, 0.54), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.02, 1))
	local leftLowerLeg = makeBodyPart("LeftLowerLeg", Vector3.new(0.44, 1.42, 0.44), kit.Socks, model, false, Enum.MeshType.Head, Vector3.new(1, 1.0, 1), Enum.Material.Fabric)
	local rightUpperLeg = makeBodyPart("RightUpperLeg", Vector3.new(0.54, 1.54, 0.54), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.02, 1))
	local rightLowerLeg = makeBodyPart("RightLowerLeg", Vector3.new(0.44, 1.42, 0.44), kit.Socks, model, false, Enum.MeshType.Head, Vector3.new(1, 1.0, 1), Enum.Material.Fabric)

	-- Articulated Hand parts (parented under LowerArm so existing cosmetics/VFX lookups work cleanly)
	local handColor = kit.Gloves or kit.Skin
	local handMat = if kit.Gloves then Enum.Material.Leather else Enum.Material.SmoothPlastic
	local leftHand = createArticulatedHand(leftLowerArm, "LeftHand", -1, kit.Gloves ~= nil, handColor, handMat)
	local rightHand = createArticulatedHand(rightLowerArm, "RightHand", 1, kit.Gloves ~= nil, handColor, handMat)

	-- Articulated Foot core parts (parented under LowerLeg so LegendaryBootVFX scanning works automatically)
	local leftFoot = makeBodyPart("LeftFoot", Vector3.new(0.44, 0.26, 0.86), kit.Boots, leftLowerLeg, false, nil, nil, Enum.Material.SmoothPlastic)
	leftFoot.Transparency = 1
	local rightFoot = makeBodyPart("RightFoot", Vector3.new(0.44, 0.26, 0.86), kit.Boots, rightLowerLeg, false, nil, nil, Enum.Material.SmoothPlastic)
	rightFoot.Transparency = 1

	-- Seamless torso, shoulder, elbow, wrist, hip, knee, and ankle spherical joint caps
	weldVisual(upperTorso, "NeckColumn", Vector3.new(0.48, 0.42, 0.48), CFrame.new(0, 0.80, 0), kit.Skin, nil, Enum.MeshType.Head)
	weldVisual(upperTorso, "Collar", Vector3.new(0.74, 0.18, 0.74), CFrame.new(0, 0.74, 0), kit.JerseyAccent, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	weldVisual(lowerTorso, "WaistBridge", Vector3.new(1.52, 0.36, 0.86), CFrame.new(0, 0.36, 0), kit.Jersey, nil, nil, Enum.Material.Fabric)

	weldVisual(upperTorso, "ShoulderSocketL", Vector3.new(0.56, 0.56, 0.56), CFrame.new(-0.82, 0.52, 0), kit.Jersey, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(upperTorso, "ShoulderSocketR", Vector3.new(0.56, 0.56, 0.56), CFrame.new(0.82, 0.52, 0), kit.Jersey, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(leftUpperArm, "ShoulderCapL", Vector3.new(0.52, 0.52, 0.52), CFrame.new(0, 0.54, 0), kit.Jersey, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(rightUpperArm, "ShoulderCapR", Vector3.new(0.52, 0.52, 0.52), CFrame.new(0, 0.54, 0), kit.Jersey, Enum.PartType.Ball, nil, Enum.Material.Fabric)

	local elbowCol = if isGoalkeeper then kit.Jersey else kit.Skin
	local elbowMat = if isGoalkeeper then Enum.Material.Fabric else Enum.Material.SmoothPlastic
	weldVisual(leftUpperArm, "ElbowCapL", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, -0.56, 0), elbowCol, Enum.PartType.Ball, nil, elbowMat)
	weldVisual(rightUpperArm, "ElbowCapR", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, -0.56, 0), elbowCol, Enum.PartType.Ball, nil, elbowMat)
	weldVisual(leftLowerArm, "ForearmElbowCapL", Vector3.new(0.39, 0.39, 0.39), CFrame.new(0, 0.52, 0), elbowCol, Enum.PartType.Ball, nil, elbowMat)
	weldVisual(rightLowerArm, "ForearmElbowCapR", Vector3.new(0.39, 0.39, 0.39), CFrame.new(0, 0.52, 0), elbowCol, Enum.PartType.Ball, nil, elbowMat)
	weldVisual(leftLowerArm, "WristCapL", Vector3.new(0.31, 0.31, 0.31), CFrame.new(0, -0.54, 0), kit.Skin, Enum.PartType.Ball)
	weldVisual(rightLowerArm, "WristCapR", Vector3.new(0.31, 0.31, 0.31), CFrame.new(0, -0.54, 0), kit.Skin, Enum.PartType.Ball)

	weldVisual(lowerTorso, "HipSocketL", Vector3.new(0.64, 0.64, 0.64), CFrame.new(-0.38, -0.22, 0), kit.Shorts, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(lowerTorso, "HipSocketR", Vector3.new(0.64, 0.64, 0.64), CFrame.new(0.38, -0.22, 0), kit.Shorts, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(leftUpperLeg, "HipCapL", Vector3.new(0.60, 0.60, 0.60), CFrame.new(0, 0.68, 0), kit.Shorts, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(rightUpperLeg, "HipCapR", Vector3.new(0.60, 0.60, 0.60), CFrame.new(0, 0.68, 0), kit.Shorts, Enum.PartType.Ball, nil, Enum.Material.Fabric)

	weldVisual(leftUpperLeg, "KneeCapL", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, -0.74, 0), kit.Skin, Enum.PartType.Ball)
	weldVisual(rightUpperLeg, "KneeCapR", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, -0.74, 0), kit.Skin, Enum.PartType.Ball)
	weldVisual(leftLowerLeg, "ShinKneeCapL", Vector3.new(0.45, 0.45, 0.45), CFrame.new(0, 0.66, 0), kit.Socks, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(rightLowerLeg, "ShinKneeCapR", Vector3.new(0.45, 0.45, 0.45), CFrame.new(0, 0.66, 0), kit.Socks, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(leftLowerLeg, "AnkleCapL", Vector3.new(0.37, 0.37, 0.37), CFrame.new(0, -0.68, 0), kit.Socks, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(rightLowerLeg, "AnkleCapR", Vector3.new(0.37, 0.37, 0.37), CFrame.new(0, -0.68, 0), kit.Socks, Enum.PartType.Ball, nil, Enum.Material.Fabric)

	weldVisual(upperTorso, "JerseyStripeFront", Vector3.new(0.34, 1.44, 0.08), CFrame.new(0, 0, -0.43), kit.JerseyAccent, nil, nil, Enum.Material.Fabric)
	local numPlate = weldVisual(upperTorso, "NumberPlate", Vector3.new(0.95, 0.95, 0.04), CFrame.new(0, 0.06, 0.45), kit.Jersey)
	numPlate.Transparency = 1
	local backGui = Instance.new("SurfaceGui")
	backGui.Name = "JerseyNumber"
	backGui.Face = Enum.NormalId.Back
	backGui.CanvasSize = Vector2.new(512, 512)
	backGui.Parent = numPlate
	local numLabel = Instance.new("TextLabel")
	numLabel.Size = UDim2.fromScale(1, 1)
	numLabel.BackgroundTransparency = 1
	numLabel.Font = Enum.Font.GothamBlack
	numLabel.Text = kit.NumberText
	numLabel.TextColor3 = kit.JerseyAccent
	numLabel.TextScaled = true
	numLabel.Parent = backGui

	weldVisual(leftUpperLeg, "ShortLegL", Vector3.new(0.62, 0.94, 0.62), CFrame.new(0, 0.34, 0), kit.Shorts, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	weldVisual(rightUpperLeg, "ShortLegR", Vector3.new(0.62, 0.94, 0.62), CFrame.new(0, 0.34, 0), kit.Shorts, nil, Enum.MeshType.Head, Enum.Material.Fabric)

	weldVisual(head, "LeftEye", Vector3.new(0.15, 0.19, 0.11), CFrame.new(-0.23, 0.06, -0.52), Color3.fromRGB(22, 26, 34), Enum.PartType.Ball)
	weldVisual(head, "RightEye", Vector3.new(0.15, 0.19, 0.11), CFrame.new(0.23, 0.06, -0.52), Color3.fromRGB(22, 26, 34), Enum.PartType.Ball)

	-- Full articulated Motor6D skeleton (including Wrists & Ankles)
	createMotor("RootJoint", root, lowerTorso, CFrame.new(0, -0.22, 0), CFrame.new(0, 0, 0))
	local mWaist = createMotor("Waist", lowerTorso, upperTorso, CFrame.new(0, 0.34, 0), CFrame.new(0, -0.70, 0))
	local mNeck = createMotor("Neck", upperTorso, head, CFrame.new(0, 0.78, 0), CFrame.new(0, -0.54, 0))

	local mLShoulder = createMotor("LeftShoulder", upperTorso, leftUpperArm, CFrame.new(-0.88, 0.52, 0), CFrame.new(0, 0.54, 0))
	local mLElbow = createMotor("LeftElbow", leftUpperArm, leftLowerArm, CFrame.new(0, -0.56, 0), CFrame.new(0, 0.52, 0))
	local mLWrist = createMotor("LeftWrist", leftLowerArm, leftHand, CFrame.new(0, -0.56, 0), CFrame.new(0, 0.14, 0))

	local mRShoulder = createMotor("RightShoulder", upperTorso, rightUpperArm, CFrame.new(0.88, 0.52, 0), CFrame.new(0, 0.54, 0))
	local mRElbow = createMotor("RightElbow", rightUpperArm, rightLowerArm, CFrame.new(0, -0.56, 0), CFrame.new(0, 0.52, 0))
	local mRWrist = createMotor("RightWrist", rightLowerArm, rightHand, CFrame.new(0, -0.56, 0), CFrame.new(0, 0.14, 0))

	local mLHip = createMotor("LeftHip", lowerTorso, leftUpperLeg, CFrame.new(-0.38, -0.22, 0), CFrame.new(0, 0.68, 0))
	local mLKnee = createMotor("LeftKnee", leftUpperLeg, leftLowerLeg, CFrame.new(0, -0.74, 0), CFrame.new(0, 0.68, 0))
	local mLAnkle = createMotor("LeftAnkle", leftLowerLeg, leftFoot, CFrame.new(0, -0.70, 0), CFrame.new(0, 0.12, 0.14))

	local mRHip = createMotor("RightHip", lowerTorso, rightUpperLeg, CFrame.new(0.38, -0.22, 0), CFrame.new(0, 0.68, 0))
	local mRKnee = createMotor("RightKnee", rightUpperLeg, rightLowerLeg, CFrame.new(0, -0.74, 0), CFrame.new(0, 0.68, 0))
	local mRAnkle = createMotor("RightAnkle", rightLowerLeg, rightFoot, CFrame.new(0, -0.70, 0), CFrame.new(0, 0.12, 0.14))

	-- Paired BallSocketConstraints for physical ragdoll on launches/impacts
	createRagdollJoint("Waist", mWaist.Part0 :: BasePart, mWaist.Part1 :: BasePart, mWaist.C0, mWaist.C1, 35, 25)
	createRagdollJoint("Neck", mNeck.Part0 :: BasePart, mNeck.Part1 :: BasePart, mNeck.C0, mNeck.C1, 45, 35)
	createRagdollJoint("LeftShoulder", mLShoulder.Part0 :: BasePart, mLShoulder.Part1 :: BasePart, mLShoulder.C0, mLShoulder.C1, 85, 55)
	createRagdollJoint("LeftElbow", mLElbow.Part0 :: BasePart, mLElbow.Part1 :: BasePart, mLElbow.C0, mLElbow.C1, 75, 20)
	createRagdollJoint("LeftWrist", mLWrist.Part0 :: BasePart, mLWrist.Part1 :: BasePart, mLWrist.C0, mLWrist.C1, 40, 25)
	createRagdollJoint("RightShoulder", mRShoulder.Part0 :: BasePart, mRShoulder.Part1 :: BasePart, mRShoulder.C0, mRShoulder.C1, 85, 55)
	createRagdollJoint("RightElbow", mRElbow.Part0 :: BasePart, mRElbow.Part1 :: BasePart, mRElbow.C0, mRElbow.C1, 75, 20)
	createRagdollJoint("RightWrist", mRWrist.Part0 :: BasePart, mRWrist.Part1 :: BasePart, mRWrist.C0, mRWrist.C1, 40, 25)
	createRagdollJoint("LeftHip", mLHip.Part0 :: BasePart, mLHip.Part1 :: BasePart, mLHip.C0, mLHip.C1, 75, 35)
	createRagdollJoint("LeftKnee", mLKnee.Part0 :: BasePart, mLKnee.Part1 :: BasePart, mLKnee.C0, mLKnee.C1, 85, 15)
	createRagdollJoint("LeftAnkle", mLAnkle.Part0 :: BasePart, mLAnkle.Part1 :: BasePart, mLAnkle.C0, mLAnkle.C1, 35, 18)
	createRagdollJoint("RightHip", mRHip.Part0 :: BasePart, mRHip.Part1 :: BasePart, mRHip.C0, mRHip.C1, 75, 35)
	createRagdollJoint("RightKnee", mRKnee.Part0 :: BasePart, mRKnee.Part1 :: BasePart, mRKnee.C0, mRKnee.C1, 85, 15)
	createRagdollJoint("RightAnkle", mRAnkle.Part0 :: BasePart, mRAnkle.Part1 :: BasePart, mRAnkle.C0, mRAnkle.C1, 35, 18)

	createNoCollision(root, lowerTorso)
	createNoCollision(root, upperTorso)
	createNoCollision(root, leftUpperLeg)
	createNoCollision(root, rightUpperLeg)
	createNoCollision(leftUpperLeg, rightUpperLeg)
	createNoCollision(upperTorso, leftUpperLeg)
	createNoCollision(upperTorso, rightUpperLeg)

	local humanoid = Instance.new("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 2.65
	humanoid.WalkSpeed = 26
	humanoid.JumpPower = 48
	humanoid.UseJumpPower = true
	humanoid.AutoRotate = false
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = math.huge
	humanoid.Health = math.huge
	humanoid.DisplayDistanceType = if displayName then Enum.HumanoidDisplayDistanceType.Viewer else Enum.HumanoidDisplayDistanceType.None
	humanoid.DisplayName = displayName or name
	humanoid.Parent = model

	model.PrimaryPart = root
	model:SetAttribute("AnimState", "Idle")
	model:SetAttribute("AnimStartTime", 0)
	model:SetAttribute("AnimDir", 0)
	model:SetAttribute("IsSprinting", false)
	model:SetAttribute("IsGoalkeeper", isGoalkeeper)
	model:SetAttribute("IsRagdolled", false)
	model:SetAttribute("ChargeAlpha", 0)
	model:SetAttribute("CurveBias", 0)
	model:SetAttribute("MoveSpeed", 0)

	if isGoalkeeper then
		local gkAppearance = CharacterBuilder.pickRandomAppearance()
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.48, 1.20, 0.48), CFrame.new(0, 0.02, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.48, 1.20, 0.48), CFrame.new(0, 0.02, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(leftLowerArm, "LongSleeveL", Vector3.new(0.42, 0.88, 0.42), CFrame.new(0, 0.12, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(rightLowerArm, "LongSleeveR", Vector3.new(0.42, 0.88, 0.42), CFrame.new(0, 0.12, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(leftLowerLeg, "SockTrimL", Vector3.new(0.47, 0.18, 0.47), CFrame.new(0, 0.56, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(rightLowerLeg, "SockTrimR", Vector3.new(0.47, 0.18, 0.47), CFrame.new(0, 0.56, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		buildBootOnFoot(leftFoot, -1, kit.Boots, Color3.fromRGB(34, 38, 46), "bpat_solid")
		buildBootOnFoot(rightFoot, 1, kit.Boots, Color3.fromRGB(34, 38, 46), "bpat_solid")
		buildHairStyle(head, gkAppearance.HairStyle, gkAppearance.HairColor, kit.Skin, false)
		model:SetAttribute("HairStyle", gkAppearance.HairStyle)
	else
		local loadout: CosmeticsConfig.PlayerLoadout = if typeof(loadoutOrAppearance) == "table" and loadoutOrAppearance.SkinColor ~= nil
			then (loadoutOrAppearance :: CosmeticsConfig.PlayerLoadout)
			else CosmeticsConfig.cloneDefaultLoadout()
		CharacterBuilder.applyLoadout(model, loadout, teamSide or "Lobby")
	end

	return model
end

return CharacterBuilder
