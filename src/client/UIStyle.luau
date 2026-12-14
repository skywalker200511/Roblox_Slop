--!strict
-- Section 5: Minimal Cozy "Animal Crossing" UI Styling Helpers:
-- - Introduces `UIStyle.Cozy`: soft cream/ivory surfaces (#FFF9EC), warm sand
--   accents (#F5EBD6), cocoa-brown typography (#4E3E2E), and gentle pastel
--   sage, sky, coral, butter, and mint accents.
-- - Keeps `UIStyle.Palette` backwards-compatible for existing dark-panel callers
--   while stripping out loud neon glows, harsh diagonal stripes, and heavy arcade
--   clutter in favor of soft rounded cards and subtle warm drop shadows.

local UIStyle = {}

-- Warm minimal "Animal Crossing" palette for HUD, pop-ups, and modals
UIStyle.Cozy = {
	Cream = Color3.fromRGB(255, 250, 238), -- #FFFAEE primary card surface
	CreamAlt = Color3.fromRGB(246, 237, 218), -- #F6EDDA secondary/header/tile surface
	CreamDeep = Color3.fromRGB(235, 222, 198), -- #EBDEC6 subtle pill/track surface
	Border = Color3.fromRGB(218, 203, 174), -- #DACBAE warm biscuit border
	BorderSoft = Color3.fromRGB(229, 217, 194),
	Shadow = Color3.fromRGB(82, 68, 52), -- Soft warm cocoa shadow

	Cocoa = Color3.fromRGB(78, 62, 46), -- #4E3E2E primary readable text
	CocoaSoft = Color3.fromRGB(134, 114, 94), -- #86725E secondary/muted text
	White = Color3.fromRGB(255, 253, 248),

	-- Friendly pastel accents
	Sage = Color3.fromRGB(106, 188, 138), -- Leaf green (practice / stamina / positive)
	SageSoft = Color3.fromRGB(232, 245, 236),
	SageDark = Color3.fromRGB(72, 146, 102),

	Sky = Color3.fromRGB(102, 176, 232), -- Soft blue (Blue squad / curve / rating)
	SkySoft = Color3.fromRGB(232, 244, 252),
	SkyDark = Color3.fromRGB(66, 134, 192),

	Coral = Color3.fromRGB(234, 114, 106), -- Soft coral red (Red squad / exit / negative)
	CoralSoft = Color3.fromRGB(253, 236, 234),
	CoralDark = Color3.fromRGB(196, 82, 76),

	Butter = Color3.fromRGB(242, 198, 88), -- Soft honey gold (goals / MVP / highlights)
	ButterSoft = Color3.fromRGB(254, 246, 222),
	ButterDark = Color3.fromRGB(186, 138, 34),

	Peach = Color3.fromRGB(242, 158, 96), -- Warm peach (power / shots)
	Lavender = Color3.fromRGB(162, 142, 212), -- Gentle pastel lavender
}

-- Backwards-compatible palette for unedited dark drawers (LockerRoom / Showpiece)
UIStyle.Palette = {
	BgDark = Color3.fromRGB(38, 34, 48),
	BgMid = Color3.fromRGB(48, 44, 62),
	Panel = Color3.fromRGB(58, 52, 74),
	PanelBright = Color3.fromRGB(72, 66, 90),

	Cyan = Color3.fromRGB(118, 200, 236),
	Pink = Color3.fromRGB(238, 134, 168),
	Purple = Color3.fromRGB(168, 146, 216),
	Gold = Color3.fromRGB(244, 206, 102),
	Orange = Color3.fromRGB(242, 162, 100),
	Lime = Color3.fromRGB(122, 208, 150),
	CoralRed = Color3.fromRGB(236, 118, 114),
	SkyBlue = Color3.fromRGB(108, 178, 234),

	Text = Color3.fromRGB(252, 249, 242),
	Muted = Color3.fromRGB(196, 190, 206),
	InkDark = Color3.fromRGB(48, 40, 34),
}

local WHITE = Color3.fromRGB(255, 255, 255)

local function ensureCleanTextProxy(inst: GuiObject): TextLabel?
	if not (inst:IsA("TextButton") or inst:IsA("TextLabel")) then
		return nil
	end

	local existing = inst:FindFirstChild("_CleanTextLabel")
	if existing and existing:IsA("TextLabel") then
		return existing
	end

	local proxy = Instance.new("TextLabel")
	proxy.Name = "_CleanTextLabel"
	proxy.Size = UDim2.fromScale(1, 1)
	proxy.Position = UDim2.fromScale(0, 0)
	proxy.BackgroundTransparency = 1
	proxy.BorderSizePixel = 0
	proxy.Active = false

	local function syncAll()
		proxy.Text = inst.Text
		proxy.TextColor3 = inst.TextColor3
		proxy.Font = inst.Font
		proxy.TextSize = inst.TextSize
		proxy.TextScaled = inst.TextScaled
		proxy.TextWrapped = inst.TextWrapped
		proxy.TextXAlignment = inst.TextXAlignment
		proxy.TextYAlignment = inst.TextYAlignment
		proxy.TextTruncate = inst.TextTruncate
		proxy.RichText = inst.RichText
		proxy.TextStrokeColor3 = inst.TextStrokeColor3
		proxy.TextStrokeTransparency = inst.TextStrokeTransparency
		proxy.ZIndex = inst.ZIndex + 2
	end

	syncAll()
	inst.TextTransparency = 1
	proxy.Parent = inst

	for _, child in inst:GetChildren() do
		if child:IsA("UIStroke") and child.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
			child.Parent = proxy
		end
	end

	for _, prop in {
		"Text",
		"TextColor3",
		"Font",
		"TextSize",
		"TextScaled",
		"TextWrapped",
		"TextXAlignment",
		"TextYAlignment",
		"TextTruncate",
		"RichText",
		"TextStrokeColor3",
		"TextStrokeTransparency",
		"ZIndex",
	} do
		inst:GetPropertyChangedSignal(prop):Connect(syncAll)
	end

	return proxy
end

local function attachBackdropSibling(target: GuiObject, backdrop: Frame, syncTransform: () -> ())
	local parent = target.Parent
	if not parent or parent:FindFirstChildOfClass("UIListLayout") or parent:FindFirstChildOfClass("UIGridLayout") then
		backdrop.Visible = false
		backdrop.Parent = target
		return
	end

	if target.ZIndex < 1 then
		target.ZIndex = 1
	end
	backdrop.Active = false
	backdrop.ZIndex = target.ZIndex - 1
	backdrop.Visible = target.Visible
	backdrop.Parent = parent

	syncTransform()

	target:GetPropertyChangedSignal("Size"):Connect(syncTransform)
	target:GetPropertyChangedSignal("Position"):Connect(syncTransform)
	target:GetPropertyChangedSignal("AnchorPoint"):Connect(syncTransform)
	target:GetPropertyChangedSignal("Rotation"):Connect(syncTransform)
	target:GetPropertyChangedSignal("Visible"):Connect(function()
		backdrop.Visible = target.Visible
	end)
	target:GetPropertyChangedSignal("ZIndex"):Connect(function()
		backdrop.ZIndex = math.max(0, target.ZIndex - 1)
	end)
	target.Destroying:Connect(function()
		if backdrop.Parent then
			backdrop:Destroy()
		end
	end)
end

function UIStyle.addCorner(inst: Instance, radiusPx: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radiusPx)
	c.Parent = inst
	return c
end

function UIStyle.addBorder(
	inst: Instance,
	color: Color3,
	thickness: number?,
	transparency: number?
): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = color
	st.Thickness = thickness or 1.8
	st.Transparency = transparency or 0
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = inst
	return st
end

function UIStyle.addTextOutline(
	inst: Instance,
	color: Color3?,
	thickness: number?,
	transparency: number?
): UIStroke
	local target: Instance = inst
	local proxy = inst:FindFirstChild("_CleanTextLabel")
	if proxy and proxy:IsA("TextLabel") then
		target = proxy
	end
	local st = Instance.new("UIStroke")
	st.Color = color or UIStyle.Cozy.Cocoa
	st.Thickness = thickness or 1.4
	st.Transparency = transparency or 0.35
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	st.Parent = target
	return st
end

function UIStyle.addGradient(
	inst: Instance,
	topColor: Color3,
	bottomColor: Color3,
	rotation: number?
): UIGradient
	if inst:IsA("GuiObject") then
		if topColor ~= WHITE then
			inst.BackgroundColor3 = WHITE
		end
		ensureCleanTextProxy(inst)
	end
	local grad = Instance.new("UIGradient")
	grad.Rotation = rotation or 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topColor),
		ColorSequenceKeypoint.new(1, bottomColor),
	})
	grad.Parent = inst
	return grad
