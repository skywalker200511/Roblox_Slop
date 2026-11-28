--!strict
-- Real-time 60Hz dynamic cloth/twine goal net simulator.
-- Builds connected horizontal & vertical rope grids (Attachments + Beams) for
-- both goals' Back, Top, Left Side, and Right Side nets, then simulates
-- spring-mass cloth ripples and deep bulging deformation whenever shots strike the net.

local Workspace = game:GetService("Workspace")

local NetSimulator = {}
NetSimulator.__index = NetSimulator

type NetNode = {
	Att: Attachment,
	RestPos: Vector3, -- Local to NetAnchor (which sits at (0, 0, GoalZ) with identity rotation)
	Pos: Vector3,
	Vel: Vector3,
	Pinned: boolean,
}

type NetPanel = {
	Cols: number,
	Rows: number,
	Nodes: { { NetNode } }, -- [col][row]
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
	LastBallPos: Vector3?,
}

local NET_COLOR = ColorSequence.new(Color3.fromRGB(246, 248, 252))
local NET_TRANSPARENCY = NumberSequence.new(0.16)
local STRAND_WIDTH = 0.14

local function makeStrand(parent: Instance, a0: Attachment, a1: Attachment)
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Width0 = STRAND_WIDTH
	b.Width1 = STRAND_WIDTH
	b.Color = NET_COLOR
	b.Transparency = NET_TRANSPARENCY
	b.FaceCamera = true
	b.LightInfluence = 0.85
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
	posFn: (number, number) -> Vector3,
	pinFn: (number, number) -> boolean
): NetPanel
	local nodes: { { NetNode } } = table.create(cols)

	for c = 1, cols do
		local colTable: { NetNode } = table.create(rows)
		local u = (c - 1) / math.max(cols - 1, 1)
		for r = 1, rows do
			local v = (r - 1) / math.max(rows - 1, 1)
			local rest = posFn(u, v)
			local att = Instance.new("Attachment")
			att.Position = rest
			att.Parent = anchor

			colTable[r] = {
				Att = att,
				RestPos = rest,
				Pos = rest,
				Vel = Vector3.zero,
				Pinned = pinFn(c, r),
			}
		end
		nodes[c] = colTable
	end

	-- Connect horizontal and vertical twine ropes across the grid
	for c = 1, cols do
		for r = 1, rows do
			local cur = nodes[c][r].Att
			if c < cols then
				makeStrand(beamsFolder, cur, nodes[c + 1][r].Att)
			end
			if r < rows then
				makeStrand(beamsFolder, cur, nodes[c][r + 1].Att)
			end
		end
	end

	return {
		Cols = cols,
		Rows = rows,
		Nodes = nodes,
		OutwardNormal = outwardNormal,
	}
end

local function buildGoalNet(anchor: BasePart): GoalNet
	-- Clear any previous client-generated net attachments/beams on this anchor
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

	-- 1. Back Net (13 cols x 7 rows): pinned along its 4 outer frame bars, billows freely in center
	table.insert(
		panels,
		createPanel(
			anchor,
			beamsFolder,
			13,
			7,
			Vector3.new(0, 0, outward),
			function(u: number, v: number): Vector3
				local x = -halfW + u * width
				local y = 0.25 + v * (backTopY - 0.25)
				return Vector3.new(x, y, backLocalZ)
			end,
			function(c: number, r: number): boolean
				return c == 1 or c == 13 or r == 1 or r == 7
			end
		)
	)

	-- 2. Top Net (13 cols x 6 rows): pinned along crossbar, side top bars, and back top bar
	table.insert(
		panels,
		createPanel(
			anchor,
			beamsFolder,
			13,
			6,
			Vector3.new(0, 1, 0),
			function(u: number, v: number): Vector3
				local x = -halfW + u * width
				local z = v * backLocalZ
				local y = height - v * 0.8
				return Vector3.new(x, y, z)
			end,
			function(c: number, r: number): boolean
				return c == 1 or c == 13 or r == 1 or r == 6
			end
		)
	)

	-- 3. Left Side Net (6 cols x 7 rows): pinned along left post, back post, top & bottom side bars
	table.insert(
		panels,
		createPanel(
			anchor,
			beamsFolder,
			6,
			7,
			Vector3.new(-1, 0, 0),
			function(u: number, v: number): Vector3
				local z = u * backLocalZ
				local topY = height - u * 0.8
				local y = 0.25 + v * (topY - 0.25)
				return Vector3.new(-halfW, y, z)
			end,
			function(c: number, r: number): boolean
				return c == 1 or c == 6 or r == 1 or r == 7
			end
		)
	)

	-- 4. Right Side Net (6 cols x 7 rows)
	table.insert(
		panels,
		createPanel(
			anchor,
			beamsFolder,
			6,
			7,
			Vector3.new(1, 0, 0),
			function(u: number, v: number): Vector3
				local z = u * backLocalZ
				local topY = height - u * 0.8
				local y = 0.25 + v * (topY - 0.25)
				return Vector3.new(halfW, y, z)
			end,
			function(c: number, r: number): boolean
				return c == 1 or c == 6 or r == 1 or r == 7
			end
		)
	)

	return {
		Anchor = anchor,
		AnchorPos = anchor.Position,
		GoalZ = goalZ,
		OutwardDir = outward,
		HalfW = halfW,
		Height = height,
		Depth = depth,
		Panels = panels,
		LastBallPos = nil,
	}
