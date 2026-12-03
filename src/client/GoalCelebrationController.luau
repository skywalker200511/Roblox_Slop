--!strict
-- Tasks 20, 21, 22 & 23 (Client): Post-Goal Scorer Camera Focus, 'G' Key Trigger,
-- Hold 'G' Radial Emote Wheel, and Teammate Celebration Sync.
-- - Smoothly sweeps all on-pitch players' cameras onto the goal scorer during the
--   post-goal celebration window
-- - Tap [G] to immediately perform the scorer's equipped celebration (and sync
--   all teammates on the scoring team, even if they haven't unlocked it)
-- - Hold [G] (>= 0.20s) to open a vibrant UIStyle radial emote wheel displaying
--   all of the scorer's unlocked celebrations; point & release [G] (or click)
--   to perform that celebration with the whole squad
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
local HOLD_WHEEL_THRESHOLD = 0.20
local WHEEL_DEADZONE_PX = 28

local RARITY_ACCENTS: { [string]: Color3 } = {
	Free = Color3.fromRGB(132, 184, 232),
	Common = P.Lime,
	Rare = P.Cyan,
	Epic = P.Pink,
	Legendary = P.Gold,
}

local RARITY_ORDER: { [string]: number } = {
	Legendary = 1,
	Epic = 2,
	Rare = 3,
	Common = 4,
	Free = 5,
}

type WheelSlotUI = {
	Item: CosmeticsConfig.CosmeticItem,
	Button: TextButton,
	Grad: UIGradient,
	Stroke: UIStroke,
	Accent: Color3,
	BasePos: UDim2,
	Angle: number,
}

