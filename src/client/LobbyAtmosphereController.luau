--!strict
-- Lobby Atmosphere Controller (Client):
-- Rainbow ceiling lights and hanging/floating neon fixtures were removed in
-- Lobby Polish Task 1 for clean, evenly lit indoor dressing room lighting.
-- Kept as a lightweight no-op controller so client bootstrap stays clean.

local LobbyAtmosphereController = {}
LobbyAtmosphereController.__index = LobbyAtmosphereController

function LobbyAtmosphereController.new()
	local self = setmetatable({}, LobbyAtmosphereController)
	return self
end

function LobbyAtmosphereController:update(_dt: number)
	-- No rainbow/hanging light animations active
end

return LobbyAtmosphereController
