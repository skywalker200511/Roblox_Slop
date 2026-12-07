--!strict
-- Live Teammate Shot Arc Preview (Client):
-- Renders a sleek, translucent 3D trajectory arc + target landing ring whenever
-- a teammate on your squad (Red or Blue) is charging a shot or pass, using the
-- exact shared ShotPhysics integrator. Strictly invisible to opponents and
-- automatically hidden in Lobby, Goal Replays, Celebrations, and Modals.
-- Also supports AI Bot teammates via optional character Arc* attributes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ShotPhysics = require(ReplicatedStorage.Shared.ShotPhysics)

local localPlayer = Players.LocalPlayer

local SEGMENTS = 18
local ARC_THICKNESS = 0.17
local PREVIEW_DURATION = (Config.Tracer and Config.Tracer.PreviewDuration or 0.76) * 1.18
local STALE_TIMEOUT = 0.40

-- Distinct teammate palette (easy to tell apart from your own shot line)
local COLOR_NORMAL = Color3.fromRGB(92, 226, 255) -- Crisp sky cyan
local COLOR_CURVE = Color3.fromRGB(118, 255, 198) -- Electric mint-aqua for curved passes/shots
local COLOR_POWER = Color3.fromRGB(255, 174, 54) -- Warm amber-gold for teammate Power Shots

type ArcState = {
	TargetOrigin: Vector3,
	TargetAimDir: Vector3,
	TargetCharge: number,
	CurveSign: number,
	IsPower: boolean,
	Speed: number,
	Team: string,
	LastUpdate: number,
	-- Smoothed render values for 60 FPS interpolation
	CurOrigin: Vector3,
	CurAimDir: Vector3,
	CurCharge: number,
	Initialized: boolean,
}

type ArcVisualPool = {
	Folder: Folder,
	Segments: { Part },
	OriginDot: Part,
	LandingRing: Part,
	Visible: boolean,
}

local existingFolder = Workspace:FindFirstChild("TeammateShotArcs")
if existingFolder then
	existingFolder:Destroy()
end

local rootFolder = Instance.new("Folder")
rootFolder.Name = "TeammateShotArcs"
rootFolder.Parent = Workspace

local teammateStates: { [string]: ArcState } = {}
local visualPools: { [string]: ArcVisualPool } = {}

local function makeVisualPool(key: string): ArcVisualPool
	local folder = Instance.new("Folder")
	folder.Name = "Arc_" .. key
	folder.Parent = rootFolder

	local segs: { Part } = table.create(SEGMENTS)
	for i = 1, SEGMENTS do
		local p = Instance.new("Part")
		p.Name = "Seg_" .. tostring(i)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = COLOR_NORMAL
		p.Transparency = 1
		p.Size = Vector3.new(ARC_THICKNESS, ARC_THICKNESS, 1)
		p.CFrame = CFrame.new(0, -200, 0)
		p.Parent = folder
		segs[i] = p
	end

	local originDot = Instance.new("Part")
	originDot.Name = "OriginGlow"
	originDot.Shape = Enum.PartType.Ball
	originDot.Anchored = true
	originDot.CanCollide = false
	originDot.CanQuery = false
	originDot.CanTouch = false
	originDot.CastShadow = false
	originDot.Material = Enum.Material.Neon
	originDot.Color = COLOR_NORMAL
	originDot.Transparency = 1
	originDot.Size = Vector3.new(0.55, 0.55, 0.55)
	originDot.CFrame = CFrame.new(0, -200, 0)
	originDot.Parent = folder

	local landingRing = Instance.new("Part")
	landingRing.Name = "EndRing"
	landingRing.Shape = Enum.PartType.Cylinder
	landingRing.Anchored = true
	landingRing.CanCollide = false
	landingRing.CanQuery = false
	landingRing.CanTouch = false
	landingRing.CastShadow = false
	landingRing.Material = Enum.Material.Neon
	landingRing.Color = COLOR_NORMAL
	landingRing.Transparency = 1
	landingRing.Size = Vector3.new(0.08, 2.2, 2.2)
	landingRing.CFrame = CFrame.new(0, -200, 0) * CFrame.Angles(0, 0, math.rad(90))
	landingRing.Parent = folder

	local pool: ArcVisualPool = {
		Folder = folder,
		Segments = segs,
		OriginDot = originDot,
		LandingRing = landingRing,
		Visible = false,
	}
	visualPools[key] = pool
	return pool
end

local function hidePool(pool: ArcVisualPool)
	if not pool.Visible then
		return
	end
	pool.Visible = false
	for _, seg in pool.Segments do
		seg.Transparency = 1
	end
	pool.OriginDot.Transparency = 1
	pool.LandingRing.Transparency = 1