function GoalCelebrationController.new(
	cameraController: any,
	actionRemote: RemoteEvent,
	dataSyncRemote: RemoteEvent
)
	local self = setmetatable({}, GoalCelebrationController)
	self.CameraController = cameraController
	self.ActionRemote = actionRemote
	self.DataSyncRemote = dataSyncRemote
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

	-- Owned celebrations & equipped celebration (synced from PlayerDataSync)
	self.Owned = {} :: { [string]: boolean }
	for _, item in CosmeticsConfig.Items do
		if CosmeticsConfig.isFreeItem(item.Id) then
			self.Owned[item.Id] = true
		end
	end
	self.EquippedCelebration = (self.LocalPlayer:GetAttribute("Celebration") :: string?) or "cel_default_hop"

	-- Hold-G Radial Emote Wheel state
	self.GHeld = false
	self.GDownAt = 0
	self.WheelOpen = false
	self.WheelOpenedForPress = false
	self.WasMouseLockedBeforeWheel = true
	self.WheelSlots = {} :: { WheelSlotUI }
	self.HoveredSlotIndex = nil :: number?

	self:_buildUI()
	self:_bindInputs()

	dataSyncRemote.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		if typeof(payload.owned) == "table" then
			self.Owned = payload.owned
		end
		if typeof(payload.loadout) == "table" and typeof(payload.loadout.Celebration) == "string" then
			self.EquippedCelebration = payload.loadout.Celebration
		end
		if self.WheelOpen then
			self:_rebuildWheelSlots()
		end
	end)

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
	gui.DisplayOrder = 31
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- =========================================================================
	-- 1. BOTTOM SCORER CELEBRATION PROMPT BANNER
	-- =========================================================================
	local promptCard = Instance.new("Frame")
	promptCard.Name = "ScorerBanner"
	promptCard.Size = UDim2.new(0, 480, 0, 62)
	promptCard.Position = UDim2.new(0.5, -240, 1, -88)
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
	subLabel.Position = UDim2.new(0, 12, 0, 35)
	subLabel.BackgroundTransparency = 1
	subLabel.Font = Enum.Font.GothamBlack
	subLabel.Text = "TAP [G] CELEBRATE  •  HOLD [G] EMOTE WHEEL"
	subLabel.TextColor3 = P.Cyan
	subLabel.TextSize = 12
	subLabel.ZIndex = 8
	subLabel.Parent = promptCard

	-- =========================================================================
	-- 2. HOLD [G] RADIAL EMOTE WHEEL OVERLAY
	-- =========================================================================
	local wheelOverlay = Instance.new("Frame")
	wheelOverlay.Name = "EmoteWheelOverlay"
	wheelOverlay.Size = UDim2.fromScale(1, 1)
	wheelOverlay.BackgroundColor3 = Color3.fromRGB(10, 6, 24)
	wheelOverlay.BackgroundTransparency = 0.56
	wheelOverlay.BorderSizePixel = 0
	wheelOverlay.Visible = false
	wheelOverlay.ZIndex = 10
	wheelOverlay.Parent = gui

	local wheelRoot = Instance.new("Frame")
	wheelRoot.Name = "WheelRoot"
	wheelRoot.Size = UDim2.new(0, 480, 0, 480)
	wheelRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	wheelRoot.Position = UDim2.fromScale(0.5, 0.48)
	wheelRoot.BackgroundTransparency = 1
	wheelRoot.ZIndex = 11
	wheelRoot.Parent = wheelOverlay

	-- Outer decorative ring
	local outerRing = Instance.new("Frame")
	outerRing.Name = "OuterRing"
	outerRing.Size = UDim2.new(0, 316, 0, 316)
	outerRing.AnchorPoint = Vector2.new(0.5, 0.5)
	outerRing.Position = UDim2.fromScale(0.5, 0.5)
	outerRing.BackgroundColor3 = Color3.fromRGB(24, 16, 54)
	outerRing.BackgroundTransparency = 0.42
	outerRing.BorderSizePixel = 0
	outerRing.ZIndex = 11
	outerRing.Parent = wheelRoot
	UIStyle.addCorner(outerRing, 200)
	UIStyle.addBorder(outerRing, P.Purple, 2.6, 0.12)

	-- Selection ray/pointer bar from center toward hovered emote
	local pointerArm = Instance.new("Frame")
	pointerArm.Name = "PointerArm"
	pointerArm.Size = UDim2.new(0, 4, 0, 92)
	pointerArm.AnchorPoint = Vector2.new(0.5, 1)
	pointerArm.Position = UDim2.fromScale(0.5, 0.5)
	pointerArm.BackgroundColor3 = P.Gold
	pointerArm.BackgroundTransparency = 0.20
	pointerArm.BorderSizePixel = 0
	pointerArm.Visible = false
	pointerArm.ZIndex = 13
	pointerArm.Parent = wheelRoot
	UIStyle.addCorner(pointerArm, 2)

	-- Slots container
	local slotsHolder = Instance.new("Frame")
	slotsHolder.Name = "SlotsHolder"
	slotsHolder.Size = UDim2.fromScale(1, 1)
	slotsHolder.BackgroundTransparency = 1
	slotsHolder.ZIndex = 14
	slotsHolder.Parent = wheelRoot

	-- Center Hub readout
	local centerHub = Instance.new("Frame")
	centerHub.Name = "CenterHub"
	centerHub.Size = UDim2.new(0, 146, 0, 146)
	centerHub.AnchorPoint = Vector2.new(0.5, 0.5)
	centerHub.Position = UDim2.fromScale(0.5, 0.5)
	centerHub.BackgroundColor3 = P.BgDark
	centerHub.BorderSizePixel = 0
	centerHub.ZIndex = 16
	centerHub.Parent = wheelRoot
	UIStyle.addCorner(centerHub, 100)
	UIStyle.addGradient(centerHub, Color3.fromRGB(52, 30, 104), Color3.fromRGB(22, 16, 48), 115)
	local hubStroke = UIStyle.addBorder(centerHub, P.Gold, 2.8)
	local hubGlow = UIStyle.addSoftGlow(centerHub, P.Gold, 100, 6, 0.78)

	local hubTop = Instance.new("TextLabel")
	hubTop.Name = "HubTop"
	hubTop.Size = UDim2.new(1, -20, 0, 18)
	hubTop.Position = UDim2.new(0, 10, 0, 28)
	hubTop.BackgroundTransparency = 1
	hubTop.Font = Enum.Font.GothamBlack
	hubTop.Text = "★ EMOTE WHEEL"
	hubTop.TextColor3 = P.Cyan
	hubTop.TextSize = 10
	hubTop.ZIndex = 18
	hubTop.Parent = centerHub

	local hubName = Instance.new("TextLabel")
	hubName.Name = "HubName"
	hubName.Size = UDim2.new(1, -18, 0, 44)
	hubName.Position = UDim2.new(0, 9, 0, 48)
	hubName.BackgroundTransparency = 1
	hubName.Font = Enum.Font.GothamBlack
	hubName.TextWrapped = true
	hubName.Text = "DEFAULT HOP"
	hubName.TextColor3 = P.Gold
	hubName.TextSize = 14
	hubName.ZIndex = 18
	hubName.Parent = centerHub
	UIStyle.addTextOutline(hubName, P.InkDark, 1.6)

	local hubHint = Instance.new("TextLabel")
	hubHint.Name = "HubHint"
	hubHint.Size = UDim2.new(1, -20, 0, 26)
	hubHint.Position = UDim2.new(0, 10, 1, -44)
	hubHint.BackgroundTransparency = 1
	hubHint.Font = Enum.Font.GothamBold
	hubHint.TextWrapped = true
	hubHint.Text = "RELEASE [G] TO PLAY"
	hubHint.TextColor3 = P.Muted
	hubHint.TextSize = 10
	hubHint.ZIndex = 18
	hubHint.Parent = centerHub

	self.Gui = gui
	self.PromptCard = promptCard
	self.CardStroke = stroke
	self.CardGlow = glow
	self.Headline = headline
	self.SubLabel = subLabel

	self.WheelOverlay = wheelOverlay
	self.WheelRoot = wheelRoot
	self.OuterRing = outerRing
	self.PointerArm = pointerArm
	self.SlotsHolder = slotsHolder
	self.HubStroke = hubStroke
	self.HubGlow = hubGlow
	self.HubTop = hubTop
	self.HubName = hubName
	self.HubHint = hubHint
