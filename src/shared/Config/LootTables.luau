--!strict
-- Container types -> what they can roll. A container is a BasePart tagged
-- "Container" with a string attribute "ContainerType" matching a key here.
--
-- Each roll picks one entry by weight. "Nothing" is a valid entry so not
-- every roll gives loot. Items are only CREATED when a player picks them up
-- (InventoryService:CreateItem), so an unlooted container holds no items.

export type LootEntry = { templateId: string?, weight: number } -- templateId nil = nothing
export type LootTable = { rolls: number, entries: { LootEntry } }

local NOTHING = nil

return table.freeze({
	-- [DEFAULT] all weights
	HouseChest = table.freeze({
		rolls = 2,
		entries = {
			{ templateId = NOTHING, weight = 30 },
			{ templateId = "Val_Candlestick", weight = 35 },
			{ templateId = "Val_SilverChalice", weight = 12 },
			{ templateId = "Scroll_MinorHeal", weight = 10 },
			{ templateId = "Scroll_MendPlate", weight = 6 },
			{ templateId = "Bag_Satchel", weight = 5 },
			{ templateId = "Armor_ApprenticeRobe", weight = 5 },
			{ templateId = "Spell_FrostBolt", weight = 3 },
		},
	}),
	LibraryShelf = table.freeze({
		rolls = 2,
		entries = {
			{ templateId = NOTHING, weight = 20 },
			{ templateId = "Val_SilverChalice", weight = 26 },
			{ templateId = "Val_AncientTome", weight = 26 },
			{ templateId = "Scroll_MendPlate", weight = 8 },
			{ templateId = "Scroll_GreaterHeal", weight = 6 },
			{ templateId = "Spell_FrostBolt", weight = 7 },
			{ templateId = "Spell_Fireball", weight = 7 },
			{ templateId = "Armor_BattlemageCoat", weight = 4 },
		},
	}),
	VaultChest = table.freeze({
		rolls = 3,
		entries = {
			{ templateId = "Val_AncientTome", weight = 32 },
			{ templateId = "Val_SilverChalice", weight = 22 },
			{ templateId = "Val_ArcaneOrb", weight = 18 },
			{ templateId = "Bag_Rucksack", weight = 10 },
			{ templateId = "Scroll_GreaterHeal", weight = 8 },
			{ templateId = "Armor_ArchmageMantle", weight = 4 },
			{ templateId = "Val_CursedIdol", weight = 5 },
			{ templateId = "Armor_VoidAegis", weight = 1 },
		},
	}),
} :: { [string]: LootTable })
