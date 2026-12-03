--!strict
-- Client Cinematic Goal Replay Controller:
-- - Plays back server-captured 20Hz goal clips in full 3D on the live stadium
--   pitch using smooth interpolated replay actors (ProceduralAnimator-driven)
--   with authentic in-game animations (never playing celebrations during replay,
--   Task 19) and a trailing replay football that ripples the goal nets
-- - 3-phase dynamic speed curve (via shared ReplayTiming):
--     1) Slows to 0.28x when the player is about to strike the shot
--     2) Speeds up to cinematic 0.75x (never normal 1.0x) during ball flight
--     3) Slows back down to 0.28x right as the ball is about to hit & ripple the net
-- - Displays a broadcast Shot Distance badge in YARDS (e.g. "24.6 YDS")
-- - Dramatic multi-phase camera tied directly to strikeTime & netTime + 75% skip voting.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ProceduralAnimator = require(ReplicatedStorage.Shared.ProceduralAnimator)
local ReplayTiming = require(ReplicatedStorage.Shared.ReplayTiming)

local ReplayController = {}
ReplayController.__index = ReplayController

type ReplayActor = {
	Model: Model,
	Root: BasePart,
	Animator: any?,
	LastAnim: string,
}

local function lerpAngle(a: number, b: number, t: number): number
	local diff = b - a
	while diff > math.pi do
		diff -= math.pi * 2
	end
	while diff < -math.pi do
		diff += math.pi * 2
	end
	return a + diff * t
end

local function createFallbackActor(parent: Instance, name: string, team: string, isGK: boolean): (Model, BasePart)
	local cfg = Config.Lobby
	local jerseyCol = if isGK
		then (if team == "Red" then Color3.fromRGB(238, 168, 38) else Color3.fromRGB(196, 224, 42))
		elseif team == "Red" then cfg.RedColor
		else cfg.BlueColor

	local model = Instance.new("Model")
	model.Name = "ReplayActor_" .. name
	model.Parent = parent

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(1.5, 2.0, 0.9)
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Transparency = 1
	root.Parent = model

	local torso = Instance.new("Part")
	torso.Name = "Torso"
	torso.Size = Vector3.new(1.6, 2.1, 0.9)
	torso.Anchored = false
	torso.CanCollide = false
	torso.Color = jerseyCol
	torso.Material = Enum.Material.Fabric
	torso.CFrame = root.CFrame * CFrame.new(0, 0.35, 0)
	torso.Parent = model
	local wT = Instance.new("WeldConstraint")
	wT.Part0 = root
	wT.Part1 = torso
	wT.Parent = torso

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.new(1.1, 1.1, 1.1)
	head.Anchored = false
	head.CanCollide = false
	head.Color = Color3.fromRGB(246, 248, 252)
	head.CFrame = root.CFrame * CFrame.new(0, 2.1, 0)
	head.Parent = model
	local wH = Instance.new("WeldConstraint")
	wH.Part0 = root
	wH.Part1 = head
	wH.Parent = head

	for _, side in { -1, 1 } do
		local leg = Instance.new("Part")
		leg.Name = if side < 0 then "LeftLeg" else "RightLeg"
		leg.Size = Vector3.new(0.55, 2.8, 0.55)
		leg.Anchored = false
		leg.CanCollide = false
		leg.Color = Color3.fromRGB(240, 244, 250)
		leg.CFrame = root.CFrame * CFrame.new(side * 0.42, -2.1, 0)
		leg.Parent = model
		local wL = Instance.new("WeldConstraint")
		wL.Part0 = root
		wL.Part1 = leg
		wL.Parent = leg
	end

	model.PrimaryPart = root
	return model, root
end