end

function GoalCelebrationController:_getUnlockedCelebrations(): { CosmeticsConfig.CosmeticItem }
	local unlocked: { CosmeticsConfig.CosmeticItem } = {}
	for _, item in CosmeticsConfig.Items do
		if item.Slot == "Celebration" then
			if self.Owned[item.Id] == true or CosmeticsConfig.isFreeItem(item.Id) then
				table.insert(unlocked, item)
			end
		end
	end

	local equippedId = self.EquippedCelebration
	table.sort(unlocked, function(a: CosmeticsConfig.CosmeticItem, b: CosmeticsConfig.CosmeticItem): boolean
		if a.Id == equippedId and b.Id ~= equippedId then
			return true
		elseif b.Id == equippedId and a.Id ~= equippedId then
			return false
		end
		local ra = RARITY_ORDER[a.Rarity] or 5
		local rb = RARITY_ORDER[b.Rarity] or 5
		if ra ~= rb then
			return ra < rb
		end
		return a.Name < b.Name
	end)

	return unlocked
end

function GoalCelebrationController:_rebuildWheelSlots()
	for _, child in self.SlotsHolder:GetChildren() do
		child:Destroy()
	end
	table.clear(self.WheelSlots)
	self.HoveredSlotIndex = nil

	local unlocked = self:_getUnlockedCelebrations()
	local count = #unlocked
	if count == 0 then
		return
	end

	local radius = if count <= 4 then 142 elseif count <= 8 then 166 else 192
	local ringDiam = math.floor(radius * 2)
	self.OuterRing.Size = UDim2.new(0, ringDiam, 0, ringDiam)
	self.PointerArm.Size = UDim2.new(0, 4, 0, math.max(60, radius - 58))

	local slotW = if count <= 6 then 138 elseif count <= 10 then 124 else 112
	local slotH = if count <= 8 then 42 else 36

	for i, item in unlocked do
		local angle = ((i - 1) / count) * (math.pi * 2)
		local ox = math.sin(angle) * radius
		local oy = -math.cos(angle) * radius
		local accent = RARITY_ACCENTS[item.Rarity] or P.Cyan
		local isEquipped = (item.Id == self.EquippedCelebration)

		local btn = Instance.new("TextButton")
		btn.Name = "WheelSlot_" .. item.Id
		btn.Size = UDim2.new(0, slotW, 0, slotH)
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		local basePos = UDim2.new(0.5, math.floor(ox + 0.5), 0.5, math.floor(oy + 0.5))
		btn.Position = basePos
		btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Font = Enum.Font.GothamBlack
		btn.Text = ""
		btn.ZIndex = 15
		btn.Parent = self.SlotsHolder

		UIStyle.addCorner(btn, 10)
		local grad = UIStyle.addGradient(btn, Color3.fromRGB(52, 36, 98), Color3.fromRGB(28, 20, 62), 90)
		local st = UIStyle.addBorder(btn, accent, if isEquipped then 2.2 else 1.6, if isEquipped then 0.05 else 0.30)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "NameLabel"
		nameLbl.Size = UDim2.new(1, -12, 0, 18)
		nameLbl.Position = UDim2.new(0, 6, 0, if slotH >= 40 then 4 else 3)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBlack
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Text = if item.VFX then ("★ " .. item.Name) else item.Name
		nameLbl.TextColor3 = if item.Rarity == "Legendary" then P.Gold else P.Text
		nameLbl.TextSize = if count <= 8 then 11 else 10
		nameLbl.ZIndex = 16
		nameLbl.Parent = btn
		UIStyle.addTextOutline(nameLbl, P.InkDark, 1.2)

		local rarityLbl = Instance.new("TextLabel")
		rarityLbl.Name = "RarityLabel"
		rarityLbl.Size = UDim2.new(1, -12, 0, 13)
		rarityLbl.Position = UDim2.new(0, 6, 1, -16)
		rarityLbl.BackgroundTransparency = 1
		rarityLbl.Font = Enum.Font.GothamBold
		rarityLbl.TextTruncate = Enum.TextTruncate.AtEnd
		rarityLbl.Text = if isEquipped then (string.upper(item.Rarity) .. " • EQUIPPED") else string.upper(item.Rarity)
		rarityLbl.TextColor3 = accent
		rarityLbl.TextSize = 9
		rarityLbl.ZIndex = 16
		rarityLbl.Parent = btn

		btn.MouseButton1Click:Connect(function()
			if self.WheelOpen then
				self.GHeld = false
				self:_closeEmoteWheel(item.Id)
			end
		end)

		table.insert(self.WheelSlots, {
			Item = item,
			Button = btn,
			Grad = grad,
			Stroke = st,
			Accent = accent,
			BasePos = basePos,
			Angle = angle,
		})
	end

	-- Default center hub readout to equipped celebration
	local defaultItem = unlocked[1]
	self.HubName.Text = string.upper(defaultItem.Name)
	self.HubName.TextColor3 = RARITY_ACCENTS[defaultItem.Rarity] or P.Gold
	self.HubHint.Text = if count == 1 then "UNLOCK MORE IN [L] SHOP" else "AIM & RELEASE [G]"
