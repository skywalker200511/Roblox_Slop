--!strict
-- Section 4B: Client-side Celebration VFX Controller.
-- Watches all player characters (on pitch and during Locker Room previews)
-- whenever AnimState == "Celebrate" and drives synchronized visual effects:
-- - cel_knee_slide (Common): Turf grass flecks & dust spray along the slide
-- - cel_shockwave_siuu (Legendary): Expanding ground shockwave ring + radial dust/gold pulse on landing (t = 0.78s)
-- - cel_firework_backflip (Legendary): Flip spark trail + golden firework starburst at apex (t = 0.52s)
-- - cel_crown_throne (Legendary): Materializing floating metallic gold crown + gentle gold confetti aura

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local CelebrationVFXController = {}
CelebrationVFXController.__index = CelebrationVFXController

type ActiveRing = {
	Part: Part,
	StartTime: number,
	Duration: number,
	StartDiameter: number,
	EndDiameter: number,
	StartThickness: number,
	EndThickness: number,
	BaseCFrame: CFrame,
	StartTrans: number,
}

type CharacterVFXState = {
	RunKey: string,
	CelebrationId: string,
	FiredPrimary: boolean,
	FiredSecondary: boolean,
	LastTickVfxAt: number,
	CrownModel: Model?,
	AuraHolder: Part?,
	FlipTrailHolder: Part?,
}

local function getFloorBaseY(rootPosY: number): number
	local lobbyFloorY = if Config.Lobby and Config.Lobby.Center then Config.Lobby.Center.Y else 120
	if rootPosY >= (lobbyFloorY - 20) then
		return lobbyFloorY
	end
	return 0
end

local function resolveCelebrationId(char: Model): string
	local previewCel = char:GetAttribute("PreviewCelebration") :: string?
	if typeof(previewCel) == "string" and previewCel ~= "" then
		return previewCel
	end
	local equippedCel = char:GetAttribute("Celebration") :: string?
	if typeof(equippedCel) == "string" and equippedCel ~= "" then
		return equippedCel
	end
	return "cel_default_hop"
end

