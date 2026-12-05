--!strict
-- MOCK product catalogue (Update 0.3 WP9). No Roblox product ids, no prices
-- in Robux: real purchases stay disabled until the founder, beta policy,
-- security and paid-power gates pass (A24). SKUs are stable ids; display
-- prices are candidate placeholders for UI tests only.
--
-- kind:
--   "Entitlement" permanent right (counted toward a cap, survives Ascension)
--   "Consumable"  adds to a balance (sigils, Aether Shards)
--   "Random"      paid random item: exact odds disclosed BEFORE purchase,
--                 PolicyService eligibility required (DESIGN §16)
--   "Subscription" time-limited (Archmage Club, 30 days)
--   "Pass"        season pass (Arcane Chronicle, 30 days, 30 levels)
--   0.46 WP16 (all still MOCK):
--   "Gold"        paid gold (M6.3): at most 10,000 per rolling 7 days, all packs
--   "Kit"         fixed basic equipment (M12.4): normal items, lost on death,
--                 no insurance, marked paid (can't be gifted)
--   "Boost"       60 active minutes (M12.5): XP +25 % or mastery +15 %, one
--                 active each, no stacking, paused offline, inside the caps
--   "Service"     ResearchInstant (M12.6, only a started research) and
--                 ForgeRank (M12.7, guaranteed +1 per purchase, normal costs)
--   "Cosmetic"    a paid-only cosmetic unlock (M12.9, no stats)
--   "Bundle"      founder bundle (M12.10): listed contents, not sold before beta
--   "Decor"       0.46 WP11: a paid house theme / furniture unlock (Theme_<id> /
--                 Furniture_<id>, no stats), owned once
-- Power-relevant entitlements are capped (6 spell slots total, +20% HP/MP)
-- and all count toward effective power.

export type Product = {
	sku: string,
	kind: "Entitlement"
		| "Consumable"
		| "Random"
		| "Subscription"
		| "Pass"
		| "Gold"
		| "Kit"
		| "Boost"
		| "Service"
		| "Cosmetic"
		| "Decor"
		| "Bundle",
	grants: string, -- entitlement / balance id
	amount: number?,
	cap: number?, -- max owned of this entitlement
	days: number?,
	displayPrice: number, -- candidate, mock UI only
	random: boolean?, -- 0.46 MON.4: a paid random unlock (PolicyService paidRandomItemsAllowed only)
	power: boolean?, -- affects combat power (shown in caps / power preview)
	cover: number?, -- 0.46 M6.S1: Sigil band credit coverage (gold appraisal)
	items: { string }?, -- Kit contents (template ids)
	seconds: number?, -- Boost active time
	contents: { string }?, -- Bundle contents (cosmetic ids), shown before purchase
	available: boolean?, -- false = listed but not sold yet (founder bundle: after beta)
	rarity: string?, -- LineageGuaranteed: the rarity of lineage this product buys
	retired: boolean?, -- no longer sold (MON.1: a new meaning needs a new SKU); grants already owned still count
}

local list: { Product } = {
	{ sku = "SpellSlot5", kind = "Entitlement", grants = "ExtraSpellSlot", cap = 2, displayPrice = 399, power = true },
	{ sku = "SpellSlot6", kind = "Entitlement", grants = "ExtraSpellSlot", cap = 2, displayPrice = 599, power = true },
	-- 0.46 M7.13: +10 slots each (the entitlement id keeps its 0.3 name), up to
	-- the 300-slot vault maximum (VaultRules caps the total)
	{ sku = "VaultExpansion", kind = "Entitlement", grants = "VaultSlots25", cap = 25, displayPrice = 149 },
	{ sku = "PouchSlot", kind = "Entitlement", grants = "PouchSlot", cap = 3, displayPrice = 199 },
	{ sku = "ArchiveSlot", kind = "Entitlement", grants = "ArchiveSlot", cap = 46, displayPrice = 99 }, -- FA-0.48-04: 99 per permanent slot; 3 starting + 46 = 49 lineage slots (mock only)
	-- 0.46 A06: retired (it sold +5 % HP four times); replaced by the approved
	-- +5 HP / +5 MP upgrades, two per stat, inside the shared +20 % cap.
	{
		sku = "VitalityI",
		kind = "Entitlement",
		grants = "MaxHealthPct5",
		cap = 4,
		displayPrice = 299,
		power = true,
		retired = true,
	},
	{ sku = "VitalityHP", kind = "Entitlement", grants = "MaxHealth5", cap = 2, displayPrice = 299, power = true },
	{ sku = "VitalityMP", kind = "Entitlement", grants = "MaxMana5", cap = 2, displayPrice = 299, power = true },
	{ sku = "SigilPack3", kind = "Consumable", grants = "Sigils", amount = 3, displayPrice = 249 },
	-- 0.46 M6.S1: Robux Sigil bands by tier (worth 60 / 195 / 600 / 1800 gold at 30 %)
	{ sku = "SigilBand1", kind = "Consumable", grants = "SigilBand", amount = 1, cover = 200, displayPrice = 25 },
	{ sku = "SigilBand2", kind = "Consumable", grants = "SigilBand", amount = 1, cover = 650, displayPrice = 75 },
	{ sku = "SigilBand3", kind = "Consumable", grants = "SigilBand", amount = 1, cover = 2000, displayPrice = 199 },
	{ sku = "SigilBand4", kind = "Consumable", grants = "SigilBand", amount = 1, cover = 6000, displayPrice = 549 },
	{ sku = "Shards100", kind = "Consumable", grants = "AetherShards", amount = 100, displayPrice = 99 },
	-- A08 premium roll: 49 R$ (0.3 v1.1 MONETIZATION_AND_LAUNCH; was a 149 placeholder)
	{ sku = "LineageRoll", kind = "Random", grants = "LineageRoll", displayPrice = 49 },
	-- A08 guaranteed purchase of ONE chosen lineage of the product's rarity
	-- (0.3 v1.1 prices 49/79/129/249/449/799/1499; MOCK only until A24).
	-- A full archive holds it as a pending claim, as every other source does.
	{ sku = "LineageCommon", kind = "Service", grants = "LineageGuaranteed", rarity = "Common", displayPrice = 49 },
	{ sku = "LineageUncommon", kind = "Service", grants = "LineageGuaranteed", rarity = "Uncommon", displayPrice = 79 },
	{ sku = "LineageRare", kind = "Service", grants = "LineageGuaranteed", rarity = "Rare", displayPrice = 129 },
	{ sku = "LineageEpic", kind = "Service", grants = "LineageGuaranteed", rarity = "Epic", displayPrice = 249 },
	{
		sku = "LineageLegendary",
		kind = "Service",
		grants = "LineageGuaranteed",
		rarity = "Legendary",
		displayPrice = 449,
	},
	{
		sku = "LineageMythical",
		kind = "Service",
		grants = "LineageGuaranteed",
		rarity = "Mythical",
		displayPrice = 799,
	},
	{ sku = "LineageDivine", kind = "Service", grants = "LineageGuaranteed", rarity = "Divine", displayPrice = 1499 },
	{ sku = "ArchmageClub", kind = "Subscription", grants = "ArchmageClub", days = 30, displayPrice = 499 },
	-- 0.46 M6.G2: extra market listings (3 free + levels + these, never above 10)
	{ sku = "MarketSlot", kind = "Entitlement", grants = "MarketSlot", cap = 3, displayPrice = 99 },
	-- 0.46 M6.3: gold packs (10,000 paid gold per rolling 7 days across all packs)
	{ sku = "GoldPack1000", kind = "Gold", grants = "Gold", amount = 1000, displayPrice = 99 },
	{ sku = "GoldPack5000", kind = "Gold", grants = "Gold", amount = 5000, displayPrice = 449 },
	-- 0.46 M12.4: known basic kits per tier (normal gear, lost on death, no insurance)
	{
		sku = "KitT1",
		kind = "Kit",
		grants = "Kit",
		items = { "Armor_ApprenticeRobe", "Wand_Oak", "Bag_Satchel", "Trinket_FeatherCharm" },
		displayPrice = 79,
		power = true,
	},
	{
		sku = "KitT2",
		kind = "Kit",
		grants = "Kit",
		items = { "Armor_BattlemageCoat", "Wand_Frostbite", "Bag_Rucksack", "Trinket_WardStone" },
		displayPrice = 199,
		power = true,
	},
	{
		sku = "KitT3",
		kind = "Kit",
		grants = "Kit",
		items = { "Armor_ArchmageMantle", "Wand_Stormcaller", "Bag_Bottomless", "Trinket_GhostLantern" },
		displayPrice = 499,
		power = true,
	},
	{
		sku = "KitT4",
		kind = "Kit",
		grants = "Kit",
		items = { "Armor_VoidAegis", "Wand_ArchmagesStaff", "Bag_DimensionalSatchel", "Trinket_PhoenixCharm" },
		displayPrice = 1299,
		power = true,
	},
	-- 0.46 M12.5: temporary boosts
	{ sku = "BoostXP", kind = "Boost", grants = "BoostXP", seconds = 3600, displayPrice = 49 },
	{ sku = "BoostMastery", kind = "Boost", grants = "BoostMastery", seconds = 3600, displayPrice = 49 },
	-- 0.46 M12.6 / M12.7: services on something you already started / own
	{ sku = "ResearchInstant", kind = "Service", grants = "ResearchInstant", displayPrice = 39 },
	{ sku = "ForgeRank", kind = "Service", grants = "ForgeRank", displayPrice = 59 },
	-- 0.46 M5.B2: switch the active saved lineage / Path (hub, stat preview first;
	-- also possible for gold: RequestIdentitySwitch)
	{ sku = "IdentitySwitch", kind = "Service", grants = "IdentitySwitch", displayPrice = 19 },
	-- 0.46 M5.B1: a chosen Path (guaranteed); MON.4: a uniform random Path you
	-- don't own (odds 1/#unowned shown before buying; PolicyService eligible only)
	{ sku = "PathUnlock", kind = "Service", grants = "PathUnlock", displayPrice = 199 },
	{ sku = "PathRandom", kind = "Service", grants = "PathRandom", displayPrice = 49, random = true },
	-- 0.46 M12.9: paid-only cosmetics (no stats)
	{ sku = "CosmeticStarfallAura", kind = "Cosmetic", grants = "Cosmetic_StarfallAura", displayPrice = 149 },
	{ sku = "CosmeticCometTrail", kind = "Cosmetic", grants = "Cosmetic_CometTrail", displayPrice = 99 },
	{ sku = "CosmeticMoonlitBroom", kind = "Cosmetic", grants = "Cosmetic_MoonlitBroom", displayPrice = 199 },
	{ sku = "CosmeticCrystalHat", kind = "Cosmetic", grants = "Cosmetic_CrystalHat", displayPrice = 99 },
	{ sku = "CosmeticAuroraDye", kind = "Cosmetic", grants = "Cosmetic_AuroraDye", displayPrice = 79 },
	{ sku = "CosmeticStarlightWand", kind = "Cosmetic", grants = "Cosmetic_StarlightWand", displayPrice = 129 },
	{ sku = "CosmeticStarlightCast", kind = "Cosmetic", grants = "Cosmetic_StarlightCast", displayPrice = 79 },
	{ sku = "CosmeticStarlightImpact", kind = "Cosmetic", grants = "Cosmetic_StarlightImpact", displayPrice = 79 },
	{ sku = "CosmeticStarlightExit", kind = "Cosmetic", grants = "Cosmetic_StarlightExit", displayPrice = 99 },
	-- 0.46 M12.10: founder bundle; contents shown, no power, not sold before beta
	{
		sku = "FounderBundle",
		kind = "Bundle",
		grants = "FounderBundle",
		contents = { "FounderHat", "FounderDye", "FounderTrail", "TitleFounder" },
		displayPrice = 999,
		available = false,
	},
	{ sku = "ArcaneChronicle", kind = "Pass", grants = "ArcaneChronicle", days = 30, displayPrice = 399 },
	-- 0.46 WP11 (MOCK only): a third research queue (M8.27) and paid house decor
	-- (themes M8.6, furniture FDL.R7.41; no stats, never in gear score).
	{ sku = "ResearchQueue", kind = "Entitlement", grants = "ResearchQueue", cap = 1, displayPrice = 149 },
	{ sku = "DecorMoonmarble", kind = "Decor", grants = "Theme_Moonmarble", displayPrice = 99 },
	{ sku = "DecorCrystalspire", kind = "Decor", grants = "Theme_Crystalspire", displayPrice = 149 },
	{ sku = "DecorCrystalLamp", kind = "Decor", grants = "Furniture_CrystalLamp", displayPrice = 49 },
	{ sku = "DecorStoneFountain", kind = "Decor", grants = "Furniture_StoneFountain", displayPrice = 99 },
	-- 0.47 G-dual (founder A3, OB-G-66, MOCK only): early access to the dual
	-- secondary before Ascension V. It removes the rank gate and nothing else:
	-- no stats, no score of its own (the secondary itself is scored either way).
	-- Going live is gated by A24. displayPrice [DEFAULT] (0.47 autonomous design)
	{ sku = "DualEarlyAccess", kind = "Entitlement", grants = "DualEarlyAccess", cap = 1, displayPrice = 299 },
}

local bySku: { [string]: Product } = {}
for _, product in list do
	assert(not bySku[product.sku], `Duplicate SKU {product.sku}`)
	bySku[product.sku] = table.freeze(product)
end

return table.freeze({
	Version = 1,
	List = table.freeze(list),
	BySku = table.freeze(bySku),
	ChronicleLevels = 30, -- A22
	PaidGoldPerWeek = 10000, -- M6.3 rolling 7 days
	BoostXp = 0.25, -- M12.5
	BoostMastery = 0.15,
	ClubXp = 0.10, -- A23 Archmage Club
	ClubMastery = 0.05,
	ClubResearch = 0.10,
	ClubPresets = 3,
	MaxSpellSlots = 6, -- 4 ordinary + 2 paid
})