end

function GoalCelebrationController:_setHoveredSlot(index: number?)
	if self.HoveredSlotIndex == index then
		return
	end
	self.HoveredSlotIndex = index

	for i, slot in self.WheelSlots do
		local selected = (i == index)
		local isEquipped = (slot.Item.Id == self.EquippedCelebration)
		if selected then
			slot.Grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, slot.Accent:Lerp(Color3.fromRGB(255, 255, 255), 0.16)),
				ColorSequenceKeypoint.new(1, slot.Accent:Lerp(P.BgDark, 0.58)),
			})
			slot.Stroke.Color = Color3.fromRGB(255, 255, 255)
			slot.Stroke.Thickness = 2.8
			slot.Stroke.Transparency = 0
			slot.Button.ZIndex = 17
		else
			slot.Grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(50, 34, 94)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(26, 18, 56)),
			})
			slot.Stroke.Color = slot.Accent
			slot.Stroke.Thickness = if isEquipped then 2.0 else 1.5
			slot.Stroke.Transparency = if isEquipped then 0.10 else 0.38
			slot.Button.ZIndex = 15
		end
	end

	if index and self.WheelSlots[index] then
		local slot = self.WheelSlots[index]
		self.HubTop.Text = "★ " .. string.upper(slot.Item.Rarity)
		self.HubTop.TextColor3 = slot.Accent
		self.HubName.Text = string.upper(slot.Item.Name)
		self.HubName.TextColor3 = Color3.fromRGB(255, 255, 255)
		self.HubHint.Text = "RELEASE [G] TO SYNC SQUAD"
		self.HubStroke.Color = slot.Accent
		self.HubGlow.BackgroundColor3 = slot.Accent
		local gs = self.HubGlow:FindFirstChildOfClass("UIStroke")
		if gs then
			gs.Color = slot.Accent
		end
		self.PointerArm.Visible = true
		self.PointerArm.BackgroundColor3 = slot.Accent
		self.PointerArm.Rotation = math.deg(slot.Angle)
	else
		self.HubTop.Text = "★ EMOTE WHEEL"
		self.HubTop.TextColor3 = P.Cyan
		local equippedItem = CosmeticsConfig.getItem(self.EquippedCelebration)
		self.HubName.Text = if equippedItem then string.upper(equippedItem.Name) else "DEFAULT HOP"
		self.HubName.TextColor3 = P.Gold
		self.HubHint.Text = if #self.WheelSlots <= 1 then "UNLOCK MORE IN [L] SHOP" else "AIM & RELEASE [G]"
		self.HubStroke.Color = P.Gold
		self.HubGlow.BackgroundColor3 = P.Gold
		local gs = self.HubGlow:FindFirstChildOfClass("UIStroke")
		if gs then
			gs.Color = P.Gold
		end
		self.PointerArm.Visible = false
	end
end

