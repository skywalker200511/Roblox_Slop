--!strict
-- Walk-On "ENTER" Door Trigger & White-Themed Red/Blue Side Picker UI:
-- Watches the local player's position relative to LobbyDressingRoom.EnterDoor.EnterDoorTrigger.
-- Stepping onto the pad opens a clean white & soft Red/Blue team selection modal
-- showing live squad counts, unlocks the cursor cleanly, and sends SelectTeam to
-- the server to switch your kit and enter the match.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local LobbyDoorController = {}
LobbyDoorController.__index = LobbyDoorController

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
	backdrop.BackgroundColor3 = Color3.fromRGB(16, 22, 32)
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = gui

	-- Clean bright white modal card
	local card = Instance.new("Frame")
	card.Name = "SidePickerCard"
	card.Size = UDim2.new(0, 560, 0, 344)
	card.Position = UDim2.new(0.5, -280, 0.5, -172)
	card.BackgroundColor3 = Color3.fromRGB(246, 248, 252)
	card.BorderSizePixel = 0
	card.Parent = backdrop

	local cardCorner = Instance.new("UICorner")
	cardCorner.CornerRadius = UDim.new(0, 16)
	cardCorner.Parent = card

	local cardStroke = Instance.new("UIStroke")
	cardStroke.Color = Color3.fromRGB(196, 204, 216)
	cardStroke.Thickness = 2
	cardStroke.Parent = card

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -40, 0, 34)
	title.Position = UDim2.new(0, 20, 0, 18)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.Text = "CHOOSE YOUR SIDE"
	title.TextColor3 = Color3.fromRGB(34, 40, 52)
	title.TextSize = 26
	title.Parent = card

	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, -40, 0, 22)
	subtitle.Position = UDim2.new(0, 20, 0, 52)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.GothamBold
	subtitle.Text = "PICK RED OR BLUE TO EQUIP YOUR MATCHDAY KIT"
	subtitle.TextColor3 = Color3.fromRGB(108, 118, 136)
	subtitle.TextSize = 13
	subtitle.Parent = card

	local function makeTeamCard(
		teamSide: string,
		xPos: number,
		primaryColor: Color3,
		subTextColor: Color3,
		bgTint: Color3,
		roleText: string
	): TextLabel
		local panel = Instance.new("Frame")
		panel.Name = teamSide .. "Option"
		panel.Size = UDim2.new(0, 248, 0, 188)
		panel.Position = UDim2.new(0, xPos, 0, 90)
		panel.BackgroundColor3 = bgTint
		panel.BorderSizePixel = 0
		panel.Parent = card

		local pc = Instance.new("UICorner")
		pc.CornerRadius = UDim.new(0, 12)
		pc.Parent = panel

		local ps = Instance.new("UIStroke")
		ps.Color = primaryColor
		ps.Thickness = 2
		ps.Parent = panel

		local topBar = Instance.new("Frame")
		topBar.Size = UDim2.new(1, 0, 0, 8)
		topBar.BackgroundColor3 = primaryColor
		topBar.BorderSizePixel = 0
		topBar.Parent = panel
		local tc = Instance.new("UICorner")
		tc.CornerRadius = UDim.new(0, 12)
		tc.Parent = topBar

		local teamTitle = Instance.new("TextLabel")
		teamTitle.Size = UDim2.new(1, -20, 0, 34)
		teamTitle.Position = UDim2.new(0, 10, 0, 20)
		teamTitle.BackgroundTransparency = 1
		teamTitle.Font = Enum.Font.GothamBlack
		teamTitle.Text = string.upper(teamSide) .. " SQUAD"
		teamTitle.TextColor3 = Color3.fromRGB(34, 40, 52)
		teamTitle.TextSize = 23
		teamTitle.Parent = panel

		local roleLbl = Instance.new("TextLabel")
		roleLbl.Size = UDim2.new(1, -20, 0, 20)
		roleLbl.Position = UDim2.new(0, 10, 0, 54)
		roleLbl.BackgroundTransparency = 1
		roleLbl.Font = Enum.Font.GothamBold
		roleLbl.Text = roleText
		roleLbl.TextColor3 = subTextColor
		roleLbl.TextSize = 13
		roleLbl.Parent = panel

		local countBadge = Instance.new("TextLabel")
		countBadge.Name = "CountBadge"
		countBadge.Size = UDim2.new(0, 148, 0, 30)
		countBadge.Position = UDim2.new(0.5, -74, 0, 86)
		countBadge.BackgroundColor3 = Color3.fromRGB(252, 253, 255)
		countBadge.BorderSizePixel = 0
		countBadge.Font = Enum.Font.GothamBold
		countBadge.Text = "0 PLAYERS"
		countBadge.TextColor3 = Color3.fromRGB(56, 64, 78)
		countBadge.TextSize = 14
		countBadge.Parent = panel
		local cc = Instance.new("UICorner")
		cc.CornerRadius = UDim.new(0, 8)
		cc.Parent = countBadge

		local btn = Instance.new("TextButton")
		btn.Name = "Join" .. teamSide .. "Button"
		btn.Size = UDim2.new(1, -28, 0, 44)
		btn.Position = UDim2.new(0, 14, 1, -56)
		btn.BackgroundColor3 = primaryColor
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = true
		btn.Font = Enum.Font.GothamBlack
		btn.Text = "JOIN " .. string.upper(teamSide)
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.TextSize = 17
		btn.Parent = panel

		local bc = Instance.new("UICorner")
		bc.CornerRadius = UDim.new(0, 10)
		bc.Parent = btn

		btn.MouseButton1Click:Connect(function()
			self:_selectTeam(teamSide)
		end)

		return countBadge
	end

	local redCountLbl = makeTeamCard("Red", 24, cfg.RedColor, Color3.fromRGB(178, 62, 68), Color3.fromRGB(250, 234, 236), "HOME KIT  •  SOFT RED")
	local blueCountLbl = makeTeamCard("Blue", 288, cfg.BlueColor, Color3.fromRGB(52, 114, 184), Color3.fromRGB(230, 240, 250), "AWAY KIT  •  SOFT BLUE")

	local currentLbl = Instance.new("TextLabel")
	currentLbl.Size = UDim2.new(0, 270, 0, 34)
	currentLbl.Position = UDim2.new(0, 24, 1, -48)
	currentLbl.BackgroundTransparency = 1
	currentLbl.Font = Enum.Font.GothamBold
	currentLbl.TextXAlignment = Enum.TextXAlignment.Left
	currentLbl.Text = "CURRENT: LOBBY"
	currentLbl.TextColor3 = Color3.fromRGB(98, 110, 128)
	currentLbl.TextSize = 13
	currentLbl.Parent = card

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "ClosePickerButton"
	closeBtn.Size = UDim2.new(0, 190, 0, 36)
	closeBtn.Position = UDim2.new(1, -214, 1, -49)
	closeBtn.BackgroundColor3 = Color3.fromRGB(224, 230, 240)
	closeBtn.BorderSizePixel = 0
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.Text = "STAY IN LOBBY (ESC)"
	closeBtn.TextColor3 = Color3.fromRGB(48, 56, 70)
	closeBtn.TextSize = 13
	closeBtn.Parent = card

	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 8)
	closeCorner.Parent = closeBtn

	closeBtn.MouseButton1Click:Connect(function()
		self:close(true)
	end)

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