local function cloneVisualRig(sourceName: string, parent: Instance, team: string, isGK: boolean): ReplayActor
	local source = Workspace:FindFirstChild(sourceName)
	if source and source:IsA("Model") then
		local prevArchivable = source.Archivable
		source.Archivable = true
		local clone = source:Clone()
		source.Archivable = prevArchivable

		if clone then
			clone.Name = "ReplayClone_" .. sourceName
			for _, desc in clone:GetDescendants() do
				if desc:IsA("BasePart") then
					desc.CanCollide = false
					desc.CanQuery = false
					desc.CanTouch = false
					desc.LocalTransparencyModifier = 0
					if desc.Name == "HumanoidRootPart" then
						desc.Anchored = true
					else
						desc.Anchored = false
					end
				elseif desc:IsA("BallSocketConstraint") then
					desc.Enabled = false
				elseif desc:IsA("Motor6D") then
					desc.Enabled = true
				elseif desc:IsA("ParticleEmitter") or desc:IsA("NoCollisionConstraint") then
					desc:Destroy()
				end
			end

			clone:SetAttribute("IsRagdolled", false)
			clone:SetAttribute("AnimState", "Idle")
			clone:SetAttribute("AnimDir", 0)
			clone:SetAttribute("IsSprinting", false)
			clone:SetAttribute("PreviewCelebration", "")
			clone:SetAttribute("IsGoalkeeper", isGK)
			clone.Parent = parent

			local root = clone:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local animator = ProceduralAnimator.new(clone)
				return {
					Model = clone,
					Root = root,
					Animator = animator,
					LastAnim = "Idle",
				}
			end
			clone:Destroy()
		end
	end

	local fallbackModel, fallbackRoot = createFallbackActor(parent, sourceName, team, isGK)
	return {
		Model = fallbackModel,
		Root = fallbackRoot,
		Animator = nil,
		LastAnim = "Idle",
	}
end

local function createReplayBall(parent: Instance, trailColor: Color3): Part
	local r = Config.Ball.Radius
	local sourceBall = Workspace:FindFirstChild("Football")
	local ball: Part

	if sourceBall and sourceBall:IsA("Part") then
		local prevArch = sourceBall.Archivable
		sourceBall.Archivable = true
		local cloned = sourceBall:Clone()
		sourceBall.Archivable = prevArch
		if cloned and cloned:IsA("Part") then
			ball = cloned
			ball.Name = "ReplayFootball"
			ball.Anchored = true
			ball.CanCollide = false
			ball.CanQuery = false
			ball.CanTouch = false
			ball.LocalTransparencyModifier = 0
			for _, desc in ball:GetDescendants() do
				if desc:IsA("BasePart") then
					desc.CanCollide = false
					desc.CanQuery = false
					desc.CanTouch = false
					desc.LocalTransparencyModifier = 0
				elseif desc:IsA("VectorForce") or desc:IsA("ParticleEmitter") then
					desc:Destroy()
				elseif desc:IsA("Trail") then
					desc.Color = ColorSequence.new(trailColor)
					desc.Enabled = true
					desc.Lifetime = 0.55
				end
			end
			ball.Parent = parent
			return ball
		end
	end

	ball = Instance.new("Part")
	ball.Name = "ReplayFootball"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(r * 2, r * 2, r * 2)
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Color = Color3.fromRGB(246, 248, 250)
	ball.Material = Enum.Material.Leather
	ball.Parent = parent

	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, r * 0.45, 0)
	a0.Parent = ball
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -r * 0.45, 0)
	a1.Parent = ball

	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(trailColor)
	trail.Lifetime = 0.55
	trail.FaceCamera = true
	trail.Enabled = true
	trail.Parent = ball

	return ball
end

function ReplayController.new(replayRemote: RemoteEvent, cameraController: any)
	local self = setmetatable({}, ReplayController)

	self.ReplayRemote = replayRemote
	self.CameraController = cameraController
	self.LocalPlayer = Players.LocalPlayer

	self.IsPlaying = false
	self.HasVotedSkip = false
	self.Frames = {} :: { any }
	self.RawDuration = 0
	self.StrikeTime = 0.8
	self.GoalLineTime = 2.0
	self.NetTime = 2.2
	self.ShotYards = 0
	self.ClipTime = 0
	self.RealElapsed = 0
	self.Meta = nil :: any

	self.ReplayFolder = nil :: Folder?
	self.ReplayBall = nil :: Part?
	self.Actors = {} :: { [string]: ReplayActor }
	self.HiddenParts = {} :: { BasePart }

	self.CamPos = Vector3.zero
	self.CamLook = Vector3.zero
	self.CamInitialized = false
	self.CameraSideSign = 1

	self:_buildUI()
	self:_bindInputs()

	replayRemote.OnClientEvent:Connect(function(kind: any, payload: any)
		if kind == "Start" and typeof(payload) == "table" then
			self:startReplay(payload)
		elseif kind == "SkipProgress" and typeof(payload) == "table" then
			self:_updateSkipUI(
				(payload.votes :: number?) or 0,
				(payload.total :: number?) or 1,
				(payload.needed :: number?) or 1
			)
		elseif kind == "Stop" then
			self:stopReplay()
		end
	end)

	return self
