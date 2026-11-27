--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local localPlayer = Players.LocalPlayer

print("Client initialized for " .. localPlayer.Name .. " in " .. Config.GameName)
