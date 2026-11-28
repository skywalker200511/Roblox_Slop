--!strict
-- Real-time Position-Based Verlet hanging rope/twine goal net simulator
-- with automatic sleep/wake optimization: idle nets sleep at 0 CPU/Beam-rebuild
-- cost and wake up instantly whenever the ball approaches or strikes the goal.

local Workspace = game:GetService("Workspace")

local NetSimulator = {}
NetSimulator.__index = NetSimulator

type NetNode = {
	Att: Attachment,
	Pos: Vector3,
	PrevPos: Vector3,
	Pinned: boolean,
}

type RopeConstraint = {
	A: NetNode,
	B: NetNode,
	RestLen: number,
}

type NetPanel = {
	Cols: number,
	Rows: number,
	Nodes: { { NetNode } },
	Constraints: { RopeConstraint },
	OutwardNormal: Vector3,
}

type GoalNet = {
	Anchor: BasePart,
	AnchorPos: Vector3,
	GoalZ: number,
	OutwardDir: number,
	HalfW: number,
	Height: number,
	Depth: number,
	Panels: { NetPanel },
	SimTime: number,
	AwakeUntil: number,
}

local NET_COLOR = ColorSequence.new(Color3.fromRGB(248, 250, 255))
local NET_TRANSPARENCY = NumberSequence.new(0.06)
local STRAND_WIDTH = 0.20

-- Wake distance & settle duration so nets only run physics + Beam updates when needed
local WAKE_DISTANCE_X = 34
local WAKE_DISTANCE_Z = 44
local SETTLE_DURATION = 3.0

local function makeStrand(parent: Instance, a0: Attachment, a1: Attachment)
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Width0 = STRAND_WIDTH
	b.Width1 = STRAND_WIDTH
	b.Color = NET_COLOR
	b.Transparency = NET_TRANSPARENCY
	b.FaceCamera = true
	b.LightInfluence = 0.35
	b.LightEmission = 0
	b.Segments = 1
	b.Parent = parent
end

local function createPanel(
	anchor: BasePart,
	beamsFolder: Folder,
	cols: number,
	rows: number,
	outwardNormal: Vector3,
	horizSlack: number,
	vertSlack: number,
	posFn: (number, number) -> Vector3,
	pinFn: (number, number) -> boolean
): NetPanel
	local nodes: { { NetNode } } = table.create(cols)
	local constraints: { RopeConstraint } = {}

	for c = 1, cols do
		local colTable: { NetNode } = table.create(rows)
		local u = (c - 1) / math.max(cols - 1, 1)
		for r = 1, rows do
			local v = (r - 1) / math.max(rows - 1, 1)
			local startPos = posFn(u, v)
			local att = Instance.new("Attachment")
			att.Position = startPos
			att.Parent = anchor

			colTable[r] = {
				Att = att,
				Pos = startPos,
				PrevPos = startPos,
				Pinned = pinFn(c, r),
			}
		end
		nodes[c] = colTable
	end

	for c = 1, cols do
		for r = 1, rows do
			local node = nodes[c][r]
			if c < cols then
				local right = nodes[c + 1][r]
				makeStrand(beamsFolder, node.Att, right.Att)
				table.insert(constraints, {
					A = node,
					B = right,
					RestLen = (right.Pos - node.Pos).Magnitude * horizSlack,
				})
			end
			if r < rows then
				local up = nodes[c][r + 1]
				makeStrand(beamsFolder, node.Att, up.Att)
				table.insert(constraints, {
					A = node,
					B = up,
					RestLen = (up.Pos - node.Pos).Magnitude * vertSlack,
				})
			end
		end
	end

	return {
		Cols = cols,
		Rows = rows,
		Nodes = nodes,
		Constraints = constraints,
		OutwardNormal = outwardNormal,
	}
end

