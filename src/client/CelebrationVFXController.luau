--!strict
-- Section 6: Minimal Cozy Client-Side Celebration VFX Controller:
-- Keeps charming, understated celebration accents while removing loud sparks,
-- heavy shockwaves, and bright neon bursts:
-- - cel_knee_slide: light turf dust puffs along the slide
-- - cel_shockwave_siuu: single soft matte cream dust ring + gentle puff on landing
-- - cel_firework_backflip: subtle pastel butter/cream mini-sparkle pop at apex
-- - cel_crown_throne: floating metallic gold crown + quiet pastel flutter aura.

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
	ring.Transparency = startTrans or 0.50

	table.insert(self.ActiveRings, {
		Part = ring,
		StartTime = os.clock(),
		Duration = duration,
		StartDiameter = startDiam,
		EndDiameter = endDiam,
		StartThickness = startThick,
		EndThickness = endThick,
		BaseCFrame = cf,
		StartTrans = startTrans or 0.50,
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
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.75, 0.62),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Speed = speedRange
	pe.Lifetime = lifetimeRange
	pe.SpreadAngle = spreadAngle
	pe.Acceleration = accel
	pe.Drag = drag
	pe.LightInfluence = 0.65
	pe.LightEmission = math.min(lightEmission, 0.18)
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
	local groundPos = Vector3.new(rootPos.X, floorY + 0.10, rootPos.Z)
	local flatRingCF = CFrame.new(groundPos) * CFrame.Angles(0, 0, math.rad(90))

	-- Single soft matte cream dust ring
	self:_spawnExpandingRing(flatRingCF, Color3.fromRGB(242, 236, 222), 2.2, 10.5, 0.12, 0.04, 0.48, 0.50)

	local isLobby = floorY >= 60
	local dustColor = if isLobby
		then ColorSequence.new(Color3.fromRGB(224, 222, 214), Color3.fromRGB(192, 190, 184))
		else ColorSequence.new(Color3.fromRGB(238, 232, 216), Color3.fromRGB(154, 196, 134))

	self:_emitOneShotBurst(
		Vector3.new(rootPos.X, floorY + 0.30, rootPos.Z),
		10,
		dustColor,
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.36),
			NumberSequenceKeypoint.new(0.5, 0.72),
			NumberSequenceKeypoint.new(1, 0.18),
		}),
		NumberRange.new(6, 13),
		NumberRange.new(0.32, 0.54),
		Vector2.new(82, 16),
		Vector3.new(0, -10, 0),
		3.6,
		0.0,
		Enum.NormalId.Top
	)

	self:_emitOneShotBurst(
		Vector3.new(rootPos.X, floorY + 0.35, rootPos.Z),
		6,
		ColorSequence.new(Color3.fromRGB(252, 236, 174), Color3.fromRGB(242, 206, 112)),
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.16),
			NumberSequenceKeypoint.new(1, 0.03),
		}),
		NumberRange.new(6, 11),
		NumberRange.new(0.30, 0.52),
		Vector2.new(70, 35),
		Vector3.new(0, -16, 0),
		2.2,
		0.12,
		Enum.NormalId.Top
	)

	if char == self.LocalPlayer.Character and self.CameraController and not isLobby then
		self.CameraController:triggerShake(0.10, 0.16)
	end
end

function CelebrationVFXController:_triggerFireworkApex(rootPos: Vector3, isSecondary: boolean)
	local burstPos = rootPos + Vector3.new(0, if isSecondary then 2.6 else 2.2, 0)

	local sparkColors = if isSecondary
		then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 248, 224)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(244, 208, 118)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(234, 146, 132)),
		})
		else ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 246, 214)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(242, 202, 110)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 212, 238)),
		})

	self:_emitOneShotBurst(
		burstPos,
		if isSecondary then 8 else 12,
		sparkColors,
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.16),
			NumberSequenceKeypoint.new(0.6, 0.10),
			NumberSequenceKeypoint.new(1, 0.02),
		}),
		NumberRange.new(if isSecondary then 5 else 7, if isSecondary then 10 else 13),
		NumberRange.new(0.36, 0.65),
		Vector2.new(180, 180),
		Vector3.new(0, -14, 0),
		2.6,
		0.16,
		Enum.NormalId.Top
	)
end

function CelebrationVFXController:_ensureFlipTrail(st: CharacterVFXState, rootPos: Vector3)
	if not st.FlipTrailHolder then
		local holder = makeVFXPart("BackflipSparkAnchor", Vector3.new(0.2, 0.2, 0.2), CFrame.new(rootPos), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, self.Container)
		holder.Transparency = 1
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "BackflipSparks"
		pe.Color = ColorSequence.new(Color3.fromRGB(252, 240, 186), Color3.fromRGB(242, 198, 122))
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(1, 0.02) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.42), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.22, 0.38)
		pe.Rate = 10
		pe.Speed = NumberRange.new(1.0, 2.8)
		pe.SpreadAngle = Vector2.new(50, 50)
		pe.Acceleration = Vector3.new(0, -6, 0)
		pe.LightEmission = 0.14
		pe.Parent = holder
		st.FlipTrailHolder = holder
	end
	if st.FlipTrailHolder then
		st.FlipTrailHolder.CFrame = CFrame.new(rootPos + Vector3.new(0, 1.2, 0))
	end
