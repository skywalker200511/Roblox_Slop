--!strict
-- Pure-Luau Floating Cosmetic Icon / Logo Builder for the Left-Side Shop
-- & Pop-Out HUD Button Icons (Shopping Cart + Locker Room Jersey-on-Hanger):
-- Renders bespoke, recognizable miniature artwork for every cosmetic item
-- (hairstyles, dyes, facial hair, kits, socks, cleats, boot patterns & trails,
-- headwear/armwear/neckwear/legwear, and goal celebration poses) inside a
-- floating animated badge so players can see each item visually at a glance.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local UIStyle = require(script.Parent.UIStyle)

local CosmeticIconBuilder = {}

local P = UIStyle.Palette

export type FloatingIconHandle = {
	Container: Frame,
	FloatRoot: Frame,
	Shadow: Frame,
	Halo: Frame?,
	Phase: number,
	IsLegendary: boolean,
}

local SKIN_BASE = Color3.fromRGB(224, 182, 146)
local SKIN_SHADOW = Color3.fromRGB(186, 142, 108)
local HAIR_DARK = Color3.fromRGB(36, 32, 42)
local HAIR_MID = Color3.fromRGB(72, 54, 44)
local JERSEY_BLUE = Color3.fromRGB(56, 152, 255)
local WHITE = Color3.fromRGB(246, 248, 254)
local DARK_SOLE = Color3.fromRGB(24, 24, 34)
local CARBON = Color3.fromRGB(52, 58, 72)

local function addBox(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	color: Color3,
	radius: number?,
	rot: number?,
	z: number?,
	transparency: number?
): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.new(0, x, 0, y)
	f.Size = UDim2.new(0, w, 0, h)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Rotation = rot or 0
	f.Active = false
	f.ZIndex = z or 14
	f.Parent = parent
	if radius and radius > 0 then
		UIStyle.addCorner(f, radius)
	end
	return f
end

local function addStroke(inst: Instance, color: Color3, thickness: number?, transparency: number?)
	local st = Instance.new("UIStroke")
	st.Color = color
	st.Thickness = thickness or 1.2
	st.Transparency = transparency or 0
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = inst
end

local function addSpark(parent: Instance, x: number, y: number, size: number, color: Color3, z: number?)
	addBox(parent, x, y, size, size, color, 1, 45, z or 19)
end

-- Stylized head base for Hairstyles, Facial Hair & Headwear
local function drawHeadBase(root: Frame, yOffset: number?)
	local yo = yOffset or 0
	addBox(root, 24, 36 + yo, 10, 8, SKIN_SHADOW, 3, 0, 13) -- neck
	local head = addBox(root, 24, 25 + yo, 22, 23, SKIN_BASE, 10, 0, 14)
	addStroke(head, Color3.fromRGB(90, 62, 46), 1.1, 0.35)
	-- Minimal eyes so the silhouette reads instantly as a face
	addBox(root, 20, 24 + yo, 2.5, 2.5, P.InkDark, 2, 0, 15)
	addBox(root, 28, 24 + yo, 2.5, 2.5, P.InkDark, 2, 0, 15)
end

