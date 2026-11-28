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
			{ templateId = "Val_Candlestick", weight = 40 },
			{ templateId = "Val_SilverChalice", weight = 15 },
			{ templateId = "Bag_Satchel", weight = 6 },
			{ templateId = "Armor_ApprenticeRobe", weight = 6 },
			{ templateId = "Spell_FrostBolt", weight = 3 },
		},
	}),
	LibraryShelf = table.freeze({
		rolls = 2,
		entries = {
			{ templateId = NOTHING, weight = 20 },
			{ templateId = "Val_SilverChalice", weight = 30 },
			{ templateId = "Val_AncientTome", weight = 30 },
			{ templateId = "Spell_FrostBolt", weight = 8 },
			{ templateId = "Spell_Fireball", weight = 8 },
			{ templateId = "Armor_BattlemageCoat", weight = 4 },
		},
	}),
	VaultChest = table.freeze({
		rolls = 3,
		entries = {
			{ templateId = "Val_AncientTome", weight = 35 },
			{ templateId = "Val_SilverChalice", weight = 25 },
			{ templateId = "Val_ArcaneOrb", weight = 20 },
			{ templateId = "Bag_Rucksack", weight = 12 },
			{ templateId = "Val_CursedIdol", weight = 8 },
		},
	}),
} :: { [string]: LootTable })
