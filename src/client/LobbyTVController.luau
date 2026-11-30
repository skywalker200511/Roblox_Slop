--!strict
-- Task 4 (Client): Live 3D Ongoing Match Broadcast Feed for the Lobby TV.
-- Attaches a PlayerGui SurfaceGui (Adornee = LobbyDressingRoom.MatchTV.TVScreen)
-- with a live 3D ViewportFrame rendering the stadium pitch, both goals, the real
-- Football, Goalkeeper, OpponentDummy, and all on-pitch Red/Blue players synced
-- in real time, framed by a smooth Premier-League-style broadcast camera and
-- live scorebug / lineup ticker / GOAL! flash overlay.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local LobbyTVController = {}
LobbyTVController.__index = LobbyTVController

type ProxyRig = {
	Model: Model,
	Torso: Part,
	Head: Part,
	LeftLeg: Part,
	RightLeg: Part,
	Ring: Part,
	JerseyColor: Color3,
	StridePhase: number,
}

local function makeVPPart(props: {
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
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Color = props.Color
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Transparency = props.Transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then
		p.Shape = props.Shape
	end
	p.CFrame = props.CFrame
	p.Parent = props.Parent
	return p
end

local function buildMiniaturePitch(worldModel: WorldModel)
	local pCfg = Config.Pitch
	local gCfg = Config.Goal
	local pitchFolder = Instance.new("Folder")
	pitchFolder.Name = "BroadcastPitch"
	pitchFolder.Parent = worldModel

	local halfW = pCfg.Width * 0.5
	local halfL = pCfg.Length * 0.5
	local pad = pCfg.ApronPadding

	-- Surrounding apron turf
	makeVPPart({
		Name = "Apron",
		Size = Vector3.new(pCfg.Width + pad * 2, 1.0, pCfg.Length + pad * 2),
		CFrame = CFrame.new(0, -0.58, 0),
		Color = Color3.fromRGB(36, 78, 42),
		Material = Enum.Material.Grass,
		Parent = pitchFolder,
	})

	-- Alternating mowed pitch stripes across Z
	local stripeCount = 16
	local stripeLen = pCfg.Length / stripeCount
	for i = 1, stripeCount do
		local zPos = -halfL + (i - 0.5) * stripeLen
		makeVPPart({
			Name = "Stripe_" .. tostring(i),
			Size = Vector3.new(pCfg.Width, 0.14, stripeLen + 0.05),
			CFrame = CFrame.new(0, -0.05, zPos),
			Color = if i % 2 == 0 then Color3.fromRGB(58, 134, 62) else Color3.fromRGB(50, 122, 54),
			Material = Enum.Material.SmoothPlastic,
			Parent = pitchFolder,
		})
	end

	-- Crisp white pitch markings
	local lineCol = Color3.fromRGB(246, 248, 252)
	local lw = 1.6
	local ly = 0.08

	-- Touchlines & goal lines
	makeVPPart({ Name = "TouchL", Size = Vector3.new(lw, 0.08, pCfg.Length + lw), CFrame = CFrame.new(-halfW, ly, 0), Color = lineCol, Parent = pitchFolder })
	makeVPPart({ Name = "TouchR", Size = Vector3.new(lw, 0.08, pCfg.Length + lw), CFrame = CFrame.new(halfW, ly, 0), Color = lineCol, Parent = pitchFolder })
	makeVPPart({ Name = "GoalLineAway", Size = Vector3.new(pCfg.Width + lw, 0.08, lw), CFrame = CFrame.new(0, ly, -halfL), Color = lineCol, Parent = pitchFolder })
	makeVPPart({ Name = "GoalLineHome", Size = Vector3.new(pCfg.Width + lw, 0.08, lw), CFrame = CFrame.new(0, ly, halfL), Color = lineCol, Parent = pitchFolder })
	makeVPPart({ Name = "HalfwayLine", Size = Vector3.new(pCfg.Width, 0.08, lw), CFrame = CFrame.new(0, ly, 0), Color = lineCol, Parent = pitchFolder })

	-- Center circle ring (16 clean segments)
	local ccSegs = 20
	local ccR = pCfg.CenterCircleRadius
	local dA = (2 * math.pi) / ccSegs
	local segLen = 2 * ccR * math.tan(dA * 0.5) + 0.4
	for i = 0, ccSegs - 1 do
		local a = (i + 0.5) * dA
		local pos = Vector3.new(math.sin(a) * ccR, ly, -math.cos(a) * ccR)
		makeVPPart({
			Name = "CC_" .. tostring(i),
			Size = Vector3.new(segLen, 0.08, lw),
			CFrame = CFrame.lookAt(pos, Vector3.new(0, ly, 0)),
			Color = lineCol,
			Parent = pitchFolder,
		})
	end

	-- Penalty boxes & 6-yard boxes at both ends
	for _, zSign in { -1, 1 } do
		local gZ = zSign * halfL
		local penFrontZ = gZ - zSign * pCfg.PenaltyBoxDepth
		local penHalfW = pCfg.PenaltyBoxWidth * 0.5
		makeVPPart({ Name = "PenFront", Size = Vector3.new(pCfg.PenaltyBoxWidth + lw, 0.08, lw), CFrame = CFrame.new(0, ly, penFrontZ), Color = lineCol, Parent = pitchFolder })
		makeVPPart({ Name = "PenSideL", Size = Vector3.new(lw, 0.08, pCfg.PenaltyBoxDepth), CFrame = CFrame.new(-penHalfW, ly, (gZ + penFrontZ) * 0.5), Color = lineCol, Parent = pitchFolder })
		makeVPPart({ Name = "PenSideR", Size = Vector3.new(lw, 0.08, pCfg.PenaltyBoxDepth), CFrame = CFrame.new(penHalfW, ly, (gZ + penFrontZ) * 0.5), Color = lineCol, Parent = pitchFolder })

		local gbFrontZ = gZ - zSign * pCfg.GoalBoxDepth
		local gbHalfW = pCfg.GoalBoxWidth * 0.5
		makeVPPart({ Name = "GBFront", Size = Vector3.new(pCfg.GoalBoxWidth + lw, 0.08, lw), CFrame = CFrame.new(0, ly, gbFrontZ), Color = lineCol, Parent = pitchFolder })
		makeVPPart({ Name = "GBSideL", Size = Vector3.new(lw, 0.08, pCfg.GoalBoxDepth), CFrame = CFrame.new(-gbHalfW, ly, (gZ + gbFrontZ) * 0.5), Color = lineCol, Parent = pitchFolder })
		makeVPPart({ Name = "GBSideR", Size = Vector3.new(lw, 0.08, pCfg.GoalBoxDepth), CFrame = CFrame.new(gbHalfW, ly, (gZ + gbFrontZ) * 0.5), Color = lineCol, Parent = pitchFolder })

		-- 3D Goal frames + translucent net panels
		local gHalfW = gCfg.Width * 0.5
		local gH = gCfg.Height
		local gD = gCfg.Depth
		local backZ = gZ + zSign * gD
		local postT = 1.25

		makeVPPart({ Name = "PostL", Size = Vector3.new(postT, gH, postT), CFrame = CFrame.new(-gHalfW, gH * 0.5, gZ), Color = lineCol, Parent = pitchFolder })
		makeVPPart({ Name = "PostR", Size = Vector3.new(postT, gH, postT), CFrame = CFrame.new(gHalfW, gH * 0.5, gZ), Color = lineCol, Parent = pitchFolder })
		makeVPPart({ Name = "Crossbar", Size = Vector3.new(gCfg.Width + postT, postT, postT), CFrame = CFrame.new(0, gH, gZ), Color = lineCol, Parent = pitchFolder })
		makeVPPart({ Name = "BackNet", Size = Vector3.new(gCfg.Width, gH, 0.35), CFrame = CFrame.new(0, gH * 0.5, backZ), Color = Color3.fromRGB(228, 236, 246), Transparency = 0.65, Parent = pitchFolder })
		makeVPPart({ Name = "RoofNet", Size = Vector3.new(gCfg.Width, 0.35, gD), CFrame = CFrame.new(0, gH, (gZ + backZ) * 0.5), Color = Color3.fromRGB(228, 236, 246), Transparency = 0.65, Parent = pitchFolder })
		makeVPPart({ Name = "SideNetL", Size = Vector3.new(0.35, gH, gD), CFrame = CFrame.new(-gHalfW, gH * 0.5, (gZ + backZ) * 0.5), Color = Color3.fromRGB(228, 236, 246), Transparency = 0.68, Parent = pitchFolder })
		makeVPPart({ Name = "SideNetR", Size = Vector3.new(0.35, gH, gD), CFrame = CFrame.new(gHalfW, gH * 0.5, (gZ + backZ) * 0.5), Color = Color3.fromRGB(228, 236, 246), Transparency = 0.68, Parent = pitchFolder })
	end

	-- Far sideline stadium stand backdrop (on -X side facing the +X broadcast camera)
	local standX = -(halfW + 30)
	for tier = 1, 4 do
		makeVPPart({
			Name = "StandTier_" .. tostring(tier),
			Size = Vector3.new(9.5, 4.2, pCfg.Length + 30),
			CFrame = CFrame.new(standX - (tier - 1) * 8.5, 2.8 + (tier - 1) * 4.0, 0),
			Color = if tier % 2 == 0 then Color3.fromRGB(34, 42, 56) else Color3.fromRGB(44, 54, 70),
			Parent = pitchFolder,
		})
	end
	-- Advertising perimeter boards along the far touchline
	makeVPPart({
		Name = "FarAdBoards",
		Size = Vector3.new(1.2, 3.6, pCfg.Length),
		CFrame = CFrame.new(-(halfW + 14), 1.8, 0),
		Color = Color3.fromRGB(26, 36, 52),
		Parent = pitchFolder,
	})
end

local function createProxyRig(parent: Instance, name: string, jerseyColor: Color3, ringColor: Color3): ProxyRig
	local model = Instance.new("Model")
	model.Name = "TVProxy_" .. name
	model.Parent = parent

	-- Slightly bold athletic scale so players read crisply on the wide stadium broadcast camera
	local torso = makeVPPart({
		Name = "Torso",
		Size = Vector3.new(2.2, 2.7, 1.3),
		CFrame = CFrame.new(0, -100, 0),
		Color = jerseyColor,
		Parent = model,
	})
	local head = makeVPPart({
		Name = "Head",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.55, 1.55, 1.55),
		CFrame = CFrame.new(0, -100, 0),
		Color = Color3.fromRGB(246, 248, 252),
		Parent = model,
	})
	local leftLeg = makeVPPart({
		Name = "LeftLeg",
		Size = Vector3.new(0.75, 2.6, 0.80),
		CFrame = CFrame.new(0, -100, 0),
		Color = Color3.fromRGB(240, 244, 250),
		Parent = model,
	})
	local rightLeg = makeVPPart({
		Name = "RightLeg",
		Size = Vector3.new(0.75, 2.6, 0.80),
		CFrame = CFrame.new(0, -100, 0),
		Color = Color3.fromRGB(240, 244, 250),
		Parent = model,
	})
	local ring = makeVPPart({
		Name = "TeamRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.14, 5.4, 5.4),
		CFrame = CFrame.new(0, -100, 0),
		Color = ringColor,
		Transparency = 0.25,
		Parent = model,
	})

	return {
		Model = model,
		Torso = torso,
		Head = head,
		LeftLeg = leftLeg,
		RightLeg = rightLeg,
		Ring = ring,
		JerseyColor = jerseyColor,
		StridePhase = 0,
	}
end

local function updateProxyRig(proxy: ProxyRig, root: BasePart, speed: number, dt: number, jerseyColor: Color3, ringColor: Color3)
	if proxy.JerseyColor ~= jerseyColor then
		proxy.JerseyColor = jerseyColor
		proxy.Torso.Color = jerseyColor
		proxy.Ring.Color = ringColor
	end

	local pos = root.Position
	local look = root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, -1)
	else
		flatLook = flatLook.Unit
	end

	local baseCF = CFrame.lookAt(pos, pos + flatLook)
	proxy.Torso.CFrame = baseCF * CFrame.new(0, 0.55, 0)
	proxy.Head.CFrame = baseCF * CFrame.new(0, 2.75, 0)

	if speed > 1.2 then
		proxy.StridePhase += dt * (5.5 + speed * 0.35)
	end
	local swing = if speed > 1.2 then math.sin(proxy.StridePhase) * math.rad(34) else 0
	proxy.LeftLeg.CFrame = baseCF * CFrame.new(-0.58, -1.95, 0) * CFrame.Angles(swing, 0, 0)
	proxy.RightLeg.CFrame = baseCF * CFrame.new(0.58, -1.95, 0) * CFrame.Angles(-swing, 0, 0)
	proxy.Ring.CFrame = CFrame.new(pos.X, 0.16, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
end

local function getTeamColors(sourceModel: Model, ownerPlayer: Player?): (Color3, Color3)
	local cfg = Config.Lobby
	if sourceModel:GetAttribute("IsGoalkeeper") == true then
		return Color3.fromRGB(210, 228, 42), Color3.fromRGB(210, 228, 42)
	end
	if ownerPlayer then
		local side = (ownerPlayer:GetAttribute("TeamSide") :: string?) or "Blue"
		if side == "Red" then
			return cfg.RedColor, cfg.RedAccent
		end
		return cfg.BlueColor, cfg.BlueAccent
	end
	-- Practice OpponentDummy uses Red kit
	return cfg.RedColor, cfg.RedAccent
end

function LobbyTVController.new()
	local self = setmetatable({}, LobbyTVController)

	self.Ready = false
	self.TVModel = nil :: Model?
	self.ScreenPart = nil :: BasePart?
	self.SurfaceGui = nil :: SurfaceGui?
	self.Viewport = nil :: ViewportFrame?
	self.WorldModel = nil :: WorldModel?
	self.TVCamera = nil :: Camera?

	self.BallProxy = nil :: Part?
	self.BallHalo = nil :: Part?
	self.Proxies = {} :: { [Model]: ProxyRig }

	self.CamPos = Vector3.new(146, 78, 0)
	self.CamLook = Vector3.new(0, 2, 0)
	self.AccumDt = 0
	self.PulseTime = 0

	self.LiveDot = nil :: Frame?
	self.RedScoreLabel = nil :: TextLabel?
	self.BlueScoreLabel = nil :: TextLabel?
	self.TimerLabel = nil :: TextLabel?
	self.PitchCountLabel = nil :: TextLabel?
	self.TickerLabel = nil :: TextLabel?
	self.GoalBanner = nil :: Frame?
	self.GoalBannerText = nil :: TextLabel?

	task.spawn(function()
		self:_initialize()
	end)

	return self
end

function LobbyTVController:_initialize()
	local lobbyFolder = Workspace:WaitForChild("LobbyDressingRoom", 20)
	if not lobbyFolder then
		return
	end
	local tvModel = lobbyFolder:WaitForChild("MatchTV", 20)
	if not tvModel or not tvModel:IsA("Model") then
		return
	end
	local screenPart = tvModel:WaitForChild("TVScreen", 20)
	if not screenPart or not screenPart:IsA("BasePart") then
		return
	end

	-- Hide the static server fallback locally so our live 3D PlayerGui feed takes over cleanly
	local fallback = screenPart:FindFirstChild("ServerFallbackGui")
	if fallback and fallback:IsA("SurfaceGui") then
		fallback.Enabled = false
	end

	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existingGui = playerGui:FindFirstChild("LobbyMatchTVGui")
	if existingGui then
		existingGui:Destroy()
	end

	local cfg = Config.Lobby

	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Name = "LobbyMatchTVGui"
	surfaceGui.Adornee = screenPart
	surfaceGui.Face = Enum.NormalId.Front
	surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surfaceGui.CanvasSize = Vector2.new(1280, 520)
	surfaceGui.LightInfluence = 0.08
	surfaceGui.AlwaysOnTop = false
	surfaceGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	surfaceGui.ResetOnSpawn = false
	surfaceGui.Parent = playerGui

	-- 1. Live 3D Broadcast ViewportFrame
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "LivePitchFeed"
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BackgroundColor3 = Color3.fromRGB(16, 26, 40)
	viewport.BorderSizePixel = 0
	viewport.Ambient = Color3.fromRGB(196, 206, 222)
	viewport.LightColor = Color3.fromRGB(255, 250, 238)
	viewport.LightDirection = Vector3.new(-0.45, -1, -0.30)
	viewport.Parent = surfaceGui

	local worldModel = Instance.new("WorldModel")
	worldModel.Name = "BroadcastWorld"
	worldModel.Parent = viewport

	local tvCam = Instance.new("Camera")
	tvCam.Name = "BroadcastCamera"
	tvCam.FieldOfView = 42
	tvCam.CFrame = CFrame.lookAt(self.CamPos, self.CamLook)
	tvCam.Parent = viewport
	viewport.CurrentCamera = tvCam

	buildMiniaturePitch(worldModel)

	-- Live ball & high-visibility broadcast tracking halo
	local ballProxy = makeVPPart({
		Name = "LiveBall",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(3.1, 3.1, 3.1),
		CFrame = CFrame.new(0, 1.5, 0),
		Color = Color3.fromRGB(255, 255, 255),
		Material = Enum.Material.SmoothPlastic,
		Parent = worldModel,
	})
	local ballHalo = makeVPPart({
		Name = "LiveBallHalo",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.18, 7.2, 7.2),
		CFrame = CFrame.new(0, 0.20, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(250, 214, 62),
		Transparency = 0.25,
		Parent = worldModel,
	})

	-- 2. Broadcast TV HUD Overlay
	local overlay = Instance.new("Frame")
	overlay.Name = "BroadcastOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundTransparency = 1
	overlay.Parent = surfaceGui

	-- Top-left Scorebug (LIVE dot | RED score - BLUE score | Clock)
	local scorebug = Instance.new("Frame")
	scorebug.Name = "Scorebug"
	scorebug.Size = UDim2.new(0, 440, 0, 56)
	scorebug.Position = UDim2.new(0, 24, 0, 20)
	scorebug.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	scorebug.BackgroundTransparency = 0.12
	scorebug.BorderSizePixel = 0
	scorebug.Parent = overlay
	local sbCorner = Instance.new("UICorner")
	sbCorner.CornerRadius = UDim.new(0, 10)
	sbCorner.Parent = scorebug
	local sbStroke = Instance.new("UIStroke")
	sbStroke.Color = Color3.fromRGB(72, 84, 104)
	sbStroke.Thickness = 2
	sbStroke.Parent = scorebug

	local liveBadge = Instance.new("Frame")
	liveBadge.Size = UDim2.new(0, 86, 0, 34)
	liveBadge.Position = UDim2.new(0, 12, 0.5, -17)
	liveBadge.BackgroundColor3 = Color3.fromRGB(186, 32, 42)
	liveBadge.BorderSizePixel = 0
	liveBadge.Parent = scorebug
	local lbCorner = Instance.new("UICorner")
	lbCorner.CornerRadius = UDim.new(0, 6)
	lbCorner.Parent = liveBadge

	local liveDot = Instance.new("Frame")
	liveDot.Size = UDim2.new(0, 10, 0, 10)
	liveDot.Position = UDim2.new(0, 10, 0.5, -5)
	liveDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	liveDot.BorderSizePixel = 0
	liveDot.Parent = liveBadge
	local ldCorner = Instance.new("UICorner")
	ldCorner.CornerRadius = UDim.new(1, 0)
	ldCorner.Parent = liveDot

	local liveTxt = Instance.new("TextLabel")
	liveTxt.Size = UDim2.new(1, -24, 1, 0)
	liveTxt.Position = UDim2.new(0, 22, 0, 0)
	liveTxt.BackgroundTransparency = 1
	liveTxt.Font = Enum.Font.GothamBlack
	liveTxt.Text = "LIVE"
	liveTxt.TextColor3 = Color3.fromRGB(255, 255, 255)
	liveTxt.TextSize = 18
	liveTxt.Parent = liveBadge

	local redTag = Instance.new("TextLabel")
	redTag.Size = UDim2.new(0, 68, 0, 34)
	redTag.Position = UDim2.new(0, 110, 0.5, -17)
	redTag.BackgroundColor3 = cfg.RedColor
	redTag.BorderSizePixel = 0
	redTag.Font = Enum.Font.GothamBlack
	redTag.Text = "RED"
	redTag.TextColor3 = Color3.fromRGB(255, 255, 255)
	redTag.TextSize = 18
	redTag.Parent = scorebug
	local rtC = Instance.new("UICorner")
	rtC.CornerRadius = UDim.new(0, 6)
	rtC.Parent = redTag

	local redScoreLbl = Instance.new("TextLabel")
	redScoreLbl.Size = UDim2.new(0, 36, 1, 0)
	redScoreLbl.Position = UDim2.new(0, 182, 0, 0)
	redScoreLbl.BackgroundTransparency = 1
	redScoreLbl.Font = Enum.Font.GothamBlack
	redScoreLbl.Text = "0"
	redScoreLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	redScoreLbl.TextSize = 28
	redScoreLbl.Parent = scorebug

	local dashLbl = Instance.new("TextLabel")
	dashLbl.Size = UDim2.new(0, 18, 1, 0)
	dashLbl.Position = UDim2.new(0, 218, 0, 0)
	dashLbl.BackgroundTransparency = 1
	dashLbl.Font = Enum.Font.GothamBlack
	dashLbl.Text = "-"
	dashLbl.TextColor3 = Color3.fromRGB(160, 174, 196)
	dashLbl.TextSize = 26
	dashLbl.Parent = scorebug

	local blueScoreLbl = Instance.new("TextLabel")
	blueScoreLbl.Size = UDim2.new(0, 36, 1, 0)
	blueScoreLbl.Position = UDim2.new(0, 236, 0, 0)
	blueScoreLbl.BackgroundTransparency = 1
	blueScoreLbl.Font = Enum.Font.GothamBlack
	blueScoreLbl.Text = "0"
	blueScoreLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	blueScoreLbl.TextSize = 28
	blueScoreLbl.Parent = scorebug

	local blueTag = Instance.new("TextLabel")
	blueTag.Size = UDim2.new(0, 68, 0, 34)
	blueTag.Position = UDim2.new(0, 276, 0.5, -17)
	blueTag.BackgroundColor3 = cfg.BlueColor
	blueTag.BorderSizePixel = 0
	blueTag.Font = Enum.Font.GothamBlack
	blueTag.Text = "BLUE"
	blueTag.TextColor3 = Color3.fromRGB(255, 255, 255)
	blueTag.TextSize = 18
	blueTag.Parent = scorebug
	local btC = Instance.new("UICorner")
	btC.CornerRadius = UDim.new(0, 6)
	btC.Parent = blueTag

	local timerLbl = Instance.new("TextLabel")
	timerLbl.Size = UDim2.new(0, 82, 1, 0)
	timerLbl.Position = UDim2.new(0, 350, 0, 0)
	timerLbl.BackgroundTransparency = 1
	timerLbl.Font = Enum.Font.GothamBlack
	timerLbl.Text = "00:00"
	timerLbl.TextColor3 = Color3.fromRGB(246, 206, 74)
	timerLbl.TextSize = 22
	timerLbl.Parent = scorebug

	-- Top-right active players pill
	local pitchPill = Instance.new("TextLabel")
	pitchPill.Size = UDim2.new(0, 290, 0, 44)
	pitchPill.Position = UDim2.new(1, -314, 0, 24)
	pitchPill.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	pitchPill.BackgroundTransparency = 0.16
	pitchPill.BorderSizePixel = 0
	pitchPill.Font = Enum.Font.GothamBold
	pitchPill.Text = "0 ON PITCH  •  0 IN LOBBY"
	pitchPill.TextColor3 = Color3.fromRGB(224, 234, 248)
	pitchPill.TextSize = 18
	pitchPill.Parent = overlay
	local ppCorner = Instance.new("UICorner")
	ppCorner.CornerRadius = UDim.new(0, 10)
	ppCorner.Parent = pitchPill

	-- Bottom broadcast ticker bar showing live Red & Blue pitch players
	local tickerBar = Instance.new("Frame")
	tickerBar.Size = UDim2.new(1, -48, 0, 46)
	tickerBar.Position = UDim2.new(0, 24, 1, -64)
	tickerBar.BackgroundColor3 = Color3.fromRGB(14, 18, 26)
	tickerBar.BackgroundTransparency = 0.14
	tickerBar.BorderSizePixel = 0
	tickerBar.Parent = overlay
	local tbCorner = Instance.new("UICorner")
	tbCorner.CornerRadius = UDim.new(0, 8)
	tbCorner.Parent = tickerBar

	local tickerLbl = Instance.new("TextLabel")
	tickerLbl.Size = UDim2.new(1, -24, 1, 0)
	tickerLbl.Position = UDim2.new(0, 12, 0, 0)
	tickerLbl.BackgroundTransparency = 1
	tickerLbl.Font = Enum.Font.GothamBold
	tickerLbl.Text = "ON PITCH  •  RED: OPEN   |   BLUE: OPEN"
	tickerLbl.TextColor3 = Color3.fromRGB(236, 242, 250)
	tickerLbl.TextSize = 19
	tickerLbl.TextTruncate = Enum.TextTruncate.AtEnd
	tickerLbl.Parent = tickerBar

	-- Center GOAL! broadcast flash banner (auto-hides after 3s)
	local goalBanner = Instance.new("Frame")
	goalBanner.Name = "GoalFlashBanner"
	goalBanner.Size = UDim2.new(0, 460, 0, 104)
	goalBanner.Position = UDim2.new(0.5, -230, 0.5, -52)
	goalBanner.BackgroundColor3 = Color3.fromRGB(18, 22, 32)
	goalBanner.BackgroundTransparency = 0.08
	goalBanner.BorderSizePixel = 0
	goalBanner.Visible = false
	goalBanner.Parent = overlay
	local gbCorner = Instance.new("UICorner")
	gbCorner.CornerRadius = UDim.new(0, 14)
	gbCorner.Parent = goalBanner
	local gbStroke = Instance.new("UIStroke")
	gbStroke.Color = Color3.fromRGB(246, 206, 74)
	gbStroke.Thickness = 4
	gbStroke.Parent = goalBanner

	local goalBannerTxt = Instance.new("TextLabel")
	goalBannerTxt.Size = UDim2.fromScale(1, 1)
	goalBannerTxt.BackgroundTransparency = 1
	goalBannerTxt.Font = Enum.Font.GothamBlack
	goalBannerTxt.Text = "GOAL!"
	goalBannerTxt.TextColor3 = Color3.fromRGB(246, 206, 74)
	goalBannerTxt.TextSize = 60
	goalBannerTxt.Parent = goalBanner

	self.TVModel = tvModel
	self.ScreenPart = screenPart
	self.SurfaceGui = surfaceGui
	self.Viewport = viewport
	self.WorldModel = worldModel
	self.TVCamera = tvCam
	self.BallProxy = ballProxy
	self.BallHalo = ballHalo
	self.LiveDot = liveDot
	self.RedScoreLabel = redScoreLbl
	self.BlueScoreLabel = blueScoreLbl
	self.TimerLabel = timerLbl
	self.PitchCountLabel = pitchPill
	self.TickerLabel = tickerLbl
	self.GoalBanner = goalBanner
	self.GoalBannerText = goalBannerTxt
	self.Ready = true
end

function LobbyTVController:update(dt: number)
	if not self.Ready or not self.TVModel or not self.WorldModel or not self.TVCamera then
		return
	end

	-- Run at smooth 30Hz when camera/player is near the lobby, and throttle down to 5Hz on the pitch
	local cam = Workspace.CurrentCamera
	local nearLobby = false
	if cam then
		nearLobby = (cam.CFrame.Position - Config.Lobby.Center).Magnitude <= 165
	end
	local targetInterval = if nearLobby then (1 / 30) else 0.20

	self.AccumDt += dt
	if self.AccumDt < targetInterval then
		return
	end
	local stepDt = self.AccumDt
	self.AccumDt = 0
	self.PulseTime += stepDt

	-- 1. Sync broadcast HUD text from server MatchTV attributes
	local tvModel = self.TVModel
	if self.RedScoreLabel then
		self.RedScoreLabel.Text = tostring((tvModel:GetAttribute("RedScore") :: number?) or 0)
	end
	if self.BlueScoreLabel then
		self.BlueScoreLabel.Text = tostring((tvModel:GetAttribute("BlueScore") :: number?) or 0)
	end
	if self.TimerLabel then
		self.TimerLabel.Text = (tvModel:GetAttribute("TimerText") :: string?) or "00:00"
	end
	if self.PitchCountLabel then
		local onPitch = (tvModel:GetAttribute("OnPitchCount") :: number?) or 0
		local inLobby = (tvModel:GetAttribute("LobbyCount") :: number?) or 0
		self.PitchCountLabel.Text = string.format("%d ON PITCH  •  %d IN LOBBY", onPitch, inLobby)
	end
	if self.TickerLabel then
		local redStr = (tvModel:GetAttribute("RedLineup") :: string?) or "OPEN"
		local blueStr = (tvModel:GetAttribute("BlueLineup") :: string?) or "OPEN"
		local onPitch = (tvModel:GetAttribute("OnPitchCount") :: number?) or 0
		if onPitch == 0 then
			self.TickerLabel.Text = "PITCH OPEN  •  STEP THROUGH THE ENTER TUNNEL BELOW TO JOIN RED OR BLUE"
		else
			self.TickerLabel.Text = string.format("RED: %s   |   BLUE: %s", redStr, blueStr)
		end
	end

	if self.LiveDot then
		self.LiveDot.BackgroundTransparency = if math.sin(self.PulseTime * 4.5) > -0.2 then 0 else 0.65
	end

	if self.GoalBanner and self.GoalBannerText then
		local goalTime = (tvModel:GetAttribute("GoalFlashTime") :: number?) or 0
		local goalText = (tvModel:GetAttribute("GoalFlashText") :: string?) or ""
		local age = workspace:GetServerTimeNow() - goalTime
		if goalText ~= "" and age >= 0 and age <= 3.0 then
			self.GoalBanner.Visible = true
			self.GoalBannerText.Text = goalText
		else
			self.GoalBanner.Visible = false
		end
	end

	-- 2. Sync live Football & smooth broadcast TV camera
	local ball = Workspace:FindFirstChild("Football") :: BasePart?
	local focusPos = Vector3.new(0, 1.5, 0)
	if ball and self.BallProxy and self.BallHalo then
		local bp = ball.Position
		focusPos = bp
		self.BallProxy.CFrame = CFrame.new(bp.X, math.max(bp.Y, 1.45), bp.Z) * ball.CFrame.Rotation
		self.BallHalo.CFrame = CFrame.new(bp.X, 0.22, bp.Z) * CFrame.Angles(0, 0, math.rad(90))
	end

	-- Elevated broadcast gantry camera on +X sideline (Away goal on right, Home goal on left)
	local boxZoom = math.clamp(math.abs(focusPos.Z) / 170, 0, 1)
	local targetCamPos = Vector3.new(
		146 - boxZoom * 20 + focusPos.X * 0.22,
		78 - boxZoom * 12,
		math.clamp(focusPos.Z * 0.62, -135, 135)
	)
	local targetCamLook = Vector3.new(
		math.clamp(focusPos.X * 0.55, -80, 80),
		2.5 + math.clamp(focusPos.Y * 0.22, 0, 6),
		math.clamp(focusPos.Z * 0.88, -172, 172)
	)
	local camAlpha = 1 - math.exp(-5.5 * stepDt)
	self.CamPos = self.CamPos:Lerp(targetCamPos, camAlpha)
	self.CamLook = self.CamLook:Lerp(targetCamLook, camAlpha)
	self.TVCamera.CFrame = CFrame.lookAt(self.CamPos, self.CamLook)

	-- 3. Sync active on-pitch players, Goalkeeper, and OpponentDummy into ViewportFrame
	local seenModels: { [Model]: boolean } = {}

	local function syncRig(sourceModel: Model?, ownerPlayer: Player?)
		if not sourceModel or not sourceModel.Parent then
			return
		end
		local root = sourceModel:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end
		-- Only render characters currently down on the stadium pitch (lobby sits at Y = 120)
		if root.Position.Y >= 60 then
			return
		end

		seenModels[sourceModel] = true
		local jerseyCol, ringCol = getTeamColors(sourceModel, ownerPlayer)
		local proxy = self.Proxies[sourceModel]
		if not proxy then
			proxy = createProxyRig(self.WorldModel :: WorldModel, sourceModel.Name, jerseyCol, ringCol)
			self.Proxies[sourceModel] = proxy
		end
		local spd = (sourceModel:GetAttribute("MoveSpeed") :: number?) or Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
		updateProxyRig(proxy, root, spd, stepDt, jerseyCol, ringCol)
	end

	for _, player in Players:GetPlayers() do
		syncRig(player.Character, player)
	end

	local gk = Workspace:FindFirstChild("Goalkeeper")
	if gk and gk:IsA("Model") then
		syncRig(gk, nil)
	end

	local opp = Workspace:FindFirstChild("OpponentDummy")
	if opp and opp:IsA("Model") then
		syncRig(opp, nil)
	end

	-- Remove proxies for players who left the pitch or disconnected
	for srcModel, proxy in self.Proxies do
		if not seenModels[srcModel] then
			proxy.Model:Destroy()
			self.Proxies[srcModel] = nil
		end
	end
end

return LobbyTVController