local function drawHairstyle(root: Frame, item: CosmeticsConfig.CosmeticItem)
	local id = item.Id
	drawHeadBase(root, 2)

	if id == "hair_spiky" then
		addBox(root, 24, 16, 22, 7, HAIR_DARK, 4, 0, 16)
		addBox(root, 15, 11, 5, 11, HAIR_DARK, 2, -26, 16)
		addBox(root, 20, 9, 5, 12, HAIR_DARK, 2, -10, 16)
		addBox(root, 25, 8, 5, 13, HAIR_DARK, 2, 6, 16)
		addBox(root, 31, 10, 5, 11, HAIR_DARK, 2, 22, 16)
		addBox(root, 34, 14, 4, 8, HAIR_DARK, 2, 36, 16)
	elseif id == "hair_slickback" then
		addBox(root, 24, 15, 24, 8, HAIR_MID, 5, -8, 16)
		addBox(root, 27, 13, 21, 7, HAIR_DARK, 4, -14, 17)
		addBox(root, 34, 18, 8, 10, HAIR_DARK, 4, 12, 16)
		addBox(root, 24, 13, 14, 2, Color3.fromRGB(130, 108, 94), 1, -12, 18, 0.35)
	elseif id == "hair_mullet" then
		addBox(root, 23, 15, 20, 7, HAIR_DARK, 4, -4, 16)
		addBox(root, 15, 12, 6, 7, HAIR_DARK, 3, -14, 16)
		-- Flowing back mullet curtain
		addBox(root, 34, 24, 9, 18, HAIR_DARK, 4, 8, 13)
		addBox(root, 36, 32, 7, 10, HAIR_MID, 3, 16, 13)
		addBox(root, 32, 33, 6, 9, HAIR_DARK, 3, 6, 13)
	elseif id == "hair_mohawk" or id == "hair_ember_mohawk" then
		local isEmber = (id == "hair_ember_mohawk")
		local crestCol = if isEmber then Color3.fromRGB(255, 112, 36) else HAIR_DARK
		local tipCol = if isEmber then P.Gold else Color3.fromRGB(84, 78, 94)
		addBox(root, 24, 12, 8, 15, crestCol, 3, 0, 16)
		addBox(root, 24, 7, 6, 9, tipCol, 3, 0, 17)
		addBox(root, 20, 10, 4, 8, crestCol, 2, -16, 16)
		addBox(root, 28, 10, 4, 8, crestCol, 2, 16, 16)
		if isEmber then
			addSpark(root, 15, 9, 4, P.Gold, 19)
			addSpark(root, 33, 8, 4, P.Orange, 19)
			addSpark(root, 24, 3, 5, Color3.fromRGB(255, 238, 140), 19)
		end
	elseif id == "hair_manbun" then
		addBox(root, 24, 16, 22, 6, HAIR_DARK, 4, 0, 16)
		local bun = addBox(root, 24, 8, 11, 10, HAIR_DARK, 6, 0, 16)
		addStroke(bun, HAIR_MID, 1.0, 0.3)
		addBox(root, 24, 12, 10, 3, P.Cyan, 2, 0, 17) -- hair tie band
	elseif id == "hair_afro" then
		addBox(root, 24, 14, 28, 16, HAIR_DARK, 10, 0, 16)
		addBox(root, 14, 17, 13, 13, HAIR_DARK, 7, 0, 16)
		addBox(root, 34, 17, 13, 13, HAIR_DARK, 7, 0, 16)
		addBox(root, 24, 9, 20, 12, Color3.fromRGB(50, 44, 56), 7, 0, 17)
	elseif id == "hair_braids" or id == "hair_gold_braids" then
		local hasGold = (id == "hair_gold_braids")
		addBox(root, 24, 15, 22, 7, HAIR_DARK, 4, 0, 16)
		-- Hanging side braids
		for _, bx in { 13, 16, 32, 35 } do
			addBox(root, bx, 27, 4, 18, HAIR_DARK, 2, if bx < 24 then 8 else -8, 16)
			if hasGold then
				addBox(root, bx, 24, 4.5, 2.5, P.Gold, 1, 0, 18)
				addBox(root, bx, 31, 4.5, 2.5, P.Gold, 1, 0, 18)
			end
		end
		-- Cornrow lines on top
		addBox(root, 20, 14, 2, 7, HAIR_MID, 1, 0, 17)
		addBox(root, 24, 14, 2, 7, HAIR_MID, 1, 0, 17)
		addBox(root, 28, 14, 2, 7, HAIR_MID, 1, 0, 17)
	elseif id == "hair_dreadlocks" or id == "hair_frost_locs" then
		local isFrost = (id == "hair_frost_locs")
		local baseCol = if isFrost then Color3.fromRGB(72, 138, 198) else HAIR_DARK
		local tipCol = if isFrost then Color3.fromRGB(196, 244, 255) else HAIR_MID
		addBox(root, 24, 14, 24, 8, baseCol, 5, 0, 16)
		for _, lx in { 12, 16, 32, 36 } do
			addBox(root, lx, 26, 5, 19, baseCol, 3, if lx < 24 then 10 else -10, 16)
			addBox(root, lx, 34, 4.5, 5, tipCol, 3, 0, 17)
		end
		if isFrost then
			addSpark(root, 13, 9, 4, Color3.fromRGB(186, 244, 255), 19)
			addSpark(root, 35, 9, 4, WHITE, 19)
			addSpark(root, 24, 5, 4.5, P.Cyan, 19)
		end
	elseif id == "hair_frosted_fade" then
		addBox(root, 24, 16, 21, 7, HAIR_DARK, 4, 0, 16)
		-- Bright frosted blonde/silver top tips
		addBox(root, 24, 12, 19, 5, Color3.fromRGB(234, 238, 246), 3, 0, 17)
		addBox(root, 19, 10, 5, 4, WHITE, 2, -10, 17)
		addBox(root, 24, 9, 5, 4, WHITE, 2, 0, 17)
		addBox(root, 29, 10, 5, 4, WHITE, 2, 10, 17)
	elseif id == "hair_solar_flow" then
		-- Radiant golden footballer flow + floating solar halo
		addBox(root, 24, 16, 24, 9, Color3.fromRGB(242, 174, 46), 5, -6, 16)
		addBox(root, 28, 14, 20, 7, P.Gold, 4, -14, 17)
		addBox(root, 35, 22, 8, 12, Color3.fromRGB(234, 142, 36), 4, 14, 15)
		local halo = addBox(root, 24, 6, 24, 6, P.Gold, 4, 0, 18, 0.82)
		addStroke(halo, P.Gold, 2.0, 0)
		addSpark(root, 11, 8, 4, P.Gold, 19)
		addSpark(root, 37, 7, 4.5, WHITE, 19)
	else
		-- BuzzCut / Fade / CurlyTop / Bald
		if id == "hair_curlytop" then
			addBox(root, 24, 14, 22, 9, HAIR_DARK, 5, 0, 16)
			addBox(root, 18, 11, 8, 7, HAIR_MID, 4, 0, 17)
			addBox(root, 25, 10, 9, 7, HAIR_DARK, 4, 0, 17)
			addBox(root, 31, 12, 7, 6, HAIR_MID, 4, 0, 17)
		elseif id ~= "hair_bald" then
			addBox(root, 24, 16, 21, 6, HAIR_DARK, 4, 0, 16)
		end
	end
end

local function drawHairColor(root: Frame, item: CosmeticsConfig.CosmeticItem)
	local col = item.Color or P.Cyan
	-- Stylish dye droplet + paint highlight
	local drop = addBox(root, 24, 27, 26, 26, col, 13, 0, 15)
	addStroke(drop, WHITE, 1.8, 0.15)
	local tip = addBox(root, 24, 14, 14, 14, col, 3, 45, 14)
	addStroke(tip, WHITE, 1.5, 0.25)
	-- Inner specular highlight
	addBox(root, 19, 24, 5, 10, WHITE, 3, 18, 17, 0.45)
	addSpark(root, 35, 13, 5, P.Gold, 19)
end

local function drawFacialHair(root: Frame, item: CosmeticsConfig.CosmeticItem)
	local id = item.Id
	drawHeadBase(root, -1)

	if id == "facial_mustache" then
		addBox(root, 21, 29, 7, 3.5, HAIR_DARK, 2, -12, 17)
		addBox(root, 27, 29, 7, 3.5, HAIR_DARK, 2, 12, 17)
	elseif id == "facial_goatee" then
		addBox(root, 24, 29, 10, 3, HAIR_DARK, 2, 0, 17)
		addBox(root, 24, 34, 9, 6, HAIR_DARK, 3, 0, 17)
	elseif id == "facial_short_beard" then
		addBox(root, 24, 33, 21, 9, HAIR_DARK, 5, 0, 16)
		addBox(root, 24, 30, 12, 4, SKIN_BASE, 2, 0, 17)
		addBox(root, 24, 29, 9, 2.5, HAIR_DARK, 1, 0, 18)
	elseif id == "facial_full_beard" then
		addBox(root, 24, 34, 23, 14, HAIR_DARK, 7, 0, 16)
		addBox(root, 24, 30, 10, 3.5, SKIN_BASE, 2, 0, 17)
		addBox(root, 24, 29, 10, 3, HAIR_MID, 1, 0, 18)
	else
		addBox(root, 24, 33, 18, 6, HAIR_DARK, 4, 0, 16, 0.65)
	end