end

local function destroyPool(key: string)
	local pool = visualPools[key]
	if pool then
		pool.Folder:Destroy()
		visualPools[key] = nil
	end
end

local function getLocalPitchTeam(): string?
	if localPlayer:GetAttribute("InLobby") == true then
		return nil
	end
	if
		localPlayer:GetAttribute("LockerRoomOpen") == true
		or localPlayer:GetAttribute("ShowpieceModalOpen") == true
	then
		return nil
	end
	if
		Workspace:GetAttribute("ReplayPlaying") == true
		or Workspace:GetAttribute("MatchFrozen") == true
		or Workspace:GetAttribute("GoalCelebrationActive") == true
	then
		return nil
	end
	local char = localPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if root and root.Position.Y >= 60 then
		return nil
	end
	local team = localPlayer:GetAttribute("TeamSide")
	if team == "Red" or team == "Blue" then
		return team
	end
	return nil
end

-- Subscribe to server teammate relay
task.spawn(function()
	local remotesFolder = ReplicatedStorage:WaitForChild("Remotes", 15)
	if not remotesFolder then
		return
	end
	local shotArcRemote = remotesFolder:WaitForChild("ShotArcSync", 15)
	if not shotArcRemote or not shotArcRemote:IsA("RemoteEvent") then
		return
	end

	shotArcRemote.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) ~= "table" or typeof(payload.userId) ~= "number" then
			return
		end
		if payload.userId == localPlayer.UserId then
			return
		end

		local key = "P_" .. tostring(payload.userId)
		if payload.active ~= true then
			teammateStates[key] = nil
			local pool = visualPools[key]
			if pool then
				hidePool(pool)
			end
			return
		end

		if typeof(payload.origin) ~= "Vector3" or typeof(payload.aimDir) ~= "Vector3" then
			return
		end

		local now = os.clock()
		local st = teammateStates[key]
		if not st then
			teammateStates[key] = {
				TargetOrigin = payload.origin,
				TargetAimDir = payload.aimDir.Unit,
				TargetCharge = math.clamp(payload.charge or 0.3, 0, 1),
				CurveSign = payload.curveSign or 0,
				IsPower = payload.isPower == true,
				Speed = payload.speed or 0,
				Team = if typeof(payload.team) == "string" then payload.team else "",
				LastUpdate = now,
				CurOrigin = payload.origin,
				CurAimDir = payload.aimDir.Unit,
				CurCharge = math.clamp(payload.charge or 0.3, 0, 1),
				Initialized = true,
			}
		else
			st.TargetOrigin = payload.origin
			st.TargetAimDir = payload.aimDir.Unit
			st.TargetCharge = math.clamp(payload.charge or 0.3, 0, 1)
			st.CurveSign = payload.curveSign or 0
			st.IsPower = payload.isPower == true
			st.Speed = payload.speed or 0
			st.Team = if typeof(payload.team) == "string" then payload.team else st.Team
			st.LastUpdate = now
		end
	end)
end)

-- Optional Bot teammate arc scanner (for Section 5 AI teammates)
local function scanBotTeammateArcs(localTeam: string, now: number)
	local botsFolder = Workspace:FindFirstChild("MatchBots")
	if not botsFolder then
		return
	end
	for _, botModel in botsFolder:GetChildren() do
		if not botModel:IsA("Model") then
			continue
		end
		local key = "B_" .. botModel.Name
		local botTeam = botModel:GetAttribute("TeamSide")
		local isActive = botModel:GetAttribute("ArcActive") == true
		if botTeam == localTeam and isActive then
			local origin = botModel:GetAttribute("ArcOrigin")
			local aimDir = botModel:GetAttribute("ArcAimDir")
			local charge = botModel:GetAttribute("ArcCharge")
			if typeof(origin) == "Vector3" and typeof(aimDir) == "Vector3" and aimDir.Magnitude > 0.01 then
				local st = teammateStates[key]
				local cVal = if typeof(charge) == "number" then math.clamp(charge, 0, 1) else 0.5
				local cSign = (botModel:GetAttribute("ArcCurveSign") :: number?) or 0
				local isPow = botModel:GetAttribute("ArcIsPower") == true
				local spd = (botModel:GetAttribute("MoveSpeed") :: number?) or 0
				if not st then
					teammateStates[key] = {
						TargetOrigin = origin,
						TargetAimDir = aimDir.Unit,
						TargetCharge = cVal,
						CurveSign = cSign,
						IsPower = isPow,
						Speed = spd,
						Team = localTeam,
						LastUpdate = now,
						CurOrigin = origin,
						CurAimDir = aimDir.Unit,
						CurCharge = cVal,
						Initialized = true,
					}
				else
					st.TargetOrigin = origin
					st.TargetAimDir = aimDir.Unit
					st.TargetCharge = cVal
					st.CurveSign = cSign
					st.IsPower = isPow
					st.Speed = spd
					st.Team = localTeam
					st.LastUpdate = now
				end
			end
		elseif teammateStates[key] then
			teammateStates[key] = nil
		end
	end
