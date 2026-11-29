--!strict
-- Container types -> what they can roll (CONTENT_T1 §2 "T1 containers").
-- A container is a BasePart tagged "Container" with a string attribute
-- "ContainerType" matching a key here.
--
-- Each roll picks one entry by weight. templateId nil = nothing, so not every
-- roll gives loot. Items are only CREATED when a player picks them up
-- (InventoryService:CreateIntoBag), so an unlooted container holds no items.
-- Weights are tuned so the expected value per search is close to the "EV"
-- column in CONTENT_T1 (comment after each table). [DEFAULT] all weights.

export type LootEntry = { templateId: string?, weight: number }
export type LootTable = {
	displayName: string,
	rolls: number,
	searchSeconds: number, -- hold time to search
	entries: { LootEntry },
}

local NOTHING = nil

local tables: { [string]: LootTable } = {
	Cupboard = { -- ~7g
		displayName = "Cupboard",
		rolls = 1,
		searchSeconds = 1,
		entries = {
			{ templateId = NOTHING, weight = 25 },
			{ templateId = "Val_PewterMug", weight = 30 },
			{ templateId = "Val_GlassVial", weight = 25 },
			{ templateId = "Val_CopperKettle", weight = 15 },
			{ templateId = "Val_HerbBundle", weight = 25 },
		},
	},
	Wardrobe = { -- ~17g, small chance of gear
		displayName = "Wardrobe",
		rolls = 1,
		searchSeconds = 1.5,
		entries = {
			{ templateId = NOTHING, weight = 15 },
			{ templateId = "Val_EmbroideredShawl", weight = 30 },
			{ templateId = "Val_WaxSealRing", weight = 15 },
			{ templateId = "Val_PocketWatch", weight = 10 },
			{ templateId = "Val_SilverSpoons", weight = 20 },
			{ templateId = "Bag_Satchel", weight = 3 },
			{ templateId = "Armor_ApprenticeRobe", weight = 4 },
		},
	},
	HouseChest = { -- ~35g (2 rolls), scrolls, rare Chalice
		displayName = "House Chest",
		rolls = 2,
		searchSeconds = 1.5,
		entries = {
			{ templateId = NOTHING, weight = 15 },
			{ templateId = "Val_Candlestick", weight = 25 },
			{ templateId = "Val_SilverSpoons", weight = 20 },
			{ templateId = "Val_OldMap", weight = 15 },
			{ templateId = "Val_PocketWatch", weight = 8 },
			{ templateId = "Val_WaxSealRing", weight = 10 },
			{ templateId = "Scroll_MinorHeal", weight = 8 },
			{ templateId = "Scroll_MendPlate", weight = 5 },
			{ templateId = "Val_SilverChalice", weight = 3 },
		},
	},
	Bookshelf = { -- ~38g, rare Ancient Tome
		displayName = "Bookshelf",
		rolls = 1,
		searchSeconds = 1.5,
		entries = {
			{ templateId = NOTHING, weight = 10 },
			{ templateId = "Val_SpellInkPot", weight = 25 },
			{ templateId = "Val_EnchantedQuill", weight = 20 },
			{ templateId = "Val_JarOfFireflies", weight = 25 },
			{ templateId = "Val_OldMap", weight = 15 },
			{ templateId = "Val_AncientTome", weight = 3 },
		},
	},
	StudyDesk = { -- ~120g (2 rolls)
		displayName = "Study Desk",
		rolls = 2,
		searchSeconds = 2,
		entries = {
			{ templateId = NOTHING, weight = 20 },
			{ templateId = "Val_SpellInkPot", weight = 25 },
			{ templateId = "Val_EnchantedQuill", weight = 20 },
			{ templateId = "Val_PocketWatch", weight = 20 },
			{ templateId = "Val_WizardsHourglass", weight = 15 },
			{ templateId = "Val_AncientTome", weight = 5 },
			{ templateId = "Val_StarChart", weight = 3 },
		},
	},
	Lectern = { -- ~60g: 70% a spell tome, else an Ancient Tome
		displayName = "Lectern",
		rolls = 1,
		searchSeconds = 1.5,
		entries = {
			{ templateId = "Spell_Fireball", weight = 25 },
			{ templateId = "Spell_FrostBolt", weight = 25 },
			{ templateId = "Spell_ArcaneMissile", weight = 20 },
			{ templateId = "Val_AncientTome", weight = 30 },
			-- Tier-2 loot spells, rarely found one tier lower (CONTENT_T1 §1) [DEFAULT]
			{ templateId = "Spell_FireBomb", weight = 2 },
			{ templateId = "Spell_IceWall", weight = 2 },
			{ templateId = "Spell_StaticField", weight = 2 },
			{ templateId = "Spell_ManaSiphon", weight = 2 },
			{ templateId = "Spell_CurseOfFrailty", weight = 2 },
			{ templateId = "Spell_CatForm", weight = 2 },
		},
	},
	OfferingBox = { -- ~32g
		displayName = "Offering Box",
		rolls = 1,
		searchSeconds = 1,
		entries = {
			{ templateId = NOTHING, weight = 20 },
			{ templateId = "Val_Candlestick", weight = 50 },
			{ templateId = "Val_CoinPurse", weight = 15 },
			{ templateId = "Val_SilverChalice", weight = 15 },
		},
	},
	ChapelReliquary = { -- ~190g (2 rolls), rare Gilded Reliquary
		displayName = "Reliquary",
		rolls = 2,
		searchSeconds = 2,
		entries = {
			{ templateId = NOTHING, weight = 15 },
			{ templateId = "Val_SilverChalice", weight = 30 },
			{ templateId = "Val_RitualDagger", weight = 25 },
			{ templateId = "Val_MoonstonePendant", weight = 20 },
			{ templateId = "Val_CrystalDecanter", weight = 20 },
			{ templateId = "Val_GildedReliquary", weight = 5 },
		},
	},
	Lockbox = { -- ~150g (2 rolls), rare gold ingot
		displayName = "Lockbox",
		rolls = 2,
		searchSeconds = 2,
		entries = {
			{ templateId = NOTHING, weight = 20 },
			{ templateId = "Val_CoinPurse", weight = 35 },
			{ templateId = "Val_WaxSealRing", weight = 20 },
			{ templateId = "Val_GildedMirror", weight = 25 },
			{ templateId = "Val_MoonstonePendant", weight = 15 },
			{ templateId = "Val_AlchemicalGoldIngot", weight = 3 },
		},
	},
	Safe = { -- ~300g (2 rolls), best T1-T2, small chance T3. 6s search.
		displayName = "Safe",
		rolls = 2,
		searchSeconds = 6,
		entries = {
			{ templateId = "Val_CoinPurse", weight = 35 },
			{ templateId = "Val_WizardsHourglass", weight = 25 },
			{ templateId = "Val_BronzeAstrolabe", weight = 15 },
			{ templateId = "Val_MoonstonePendant", weight = 20 },
			{ templateId = "Val_DragonboneWand", weight = 8 },
			{ templateId = "Val_AlchemicalGoldIngot", weight = 5 },
			{ templateId = "Val_AncientTome", weight = 7 },
			-- Tier-2 loot spells [DEFAULT]
			{ templateId = "Spell_FireBomb", weight = 1 },
			{ templateId = "Spell_IceWall", weight = 1 },
			{ templateId = "Spell_StaticField", weight = 1 },
			{ templateId = "Spell_ManaSiphon", weight = 1 },
			{ templateId = "Spell_CurseOfFrailty", weight = 1 },
			{ templateId = "Spell_CatForm", weight = 1 },
		},
	},
	Sarcophagus = { -- ~265g (2 rolls), ~6% Cursed Doll per sarcophagus, loot spells
		displayName = "Sarcophagus",
		rolls = 2,
		searchSeconds = 2.5,
		entries = {
			{ templateId = NOTHING, weight = 12 },
			{ templateId = "Val_RitualDagger", weight = 30 },
			{ templateId = "Val_BronzeAstrolabe", weight = 15 },
			{ templateId = "Val_DragonboneWand", weight = 10 },
			{ templateId = "Val_GriffinFeather", weight = 10 },
			{ templateId = "Val_CursedDoll", weight = 3 },
			{ templateId = "Spell_ArcaneMissile", weight = 6 },
			-- Tier-2 loot spells [DEFAULT]
			{ templateId = "Spell_FireBomb", weight = 2 },
			{ templateId = "Spell_IceWall", weight = 2 },
			{ templateId = "Spell_StaticField", weight = 2 },
			{ templateId = "Spell_ManaSiphon", weight = 2 },
			{ templateId = "Spell_CurseOfFrailty", weight = 2 },
			{ templateId = "Spell_CatForm", weight = 2 },
		},
	},
	SupplyCrate = { -- ~2g of valuables; mostly scrolls (lockpicks/draughts come with entry methods)
		displayName = "Supply Crate",
		rolls = 1,
		searchSeconds = 1,
		entries = {
			{ templateId = NOTHING, weight = 50 },
			{ templateId = "Scroll_MinorHeal", weight = 30 },
			{ templateId = "Scroll_MendPlate", weight = 20 },
		},
	},
	GrainSack = { -- ~8g, rare coin purse
		displayName = "Grain Sack",
		rolls = 1,
		searchSeconds = 1,
		entries = {
			{ templateId = NOTHING, weight = 40 },
			{ templateId = "Val_PewterMug", weight = 15 },
			{ templateId = "Val_HerbBundle", weight = 35 },
			{ templateId = "Val_CoinPurse", weight = 3 },
		},
	},
	SmugglersLockbox = { -- ~170g (2 rolls), the Old Mill's hidden basement
		displayName = "Smuggler's Lockbox",
		rolls = 2,
		searchSeconds = 2,
		entries = {
			{ templateId = NOTHING, weight = 10 },
			{ templateId = "Val_CoinPurse", weight = 30 },
			{ templateId = "Val_WaxSealRing", weight = 20 },
			{ templateId = "Val_GildedMirror", weight = 20 },
			{ templateId = "Val_CrystalDecanter", weight = 15 },
			{ templateId = "Val_BronzeAstrolabe", weight = 5 },
		},
	},
}

for id, lootTable in tables do
	assert(lootTable.rolls >= 1 and lootTable.searchSeconds > 0, `Bad loot table {id}`)
	table.freeze(lootTable)
end

return table.freeze(tables)
