--!strict
-- Central catalog for all Locker Room & Shop cosmetics, rarity tiers,
-- match coin payouts, default loadout, and Legendary VFX metadata.

local CosmeticsConfig = {}

export type Rarity = "Free" | "Common" | "Rare" | "Epic" | "Legendary"

export type CosmeticItem = {
	Id: string,
	Name: string,
	Slot: string,
	Tab: string, -- "Appearance" | "Kit" | "Boots" | "Accessories" | "Celebrations"
	Rarity: Rarity,
	Price: number,
	Description: string,
	Color: Color3?,
	SecondaryColor: Color3?,
	VFX: string?,
}

export type PlayerLoadout = {
	SkinColor: string,
	HairStyle: string,
	HairColor: string,
	FacialHair: string,
	JerseyNumber: number,
	SleeveStyle: string,
	SockStyle: string,
	BootColor: string,
	BootPattern: string,
	AccessoryHead: string,
	AccessoryArms: string,
	AccessoryNeck: string,
	AccessoryLegs: string,
	Celebration: string,
}

CosmeticsConfig.CoinRewards = {
	Goal = 5,
	Assist = 5,
	Tackle = 1,
	MatchCompleted = 20,
	MVPBonus = 10,
}

CosmeticsConfig.RarityColors = {
	Free = Color3.fromRGB(132, 142, 158),
	Common = Color3.fromRGB(98, 178, 128),
	Rare = Color3.fromRGB(98, 158, 224),
	Epic = Color3.fromRGB(178, 118, 228),
	Legendary = Color3.fromRGB(232, 184, 58),
}

CosmeticsConfig.DefaultLoadout = {
	SkinColor = "skin_light_warm",
	HairStyle = "hair_fade",
	HairColor = "hcol_espresso",
	FacialHair = "facial_clean",
	JerseyNumber = 10,
	SleeveStyle = "sleeve_short",
	SockStyle = "sock_standard",
	BootColor = "bcol_white",
	BootPattern = "bpat_solid",
	AccessoryHead = "acchead_none",
	AccessoryArms = "accarm_none",
	AccessoryNeck = "accneck_none",
	AccessoryLegs = "accleg_none",
	Celebration = "cel_default_hop",
} :: PlayerLoadout

CosmeticsConfig.ValidSlots = {
	SkinColor = true,
	HairStyle = true,
	HairColor = true,
	FacialHair = true,
	SleeveStyle = true,
	SockStyle = true,
	BootColor = true,
	BootPattern = true,
	AccessoryHead = true,
	AccessoryArms = true,
	AccessoryNeck = true,
	AccessoryLegs = true,
	Celebration = true,
}

