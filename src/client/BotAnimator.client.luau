--!strict
-- Client Procedural Animator Driver for 4v4 AI Bots:
-- Watches Workspace.MatchBots and drives 60 FPS ProceduralAnimator IK locomotion,
-- ankle ground-leveling, jumping, shooting, and slide tackles on every bot rig.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ProceduralAnimator = require(ReplicatedStorage.Shared.ProceduralAnimator)

local botAnimators: { [Model]: any } = {}
local lastScan = 0

local function syncBots()
	for model in botAnimators do
		if not model.Parent then
			botAnimators[model] = nil
		end
	end

	local botsFolder = Workspace:FindFirstChild("MatchBots")
	if not botsFolder then
		return
	end

	for _, child in botsFolder:GetChildren() do
		if child:IsA("Model") and not botAnimators[child] then
			if child:FindFirstChild("HumanoidRootPart") then
				botAnimators[child] = ProceduralAnimator.new(child)
			end
		end
	end
end

RunService.RenderStepped:Connect(function(dt: number)
	local now = os.clock()
	if (now - lastScan) >= 0.5 then
		lastScan = now
		syncBots()
	end

	local clampedDt = math.min(dt, 0.05)
	local timeNow = Workspace:GetServerTimeNow()
	for model, animator in botAnimators do
		if model.Parent then
			animator:update(clampedDt, timeNow)
		else
			botAnimators[model] = nil
		end
	end
end)