end

function CelebrationVFXController:_ensureCrownAndAura(st: CharacterVFXState, char: Model, rootPos: Vector3, elapsed: number)
	if not st.AuraHolder then
		local holder = makeVFXPart("CrownAuraAnchor", Vector3.new(3.2, 0.2, 3.2), CFrame.new(rootPos + Vector3.new(0, 2.2, 0)), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, self.Container)
		holder.Transparency = 1

		local confetti = Instance.new("ParticleEmitter")
		confetti.Name = "GoldConfettiAura"
		confetti.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(252, 240, 186)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(242, 206, 112)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(252, 248, 236)),
		})
		confetti.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.12),
			NumberSequenceKeypoint.new(0.6, 0.10),
			NumberSequenceKeypoint.new(1, 0.03),
		})
		confetti.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.8, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		confetti.Lifetime = NumberRange.new(0.8, 1.3)
		confetti.Rate = 8
		confetti.Speed = NumberRange.new(0.6, 1.6)
		confetti.SpreadAngle = Vector2.new(40, 40)
		confetti.Acceleration = Vector3.new(0, -1.8, 0)
		confetti.RotSpeed = NumberRange.new(-90, 90)
		confetti.Rotation = NumberRange.new(0, 360)
		confetti.LightInfluence = 0.65
		confetti.LightEmission = 0.10
		confetti.Parent = holder

		st.AuraHolder = holder
	end
	if st.AuraHolder then
		st.AuraHolder.CFrame = CFrame.new(rootPos + Vector3.new(0, 2.2, 0))
	end

	if elapsed >= 0.56 then
		local head = char:FindFirstChild("Head") :: BasePart?
		local headPos = if head then head.Position else (rootPos + Vector3.new(0, 1.4, 0))

		if not st.CrownModel then
			local crownModel = Instance.new("Model")
			crownModel.Name = "ThroneFloatingCrown"
			crownModel.Parent = self.Container

			local gold = Color3.fromRGB(242, 198, 88)
			local gemRed = Color3.fromRGB(234, 114, 106)
			local gemBlue = Color3.fromRGB(102, 176, 232)

			local basePivot = makeVFXPart("CrownBase", Vector3.new(0.18, 1.18, 1.18), CFrame.new(headPos) * CFrame.Angles(0, 0, math.rad(90)), gold, Enum.Material.SmoothPlastic, crownModel)
			basePivot.Shape = Enum.PartType.Cylinder
			crownModel.PrimaryPart = basePivot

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
					Enum.Material.SmoothPlastic,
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

			self:_emitOneShotBurst(
				headPos + Vector3.new(0, 0.9, 0),
				6,
				ColorSequence.new(Color3.fromRGB(255, 246, 206), gold),
				NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(1, 0.02) }),
				NumberRange.new(2.5, 5.0),
				NumberRange.new(0.30, 0.50),
				Vector2.new(180, 180),
				Vector3.new(0, 1.0, 0),
				2.8,
				0.12,
				Enum.NormalId.Top
			)
		end

		if st.CrownModel then
			local bob = math.sin((elapsed - 0.56) * 3.2) * 0.08
			local spin = (elapsed - 0.56) * 0.9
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

	local replayPlaying = workspace:GetAttribute("ReplayPlaying") == true
	local seen: { [Model]: boolean } = {}

	for _, player in Players:GetPlayers() do
		local char = player.Character
		if not char or not char.Parent then
			continue
		end

		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			continue
		end

		if replayPlaying and root.Position.Y < 60 then
			if self.CharStates[char] then
				self:_cleanupCharacter(char)
			end
			continue
		end

		local animState = (char:GetAttribute("AnimState") :: string?) or "Idle"
		if animState ~= "Celebrate" then
			if self.CharStates[char] then
				self:_cleanupCharacter(char)
			end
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
			if elapsed >= 0.22 and elapsed <= 1.65 and (now - st.LastTickVfxAt) >= 0.13 then
				st.LastTickVfxAt = now
				local isLobby = floorY >= 60
				local col = if isLobby
					then ColorSequence.new(Color3.fromRGB(224, 222, 214), Color3.fromRGB(196, 194, 186))
					else ColorSequence.new(Color3.fromRGB(142, 194, 128), Color3.fromRGB(224, 214, 188))
				self:_emitOneShotBurst(
					Vector3.new(root.Position.X, floorY + 0.20, root.Position.Z),
					3,
					col,
					NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0.05) }),
					NumberRange.new(3, 7),
					NumberRange.new(0.24, 0.42),
					Vector2.new(55, 35),
					Vector3.new(0, -20, 0),
					2.4,
					0.0,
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
