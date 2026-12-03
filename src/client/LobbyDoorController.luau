--!strict
-- Walk-On "ENTER" Door Trigger & Colorful Arcade Side Picker UI:
-- Watches the local player's position relative to LobbyDressingRoom.EnterDoor.EnterDoorTrigger.
-- Stepping onto the pad opens a vibrant bordered Red / Blue team selection modal
-- with bright active buttons, live squad counts, and kit switching.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local UIStyle = require(script.Parent.UIStyle)

local LobbyDoorController = {}
LobbyDoorController.__index = LobbyDoorController

local P = UIStyle.Palette

function LobbyDoorController.new(lobbyActionRemote: RemoteEvent, cameraController: any)
	local self = setmetatable({}, LobbyDoorController)

	self.LobbyActionRemote = lobbyActionRemote
	self.CameraController = cameraController
	self.LocalPlayer = Players.LocalPlayer

	self.TriggerPad = nil :: BasePart?
	self.IsOpen = false
	self.RequireStepOff = false
	self.WasMouseLocked = false
	self.LastCountRefresh = 0

	self.ScreenGui = nil :: ScreenGui?
	self.Backdrop = nil :: Frame?
	self.RedCountLabel = nil :: TextLabel?
	self.BlueCountLabel = nil :: TextLabel?
	self.CurrentSideLabel = nil :: TextLabel?

	self:_buildUI()
	self:_bindInputs()

	task.spawn(function()
		local lobbyFolder = Workspace:WaitForChild("LobbyDressingRoom", 20)
		if not lobbyFolder then
			return
		end
		local enterDoor = lobbyFolder:WaitForChild("EnterDoor", 20)
		if not enterDoor then
			return
		end
		local pad = enterDoor:WaitForChild("EnterDoorTrigger", 20)
		if pad and pad:IsA("BasePart") then
			self.TriggerPad = pad
		end
	end)

	return self
end

