--!strict
-- Tasks 20 & 21 (Client): Post-Goal Scorer Camera Focus & 'G' Key Celebration Trigger.
-- Watches workspace.GoalCelebrationActive, GoalScorerUserId, and GoalCelebrationId:
-- - Smoothly sweeps all on-pitch players' cameras into a hero front-angle
--   celebration framing locked onto the goal scorer
-- - Allows the goal scorer to press G to trigger their celebration live,
--   syncing every teammate on the scoring team to perform that exact celebration
--   (even if those teammates haven't unlocked it)
-- - Displays a vibrant UIStyle celebration prompt & active emote banner
-- - Yields cleanly back to ReplayController when the Goal Replay begins

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local UIStyle = require(script.Parent.UIStyle)

local GoalCelebrationController = {}
GoalCelebrationController.__index = GoalCelebrationController

local P = UIStyle.Palette

function GoalCelebrationController.new(cameraController: any, actionRemote: RemoteEvent)
	local self = setmetatable({}, GoalCelebrationController)
	self.CameraController = cameraController
	self.ActionRemote = actionRemote
	self.LocalPlayer = Players.LocalPlayer

	self.IsActive = false
	self.CamInitialized = false
	self.CamPos = Vector3.zero
	self.CamLook = Vector3.zero
	self.FocusStartedAt = 0
	self.ScorerUserId = 0
	self.ScoringTeam = ""
	self.LastShownCelebrationId = ""
	self.LastTriggerAt = 0

	self:_buildUI()
	self:_bindInputs()
	return self
end

function GoalCelebrationController:_buildUI()
	local playerGui = self.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("GoalCelebrationGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "GoalCelebrationGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 28
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local promptCard = Instance.new("Frame")
	promptCard.Name = "ScorerBanner"
	promptCard.Size = UDim2.new(0, 446, 0, 60)
	promptCard.Position = UDim2.new(0.5, -223, 1, -88)
	promptCard.BackgroundColor3 = P.BgDark
	promptCard.BackgroundTransparency = 0.05
	promptCard.BorderSizePixel = 0
	promptCard.Visible = false
	promptCard.ZIndex = 6
	promptCard.Parent = gui

	UIStyle.addCorner(promptCard, 15)
	UIStyle.addGradient(promptCard, Color3.fromRGB(58, 28, 108), Color3.fromRGB(26, 16, 56), 90)
	local stroke = UIStyle.addBorder(promptCard, P.Gold, 2.5)
	local glow = UIStyle.addSoftGlow(promptCard, P.Gold, 15, 6, 0.76)
	UIStyle.addSlopShadow(promptCard, 15, 4)
	UIStyle.addTopGloss(promptCard, 15, 3)

	local headline = Instance.new("TextLabel")
	headline.Name = "Headline"
	headline.Size = UDim2.new(1, -24, 0, 26)
	headline.Position = UDim2.new(0, 12, 0, 6)
	headline.BackgroundTransparency = 1
	headline.Font = Enum.Font.GothamBlack
	headline.Text = "★  YOU SCORED!  ★"
	headline.TextColor3 = P.Gold
	headline.TextSize = 19
	headline.ZIndex = 8
	headline.Parent = promptCard
	UIStyle.addTextOutline(headline, P.InkDark, 2.0)

	local subLabel = Instance.new("TextLabel")
	subLabel.Name = "SubLabel"
	subLabel.Size = UDim2.new(1, -24, 0, 20)
	subLabel.Position = UDim2.new(0, 12, 0, 34)
	subLabel.BackgroundTransparency = 1
	subLabel.Font = Enum.Font.GothamBlack
	subLabel.Text = "PRESS [G] TO CELEBRATE!  •  TEAMMATES SYNC"
	subLabel.TextColor3 = P.Cyan
	subLabel.TextSize = 12
	subLabel.ZIndex = 8
	subLabel.Parent = promptCard

	self.Gui = gui
	self.PromptCard = promptCard
	self.CardStroke = stroke
	self.CardGlow = glow
	self.Headline = headline
	self.SubLabel = subLabel
end

function GoalCelebrationController:_bindInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.G then
			if self.IsActive and self.ScorerUserId == self.LocalPlayer.UserId then
				self:triggerCelebration(nil)
			end
		end
	end)
end

function GoalCelebrationController:triggerCelebration(celebrationId: string?)
	if not self.IsActive or self.ScorerUserId ~= self.LocalPlayer.UserId then
		return
	end
	local now = os.clock()
	if (now - self.LastTriggerAt) < 0.25 then
		return
	end
	self.LastTriggerAt = now
	self.ActionRemote:FireServer("TriggerCelebration", {
		celebrationId = celebrationId,
	})
end

function GoalCelebrationController:_isInLobby(): boolean
	if self.LocalPlayer:GetAttribute("InLobby") == true then
		return true
	end
	local char = self.LocalPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	return (root ~= nil) and (root.Position.Y >= 60)
end

function GoalCelebrationController:_refreshBannerText(activeCelId: string)
	self.LastShownCelebrationId = activeCelId
	local isLocalScorer = (self.ScorerUserId == self.LocalPlayer.UserId)
	local accent = if self.ScoringTeam == "Red"
		then Color3.fromRGB(255, 102, 124)
		elseif self.ScoringTeam == "Blue" then P.Cyan
		else P.Gold

	local celItem = if activeCelId ~= "" then CosmeticsConfig.getItem(activeCelId) else nil
	if celItem then
		local celName = string.upper(celItem.Name)
		if isLocalScorer then
			self.SubLabel.Text = string.format("⚡ %s  •  PRESS [G] TO REPLAY", celName)
			self.SubLabel.TextColor3 = P.Lime
		else
			self.SubLabel.Text = string.format("⚡ %s  •  SQUAD SYNCED!", celName)
			self.SubLabel.TextColor3 = P.Gold
		end
	else
		if isLocalScorer then
			self.SubLabel.Text = "PRESS [G] TO CELEBRATE!  •  TEAMMATES SYNC"
			self.SubLabel.TextColor3 = P.Cyan
		else
			self.SubLabel.Text = string.upper(self.ScoringTeam) .. " SQUAD CELEBRATION"
			self.SubLabel.TextColor3 = accent
		end
	end
end

function GoalCelebrationController:_enterFocus(scorerUserId: number, scoringTeam: string)
	self.IsActive = true
	self.ScorerUserId = scorerUserId
	self.ScoringTeam = scoringTeam
	self.FocusStartedAt = os.clock()
	self.CamInitialized = false
	self.LastShownCelebrationId = "__unset__"

	local scorer = Players:GetPlayerByUserId(scorerUserId)
	local scorerName = if scorer
		then (if scorer.DisplayName ~= "" then scorer.DisplayName else scorer.Name)
		else "GOAL SCORER"

	local isLocalScorer = (scorerUserId == self.LocalPlayer.UserId)
	local accent = if scoringTeam == "Red"
		then Color3.fromRGB(255, 102, 124)
		elseif scoringTeam == "Blue" then P.Cyan
		else P.Gold

	self.CardStroke.Color = if isLocalScorer then P.Gold else accent
	self.CardGlow.BackgroundColor3 = if isLocalScorer then P.Gold else accent
	local gs = self.CardGlow:FindFirstChildOfClass("UIStroke")
	if gs then
		gs.Color = if isLocalScorer then P.Gold else accent
	end

	if isLocalScorer then
		self.Headline.Text = "★  YOU SCORED!  ★"
		self.Headline.TextColor3 = P.Gold
	else
		self.Headline.Text = string.format("★  %s SCORED!  ★", string.upper(scorerName))
		self.Headline.TextColor3 = P.Text
	end

	local activeCelId = (workspace:GetAttribute("GoalCelebrationId") :: string?) or ""
	self:_refreshBannerText(activeCelId)

	self.PromptCard.Visible = true
	if self.CameraController then
		self.CameraController:setOverrideActive(true)
	end
end

function GoalCelebrationController:_exitFocus()
	if not self.IsActive then
		return
	end
	self.IsActive = false
	self.ScorerUserId = 0
	self.ScoringTeam = ""
	self.CamInitialized = false
	self.LastShownCelebrationId = ""
	self.PromptCard.Visible = false

	-- Only restore gameplay camera if Replay and Locker Room are not taking over
	local replayActive = workspace:GetAttribute("ReplayPlaying") == true
	local lockerOpen = self.LocalPlayer:GetAttribute("LockerRoomOpen") == true
	if not replayActive and not lockerOpen then
		local cam = Workspace.CurrentCamera
		if cam then
			cam.FieldOfView = Config.Camera.FieldOfView
		end
		if self.CameraController then
			self.CameraController:setOverrideActive(false)
		end
	end
end

function GoalCelebrationController:_ensureScorerVisible(scorerChar: Model)
	for _, desc in scorerChar:GetDescendants() do
		if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" then
			if desc.LocalTransparencyModifier ~= 0 then
				desc.LocalTransparencyModifier = 0
			end
		end
	end
end

function GoalCelebrationController:update(dt: number)
	local celebActive = workspace:GetAttribute("GoalCelebrationActive") == true
	local replayPlaying = workspace:GetAttribute("ReplayPlaying") == true
	local matchFrozen = workspace:GetAttribute("MatchFrozen") == true
	local scorerUserId = (workspace:GetAttribute("GoalScorerUserId") :: number?) or 0
	local scoringTeam = (workspace:GetAttribute("GoalScoringTeam") :: string?) or ""

	local shouldFocus = celebActive
		and not replayPlaying
		and not matchFrozen
		and not self:_isInLobby()
		and scorerUserId ~= 0

	if not shouldFocus then
		self:_exitFocus()
		return
	end

	if not self.IsActive or self.ScorerUserId ~= scorerUserId then
		self:_enterFocus(scorerUserId, scoringTeam)
	end

	local activeCelId = (workspace:GetAttribute("GoalCelebrationId") :: string?) or ""
	if activeCelId ~= self.LastShownCelebrationId then
		self:_refreshBannerText(activeCelId)
	end

	local scorer = Players:GetPlayerByUserId(scorerUserId)
	local scorerChar = if scorer then scorer.Character else nil
	local scorerRoot = if scorerChar then (scorerChar:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not scorerChar or not scorerRoot or scorerRoot.Position.Y >= 60 then
		self:_exitFocus()
		return
	end

	self:_ensureScorerVisible(scorerChar)

	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	cam.CameraType = Enum.CameraType.Scriptable

	-- Hero broadcast orbit framing the front 3/4 view of the goal scorer
	local elapsed = os.clock() - self.FocusStartedAt
	local look = scorerRoot.CFrame.LookVector
	local flatFront = Vector3.new(look.X, 0, look.Z)
	if flatFront.Magnitude < 0.01 then
		flatFront = Vector3.new(0, 0, -1)
	else
		flatFront = flatFront.Unit
	end

	local orbitAngle = math.rad(18) + math.sin(elapsed * 0.72) * math.rad(22)
	local orbitDir = (CFrame.fromAxisAngle(Vector3.yAxis, orbitAngle):VectorToWorldSpace(flatFront)).Unit
	local camDist = 11.4
	local focusPoint = scorerRoot.Position + Vector3.new(0, 1.35, 0)
	local desiredPos = focusPoint + orbitDir * camDist + Vector3.new(0, 2.35, 0)
	if desiredPos.Y < 2.4 then
		desiredPos = Vector3.new(desiredPos.X, 2.4, desiredPos.Z)
	end

	if not self.CamInitialized then
		self.CamPos = cam.CFrame.Position:Lerp(desiredPos, 0.35)
		self.CamLook = focusPoint
		self.CamInitialized = true
	else
		local alpha = 1 - math.exp(-7.5 * dt)
		self.CamPos = self.CamPos:Lerp(desiredPos, alpha)
		self.CamLook = self.CamLook:Lerp(focusPoint, alpha)
	end

	cam.FieldOfView += (54 - cam.FieldOfView) * (1 - math.exp(-6.5 * dt))
	cam.CFrame = CFrame.lookAt(self.CamPos, self.CamLook)
end

return GoalCelebrationController
