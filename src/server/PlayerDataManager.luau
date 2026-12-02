--!strict
-- Server-side Player Economy & Cosmetics Persistence Manager:
-- - Stores Coins, Owned cosmetics, and Equipped Loadout per player
-- - Rolls a random free starter hairstyle & hair color for brand-new profiles
-- - Uses DataStoreService with safe pcall fallback for offline/Studio playtests
-- - Authoritatively validates item purchases, bundle purchases (with prorated
--   discounts for already-owned items), equip requests, and 1–99 jersey numbers
-- - Syncs Coins attribute and full data snapshot to the owning client

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)

local PlayerDataManager = {}
PlayerDataManager.__index = PlayerDataManager

export type PlayerProfile = {
	Coins: number,
	Owned: { [string]: boolean },
	Loadout: CosmeticsConfig.PlayerLoadout,
	Dirty: boolean,
}

local STORE_NAME = "ArcadeFootball_PlayerData_v1"

local FREE_STARTER_HAIRS = { "hair_buzzcut", "hair_fade", "hair_bald", "hair_curlytop" }
local FREE_STARTER_HAIR_COLORS = {
	"hcol_black",
	"hcol_espresso",
	"hcol_chestnut",
	"hcol_warm_brown",
	"hcol_dirty_blonde",
	"hcol_auburn",
}
local rng = Random.new()

function PlayerDataManager.new(dataSyncRemote: RemoteEvent)
	local self = setmetatable({}, PlayerDataManager)
	self.DataSyncRemote = dataSyncRemote
	self.Profiles = {} :: { [Player]: PlayerProfile }
	self.DataStore = nil :: DataStore?

	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok and store then
		self.DataStore = store
	end

	return self
end

