--!strict
-- Tasks 13 & 14 (Client): Lobby Brainrot & Pulsating Rainbow Lights Animator.
-- Smoothly animates all tagged LobbyDressingRoom rainbow neon strips, pulsing
-- rainbow ceiling lights, floating spinning 3D brainrot props, and the overhead
-- marquee ticker at 60 FPS whenever the player is inside the lobby.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local LobbyAtmosphereController = {}
LobbyAtmosphereController.__index = LobbyAtmosphereController

type RainbowPartItem = {
	Part: BasePart,
	Phase: number,
	Speed: number,
	Sat: number,
	Val: number,
}

type RainbowLightItem = {
	Light: Light,
	Phase: number,
	BaseBrightness: number,
	PulseAmp: number,
	PulseFreq: number,
}

type FloatPropItem = {
	Part: BasePart,
	BasePos: Vector3,
	Phase: number,
	SpinSpeed: number,
	BobAmp: number,
}

type TickerItem = {
	Offset: number,
	Labels: { TextLabel },
	Strokes: { UIStroke },
}

local TICKER_MESSAGES: { string } = {
	"★ ROBLOX SLOP FC  •  +9999 AURA LOBBY ★",
	"⚡ SCORE GOALS +5 COINS  •  PRESS [L] FOR DRIP ⚡",
	"★ NO NEGATIVE AURA ALLOWED  •  TOP BINS ONLY ★",
	"⚡ STEP ON THE GREEN PAD TO COOK ON PITCH ⚡",
	"★ OHIO KEEPER AI ACTIVE  •  LOCK IN BRO ★",
	"⚡ LEGENDARY BOOTS = SPRINT TRAILS  •  SHOP NOW ⚡",
}

function LobbyAtmosphereController.new()
	local self = setmetatable({}, LobbyAtmosphereController)
	self.LocalPlayer = Players.LocalPlayer
	self.Initialized = false
	self.RainbowParts = {} :: { RainbowPartItem }
	self.RainbowLights = {} :: { RainbowLightItem }
	self.FloatProps = {} :: { FloatPropItem }
	self.Tickers = {} :: { TickerItem }
	self.LastTickerIndex = -1

	task.spawn(function()
		local lobbyRoot = Workspace:WaitForChild("LobbyDressingRoom", 20)
		if lobbyRoot then
			-- Brief yield so all children replicate cleanly
			task.wait(0.25)
			self:_scanLobby(lobbyRoot)
		end
	end)

	return self
end

function LobbyAtmosphereController:_scanLobby(lobbyRoot: Instance)
	table.clear(self.RainbowParts)
	table.clear(self.RainbowLights)
	table.clear(self.FloatProps)
	table.clear(self.Tickers)

	for _, desc in lobbyRoot:GetDescendants() do
		if desc:IsA("BasePart") then
			if desc:GetAttribute("RainbowPart") == true then
				table.insert(self.RainbowParts, {
					Part = desc,
					Phase = (desc:GetAttribute("RainbowPhase") :: number?) or 0,
					Speed = (desc:GetAttribute("RainbowSpeed") :: number?) or 0.22,
					Sat = (desc:GetAttribute("RainbowSat") :: number?) or 0.88,
					Val = (desc:GetAttribute("RainbowVal") :: number?) or 1.0,
				})
			end
			if desc:GetAttribute("BrainrotFloat") == true then
				local bx = (desc:GetAttribute("BaseX") :: number?) or desc.Position.X
				local by = (desc:GetAttribute("BaseY") :: number?) or desc.Position.Y
				local bz = (desc:GetAttribute("BaseZ") :: number?) or desc.Position.Z
				table.insert(self.FloatProps, {
					Part = desc,
					BasePos = Vector3.new(bx, by, bz),
					Phase = (desc:GetAttribute("FloatPhase") :: number?) or 0,
					SpinSpeed = (desc:GetAttribute("SpinSpeed") :: number?) or 1.0,
					BobAmp = (desc:GetAttribute("BobAmp") :: number?) or 0.75,
				})
			end
			if desc:GetAttribute("BrainrotTickerPanel") == true then
				local labels: { TextLabel } = {}
				local strokes: { UIStroke } = {}
				for _, child in desc:GetDescendants() do
					if child:IsA("TextLabel") and child.Name == "TickerText" then
						table.insert(labels, child)
					elseif child:IsA("UIStroke") and child.Name == "TickerStroke" then
						table.insert(strokes, child)
					end
				end
				table.insert(self.Tickers, {
					Offset = (desc:GetAttribute("TickerOffset") :: number?) or 0,
					Labels = labels,
					Strokes = strokes,
				})
			end
		elseif desc:IsA("Light") and desc:GetAttribute("RainbowLight") == true then
			table.insert(self.RainbowLights, {
				Light = desc,
				Phase = (desc:GetAttribute("RainbowPhase") :: number?) or 0,
				BaseBrightness = (desc:GetAttribute("BaseBrightness") :: number?) or 0.6,
				PulseAmp = (desc:GetAttribute("PulseAmp") :: number?) or 0.45,
				PulseFreq = (desc:GetAttribute("PulseFreq") :: number?) or 3.6,
			})
		end
	end

	self.Initialized = true