end

local function drawKit(root: Frame, item: CosmeticsConfig.CosmeticItem)
	local id = item.Id
	if item.Slot == "SockStyle" then
		-- Lower leg + sock silhouette
		addBox(root, 24, 18, 12, 22, SKIN_BASE, 4, 0, 14)
		if id == "sock_lowcut" then
			-- Low ankle sock exposing calf
			local sock = addBox(root, 24, 33, 13, 10, WHITE, 3, 0, 16)
			addStroke(sock, P.Cyan, 1.4, 0.2)
			addBox(root, 28, 37, 16, 7, WHITE, 4, 0, 16)
			addBox(root, 24, 29, 13, 2.5, JERSEY_BLUE, 1, 0, 17)
		elseif id == "sock_grip" then
			-- Team upper sock + white grip foot + tape band + grip dots
			addBox(root, 24, 19, 13, 14, JERSEY_BLUE, 3, 0, 15)
			addBox(root, 24, 27, 14, 3.5, WHITE, 1, 0, 17) -- ankle tape
			local foot = addBox(root, 26, 35, 18, 9, WHITE, 4, 0, 16)
			addStroke(foot, Color3.fromRGB(160, 174, 196), 1.0, 0.2)
			for _, gx in { 20, 25, 30 } do
				addBox(root, gx, 38, 2.5, 2.5, P.Lime, 2, 0, 18)
			end
		else
			addBox(root, 24, 24, 13, 22, JERSEY_BLUE, 3, 0, 15)
			addBox(root, 27, 36, 17, 8, JERSEY_BLUE, 4, 0, 16)
		end
		return
	end

	-- Mini jersey silhouette
	local torso = addBox(root, 24, 26, 20, 24, JERSEY_BLUE, 4, 0, 15)
	addStroke(torso, Color3.fromRGB(168, 224, 255), 1.3, 0.2)
	addBox(root, 24, 14, 8, 4, P.BgDark, 3, 0, 16) -- collar cutout
	-- Short jersey sleeves
	addBox(root, 12, 20, 9, 10, JERSEY_BLUE, 3, 24, 14)
	addBox(root, 36, 20, 9, 10, JERSEY_BLUE, 3, -24, 14)

	if id == "sleeve_long" then
		addBox(root, 9, 29, 7, 16, JERSEY_BLUE, 3, 14, 13)
		addBox(root, 39, 29, 7, 16, JERSEY_BLUE, 3, -14, 13)
		addBox(root, 8, 36, 7, 2.5, WHITE, 1, 14, 15)
		addBox(root, 40, 36, 7, 2.5, WHITE, 1, -14, 15)
	elseif id == "sleeve_comp_black" or id == "sleeve_comp_white" then
		local underCol = item.Color or DARK_SOLE
		local leftU = addBox(root, 9, 29, 6, 16, underCol, 3, 14, 13)
		local rightU = addBox(root, 39, 29, 6, 16, underCol, 3, -14, 13)
		addStroke(leftU, P.Cyan, 1.0, 0.45)
		addStroke(rightU, P.Cyan, 1.0, 0.45)
	elseif id == "sleeve_retro_collar" then
		-- Prominent folded white retro polo collar
		addBox(root, 20, 15, 9, 5, WHITE, 2, 24, 18)
		addBox(root, 28, 15, 9, 5, WHITE, 2, -24, 18)
		addBox(root, 24, 19, 3, 6, WHITE, 1, 0, 17)
	end
end

-- Reusable side-profile football cleat silhouette
local function drawCleatSilhouette(
	root: Frame,
	upperColor: Color3,
	accentColor: Color3,
	soleColor: Color3,
	offsetX: number?,
	offsetY: number?,
	rotDeg: number?
): Frame
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.new(0, 24 + (offsetX or 0), 0, 26 + (offsetY or 0))
	holder.Size = UDim2.new(0, 44, 0, 30)
	holder.BackgroundTransparency = 1
	holder.Rotation = rotDeg or -6
	holder.Active = false
	holder.ZIndex = 14
	holder.Parent = root

	-- Ankle collar
	addBox(holder, 11, 9, 11, 12, accentColor, 4, -8, 14)
	-- Main boot upper
	local upper = addBox(holder, 21, 16, 28, 13, upperColor, 5, 0, 15)
	addStroke(upper, Color3.fromRGB(255, 255, 255), 1.1, 0.55)
	-- Tapered toe box
	addBox(holder, 34, 18, 13, 9, upperColor, 5, 10, 15)
	-- Soleplate
	addBox(holder, 23, 23, 33, 4, soleColor, 2, 0, 16)
	-- 4 Cleat studs
	for _, sx in { 10, 18, 28, 35 } do
		addBox(holder, sx, 26, 3.5, 3.5, soleColor, 1, 0, 16)
	end

	return holder
end