end

function ReplayController:_isInLobby(): boolean
	return self.LocalPlayer:GetAttribute("InLobby") == true
end

function ReplayController:_buildUI()
	local playerGui = self.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("GoalReplayGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "GoalReplayGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 35
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local root = Instance.new("Frame")
	root.Name = "ReplayRoot"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.Parent = gui

	-- Subtle cinematic letterbox bars
	local topBar = Instance.new("Frame")
	topBar.Size = UDim2.new(1, 0, 0, 42)
	topBar.BackgroundColor3 = Color3.fromRGB(6, 8, 12)
	topBar.BackgroundTransparency = 0.08
	topBar.BorderSizePixel = 0
	topBar.Parent = root

	local bottomBar = Instance.new("Frame")
	bottomBar.Size = UDim2.new(1, 0, 0, 52)
	bottomBar.Position = UDim2.new(0, 0, 1, -52)
	bottomBar.BackgroundColor3 = Color3.fromRGB(6, 8, 12)
	bottomBar.BackgroundTransparency = 0.08
	bottomBar.BorderSizePixel = 0
	bottomBar.Parent = root

	-- Top-left ● GOAL REPLAY + live speed readout pill
	local replayPill = Instance.new("Frame")
	replayPill.Size = UDim2.new(0, 236, 0, 34)
	replayPill.Position = UDim2.new(0, 20, 0, 54)
	replayPill.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	replayPill.BackgroundTransparency = 0.14
	replayPill.BorderSizePixel = 0
	replayPill.Parent = root
	Instance.new("UICorner", replayPill).CornerRadius = UDim.new(0, 8)
	local rpStroke = Instance.new("UIStroke")
	rpStroke.Color = Color3.fromRGB(224, 58, 66)
	rpStroke.Thickness = 1.5
	rpStroke.Parent = replayPill

	local recDot = Instance.new("Frame")
	recDot.Size = UDim2.new(0, 10, 0, 10)
	recDot.Position = UDim2.new(0, 12, 0.5, -5)
	recDot.BackgroundColor3 = Color3.fromRGB(238, 56, 66)
	recDot.BorderSizePixel = 0
	recDot.Parent = replayPill
	Instance.new("UICorner", recDot).CornerRadius = UDim.new(1, 0)

	local replayTitle = Instance.new("TextLabel")
	replayTitle.Size = UDim2.new(1, -30, 1, 0)
	replayTitle.Position = UDim2.new(0, 28, 0, 0)
	replayTitle.BackgroundTransparency = 1
	replayTitle.Font = Enum.Font.GothamBlack
	replayTitle.TextXAlignment = Enum.TextXAlignment.Left
	replayTitle.Text = "GOAL REPLAY  •  0.75x"
	replayTitle.TextColor3 = Color3.fromRGB(248, 250, 254)
	replayTitle.TextSize = 14
	replayTitle.Parent = replayPill

	-- Bottom-left Broadcast Goal Scorer Lower-Third
	local lowerThird = Instance.new("Frame")
	lowerThird.Size = UDim2.new(0, 390, 0, 68)
	lowerThird.Position = UDim2.new(0, 20, 1, -132)
	lowerThird.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	lowerThird.BackgroundTransparency = 0.12
	lowerThird.BorderSizePixel = 0
	lowerThird.Parent = root
	Instance.new("UICorner", lowerThird).CornerRadius = UDim.new(0, 10)

	local teamStrip = Instance.new("Frame")
	teamStrip.Size = UDim2.new(0, 8, 1, 0)
	teamStrip.BackgroundColor3 = Config.Lobby.RedColor
	teamStrip.BorderSizePixel = 0
	teamStrip.Parent = lowerThird
	Instance.new("UICorner", teamStrip).CornerRadius = UDim.new(0, 10)

	local goalHeadline = Instance.new("TextLabel")
	goalHeadline.Size = UDim2.new(1, -24, 0, 30)
	goalHeadline.Position = UDim2.new(0, 18, 0, 8)
	goalHeadline.BackgroundTransparency = 1
	goalHeadline.Font = Enum.Font.GothamBlack
	goalHeadline.TextXAlignment = Enum.TextXAlignment.Left
	goalHeadline.TextTruncate = Enum.TextTruncate.AtEnd
	goalHeadline.Text = "GOAL!  •  PLAYER"
	goalHeadline.TextColor3 = Color3.fromRGB(246, 206, 74)
	goalHeadline.TextSize = 20
	goalHeadline.Parent = lowerThird

	local goalSub = Instance.new("TextLabel")
	goalSub.Size = UDim2.new(1, -24, 0, 22)
	goalSub.Position = UDim2.new(0, 18, 0, 40)
	goalSub.BackgroundTransparency = 1
	goalSub.Font = Enum.Font.GothamBold
	goalSub.TextXAlignment = Enum.TextXAlignment.Left
	goalSub.TextTruncate = Enum.TextTruncate.AtEnd
	goalSub.Text = "1ST 2:10  •  RED 1 - 0 BLUE"
	goalSub.TextColor3 = Color3.fromRGB(214, 224, 240)
	goalSub.TextSize = 13
	goalSub.Parent = lowerThird

	-- Broadcast Shot Distance Card in YARDS sitting cleanly beside the Lower-Third
	local yardsCard = Instance.new("Frame")
	yardsCard.Name = "ShotYardsCard"
	yardsCard.Size = UDim2.new(0, 134, 0, 68)
	yardsCard.Position = UDim2.new(0, 420, 1, -132)
	yardsCard.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	yardsCard.BackgroundTransparency = 0.10
	yardsCard.BorderSizePixel = 0
	yardsCard.Parent = root
	Instance.new("UICorner", yardsCard).CornerRadius = UDim.new(0, 10)
	local yardsStroke = Instance.new("UIStroke")
	yardsStroke.Color = Color3.fromRGB(92, 106, 132)
	yardsStroke.Thickness = 1.5
	yardsStroke.Parent = yardsCard

	local yardsHeader = Instance.new("TextLabel")
	yardsHeader.Size = UDim2.new(1, -12, 0, 18)
	yardsHeader.Position = UDim2.new(0, 6, 0, 8)
	yardsHeader.BackgroundTransparency = 1
	yardsHeader.Font = Enum.Font.GothamBold
	yardsHeader.Text = "SHOT DISTANCE"
	yardsHeader.TextColor3 = Color3.fromRGB(154, 168, 194)
	yardsHeader.TextSize = 10
	yardsHeader.Parent = yardsCard

	local yardsValue = Instance.new("TextLabel")
	yardsValue.Name = "YardsValue"
	yardsValue.Size = UDim2.new(1, -12, 0, 36)
	yardsValue.Position = UDim2.new(0, 6, 0, 26)
	yardsValue.BackgroundTransparency = 1
	yardsValue.Font = Enum.Font.GothamBlack
	yardsValue.Text = "18.0 YDS"
	yardsValue.TextColor3 = Color3.fromRGB(246, 206, 74)
	yardsValue.TextSize = 23
	yardsValue.Parent = yardsCard

	-- Bottom-right 75% Vote-to-Skip Button + Progress Bar
	local skipCard = Instance.new("Frame")
	skipCard.Size = UDim2.new(0, 274, 0, 62)
	skipCard.Position = UDim2.new(1, -294, 1, -126)
	skipCard.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	skipCard.BackgroundTransparency = 0.10
	skipCard.BorderSizePixel = 0
	skipCard.Parent = root
	Instance.new("UICorner", skipCard).CornerRadius = UDim.new(0, 10)
	local skStroke = Instance.new("UIStroke")
	skStroke.Color = Color3.fromRGB(78, 92, 116)
	skStroke.Thickness = 1.5
	skStroke.Parent = skipCard

	local skipBtn = Instance.new("TextButton")
	skipBtn.Name = "SkipReplayButton"
	skipBtn.Size = UDim2.new(1, -16, 0, 32)
	skipBtn.Position = UDim2.new(0, 8, 0, 7)
	skipBtn.BackgroundColor3 = Color3.fromRGB(36, 44, 60)
	skipBtn.BorderSizePixel = 0
	skipBtn.AutoButtonColor = true
	skipBtn.Font = Enum.Font.GothamBlack
	skipBtn.Text = "SKIP REPLAY  [SPACE]"
	skipBtn.TextColor3 = Color3.fromRGB(246, 248, 252)
	skipBtn.TextSize = 14
	skipBtn.Parent = skipCard
	Instance.new("UICorner", skipBtn).CornerRadius = UDim.new(0, 7)

	local voteTrack = Instance.new("Frame")
	voteTrack.Size = UDim2.new(1, -16, 0, 6)
	voteTrack.Position = UDim2.new(0, 8, 1, -19)
	voteTrack.BackgroundColor3 = Color3.fromRGB(28, 34, 46)
	voteTrack.BorderSizePixel = 0
	voteTrack.Parent = skipCard
	Instance.new("UICorner", voteTrack).CornerRadius = UDim.new(1, 0)

	local voteFill = Instance.new("Frame")
	voteFill.Size = UDim2.new(0, 0, 1, 0)
	voteFill.BackgroundColor3 = Color3.fromRGB(78, 214, 146)
	voteFill.BorderSizePixel = 0
	voteFill.Parent = voteTrack
	Instance.new("UICorner", voteFill).CornerRadius = UDim.new(1, 0)

	local voteLabel = Instance.new("TextLabel")
	voteLabel.Size = UDim2.new(1, -16, 0, 12)
	voteLabel.Position = UDim2.new(0, 8, 1, -12)
	voteLabel.BackgroundTransparency = 1
	voteLabel.Font = Enum.Font.GothamBold
	voteLabel.Text = "SKIP VOTES: 0 / 1  (75% NEEDED)"
	voteLabel.TextColor3 = Color3.fromRGB(168, 182, 206)
	voteLabel.TextSize = 10
	voteLabel.Parent = skipCard

	skipBtn.MouseButton1Click:Connect(function()
		self:voteSkip()
	end)

	self.Gui = gui
	self.Root = root
	self.RecDot = recDot
	self.ReplayTitle = replayTitle
	self.ReplayPillStroke = rpStroke
	self.TeamStrip = teamStrip
	self.GoalHeadline = goalHeadline
	self.GoalSub = goalSub
	self.YardsValue = yardsValue
	self.YardsStroke = yardsStroke
	self.SkipButton = skipBtn
	self.VoteFill = voteFill
	self.VoteLabel = voteLabel
end

function ReplayController:_bindInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or not self.IsPlaying then
			return
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.R then
			self:voteSkip()
		end
	end)