end

local function renderArc(pool: ArcVisualPool, st: ArcState, now: number)
	local shotKind = if st.IsPower
		then "PowerShot"
		elseif st.CurveSign ~= 0 then "CurveShot"
		else "NormalShot"

	local vel, spin = ShotPhysics.computeShot(st.CurAimDir, st.CurCharge, shotKind, st.CurveSign, st.Speed)
	local points = ShotPhysics.sampleTrajectory(st.CurOrigin, vel, spin, PREVIEW_DURATION, SEGMENTS)

	local arcColor = if st.IsPower
		then COLOR_POWER
		elseif st.CurveSign ~= 0 then COLOR_CURVE
		else COLOR_NORMAL

	local thickness = if st.IsPower then ARC_THICKNESS * 1.32 else ARC_THICKNESS
	local pulse = 0.04 * math.sin(now * 9.0)

	for i = 1, SEGMENTS do
		local p0 = points[i]
		local p1 = points[i + 1]
		local seg = pool.Segments[i]
		local delta = p1 - p0
		local len = delta.Magnitude

		if len > 0.05 then
			-- Slightly dashed look (0.78 gap ratio) so teammate arc reads cleanly alongside your own solid line
			local drawLen = len * 0.78
			local mid = (p0 + p1) * 0.5
			local frac = (i - 1) / math.max(SEGMENTS - 1, 1)
			seg.Size = Vector3.new(thickness, thickness, drawLen)
			seg.CFrame = CFrame.lookAt(mid, p1)
			seg.Color = arcColor
			seg.Transparency = math.clamp(0.36 + 0.54 * frac + pulse, 0.25, 0.94)
		else
			seg.Transparency = 1
		end
	end

	pool.OriginDot.CFrame = CFrame.new(st.CurOrigin)
	pool.OriginDot.Color = arcColor
	pool.OriginDot.Transparency = 0.34

	local endPt = points[#points]
	local ringDiam = 1.9 + 0.75 * st.CurCharge + 0.16 * math.sin(now * 8.0)
	pool.LandingRing.Size = Vector3.new(0.07, ringDiam, ringDiam)
	pool.LandingRing.CFrame = CFrame.new(endPt.X, 0.08, endPt.Z) * CFrame.Angles(0, 0, math.rad(90))
	pool.LandingRing.Color = arcColor
	pool.LandingRing.Transparency = 0.45

	pool.Visible = true
end

RunService.RenderStepped:Connect(function(dt: number)
	local localTeam = getLocalPitchTeam()
	if not localTeam then
		for _, pool in visualPools do
			hidePool(pool)
		end
		return
	end

	local now = os.clock()
	local clampedDt = math.clamp(dt, 1 / 240, 0.05)
	local smooth = 1 - math.exp(-22 * clampedDt)

	scanBotTeammateArcs(localTeam, now)

	for key, st in teammateStates do
		if (now - st.LastUpdate) > STALE_TIMEOUT or (st.Team ~= "" and st.Team ~= localTeam) then
			teammateStates[key] = nil
			local pool = visualPools[key]
			if pool then
				hidePool(pool)
			end
			continue
		end

		st.CurOrigin = st.CurOrigin:Lerp(st.TargetOrigin, smooth)
		local blendedAim = st.CurAimDir:Lerp(st.TargetAimDir, smooth)
		if blendedAim.Magnitude > 0.001 then
			st.CurAimDir = blendedAim.Unit
		end
		st.CurCharge += (st.TargetCharge - st.CurCharge) * smooth

		local pool = visualPools[key] or makeVisualPool(key)
		renderArc(pool, st, now)
	end

	-- Hide/prune pools for teammates no longer charging
	for key, pool in visualPools do
		if not teammateStates[key] then
			if pool.Visible then
				hidePool(pool)
			end
			-- Clean up disconnected players
			if key:sub(1, 2) == "P_" then
				local uid = tonumber(key:sub(3))
				if uid and not Players:GetPlayerByUserId(uid) then
					destroyPool(key)
				end
			end
		end
	end
end)
