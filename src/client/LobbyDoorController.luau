--!strict
-- Minimal Cozy "Animal Crossing" Walk-On ENTER Mode Picker Pop-Up:
-- Watches the local player's position relative to LobbyDressingRoom.EnterDoor.EnterDoorTrigger
-- (with recursive attribute lookup + doorway world-position fallback so it can never miss),
-- AND provides a clean Lobby-only "Play Match / Practice [M]" quick pill button as a backup.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local UIStyle = require(script.Parent.UIStyle)

local LobbyDoorController = {}
LobbyDoorController.__index = LobbyDoorController

local C = UIStyle.Cozy

function LobbyDoorController.new(lobbyActionRemote: RemoteEvent, cameraController: any)
	local self = setmetatable({}, LobbyDoorController)
	self.LobbyActionRemote = lobbyActionRemote
	self.CameraController = cameraController
	self.LocalPlayer = Players.LocalPlayer

	self.IsOpen = false
	self.CooldownUntil = 0
	self.WasMouseLocked = true
	self.TriggerPart = nil :: BasePart?
	self.LastTriggerScan = 0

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
	if doorFolder then
		local trig = doorFolder:FindFirstChild("EnterDoorTrigger")
		if trig and trig:IsA("BasePart") then
			self.TriggerPart = trig
			return trig
		end
	end

	local now = os.clock()
	if (now - self.LastTriggerScan) >= 0.5 then
		self.LastTriggerScan = now
		for _, desc in lobby:GetDescendants() do
			if desc:IsA("BasePart") and (desc.Name == "EnterDoorTrigger" or desc:GetAttribute("IsEnterDoorTrigger") == true) then
				self.TriggerPart = desc
				return desc
			end
		end
	end
	return nil
end

