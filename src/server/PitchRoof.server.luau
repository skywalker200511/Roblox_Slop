--!strict
-- Rocket League-style high invisible stadium roof:
-- - Seals the top of the 96-stud pitch containment walls at Y = 92 studs
--   (~6.3x goal height, high enough for deep lobs/clears while staying 28 studs
--   below the Y = 120 dressing room lobby)
-- - CanQuery = false so camera occlusion raycasts pass straight through
-- - Includes a lightweight Heartbeat anti-tunneling guard so high-speed Power
--   Shots always rebound cleanly back into play off the ceiling.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local ROOF_Y = 92 -- Bottom collision face of the invisible roof (walls run 0..96, lobby is at 120)
local ROOF_THICKNESS = 4.0
local ROOF_RESTITUTION = 0.76

Workspace:SetAttribute("StadiumRoofY", ROOF_Y)

local function buildInvisibleRoof()
	local stadium = Workspace:WaitForChild("Stadium", 5) or Workspace

	local existing = stadium:FindFirstChild("StadiumInvisibleRoof")
	if existing then
		existing:Destroy()
	end

	local halfW = Config.Pitch.Width * 0.5
	local halfL = Config.Pitch.Length * 0.5
	local lineHalfW = Config.Pitch.LineWidth * 0.5
	local borderX = halfW + lineHalfW + 0.7
	local borderZ = halfL + lineHalfW + 0.7

	local roof = Instance.new("Part")
	roof.Name = "StadiumInvisibleRoof"
	roof.Anchored = true
	roof.Size = Vector3.new(borderX * 2 + 12, ROOF_THICKNESS, borderZ * 2 + 12)
	roof.Position = Vector3.new(0, ROOF_Y + ROOF_THICKNESS * 0.5, 0)
	roof.Color = Color3.fromRGB(255, 255, 255)
	roof.Transparency = 1
	roof.CanCollide = true
	roof.CanQuery = false
	roof.CanTouch = false
	roof.CastShadow = false
	roof.TopSurface = Enum.SurfaceType.Smooth
	roof.BottomSurface = Enum.SurfaceType.Smooth
	roof.CustomPhysicalProperties = PhysicalProperties.new(1.0, 0.18, 0.78, 1.0, 1.0)
	roof.Parent = stadium
end

buildInvisibleRoof()

-- Anti-tunneling ceiling rebound safety for high-speed shots/clears
local cachedBall: BasePart? = nil
RunService.Heartbeat:Connect(function()
	if not cachedBall or not cachedBall.Parent then
		local found = Workspace:FindFirstChild("Football")
		cachedBall = if found and found:IsA("BasePart") then found else nil
	end

	local ball = cachedBall
	if not ball or ball.Anchored then
		return
	end
	if ball:GetAttribute("IsPossessed") == true then
		return
	end

	local r = Config.Ball.Radius
	local maxY = ROOF_Y - r
	local pos = ball.Position
	if pos.Y > maxY then
		local clampedPos = Vector3.new(pos.X, maxY, pos.Z)
		ball.CFrame = CFrame.new(clampedPos) * ball.CFrame.Rotation
		local vel = ball.AssemblyLinearVelocity
		if vel.Y > 0 then
			ball.AssemblyLinearVelocity = Vector3.new(vel.X, -math.abs(vel.Y) * ROOF_RESTITUTION, vel.Z)
		end
	end
end)