end

function ReplayController:voteSkip()
	if not self.IsPlaying or self.HasVotedSkip then
		return
	end
	self.HasVotedSkip = true
	self.SkipButton.Text = "VOTED TO SKIP ✓"
	self.SkipButton.BackgroundColor3 = Color3.fromRGB(40, 118, 76)
	self.ReplayRemote:FireServer("VoteSkip")
end

function ReplayController:_updateSkipUI(votes: number, _total: number, needed: number)
	local ratio = math.clamp(votes / math.max(needed, 1), 0, 1)
	self.VoteFill.Size = UDim2.new(ratio, 0, 1, 0)
	self.VoteLabel.Text = string.format("SKIP VOTES: %d / %d  (75%% NEEDED)", votes, needed)
end

function ReplayController:_hideLivePitchEntities()
	table.clear(self.HiddenParts)

	local function hideModelOrPart(inst: Instance?)
		if not inst then
			return
		end
		if inst:IsA("BasePart") then
			inst.LocalTransparencyModifier = 1
			table.insert(self.HiddenParts, inst)
		end
		for _, desc in inst:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.LocalTransparencyModifier = 1
				table.insert(self.HiddenParts, desc)
			end
		end
	end

	hideModelOrPart(Workspace:FindFirstChild("Football"))
	for _, npcName in { "GoalkeeperNorth", "GoalkeeperSouth", "Goalkeeper" } do
		hideModelOrPart(Workspace:FindFirstChild(npcName))
	end
	for _, player in Players:GetPlayers() do
		local char = player.Character
		local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
		if char and root and root.Position.Y < 60 then
			hideModelOrPart(char)
		end
	end
