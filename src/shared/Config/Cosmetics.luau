--!strict
-- Cosmetics (UPDATE_0.2 §3.6, §5 Broom Shed, §6 level rewards) [DEFAULT].
-- Unlocks, never lost. Found as rare loot ("Cosmetic_<id>" items, turned
-- into unlocks when you get home), or given by levels / collections.
-- UnlockService owns what you've unlocked and what you wear.
--   slot : Hat | Dye (robe color) | Trail (broom trail) | BroomSkin | Aura | Title

export type Slot = "Hat" | "Dye" | "Trail" | "BroomSkin" | "Aura" | "Title"
export type CosmeticDef = {
	displayName: string,
	slot: Slot,
	color: Color3?, -- Dye / Trail / Aura / Hat tint
	droppable: boolean?, -- can be found as loot (else rewards only)
	paid: boolean?, -- 0.46 M12.9: a paid-only cosmetic (mock products), never power
	club: boolean?, -- 0.46 A23: wearable only while the Archmage Club is active
}

local Cosmetics: { [string]: CosmeticDef } = {
	-- Hats
	PointyHat = { displayName = "Pointy Hat", slot = "Hat", color = Color3.fromRGB(70, 50, 120), droppable = true },
	WitchHat = { displayName = "Crooked Witch Hat", slot = "Hat", color = Color3.fromRGB(30, 30, 35), droppable = true },
	FeatheredCap = {
		displayName = "Feathered Cap",
		slot = "Hat",
		color = Color3.fromRGB(150, 40, 40),
		droppable = true,
	},
	StarCrown = { displayName = "Star Crown", slot = "Hat", color = Color3.fromRGB(255, 210, 80) }, -- level 30
	-- Robe dyes
	CrimsonDye = { displayName = "Crimson Dye", slot = "Dye", color = Color3.fromRGB(170, 30, 40), droppable = true },
	MidnightDye = { displayName = "Midnight Dye", slot = "Dye", color = Color3.fromRGB(25, 25, 70), droppable = true },
	EmeraldDye = { displayName = "Emerald Dye", slot = "Dye", color = Color3.fromRGB(30, 140, 70), droppable = true },
	ApprenticeDye = { displayName = "Apprentice Blue", slot = "Dye", color = Color3.fromRGB(60, 110, 200) }, -- level 10
	GrandArchmageRobe = { displayName = "Grand Archmage Robe", slot = "Dye", color = Color3.fromRGB(240, 230, 255) }, -- level 100
	-- Broom trails
	SparkleTrail = {
		displayName = "Sparkle Trail",
		slot = "Trail",
		color = Color3.fromRGB(255, 240, 150),
		droppable = true,
	},
	EmberTrail = { displayName = "Ember Trail", slot = "Trail", color = Color3.fromRGB(255, 110, 30), droppable = true },
	FrostTrail = { displayName = "Frost Trail", slot = "Trail", color = Color3.fromRGB(150, 220, 255) }, -- level 15
	-- Broom skins / auras
	MagisterBroom = { displayName = "Magister's Broom", slot = "BroomSkin", color = Color3.fromRGB(120, 60, 160) }, -- level 50
	ArchmageAura = { displayName = "Archmage Aura", slot = "Aura", color = Color3.fromRGB(200, 160, 255) }, -- level 75
	-- Titles
	TitleApprentice = { displayName = "Apprentice", slot = "Title" },
	TitleAdept = { displayName = "Adept", slot = "Title" },
	TitleMagister = { displayName = "Magister", slot = "Title" },
	TitleArchmage = { displayName = "Archmage", slot = "Title" },
	TitleGrandArchmage = { displayName = "Grand Archmage", slot = "Title" },
	TitleLorekeeper = { displayName = "Lorekeeper of Hollowmere", slot = "Title" }, -- all 20 lore pages
	TitleCareerH = { displayName = "Hollowmere Explorer", slot = "Title" },
	TitleCareerS = { displayName = "Silverport Pathfinder", slot = "Title" },
	TitleCareerM = { displayName = "Moonspire Surveyor", slot = "Title" },
	TitleCareerA = { displayName = "Dominion Wayfinder", slot = "Title" },
	TitleAngler = { displayName = "Angler", slot = "Title" }, -- full fish index (WP5)
	-- 0.46 M12.9 paid cosmetics (mock), M12.10 founder bundle, A23 club aura
	StarfallAura = { displayName = "Starfall Aura", slot = "Aura", color = Color3.fromRGB(255, 240, 180), paid = true },
	CometTrail = { displayName = "Comet Trail", slot = "Trail", color = Color3.fromRGB(180, 220, 255), paid = true },
	MoonlitBroom = {
		displayName = "Moonlit Broom",
		slot = "BroomSkin",
		color = Color3.fromRGB(200, 210, 255),
		paid = true,
	},
	CrystalHat = { displayName = "Crystal Hat", slot = "Hat", color = Color3.fromRGB(170, 240, 255), paid = true },
	AuroraDye = { displayName = "Aurora Dye", slot = "Dye", color = Color3.fromRGB(120, 230, 190), paid = true },
	FounderHat = { displayName = "Founder's Hat", slot = "Hat", color = Color3.fromRGB(230, 190, 90), paid = true },
	FounderDye = { displayName = "Founder's Robe", slot = "Dye", color = Color3.fromRGB(120, 60, 30), paid = true },
	FounderTrail = {
		displayName = "Founder's Trail",
		slot = "Trail",
		color = Color3.fromRGB(255, 200, 120),
		paid = true,
	},
	TitleFounder = { displayName = "Founder", slot = "Title", paid = true },
	ClubAura = { displayName = "Archmage Club Aura", slot = "Aura", color = Color3.fromRGB(150, 120, 255), club = true },
	-- 0.46 A22 season rewards (Arcane Chronicle season 1)
	ChronicleHat = { displayName = "Chronicler's Hood", slot = "Hat", color = Color3.fromRGB(90, 70, 140) },
	ChronicleTrail = { displayName = "Ink Trail", slot = "Trail", color = Color3.fromRGB(40, 30, 70) },
	TitleChronicler = { displayName = "Chronicler", slot = "Title" },
}

for _, def in Cosmetics do
	table.freeze(def)
end

return table.freeze(Cosmetics)
