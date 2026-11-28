--!strict
-- Real-time 60Hz Position-Based Verlet hanging rope/twine goal net simulator.
-- Replaces elastic springs with true inextensible rope distance constraints +
-- gravity drape so the net hangs naturally like braided twine, billows heavily
-- when struck by a shot, and settles smoothly under gravity with zero rubbery bounce.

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
}

-- Crisp, high-visibility braided white twine readable from across the entire 380-stud pitch
local NET_COLOR = ColorSequence.new(Color3.fromRGB(250, 252, 255))
local NET_TRANSPARENCY = NumberSequence.new(0.05)
local STRAND_WIDTH = 0.20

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

	-- Create inextensible rope distance constraints with natural hanging slack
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

	-- 1. Back Net (13x7): pinned along top bar, ground bar, and outer back posts.
	-- Slight slack (1.035 vertical, 1.015 horizontal) lets the rope curtain hang naturally!
	table.insert(
		panels,
		createPanel(
			anchor,
			beamsFolder,
			13,
			7,
			Vector3.new(0, 0, outward),
			1.015,
			1.04,
			function(u: number, v: number): Vector3
				local x = -halfW + u * width
				local y = 0.25 + v * (backTopY - 0.25)
				-- Start with gentle hanging drape outward at the middle so it settles cleanly
				local drape = math.sin(v * math.pi) * math.sin(u * math.pi) * 0.45
				return Vector3.new(x, y, backLocalZ + outward * drape)
			end,
			function(c: number, r: number): boolean
				return c == 1 or c == 13 or r == 1 or r == 7
			end
		)
	)

	-- 2. Top Net (13x6): drapes softly downward in a realistic catenary curve under gravity
	table.insert(
		panels,
		createPanel(
			anchor,
			beamsFolder,
			13,
			6,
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
				return c == 1 or c == 13 or r == 1 or r == 6
			end
		)
	)

	-- 3. Left Side Net (6x7): drapes naturally between front post, back post, top & bottom side bars
	table.insert(
		panels,
		createPanel(
			anchor,
			beamsFolder,
			6,
			7,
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
				return c == 1 or c == 6 or r == 1 or r == 7
			end
		)
	)

	-- 4. Right Side Net (6x7)
	table.insert(
		panels,
		createPanel(
			anchor,
			beamsFolder,
			6,
			7,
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
				return c == 1 or c == 6 or r == 1 or r == 7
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
	}

	-- Pre-settle hanging rope drape for 20 steps so the net hangs realistically from frame 1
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

	-- Heavy rope physics constants: real gravity + strong air drag + inextensible constraints
	local gravity = Vector3.new(0, -34, 0)
	local damping = 0.91 -- Heavy twine damping eliminates rubbery/elastic oscillation
	local constraintIterations = 5
	local ballContactRadius = 2.05
	local ballWakeRadius = 6.2
	local t = net.SimTime

	for _, panel in net.Panels do
		local cols = panel.Cols
		local rows = panel.Rows
		local nodes = panel.Nodes
		local constraints = panel.Constraints

		-- 1. Verlet integration (gravity hang + subtle stadium breeze)
		for c = 1, cols do
			for r = 1, rows do
				local node = nodes[c][r]
				if node.Pinned then
					continue
				end

				local vel = (node.Pos - node.PrevPos) * damping
				node.PrevPos = node.Pos

				-- Subtle ambient breeze along the hanging rope
				local breeze = math.sin(t * 1.35 + node.Pos.X * 0.16 + node.Pos.Y * 0.22) * 1.35
				local accel = gravity + panel.OutwardNormal * breeze
				node.Pos += vel + accel * dtSq
			end
		end

		-- 2. Direct ball-rope impact & pocketing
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
						-- Feed shot momentum directly into the hanging ropes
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

		-- 3. Inextensible rope distance constraints (prevents rubber-band stretching!)
		for _ = 1, constraintIterations do
			for i = 1, #constraints do
				local con = constraints[i]
				local a = con.A
				local b = con.B
				local delta = b.Pos - a.Pos
				local dist = delta.Magnitude
				if dist > 0.0001 and dist > con.RestLen then
					-- Rope resists stretching taut, while still allowing slack/folding when pushed!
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

			-- Keep hanging net cleanly above turf floor
			for c = 1, cols do
				for r = 1, rows do
					local node = nodes[c][r]
					if not node.Pinned and node.Pos.Y < 0.22 then
						node.Pos = Vector3.new(node.Pos.X, 0.22, node.Pos.Z)
					end
				end
			end
		end

		-- 4. Update visual Attachment positions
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
	if (now - self.LastScanTime) >= 1.5 then
		self.LastScanTime = now
		self:_scanGoals()
	end

	local ballPos = if ball then ball.Position else nil
	local ballVel = if ball then ball.AssemblyLinearVelocity else Vector3.zero

	for _, net in self.GoalNets do
		NetSimulator._stepGoalNet(net, dt, ballPos, ballVel)
	end
end

return NetSimulator