end

function UIStyle.addTriGradient(
	inst: Instance,
	c0: Color3,
	c1: Color3,
	c2: Color3,
	rotation: number?
): UIGradient
	if inst:IsA("GuiObject") then
		inst.BackgroundColor3 = WHITE
		ensureCleanTextProxy(inst)
	end
	local grad = Instance.new("UIGradient")
	grad.Rotation = rotation or 45
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, c0),
		ColorSequenceKeypoint.new(0.5, c1),
		ColorSequenceKeypoint.new(1, c2),
	})
	grad.Parent = inst
	return grad
end

-- Cozy soft warm drop shadow (Animal Crossing rounded card depth, zero harsh black box)
function UIStyle.addCozyShadow(
	target: GuiObject,
	cornerPx: number,
	offsetY: number?,
	transparency: number?
): Frame
	local oy = offsetY or 3
	local shadow = Instance.new("Frame")
	shadow.Name = target.Name .. "_CozyShadow"
	shadow.BackgroundColor3 = UIStyle.Cozy.Shadow
	shadow.BackgroundTransparency = transparency or 0.80
	shadow.BorderSizePixel = 0
	UIStyle.addCorner(shadow, cornerPx)

	attachBackdropSibling(target, shadow, function()
		local p = target.Position
		shadow.AnchorPoint = target.AnchorPoint
		shadow.Size = target.Size
		shadow.Position = UDim2.new(p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset + oy)
		shadow.Rotation = target.Rotation
	end)

	return shadow
