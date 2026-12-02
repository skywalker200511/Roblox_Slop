--!strict
-- Builds the tunnel doorway arch, frame pillars, and interactive "ENTER"
-- doorway sign at the front of the dressing room lobby, with solid frame
-- collisions so players walk through the open archway rather than walls.

local LobbyEnterDoor = {}
LobbyEnterDoor.__index = LobbyEnterDoor

local function makeDoorPart(
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = if canCollide ~= nil then canCollide else false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Color = color
	p.Material = material
	p.Reflectance = 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function LobbyEnterDoor.build(parent: Instance, mountCF: CFrame)
	local self = setmetatable({}, LobbyEnterDoor)

	local model = Instance.new("Model")
	model.Name = "EnterTunnelDoor"
	model.Parent = parent

	local frameCol = Color3.fromRGB(88, 94, 106)
	local accentCol = Color3.fromRGB(224, 184, 66)

	-- Solid left, right, and header frame jambs around the open tunnel threshold
	makeDoorPart("JambLeft", Vector3.new(1.1, 9.6, 1.4), mountCF * CFrame.new(-4.4, 0, 0), frameCol, Enum.Material.Slate, model, true)
	makeDoorPart("JambRight", Vector3.new(1.1, 9.6, 1.4), mountCF * CFrame.new(4.4, 0, 0), frameCol, Enum.Material.Slate, model, true)
	makeDoorPart("HeaderBeam", Vector3.new(10.0, 1.2, 1.5), mountCF * CFrame.new(0, 4.6, 0), frameCol, Enum.Material.Slate, model, true)
	makeDoorPart("HeaderAccent", Vector3.new(9.6, 0.22, 0.25), mountCF * CFrame.new(0, 3.9, 0.72), accentCol, Enum.Material.SmoothPlastic, model, false)

	local signPlate = makeDoorPart("EnterSignPlate", Vector3.new(6.4, 1.5, 0.22), mountCF * CFrame.new(0, 2.5, 0.76), Color3.fromRGB(28, 34, 46), Enum.Material.Slate, model, false)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(380, 96)
	gui.Parent = signPlate

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = "PITCH TUNNEL"
	lbl.TextColor3 = Color3.fromRGB(240, 244, 250)
	lbl.TextScaled = true
	lbl.Parent = gui

	self.Model = model
	return self
end

return LobbyEnterDoor