local function drawBoot(root: Frame, item: CosmeticsConfig.CosmeticItem)
	local id = item.Id
	if item.Slot == "BootColor" then
		local base = item.Color or WHITE
		local sec = item.SecondaryColor or DARK_SOLE
		local shoe = drawCleatSilhouette(root, base, sec, DARK_SOLE, 0, 1, -6)
		addBox(shoe, 22, 16, 12, 3, sec, 1, -18, 17)
		return
	end

	if id == "bpat_stripes" then
		local shoe = drawCleatSilhouette(root, WHITE, JERSEY_BLUE, DARK_SOLE)
		addBox(shoe, 18, 16, 3, 11, JERSEY_BLUE, 1, 22, 17)
		addBox(shoe, 23, 16, 3, 11, P.Cyan, 1, 22, 17)
		addBox(shoe, 28, 16, 3, 10, JERSEY_BLUE, 1, 22, 17)
	elseif id == "bpat_half" then
		local shoe = drawCleatSilhouette(root, Color3.fromRGB(236, 62, 82), P.Cyan, DARK_SOLE)
		addBox(shoe, 13, 16, 13, 13, P.Cyan, 4, 0, 16)
	elseif id == "bpat_heel_counter" then
		local shoe = drawCleatSilhouette(root, Color3.fromRGB(224, 230, 240), P.Orange, DARK_SOLE)
		addBox(shoe, 10, 15, 10, 14, P.Orange, 4, 0, 17)
	elseif id == "bpat_camo" then
		local shoe = drawCleatSilhouette(root, Color3.fromRGB(98, 118, 76), Color3.fromRGB(58, 72, 48), DARK_SOLE)
		addBox(shoe, 16, 15, 8, 5, Color3.fromRGB(54, 66, 44), 2, 12, 17)
		addBox(shoe, 26, 17, 9, 5, Color3.fromRGB(134, 146, 98), 2, -14, 17)
		addBox(shoe, 21, 13, 6, 4, Color3.fromRGB(46, 52, 42), 2, 0, 17)
	elseif id == "bpat_lightning" then
		local shoe = drawCleatSilhouette(root, Color3.fromRGB(36, 42, 68), P.Gold, DARK_SOLE)
		addBox(shoe, 18, 14, 11, 3, P.Gold, 1, -24, 17)
		addBox(shoe, 23, 16, 8, 3, P.Gold, 1, 28, 17)
		addBox(shoe, 28, 18, 10, 3, P.Cyan, 1, -24, 17)
	elseif id == "bpat_gold_sole" then
		local shoe = drawCleatSilhouette(root, Color3.fromRGB(38, 40, 52), P.Gold, P.Gold)
		addBox(shoe, 10, 16, 9, 12, P.Gold, 4, 0, 17)
		addSpark(root, 35, 34, 4, P.Gold, 19)
	elseif id == "bpat_mismatched" then
		-- Two overlapping cleats: Red left + Blue right
		drawCleatSilhouette(root, Color3.fromRGB(238, 58, 72), WHITE, DARK_SOLE, -3, -5, -14)
		drawCleatSilhouette(root, Color3.fromRGB(48, 138, 255), WHITE, DARK_SOLE, 3, 6, 8)
	elseif id == "bpat_carbon" then
		local shoe = drawCleatSilhouette(root, CARBON, Color3.fromRGB(30, 34, 44), P.Cyan)
		for _, cx in { 15, 21, 27, 32 } do
			addBox(shoe, cx, 16, 2.5, 10, Color3.fromRGB(84, 94, 112), 1, 32, 17)
		end
	elseif id == "bpat_blaze_runners" then
		local shoe = drawCleatSilhouette(root, Color3.fromRGB(224, 62, 34), P.Gold, Color3.fromRGB(255, 120, 32), 3, 1, -8)
		addBox(shoe, 22, 16, 15, 3.5, P.Gold, 2, -12, 17)
		-- Trailing flame streaks behind heel
		addBox(root, 6, 22, 10, 3.5, P.Orange, 2, -8, 18)
		addBox(root, 4, 28, 12, 3.5, P.Gold, 2, -8, 18)
		addSpark(root, 9, 13, 4.5, P.Gold, 19)
		addSpark(root, 39, 14, 4, P.Orange, 19)
	elseif id == "bpat_volt_phantoms" then
		local shoe = drawCleatSilhouette(root, Color3.fromRGB(26, 48, 92), P.Cyan, P.Cyan, 3, 1, -8)
		addBox(shoe, 21, 15, 14, 3, P.Gold, 1, -22, 17)
		addBox(root, 7, 20, 9, 2.5, P.Cyan, 1, 26, 18)
		addBox(root, 6, 26, 10, 2.5, P.Gold, 1, -28, 18)
		addSpark(root, 10, 12, 4.5, P.Cyan, 19)
		addSpark(root, 40, 15, 4, P.Gold, 19)
	elseif id == "bpat_frost_striders" then
		local shoe = drawCleatSilhouette(root, Color3.fromRGB(112, 204, 246), WHITE, Color3.fromRGB(186, 244, 255), 3, 1, -8)
		addBox(root, 7, 25, 8, 8, Color3.fromRGB(196, 244, 255), 4, 0, 18, 0.35)
		addBox(root, 4, 31, 6, 6, WHITE, 3, 0, 18, 0.40)
		addSpark(root, 10, 13, 4.5, WHITE, 19)
		addSpark(root, 39, 12, 4, P.Cyan, 19)
	elseif id == "bpat_golden_boots" then
		local shoe = drawCleatSilhouette(root, P.Gold, Color3.fromRGB(255, 244, 176), Color3.fromRGB(198, 142, 24), 1, 1, -8)
		addBox(shoe, 22, 15, 18, 3, WHITE, 2, -10, 17, 0.35)
		addSpark(root, 10, 11, 5, WHITE, 19)
		addSpark(root, 38, 12, 5.5, P.Gold, 19)
		addSpark(root, 7, 28, 4, P.Gold, 19)
	else
		drawCleatSilhouette(root, WHITE, DARK_SOLE, DARK_SOLE)
	end
end