local function makeVFXPart(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Color = color
	p.Material = material
	p.Reflectance = 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = cf
	p.Parent = parent
	return p
end

function CelebrationVFXController.new(cameraController: any?)
	local self = setmetatable({}, CelebrationVFXController)
	self.CameraController = cameraController
	self.LocalPlayer = Players.LocalPlayer

	local existing = Workspace:FindFirstChild("CelebrationVFX")
	if existing then
		existing:Destroy()
	end
	local container = Instance.new("Folder")
	container.Name = "CelebrationVFX"
	container.Parent = Workspace

	self.Container = container
	self.CharStates = {} :: { [Model]: CharacterVFXState }
	self.ActiveRings = {} :: { ActiveRing }
	return self
end

function CelebrationVFXController:_cleanupCharacter(char: Model)
	local st = self.CharStates[char]
	if not st then
		return
	end
	if st.CrownModel then
		st.CrownModel:Destroy()
		st.CrownModel = nil
	end
	if st.AuraHolder then
		st.AuraHolder:Destroy()
		st.AuraHolder = nil
	end
	if st.FlipTrailHolder then
		st.FlipTrailHolder:Destroy()
		st.FlipTrailHolder = nil
	end
	self.CharStates[char] = nil
end

function CelebrationVFXController:_spawnExpandingRing(
	cf: CFrame,
	color: Color3,
	startDiam: number,
	endDiam: number,
	startThick: number,
	endThick: number,
	duration: number,
	startTrans: number?
)
	local ring = makeVFXPart("ShockwaveRing", Vector3.new(startThick, startDiam, startDiam), cf, color, Enum.Material.SmoothPlastic, self.Container)
	ring.Shape = Enum.PartType.Cylinder
	ring.Transparency = startTrans or 0.25

	table.insert(self.ActiveRings, {
		Part = ring,
		StartTime = os.clock(),
		Duration = duration,
		StartDiameter = startDiam,
		EndDiameter = endDiam,
		StartThickness = startThick,
		EndThickness = endThick,
		BaseCFrame = cf,
		StartTrans = startTrans or 0.25,
	})
end

function CelebrationVFXController:_emitOneShotBurst(
	pos: Vector3,
	count: number,
	colorSeq: ColorSequence,
	sizeSeq: NumberSequence,
	speedRange: NumberRange,
	lifetimeRange: NumberRange,
	spreadAngle: Vector2,
	accel: Vector3,
	drag: number,
	lightEmission: number,
	emitDir: Enum.NormalId?
)
	local holder = makeVFXPart("VFXBurstAnchor", Vector3.new(0.2, 0.2, 0.2), CFrame.new(pos), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, self.Container)
	holder.Transparency = 1

	local pe = Instance.new("ParticleEmitter")
	pe.Enabled = false
	pe.Color = colorSeq
	pe.Size = sizeSeq
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.75, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Speed = speedRange
	pe.Lifetime = lifetimeRange
	pe.SpreadAngle = spreadAngle
	pe.Acceleration = accel
	pe.Drag = drag
	pe.LightInfluence = 0.35
	pe.LightEmission = lightEmission
	pe.EmissionDirection = emitDir or Enum.NormalId.Top
	pe.Parent = holder

	pe:Emit(count)

	task.delay(lifetimeRange.Max + 0.25, function()
		if holder.Parent then
			holder:Destroy()
		end
	end)
end

function CelebrationVFXController:_triggerShockwaveSiuu(char: Model, rootPos: Vector3, floorY: number)
	local groundPos = Vector3.new(rootPos.X, floorY + 0.14, rootPos.Z)
	local flatRingCF = CFrame.new(groundPos) * CFrame.Angles(0, 0, math.rad(90))

	-- Outer dust ring + inner golden pulse ring (matte, no blown-out neon)
	self:_spawnExpandingRing(flatRingCF, Color3.fromRGB(224, 218, 202), 2.6, 17.0, 0.24, 0.06, 0.56, 0.28)
	self:_spawnExpandingRing(
		CFrame.new(rootPos.X, floorY + 0.22, rootPos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(232, 184, 58),
		2.0,
		13.0,
		0.18,
		0.04,
		0.46,
		0.22
	)

	-- Radial turf/dust shockwave burst
	local isLobby = floorY >= 60
	local dustColor = if isLobby
		then ColorSequence.new(Color3.fromRGB(214, 218, 226), Color3.fromRGB(168, 174, 186))
		else ColorSequence.new(Color3.fromRGB(228, 222, 204), Color3.fromRGB(116, 168, 86))

	self:_emitOneShotBurst(
		Vector3.new(rootPos.X, floorY + 0.35, rootPos.Z),
		28,
		dustColor,
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(0.5, 1.35),
			NumberSequenceKeypoint.new(1, 0.30),
		}),
		NumberRange.new(12, 24),
		NumberRange.new(0.35, 0.65),
		Vector2.new(88, 18),
		Vector3.new(0, -14, 0),
		3.2,
		0.10,
		Enum.NormalId.Top
	)

	-- Golden ground sparks kicking upward
	self:_emitOneShotBurst(
		Vector3.new(rootPos.X, floorY + 0.40, rootPos.Z),
		20,
		ColorSequence.new(Color3.fromRGB(255, 228, 128), Color3.fromRGB(224, 164, 42)),
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22),
			NumberSequenceKeypoint.new(1, 0.04),
		}),
		NumberRange.new(10, 20),
		NumberRange.new(0.35, 0.70),
		Vector2.new(75, 40),
		Vector3.new(0, -22, 0),
		1.8,
		0.40,
		Enum.NormalId.Top
	)

	-- Subtle landing impact camera shake when local player lands the Siuu on the pitch
	if char == self.LocalPlayer.Character and self.CameraController and not isLobby then
		self.CameraController:triggerShake(0.24, 0.22)
	end
