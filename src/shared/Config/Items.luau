--!strict
-- Every item template in the game. Item INSTANCES (what players own) only
-- store { uid, id, tier }; everything else is looked up here by id.
-- New item = new entry here. No code changes needed.

export type ItemKind = "Spell" | "Armor" | "Bag" | "Valuable"

export type ItemTemplate = {
	id: string,
	kind: ItemKind,
	displayName: string,
	tier: number, -- 1..4
	goldValue: number, -- what a merchant pays (DESIGN §7)
	spellId: string?, -- kind == "Spell": key into Config/Spells
	health: number?, -- kind == "Armor": bonus max health
	bagSlots: number?, -- kind == "Bag": carry slots
	cursed: boolean?, -- kind == "Valuable": cursed artifact (DESIGN §12)
}

local list: { ItemTemplate } = {
	-- Spells
	{ id = "Spell_Fireball", kind = "Spell", displayName = "Fireball Tome", tier = 1, goldValue = 40, spellId = "Fireball" },
	{ id = "Spell_FrostBolt", kind = "Spell", displayName = "Frost Bolt Tome", tier = 1, goldValue = 40, spellId = "FrostBolt" },

	-- Armor
	{ id = "Armor_ApprenticeRobe", kind = "Armor", displayName = "Apprentice Robe", tier = 1, goldValue = 30, health = 15 },
	{ id = "Armor_BattlemageCoat", kind = "Armor", displayName = "Battlemage Coat", tier = 2, goldValue = 120, health = 35 },

	-- Bags
	{ id = "Bag_Pouch", kind = "Bag", displayName = "Small Pouch", tier = 1, goldValue = 10, bagSlots = 6 },
	{ id = "Bag_Satchel", kind = "Bag", displayName = "Satchel", tier = 1, goldValue = 25, bagSlots = 10 },
	{ id = "Bag_Rucksack", kind = "Bag", displayName = "Enchanted Rucksack", tier = 2, goldValue = 100, bagSlots = 16 },

	-- Valuables (loot)
	{ id = "Val_Candlestick", kind = "Valuable", displayName = "Brass Candlestick", tier = 1, goldValue = 15 },
	{ id = "Val_SilverChalice", kind = "Valuable", displayName = "Silver Chalice", tier = 2, goldValue = 60 },
	{ id = "Val_AncientTome", kind = "Valuable", displayName = "Ancient Tome", tier = 3, goldValue = 200 },
	{ id = "Val_ArcaneOrb", kind = "Valuable", displayName = "Arcane Orb", tier = 4, goldValue = 750 },
	{ id = "Val_CursedIdol", kind = "Valuable", displayName = "Cursed Idol", tier = 4, goldValue = 2000, cursed = true },
}

local byId: { [string]: ItemTemplate } = {}
for _, template in list do
	assert(not byId[template.id], `Duplicate item id {template.id}`)
	assert(template.tier >= 1 and template.tier <= 4, `Bad tier on {template.id}`)
	byId[template.id] = table.freeze(template)
end

return table.freeze(byId)