local function drawAccessory(root: Frame, item: CosmeticsConfig.CosmeticItem)
	local id = item.Id
	if id == "acchead_thin_band" then
		drawHeadBase(root, 1)
		local band = addBox(root, 24, 19, 23, 3.5, WHITE, 2, 0, 17)
		addStroke(band, P.Cyan, 1.0, 0.3)
	elseif id == "acchead_sweatband" then
		drawHeadBase(root, 1)
		local band = addBox(root, 24, 18, 24, 7, WHITE, 3, 0, 17)
		addStroke(band, Color3.fromRGB(160, 172, 196), 1.0, 0.25)
		addBox(root, 24, 18, 22, 2, P.CoralRed, 1, 0, 18)
	elseif id == "acchead_face_mask" or id == "acchead_phantom_mask" then
		local isPhantom = (id == "acchead_phantom_mask")
		drawHeadBase(root, 1)
		local mask = addBox(root, 24, 24, 22, 11, if isPhantom then Color3.fromRGB(28, 30, 44) else CARBON, 5, 0, 17)
		addStroke(mask, if isPhantom then P.Cyan else Color3.fromRGB(140, 152, 174), 1.4, 0.1)
		-- Eye cutouts (glowing slits on Phantom Mask)
		local eyeCol = if isPhantom then P.Cyan else SKIN_BASE
		addBox(root, 19, 23, 5.5, 3, eyeCol, 2, 0, 18)
		addBox(root, 29, 23, 5.5, 3, eyeCol, 2, 0, 18)
		if isPhantom then
			addSpark(root, 12, 13, 4.5, P.Cyan, 19)
			addSpark(root, 36, 13, 4.5, P.Gold, 19)
		end
	elseif id == "acchead_visor" then
		drawHeadBase(root, 1)
		local visor = addBox(root, 24, 23, 24, 8, Color3.fromRGB(32, 92, 146), 4, 0, 17)
		addStroke(visor, P.Cyan, 1.5, 0.05)
		addBox(root, 18, 22, 6, 2.5, WHITE, 1, -24, 18, 0.35)
	elseif id == "acchead_crown_band" then
		drawHeadBase(root, 3)
		local band = addBox(root, 24, 19, 23, 4.5, P.Gold, 2, 0, 17)
		addStroke(band, WHITE, 1.0, 0.35)
		-- 3 regal crown points
		addBox(root, 17, 14, 5, 7, P.Gold, 1, -12, 17)
		addBox(root, 24, 12, 6, 9, P.Gold, 1, 0, 17)
		addBox(root, 31, 14, 5, 7, P.Gold, 1, 12, 17)
		addSpark(root, 12, 9, 4.5, WHITE, 19)
		addSpark(root, 36, 9, 4.5, P.Gold, 19)
	elseif id == "accarm_wrist_tape" then
		-- Arm silhouette + crisp white wrapped wrist tape
		addBox(root, 24, 25, 12, 30, SKIN_BASE, 5, -14, 14)
		local tape = addBox(root, 26, 31, 13, 8, WHITE, 2, -14, 16)
		addStroke(tape, Color3.fromRGB(168, 178, 198), 1.0, 0.25)
		addBox(root, 26, 31, 12, 1.5, Color3.fromRGB(196, 204, 220), 1, -14, 17)
	elseif id == "accarm_forearm_sleeve" then
		addBox(root, 24, 24, 12, 32, SKIN_BASE, 5, -16, 14)
		local slv = addBox(root, 25, 26, 13, 19, Color3.fromRGB(36, 46, 78), 4, -16, 16)
		addStroke(slv, P.Cyan, 1.3, 0.2)
		addBox(root, 25, 26, 3, 14, P.Cyan, 1, -16, 17)
	elseif id == "accarm_gloves" then
		-- Footballer winter glove
		local palm = addBox(root, 24, 27, 17, 15, CARBON, 5, 0, 16)
		addStroke(palm, Color3.fromRGB(142, 154, 176), 1.2, 0.2)
		addBox(root, 24, 36, 14, 6, Color3.fromRGB(32, 36, 46), 2, 0, 16) -- wrist cuff
		-- Fingers + thumb
		for _, fx in { 18, 22, 26, 30 } do
			addBox(root, fx, 16, 3.6, 11, CARBON, 2, 0, 15)
		end
		addBox(root, 14, 26, 6, 4, CARBON, 2, -32, 15)
	elseif id == "accarm_captain" or id == "accarm_gold_captain" then
		local isGold = (id == "accarm_gold_captain")
		addBox(root, 24, 24, 14, 30, SKIN_BASE, 6, -8, 14)
		local band = addBox(root, 24, 23, 16, 11, if isGold then P.Gold else P.Cyan, 3, -8, 16)
		addStroke(band, WHITE, 1.4, 0.2)
		local cLbl = Instance.new("TextLabel")
		cLbl.Size = UDim2.fromScale(1, 1)
		cLbl.BackgroundTransparency = 1
		cLbl.Font = Enum.Font.GothamBlack
		cLbl.Text = "C"
		cLbl.TextColor3 = P.InkDark
		cLbl.TextSize = 11
		cLbl.Active = false
		cLbl.ZIndex = 18
		cLbl.Parent = band
		if isGold then
			addSpark(root, 11, 12, 4.5, P.Gold, 19)
			addSpark(root, 37, 14, 4.5, WHITE, 19)
		end
	elseif id == "accarm_gold_bands" then
		local b1 = addBox(root, 17, 22, 13, 12, P.Gold, 5, -14, 16)
		local b2 = addBox(root, 31, 28, 13, 12, P.Gold, 5, 14, 17)
		addStroke(b1, WHITE, 1.3, 0.2)
		addStroke(b2, WHITE, 1.3, 0.2)
		addBox(root, 17, 22, 5, 5, Color3.fromRGB(88, 56, 16), 3, 0, 17)
		addBox(root, 31, 28, 5, 5, Color3.fromRGB(88, 56, 16), 3, 0, 18)
	elseif id == "accneck_snood" then
		-- Ribbed winter neck warmer / snood
		local snood = addBox(root, 24, 25, 24, 19, Color3.fromRGB(48, 56, 76), 7, 0, 16)
		addStroke(snood, P.Cyan, 1.4, 0.25)
		addBox(root, 24, 18, 20, 4, Color3.fromRGB(28, 32, 46), 3, 0, 17)
		addBox(root, 24, 24, 20, 2, Color3.fromRGB(78, 90, 116), 1, 0, 17)
		addBox(root, 24, 29, 20, 2, Color3.fromRGB(78, 90, 116), 1, 0, 17)
	elseif id == "accleg_ankle_tape" then
		addBox(root, 24, 20, 11, 22, SKIN_BASE, 4, 0, 14)
		addBox(root, 27, 36, 17, 7, DARK_SOLE, 3, 0, 15)
		local wrap = addBox(root, 24, 28, 13, 8, WHITE, 2, 0, 17)
		addStroke(wrap, P.Lime, 1.2, 0.25)
		addBox(root, 24, 28, 11, 1.5, Color3.fromRGB(186, 196, 212), 1, 16, 18)
		addBox(root, 24, 28, 11, 1.5, Color3.fromRGB(186, 196, 212), 1, -16, 18)
	else
		addBox(root, 24, 24, 22, 22, P.Purple, 11, 0, 15, 0.35)
	end
end