local function buildGoalNet(anchor: BasePart): GoalNet
	for _, child in anchor:GetChildren() do
		if child:IsA("Attachment") or child.Name == "DynamicNetBeams" then
			child:Destroy()
		end
	end

	local beamsFolder = Instance.new("Folder")
	beamsFolder.Name = "DynamicNetBeams"
	beamsFolder.Parent = anchor

	local goalZ = (anchor:GetAttribute("GoalZ") :: number?) or anchor.Position.Z
	local outward = (anchor:GetAttribute("OutwardDir") :: number?) or -1
	local width = (anchor:GetAttribute("Width") :: number?) or 38
	local height = (anchor:GetAttribute("Height") :: number?) or 14.5
	local depth = (anchor:GetAttribute("Depth") :: number?) or 12.5
	local halfW = width / 2
	local backLocalZ = outward * depth
	local backTopY = height - 0.8

	local panels: { NetPanel } = {}

	-- Optimized mesh density (11x6 back, 11x5 top, 5x6 sides) cuts beam count by ~35%
	-- while preserving natural hanging rope drape and shot billowing.
	table.insert(
		panels,
		createPanel(
			anchor,
			beamsFolder,
			11,
			6,
			Vector3.new(0, 0, outward),
			1.015,
			1.04,
			function(u: number, v: number): Vector3
				local x = -halfW + u * width
				local y = 0.25 + v * (backTopY - 0.25)
				local drape = math.sin(v * math.pi) * math.sin(u * math.pi) * 0.45
				return Vector3.new(x, y, backLocalZ + outward * drape)
			end,
			function(c: number, r: number): boolean
				return c == 1 or c == 11 or r == 1 or r == 6
			end
		)
	)

	table.insert(
		panels,
		createPanel(
			anchor,
			beamsFolder,
			11,
			5,
			Vector3.new(0, 1, 0),
			1.015,
			1.035,
			function(u: number, v: number): Vector3
				local x = -halfW + u * width
				local z = v * backLocalZ
				local sag = math.sin(u * math.pi) * math.sin(v * math.pi) * 0.65
				local y = (height - v * 0.8) - sag
				return Vector3.new(x, y, z)
			end,
			function(c: number, r: number): boolean
				return c == 1 or c == 11 or r == 1 or r == 5
			end
		)
	)

	table.insert(
		panels,
		createPanel(
			anchor,
			beamsFolder,
			5,
			6,
			Vector3.new(-1, 0, 0),
			1.018,
			1.038,
			function(u: number, v: number): Vector3
				local z = u * backLocalZ
				local topY = height - u * 0.8
				local y = 0.25 + v * (topY - 0.25)
				local drape = math.sin(u * math.pi) * math.sin(v * math.pi) * 0.28
				return Vector3.new(-halfW - drape, y, z)
			end,
			function(c: number, r: number): boolean
				return c == 1 or c == 5 or r == 1 or r == 6
			end
		)
	)

	table.insert(
		panels,
		createPanel(
			anchor,
			beamsFolder,
			5,
			6,
			Vector3.new(1, 0, 0),
			1.018,
			1.038,
			function(u: number, v: number): Vector3
				local z = u * backLocalZ
				local topY = height - u * 0.8
				local y = 0.25 + v * (topY - 0.25)
				local drape = math.sin(u * math.pi) * math.sin(v * math.pi) * 0.28
				return Vector3.new(halfW + drape, y, z)
			end,
			function(c: number, r: number): boolean
				return c == 1 or c == 5 or r == 1 or r == 6
			end
		)
	)

	local goalNet: GoalNet = {
		Anchor = anchor,
		AnchorPos = anchor.Position,
		GoalZ = goalZ,
		OutwardDir = outward,
		HalfW = halfW,
		Height = height,
		Depth = depth,
		Panels = panels,
		SimTime = 0,
		AwakeUntil = 0,
	}

	-- Pre-settle natural rope drape once at startup, then sleep until ball approaches
	for _ = 1, 20 do
		NetSimulator._stepGoalNet(goalNet, 1 / 60, nil, Vector3.zero)
	end

	return goalNet
end

function NetSimulator.new()
	local self = setmetatable({}, NetSimulator)
	self.GoalNets = {} :: { [BasePart]: GoalNet }
	self.LastScanTime = 0
	self:_scanGoals()
	return self
end

function NetSimulator:_scanGoals()
	for anchor in self.GoalNets do
		if not anchor.Parent then
			self.GoalNets[anchor] = nil
		end
	end

	local stadium = Workspace:FindFirstChild("FootballStadium")
	if not stadium then
		return
	end

	for _, goalName in { "AwayGoal", "HomeGoal" } do
		local goalModel = stadium:FindFirstChild(goalName)
		if goalModel then
			local anchor = goalModel:FindFirstChild("NetAnchor") :: BasePart?
			if anchor and not self.GoalNets[anchor] then
				self.GoalNets[anchor] = buildGoalNet(anchor)
			end
		end
	end
