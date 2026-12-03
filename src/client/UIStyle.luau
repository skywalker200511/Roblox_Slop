--!strict
-- Shared colorful arcade / "slop" UI styling helpers (Tasks 7–12):
-- - Crisp vibrant borders (UIStroke), subtle outer glow halos, glossy top rim
--   highlights, chunky 3D cartoon drop shadows, text outlines, 2-stop & multi-stop
--   gradients, and pure-Luau clipped geometric UI patterns (diagonal stripes,
--   arcade halftone dots, and angled speed chevrons) requiring zero external assets.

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

local WHITE = Color3.fromRGB(255, 255, 255)

-- In Roblox, a UIGradient directly inside a TextButton/TextLabel multiplies BOTH
-- BackgroundColor3 and TextColor3 (turning dark-gradient buttons' text near-black
-- and tinting colored buttons' text into their background). Mirroring the text onto
-- an un-gradiented child TextLabel keeps button/pill text crisp and full brightness.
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

	-- Move any existing contextual text outline onto the visible proxy label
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

-- Parents a shadow or glow frame as a sibling behind `target` (never as a child,
-- because in ZIndexBehavior.Sibling children always draw over their parent and
-- dim TextButtons) while staying safe around UIListLayout/UIGridLayout containers.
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
	local target: Instance = inst
	local proxy = inst:FindFirstChild("_CleanTextLabel")
	if proxy and proxy:IsA("TextLabel") then
		target = proxy
	end
	local st = Instance.new("UIStroke")
	st.Color = color or UIStyle.Palette.InkDark
	st.Thickness = thickness or 1.8
	st.Transparency = transparency or 0.12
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
		-- Preserve white-to-grey shading gradients on dynamic meter fills (Stamina/Charge)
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

-- Subtle, non-harsh outer glow halo rendered cleanly behind cards and buttons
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
	glow.Name = target.Name .. "_SoftGlow"
	glow.BackgroundColor3 = glowColor
	glow.BackgroundTransparency = alpha
	glow.BorderSizePixel = 0
	UIStyle.addCorner(glow, cornerPx + spread)

	local outerStroke = Instance.new("UIStroke")
	outerStroke.Color = glowColor
	outerStroke.Thickness = 2.5
	outerStroke.Transparency = math.clamp(alpha - 0.14, 0.35, 0.90)
	outerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outerStroke.Parent = glow

	attachBackdropSibling(target, glow, function()
		local s = target.Size
		local p = target.Position
		local a = target.AnchorPoint
		glow.AnchorPoint = a
		glow.Size = UDim2.new(s.X.Scale, s.X.Offset + spread * 2, s.Y.Scale, s.Y.Offset + spread * 2)
		glow.Position = UDim2.new(
			p.X.Scale,
			p.X.Offset + math.round((2 * a.X - 1) * spread),
			p.Y.Scale,
			p.Y.Offset + math.round((2 * a.Y - 1) * spread)
		)
		glow.Rotation = target.Rotation
	end)

	return glow
end

-- Playful chunky 3D "slop" cartoon offset shadow rendered cleanly behind a card/button
function UIStyle.addSlopShadow(
	target: GuiObject,
	cornerPx: number,
	offsetY: number?,
	shadowColor: Color3?
): Frame
	local oy = offsetY or 4
	local shadow = Instance.new("Frame")
	shadow.Name = target.Name .. "_SlopShadow"
	shadow.BackgroundColor3 = shadowColor or Color3.fromRGB(10, 8, 22)
	shadow.BackgroundTransparency = 0.28
	shadow.BorderSizePixel = 0
	UIStyle.addCorner(shadow, cornerPx)

	attachBackdropSibling(target, shadow, function()
		local p = target.Position
		shadow.AnchorPoint = target.AnchorPoint
		shadow.Size = target.Size
		shadow.Position = UDim2.new(p.X.Scale, p.X.Offset + 2, p.Y.Scale, p.Y.Offset + oy)
		shadow.Rotation = target.Rotation
	end)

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

-- Clipped diagonal racing-stripe pattern overlay (pure Luau, zero external textures)
function UIStyle.addDiagonalStripes(
	target: GuiObject,
	cornerPx: number,
	stripeColor: Color3,
	transparency: number?,
	stripeCount: number?,
	stripeWidthPx: number?,
	zIndex: number?
): Frame
	local count = stripeCount or 7
	local widthPx = stripeWidthPx or 20
	local alpha = transparency or 0.90
	local z = zIndex or (target.ZIndex + 1)

	local clip = Instance.new("Frame")
	clip.Name = "StripePatternLayer"
	clip.Size = UDim2.fromScale(1, 1)
	clip.BackgroundTransparency = 1
	clip.BorderSizePixel = 0
	clip.ClipsDescendants = true
	clip.ZIndex = z
	clip.Parent = target
	UIStyle.addCorner(clip, cornerPx)

	for i = 1, count do
		local frac = (i - 0.5) / count
		local bar = Instance.new("Frame")
		bar.Name = "Stripe_" .. tostring(i)
		bar.Size = UDim2.new(0, widthPx, 2.4, 0)
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.new(frac * 1.25 - 0.12, 0, 0.5, 0)
		bar.Rotation = 24
		bar.BackgroundColor3 = stripeColor
		bar.BackgroundTransparency = alpha
		bar.BorderSizePixel = 0
		bar.ZIndex = z
		bar.Parent = clip
	end

	return clip
end

-- Clipped pop-art halftone dot grid overlay for playful arcade menu texture
function UIStyle.addHalftoneDots(
	target: GuiObject,
	cornerPx: number,
	dotColor: Color3,
	transparency: number?,
	cols: number?,
	rows: number?,
	dotSizePx: number?,
	zIndex: number?
): Frame
	local numCols = cols or 8
	local numRows = rows or 3
	local sizePx = dotSizePx or 6
	local alpha = transparency or 0.86
	local z = zIndex or (target.ZIndex + 1)

	local clip = Instance.new("Frame")
	clip.Name = "HalftonePatternLayer"
	clip.Size = UDim2.fromScale(1, 1)
	clip.BackgroundTransparency = 1
	clip.BorderSizePixel = 0
	clip.ClipsDescendants = true
	clip.ZIndex = z
	clip.Parent = target
	UIStyle.addCorner(clip, cornerPx)

	for r = 1, numRows do
		local yScale = (r - 0.5) / numRows
		local rowOffset = if r % 2 == 0 then (0.5 / numCols) else 0
		for c = 1, numCols do
			local xScale = ((c - 0.5) / numCols) + rowOffset
			if xScale <= 1.02 then
				local dot = Instance.new("Frame")
				dot.Name = string.format("Dot_%d_%d", r, c)
				dot.Size = UDim2.new(0, sizePx, 0, sizePx)
				dot.AnchorPoint = Vector2.new(0.5, 0.5)
				dot.Position = UDim2.fromScale(xScale, yScale)
				dot.BackgroundColor3 = dotColor
				dot.BackgroundTransparency = alpha
				dot.BorderSizePixel = 0
				dot.ZIndex = z
				dot.Parent = clip
				UIStyle.addCorner(dot, sizePx)
			end
		end
	end

	return clip
end

-- Clipped angled accent speed-bars along the right edge of cards & banners
function UIStyle.addSpeedAccents(
	target: GuiObject,
	cornerPx: number,
	accentColor: Color3,
	transparency: number?,
	zIndex: number?
): Frame
	local alpha = transparency or 0.84
	local z = zIndex or (target.ZIndex + 1)

	local clip = Instance.new("Frame")
	clip.Name = "SpeedAccentLayer"
	clip.Size = UDim2.fromScale(1, 1)
	clip.BackgroundTransparency = 1
	clip.BorderSizePixel = 0
	clip.ClipsDescendants = true
	clip.ZIndex = z
	clip.Parent = target
	UIStyle.addCorner(clip, cornerPx)

	local specs = {
		{ x = 0.78, w = 14, a = alpha },
		{ x = 0.85, w = 8, a = math.min(0.95, alpha + 0.04) },
		{ x = 0.91, w = 22, a = math.min(0.95, alpha + 0.05) },
	}
	for idx, sp in specs do
		local bar = Instance.new("Frame")
		bar.Name = "AccentBar_" .. tostring(idx)
		bar.Size = UDim2.new(0, sp.w, 2.2, 0)
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.new(sp.x, 0, 0.5, 0)
		bar.Rotation = 22
		bar.BackgroundColor3 = accentColor
		bar.BackgroundTransparency = sp.a
		bar.BorderSizePixel = 0
		bar.ZIndex = z
		bar.Parent = clip
	end

	return clip
end

return UIStyle