end

function ReplayController:_restoreLivePitchEntities()
	for _, part in self.HiddenParts do
		if part and part.Parent then
			part.LocalTransparencyModifier = 0
		end
	end
	table.clear(self.HiddenParts)
end

function ReplayController:startReplay(payload: { [string]: any })
	if self:_isInLobby() then
		return
	end

	self:stopReplay()

	local frames = payload.frames
	if typeof(frames) ~= "table" or #frames < 2 then
		return
	end

	local meta = payload.meta or {}
	local rawDuration = (payload.rawDuration :: number?) or frames[#frames].t
	self.Frames = frames
	self.RawDuration = rawDuration
	self.StrikeTime = (payload.strikeTime :: number?) or math.max(0.3, rawDuration * 0.32)
	self.GoalLineTime = (payload.goalLineTime :: number?) or math.max(self.StrikeTime + 0.2, rawDuration - 1.1)
	self.NetTime = (payload.netTime :: number?) or math.min(rawDuration - 0.15, self.GoalLineTime + 0.18)
	self.ShotYards = (payload.shotYards :: number?) or (meta.shotYards :: number?) or 12.0
	self.ClipTime = 0
	self.RealElapsed = 0
	self.Meta = meta
	self.IsPlaying = true
	self.HasVotedSkip = false
	self.CamInitialized = false

	local firstBallX = frames[1].ballPos.X
	self.CameraSideSign = if firstBallX >= 0 then 1 else -1

	local existing = Workspace:FindFirstChild("ClientGoalReplay")
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "ClientGoalReplay"
	folder.Parent = Workspace
	self.ReplayFolder = folder

	self:_hideLivePitchEntities()

	local scoringTeam = tostring(meta.scoringTeam or "Red")
	local teamCol = if scoringTeam == "Red" then Config.Lobby.RedColor else Config.Lobby.BlueColor
	local trailCol = if scoringTeam == "Red" then Config.Lobby.RedAccent else Config.Lobby.BlueAccent

	self.ReplayBall = createReplayBall(folder, trailCol)
	table.clear(self.Actors)

	for _, frame in frames do
		for _, actorSnap in frame.actors do
			if not self.Actors[actorSnap.id] then
				self.Actors[actorSnap.id] = cloneVisualRig(actorSnap.id, folder, actorSnap.team, actorSnap.isGK)
			end
		end
	end

	-- Configure Broadcast UI + Yards Distance Badge
	self.TeamStrip.BackgroundColor3 = teamCol
	local ogText = if meta.isOwnGoal then " (OWN GOAL)" else ""
	self.GoalHeadline.Text = string.format(
		"%s GOAL!%s  •  %s",
		string.upper(scoringTeam),
		ogText,
		tostring(meta.scorerName or "")
	)
	local assistPart = if meta.assistName then ("ASSIST: " .. tostring(meta.assistName) .. "  •  ") else ""
	self.GoalSub.Text = string.format(
		"%s%s %s  •  RED %d - %d BLUE",
		assistPart,
		tostring(meta.halfLabel or "1ST"),
		tostring(meta.clockText or "0:00"),
		(meta.redScore :: number?) or 0,
		(meta.blueScore :: number?) or 0
	)
	self.YardsValue.Text = string.format("%.1f YDS", self.ShotYards)
	self.YardsStroke.Color = Color3.fromRGB(92, 106, 132)

	self.SkipButton.Text = "SKIP REPLAY  [SPACE]"
	self.SkipButton.BackgroundColor3 = Color3.fromRGB(36, 44, 60)
	self:_updateSkipUI(
		(payload.votes :: number?) or 0,
		(payload.total :: number?) or 1,
		(payload.needed :: number?) or 1
	)
	self.Root.Visible = true

	if self.CameraController then
		self.CameraController:setOverrideActive(true)
	end
end

function ReplayController:stopReplay()
	if not self.IsPlaying and not self.ReplayFolder then
		return
	end

	self.IsPlaying = false
	self.HasVotedSkip = false
	self.Frames = {}
	self.Meta = nil
	self.ReplayBall = nil
	table.clear(self.Actors)

	if self.ReplayFolder then
		self.ReplayFolder:Destroy()
		self.ReplayFolder = nil
	end

	self:_restoreLivePitchEntities()
	self.Root.Visible = false

	local cam = Workspace.CurrentCamera
	if cam then
		cam.FieldOfView = Config.Camera.FieldOfView
	end

	if self.CameraController then
		self.CameraController:setOverrideActive(false)
	end
end

function ReplayController:getReplayBall(): BasePart?
	if self.IsPlaying then
		return self.ReplayBall
	end
	return nil
end

function ReplayController:update(dt: number, timeNow: number)
	if not self.IsPlaying then
		return
	end

	if self:_isInLobby() then
		self:stopReplay()
		return
	end

	local frames = self.Frames
	local frameCount = #frames
	if frameCount < 2 then
		return
	end

	self.RealElapsed += dt

	-- Shared 3-phase speed curve:
	-- Slow (0.28x) about to strike -> Speed up (0.75x) in flight -> Slow (0.28x) about to hit the net
	local timeScale, phaseTag = ReplayTiming.evaluateTimeScale(
		self.ClipTime,
		self.StrikeTime,
		self.NetTime,
		self.RawDuration
	)
	self.ClipTime = math.min(self.ClipTime + dt * timeScale, self.RawDuration)

	-- Live replay pill & Yards highlight on strike/net impact
	self.RecDot.BackgroundTransparency = if math.sin(self.RealElapsed * 6.0) > -0.2 then 0 else 0.7
	if phaseTag == "STRIKE" or phaseTag == "NET" then
		self.ReplayTitle.Text = string.format("GOAL REPLAY  •  %.2fx SLOW", timeScale)
		self.ReplayPillStroke.Color = Color3.fromRGB(246, 206, 74)
	else
		self.ReplayTitle.Text = string.format("GOAL REPLAY  •  %.2fx", timeScale)
		self.ReplayPillStroke.Color = Color3.fromRGB(224, 58, 66)
	end

	if self.ClipTime >= (self.StrikeTime - 0.12) then
		self.YardsStroke.Color = Color3.fromRGB(246, 206, 74)
	else
		self.YardsStroke.Color = Color3.fromRGB(92, 106, 132)
	end

	-- Find bounding frames [idx, idx + 1]
	local idx = 1
	while idx < (frameCount - 1) and frames[idx + 1].t < self.ClipTime do
		idx += 1
	end
	local f0 = frames[idx]
	local f1 = frames[math.min(idx + 1, frameCount)]
	local span = math.max(f1.t - f0.t, 0.0001)
	local alpha = math.clamp((self.ClipTime - f0.t) / span, 0, 1)

	-- 1. Interpolate Replay Football
	local ballPos = f0.ballPos:Lerp(f1.ballPos, alpha)
	local ballVel = f0.ballVel:Lerp(f1.ballVel, alpha)
	if self.ReplayBall then
		local nextRot = self.ReplayBall.CFrame.Rotation
		local flatVel = Vector3.new(ballVel.X, 0, ballVel.Z)
		if flatVel.Magnitude > 0.4 then
			local rollAxis = Vector3.yAxis:Cross(flatVel.Unit)
			local spinAngle = (flatVel.Magnitude * dt * timeScale) / Config.Ball.Radius
			nextRot = CFrame.fromAxisAngle(rollAxis, spinAngle) * nextRot
		end
		self.ReplayBall.CFrame = CFrame.new(ballPos) * nextRot
		self.ReplayBall.AssemblyLinearVelocity = ballVel
	end

	-- 2. Interpolate Replay Actors & drive ProceduralAnimator (never playing celebrations)
	local f1Map: { [string]: any } = {}
	for _, a1 in f1.actors do
		f1Map[a1.id] = a1
	end

	for _, a0 in f0.actors do
		local actor = self.Actors[a0.id]
		if actor and actor.Root and actor.Root.Parent then
			local a1 = f1Map[a0.id] or a0
			local pos = a0.pos:Lerp(a1.pos, alpha)
			local yaw = lerpAngle(a0.yaw, a1.yaw, alpha)
			local lookDir = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
			actor.Root.CFrame = CFrame.lookAt(pos, pos + lookDir)

			local curAnim = if a0.anim == "Celebrate" or a0.anim == nil or a0.anim == "" then "Idle" else a0.anim
			if actor.LastAnim ~= curAnim then
				actor.LastAnim = curAnim
				actor.Model:SetAttribute("AnimState", curAnim)
				actor.Model:SetAttribute("AnimStartTime", timeNow)
			end
			actor.Model:SetAttribute("AnimDir", a0.animDir or 0)
			actor.Model:SetAttribute("IsSprinting", a0.isSprinting == true)
			actor.Model:SetAttribute("MoveSpeed", a0.speed + (a1.speed - a0.speed) * alpha)

			if actor.Animator then
				actor.Animator:update(dt * timeScale, timeNow)
			end
		end
	end

	-- 3. Multi-Phase Cinematic Broadcast Camera synced to Strike & Net Impact:
	--    - Holds a tight low Hero Strike Crane through the slow-mo wind-up & boot contact
	--    - Sweeps across the 0.75x flight into a dramatic low behind-the-post angle right
	--      as the ball slows down to slam & ripple the net
	local cam = Workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Scriptable

		local meta = self.Meta or {}
		local goalEndSign = (meta.goalEndSign :: number?) or -1
		local goalZ = (meta.goalZ :: number?) or (if goalEndSign < 0 then Config.Goal.AwayGoalZ else Config.Goal.HomeGoalZ)
		local inwardZ = -goalEndSign
		local sideSign = self.CameraSideSign

		local goalCenter = Vector3.new(0, 5.2, goalZ)
		local toGoal = Vector3.new(goalCenter.X - ballPos.X, 0, goalCenter.Z - ballPos.Z)
		local attackDir = if toGoal.Magnitude > 1 then toGoal.Unit else Vector3.new(0, 0, goalEndSign)
		local attackRight = Vector3.new(-attackDir.Z, 0, attackDir.X)

		-- Tight low hero crane right behind/beside the shooter during strike slow-mo
		local heroPos = ballPos
			- attackDir * 17.5
			+ attackRight * (sideSign * 12.0)
			+ Vector3.new(0, 6.2, 0)
		local heroLook = ballPos:Lerp(goalCenter, 0.30) + Vector3.new(0, 1.0, 0)

		-- Dramatic low post-corner angle watching the ball curl past the keeper into the net
		local netProgress = math.clamp((self.ClipTime - self.StrikeTime) / math.max(self.RawDuration - self.StrikeTime, 0.2), 0, 1)
		local postPos = Vector3.new(
			sideSign * (Config.Goal.Width * 0.5 + 11.0),
			5.2 + netProgress * 2.0,
			goalZ + inwardZ * 10.5
		)
		local postLook = ballPos:Lerp(Vector3.new(0, 4.4, goalZ), 0.24)

		-- Sweep from Hero Strike Crane -> Low Post Corner during the 0.75x flight window
		local sweepStart = self.StrikeTime + 0.14
		local sweepEnd = math.max(sweepStart + 0.22, self.NetTime - 0.16)
		local blend = math.clamp((self.ClipTime - sweepStart) / math.max(sweepEnd - sweepStart, 0.05), 0, 1)
		blend = blend * blend * (3 - 2 * blend)

		local desiredCamPos = heroPos:Lerp(postPos, blend)
		local desiredCamLook = heroLook:Lerp(postLook, blend)
		if desiredCamPos.Y < 2.2 then
			desiredCamPos = Vector3.new(desiredCamPos.X, 2.2, desiredCamPos.Z)
		end

		if not self.CamInitialized then
			self.CamPos = desiredCamPos
			self.CamLook = desiredCamLook
			self.CamInitialized = true
		else
			local camAlpha = 1 - math.exp(-7.5 * dt)
			self.CamPos = self.CamPos:Lerp(desiredCamPos, camAlpha)
			self.CamLook = self.CamLook:Lerp(desiredCamLook, camAlpha)
		end

		-- Subtle telephoto tighten on both slow-mo beats (strike & net impact)
		local targetFov = if phaseTag == "STRIKE"
			then 48
			elseif phaseTag == "NET" then 45
			else (54 - 4 * blend)
		cam.FieldOfView += (targetFov - cam.FieldOfView) * (1 - math.exp(-6.5 * dt))
		cam.CFrame = CFrame.lookAt(self.CamPos, self.CamLook)
	end
end

return ReplayController
