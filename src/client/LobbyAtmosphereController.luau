--!strict
-- Lobby Atmosphere Controller (Client):
-- Drives smooth hovering float and a crisp, heroic athletic display pose on all
-- 3D bundle Showpiece mannequins (including articulated wrists & level ankles)
-- so their full outfit and sculpted cleats stay cleanly visible above each pedestal.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local LobbyAtmosphereController = {}
LobbyAtmosphereController.__index = LobbyAtmosphereController

type MannequinEntry = {
	Model: Model,
	Root: BasePart,
	BaseCF: CFrame,
	HoverAmp: number,
	Phase: number,
	Joints: { [string]: Motor6D },
	RestC0: { [string]: CFrame },
}

local JOINT_NAMES = {
	"RootJoint",
	"Waist",
	"Neck",
	"LeftShoulder",
	"LeftElbow",
	"LeftWrist",
	"RightShoulder",
	"RightElbow",
	"RightWrist",
	"LeftHip",
	"LeftKnee",
	"LeftAnkle",
	"RightHip",
	"RightKnee",
	"RightAnkle",
}

function LobbyAtmosphereController.new()
	local self = setmetatable({}, LobbyAtmosphereController)
	self.LocalPlayer = Players.LocalPlayer
	self.Mannequins = {} :: { [Model]: MannequinEntry }
	self.LastScan = 0

	self:_scanShowpieces()
	return self
end

function LobbyAtmosphereController:_isInLobby(): boolean
	if self.LocalPlayer and self.LocalPlayer:GetAttribute("InLobby") == true then
		return true
	end
	local char = if self.LocalPlayer then self.LocalPlayer.Character else nil
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	return (root ~= nil) and (root.Position.Y >= 60)
end

function LobbyAtmosphereController:_registerMannequin(model: Model)
	if self.Mannequins[model] then
		return
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	local joints: { [string]: Motor6D } = {}
	local restC0: { [string]: CFrame } = {}
	for _, desc in model:GetDescendants() do
		if desc:IsA("Motor6D") then
			joints[desc.Name] = desc
			restC0[desc.Name] = desc.C0
		end
	end

	local baseYAttr = model:GetAttribute("ShowpieceBaseY")
	local basePos = root.Position
	if typeof(baseYAttr) == "number" then
		basePos = Vector3.new(basePos.X, baseYAttr, basePos.Z)
	end
	local baseCF = CFrame.new(basePos) * root.CFrame.Rotation

	local hoverAmp = (model:GetAttribute("ShowpieceHoverAmp") :: number?) or 0.26
	local phase = (model:GetAttribute("ShowpiecePhase") :: number?) or 0

	self.Mannequins[model] = {
		Model = model,
		Root = root,
		BaseCF = baseCF,
		HoverAmp = hoverAmp,
		Phase = phase,
		Joints = joints,
		RestC0 = restC0,
	}
end

function LobbyAtmosphereController:_scanShowpieces()
	for model in self.Mannequins do
		if not model.Parent then
			self.Mannequins[model] = nil
		end
	end

	local lobbyFolder = Workspace:FindFirstChild("LobbyDressingRoom")
	local showpiecesFolder = if lobbyFolder then lobbyFolder:FindFirstChild("Showpieces") else nil
	if not showpiecesFolder then
		return
	end

	for _, desc in showpiecesFolder:GetDescendants() do
		if desc:IsA("Model") and desc:GetAttribute("IsShowpieceMannequin") == true then
			self:_registerMannequin(desc)
		end
	end
end

function LobbyAtmosphereController:update(_dt: number)
	local now = os.clock()
	if (now - self.LastScan) >= 1.0 then
		self.LastScan = now
		self:_scanShowpieces()
	end

	if not self:_isInLobby() then
		return
	end

	for model, entry in self.Mannequins do
		if not model.Parent or not entry.Root.Parent then
			self.Mannequins[model] = nil
			continue
		end

		local t = now * 2.1 + entry.Phase
		local bobY = math.sin(t) * entry.HoverAmp
		local gentleSway = math.sin(t * 0.55)
		local breathe = math.sin(t * 1.15)

		-- Smooth vertical hover cleanly above the pedestal stage
		entry.Root.CFrame = entry.BaseCF + Vector3.new(0, bobY, 0)

		-- Clean heroic upright pose with extended legs & level cleats so boots read crisply
		local poseRot: { [string]: CFrame } = {
			RootJoint = CFrame.Angles(math.rad(-2 + breathe * 1.2), math.rad(gentleSway * 5), 0),
			Waist = CFrame.Angles(math.rad(3 + breathe * 1.5), math.rad(-gentleSway * 3), 0),
			Neck = CFrame.Angles(math.rad(-2 - breathe * 1.0), math.rad(gentleSway * 4), 0),
			LeftShoulder = CFrame.Angles(math.rad(4 + breathe * 2), 0, math.rad(-14 - breathe * 1.5)),
			LeftElbow = CFrame.Angles(math.rad(16), 0, 0),
			LeftWrist = CFrame.Angles(math.rad(4), 0, math.rad(4)),
			RightShoulder = CFrame.Angles(math.rad(4 + breathe * 2), 0, math.rad(14 + breathe * 1.5)),
			RightElbow = CFrame.Angles(math.rad(16), 0, 0),
			RightWrist = CFrame.Angles(math.rad(4), 0, math.rad(-4)),
			LeftHip = CFrame.Angles(math.rad(4), 0, math.rad(-7)),
			LeftKnee = CFrame.Angles(math.rad(-5), 0, 0),
			LeftAnkle = CFrame.Angles(math.rad(3), math.rad(6), math.rad(7)),
			RightHip = CFrame.Angles(math.rad(-3), 0, math.rad(7)),
			RightKnee = CFrame.Angles(math.rad(-5), 0, 0),
			RightAnkle = CFrame.Angles(math.rad(10), math.rad(-6), math.rad(-7)),
		}

		for _, jName in JOINT_NAMES do
			local joint = entry.Joints[jName]
			local rest = entry.RestC0[jName]
			if joint and rest then
				local rot = poseRot[jName]
				if rot then
					joint.C0 = rest * rot
				else
					joint.C0 = rest
				end
			end
		end
	end
end

return LobbyAtmosphereController