local function drawCelebration(root: Frame, item: CosmeticsConfig.CosmeticItem)
	local id = item.Id
	local figCol = if item.Rarity == "Legendary" then P.Gold else WHITE
	local accent = if item.Rarity == "Legendary"
		then P.Orange
		elseif item.Rarity == "Epic" then P.Pink
		elseif item.Rarity == "Rare" then P.Cyan
		else P.Lime

	if id == "cel_arms_wide" then
		-- Airplane arms wide
		addBox(root, 24, 14, 8, 8, figCol, 4, 0, 16)
		addBox(root, 24, 24, 6, 12, accent, 3, 10, 15)
		addBox(root, 24, 20, 30, 4, figCol, 2, -12, 16) -- outstretched wings
		addBox(root, 21, 34, 4, 10, figCol, 2, 18, 15)
		addBox(root, 27, 34, 4, 10, figCol, 2, -22, 15)
	elseif id == "cel_point_sky" then
		addBox(root, 24, 18, 8, 8, figCol, 4, 0, 16)
		addBox(root, 24, 28, 6, 11, accent, 3, 0, 15)
		addBox(root, 17, 14, 3.5, 14, figCol, 2, -14, 16) -- left arm raised
		addBox(root, 31, 14, 3.5, 14, figCol, 2, 14, 16) -- right arm raised
		addBox(root, 21, 37, 4, 9, figCol, 2, 8, 15)
		addBox(root, 27, 37, 4, 9, figCol, 2, -8, 15)
		addSpark(root, 15, 5, 4, P.Gold, 19)
		addSpark(root, 33, 5, 4, P.Gold, 19)
	elseif id == "cel_knee_slide" then
		addBox(root, 26, 15, 8, 8, figCol, 4, 0, 16)
		addBox(root, 24, 25, 6, 12, accent, 3, -18, 15)
		addBox(root, 32, 22, 11, 3.5, figCol, 2, -26, 16)
		addBox(root, 18, 34, 12, 4.5, figCol, 2, 4, 16) -- sliding knees
		-- Turf grass spray flecks
		addBox(root, 9, 36, 5, 2.5, P.Lime, 1, -24, 18)
		addBox(root, 12, 31, 4, 2.5, P.Lime, 1, -35, 18)
		addBox(root, 7, 32, 3.5, 2.5, Color3.fromRGB(164, 244, 148), 1, -18, 18)
	elseif id == "cel_shush" then
		drawHeadBase(root, 1)
		-- Raised index finger over lips + quiet waves
		addBox(root, 24, 31, 4, 12, WHITE, 2, 0, 18)
		addBox(root, 10, 26, 5, 2, P.Cyan, 1, -20, 18)
		addBox(root, 38, 26, 5, 2, P.Cyan, 1, 20, 18)
	elseif id == "cel_calma" then
		addBox(root, 24, 14, 8, 8, figCol, 4, 0, 16)
		addBox(root, 24, 24, 6, 12, accent, 3, 0, 15)
		addBox(root, 14, 25, 10, 3.5, figCol, 2, -14, 16) -- palms pressing down
		addBox(root, 34, 25, 10, 3.5, figCol, 2, 14, 16)
		addBox(root, 13, 30, 8, 2, P.Cyan, 1, 0, 18)
		addBox(root, 35, 30, 8, 2, P.Cyan, 1, 0, 18)
		addBox(root, 21, 35, 4, 10, figCol, 2, 6, 15)
		addBox(root, 27, 35, 4, 10, figCol, 2, -6, 15)
	elseif id == "cel_cold" then
		addBox(root, 24, 14, 8, 8, figCol, 4, 0, 16)
		addBox(root, 24, 25, 8, 12, accent, 3, 0, 15)
		-- Crossed arms X over chest
		addBox(root, 24, 24, 16, 3.5, figCol, 2, 30, 17)
		addBox(root, 24, 24, 16, 3.5, figCol, 2, -30, 17)
		addBox(root, 21, 36, 4, 9, figCol, 2, 6, 15)
		addBox(root, 27, 36, 4, 9, figCol, 2, -6, 15)
		addSpark(root, 11, 14, 4.5, Color3.fromRGB(168, 242, 255), 19)
		addSpark(root, 37, 14, 4.5, P.Cyan, 19)
	elseif id == "cel_shuffle" then
		addBox(root, 24, 13, 8, 8, figCol, 4, 0, 16)
		addBox(root, 24, 23, 6, 11, accent, 3, -8, 15)
		addBox(root, 16, 22, 9, 3.5, figCol, 2, -28, 16)
		addBox(root, 32, 22, 9, 3.5, figCol, 2, 28, 16)
		-- Kicking shuffle legs + motion bars
		addBox(root, 18, 33, 4, 11, figCol, 2, 34, 16)
		addBox(root, 31, 32, 4, 11, figCol, 2, -38, 16)
		addBox(root, 24, 40, 20, 2.5, P.Cyan, 2, 0, 18)
	elseif id == "cel_siuu" or id == "cel_shockwave_siuu" then
		local isShock = (id == "cel_shockwave_siuu")
		addBox(root, 24, 11, 8, 8, figCol, 4, 0, 16)
		addBox(root, 24, 21, 7, 11, accent, 3, 0, 15)
		-- Wide swept-back Siuu arms & wide power stance legs
		addBox(root, 14, 23, 11, 3.5, figCol, 2, -36, 16)
		addBox(root, 34, 23, 11, 3.5, figCol, 2, 36, 16)
		addBox(root, 18, 32, 4, 11, figCol, 2, 26, 16)
		addBox(root, 30, 32, 4, 11, figCol, 2, -26, 16)
		if isShock then
			local ring = addBox(root, 24, 38, 34, 8, P.Gold, 6, 0, 17, 0.72)
			addStroke(ring, P.Gold, 2.0, 0)
			addSpark(root, 9, 34, 4.5, WHITE, 19)
			addSpark(root, 39, 34, 4.5, P.Gold, 19)
		else
			local arc = addBox(root, 24, 16, 26, 6, P.Pink, 4, 0, 14, 0.75)
			addStroke(arc, P.Pink, 1.4, 0.1)
		end
	elseif id == "cel_backflip" or id == "cel_firework_backflip" then
		local isFw = (id == "cel_firework_backflip")
		-- Flip orbit ring + inverted tucked footballer
		local ring = addBox(root, 24, 24, 32, 32, accent, 16, 0, 13, 0.85)
		addStroke(ring, accent, 1.8, 0.15)
		addBox(root, 24, 30, 7, 7, figCol, 4, 0, 16) -- upside-down head
		addBox(root, 24, 21, 7, 10, accent, 3, 14, 15) -- tucked torso
		addBox(root, 19, 15, 9, 4, figCol, 2, -24, 16) -- tucked legs
		if isFw then
			addSpark(root, 10, 10, 5, P.Gold, 19)
			addSpark(root, 38, 10, 5, P.Orange, 19)
			addSpark(root, 24, 5, 5.5, WHITE, 19)
			addSpark(root, 38, 36, 4.5, P.Gold, 19)
		end
	elseif id == "cel_meditation" then
		addBox(root, 24, 14, 8, 8, figCol, 4, 0, 16)
		addBox(root, 24, 24, 7, 11, accent, 3, 0, 15)
		addBox(root, 24, 33, 22, 5, figCol, 3, 0, 16) -- cross-legged base
		addBox(root, 15, 25, 8, 3.5, figCol, 2, 24, 16)
		addBox(root, 33, 25, 8, 3.5, figCol, 2, -24, 16)
		local aura = addBox(root, 24, 24, 36, 36, P.Pink, 18, 0, 13, 0.88)
		addStroke(aura, P.Cyan, 1.5, 0.25)
	elseif id == "cel_crown_throne" then
		-- Kneeling silhouette + big floating gold crown + confetti
		addBox(root, 24, 22, 8, 8, WHITE, 4, 0, 16)
		addBox(root, 24, 32, 8, 10, P.Gold, 3, 0, 15)
		addBox(root, 24, 38, 18, 5, WHITE, 2, 0, 16)
		-- Floating 3-point crown
		local crownBase = addBox(root, 24, 13, 18, 5, P.Gold, 2, 0, 18)
		addStroke(crownBase, WHITE, 1.1, 0.25)
		addBox(root, 18, 9, 4.5, 7, P.Gold, 1, -14, 18)
		addBox(root, 24, 8, 5, 8, P.Gold, 1, 0, 18)
		addBox(root, 30, 9, 4.5, 7, P.Gold, 1, 14, 18)
		addSpark(root, 9, 14, 4.5, P.Gold, 19)
		addSpark(root, 39, 14, 4.5, P.Pink, 19)
		addSpark(root, 11, 30, 4, P.Cyan, 19)
		addSpark(root, 37, 29, 4, WHITE, 19)
	else
		-- Default Hop
		addBox(root, 24, 15, 8, 8, figCol, 4, 0, 16)
		addBox(root, 24, 25, 6, 11, accent, 3, 0, 15)
		addBox(root, 16, 16, 3.5, 10, figCol, 2, -28, 16)
		addBox(root, 32, 16, 3.5, 10, figCol, 2, 28, 16)
		addBox(root, 21, 35, 4, 9, figCol, 2, 14, 15)
		addBox(root, 27, 35, 4, 9, figCol, 2, -14, 15)
	end