end

-- Helper to style a minimal rounded Animal Crossing cream card in one call
function UIStyle.styleCozyCard(
	frame: GuiObject,
	cornerPx: number?,
	borderColor: Color3?,
	shadowOffsetY: number?
): UIStroke
	local r = cornerPx or 18
	frame.BackgroundColor3 = UIStyle.Cozy.Cream
	frame.BorderSizePixel = 0
	UIStyle.addCorner(frame, r)
	local stroke = UIStyle.addBorder(frame, borderColor or UIStyle.Cozy.Border, 2.0, 0.08)
	UIStyle.addCozyShadow(frame, r, shadowOffsetY or 4, 0.80)
	return stroke
end

-- Minimal/neutralized legacy neon glow (keeps return contract without bright neon halos)
function UIStyle.addSoftGlow(
	target: GuiObject,
	glowColor: Color3,
	cornerPx: number,
	_spreadPx: number?,
	_intensity: number?
): Frame
	local dummy = Instance.new("Frame")
	dummy.Name = target.Name .. "_SoftGlow"
	dummy.Size = UDim2.new(0, 0, 0, 0)
	dummy.BackgroundColor3 = glowColor
	dummy.BackgroundTransparency = 1
	dummy.BorderSizePixel = 0
	dummy.Visible = false
	dummy.Active = false
	dummy.Parent = target
	UIStyle.addCorner(dummy, cornerPx)
	return dummy
end

-- Legacy shadow redirects to soft cozy drop shadow
function UIStyle.addSlopShadow(
	target: GuiObject,
	cornerPx: number,
	offsetY: number?,
	_shadowColor: Color3?
): Frame
	return UIStyle.addCozyShadow(target, cornerPx, math.min(offsetY or 3, 4), 0.80)
end

-- Neutralized arcade gloss/stripes/halftone/speed-bar overlays for clean minimal look
function UIStyle.addTopGloss(target: GuiObject, cornerPx: number, _heightPx: number?): Frame
	local f = Instance.new("Frame")
	f.Name = "TopGloss"
	f.Size = UDim2.new(0, 0, 0, 0)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Visible = false
	f.Active = false
	f.Parent = target
	UIStyle.addCorner(f, cornerPx)
	return f
end

function UIStyle.addDiagonalStripes(
	target: GuiObject,
	cornerPx: number,
	_stripeColor: Color3,
	_transparency: number?,
	_stripeCount: number?,
	_stripeWidthPx: number?,
	_zIndex: number?
): Frame
	local clip = Instance.new("Frame")
	clip.Name = "StripePatternLayer"
	clip.Size = UDim2.fromScale(1, 1)
	clip.BackgroundTransparency = 1
	clip.BorderSizePixel = 0
	clip.Visible = false
	clip.Active = false
	clip.Parent = target
	UIStyle.addCorner(clip, cornerPx)
	return clip
end

function UIStyle.addHalftoneDots(
	target: GuiObject,
	cornerPx: number,
	_dotColor: Color3,
	_transparency: number?,
	_cols: number?,
	_rows: number?,
	_dotSizePx: number?,
	_zIndex: number?
): Frame
	local clip = Instance.new("Frame")
	clip.Name = "HalftonePatternLayer"
	clip.Size = UDim2.fromScale(1, 1)
	clip.BackgroundTransparency = 1
	clip.BorderSizePixel = 0
	clip.Visible = false
	clip.Active = false
	clip.Parent = target
	UIStyle.addCorner(clip, cornerPx)
	return clip
end

function UIStyle.addSpeedAccents(
	target: GuiObject,
	cornerPx: number,
	_accentColor: Color3,
	_transparency: number?,
	_zIndex: number?
): Frame
	local clip = Instance.new("Frame")
	clip.Name = "SpeedAccentLayer"
	clip.Size = UDim2.fromScale(1, 1)
	clip.BackgroundTransparency = 1
	clip.BorderSizePixel = 0
	clip.Visible = false
	clip.Active = false
	clip.Parent = target
	UIStyle.addCorner(clip, cornerPx)
	return clip
end

return UIStyle
