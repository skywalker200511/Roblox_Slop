--!strict
-- Walk-On "ENTER" Door Trigger & Colorful Arcade Side Picker UI:
-- Watches the local player's position relative to LobbyDressingRoom.EnterDoor.EnterDoorTrigger.
-- Stepping onto the pad opens a vibrant bordered Red / Blue / Practice selection
-- modal with live squad counts, an opt-in "ADD BOTS (4V4)" toggle (OFF by default),
-- and a dedicated empty Practice Arena option (no goalkeepers, no bots, [T] reset).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local UIStyle = require(script.Parent.UIStyle)

local LobbyDoorController = {}
LobbyDoorController.__index = LobbyDoorController

local P = UIStyle.Palette

local TRIGGER_RADIUS = 8.5

function LobbyDoorController.new(lobbyActionRemote: RemoteEvent, cameraController: any)
	local self = setmetatable({}, LobbyDoorController)
	self.LobbyActionRemote = lobbyActionRemote
	self.CameraController = cameraController
	self.LocalPlayer = Players.LocalPlayer

	self.IsOpen = false
	self.CooldownUntil = 0
	self.WasMouseLocked = true
	self.TriggerPart = nil :: BasePart?

	self:_buildUI()
	self:_bindInputs()
	return self
end

function LobbyDoorController:_findTriggerPart(): BasePart?
	if self.TriggerPart and self.TriggerPart.Parent then
		return self.TriggerPart
	end
	local lobby = Workspace:FindFirstChild("LobbyDressingRoom")
	if not lobby then
		return nil
	end
	local doorFolder = lobby:FindFirstChild("EnterDoor")
	if not doorFolder then
		return nil
	end
	local trig = doorFolder:FindFirstChild("EnterDoorTrigger")
	if trig and trig:IsA("BasePart") then
		self.TriggerPart = trig
		return trig
	end
	return nil
end

function LobbyDoorController:_isInLobby(): boolean
	if self.LocalPlayer:GetAttribute("InLobby") == true then
		return true
	end
	local char = self.LocalPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	return (root ~= nil) and (root.Position.Y >= 60)
end