end

-- Crisp 36x36 pure-Luau Shopping Cart icon for the Lobby ITEM SHOP button
function CosmeticIconBuilder.createShopCartIcon(parent: Instance): Frame
	local canvas = Instance.new("Frame")
	canvas.Name = "ShopCartCanvas"
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.Position = UDim2.fromScale(0.5, 0.5)
	canvas.Size = UDim2.new(0, 36, 0, 36)
	canvas.BackgroundTransparency = 1
	canvas.BorderSizePixel = 0
	canvas.Active = false
	canvas.ZIndex = 12
	canvas.Parent = parent

	-- Translucent golden basket fill so the cart reads bold & full
	addBox(canvas, 21, 18, 15, 9, P.Gold, 2, 0, 13, 0.52)

	-- Handle grip (top-left) + slanted push spine down to bottom axle
	addBox(canvas, 7, 10, 6.5, 3, WHITE, 2, 0, 15)
	addBox(canvas, 11.5, 16.5, 3, 15, WHITE, 2, -16, 15)

	-- Crisp cart basket frame (top rim, bottom rim, slanted front lip)
	addBox(canvas, 21.5, 13, 17, 2.8, WHITE, 2, 0, 16)
	addBox(canvas, 20.5, 22.5, 14.5, 2.8, WHITE, 2, 0, 16)
	addBox(canvas, 28.5, 17.5, 2.8, 11, WHITE, 2, 16, 16)

	-- Inner wire basket grid bars
	addBox(canvas, 21, 17.8, 14, 1.8, WHITE, 1, 0, 15, 0.15)
	addBox(canvas, 18, 17.8, 1.8, 8.5, WHITE, 1, 0, 15, 0.15)
	addBox(canvas, 23.5, 17.8, 1.8, 8.5, WHITE, 1, 0, 15, 0.15)

	-- Lower axle bar + two golden wheels with dark hubs
	addBox(canvas, 20.5, 25.5, 14, 2.2, WHITE, 1, 0, 14)

	local w1 = addBox(canvas, 15.5, 29, 6.2, 6.2, P.Gold, 4, 0, 16)
	addStroke(w1, WHITE, 1.0, 0.15)
	addBox(canvas, 15.5, 29, 2.2, 2.2, P.InkDark, 2, 0, 17)

	local w2 = addBox(canvas, 25.5, 29, 6.2, 6.2, P.Gold, 4, 0, 16)
	addStroke(w2, WHITE, 1.0, 0.15)
	addBox(canvas, 25.5, 29, 2.2, 2.2, P.InkDark, 2, 0, 17)

	-- Golden sparkles popping out of the cart
	addSpark(canvas, 24.5, 7.5, 4.5, P.Gold, 18)
	addSpark(canvas, 18, 6.5, 3, WHITE, 18)

	return canvas
end

