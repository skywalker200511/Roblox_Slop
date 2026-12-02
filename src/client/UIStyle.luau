--!strict
-- Shared colorful arcade / "slop" UI styling helpers (Tasks 7–9):
-- - Crisp vibrant borders (UIStroke), subtle outer glow halos, glossy top rim
--   highlights, chunky 3D cartoon drop shadows, text outlines, and 2-stop gradients.

local UIStyle = {}

UIStyle.Palette = {
	-- Rich deep arcade surfaces (colorful indigo-navy instead of flat charcoal)
	BgDark = Color3.fromRGB(22, 18, 44),
	BgMid = Color3.fromRGB(34, 26, 66),
	Panel = Color3.fromRGB(44, 34, 84),
	PanelBright = Color3.fromRGB(58, 44, 108),

	-- Vibrant crisp accents
	Cyan = Color3.fromRGB(64, 224, 255),
	Pink = Color3.fromRGB(255, 92, 178),
	Purple = Color3.fromRGB(168, 102, 255),
	Gold = Color3.fromRGB(255, 212, 58),
	Orange = Color3.fromRGB(255, 136, 48),
	Lime = Color3.fromRGB(92, 242, 142),
	CoralRed = Color3.fromRGB(255, 86, 108),
	SkyBlue = Color3.fromRGB(72, 168, 255),

	-- Text
	Text = Color3.fromRGB(250, 252, 255),
	Muted = Color3.fromRGB(184, 192, 226),
	InkDark = Color3.fromRGB(20, 16, 38),
}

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
	st.Thickness = thickness or 2.2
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
	local st = Instance.new("UIStroke")
	st.Color = color or UIStyle.Palette.InkDark
	st.Thickness = thickness or 1.8
	st.Transparency = transparency or 0.12
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	st.Parent = inst
	return st
end

function UIStyle.addGradient(
	inst: Instance,
	topColor: Color3,
	bottomColor: Color3,
	rotation: number?
): UIGradient
	local grad = Instance.new("UIGradient")
	grad.Rotation = rotation or 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topColor),
		ColorSequenceKeypoint.new(1, bottomColor),
	})
	grad.Parent = inst
	return grad
end

-- Subtle, non-harsh outer glow halo + faint inner top sheen so cards feel vibrant and alive
function UIStyle.addSoftGlow(
	target: GuiObject,
	glowColor: Color3,
	cornerPx: number,
	spreadPx: number?,
	intensity: number?
): Frame
	local spread = spreadPx or 6
	local alpha = intensity or 0.78

	local glow = Instance.new("Frame")
	glow.Name = "SoftGlow"
	glow.Size = UDim2.new(1, spread * 2, 1, spread * 2)
	glow.Position = UDim2.new(0, -spread, 0, -spread)
	glow.BackgroundColor3 = glowColor
	glow.BackgroundTransparency = alpha
	glow.BorderSizePixel = 0
	glow.ZIndex = math.max(0, target.ZIndex - 1)
	glow.Parent = target
	UIStyle.addCorner(glow, cornerPx + spread)

	local outerStroke = Instance.new("UIStroke")
	outerStroke.Color = glowColor
	outerStroke.Thickness = 2.5
	outerStroke.Transparency = math.clamp(alpha - 0.14, 0.35, 0.90)
	outerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outerStroke.Parent = glow

	return glow
end

-- Playful chunky 3D "slop" cartoon offset shadow sitting slightly down-right beneath a card/button
function UIStyle.addSlopShadow(
	target: GuiObject,
	cornerPx: number,
	offsetY: number?,
	shadowColor: Color3?
): Frame
	local oy = offsetY or 4
	local shadow = Instance.new("Frame")
	shadow.Name = "SlopShadow"
	shadow.Size = UDim2.new(1, 0, 1, 0)
	shadow.Position = UDim2.new(0, 2, 0, oy)
	shadow.BackgroundColor3 = shadowColor or Color3.fromRGB(10, 8, 22)
	shadow.BackgroundTransparency = 0.28
	shadow.BorderSizePixel = 0
	shadow.ZIndex = math.max(0, target.ZIndex - 1)
	shadow.Parent = target
	UIStyle.addCorner(shadow, cornerPx)
	return shadow
end

-- Subtle glossy arcade highlight bar along the top edge of a card or pill
function UIStyle.addTopGloss(target: GuiObject, cornerPx: number, heightPx: number?): Frame
	local gloss = Instance.new("Frame")
	gloss.Name = "TopGloss"
	gloss.Size = UDim2.new(1, -8, 0, heightPx or 4)
	gloss.Position = UDim2.new(0, 4, 0, 2)
	gloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	gloss.BackgroundTransparency = 0.80
	gloss.BorderSizePixel = 0
	gloss.ZIndex = target.ZIndex + 1
	gloss.Parent = target
	UIStyle.addCorner(gloss, math.max(2, cornerPx - 2))
	return gloss
end

return UIStyle