function LobbyDoorController:_isInLobby(): boolean
	if self.LocalPlayer:GetAttribute("PracticeMode") == true then
		return false
	end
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

	-- Subtle cozy Lobby quick-entry pill at bottom-center (also bound to [M])
	local quickPlayBtn = Instance.new("TextButton")
	quickPlayBtn.Name = "LobbyQuickPlayButton"
	quickPlayBtn.AnchorPoint = Vector2.new(0.5, 1)
	quickPlayBtn.Size = UDim2.new(0, 214, 0, 38)
	quickPlayBtn.Position = UDim2.new(0.5, 0, 1, -18)
	quickPlayBtn.BackgroundColor3 = C.Sage
	quickPlayBtn.BorderSizePixel = 0
	quickPlayBtn.AutoButtonColor = true
	quickPlayBtn.Font = Enum.Font.FredokaOne
	quickPlayBtn.Text = "Enter Pitch  [M]"
	quickPlayBtn.TextColor3 = C.White
	quickPlayBtn.TextSize = 15
	quickPlayBtn.Visible = false
	quickPlayBtn.ZIndex = 4
	quickPlayBtn.Parent = gui
	UIStyle.addCorner(quickPlayBtn, 19)
	UIStyle.addBorder(quickPlayBtn, C.SageDark, 1.8, 0.20)
	UIStyle.addCozyShadow(quickPlayBtn, 19, 3, 0.80)

	quickPlayBtn.MouseButton1Click:Connect(function()
		self.CooldownUntil = 0
		self:open()
	end)

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(58, 48, 38)
	backdrop.BackgroundTransparency = 0.56
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = gui

	local card = Instance.new("Frame")
	card.Name = "SidePickerCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Size = UDim2.new(0, 744, 0, 352)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.BackgroundColor3 = C.Cream
	card.BorderSizePixel = 0
	card.ZIndex = 4
	card.Parent = backdrop
	UIStyle.styleCozyCard(card, 24, C.Border, 5)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -40, 0, 34)
	title.Position = UDim2.new(0, 20, 0, 18)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.Text = "Choose Where to Play"
	title.TextColor3 = C.Cocoa
	title.TextSize = 26
	title.ZIndex = 6
	title.Parent = card

	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, -40, 0, 18)
	subtitle.Position = UDim2.new(0, 20, 0, 52)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.GothamBold
	subtitle.Text = "Join a live match on Red or Blue, or warm up in the open Practice Field"
	subtitle.TextColor3 = C.CocoaSoft
	subtitle.TextSize = 12
	subtitle.ZIndex = 6
	subtitle.Parent = card

	local function makeOptionCard(spec: {
		ActionName: string,
		TitleText: string,
		XPos: number,
		BtnColor: Color3,
		BtnBorder: Color3,
		CardTint: Color3,
		AccentColor: Color3,
		RoleText: string,
		ButtonLabel: string,
	}): TextLabel
		local panel = Instance.new("Frame")
		panel.Name = spec.ActionName .. "Panel"
		panel.Size = UDim2.new(0, 222, 0, 198)
		panel.Position = UDim2.new(0, spec.XPos, 0, 82)
		panel.BackgroundColor3 = spec.CardTint
		panel.BorderSizePixel = 0
		panel.ZIndex = 5
		panel.Parent = card
		UIStyle.addCorner(panel, 18)
		UIStyle.addBorder(panel, spec.AccentColor, 1.8, 0.30)

		local pillDot = Instance.new("Frame")
		pillDot.Size = UDim2.new(0, 44, 0, 6)
		pillDot.Position = UDim2.new(0.5, -22, 0, 12)
		pillDot.BackgroundColor3 = spec.AccentColor
		pillDot.BorderSizePixel = 0
		pillDot.ZIndex = 6
		pillDot.Parent = panel
		UIStyle.addCorner(pillDot, 3)

		local teamTitle = Instance.new("TextLabel")
		teamTitle.Size = UDim2.new(1, -16, 0, 28)
		teamTitle.Position = UDim2.new(0, 8, 0, 26)
		teamTitle.BackgroundTransparency = 1
		teamTitle.Font = Enum.Font.FredokaOne
		teamTitle.Text = spec.TitleText
		teamTitle.TextColor3 = C.Cocoa
		teamTitle.TextSize = 21
		teamTitle.ZIndex = 7
		teamTitle.Parent = panel

		local roleLbl = Instance.new("TextLabel")
		roleLbl.Size = UDim2.new(1, -14, 0, 18)
		roleLbl.Position = UDim2.new(0, 7, 0, 56)
		roleLbl.BackgroundTransparency = 1
		roleLbl.Font = Enum.Font.GothamBold
		roleLbl.Text = spec.RoleText
		roleLbl.TextColor3 = C.CocoaSoft
		roleLbl.TextSize = 11
		roleLbl.ZIndex = 7
		roleLbl.Parent = panel

		local badge = Instance.new("TextLabel")
		badge.Name = "InfoBadge"
		badge.Size = UDim2.new(0, 168, 0, 28)
		badge.Position = UDim2.new(0.5, -84, 0, 86)
		badge.BackgroundColor3 = C.Cream
		badge.BorderSizePixel = 0
		badge.Font = Enum.Font.GothamBlack
		badge.Text = "0 PLAYERS"
		badge.TextColor3 = C.Cocoa
		badge.TextSize = 11
		badge.ZIndex = 7
		badge.Parent = panel
		UIStyle.addCorner(badge, 14)
		UIStyle.addBorder(badge, C.BorderSoft, 1.4, 0.15)

		local btn = Instance.new("TextButton")
		btn.Name = spec.ActionName .. "Button"
		btn.Size = UDim2.new(1, -28, 0, 42)
		btn.Position = UDim2.new(0, 14, 1, -54)
		btn.BackgroundColor3 = spec.BtnColor
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = true
		btn.Font = Enum.Font.FredokaOne
		btn.Text = spec.ButtonLabel
		btn.TextColor3 = C.White
		btn.TextSize = 16
		btn.ZIndex = 8
		btn.Parent = panel
		UIStyle.addCorner(btn, 21)
		UIStyle.addBorder(btn, spec.BtnBorder, 1.6, 0.25)
		UIStyle.addCozyShadow(btn, 21, 3, 0.82)

		btn.MouseButton1Click:Connect(function()
			if spec.ActionName == "JoinRed" then
				self:_selectTeam("Red")
			elseif spec.ActionName == "JoinBlue" then
				self:_selectTeam("Blue")
			elseif spec.ActionName == "JoinPractice" then
				self:_selectPractice()
			end
		end)

		return badge
	end

	local redBadge = makeOptionCard({
		ActionName = "JoinRed",
		TitleText = "Red Squad",
		XPos = 22,
		BtnColor = C.Coral,
		BtnBorder = C.CoralDark,
		CardTint = C.CoralSoft,
		AccentColor = C.Coral,
		RoleText = "Live Match • Red Kit",
		ButtonLabel = "Play Red",
	})

	local blueBadge = makeOptionCard({
		ActionName = "JoinBlue",
		TitleText = "Blue Squad",
		XPos = 261,
		BtnColor = C.Sky,
		BtnBorder = C.SkyDark,
		CardTint = C.SkySoft,
		AccentColor = C.Sky,
		RoleText = "Live Match • Blue Kit",
		ButtonLabel = "Play Blue",
	})

	local practiceBadge = makeOptionCard({
		ActionName = "JoinPractice",
		TitleText = "Practice",
		XPos = 500,
		BtnColor = C.Sage,
		BtnBorder = C.SageDark,
		CardTint = C.SageSoft,
		AccentColor = C.Sage,
		RoleText = "Open Field • No Fans",
		ButtonLabel = "Practice",
	})
	practiceBadge.Text = "Free Drills • [T] Reset"
	practiceBadge.TextColor3 = C.SageDark

	local currentLbl = Instance.new("TextLabel")
	currentLbl.Name = "CurrentSideLabel"
	currentLbl.Size = UDim2.new(0, 340, 0, 34)
	currentLbl.Position = UDim2.new(0, 26, 1, -50)
	currentLbl.BackgroundTransparency = 1
	currentLbl.Font = Enum.Font.GothamBold
	currentLbl.TextXAlignment = Enum.TextXAlignment.Left
	currentLbl.Text = "Currently in: Lobby"
	currentLbl.TextColor3 = C.CocoaSoft
	currentLbl.TextSize = 13
	currentLbl.ZIndex = 6
	currentLbl.Parent = card

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "ClosePickerButton"
	closeBtn.Size = UDim2.new(0, 196, 0, 38)
	closeBtn.Position = UDim2.new(1, -220, 1, -52)
	closeBtn.BackgroundColor3 = C.CreamAlt
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = true
	closeBtn.Font = Enum.Font.FredokaOne
	closeBtn.Text = "Stay in Lobby [ESC]"
	closeBtn.TextColor3 = C.Cocoa
	closeBtn.TextSize = 14
	closeBtn.ZIndex = 6
	closeBtn.Parent = card
	UIStyle.addCorner(closeBtn, 19)
	UIStyle.addBorder(closeBtn, C.Border, 1.8, 0.10)

	closeBtn.MouseButton1Click:Connect(function()
		self:close(true)
	end)

	self.Gui = gui
	self.QuickPlayButton = quickPlayBtn
	self.Backdrop = backdrop
	self.RedCountLabel = redBadge
	self.BlueCountLabel = blueBadge
	self.PracticeBadge = practiceBadge
	self.CurrentSideLabel = currentLbl
