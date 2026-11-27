--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local WorldBuilder = require(script.WorldBuilder)

WorldBuilder.build()

local function onPlayerAdded(player: Player)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = player

	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Value = Config.StartingCoins
	coins.Parent = leaderstats

	print(player.Name .. " joined " .. Config.GameName)
end

Players.PlayerAdded:Connect(onPlayerAdded)

-- Handle players who joined before the script connected
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