CosmeticsConfig.Items = {
	-- =========================================================================
	-- SKIN COLORS (Free)
	-- =========================================================================
	{ Id = "skin_fair", Name = "Fair", Slot = "SkinColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Fair matte skin tone", Color = Color3.fromRGB(238, 206, 182) },
	{ Id = "skin_light_warm", Name = "Light Warm", Slot = "SkinColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Light warm skin tone", Color = Color3.fromRGB(218, 174, 138) },
	{ Id = "skin_olive", Name = "Olive", Slot = "SkinColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Olive matte skin tone", Color = Color3.fromRGB(198, 158, 118) },
	{ Id = "skin_tan", Name = "Tan", Slot = "SkinColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Warm tan skin tone", Color = Color3.fromRGB(184, 136, 98) },
	{ Id = "skin_golden_brown", Name = "Golden Brown", Slot = "SkinColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Golden brown skin tone", Color = Color3.fromRGB(160, 112, 76) },
	{ Id = "skin_medium_brown", Name = "Medium Brown", Slot = "SkinColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Medium brown skin tone", Color = Color3.fromRGB(134, 88, 58) },
	{ Id = "skin_deep_brown", Name = "Deep Brown", Slot = "SkinColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Deep brown skin tone", Color = Color3.fromRGB(102, 64, 42) },
	{ Id = "skin_espresso", Name = "Rich Espresso", Slot = "SkinColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Rich espresso skin tone", Color = Color3.fromRGB(72, 46, 32) },

	-- =========================================================================
	-- HAIRSTYLES (4 Free + Common / Rare / Epic / Legendary)
	-- =========================================================================
	{ Id = "hair_buzzcut", Name = "Buzz Cut", Slot = "HairStyle", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Close-cropped buzz cut" },
	{ Id = "hair_fade", Name = "Fade", Slot = "HairStyle", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Tapered sides with clean top crop" },
	{ Id = "hair_bald", Name = "Bald", Slot = "HairStyle", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Clean shaved head" },
	{ Id = "hair_curlytop", Name = "Curly Top", Slot = "HairStyle", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Tapered fade with curly top cluster" },

	{ Id = "hair_spiky", Name = "Spiky", Slot = "HairStyle", Tab = "Appearance", Rarity = "Common", Price = 250, Description = "Dynamic swept-up footballer spikes" },
	{ Id = "hair_slickback", Name = "Slick Back", Slot = "HairStyle", Tab = "Appearance", Rarity = "Common", Price = 300, Description = "Swept-back matchday flow" },
	{ Id = "hair_mullet", Name = "Mullet / Burst Fade", Slot = "HairStyle", Tab = "Appearance", Rarity = "Common", Price = 350, Description = "Tapered temples with textured back" },

	{ Id = "hair_mohawk", Name = "Mohawk", Slot = "HairStyle", Tab = "Appearance", Rarity = "Rare", Price = 450, Description = "6-segment tapered central ridge" },
	{ Id = "hair_manbun", Name = "Man Bun / Top Knot", Slot = "HairStyle", Tab = "Appearance", Rarity = "Rare", Price = 550, Description = "Pulled-back sides with tied top bun" },
	{ Id = "hair_afro", Name = "Afro", Slot = "HairStyle", Tab = "Appearance", Rarity = "Rare", Price = 600, Description = "Layered matte mini-afro" },
	{ Id = "hair_braids", Name = "Braids", Slot = "HairStyle", Tab = "Appearance", Rarity = "Rare", Price = 650, Description = "5 cornrows with hanging back braids" },

	{ Id = "hair_dreadlocks", Name = "Dreadlocks", Slot = "HairStyle", Tab = "Appearance", Rarity = "Epic", Price = 850, Description = "Thick sculpted hanging locs" },
	{ Id = "hair_frosted_fade", Name = "Frosted-Tip Fade", Slot = "HairStyle", Tab = "Appearance", Rarity = "Epic", Price = 900, Description = "Two-tone fade with lighter frosted tips" },
	{ Id = "hair_gold_braids", Name = "Gold-Cuff Braids", Slot = "HairStyle", Tab = "Appearance", Rarity = "Epic", Price = 950, Description = "Cornrow braids accented with gold cuffs" },

	{ Id = "hair_ember_mohawk", Name = "Ember Crest Mohawk", Slot = "HairStyle", Tab = "Appearance", Rarity = "Legendary", Price = 1400, Description = "Mohawk with rising ember spark particles", VFX = "HairEmber" },
	{ Id = "hair_frost_locs", Name = "Frost Crown Locs", Slot = "HairStyle", Tab = "Appearance", Rarity = "Legendary", Price = 1500, Description = "Frosted locs with soft icy mist particles", VFX = "HairFrost" },
	{ Id = "hair_solar_flow", Name = "Solar Halo Flow", Slot = "HairStyle", Tab = "Appearance", Rarity = "Legendary", Price = 1800, Description = "Swept flow with golden shimmer particles", VFX = "HairSolar" },

	-- =========================================================================
	-- HAIR COLORS (6 Free + 4 Shop)
	-- =========================================================================
	{ Id = "hcol_black", Name = "Jet Black", Slot = "HairColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Jet black hair", Color = Color3.fromRGB(24, 22, 22) },
	{ Id = "hcol_espresso", Name = "Dark Espresso", Slot = "HairColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Dark espresso brown", Color = Color3.fromRGB(46, 34, 26) },
	{ Id = "hcol_chestnut", Name = "Chestnut Brown", Slot = "HairColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Chestnut brown", Color = Color3.fromRGB(78, 52, 34) },
	{ Id = "hcol_warm_brown", Name = "Warm Brown", Slot = "HairColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Warm medium brown", Color = Color3.fromRGB(112, 78, 48) },
	{ Id = "hcol_dirty_blonde", Name = "Dirty Blonde", Slot = "HairColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Natural dirty blonde", Color = Color3.fromRGB(172, 136, 78) },
	{ Id = "hcol_auburn", Name = "Auburn", Slot = "HairColor", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Rich auburn red-brown", Color = Color3.fromRGB(122, 54, 34) },

	{ Id = "hcol_ash_silver", Name = "Ash Silver Dye", Slot = "HairColor", Tab = "Appearance", Rarity = "Common", Price = 250, Description = "Cool ash silver dye", Color = Color3.fromRGB(184, 190, 198) },
	{ Id = "hcol_bleached", Name = "Bleached Blonde Dye", Slot = "HairColor", Tab = "Appearance", Rarity = "Common", Price = 300, Description = "Bleached footballer blonde", Color = Color3.fromRGB(224, 202, 136) },
	{ Id = "hcol_soft_red", Name = "Soft Red Dye", Slot = "HairColor", Tab = "Appearance", Rarity = "Rare", Price = 500, Description = "Soft coral-red dye", Color = Color3.fromRGB(214, 104, 110) },
	{ Id = "hcol_soft_blue", Name = "Soft Blue Dye", Slot = "HairColor", Tab = "Appearance", Rarity = "Rare", Price = 500, Description = "Soft sky-blue dye", Color = Color3.fromRGB(98, 158, 224) },

	-- =========================================================================
	-- FACIAL HAIR (2 Free + 4 Common)
	-- =========================================================================
	{ Id = "facial_clean", Name = "Clean Shaven", Slot = "FacialHair", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Clean shaven" },
	{ Id = "facial_stubble", Name = "Light Stubble", Slot = "FacialHair", Tab = "Appearance", Rarity = "Free", Price = 0, Description = "Subtle jawline stubble" },
	{ Id = "facial_mustache", Name = "Mustache", Slot = "FacialHair", Tab = "Appearance", Rarity = "Common", Price = 200, Description = "Classic trimmed mustache" },
	{ Id = "facial_goatee", Name = "Goatee", Slot = "FacialHair", Tab = "Appearance", Rarity = "Common", Price = 250, Description = "Chin & upper-lip goatee" },
	{ Id = "facial_short_beard", Name = "Short Beard", Slot = "FacialHair", Tab = "Appearance", Rarity = "Common", Price = 300, Description = "Tight boxed jawline beard" },
	{ Id = "facial_full_beard", Name = "Full Beard", Slot = "FacialHair", Tab = "Appearance", Rarity = "Common", Price = 350, Description = "Fuller sculpted beard" },

	-- =========================================================================
	-- KIT FIT: SLEEVES & SOCKS
	-- =========================================================================
	{ Id = "sleeve_short", Name = "Short Sleeve", Slot = "SleeveStyle", Tab = "Kit", Rarity = "Free", Price = 0, Description = "Standard short matchday sleeves" },
	{ Id = "sleeve_long", Name = "Long Sleeve Jersey", Slot = "SleeveStyle", Tab = "Kit", Rarity = "Common", Price = 250, Description = "Full-length jersey sleeves" },
	{ Id = "sleeve_comp_black", Name = "Black Undersleeve", Slot = "SleeveStyle", Tab = "Kit", Rarity = "Common", Price = 350, Description = "Matte black compression sleeve under short kit", Color = Color3.fromRGB(30, 34, 42) },
	{ Id = "sleeve_comp_white", Name = "White Undersleeve", Slot = "SleeveStyle", Tab = "Kit", Rarity = "Common", Price = 350, Description = "Clean white compression sleeve under short kit", Color = Color3.fromRGB(232, 236, 242) },
	{ Id = "sleeve_retro_collar", Name = "Retro Collar Kit", Slot = "SleeveStyle", Tab = "Kit", Rarity = "Rare", Price = 600, Description = "Classic folded polo-style match collar" },

	{ Id = "sock_standard", Name = "Standard Knee-High", Slot = "SockStyle", Tab = "Kit", Rarity = "Free", Price = 0, Description = "Classic knee-high match socks" },
	{ Id = "sock_lowcut", Name = "Low-Cut Ankle Socks", Slot = "SockStyle", Tab = "Kit", Rarity = "Common", Price = 300, Description = "Low-cut socks exposing lower calf" },
	{ Id = "sock_grip", Name = "Grip Socks + Tape", Slot = "SockStyle", Tab = "Kit", Rarity = "Rare", Price = 500, Description = "White grip sock wrap with team upper sleeve" },

	-- =========================================================================
	-- BOOT COLORS (4 Free + 8 Common)
	-- =========================================================================
	{ Id = "bcol_white", Name = "Chalk White", Slot = "BootColor", Tab = "Boots", Rarity = "Free", Price = 0, Description = "Clean chalk white cleats", Color = Color3.fromRGB(232, 236, 242), SecondaryColor = Color3.fromRGB(48, 54, 66) },
	{ Id = "bcol_black", Name = "Pitch Black", Slot = "BootColor", Tab = "Boots", Rarity = "Free", Price = 0, Description = "Matte blackout cleats", Color = Color3.fromRGB(34, 38, 46), SecondaryColor = Color3.fromRGB(218, 224, 232) },
	{ Id = "bcol_soft_red", Name = "Soft Coral Red", Slot = "BootColor", Tab = "Boots", Rarity = "Free", Price = 0, Description = "Soft coral-red cleats", Color = Color3.fromRGB(214, 104, 110), SecondaryColor = Color3.fromRGB(242, 244, 248) },
	{ Id = "bcol_soft_blue", Name = "Soft Sky Blue", Slot = "BootColor", Tab = "Boots", Rarity = "Free", Price = 0, Description = "Soft sky-blue cleats", Color = Color3.fromRGB(98, 158, 224), SecondaryColor = Color3.fromRGB(242, 244, 248) },

	{ Id = "bcol_orange", Name = "Solar Orange", Slot = "BootColor", Tab = "Boots", Rarity = "Common", Price = 200, Description = "Bright solar orange cleats", Color = Color3.fromRGB(232, 126, 46), SecondaryColor = Color3.fromRGB(32, 36, 44) },
	{ Id = "bcol_lime", Name = "Volt Lime", Slot = "BootColor", Tab = "Boots", Rarity = "Common", Price = 220, Description = "Electric volt lime cleats", Color = Color3.fromRGB(178, 214, 62), SecondaryColor = Color3.fromRGB(30, 34, 42) },
	{ Id = "bcol_mint", Name = "Mint Green", Slot = "BootColor", Tab = "Boots", Rarity = "Common", Price = 240, Description = "Fresh mint green cleats", Color = Color3.fromRGB(96, 202, 162), SecondaryColor = Color3.fromRGB(240, 244, 248) },
	{ Id = "bcol_steel", Name = "Steel Grey", Slot = "BootColor", Tab = "Boots", Rarity = "Common", Price = 250, Description = "Industrial steel grey cleats", Color = Color3.fromRGB(118, 126, 138), SecondaryColor = Color3.fromRGB(230, 234, 240) },
	{ Id = "bcol_lavender", Name = "Lavender", Slot = "BootColor", Tab = "Boots", Rarity = "Common", Price = 280, Description = "Soft lavender cleats", Color = Color3.fromRGB(164, 132, 218), SecondaryColor = Color3.fromRGB(240, 244, 248) },
	{ Id = "bcol_ice", Name = "Ice Cyan", Slot = "BootColor", Tab = "Boots", Rarity = "Common", Price = 300, Description = "Crisp ice cyan cleats", Color = Color3.fromRGB(96, 204, 226), SecondaryColor = Color3.fromRGB(28, 34, 46) },
	{ Id = "bcol_crimson", Name = "Deep Crimson", Slot = "BootColor", Tab = "Boots", Rarity = "Common", Price = 320, Description = "Rich deep crimson cleats", Color = Color3.fromRGB(168, 44, 58), SecondaryColor = Color3.fromRGB(224, 188, 72) },
	{ Id = "bcol_gold", Name = "Royal Gold", Slot = "BootColor", Tab = "Boots", Rarity = "Common", Price = 350, Description = "Royal gold cleats", Color = Color3.fromRGB(218, 178, 62), SecondaryColor = Color3.fromRGB(30, 34, 42) },

	-- =========================================================================
	-- BOOT PATTERNS & LEGENDARY TRAILS
	-- =========================================================================
	{ Id = "bpat_solid", Name = "Classic Solid", Slot = "BootPattern", Tab = "Boots", Rarity = "Free", Price = 0, Description = "Clean solid upper with dark soleplate" },
	{ Id = "bpat_stripes", Name = "Speed Stripes", Slot = "BootPattern", Tab = "Boots", Rarity = "Common", Price = 250, Description = "3 angled side racing stripes" },
	{ Id = "bpat_half", Name = "Half-and-Half", Slot = "BootPattern", Tab = "Boots", Rarity = "Common", Price = 350, Description = "Split toe-box and heel colorway" },

	{ Id = "bpat_heel_counter", Name = "Heel Counter", Slot = "BootPattern", Tab = "Boots", Rarity = "Rare", Price = 450, Description = "Contrast heel cup + matching ankle collar" },
	{ Id = "bpat_camo", Name = "Camo Print", Slot = "BootPattern", Tab = "Boots", Rarity = "Rare", Price = 550, Description = "Matte segmented camo panels" },
	{ Id = "bpat_lightning", Name = "Lightning Bolt", Slot = "BootPattern", Tab = "Boots", Rarity = "Rare", Price = 700, Description = "Sharp zig-zag accent along outer boot" },

	{ Id = "bpat_gold_sole", Name = "Gold Soleplate", Slot = "BootPattern", Tab = "Boots", Rarity = "Epic", Price = 850, Description = "Matte upper paired with metallic gold heel & sole" },
	{ Id = "bpat_mismatched", Name = "Mismatched Pair", Slot = "BootPattern", Tab = "Boots", Rarity = "Epic", Price = 950, Description = "Contrasting Soft Red left & Soft Blue right cleats" },
	{ Id = "bpat_carbon", Name = "Carbon Weave", Slot = "BootPattern", Tab = "Boots", Rarity = "Epic", Price = 1000, Description = "Dark slate carbon trim with accent studs" },

	{ Id = "bpat_blaze_runners", Name = "Blaze Runners", Slot = "BootPattern", Tab = "Boots", Rarity = "Legendary", Price = 1250, Description = "Leaves a warm ember trail while sprinting", VFX = "BootBlaze" },
	{ Id = "bpat_volt_phantoms", Name = "Volt Phantoms", Slot = "BootPattern", Tab = "Boots", Rarity = "Legendary", Price = 1400, Description = "Electric spark trail while sprinting & shooting", VFX = "BootVolt" },
	{ Id = "bpat_frost_striders", Name = "Frost Striders", Slot = "BootPattern", Tab = "Boots", Rarity = "Legendary", Price = 1500, Description = "Subtle icy mist kicking off the turf", VFX = "BootFrost" },
	{ Id = "bpat_golden_boots", Name = "Golden Boots (Ballon d'Or)", Slot = "BootPattern", Tab = "Boots", Rarity = "Legendary", Price = 2000, Description = "Metallic gold cleats with faint golden dust trail", VFX = "BootGold" },

	-- =========================================================================
	-- ACCESSORIES: HEAD, ARMS, NECK, LEGS
	-- =========================================================================
	{ Id = "acchead_none", Name = "No Headwear", Slot = "AccessoryHead", Tab = "Accessories", Rarity = "Free", Price = 0, Description = "No headwear equipped" },
	{ Id = "acchead_thin_band", Name = "Thin Sports Headband", Slot = "AccessoryHead", Tab = "Accessories", Rarity = "Common", Price = 250, Description = "Slim matte athletic wrap band" },
	{ Id = "acchead_sweatband", Name = "Wide Sweatband", Slot = "AccessoryHead", Tab = "Accessories", Rarity = "Common", Price = 300, Description = "Classic wider cloth sweatband" },
	{ Id = "acchead_face_mask", Name = "Protective Face Mask", Slot = "AccessoryHead", Tab = "Accessories", Rarity = "Epic", Price = 850, Description = "Carbon-grey footballer nose & cheek mask" },
	{ Id = "acchead_visor", Name = "Tinted Sports Visor", Slot = "AccessoryHead", Tab = "Accessories", Rarity = "Epic", Price = 900, Description = "Matte wraparound sports goggles" },
	{ Id = "acchead_phantom_mask", Name = "Phantom Mask", Slot = "AccessoryHead", Tab = "Accessories", Rarity = "Legendary", Price = 1300, Description = "Carbon mask with subtle eye-slit glint", VFX = "AccPhantom" },
	{ Id = "acchead_crown_band", Name = "Champion's Crown Band", Slot = "AccessoryHead", Tab = "Accessories", Rarity = "Legendary", Price = 1800, Description = "Gold headband with floating sparkle particles", VFX = "AccCrown" },

	{ Id = "accarm_none", Name = "No Armwear", Slot = "AccessoryArms", Tab = "Accessories", Rarity = "Free", Price = 0, Description = "No armwear equipped" },
	{ Id = "accarm_wrist_tape", Name = "Wrist Tape (Both)", Slot = "AccessoryArms", Tab = "Accessories", Rarity = "Common", Price = 200, Description = "Matte white athletic wrist tape" },
	{ Id = "accarm_forearm_sleeve", Name = "Forearm Sleeve", Slot = "AccessoryArms", Tab = "Accessories", Rarity = "Rare", Price = 450, Description = "Single-arm athletic shooter sleeve" },
	{ Id = "accarm_gloves", Name = "Field Player Gloves", Slot = "AccessoryArms", Tab = "Accessories", Rarity = "Rare", Price = 600, Description = "Matte black/grey winter match gloves" },
	{ Id = "accarm_captain", Name = "Captain's Armband", Slot = "AccessoryArms", Tab = "Accessories", Rarity = "Rare", Price = 700, Description = "Left-bicep captain's armband" },
	{ Id = "accarm_gold_bands", Name = "Dual Gold Wristbands", Slot = "AccessoryArms", Tab = "Accessories", Rarity = "Epic", Price = 950, Description = "Metallic gold wrist cuffs on both arms" },
	{ Id = "accarm_gold_captain", Name = "Golden Captain's Armband", Slot = "AccessoryArms", Tab = "Accessories", Rarity = "Legendary", Price = 1500, Description = "Gold armband with subtle rising shimmer", VFX = "AccGoldArmband" },

	{ Id = "accneck_none", Name = "No Neckwear", Slot = "AccessoryNeck", Tab = "Accessories", Rarity = "Free", Price = 0, Description = "No neckwear equipped" },
	{ Id = "accneck_snood", Name = "Fleece Neck Snood", Slot = "AccessoryNeck", Tab = "Accessories", Rarity = "Rare", Price = 550, Description = "Matte winter fleece neck warmer" },

	{ Id = "accleg_none", Name = "No Leg Tape", Slot = "AccessoryLegs", Tab = "Accessories", Rarity = "Free", Price = 0, Description = "No ankle tape equipped" },
	{ Id = "accleg_ankle_tape", Name = "Ankle Tape", Slot = "AccessoryLegs", Tab = "Accessories", Rarity = "Common", Price = 250, Description = "Matte white athletic ankle wraps" },

	-- =========================================================================
	-- GOAL CELEBRATIONS
	-- =========================================================================
	{ Id = "cel_default_hop", Name = "Default Hop", Slot = "Celebration", Tab = "Celebrations", Rarity = "Free", Price = 0, Description = "Standard double fist-pump hop" },
	{ Id = "cel_arms_wide", Name = "Arms Wide (Airplane)", Slot = "Celebration", Tab = "Celebrations", Rarity = "Common", Price = 250, Description = "Lean forward with arms outstretched" },
	{ Id = "cel_point_sky", Name = "Point to Sky", Slot = "Celebration", Tab = "Celebrations", Rarity = "Common", Price = 300, Description = "Slow stride with both arms raised to the sky" },
	{ Id = "cel_knee_slide", Name = "Knee Slide", Slot = "Celebration", Tab = "Celebrations", Rarity = "Common", Price = 350, Description = "Drop to knees sliding across the turf" },

	{ Id = "cel_shush", Name = "Shush", Slot = "Celebration", Tab = "Celebrations", Rarity = "Rare", Price = 500, Description = "Finger raised to lips while striding" },
	{ Id = "cel_calma", Name = "Calma", Slot = "Celebration", Tab = "Celebrations", Rarity = "Rare", Price = 550, Description = "Palms pressing down calmly" },
	{ Id = "cel_cold", Name = "Cold (Ice in Veins)", Slot = "Celebration", Tab = "Celebrations", Rarity = "Rare", Price = 650, Description = "Crossed arms rubbing shoulders" },
	{ Id = "cel_shuffle", Name = "Shuffle Dance", Slot = "Celebration", Tab = "Celebrations", Rarity = "Rare", Price = 750, Description = "Quick rhythmic arcade footwork" },

	{ Id = "cel_siuu", Name = "Siuu Jump-Spin", Slot = "Celebration", Tab = "Celebrations", Rarity = "Epic", Price = 900, Description = "High 180-degree jump-spin landing in wide stance" },
	{ Id = "cel_backflip", Name = "Backflip", Slot = "Celebration", Tab = "Celebrations", Rarity = "Epic", Price = 950, Description = "Full acrobatic backflip and landing" },
	{ Id = "cel_meditation", Name = "Meditation Sit", Slot = "Celebration", Tab = "Celebrations", Rarity = "Epic", Price = 1000, Description = "Cross-legged calm sit on the pitch" },

	{ Id = "cel_shockwave_siuu", Name = "Shockwave Siuu", Slot = "Celebration", Tab = "Celebrations", Rarity = "Legendary", Price = 1400, Description = "Jump-spin landing triggers a turf dust ring pulse", VFX = "CelShockwave" },
	{ Id = "cel_firework_backflip", Name = "Firework Backflip", Slot = "Celebration", Tab = "Celebrations", Rarity = "Legendary", Price = 1600, Description = "Backflip with golden spark burst at the apex", VFX = "CelFirework" },
	{ Id = "cel_crown_throne", Name = "Crown & Throne", Slot = "Celebration", Tab = "Celebrations", Rarity = "Legendary", Price = 2000, Description = "Kneel & crown gesture with gold confetti aura", VFX = "CelCrown" },
} :: { CosmeticItem }

local itemsById: { [string]: CosmeticItem } = {}
for _, item in CosmeticsConfig.Items do
	itemsById[item.Id] = item
end

function CosmeticsConfig.getItem(itemId: string): CosmeticItem?
	return itemsById[itemId]
end

function CosmeticsConfig.isFreeItem(itemId: string): boolean
	local item = itemsById[itemId]
	return item ~= nil and (item.Price <= 0 or item.Rarity == "Free")
end

function CosmeticsConfig.cloneDefaultLoadout(): PlayerLoadout
	local d = CosmeticsConfig.DefaultLoadout
	return {
		SkinColor = d.SkinColor,
		HairStyle = d.HairStyle,
		HairColor = d.HairColor,
		FacialHair = d.FacialHair,
		JerseyNumber = d.JerseyNumber,
		SleeveStyle = d.SleeveStyle,
		SockStyle = d.SockStyle,
		BootColor = d.BootColor,
		BootPattern = d.BootPattern,
		AccessoryHead = d.AccessoryHead,
		AccessoryArms = d.AccessoryArms,
		AccessoryNeck = d.AccessoryNeck,
		AccessoryLegs = d.AccessoryLegs,
		Celebration = d.Celebration,
	}
end

return CosmeticsConfig