function PlayerDataManager:_makeDefaultProfile(): PlayerProfile
	local owned: { [string]: boolean } = {}
	for _, item in CosmeticsConfig.Items do
		if item.Price <= 0 or item.Rarity == "Free" then
			owned[item.Id] = true
		end
	end

	local loadout = CosmeticsConfig.cloneDefaultLoadout()
	loadout.HairStyle = FREE_STARTER_HAIRS[rng:NextInteger(1, #FREE_STARTER_HAIRS)]
	loadout.HairColor = FREE_STARTER_HAIR_COLORS[rng:NextInteger(1, #FREE_STARTER_HAIR_COLORS)]

	return {
		Coins = 0,
		Owned = owned,
		Loadout = loadout,
		Dirty = false,
	}
end

function PlayerDataManager:_sanitizeProfile(raw: any): PlayerProfile
	local profile = self:_makeDefaultProfile()
	if typeof(raw) ~= "table" then
		return profile
	end

	if typeof(raw.Coins) == "number" and raw.Coins >= 0 then
		profile.Coins = math.floor(raw.Coins)
	end

	if typeof(raw.Owned) == "table" then
		for itemId, flag in raw.Owned do
			if typeof(itemId) == "string" and flag == true and CosmeticsConfig.getItem(itemId) ~= nil then
				profile.Owned[itemId] = true
			end
		end
	end

	if typeof(raw.Loadout) == "table" then
		local loadoutAny = profile.Loadout :: any
		for slotName in CosmeticsConfig.ValidSlots do
			local savedId = raw.Loadout[slotName]
			if typeof(savedId) == "string" then
				local item = CosmeticsConfig.getItem(savedId)
				if item and item.Slot == slotName and (profile.Owned[savedId] or CosmeticsConfig.isFreeItem(savedId)) then
					loadoutAny[slotName] = savedId
				end
			end
		end
		if typeof(raw.Loadout.JerseyNumber) == "number" then
			profile.Loadout.JerseyNumber = math.clamp(math.floor(raw.Loadout.JerseyNumber), 1, 99)
		end
	end

	return profile
end

function PlayerDataManager:loadPlayer(player: Player): PlayerProfile
	local existing = self.Profiles[player]
	if existing then
		return existing
	end

	local rawData: any = nil
	if self.DataStore and player.UserId > 0 then
		local key = "player_" .. tostring(player.UserId)
		local ok, result = pcall(function()
			return (self.DataStore :: DataStore):GetAsync(key)
		end)
		if ok then
			rawData = result
		end
	end

	local profile = self:_sanitizeProfile(rawData)
	self.Profiles[player] = profile
	player:SetAttribute("Coins", profile.Coins)
	player:SetAttribute("Celebration", profile.Loadout.Celebration)
	self:syncToClient(player)
	return profile
end

function PlayerDataManager:getProfile(player: Player): PlayerProfile
	return self.Profiles[player] or self:loadPlayer(player)
end

function PlayerDataManager:savePlayer(player: Player)
	local profile = self.Profiles[player]
	if not profile or not profile.Dirty then
		return
	end
	if not self.DataStore or player.UserId <= 0 then
		profile.Dirty = false
		return
	end

	local payload = {
		Coins = profile.Coins,
		Owned = profile.Owned,
		Loadout = profile.Loadout,
	}
	local key = "player_" .. tostring(player.UserId)
	local ok = pcall(function()
		(self.DataStore :: DataStore):SetAsync(key, payload)
	end)
	if ok then
		profile.Dirty = false
	end
end

function PlayerDataManager:unloadPlayer(player: Player)
	self:savePlayer(player)
	self.Profiles[player] = nil
end

function PlayerDataManager:saveAll()
	for player in self.Profiles do
		self:savePlayer(player)
	end
end

function PlayerDataManager:syncToClient(player: Player, coinDelta: number?, reason: string?)
	local profile = self.Profiles[player]
	if not profile or not player.Parent then
		return
	end
	player:SetAttribute("Coins", profile.Coins)
	player:SetAttribute("Celebration", profile.Loadout.Celebration)
	self.DataSyncRemote:FireClient(player, {
		coins = profile.Coins,
		owned = profile.Owned,
		loadout = profile.Loadout,
		coinDelta = coinDelta,
		reason = reason,
	})
end

function PlayerDataManager:awardCoins(player: Player, amount: number, reason: string?)
	if amount <= 0 or not player.Parent then
		return
	end
	local profile = self:getProfile(player)
	profile.Coins += math.floor(amount)
	profile.Dirty = true
	self:syncToClient(player, math.floor(amount), reason)
end

function PlayerDataManager:buyItem(player: Player, itemId: string): (boolean, string)
	local item = CosmeticsConfig.getItem(itemId)
	if not item then
		return false, "Invalid item"
	end

	local profile = self:getProfile(player)
	if profile.Owned[itemId] or CosmeticsConfig.isFreeItem(itemId) then
		return false, "Already owned"
	end

	if profile.Coins < item.Price then
		return false, "Not enough coins"
	end

	profile.Coins -= item.Price
	profile.Owned[itemId] = true
	(profile.Loadout :: any)[item.Slot] = itemId
	profile.Dirty = true

	self:syncToClient(player, -item.Price, "Purchased " .. item.Name)
	return true, "Purchased"
end

function PlayerDataManager:equipItem(player: Player, itemId: string): (boolean, string)
	local item = CosmeticsConfig.getItem(itemId)
	if not item then
		return false, "Invalid item"
	end

	local profile = self:getProfile(player)
	if not profile.Owned[itemId] and not CosmeticsConfig.isFreeItem(itemId) then
		return false, "Item not owned"
	end

	(profile.Loadout :: any)[item.Slot] = itemId
	profile.Dirty = true
	self:syncToClient(player)
	return true, "Equipped"
end

-- Purchases all missing items in a Showpiece Bundle at the prorated discounted price
-- and immediately equips the entire set on the player's loadout.
function PlayerDataManager:buyBundle(player: Player, bundleId: string): (boolean, string)
	local bundle = CosmeticsConfig.getBundle(bundleId)
	if not bundle then
		return false, "Invalid bundle"
	end

	local profile = self:getProfile(player)
	local remainingPrice, _, _, isFullyOwned = CosmeticsConfig.computeBundleQuote(bundleId, profile.Owned)
	if isFullyOwned then
		return false, "Bundle already owned"
	end

	if profile.Coins < remainingPrice then
		return false, "Not enough coins"
	end

	profile.Coins -= remainingPrice
	local loadoutAny = profile.Loadout :: any
	for _, itemId in bundle.ItemIds do
		local item = CosmeticsConfig.getItem(itemId)
		if item then
			profile.Owned[itemId] = true
			if CosmeticsConfig.ValidSlots[item.Slot] then
				loadoutAny[item.Slot] = itemId
			end
		end
	end

	profile.Dirty = true
	self:syncToClient(player, -remainingPrice, bundle.Name .. " SET")
	return true, "Purchased bundle"
end

-- Equips every item in a Showpiece Bundle once the player owns all pieces.
function PlayerDataManager:equipBundle(player: Player, bundleId: string): (boolean, string)
	local bundle = CosmeticsConfig.getBundle(bundleId)
	if not bundle then
		return false, "Invalid bundle"
	end

	local profile = self:getProfile(player)
	local _, _, _, isFullyOwned = CosmeticsConfig.computeBundleQuote(bundleId, profile.Owned)
	if not isFullyOwned then
		return false, "Bundle not fully owned"
	end

	local loadoutAny = profile.Loadout :: any
	for _, itemId in bundle.ItemIds do
		local item = CosmeticsConfig.getItem(itemId)
		if item and CosmeticsConfig.ValidSlots[item.Slot] then
			loadoutAny[item.Slot] = itemId
		end
	end

	profile.Dirty = true
	self:syncToClient(player)
	return true, "Equipped bundle"
end

function PlayerDataManager:setJerseyNumber(player: Player, num: number): (boolean, string)
	if typeof(num) ~= "number" or num ~= num then
		return false, "Invalid number"
	end
	local clamped = math.clamp(math.floor(num + 0.5), 1, 99)
	local profile = self:getProfile(player)
	profile.Loadout.JerseyNumber = clamped
	profile.Dirty = true
	self:syncToClient(player)
	return true, "Updated number"
end

return PlayerDataManager
