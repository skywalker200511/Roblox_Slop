--!strict
-- Server-side Lobby Cosmetic Try-On Preview Handler:
-- Lets players browsing the Item Shop in the Lobby click any item card to
-- temporarily try it on their live 3D character before buying.
-- Strictly restricted to the Lobby; entering a match always restores the
-- player's authoritative owned loadout via init.server.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterBuilder = require(script.Parent.CharacterBuilder)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local previewRemote = remotesFolder:FindFirstChild("CosmeticPreview") :: RemoteEvent?
if not previewRemote then
	local re = Instance.new("RemoteEvent")
	re.Name = "CosmeticPreview"
	re.Parent = remotesFolder
	previewRemote = re
end

local function isPlayerSafelyInLobby(player: Player): boolean
	if player:GetAttribute("InLobby") ~= true then
		return false
	end
	local char = player.Character
	local root = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	return (root ~= nil) and (root.Position.Y >= 60)
end

local function sanitizePreviewLoadout(raw: any): CosmeticsConfig.PlayerLoadout
	local loadout = CosmeticsConfig.cloneDefaultLoadout()
	if typeof(raw) ~= "table" then
		return loadout
	end

	local loadoutAny = loadout :: any
	for slotName in CosmeticsConfig.ValidSlots do
		local val = raw[slotName]
		if typeof(val) == "string" then
			local item = CosmeticsConfig.getItem(val)
			if item and item.Slot == slotName then
				loadoutAny[slotName] = val
			end
		end
	end

	if typeof(raw.JerseyNumber) == "number" and raw.JerseyNumber == raw.JerseyNumber then
		loadout.JerseyNumber = math.clamp(math.floor(raw.JerseyNumber + 0.5), 1, 99)
	end

	return loadout
end

(previewRemote :: RemoteEvent).OnServerEvent:Connect(function(player: Player, action: any, payload: any)
	if not isPlayerSafelyInLobby(player) then
		return
	end

	local char = player.Character
	if not char or not char.Parent then
		return
	end

	if action == "ApplyPreview" and typeof(payload) == "table" then
		local previewLoadout = sanitizePreviewLoadout(payload)
		local teamSide = (char:GetAttribute("TeamSide") :: string?) or "Lobby"
		CharacterBuilder.applyLoadout(char, previewLoadout, teamSide)
	end
end)