-- Crisp 36x36 pure-Luau Jersey-on-Hanger icon for the Lobby LOCKER ROOM button
function CosmeticIconBuilder.createLockerIcon(parent: Instance): Frame
	local canvas = Instance.new("Frame")
	canvas.Name = "LockerJerseyCanvas"
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.Position = UDim2.fromScale(0.5, 0.5)
	canvas.Size = UDim2.new(0, 36, 0, 36)
	canvas.BackgroundTransparency = 1
	canvas.BorderSizePixel = 0
	canvas.Active = false
	canvas.ZIndex = 12
	canvas.Parent = parent

	-- Golden coat-hanger hook & shoulder wire at top
	local hook = addBox(canvas, 18, 5.5, 5.5, 5.5, P.Gold, 3, 0, 14)
	addBox(canvas, 18, 5.5, 2.5, 2.5, Color3.fromRGB(34, 20, 68), 2, 0, 15)
	addBox(canvas, 18, 8.2, 2.2, 3, P.Gold, 1, 0, 15)
	addBox(canvas, 13.5, 10.5, 10.5, 2.2, P.Gold, 1, -20, 15)
	addBox(canvas, 22.5, 10.5, 10.5, 2.2, P.Gold, 1, 20, 15)

	-- Vibrant football jersey sleeves with crisp white cuffs
	local leftSlv = addBox(canvas, 8.5, 16.5, 7.5, 8.5, P.Cyan, 2, 24, 14)
	addStroke(leftSlv, WHITE, 1.0, 0.25)
	addBox(canvas, 6.5, 19.5, 7, 2.2, WHITE, 1, 24, 15)

	local rightSlv = addBox(canvas, 27.5, 16.5, 7.5, 8.5, P.Cyan, 2, -24, 14)
	addStroke(rightSlv, WHITE, 1.0, 0.25)
	addBox(canvas, 29.5, 19.5, 7, 2.2, WHITE, 1, -24, 15)

	-- Jersey body torso
	local torso = addBox(canvas, 18, 22, 16, 19, P.Cyan, 3, 0, 15)
	addStroke(torso, WHITE, 1.3, 0.12)
	UIStyle.addGradient(torso, P.Cyan, Color3.fromRGB(38, 104, 224), 90)

	-- Collar cutout
	addBox(canvas, 18, 13, 6.5, 3.6, Color3.fromRGB(34, 20, 68), 3, 0, 16)

	-- Bold "10" squad number on the jersey chest
	local numLbl = Instance.new("TextLabel")
	numLbl.Size = UDim2.new(0, 16, 0, 14)
	numLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	numLbl.Position = UDim2.new(0, 18, 0, 23)
	numLbl.BackgroundTransparency = 1
	numLbl.Font = Enum.Font.GothamBlack
	numLbl.Text = "10"
	numLbl.TextColor3 = WHITE
	numLbl.TextSize = 10
	numLbl.Active = false
	numLbl.ZIndex = 17
	numLbl.Parent = canvas
	UIStyle.addTextOutline(numLbl, P.InkDark, 1.2)

	-- Subtle sparkle accent
	addSpark(canvas, 29.5, 7.5, 3.8, P.Gold, 18)

	return canvas
end

function CosmeticIconBuilder.createIcon(
	parent: Instance,
	item: CosmeticsConfig.CosmeticItem,
	rarityAccent: Color3,
	phase: number
): FloatingIconHandle
	local isLegendary = (item.Rarity == "Legendary")

	local container = Instance.new("Frame")
	container.Name = "FloatingLogo_" .. item.Id
	container.Size = UDim2.new(0, 54, 0, 58)
	container.Position = UDim2.new(0, 17, 0.5, -29)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Active = false
	container.ZIndex = 10
	container.Parent = parent

	-- Soft circular rarity halo behind the floating artwork
	local halo = Instance.new("Frame")
	halo.Name = "Halo"
	halo.AnchorPoint = Vector2.new(0.5, 0.5)
	halo.Position = UDim2.new(0.5, 0, 0.46, 0)
	halo.Size = UDim2.new(0, 46, 0, 46)
	halo.BackgroundColor3 = rarityAccent
	halo.BackgroundTransparency = if isLegendary then 0.68 else 0.80
	halo.BorderSizePixel = 0
	halo.Active = false
	halo.ZIndex = 11
	halo.Parent = container
	UIStyle.addCorner(halo, 24)
	addStroke(halo, rarityAccent, if isLegendary then 1.8 else 1.2, if isLegendary then 0.18 else 0.42)

	-- Soft ground shadow oval that breathes as the icon floats up & down
	local shadow = Instance.new("Frame")
	shadow.Name = "FloatShadow"
	shadow.AnchorPoint = Vector2.new(0.5, 0.5)
	shadow.Position = UDim2.new(0.5, 0, 1, -4)
	shadow.Size = UDim2.new(0, 28, 0, 6)
	shadow.BackgroundColor3 = P.InkDark
	shadow.BackgroundTransparency = 0.42
	shadow.BorderSizePixel = 0
	shadow.Active = false
	shadow.ZIndex = 11
	shadow.Parent = container
	UIStyle.addCorner(shadow, 6)

	-- Animated floating root (48x48 virtual art canvas)
	local floatRoot = Instance.new("Frame")
	floatRoot.Name = "FloatRoot"
	floatRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	floatRoot.Position = UDim2.new(0.5, 0, 0.45, 0)
	floatRoot.Size = UDim2.new(0, 48, 0, 48)
	floatRoot.BackgroundTransparency = 1
	floatRoot.BorderSizePixel = 0
	floatRoot.Active = false
	floatRoot.ZIndex = 12
	floatRoot.Parent = container

	if item.Slot == "HairStyle" then
		drawHairstyle(floatRoot, item)
	elseif item.Slot == "HairColor" then
		drawHairColor(floatRoot, item)
	elseif item.Slot == "FacialHair" then
		drawFacialHair(floatRoot, item)
	elseif item.Slot == "SkinColor" then
		local sw = addBox(floatRoot, 24, 24, 30, 30, item.Color or SKIN_BASE, 15, 0, 15)
		addStroke(sw, WHITE, 1.8, 0.15)
	elseif item.Slot == "SleeveStyle" or item.Slot == "SockStyle" then
		drawKit(floatRoot, item)
	elseif item.Slot == "BootColor" or item.Slot == "BootPattern" then
		drawBoot(floatRoot, item)
	elseif item.Slot == "Celebration" then
		drawCelebration(floatRoot, item)
	else
		drawAccessory(floatRoot, item)
	end

	return {
		Container = container,
		FloatRoot = floatRoot,
		Shadow = shadow,
		Halo = halo,
		Phase = phase,
		IsLegendary = isLegendary,
	}
end

return CosmeticIconBuilder