function LobbyDoorController:_buildUI()
	local playerGui = self.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("LobbySidePickerGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "LobbySidePickerGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 22
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(12, 8, 28)
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = gui

	-- Three-column modal card: RED SQUAD | BLUE SQUAD | PRACTICE + bottom Bots toggle
	local card = Instance.new("Frame")
	card.Name = "SidePickerCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Size = UDim2.new(0, 780, 0, 354)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.BackgroundColor3 = P.BgDark
	card.BackgroundTransparency = 0.03
	card.BorderSizePixel = 0
	card.ZIndex = 4
	card.Parent = backdrop

	UIStyle.addCorner(card, 18)
	UIStyle.addGradient(card, Color3.fromRGB(40, 26, 86), Color3.fromRGB(22, 16, 48), 90)
	UIStyle.addBorder(card, P.Cyan, 2.6, 0.05)
	UIStyle.addSoftGlow(card, P.Purple, 18, 7, 0.78)
	UIStyle.addSlopShadow(card, 18, 5)
	UIStyle.addTopGloss(card, 18, 4)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -40, 0, 34)
	title.Position = UDim2.new(0, 20, 0, 16)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.Text = "★ CHOOSE YOUR MODE"
	title.TextColor3 = P.Gold
	title.TextSize = 26
	title.ZIndex = 6
	title.Parent = card
	UIStyle.addTextOutline(title, P.InkDark, 2.2)

	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, -40, 0, 18)
	subtitle.Position = UDim2.new(0, 20, 0, 50)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.GothamBold
	subtitle.Text = "JOIN A MATCH (OPTIONAL 4V4 BOTS BELOW)  •  OR EMPTY PRACTICE ARENA [T] RESET"
	subtitle.TextColor3 = P.Muted
	subtitle.TextSize = 12
	subtitle.ZIndex = 6
	subtitle.Parent = card

	local function makeOptionCard(config: {
		ActionName: string,
		TitleText: string,
		XPos: number,
		BtnTop: Color3,
		BtnBottom: Color3,
		BorderColor: Color3,
		BgTop: Color3,
		BgBottom: Color3,
		RoleText: string,
		ButtonLabel: string,
		TiltDeg: number,
	}): TextLabel
		local panel = Instance.new("Frame")
		panel.Name = config.ActionName .. "Panel"
		panel.Size = UDim2.new(0, 232, 0, 206)
		panel.Position = UDim2.new(0, config.XPos, 0, 78)
		panel.BackgroundColor3 = config.BgTop
		panel.BorderSizePixel = 0
		panel.Rotation = config.TiltDeg
		panel.ZIndex = 5
		panel.Parent = card

		UIStyle.addCorner(panel, 14)
		UIStyle.addGradient(panel, config.BgTop, config.BgBottom, 90)
		UIStyle.addBorder(panel, config.BorderColor, 2.4)
		UIStyle.addSoftGlow(panel, config.BtnTop, 14, 4, 0.82)
		UIStyle.addSlopShadow(panel, 14, 4)

		local topBar = Instance.new("Frame")
		topBar.Size = UDim2.new(1, 0, 0, 10)
		topBar.BackgroundColor3 = config.BtnTop
		topBar.BorderSizePixel = 0
		topBar.ZIndex = 6
		topBar.Parent = panel
		UIStyle.addCorner(topBar, 14)

		local teamTitle = Instance.new("TextLabel")
		teamTitle.Size = UDim2.new(1, -16, 0, 28)
		teamTitle.Position = UDim2.new(0, 8, 0, 18)
		teamTitle.BackgroundTransparency = 1
		teamTitle.Font = Enum.Font.GothamBlack
		teamTitle.Text = config.TitleText
		teamTitle.TextColor3 = P.Text
		teamTitle.TextSize = 20
		teamTitle.ZIndex = 7
		teamTitle.Parent = panel
		UIStyle.addTextOutline(teamTitle, P.InkDark, 1.8)

		local roleLbl = Instance.new("TextLabel")
		roleLbl.Size = UDim2.new(1, -14, 0, 18)
		roleLbl.Position = UDim2.new(0, 7, 0, 48)
		roleLbl.BackgroundTransparency = 1
		roleLbl.Font = Enum.Font.GothamBlack
		roleLbl.Text = config.RoleText
		roleLbl.TextColor3 = config.BorderColor
		roleLbl.TextSize = 11
		roleLbl.ZIndex = 7
		roleLbl.Parent = panel

		local badge = Instance.new("TextLabel")
		badge.Name = "InfoBadge"
		badge.Size = UDim2.new(0, 176, 0, 28)
		badge.Position = UDim2.new(0.5, -88, 0, 80)
		badge.BackgroundColor3 = P.Panel
		badge.BorderSizePixel = 0
		badge.Font = Enum.Font.GothamBlack
		badge.Text = "0 PLAYERS"
		badge.TextColor3 = P.Gold
		badge.TextSize = 12
		badge.ZIndex = 7
		badge.Parent = panel
		UIStyle.addCorner(badge, 8)
		UIStyle.addBorder(badge, config.BorderColor, 1.4, 0.25)

		local btn = Instance.new("TextButton")
		btn.Name = config.ActionName .. "Button"
		btn.Size = UDim2.new(1, -24, 0, 44)
		btn.Position = UDim2.new(0, 12, 1, -56)
		btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = true
		btn.Font = Enum.Font.GothamBlack
		btn.Text = config.ButtonLabel
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.TextSize = 14
		btn.ZIndex = 8
		btn.Parent = panel

		UIStyle.addCorner(btn, 11)
		UIStyle.addGradient(btn, config.BtnTop, config.BtnBottom, 90)
		UIStyle.addBorder(btn, Color3.fromRGB(255, 255, 255), 2.0, 0.15)
		UIStyle.addSlopShadow(btn, 11, 3)
		UIStyle.addTextOutline(btn, P.InkDark, 1.8)

		btn.MouseButton1Click:Connect(function()
			if config.ActionName == "JoinRed" then
				self:_selectTeam("Red")
			elseif config.ActionName == "JoinBlue" then
				self:_selectTeam("Blue")
			elseif config.ActionName == "JoinPractice" then
				self:_selectPractice()
			end
		end)

		return badge
	end

	local redBadge = makeOptionCard({
		ActionName = "JoinRed",
		TitleText = "RED SQUAD",
		XPos = 20,
		BtnTop = Color3.fromRGB(246, 62, 74),
		BtnBottom = Color3.fromRGB(194, 28, 38),
		BorderColor = Color3.fromRGB(255, 162, 172),
		BgTop = Color3.fromRGB(98, 24, 38),
		BgBottom = Color3.fromRGB(52, 16, 26),
		RoleText = "MATCH  •  CRIMSON RED",
		ButtonLabel = "PLAY RED",
		TiltDeg = -1.0,
	})

	local blueBadge = makeOptionCard({
		ActionName = "JoinBlue",
		TitleText = "BLUE SQUAD",
		XPos = 274,
		BtnTop = Color3.fromRGB(56, 152, 255),
		BtnBottom = Color3.fromRGB(22, 92, 212),
		BorderColor = Color3.fromRGB(146, 214, 255),
		BgTop = Color3.fromRGB(22, 54, 118),
		BgBottom = Color3.fromRGB(16, 30, 68),
		RoleText = "MATCH  •  ROYAL BLUE",
		ButtonLabel = "PLAY BLUE",
		TiltDeg = 0.0,
	})

	local practiceBadge = makeOptionCard({
		ActionName = "JoinPractice",
		TitleText = "PRACTICE",
		XPos = 528,
		BtnTop = Color3.fromRGB(54, 206, 134),
		BtnBottom = Color3.fromRGB(22, 138, 92),
		BorderColor = Color3.fromRGB(168, 255, 212),
		BgTop = Color3.fromRGB(20, 64, 52),
		BgBottom = Color3.fromRGB(14, 38, 34),
		RoleText = "EMPTY STADIUM  •  NO GKS",
		ButtonLabel = "PRACTICE [T]",
		TiltDeg = 1.0,
	})
	practiceBadge.Text = "FREE DRILLS  •  [T] RESET"
	practiceBadge.TextColor3 = P.Lime

	-- Bottom Bar: Left Current Side | Center Add Bots Toggle | Right Stay in Lobby
	local currentLbl = Instance.new("TextLabel")
	currentLbl.Name = "CurrentSideLabel"
	currentLbl.Size = UDim2.new(0, 224, 0, 34)
	currentLbl.Position = UDim2.new(0, 20, 1, -48)
	currentLbl.BackgroundTransparency = 1
	currentLbl.Font = Enum.Font.GothamBlack
	currentLbl.TextXAlignment = Enum.TextXAlignment.Left
	currentLbl.Text = "CURRENT: LOBBY"
	currentLbl.TextColor3 = P.Cyan
	currentLbl.TextSize = 13
	currentLbl.ZIndex = 6
	currentLbl.Parent = card

	local botsToggleBtn = Instance.new("TextButton")
	botsToggleBtn.Name = "ToggleBotsButton"
	botsToggleBtn.Size = UDim2.new(0, 260, 0, 38)
	botsToggleBtn.Position = UDim2.new(0, 258, 1, -52)
	botsToggleBtn.BackgroundColor3 = Color3.fromRGB(34, 28, 66)
	botsToggleBtn.BorderSizePixel = 0
	botsToggleBtn.AutoButtonColor = true
	botsToggleBtn.Font = Enum.Font.GothamBlack
	botsToggleBtn.Text = "+ ADD 4V4 BOTS: OFF"
	botsToggleBtn.TextColor3 = Color3.fromRGB(220, 228, 246)
	botsToggleBtn.TextSize = 13
	botsToggleBtn.ZIndex = 6
	botsToggleBtn.Parent = card
	UIStyle.addCorner(botsToggleBtn, 10)
	local botsToggleStroke = UIStyle.addBorder(botsToggleBtn, P.Purple, 1.8, 0.10)
	UIStyle.addSlopShadow(botsToggleBtn, 10, 3)
	UIStyle.addTextOutline(botsToggleBtn, P.InkDark, 1.4)

	botsToggleBtn.MouseButton1Click:Connect(function()
		self.LobbyActionRemote:FireServer("ToggleBots")
	end)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "ClosePickerButton"
	closeBtn.Size = UDim2.new(0, 210, 0, 38)
	closeBtn.Position = UDim2.new(1, -230, 1, -52)
	closeBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = true
	closeBtn.Font = Enum.Font.GothamBlack
	closeBtn.Text = "STAY IN LOBBY [ESC]"
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.TextSize = 13
	closeBtn.ZIndex = 6
	closeBtn.Parent = card

	UIStyle.addCorner(closeBtn, 10)
	UIStyle.addGradient(closeBtn, Color3.fromRGB(92, 74, 156), Color3.fromRGB(58, 44, 108), 90)
	UIStyle.addBorder(closeBtn, P.Cyan, 1.8, 0.15)
	UIStyle.addSlopShadow(closeBtn, 10, 3)
	UIStyle.addTextOutline(closeBtn, P.InkDark, 1.4)

	closeBtn.MouseButton1Click:Connect(function()
		self:close(true)
	end)

	self.Gui = gui
	self.Backdrop = backdrop
	self.RedCountLabel = redBadge
	self.BlueCountLabel = blueBadge
	self.PracticeBadge = practiceBadge
	self.CurrentSideLabel = currentLbl
	self.BotsToggleBtn = botsToggleBtn
	self.BotsToggleStroke = botsToggleStroke
