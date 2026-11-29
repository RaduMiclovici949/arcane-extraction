--!strict
-- Valuables (loot), CONTENT_T1 §2. goldValue = merchant price.
-- Field meanings: Config/Items (init).

local Types = require(script.Parent.Types)

local items: { Types.ItemTemplate } = {
	-- Valuables (loot), CONTENT_T1 §2. goldValue = merchant price.
	-- T1 household
	{ id = "Val_PewterMug", kind = "Valuable", displayName = "Pewter Mug", tier = 1, goldValue = 8 },
	{ id = "Val_GlassVial", kind = "Valuable", displayName = "Glass Vial", tier = 1, goldValue = 9 },
	{
		id = "Val_HerbBundle",
		kind = "Valuable",
		displayName = "Herb Bundle",
		tier = 1,
		goldValue = 10,
		research = true,
	},
	{ id = "Val_CopperKettle", kind = "Valuable", displayName = "Copper Kettle", tier = 1, goldValue = 12 },
	{ id = "Val_Candlestick", kind = "Valuable", displayName = "Brass Candlestick", tier = 1, goldValue = 15 },
	{ id = "Val_EmbroideredShawl", kind = "Valuable", displayName = "Embroidered Shawl", tier = 1, goldValue = 18 },
	{ id = "Val_SilverSpoons", kind = "Valuable", displayName = "Silver Spoons", tier = 1, goldValue = 20 },
	{
		id = "Val_JarOfFireflies",
		kind = "Valuable",
		displayName = "Jar of Fireflies",
		tier = 1,
		goldValue = 22,
		research = true,
	},
	{ id = "Val_OldMap", kind = "Valuable", displayName = "Old Map", tier = 1, goldValue = 25 },
	{ id = "Val_WaxSealRing", kind = "Valuable", displayName = "Wax Seal Ring", tier = 1, goldValue = 30 },
	{ id = "Val_PocketWatch", kind = "Valuable", displayName = "Pocket Watch", tier = 1, goldValue = 35 },
	{
		id = "Val_PaintedPortrait",
		kind = "Valuable",
		displayName = "Painted Portrait",
		tier = 1,
		goldValue = 60,
		slots = 2,
	},
	-- T2
	{
		id = "Val_SpellInkPot",
		kind = "Valuable",
		displayName = "Spell Ink Pot",
		tier = 2,
		goldValue = 45,
		research = true,
	},
	{
		id = "Val_EnchantedQuill",
		kind = "Valuable",
		displayName = "Enchanted Quill",
		tier = 2,
		goldValue = 55,
		research = true,
	},
	{
		id = "Val_SilverChalice",
		kind = "Valuable",
		displayName = "Silver Chalice",
		tier = 2,
		goldValue = 60,
		research = true,
	},
	{ id = "Val_GildedMirror", kind = "Valuable", displayName = "Gilded Mirror", tier = 2, goldValue = 75 },
	{ id = "Val_RitualDagger", kind = "Valuable", displayName = "Ritual Dagger", tier = 2, goldValue = 85 },
	{ id = "Val_CrystalDecanter", kind = "Valuable", displayName = "Crystal Decanter", tier = 2, goldValue = 90 },
	{ id = "Val_CoinPurse", kind = "Valuable", displayName = "Coin Purse", tier = 2, goldValue = 100 },
	{ id = "Val_MoonstonePendant", kind = "Valuable", displayName = "Moonstone Pendant", tier = 2, goldValue = 110 },
	{ id = "Val_WizardsHourglass", kind = "Valuable", displayName = "Wizard's Hourglass", tier = 2, goldValue = 140 },
	{
		id = "Val_BronzeAstrolabe",
		kind = "Valuable",
		displayName = "Bronze Astrolabe",
		tier = 2,
		goldValue = 180,
		slots = 2,
	},
	-- T3
	{
		id = "Val_AncientTome",
		kind = "Valuable",
		displayName = "Ancient Tome",
		tier = 3,
		goldValue = 200,
		research = true,
	},
	{
		id = "Val_GriffinFeather",
		kind = "Valuable",
		displayName = "Griffin Feather",
		tier = 3,
		goldValue = 220,
		research = true,
	},
	{ id = "Val_StarChart", kind = "Valuable", displayName = "Star Chart", tier = 3, goldValue = 240, research = true },
	{ id = "Val_DragonboneWand", kind = "Valuable", displayName = "Dragonbone Wand", tier = 3, goldValue = 280 },
	{
		id = "Val_AlchemicalGoldIngot",
		kind = "Valuable",
		displayName = "Alchemical Gold Ingot",
		tier = 3,
		goldValue = 400,
	},
	{
		id = "Val_GildedReliquary",
		kind = "Valuable",
		displayName = "Gilded Reliquary",
		tier = 3,
		goldValue = 600,
		slots = 2,
	},
	-- T4
	{ id = "Val_ArcaneOrb", kind = "Valuable", displayName = "Arcane Orb", tier = 4, goldValue = 750 },
	-- T4 research materials (UPDATE_0.2 §3.5; needed by Fourth Circle and T4 spell research)
	{
		id = "Val_ArchmagesGrimoire",
		kind = "Valuable",
		displayName = "Archmage's Grimoire",
		tier = 4,
		goldValue = 1100,
		research = true,
	},
	{
		id = "Val_AngelFeather",
		kind = "Valuable",
		displayName = "Angel Feather",
		tier = 4,
		goldValue = 1150,
		research = true,
	},
	{
		id = "Val_VoidCrystal",
		kind = "Valuable",
		displayName = "Void Crystal",
		tier = 4,
		goldValue = 1300,
		research = true,
	},
	{
		id = "Val_LivingCrystal",
		kind = "Valuable",
		displayName = "Living Crystal",
		tier = 4,
		goldValue = 1450,
		research = true,
	},
	-- Cursed (glow + shown on everyone's map while carried: DESIGN §12, not built yet)
	{ id = "Val_CursedDoll", kind = "Valuable", displayName = "Cursed Doll", tier = 2, goldValue = 350, cursed = true },
	{
		id = "Val_CursedIdol",
		kind = "Valuable",
		displayName = "Cursed Idol",
		tier = 4,
		goldValue = 2000,
		cursed = true,
	},
}

return items