end

function LobbyAtmosphereController:_isInLobby(): boolean
	if self.LocalPlayer:GetAttribute("InLobby") == true then
		return true
	end
	local char = self.LocalPlayer.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	return (root ~= nil) and (root.Position.Y >= 60)
end

function LobbyAtmosphereController:update(_dt: number)
	if not self.Initialized or not self:_isInLobby() then
		return
	end

	local now = os.clock()

	-- 1. Pulsating Rainbow Neon Strips & Orbs
	for _, item in self.RainbowParts do
		if item.Part.Parent then
			local hue = (now * item.Speed + item.Phase) % 1.0
			local pulse = 0.80 + 0.20 * math.sin(now * 4.4 + item.Phase * math.pi * 2)
			item.Part.Color = Color3.fromHSV(hue, item.Sat, math.clamp(item.Val * pulse, 0.55, 1.0))
		end
	end

	-- 2. Pulsating Rainbow Ceiling PointLights & SpotLights
	for _, item in self.RainbowLights do
		if item.Light.Parent then
			local hue = (now * 0.22 + item.Phase) % 1.0
			local wave = 0.5 + 0.5 * math.sin(now * item.PulseFreq + item.Phase * math.pi * 2)
			-- Sharp rhythmic beat curve so lights noticeably pulse across the room
			local beat = wave * wave
			item.Light.Color = Color3.fromHSV(hue, 0.72, 1.0)
			item.Light.Brightness = item.BaseBrightness + item.PulseAmp * beat
		end
	end

	-- 3. Floating & Spinning 3D Brainrot Props
	for _, prop in self.FloatProps do
		if prop.Part.Parent then
			local bob = math.sin(now * 2.2 + prop.Phase) * prop.BobAmp
			local yaw = now * prop.SpinSpeed + prop.Phase
			local tilt = math.sin(now * 1.7 + prop.Phase) * math.rad(12)
			prop.Part.CFrame = CFrame.new(prop.BasePos.X, prop.BasePos.Y + bob, prop.BasePos.Z)
				* CFrame.Angles(tilt, yaw, tilt * 0.5)
		end
	end

	-- 4. Overhead Brainrot Marquee Ticker Cycling & Rainbow Border
	local tickerIdx = math.floor(now / 3.4)
	local textChanged = (tickerIdx ~= self.LastTickerIndex)
	if textChanged then
		self.LastTickerIndex = tickerIdx
	end

	for _, ticker in self.Tickers do
		local borderCol = Color3.fromHSV((now * 0.26 + ticker.Offset * 0.25) % 1.0, 0.88, 1.0)
		for _, st in ticker.Strokes do
			if st.Parent then
				st.Color = borderCol
			end
		end
		if textChanged then
			local msg = TICKER_MESSAGES[((tickerIdx + ticker.Offset) % #TICKER_MESSAGES) + 1]
			for _, lbl in ticker.Labels do
				if lbl.Parent then
					lbl.Text = msg
				end
			end
		end
	end
end

return LobbyAtmosphereController