end

function NetSimulator.new()
	local self = setmetatable({}, NetSimulator)
	self.GoalNets = {} :: { [BasePart]: GoalNet }
	self.LastScanTime = 0
	self:_scanGoals()
	return self
end

function NetSimulator:_scanGoals()
	-- Prune removed anchors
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

function NetSimulator:_stepGoalNet(net: GoalNet, dt: number, ballPosWorld: Vector3?, ballVel: Vector3)
	-- Check if the ball is anywhere near this goal's bounding box before doing ball-node collisions
	local localBallPos: Vector3? = nil
	if ballPosWorld then
		local lp = ballPosWorld - net.AnchorPos
		if math.abs(lp.X) <= (net.HalfW + 8) and lp.Y <= (net.Height + 8) and math.abs(lp.Z) <= (net.Depth + 12) then
			localBallPos = lp
		end
	end

	local subSteps = 2
	local subDt = dt / subSteps

	-- Spring-mass cloth constants tuned for satisfying football net ripples
	local kRest = 32
	local kNeighbor = 88
	local damping = 3.8
	local maxDisp = 4.4
	local impactRadius = 7.4

	for _, panel in net.Panels do
		local cols = panel.Cols
		local rows = panel.Rows
		local nodes = panel.Nodes

		-- Inject ball impact bulge + ripple impulse once per render frame
		if localBallPos then
			local bSpeed = ballVel.Magnitude
			local bDir = if bSpeed > 1.5 then ballVel.Unit else panel.OutwardNormal

			for c = 2, cols - 1 do
				for r = 2, rows - 1 do
					local node = nodes[c][r]
					if node.Pinned then
						continue
					end

					local toNode = node.Pos - localBallPos
					local dist = toNode.Magnitude
					if dist < impactRadius then
						local falloff = 1 - (dist / impactRadius)
						local weight = falloff * falloff

						-- Velocity-driven billowing wave in shot direction + outward panel normal
						if bSpeed > 3 then
							local pushDir = (bDir * 0.72 + panel.OutwardNormal * 0.28).Unit
							node.Vel += pushDir * (math.min(bSpeed, 130) * weight * 1.45 * dt * 28)
						end

						-- Direct pocket deformation so the net wraps around the ball on contact
						local minContact = 2.05
						if dist < minContact then
							local pushOut = if dist > 0.05 then toNode.Unit else panel.OutwardNormal
							-- Bias outward along panel normal so net bulges cleanly behind the ball
							local pocketDir = (pushOut * 0.45 + panel.OutwardNormal * 0.55).Unit
							node.Pos += pocketDir * (minContact - dist) * 0.65
							node.Vel += pocketDir * (14 * weight)
						end
					end
				end
			end
		end

		-- Substepped spring-mass solver (propagates smooth cloth ripples across neighbors)
		for _ = 1, subSteps do
			for c = 2, cols - 1 do
				for r = 2, rows - 1 do
					local node = nodes[c][r]
					if node.Pinned then
						continue
					end

					-- Restoring pull toward rest lattice
					local force = (node.RestPos - node.Pos) * kRest

					-- 4-way neighbor spring coupling (wave propagation)
					local leftPos = nodes[c - 1][r].Pos
					local rightPos = nodes[c + 1][r].Pos
					local downPos = nodes[c][r - 1].Pos
					local upPos = nodes[c][r + 1].Pos
					local avgNeighbor = (leftPos + rightPos + downPos + upPos) * 0.25
					force += (avgNeighbor - node.Pos) * kNeighbor

					-- Velocity damping
					force -= node.Vel * damping

					node.Vel += force * subDt
				end
			end

			for c = 2, cols - 1 do
				for r = 2, rows - 1 do
					local node = nodes[c][r]
					if node.Pinned then
						continue
					end

					node.Pos += node.Vel * subDt

					-- Clamp max stretch & keep net above pitch turf
					local disp = node.Pos - node.RestPos
					if disp.Magnitude > maxDisp then
						node.Pos = node.RestPos + disp.Unit * maxDisp
						node.Vel *= 0.65
					end
					if node.Pos.Y < 0.2 then
						node.Pos = Vector3.new(node.Pos.X, 0.2, node.Pos.Z)
						if node.Vel.Y < 0 then
							node.Vel = Vector3.new(node.Vel.X, 0, node.Vel.Z)
						end
					end
				end
			end
		end

		-- Write updated Attachment positions (zero part-CFrame churn!)
		for c = 2, cols - 1 do
			for r = 2, rows - 1 do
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
		self:_stepGoalNet(net, dt, ballPos, ballVel)
	end
end

return NetSimulator