end

function LobbyDoorController:_bindInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if not self.IsOpen then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape and not gameProcessed then
			self:close(true)
		end
	end)
end

function LobbyDoorController:_refreshCounts()
	local redCount = 0
	local blueCount = 0
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InLobby") == true then
			continue
		end
		if p:GetAttribute("PracticeMode") == true then
			continue
		end
		local side = p:GetAttribute("TeamSide")
		if side == "Red" then
			redCount += 1
		elseif side == "Blue" then
			blueCount += 1
		end
	end

	local botsEnabled = Workspace:GetAttribute("BotsEnabled") == true
	if botsEnabled then
		self.RedCountLabel.Text = string.format("%d / 4  (+%d BOTS)", redCount, math.max(0, 4 - redCount))
		self.BlueCountLabel.Text = string.format("%d / 4  (+%d BOTS)", blueCount, math.max(0, 4 - blueCount))
		self.BotsToggleBtn.Text = "✓ 4V4 BOTS: ON (CLICK TO REMOVE)"
		self.BotsToggleBtn.BackgroundColor3 = Color3.fromRGB(28, 126, 78)
		self.BotsToggleBtn.TextColor3 = Color3.fromRGB(246, 255, 248)
		self.BotsToggleStroke.Color = P.Lime
	else
		self.RedCountLabel.Text = string.format("%d %s", redCount, if redCount == 1 then "PLAYER" else "PLAYERS")
		self.BlueCountLabel.Text = string.format("%d %s", blueCount, if blueCount == 1 then "PLAYER" else "PLAYERS")
		self.BotsToggleBtn.Text = "+ ADD 4V4 BOTS: OFF"
		self.BotsToggleBtn.BackgroundColor3 = Color3.fromRGB(36, 30, 70)
		self.BotsToggleBtn.TextColor3 = Color3.fromRGB(210, 220, 242)
		self.BotsToggleStroke.Color = P.Purple
	end

	local isPractice = self.LocalPlayer:GetAttribute("PracticeMode") == true
	local mySide = (self.LocalPlayer:GetAttribute("TeamSide") :: string?) or "Lobby"
	if isPractice then
		self.CurrentSideLabel.Text = "CURRENT: PRACTICE"
		self.CurrentSideLabel.TextColor3 = P.Lime
	elseif mySide == "Red" then
		self.CurrentSideLabel.Text = "CURRENT: RED SQUAD"
		self.CurrentSideLabel.TextColor3 = Config.Lobby.RedAccent
	elseif mySide == "Blue" then
		self.CurrentSideLabel.Text = "CURRENT: BLUE SQUAD"
		self.CurrentSideLabel.TextColor3 = Config.Lobby.BlueAccent
	else
		self.CurrentSideLabel.Text = "CURRENT: LOBBY"
		self.CurrentSideLabel.TextColor3 = P.Cyan
	end