end

function NetSimulator._stepGoalNet(net: GoalNet, dt: number, ballPosWorld: Vector3?, ballVel: Vector3)
	net.SimTime += dt
	local stepDt = math.min(dt, 1 / 45)
	local dtSq = stepDt * stepDt

	local localBallPos: Vector3? = nil
	if ballPosWorld then
		local lp = ballPosWorld - net.AnchorPos
		if math.abs(lp.X) <= (net.HalfW + 8) and lp.Y <= (net.Height + 8) and math.abs(lp.Z) <= (net.Depth + 12) then
			localBallPos = lp
		end
	end

	local gravity = Vector3.new(0, -34, 0)
	local damping = 0.90
	local constraintIterations = 3
	local ballContactRadius = 2.05
	local ballWakeRadius = 6.2

	for _, panel in net.Panels do
		local cols = panel.Cols
		local rows = panel.Rows
		local nodes = panel.Nodes
		local constraints = panel.Constraints

		for c = 1, cols do
			for r = 1, rows do
				local node = nodes[c][r]
				if node.Pinned then
					continue
				end

				local vel = (node.Pos - node.PrevPos) * damping
				node.PrevPos = node.Pos
				node.Pos += vel + gravity * dtSq
			end
		end

		if localBallPos then
			local bSpeed = ballVel.Magnitude
			local bDir = if bSpeed > 1.5 then ballVel.Unit else panel.OutwardNormal

			for c = 1, cols do
				for r = 1, rows do
					local node = nodes[c][r]
					if node.Pinned then
						continue
					end

					local toNode = node.Pos - localBallPos
					local dist = toNode.Magnitude

					if dist < ballWakeRadius and bSpeed > 4 then
						local falloff = 1 - (dist / ballWakeRadius)
						local push = (bDir * 0.78 + panel.OutwardNormal * 0.22).Unit
						node.Pos += push * (math.min(bSpeed, 120) * falloff * falloff * stepDt * 0.42)
					end

					if dist < ballContactRadius then
						local pushOut = if dist > 0.05 then toNode.Unit else panel.OutwardNormal
						local pocketDir = (pushOut * 0.55 + panel.OutwardNormal * 0.45).Unit
						node.Pos = localBallPos + pocketDir * ballContactRadius
					end
				end
			end
		end

		for _ = 1, constraintIterations do
			for i = 1, #constraints do
				local con = constraints[i]
				local a = con.A
				local b = con.B
				local delta = b.Pos - a.Pos
				local dist = delta.Magnitude
				if dist > 0.0001 and dist > con.RestLen then
					local corr = delta * ((dist - con.RestLen) / dist)
					if a.Pinned and not b.Pinned then
						b.Pos -= corr
					elseif b.Pinned and not a.Pinned then
						a.Pos += corr
					elseif not a.Pinned and not b.Pinned then
						local halfCorr = corr * 0.5
						a.Pos += halfCorr
						b.Pos -= halfCorr
					end
				end
			end

			for c = 1, cols do
				for r = 1, rows do
					local node = nodes[c][r]
					if not node.Pinned and node.Pos.Y < 0.22 then
						node.Pos = Vector3.new(node.Pos.X, 0.22, node.Pos.Z)
					end
				end
			end
		end

		for c = 1, cols do
			for r = 1, rows do
				local node = nodes[c][r]
				if not node.Pinned then
					node.Att.Position = node.Pos
				end
			end
		end
	end
end

function NetSimulator:update(dt: number, ball: BasePart?)
	local now = os.clock()
	if (now - self.LastScanTime) >= 2.0 then
		self.LastScanTime = now
		self:_scanGoals()
	end

	local ballPos = if ball then ball.Position else nil
	local ballVel = if ball then ball.AssemblyLinearVelocity else Vector3.zero

	for _, net in self.GoalNets do
		if ballPos then
			local dx = math.abs(ballPos.X - net.AnchorPos.X)
			local dz = math.abs(ballPos.Z - net.AnchorPos.Z)
			if dx <= WAKE_DISTANCE_X and dz <= WAKE_DISTANCE_Z then
				net.AwakeUntil = now + SETTLE_DURATION
			end
		end

		-- Only simulate & dirty Beam attachments while the goal net is awake
		if now < net.AwakeUntil then
			NetSimulator._stepGoalNet(net, dt, ballPos, ballVel)
		end
	end
end

return NetSimulator