function LobbyDoorController:_buildUI()
	local cfg = Config.Lobby
	local playerGui = self.LocalPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild("LobbySidePickerGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "LobbySidePickerGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 30
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(14, 10, 30)
	backdrop.BackgroundTransparency = 0.36
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = gui

	-- Vibrant colorful modal card with crisp border, soft glow & chunky drop shadow
	local card = Instance.new("Frame")
	card.Name = "SidePickerCard"
	card.Size = UDim2.new(0, 580, 0, 362)
	card.Position = UDim2.new(0.5, -290, 0.5, -181)
	card.BackgroundColor3 = P.BgDark
	card.BorderSizePixel = 0
	card.ZIndex = 4
	card.Parent = backdrop

	UIStyle.addCorner(card, 18)
	UIStyle.addGradient(card, Color3.fromRGB(40, 26, 86), Color3.fromRGB(20, 16, 46), 125)
	UIStyle.addBorder(card, P.Cyan, 2.8)
	UIStyle.addSoftGlow(card, P.Purple, 18, 7, 0.76)
	UIStyle.addSlopShadow(card, 18, 6)
	UIStyle.addTopGloss(card, 18, 4)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -40, 0, 36)
	title.Position = UDim2.new(0, 20, 0, 16)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.Text = "★  CHOOSE YOUR SIDE  ★"
	title.TextColor3 = P.Gold
	title.TextSize = 26
	title.Rotation = -0.8
	title.ZIndex = 6
	title.Parent = card
	UIStyle.addTextOutline(title, P.InkDark, 2.4)

	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, -40, 0, 22)
	subtitle.Position = UDim2.new(0, 20, 0, 54)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.GothamBold
	subtitle.Text = "PICK RED OR BLUE TO HIT THE PITCH!"
	subtitle.TextColor3 = P.Cyan
	subtitle.TextSize = 13
	subtitle.ZIndex = 6
	subtitle.Parent = card

	local function makeTeamCard(
		teamSide: string,
		xPos: number,
		btnTop: Color3,
		btnBottom: Color3,
		borderColor: Color3,
		bgTop: Color3,
		bgBottom: Color3,
		roleText: string,
		tiltDeg: number
	): TextLabel
		local panel = Instance.new("Frame")
		panel.Name = teamSide .. "Option"
		panel.Size = UDim2.new(0, 256, 0, 196)
		panel.Position = UDim2.new(0, xPos, 0, 92)
		panel.BackgroundColor3 = bgTop
		panel.BorderSizePixel = 0
		panel.ZIndex = 5
		panel.Parent = card

		UIStyle.addCorner(panel, 14)
		UIStyle.addGradient(panel, bgTop, bgBottom, 90)
		UIStyle.addBorder(panel, borderColor, 2.4)
		UIStyle.addSoftGlow(panel, btnTop, 14, 4, 0.82)
		UIStyle.addSlopShadow(panel, 14, 4)

		local topBar = Instance.new("Frame")
		topBar.Size = UDim2.new(1, 0, 0, 10)
		topBar.BackgroundColor3 = btnTop
		topBar.BorderSizePixel = 0
		topBar.ZIndex = 6
		topBar.Parent = panel
		UIStyle.addCorner(topBar, 14)

		local teamTitle = Instance.new("TextLabel")
		teamTitle.Size = UDim2.new(1, -20, 0, 34)
		teamTitle.Position = UDim2.new(0, 10, 0, 22)
		teamTitle.BackgroundTransparency = 1
		teamTitle.Font = Enum.Font.GothamBlack
		teamTitle.Text = string.upper(teamSide) .. " SQUAD"
		teamTitle.TextColor3 = P.Text
		teamTitle.TextSize = 24
		teamTitle.Rotation = tiltDeg
		teamTitle.ZIndex = 6
		teamTitle.Parent = panel
		UIStyle.addTextOutline(teamTitle, P.InkDark, 2.0)

		local roleLbl = Instance.new("TextLabel")
		roleLbl.Size = UDim2.new(1, -20, 0, 20)
		roleLbl.Position = UDim2.new(0, 10, 0, 56)
		roleLbl.BackgroundTransparency = 1
		roleLbl.Font = Enum.Font.GothamBlack
		roleLbl.Text = roleText
		roleLbl.TextColor3 = borderColor
		roleLbl.TextSize = 12
		roleLbl.ZIndex = 6
		roleLbl.Parent = panel

		local countBadge = Instance.new("TextLabel")
		countBadge.Name = "CountBadge"
		countBadge.Size = UDim2.new(0, 156, 0, 32)
		countBadge.Position = UDim2.new(0.5, -78, 0, 88)
		countBadge.BackgroundColor3 = Color3.fromRGB(22, 18, 46)
		countBadge.BorderSizePixel = 0
		countBadge.Font = Enum.Font.GothamBlack
		countBadge.Text = "0 PLAYERS"
		countBadge.TextColor3 = P.Gold
		countBadge.TextSize = 14
		countBadge.ZIndex = 6
		countBadge.Parent = panel
		UIStyle.addCorner(countBadge, 9)
		UIStyle.addBorder(countBadge, borderColor, 1.5, 0.25)

		local btn = Instance.new("TextButton")
		btn.Name = "Join" .. teamSide .. "Button"
		btn.Size = UDim2.new(1, -28, 0, 46)
		btn.Position = UDim2.new(0, 14, 1, -58)
		btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = true
		btn.Font = Enum.Font.GothamBlack
		btn.Text = "JOIN " .. string.upper(teamSide) .. " ▶"
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.TextSize = 17
		btn.ZIndex = 7
		btn.Parent = panel

		UIStyle.addCorner(btn, 11)
		UIStyle.addGradient(btn, btnTop, btnBottom, 90)
		UIStyle.addBorder(btn, Color3.fromRGB(255, 255, 255), 2.0, 0.15)
		UIStyle.addSlopShadow(btn, 11, 3)
		UIStyle.addTextOutline(btn, P.InkDark, 1.8)

		btn.MouseButton1Click:Connect(function()
			self:_selectTeam(teamSide)
		end)

		return countBadge
	end

	local redCountLbl = makeTeamCard(
		"Red",
		24,
		Color3.fromRGB(246, 62, 74),
		Color3.fromRGB(194, 28, 38),
		Color3.fromRGB(255, 162, 172),
		Color3.fromRGB(98, 24, 38),
		Color3.fromRGB(52, 16, 26),
		"HOME KIT  •  CRIMSON RED",
		-1.2
	)
	local blueCountLbl = makeTeamCard(
		"Blue",
		300,
		Color3.fromRGB(56, 152, 255),
		Color3.fromRGB(22, 92, 212),
		Color3.fromRGB(146, 214, 255),
		Color3.fromRGB(22, 54, 118),
		Color3.fromRGB(16, 30, 68),
		"AWAY KIT  •  ROYAL BLUE",
		1.2
	)

	local currentLbl = Instance.new("TextLabel")
	currentLbl.Size = UDim2.new(0, 270, 0, 34)
	currentLbl.Position = UDim2.new(0, 24, 1, -50)
	currentLbl.BackgroundTransparency = 1
	currentLbl.Font = Enum.Font.GothamBlack
	currentLbl.TextXAlignment = Enum.TextXAlignment.Left
	currentLbl.Text = "CURRENT: LOBBY"
	currentLbl.TextColor3 = P.Muted
	currentLbl.TextSize = 13
	currentLbl.ZIndex = 6
	currentLbl.Parent = card

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "ClosePickerButton"
	closeBtn.Size = UDim2.new(0, 200, 0, 38)
	closeBtn.Position = UDim2.new(1, -224, 1, -52)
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

	local _ = cfg
	self.ScreenGui = gui
	self.Backdrop = backdrop
	self.RedCountLabel = redCountLbl
	self.BlueCountLabel = blueCountLbl
	self.CurrentSideLabel = currentLbl
