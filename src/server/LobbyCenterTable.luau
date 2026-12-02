--!strict
-- Builds the solid center tactical table inside the circular dressing room
-- with live match score & squad lineup SurfaceGuis and full player collision.

local LobbyCenterTable = {}
LobbyCenterTable.__index = LobbyCenterTable

export type PlayerEntry = {
	Name: string,
	Team: string,
	Goals: number,
	Touches: number,
}

local function makeSolidPart(
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = true
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Color = color
	p.Material = material
	p.Reflectance = 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

function LobbyCenterTable.build(parent: Instance, tablePos: Vector3)
	local self = setmetatable({}, LobbyCenterTable)

	local model = Instance.new("Model")
	model.Name = "CenterTacticalTable"
	model.Parent = parent

	local slateDark = Color3.fromRGB(76, 82, 94)
	local woodWarm = Color3.fromRGB(154, 122, 92)
	local trimLight = Color3.fromRGB(184, 190, 200)

	-- Solid pedestal base & column
	makeSolidPart(
		"TableBase",
		Vector3.new(0.8, 8.6, 8.6),
		CFrame.new(tablePos + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		slateDark,
		Enum.Material.Slate,
		model,
		Enum.PartType.Cylinder
	)
	makeSolidPart(
		"TableColumn",
		Vector3.new(3.2, 2.2, 2.2),
		CFrame.new(tablePos + Vector3.new(0, 2.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		trimLight,
		Enum.Material.Slate,
		model,
		Enum.PartType.Cylinder
	)

	-- Solid tactical tabletop + rim
	makeSolidPart(
		"TableTop",
		Vector3.new(0.5, 13.6, 13.6),
		CFrame.new(tablePos + Vector3.new(0, 3.85, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		woodWarm,
		Enum.Material.Wood,
		model,
		Enum.PartType.Cylinder
	)
	makeSolidPart(
		"TableTopRim",
		Vector3.new(0.24, 14.0, 14.0),
		CFrame.new(tablePos + Vector3.new(0, 4.12, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		trimLight,
		Enum.Material.SmoothPlastic,
		model,
		Enum.PartType.Cylinder
	)

	local boardHolder = makeSolidPart(
		"TacticalBoardDisplay",
		Vector3.new(9.6, 0.14, 6.2),
		CFrame.new(tablePos + Vector3.new(0, 4.26, 0)),
		Color3.fromRGB(36, 42, 54),
		Enum.Material.Slate,
		model,
		nil
	)

	local gui = Instance.new("SurfaceGui")
	gui.Name = "TacticalBoardGui"
	gui.Face = Enum.NormalId.Top
	gui.CanvasSize = Vector2.new(640, 400)
	gui.Parent = boardHolder

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(24, 29, 39)
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local headerLbl = Instance.new("TextLabel")
	headerLbl.Size = UDim2.new(1, -24, 0, 56)
	headerLbl.Position = UDim2.new(0, 12, 0, 10)
	headerLbl.BackgroundTransparency = 1
	headerLbl.Font = Enum.Font.GothamBlack
	headerLbl.Text = "SQUAD BOARD  •  0 - 0  •  WAIT 2:30"
	headerLbl.TextColor3 = Color3.fromRGB(236, 240, 248)
	headerLbl.TextScaled = true
	headerLbl.Parent = bg

	local rosterLbl = Instance.new("TextLabel")
	rosterLbl.Size = UDim2.new(1, -32, 1, -84)
	rosterLbl.Position = UDim2.new(0, 16, 0, 74)
	rosterLbl.BackgroundTransparency = 1
	rosterLbl.Font = Enum.Font.GothamBold
	rosterLbl.TextYAlignment = Enum.TextYAlignment.Top
	rosterLbl.TextXAlignment = Enum.TextXAlignment.Left
	rosterLbl.Text = "RED: --\nBLUE: --\nLOBBY: --"
	rosterLbl.TextColor3 = Color3.fromRGB(184, 192, 206)
	rosterLbl.TextSize = 24
	rosterLbl.TextWrapped = true
	rosterLbl.Parent = bg

	self.Model = model
	self.HeaderLabel = headerLbl
	self.RosterLabel = rosterLbl
	return self
end

function LobbyCenterTable:update(entries: { PlayerEntry }, redScore: number, blueScore: number, timerStr: string)
	if self.HeaderLabel then
		self.HeaderLabel.Text = string.format("SQUAD BOARD  •  %d - %d  •  %s", redScore, blueScore, timerStr)
	end

	if self.RosterLabel then
		local redNames: { string } = {}
		local blueNames: { string } = {}
		local lobbyNames: { string } = {}

		for _, e in entries do
			local tag = if e.Goals > 0 then string.format("%s (%dG)", e.Name, e.Goals) else e.Name
			if e.Team == "Red" then
				table.insert(redNames, tag)
			elseif e.Team == "Blue" then
				table.insert(blueNames, tag)
			else
				table.insert(lobbyNames, e.Name)
			end
		end

		local redStr = if #redNames > 0 then table.concat(redNames, ", ") else "--"
		local blueStr = if #blueNames > 0 then table.concat(blueNames, ", ") else "--"
		local lobbyStr = if #lobbyNames > 0 then table.concat(lobbyNames, ", ") else "--"

		self.RosterLabel.Text = string.format("RED: %s\nBLUE: %s\nLOBBY: %s", redStr, blueStr, lobbyStr)
	end
end

return LobbyCenterTable
