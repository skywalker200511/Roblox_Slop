--!strict
-- Builds a coherent, lean ~6.8-stud athletic footballer rig with securely
-- seated shoulder, hip, elbow, knee, and neck joints, PBR Fabric jerseys,
-- Leather boots/gloves, high-res 512x512 jersey numbers, and sculpted
-- per-player procedural hairstyles (Mohawk, Fade, Braids, Bald, CurlyTop,
-- BuzzCut, Spiky, Afro) with randomized natural/footballer hair colors.

local PhysicsService = game:GetService("PhysicsService")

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

CharacterBuilder.HAIR_STYLES = {
	"Mohawk",
	"Fade",
	"Braids",
	"Bald",
	"CurlyTop",
	"BuzzCut",
	"Spiky",
	"Afro",
}

CharacterBuilder.HAIR_COLORS = {
	Color3.fromRGB(24, 22, 22), -- Jet black
	Color3.fromRGB(46, 34, 26), -- Dark espresso
	Color3.fromRGB(78, 52, 34), -- Chestnut brown
	Color3.fromRGB(112, 78, 48), -- Warm medium brown
	Color3.fromRGB(172, 136, 78), -- Dirty blonde
	Color3.fromRGB(218, 194, 128), -- Bleached footballer blonde
	Color3.fromRGB(122, 54, 34), -- Auburn
}

local hairRng = Random.new()