end

function CelebrationVFXController:_triggerFireworkApex(rootPos: Vector3, isSecondary: boolean)
	local burstPos = rootPos + Vector3.new(0, if isSecondary then 2.8 else 2.2, 0)

	if not isSecondary then
		self:_spawnExpandingRing(
			CFrame.new(burstPos) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(244, 204, 88),
			1.6,
			10.5,
			0.16,
			0.03,
			0.44,
			0.25
		)
	end

	local sparkColors = if isSecondary
		then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 244, 198)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(246, 178, 56)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(224, 96, 56)),
		})
		else ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 236, 148)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(236, 174, 48)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(214, 104, 110)),
		})

	self:_emitOneShotBurst(
		burstPos,
		if isSecondary then 24 else 40,
		sparkColors,
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22),
			NumberSequenceKeypoint.new(0.6, 0.14),
			NumberSequenceKeypoint.new(1, 0.02),
		}),
		NumberRange.new(if isSecondary then 7 else 11, if isSecondary then 15 else 21),
		NumberRange.new(0.45, 0.85),
		Vector2.new(180, 180),
		Vector3.new(0, -18, 0),
		2.2,
		0.45,
		Enum.NormalId.Top
	)
end

function CelebrationVFXController:_ensureFlipTrail(st: CharacterVFXState, rootPos: Vector3)
	if not st.FlipTrailHolder then
		local holder = makeVFXPart("BackflipSparkAnchor", Vector3.new(0.2, 0.2, 0.2), CFrame.new(rootPos), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, self.Container)
		holder.Transparency = 1
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "BackflipSparks"
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 224, 118), Color3.fromRGB(232, 134, 48))
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.16), NumberSequenceKeypoint.new(1, 0.02) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.28, 0.52)
		pe.Rate = 28
		pe.Speed = NumberRange.new(1.5, 4.0)
		pe.SpreadAngle = Vector2.new(60, 60)
		pe.Acceleration = Vector3.new(0, -8, 0)
		pe.LightEmission = 0.42
		pe.Parent = holder
		st.FlipTrailHolder = holder
	end
	if st.FlipTrailHolder then
		st.FlipTrailHolder.CFrame = CFrame.new(rootPos + Vector3.new(0, 1.2, 0))
	end
end