function GoalCelebrationController:_openEmoteWheel()
	if self.WheelOpen or not self.IsActive or self.ScorerUserId ~= self.LocalPlayer.UserId then
		return
	end
	self.WheelOpen = true
	self.WheelOpenedForPress = true
	self:_rebuildWheelSlots()
	self:_setHoveredSlot(nil)
	self.WheelOverlay.Visible = true

	if self.CameraController then
		self.WasMouseLockedBeforeWheel = self.CameraController.MouseLocked == true
		self.CameraController:setMouseLocked(false)
	end
end

function GoalCelebrationController:_closeEmoteWheel(triggerCelId: string?)
	if not self.WheelOpen then
		return
	end
	self.WheelOpen = false
	self.HoveredSlotIndex = nil
	self.WheelOverlay.Visible = false
	self.PointerArm.Visible = false

	if self.CameraController then
		local replayActive = workspace:GetAttribute("ReplayPlaying") == true
		local lockerOpen = self.LocalPlayer:GetAttribute("LockerRoomOpen") == true
		if not replayActive and not lockerOpen then
			self.CameraController:setMouseLocked(self.WasMouseLockedBeforeWheel)
		end
	end

	if triggerCelId ~= nil then
		self:triggerCelebration(triggerCelId)
	end
end

function GoalCelebrationController:_updateEmoteWheelHover()
	local count = #self.WheelSlots
	if count == 0 then
		return
	end

	local mousePos = UserInputService:GetMouseLocation()
	local rootPos = self.WheelRoot.AbsolutePosition
	local rootSize = self.WheelRoot.AbsoluteSize
	local centerX = rootPos.X + rootSize.X * 0.5
	local centerY = rootPos.Y + rootSize.Y * 0.5

	local dx = mousePos.X - centerX
	local dy = mousePos.Y - centerY
	local dist = math.sqrt(dx * dx + dy * dy)

	if dist < WHEEL_DEADZONE_PX then
		self:_setHoveredSlot(nil)
		return
	end

	local mouseAngle = math.atan2(dx, -dy)
	if mouseAngle < 0 then
		mouseAngle += math.pi * 2
	end
	local sectorIdx = (math.floor((mouseAngle / (math.pi * 2)) * count + 0.5) % count) + 1
	self:_setHoveredSlot(sectorIdx)
end

function GoalCelebrationController:_bindInputs()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.G then
			if self.IsActive and self.ScorerUserId == self.LocalPlayer.UserId then
				self.GHeld = true
				self.GDownAt = os.clock()
				self.WheelOpenedForPress = false
			end
		elseif input.KeyCode == Enum.KeyCode.Escape and self.WheelOpen then
			self.GHeld = false
			self:_closeEmoteWheel(nil)
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.G and self.GHeld then
			self.GHeld = false
			if self.WheelOpen then
				local chosenId: string? = nil
				if self.HoveredSlotIndex and self.WheelSlots[self.HoveredSlotIndex] then
					chosenId = self.WheelSlots[self.HoveredSlotIndex].Item.Id
				end
				-- If released in center deadzone, trigger equipped celebration
				self:_closeEmoteWheel(chosenId or self.EquippedCelebration)
			elseif self.IsActive and self.ScorerUserId == self.LocalPlayer.UserId then
				-- Quick tap on G -> play equipped celebration immediately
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
	if (now - self.LastTriggerAt) < 0.20 then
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
			self.SubLabel.Text = string.format("⚡ %s  •  TAP [G] REPLAY  |  HOLD [G] WHEEL", celName)
			self.SubLabel.TextColor3 = P.Lime
		else
			self.SubLabel.Text = string.format("⚡ %s  •  SQUAD SYNCED!", celName)
			self.SubLabel.TextColor3 = P.Gold
		end
	else
		if isLocalScorer then
			self.SubLabel.Text = "TAP [G] CELEBRATE  •  HOLD [G] EMOTE WHEEL"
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
	self.GHeld = false
	self.WheelOpenedForPress = false

	local attrCel = self.LocalPlayer:GetAttribute("Celebration")
	if typeof(attrCel) == "string" and attrCel ~= "" then
		self.EquippedCelebration = attrCel
	end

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
	self.GHeld = false
	self.WheelOpenedForPress = false
	if self.WheelOpen then
		self:_closeEmoteWheel(nil)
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

	-- Hold [G] threshold check -> open radial emote wheel
	if self.GHeld and not self.WheelOpenedForPress and not self.WheelOpen then
		if (os.clock() - self.GDownAt) >= HOLD_WHEEL_THRESHOLD then
			self:_openEmoteWheel()
		end
	end

	if self.WheelOpen then
		self:_updateEmoteWheelHover()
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