function CharacterBuilder.pickRandomAppearance(): Appearance
	local styles = CharacterBuilder.HAIR_STYLES
	local colors = CharacterBuilder.HAIR_COLORS
	return {
		HairStyle = styles[hairRng:NextInteger(1, #styles)],
		HairColor = colors[hairRng:NextInteger(1, #colors)],
	}
end

local PLAYER_KIT: KitColors = {
	Jersey = Color3.fromRGB(98, 158, 224), -- Soft light sky-blue matching Config.Lobby.BlueColor
	JerseyAccent = Color3.fromRGB(246, 248, 255),
	Shorts = Color3.fromRGB(24, 34, 54),
	Socks = Color3.fromRGB(246, 248, 255),
	Skin = Color3.fromRGB(218, 174, 138),
	Hair = Color3.fromRGB(34, 28, 24),
	Boots = Color3.fromRGB(245, 118, 28),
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
	material: Enum.Material?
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

-- Sculpted procedural hairstyles anchored cleanly to the (1.10 x 1.20 x 1.12)
-- ellipsoid head, keeping the face & eyes (-Z, Y=0.06) completely unobstructed.
local function buildHairStyle(head: BasePart, style: string, hairColor: Color3, skinColor: Color3)
	-- Subtle eyebrows matched to hair color so every style (including Bald) reads expressively
	local browColor = hairColor:Lerp(Color3.fromRGB(28, 24, 22), 0.35)
	weldVisual(head, "LeftBrow", Vector3.new(0.20, 0.055, 0.08), CFrame.new(-0.23, 0.205, -0.495) * CFrame.Angles(0, math.rad(14), math.rad(-5)), browColor)
	weldVisual(head, "RightBrow", Vector3.new(0.20, 0.055, 0.08), CFrame.new(0.23, 0.205, -0.495) * CFrame.Angles(0, math.rad(-14), math.rad(5)), browColor)

	if style == "Bald" then
		return
	end

	local fadeColor = hairColor:Lerp(skinColor, 0.42)
	local bandColor = Color3.fromRGB(214, 178, 68)

	if style == "BuzzCut" then
		weldVisual(head, "HairBuzzCrown", Vector3.new(1.12, 0.80, 1.06), CFrame.new(0, 0.23, 0.07), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
		weldVisual(head, "HairBuzzBack", Vector3.new(0.98, 0.72, 0.70), CFrame.new(0, -0.02, 0.25), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
	elseif style == "Fade" then
		-- Skin-blended tapered lower crown + crisp fuller top crop
		weldVisual(head, "HairFadeLower", Vector3.new(1.10, 0.66, 1.04), CFrame.new(0, 0.27, 0.08), fadeColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
		weldVisual(head, "HairFadeTop", Vector3.new(0.92, 0.42, 0.96), CFrame.new(0, 0.50, -0.02) * CFrame.Angles(math.rad(6), 0, 0), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
		weldVisual(head, "HairFadeFront", Vector3.new(0.76, 0.24, 0.42), CFrame.new(0, 0.56, -0.33) * CFrame.Angles(math.rad(16), 0, 0), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
		weldVisual(head, "HairFadeBack", Vector3.new(0.86, 0.44, 0.54), CFrame.new(0, 0.34, 0.30), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
	elseif style == "Mohawk" then
		-- Tapered central crest running cleanly from forehead over the crown down to the nape
		weldVisual(head, "HairMohawkBase", Vector3.new(0.32, 0.72, 1.08), CFrame.new(0, 0.28, 0.06), fadeColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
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
				hairColor,
				nil,
				Enum.MeshType.Head,
				Enum.Material.Fabric
			)
		end
	elseif style == "Braids" then
		-- Snug scalp base + 5 top-to-back cornrow braids + 2 side braids with end bands
		weldVisual(head, "HairBraidBase", Vector3.new(1.12, 0.74, 1.06), CFrame.new(0, 0.24, 0.06), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)

		local topLanes = { -0.34, -0.17, 0.0, 0.17, 0.34 }
		for idx, xOff in topLanes do
			local dropY = 0.06 * (1 - math.abs(xOff) / 0.42)
			-- Top cornrow ridge sweeping back over the crown
			weldVisual(
				head,
				"HairCornrow_" .. tostring(idx),
				Vector3.new(0.15, 0.92, 0.15),
				CFrame.new(xOff, 0.53 + dropY, 0.04) * CFrame.Angles(math.rad(86), 0, math.rad(-xOff * 28)),
				hairColor,
				nil,
				Enum.MeshType.Head,
				Enum.Material.Fabric
			)
			-- Hanging braid tail down the back of the head (clears collar cleanly)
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
				Enum.Material.Fabric
			)
			-- Subtle gold tie band near the tip of each braid
			weldVisual(
				head,
				"HairBraidBand_" .. tostring(idx),
				Vector3.new(0.16, 0.06, 0.16),
				CFrame.new(xOff * 1.16, tailY - 0.30, tailZ + 0.08) * CFrame.Angles(math.rad(14), 0, math.rad(xOff * 24)),
				bandColor,
				nil,
				Enum.MeshType.Head,
				Enum.Material.SmoothPlastic
			)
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
				Enum.Material.Fabric
			)
		end
	elseif style == "CurlyTop" then
		-- Tapered fade sides + fluffy sculpted cluster of curls on top & browline
		weldVisual(head, "HairCurlyFade", Vector3.new(1.09, 0.64, 1.04), CFrame.new(0, 0.26, 0.08), fadeColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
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
			weldVisual(head, "HairCurl_" .. tostring(idx), c.Size, CFrame.new(c.Pos), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
		end
	elseif style == "Spiky" then
		-- Snug base cap + dynamic swept-up arcade footballer spikes
		weldVisual(head, "HairSpikyBase", Vector3.new(1.12, 0.74, 1.06), CFrame.new(0, 0.24, 0.07), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
		weldVisual(head, "HairSpikyBack", Vector3.new(0.98, 0.66, 0.68), CFrame.new(0, 0.02, 0.26), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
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
				Enum.Material.Fabric
			)
		end
	elseif style == "Afro" then
		-- Textured compact athletic afro framing the crown, sides, and back (face clear)
		weldVisual(head, "HairAfroMain", Vector3.new(1.42, 1.04, 1.34), CFrame.new(0, 0.40, 0.12), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
		local puffs = {
			{ Size = Vector3.new(0.66, 0.58, 0.64), Pos = Vector3.new(-0.46, 0.46, 0.06) },
			{ Size = Vector3.new(0.66, 0.58, 0.64), Pos = Vector3.new(0.46, 0.46, 0.06) },
			{ Size = Vector3.new(0.72, 0.54, 0.66), Pos = Vector3.new(0.00, 0.72, 0.06) },
			{ Size = Vector3.new(0.68, 0.62, 0.62), Pos = Vector3.new(0.00, 0.24, 0.44) },
			{ Size = Vector3.new(0.58, 0.52, 0.54), Pos = Vector3.new(-0.34, 0.28, 0.36) },
			{ Size = Vector3.new(0.58, 0.52, 0.54), Pos = Vector3.new(0.34, 0.28, 0.36) },
		}
		for idx, pf in puffs do
			weldVisual(head, "HairAfroPuff_" .. tostring(idx), pf.Size, CFrame.new(pf.Pos), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
		end
	else
		-- Clean default fallback crop
		weldVisual(head, "HairDefaultCrop", Vector3.new(1.12, 0.78, 1.06), CFrame.new(0, 0.25, 0.07), hairColor, nil, Enum.MeshType.Sphere, Enum.Material.Fabric)
	end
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

function CharacterBuilder.createRig(
	name: string,
	isGoalkeeper: boolean,
	spawnCF: CFrame,
	displayName: string?,
	appearance: Appearance?
): Model
	ensureCollisionGroups()
	local kit = if isGoalkeeper then GK_KIT else PLAYER_KIT
	local chosenAppearance = appearance or CharacterBuilder.pickRandomAppearance()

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

	local leftUpperArm = makeBodyPart("LeftUpperArm", Vector3.new(0.44, 1.28, 0.44), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local leftLowerArm = makeBodyPart("LeftLowerArm", Vector3.new(0.39, 1.22, 0.39), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local rightUpperArm = makeBodyPart("RightUpperArm", Vector3.new(0.44, 1.28, 0.44), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local rightLowerArm = makeBodyPart("RightLowerArm", Vector3.new(0.39, 1.22, 0.39), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))

	local leftUpperLeg = makeBodyPart("LeftUpperLeg", Vector3.new(0.55, 1.64, 0.55), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local leftLowerLeg = makeBodyPart("LeftLowerLeg", Vector3.new(0.46, 1.58, 0.46), kit.Socks, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1), Enum.Material.Fabric)
	local rightUpperLeg = makeBodyPart("RightUpperLeg", Vector3.new(0.55, 1.64, 0.55), kit.Skin, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1))
	local rightLowerLeg = makeBodyPart("RightLowerLeg", Vector3.new(0.46, 1.58, 0.46), kit.Socks, model, false, Enum.MeshType.Head, Vector3.new(1, 1.05, 1), Enum.Material.Fabric)

	weldVisual(upperTorso, "NeckColumn", Vector3.new(0.48, 0.42, 0.48), CFrame.new(0, 0.80, 0), kit.Skin, nil, Enum.MeshType.Head)
	weldVisual(upperTorso, "Collar", Vector3.new(0.74, 0.18, 0.74), CFrame.new(0, 0.74, 0), kit.JerseyAccent, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	weldVisual(lowerTorso, "WaistBridge", Vector3.new(1.52, 0.36, 0.86), CFrame.new(0, 0.36, 0), kit.Jersey, nil, nil, Enum.Material.Fabric)

	weldVisual(upperTorso, "ShoulderSocketL", Vector3.new(0.54, 0.54, 0.54), CFrame.new(-0.82, 0.52, 0), kit.Jersey, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(upperTorso, "ShoulderSocketR", Vector3.new(0.54, 0.54, 0.54), CFrame.new(0.82, 0.52, 0), kit.Jersey, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(leftUpperArm, "ShoulderCapL", Vector3.new(0.52, 0.52, 0.52), CFrame.new(0, 0.54, 0), kit.Jersey, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(rightUpperArm, "ShoulderCapR", Vector3.new(0.52, 0.52, 0.52), CFrame.new(0, 0.54, 0), kit.Jersey, Enum.PartType.Ball, nil, Enum.Material.Fabric)

	weldVisual(lowerTorso, "HipSocketL", Vector3.new(0.62, 0.62, 0.62), CFrame.new(-0.38, -0.22, 0), kit.Shorts, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(lowerTorso, "HipSocketR", Vector3.new(0.62, 0.62, 0.62), CFrame.new(0.38, -0.22, 0), kit.Shorts, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(leftUpperLeg, "HipCapL", Vector3.new(0.60, 0.60, 0.60), CFrame.new(0, 0.68, 0), kit.Shorts, Enum.PartType.Ball, nil, Enum.Material.Fabric)
	weldVisual(rightUpperLeg, "HipCapR", Vector3.new(0.60, 0.60, 0.60), CFrame.new(0, 0.68, 0), kit.Shorts, Enum.PartType.Ball, nil, Enum.Material.Fabric)

	weldVisual(leftUpperArm, "ElbowCapL", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, -0.56, 0), if isGoalkeeper then kit.Jersey else kit.Skin, Enum.PartType.Ball)
	weldVisual(rightUpperArm, "ElbowCapR", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, -0.56, 0), if isGoalkeeper then kit.Jersey else kit.Skin, Enum.PartType.Ball)
	weldVisual(leftUpperLeg, "KneeCapL", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, -0.74, 0), kit.Skin, Enum.PartType.Ball)
	weldVisual(rightUpperLeg, "KneeCapR", Vector3.new(0.50, 0.50, 0.50), CFrame.new(0, -0.74, 0), kit.Skin, Enum.PartType.Ball)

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

	if isGoalkeeper then
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.48, 1.24, 0.48), CFrame.new(0, 0, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.48, 1.24, 0.48), CFrame.new(0, 0, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(leftLowerArm, "LongSleeveL", Vector3.new(0.43, 0.90, 0.43), CFrame.new(0, 0.14, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(rightLowerArm, "LongSleeveR", Vector3.new(0.43, 0.90, 0.43), CFrame.new(0, 0.14, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	else
		weldVisual(leftUpperArm, "SleeveL", Vector3.new(0.49, 0.62, 0.49), CFrame.new(0, 0.30, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
		weldVisual(rightUpperArm, "SleeveR", Vector3.new(0.49, 0.62, 0.49), CFrame.new(0, 0.30, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	end

	local handSize = if kit.Gloves then Vector3.new(0.48, 0.50, 0.50) else Vector3.new(0.35, 0.37, 0.37)
	local handColor = kit.Gloves or kit.Skin
	local handMat = if kit.Gloves then Enum.Material.Leather else Enum.Material.SmoothPlastic
	weldVisual(leftLowerArm, "LeftHand", handSize, CFrame.new(0, -0.62, 0), handColor, Enum.PartType.Ball, nil, handMat)
	weldVisual(rightLowerArm, "RightHand", handSize, CFrame.new(0, -0.62, 0), handColor, Enum.PartType.Ball, nil, handMat)

	weldVisual(leftUpperLeg, "ShortLegL", Vector3.new(0.62, 0.94, 0.62), CFrame.new(0, 0.34, 0), kit.Shorts, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	weldVisual(rightUpperLeg, "ShortLegR", Vector3.new(0.62, 0.94, 0.62), CFrame.new(0, 0.34, 0), kit.Shorts, nil, Enum.MeshType.Head, Enum.Material.Fabric)

	weldVisual(leftLowerLeg, "SockTrimL", Vector3.new(0.49, 0.18, 0.49), CFrame.new(0, 0.62, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	weldVisual(rightLowerLeg, "SockTrimR", Vector3.new(0.49, 0.18, 0.49), CFrame.new(0, 0.62, 0), kit.Jersey, nil, Enum.MeshType.Head, Enum.Material.Fabric)
	weldVisual(leftLowerLeg, "LeftBoot", Vector3.new(0.48, 0.36, 0.92), CFrame.new(0, -0.68, -0.18), kit.Boots, nil, Enum.MeshType.Sphere, Enum.Material.Leather)
	weldVisual(rightLowerLeg, "RightBoot", Vector3.new(0.48, 0.36, 0.92), CFrame.new(0, -0.68, -0.18), kit.Boots, nil, Enum.MeshType.Sphere, Enum.Material.Leather)

	-- Eyes + sculpted per-player hairstyle
	weldVisual(head, "LeftEye", Vector3.new(0.15, 0.19, 0.11), CFrame.new(-0.23, 0.06, -0.52), Color3.fromRGB(22, 26, 34), Enum.PartType.Ball)
	weldVisual(head, "RightEye", Vector3.new(0.15, 0.19, 0.11), CFrame.new(0.23, 0.06, -0.52), Color3.fromRGB(22, 26, 34), Enum.PartType.Ball)
	buildHairStyle(head, chosenAppearance.HairStyle, chosenAppearance.HairColor, kit.Skin)

	createMotor("RootJoint", root, lowerTorso, CFrame.new(0, -0.22, 0), CFrame.new(0, 0, 0))
	createMotor("Waist", lowerTorso, upperTorso, CFrame.new(0, 0.34, 0), CFrame.new(0, -0.70, 0))
	createMotor("Neck", upperTorso, head, CFrame.new(0, 0.78, 0), CFrame.new(0, -0.54, 0))

	createMotor("LeftShoulder", upperTorso, leftUpperArm, CFrame.new(-0.88, 0.52, 0), CFrame.new(0, 0.54, 0))
	createMotor("LeftElbow", leftUpperArm, leftLowerArm, CFrame.new(0, -0.56, 0), CFrame.new(0, 0.52, 0))
	createMotor("RightShoulder", upperTorso, rightUpperArm, CFrame.new(0.88, 0.52, 0), CFrame.new(0, 0.54, 0))
	createMotor("RightElbow", rightUpperArm, rightLowerArm, CFrame.new(0, -0.56, 0), CFrame.new(0, 0.52, 0))

	createMotor("LeftHip", lowerTorso, leftUpperLeg, CFrame.new(-0.38, -0.22, 0), CFrame.new(0, 0.68, 0))
	createMotor("LeftKnee", leftUpperLeg, leftLowerLeg, CFrame.new(0, -0.74, 0), CFrame.new(0, 0.68, 0))
	createMotor("RightHip", lowerTorso, rightUpperLeg, CFrame.new(0.38, -0.22, 0), CFrame.new(0, 0.68, 0))
	createMotor("RightKnee", rightUpperLeg, rightLowerLeg, CFrame.new(0, -0.74, 0), CFrame.new(0, 0.68, 0))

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
	model:SetAttribute("ChargeAlpha", 0)
	model:SetAttribute("CurveBias", 0)
	model:SetAttribute("MoveSpeed", 0)
	model:SetAttribute("HairStyle", chosenAppearance.HairStyle)

	return model
end

return CharacterBuilder