end

function LobbyDoorController:open()
	if self.IsOpen or os.clock() < self.CooldownUntil then
		return
	end
	if self.LocalPlayer:GetAttribute("LockerRoomOpen") == true or self.LocalPlayer:GetAttribute("ShowpieceModalOpen") == true then
		return
	end

	self.IsOpen = true
	self.LocalPlayer:SetAttribute("SidePickerOpen", true)
	self:_refreshCounts()
	self.Backdrop.Visible = true

	if self.CameraController then
		self.WasMouseLocked = self.CameraController.MouseLocked == true
		self.CameraController:setOverrideActive(true)
		self.CameraController:setMouseLocked(false)
	end
end

function LobbyDoorController:close(applyStepBackCooldown: boolean?)
	if not self.IsOpen then
		return
	end

	self.IsOpen = false
	self.Backdrop.Visible = false
	self.LocalPlayer:SetAttribute("SidePickerOpen", false)
	if applyStepBackCooldown then
		self.CooldownUntil = os.clock() + 1.0
	end

	local cam = Workspace.CurrentCamera
	if cam then
		cam.FieldOfView = Config.Camera.FieldOfView
	end

	if self.CameraController then
		self.CameraController:setOverrideActive(false)
		self.CameraController:setMouseLocked(self.WasMouseLocked)
	end
end

function LobbyDoorController:_selectTeam(teamSide: string)
	self.LobbyActionRemote:FireServer("SelectTeam", teamSide)
	self.CooldownUntil = os.clock() + 1.5
	self:close(false)
end

function LobbyDoorController:_selectPractice()
	self.LobbyActionRemote:FireServer("EnterPractice", {})
	self.CooldownUntil = os.clock() + 1.5
	self:close(false)
end

function LobbyDoorController:update(_dt: number)
	if not self:_isInLobby() then
		if self.IsOpen then
			self:close(false)
		end
		return
	end

	local trigger = self:_findTriggerPart()
	local char = self.LocalPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not trigger or not root then
		return
	end

	if self.IsOpen then
		self:_refreshCounts()
		local dist = (root.Position - trigger.Position).Magnitude
		if dist > (TRIGGER_RADIUS + 3.0) then
			self:close(false)
		end
		return
	end

	if os.clock() >= self.CooldownUntil then
		local dist = (root.Position - trigger.Position).Magnitude
		if dist <= TRIGGER_RADIUS then
			self:open()
		end
	end
end

return LobbyDoorController
