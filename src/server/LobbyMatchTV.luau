--!strict
-- Huge Match-End Broadcast TV Assembly & Live State Sync (100% Matte Housing):
-- Mounts a 28x11.8-stud widescreen jumbotron TV on the -Z feature wall directly
-- above the ENTER doorway, with matte steel wall mounts, top broadcast header,
-- speaker soundbar, replicated match state attributes for the client 3D
-- ViewportFrame live feed, and a matte server-side fallback SurfaceGui.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local LobbyMatchTV = {}
LobbyMatchTV.__index = LobbyMatchTV

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	CanQuery: boolean?,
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
	p.CFrame = props.CFrame
	p.Parent = props.Parent
	return p
end

function LobbyMatchTV.build(lobbyRoot: Folder, tvMountCF: CFrame)
	local self = setmetatable({}, LobbyMatchTV)
	local cfg = Config.Lobby

	local model = Instance.new("Model")
	model.Name = "MatchTV"
	model.Parent = lobbyRoot

	model:SetAttribute("RedScore", 0)
	model:SetAttribute("BlueScore", 0)
	model:SetAttribute("TimerText", "00:00")
	model:SetAttribute("RedLineup", "NO PLAYERS")
	model:SetAttribute("BlueLineup", "NO PLAYERS")
	model:SetAttribute("OnPitchCount", 0)
	model:SetAttribute("LobbyCount", 0)
	model:SetAttribute("GoalFlashText", "")
	model:SetAttribute("GoalFlashTime", 0)

	local matteBlack = Color3.fromRGB(22, 26, 32)
	local bezelGrey = Color3.fromRGB(58, 66, 78)
	local screenDark = Color3.fromRGB(16, 20, 28)

	for _, xOff in { -9.5, 0, 9.5 } do
		makePart({
			Name = "MountBracket",
			Size = Vector3.new(1.1, 8.8, 0.85),
			CFrame = tvMountCF * CFrame.new(xOff, 0, 0.45),
			Color = matteBlack,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end

	makePart({
		Name = "TVChassis",
		Size = Vector3.new(28.0, 11.8, 0.72),
		CFrame = tvMountCF * CFrame.new(0, 0, 0.05),
		Color = matteBlack,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = true,
		CanQuery = true,
		Parent = model,
	})

	makePart({
		Name = "BezelTop",
		Size = Vector3.new(28.2, 0.42, 0.90),
		CFrame = tvMountCF * CFrame.new(0, 5.90, -0.05),
		Color = bezelGrey,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "BezelBottom",
		Size = Vector3.new(28.2, 0.56, 0.96),
		CFrame = tvMountCF * CFrame.new(0, -5.92, -0.08),
		Color = bezelGrey,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	for _, xSide in { -1, 1 } do
		makePart({
			Name = if xSide < 0 then "BezelLeft" else "BezelRight",
			Size = Vector3.new(0.45, 11.9, 0.90),
			CFrame = tvMountCF * CFrame.new(xSide * 14.0, 0, -0.05),
			Color = bezelGrey,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end

	-- Matte side accent trims (zero Neon glow)
	makePart({
		Name = "TVAccentRed",
		Size = Vector3.new(0.14, 10.6, 0.16),
		CFrame = tvMountCF * CFrame.new(-13.70, 0, -0.45),
		Color = cfg.RedColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "TVAccentBlue",
		Size = Vector3.new(0.14, 10.6, 0.16),
		CFrame = tvMountCF * CFrame.new(13.70, 0, -0.45),
		Color = cfg.BlueColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local topHeader = makePart({
		Name = "BroadcastHeaderBar",
		Size = Vector3.new(11.6, 0.96, 0.42),
		CFrame = tvMountCF * CFrame.new(0, 6.55, -0.10),
		Color = matteBlack,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	local headerGui = Instance.new("SurfaceGui")
	headerGui.Name = "BroadcastHeaderGui"
	headerGui.Face = Enum.NormalId.Front
	headerGui.CanvasSize = Vector2.new(580, 56)
	headerGui.LightInfluence = 0.75
	headerGui.Brightness = 0.85
	headerGui.Parent = topHeader

	local headerLbl = Instance.new("TextLabel")
	headerLbl.Size = UDim2.fromScale(1, 1)
	headerLbl.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
	headerLbl.BorderSizePixel = 0
	headerLbl.Font = Enum.Font.GothamBlack
	headerLbl.Text = "●  LIVE STADIUM BROADCAST  •  PITCH CAM 1"
	headerLbl.TextColor3 = Color3.fromRGB(228, 232, 238)
	headerLbl.TextSize = 24
	headerLbl.Parent = headerGui

	makePart({
		Name = "TVSoundbar",
		Size = Vector3.new(18.0, 0.62, 0.72),
		CFrame = tvMountCF * CFrame.new(0, -6.50, -0.18),
		Color = Color3.fromRGB(28, 32, 40),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local screenPart = makePart({
		Name = "TVScreen",
		Size = Vector3.new(26.8, 10.7, 0.16),
		CFrame = tvMountCF * CFrame.new(0, 0, -0.35),
		Color = screenDark,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	screenPart:SetAttribute("IsMatchTVScreen", true)

	local fallbackGui = Instance.new("SurfaceGui")
	fallbackGui.Name = "ServerFallbackGui"
	fallbackGui.Face = Enum.NormalId.Front
	fallbackGui.CanvasSize = Vector2.new(1280, 520)
	fallbackGui.LightInfluence = 0.65
	fallbackGui.Brightness = 0.85
	fallbackGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	fallbackGui.Parent = screenPart

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(20, 30, 26)
	bg.BorderSizePixel = 0
	bg.Parent = fallbackGui

	local scoreLbl = Instance.new("TextLabel")
	scoreLbl.Size = UDim2.new(0.8, 0, 0, 120)
	scoreLbl.Position = UDim2.new(0.1, 0, 0.28, 0)
	scoreLbl.BackgroundTransparency = 1
	scoreLbl.Font = Enum.Font.GothamBlack
	scoreLbl.Text = "RED  0  -  0  BLUE"
	scoreLbl.TextColor3 = Color3.fromRGB(234, 238, 244)
	scoreLbl.TextSize = 72
	scoreLbl.Parent = bg

	local timerLbl = Instance.new("TextLabel")
	timerLbl.Size = UDim2.new(0.5, 0, 0, 52)
	timerLbl.Position = UDim2.new(0.25, 0, 0.54, 0)
	timerLbl.BackgroundTransparency = 1
	timerLbl.Font = Enum.Font.GothamBold
	timerLbl.Text = "LIVE MATCH  •  00:00"
	timerLbl.TextColor3 = Color3.fromRGB(214, 180, 72)
	timerLbl.TextSize = 34
	timerLbl.Parent = bg

	local rosterLbl = Instance.new("TextLabel")
	rosterLbl.Size = UDim2.new(0.9, 0, 0, 44)
	rosterLbl.Position = UDim2.new(0.05, 0, 0.78, 0)
	rosterLbl.BackgroundTransparency = 1
	rosterLbl.Font = Enum.Font.GothamBold
	rosterLbl.Text = "STEP THROUGH THE TUNNEL BELOW TO JOIN THE MATCH"
	rosterLbl.TextColor3 = Color3.fromRGB(178, 190, 208)
	rosterLbl.TextSize = 24
	rosterLbl.Parent = bg

	self.Model = model
	self.ScreenPart = screenPart
	self.FallbackScoreLabel = scoreLbl
	self.FallbackTimerLabel = timerLbl
	self.FallbackRosterLabel = rosterLbl
	return self
end

function LobbyMatchTV:update(
	redScore: number,
	blueScore: number,
	timerText: string,
	redOnPitch: { string },
	blueOnPitch: { string },
	lobbyCount: number
)
	local redStr = if #redOnPitch > 0 then table.concat(redOnPitch, ", ") else "OPEN"
	local blueStr = if #blueOnPitch > 0 then table.concat(blueOnPitch, ", ") else "OPEN"
	local onPitchCount = #redOnPitch + #blueOnPitch

	self.Model:SetAttribute("RedScore", redScore)
	self.Model:SetAttribute("BlueScore", blueScore)
	self.Model:SetAttribute("TimerText", timerText)
	self.Model:SetAttribute("RedLineup", redStr)
	self.Model:SetAttribute("BlueLineup", blueStr)
	self.Model:SetAttribute("OnPitchCount", onPitchCount)
	self.Model:SetAttribute("LobbyCount", lobbyCount)

	self.FallbackScoreLabel.Text = string.format("RED  %d  -  %d  BLUE", redScore, blueScore)
	self.FallbackTimerLabel.Text = string.format("LIVE MATCH  •  %s  •  %d ON PITCH", timerText, onPitchCount)
	self.FallbackRosterLabel.Text = string.format("RED: %s   |   BLUE: %s", redStr, blueStr)
end

function LobbyMatchTV:triggerGoalBanner(bannerText: string)
	self.Model:SetAttribute("GoalFlashText", bannerText)
	self.Model:SetAttribute("GoalFlashTime", workspace:GetServerTimeNow())
end

return LobbyMatchTV