function CelebrationVFXController:_ensureCrownAndAura(st: CharacterVFXState, char: Model, rootPos: Vector3, elapsed: number)
	-- 1. Floating gold confetti & shimmer aura around the kneeling player
	if not st.AuraHolder then
		local holder = makeVFXPart("CrownAuraAnchor", Vector3.new(3.4, 0.2, 3.4), CFrame.new(rootPos + Vector3.new(0, 2.2, 0)), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, self.Container)
		holder.Transparency = 1

		local confetti = Instance.new("ParticleEmitter")
		confetti.Name = "GoldConfettiAura"
		confetti.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 232, 132)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(232, 184, 58)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(246, 240, 214)),
		})
		confetti.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.16),
			NumberSequenceKeypoint.new(0.6, 0.14),
			NumberSequenceKeypoint.new(1, 0.04),
		})
		confetti.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.8, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		confetti.Lifetime = NumberRange.new(0.9, 1.5)
		confetti.Rate = 22
		confetti.Speed = NumberRange.new(0.8, 2.4)
		confetti.SpreadAngle = Vector2.new(45, 45)
		confetti.Acceleration = Vector3.new(0, -2.4, 0)
		confetti.RotSpeed = NumberRange.new(-140, 140)
		confetti.Rotation = NumberRange.new(0, 360)
		confetti.LightInfluence = 0.35
		confetti.LightEmission = 0.32
		confetti.Parent = holder

		st.AuraHolder = holder
	end
	if st.AuraHolder then
		st.AuraHolder.CFrame = CFrame.new(rootPos + Vector3.new(0, 2.2, 0))
	end

	-- 2. Materializing 3D metallic gold crown floating gently above the head at t >= 0.56s
	if elapsed >= 0.56 then
		local head = char:FindFirstChild("Head") :: BasePart?
		local headPos = if head then head.Position else (rootPos + Vector3.new(0, 1.4, 0))

		if not st.CrownModel then
			local crownModel = Instance.new("Model")
			crownModel.Name = "ThroneFloatingCrown"
			crownModel.Parent = self.Container

			local gold = Color3.fromRGB(232, 184, 58)
			local gemRed = Config.Lobby.RedColor
			local gemBlue = Config.Lobby.BlueColor

			local basePivot = makeVFXPart("CrownBase", Vector3.new(0.18, 1.18, 1.18), CFrame.new(headPos) * CFrame.Angles(0, 0, math.rad(90)), gold, Enum.Material.Metal, crownModel)
			basePivot.Shape = Enum.PartType.Cylinder
			crownModel.PrimaryPart = basePivot

			-- 6 sculpted regal crown points around the band
			local pointCount = 6
			local radius = 0.52
			for i = 0, pointCount - 1 do
				local a = (i / pointCount) * math.pi * 2
				local px = math.sin(a) * radius
				local pz = -math.cos(a) * radius
				local pt = makeVFXPart(
					"CrownPoint_" .. tostring(i + 1),
					Vector3.new(0.16, 0.36, 0.12),
					CFrame.new(headPos + Vector3.new(px, 0.22, pz)) * CFrame.Angles(0, -a, 0),
					gold,
					Enum.Material.Metal,
					crownModel
				)
				local gem = makeVFXPart(
					"CrownGem_" .. tostring(i + 1),
					Vector3.new(0.08, 0.08, 0.08),
					CFrame.new(headPos + Vector3.new(px * 1.08, 0.10, pz * 1.08)),
					if i % 2 == 0 then gemRed else gemBlue,
					Enum.Material.SmoothPlastic,
					crownModel
				)
				gem.Shape = Enum.PartType.Ball
				local w1 = Instance.new("WeldConstraint")
				w1.Part0 = basePivot
				w1.Part1 = pt
				w1.Parent = pt
				local w2 = Instance.new("WeldConstraint")
				w2.Part0 = basePivot
				w2.Part1 = gem
				w2.Parent = gem
			end

			st.CrownModel = crownModel

			-- Subtle golden burst when the crown sets into place
			self:_emitOneShotBurst(
				headPos + Vector3.new(0, 0.9, 0),
				18,
				ColorSequence.new(Color3.fromRGB(255, 236, 148), gold),
				NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.16), NumberSequenceKeypoint.new(1, 0.02) }),
				NumberRange.new(3.5, 7.5),
				NumberRange.new(0.35, 0.65),
				Vector2.new(180, 180),
				Vector3.new(0, 1.5, 0),
				2.5,
				0.42,
				Enum.NormalId.Top
			)
		end

		if st.CrownModel then
			local bob = math.sin((elapsed - 0.56) * 3.8) * 0.10
			local spin = (elapsed - 0.56) * 1.1
			local crownPos = headPos + Vector3.new(0, 0.92 + bob, 0)
			st.CrownModel:PivotTo(CFrame.new(crownPos) * CFrame.Angles(0, spin, math.rad(90)))
		end
	end
end

function CelebrationVFXController:_updateRings(now: number)
	local i = 1
	while i <= #self.ActiveRings do
		local r = self.ActiveRings[i]
		local t = (now - r.StartTime) / math.max(r.Duration, 0.05)
		if t >= 1 or not r.Part.Parent then
			if r.Part.Parent then
				r.Part:Destroy()
			end
			table.remove(self.ActiveRings, i)
		else
			local ease = 1 - (1 - t) * (1 - t)
			local diam = r.StartDiameter + (r.EndDiameter - r.StartDiameter) * ease
			local thick = r.StartThickness + (r.EndThickness - r.StartThickness) * ease
			r.Part.Size = Vector3.new(thick, diam, diam)
			r.Part.CFrame = r.BaseCFrame
			r.Part.Transparency = r.StartTrans + (1 - r.StartTrans) * (t * t)
			i += 1
		end
	end