end

function LobbyDoorController:_bindInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if not self.IsOpen then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			self:close(true)
		end
	end)
end

function LobbyDoorController:_refreshCounts()
	local redCount = 0
	local blueCount = 0
	for _, player in Players:GetPlayers() do
		local side = (player:GetAttribute("TeamSide") :: string?) or "Lobby"
		if side == "Red" then
			redCount += 1
		elseif side == "Blue" then
			blueCount += 1
		end
	end

	if self.RedCountLabel then
		self.RedCountLabel.Text = string.format("%d %s", redCount, if redCount == 1 then "PLAYER" else "PLAYERS")
	end
	if self.BlueCountLabel then
		self.BlueCountLabel.Text = string.format("%d %s", blueCount, if blueCount == 1 then "PLAYER" else "PLAYERS")
	end
	if self.CurrentSideLabel then
		local mySide = (self.LocalPlayer:GetAttribute("TeamSide") :: string?) or "Lobby"
		self.CurrentSideLabel.Text = "CURRENT: " .. string.upper(mySide)
	end
end

function LobbyDoorController:_selectTeam(teamSide: string)
	self.LobbyActionRemote:FireServer("SelectTeam", teamSide)
	self:close(true)
end

function LobbyDoorController:open()
	if self.IsOpen then
		return
	end
	self.IsOpen = true
	self:_refreshCounts()

	if self.Backdrop then
		self.Backdrop.Visible = true
	end

	if self.CameraController then
		self.WasMouseLocked = self.CameraController.MouseLocked == true
		if self.CameraController.MouseLocked then
			self.CameraController:toggleMouseLock()
		end
	end
end

function LobbyDoorController:close(requireStepOff: boolean?)
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	if requireStepOff then
		self.RequireStepOff = true
	end

	if self.Backdrop then
		self.Backdrop.Visible = false
	end

	if self.CameraController and self.WasMouseLocked and not self.CameraController.MouseLocked then
		self.CameraController:toggleMouseLock()
	end
end

function LobbyDoorController:update(_dt: number)
	local pad = self.TriggerPad
	if not pad or not pad.Parent then
		return
	end

	local char = self.LocalPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not root then
		if self.IsOpen then
			self:close(false)
		end
		return
	end

	local localPos = pad.CFrame:PointToObjectSpace(root.Position)
	local halfX = pad.Size.X * 0.5
	local halfZ = pad.Size.Z * 0.5

	local onPad = (math.abs(localPos.X) <= (halfX + 0.5))
		and (math.abs(localPos.Z) <= (halfZ + 0.5))
		and (localPos.Y >= -1.0 and localPos.Y <= 7.0)

	local steppedClearlyOff = (math.abs(localPos.X) > (halfX + 2.0))
		or (math.abs(localPos.Z) > (halfZ + 2.0))
		or (localPos.Y < -2.0 or localPos.Y > 9.0)

	if self.RequireStepOff then
		if steppedClearlyOff then
			self.RequireStepOff = false
		end
	elseif onPad and not self.IsOpen then
		self:open()
	elseif self.IsOpen and steppedClearlyOff then
		self:close(false)
	end

	if self.IsOpen then
		local now = os.clock()
		if (now - self.LastCountRefresh) >= 0.4 then
			self.LastCountRefresh = now
			self:_refreshCounts()
		end
	end
end

return LobbyDoorController