end

function LobbyDoorController:_bindInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape and self.IsOpen then
			self:close(true)
			return
		end
		if input.KeyCode == Enum.KeyCode.M and self:_isInLobby() then
			if self.IsOpen then
				self:close(true)
			else
				self.CooldownUntil = 0
				self:open()
			end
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

	self.RedCountLabel.Text = string.format("%d %s", redCount, if redCount == 1 then "Player" else "Players")
	self.BlueCountLabel.Text = string.format("%d %s", blueCount, if blueCount == 1 then "Player" else "Players")

	local isPractice = self.LocalPlayer:GetAttribute("PracticeMode") == true
	local mySide = (self.LocalPlayer:GetAttribute("TeamSide") :: string?) or "Lobby"
	if isPractice then
		self.CurrentSideLabel.Text = "Currently in: Practice Field"
		self.CurrentSideLabel.TextColor3 = C.SageDark
	elseif mySide == "Red" then
		self.CurrentSideLabel.Text = "Currently in: Red Squad"
		self.CurrentSideLabel.TextColor3 = C.CoralDark
	elseif mySide == "Blue" then
		self.CurrentSideLabel.Text = "Currently in: Blue Squad"
		self.CurrentSideLabel.TextColor3 = C.SkyDark
	else
		self.CurrentSideLabel.Text = "Currently in: Lobby"
		self.CurrentSideLabel.TextColor3 = C.CocoaSoft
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
	self.QuickPlayButton.Visible = false

	if self.CameraController then
		self.WasMouseLocked = self.CameraController.MouseLocked == true
		if self.CameraController.setCursorUnlocked then
			self.CameraController:setCursorUnlocked(true)
		elseif self.CameraController.setMouseLocked then
			self.CameraController:setMouseLocked(false)
		end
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
		self.CooldownUntil = os.clock() + 1.25
	end

	local cam = Workspace.CurrentCamera
	if cam then
		cam.FieldOfView = Config.Camera.FieldOfView
	end

	if self.CameraController then
		if self.CameraController.setCursorUnlocked then
			self.CameraController:setCursorUnlocked(false)
		end
		if self.CameraController.setMouseLocked then
			self.CameraController:setMouseLocked(self.WasMouseLocked)
		end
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
	local inLobby = self:_isInLobby()
	if not inLobby then
		self.QuickPlayButton.Visible = false
		if self.IsOpen then
			self:close(false)
		end
		return
	end

	local otherModalOpen = self.LocalPlayer:GetAttribute("LockerRoomOpen") == true
		or self.LocalPlayer:GetAttribute("ShowpieceModalOpen") == true
	self.QuickPlayButton.Visible = (not self.IsOpen) and (not otherModalOpen)

	local char = self.LocalPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not root then
		return
	end

	local trigger = self:_findTriggerPart()
	local onPad = false
	local farFromPad = false

	if trigger then
		local localPos = trigger.CFrame:PointToObjectSpace(root.Position)
		local halfX = trigger.Size.X * 0.5
		local halfZ = trigger.Size.Z * 0.5
		local flatDist = Vector3.new(root.Position.X - trigger.Position.X, 0, root.Position.Z - trigger.Position.Z).Magnitude
		onPad = (math.abs(localPos.X) <= (halfX + 2.5)
			and math.abs(localPos.Z) <= (halfZ + 2.8)
			and localPos.Y >= -4.0
			and localPos.Y <= 14.0)
			or (flatDist <= 7.5)
		farFromPad = flatDist > (math.max(halfX, halfZ) + 12.0)
	else
		-- Exact world-coordinate fallback for the ENTER doorway pad
		local center = Config.Lobby.Center
		local padPos = Vector3.new(center.X, center.Y, center.Z - (Config.Lobby.Radius or 56) + 6.3)
		local flatDist = Vector3.new(root.Position.X - padPos.X, 0, root.Position.Z - padPos.Z).Magnitude
		onPad = flatDist <= 7.5
		farFromPad = flatDist > 16.0
	end

	if self.IsOpen then
		self:_refreshCounts()
		if farFromPad then
			self:close(false)
		end
		return
	end

	if os.clock() >= self.CooldownUntil and onPad then
		self:open()
	end
end

return LobbyDoorController