end

function CelebrationVFXController:update(_dt: number, timeNow: number)
	local now = os.clock()
	self:_updateRings(now)

	local seen: { [Model]: boolean } = {}

	for _, player in Players:GetPlayers() do
		local char = player.Character
		if not char or not char.Parent then
			continue
		end

		local animState = (char:GetAttribute("AnimState") :: string?) or "Idle"
		if animState ~= "Celebrate" then
			if self.CharStates[char] then
				self:_cleanupCharacter(char)
			end
			continue
		end

		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			continue
		end

		seen[char] = true
		local celId = resolveCelebrationId(char)
		local animStart = (char:GetAttribute("AnimStartTime") :: number?) or timeNow
		local runKey = string.format("%s_%.3f", celId, animStart)
		local elapsed = math.max(0, timeNow - animStart)
		local floorY = getFloorBaseY(root.Position.Y)

		local st = self.CharStates[char]
		if not st or st.RunKey ~= runKey then
			if st then
				self:_cleanupCharacter(char)
			end
			st = {
				RunKey = runKey,
				CelebrationId = celId,
				FiredPrimary = false,
				FiredSecondary = false,
				LastTickVfxAt = 0,
				CrownModel = nil,
				AuraHolder = nil,
				FlipTrailHolder = nil,
			}
			self.CharStates[char] = st
		end

		if celId == "cel_knee_slide" then
			if elapsed >= 0.22 and elapsed <= 1.65 and (now - st.LastTickVfxAt) >= 0.09 then
				st.LastTickVfxAt = now
				local isLobby = floorY >= 60
				local col = if isLobby
					then ColorSequence.new(Color3.fromRGB(204, 208, 216), Color3.fromRGB(164, 170, 182))
					else ColorSequence.new(Color3.fromRGB(96, 174, 78), Color3.fromRGB(164, 152, 118))
				self:_emitOneShotBurst(
					Vector3.new(root.Position.X, floorY + 0.22, root.Position.Z),
					7,
					col,
					NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.24), NumberSequenceKeypoint.new(1, 0.06) }),
					NumberRange.new(5, 11),
					NumberRange.new(0.28, 0.52),
					Vector2.new(65, 45),
					Vector3.new(0, -28, 0),
					2.0,
					0.05,
					Enum.NormalId.Top
				)
			end
		elseif celId == "cel_shockwave_siuu" then
			if not st.FiredPrimary and elapsed >= 0.78 then
				st.FiredPrimary = true
				self:_triggerShockwaveSiuu(char, root.Position, floorY)
			end
		elseif celId == "cel_firework_backflip" then
			if elapsed >= 0.20 and elapsed <= 0.90 then
				self:_ensureFlipTrail(st, root.Position)
			elseif st.FlipTrailHolder then
				st.FlipTrailHolder:Destroy()
				st.FlipTrailHolder = nil
			end

			if not st.FiredPrimary and elapsed >= 0.52 then
				st.FiredPrimary = true
				self:_triggerFireworkApex(root.Position, false)
			end
			if not st.FiredSecondary and elapsed >= 0.66 then
				st.FiredSecondary = true
				self:_triggerFireworkApex(root.Position, true)
			end
		elseif celId == "cel_crown_throne" then
			if elapsed >= 0.30 then
				self:_ensureCrownAndAura(st, char, root.Position, elapsed)
			end
		end
	end

	for char in self.CharStates do
		if not seen[char] or not char.Parent then
			self:_cleanupCharacter(char)
		end
	end
end

return CelebrationVFXController
