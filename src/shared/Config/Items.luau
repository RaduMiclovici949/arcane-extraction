--!strict
-- Every item template in the game. Item INSTANCES (what players own) only
-- store { uid, id, tier, bound? }; everything else is looked up here by id.
-- New item = new entry here. No code changes needed.

export type ItemKind = "Spell" | "Armor" | "Bag" | "Valuable" | "Consumable"

-- What a consumable spell does when used (DESIGN §6):
--   Heal  : restores `amount` health
--   Plate : restores `amount` armor plates (needs armor equipped)
export type ConsumableDef = {
	effect: "Heal" | "Plate",
	amount: number,
	castTime: number, -- seconds; taking damage interrupts it
}

export type ItemTemplate = {
	id: string,
	kind: ItemKind,
	displayName: string,
	tier: number, -- 1..4
	goldValue: number, -- what a merchant pays (only Valuables are sold, DESIGN §7)
	spellId: string?, -- kind == "Spell": key into Config/Spells
	plates: number?, -- kind == "Armor": number of armor plates (Config/Player.PlateHealth each)
	bagSlots: number?, -- kind == "Bag": EXTRA carry slots on top of Config/Player.BaseCarrySlots
	consumable: ConsumableDef?, -- kind == "Consumable"
	cursed: boolean?, -- kind == "Valuable": cursed artifact (DESIGN §12)
}

local list: { ItemTemplate } = {
	-- Spells
	{ id = "Spell_Fireball", kind = "Spell", displayName = "Fireball Tome", tier = 1, goldValue = 40, spellId = "Fireball" },
	{ id = "Spell_FrostBolt", kind = "Spell", displayName = "Frost Bolt Tome", tier = 1, goldValue = 40, spellId = "FrostBolt" },
	-- Research-unlocked spells (Config/Research), bought in the home shop
	{ id = "Spell_ArcaneMissile", kind = "Spell", displayName = "Arcane Missile Tome", tier = 2, goldValue = 120, spellId = "ArcaneMissile" },
	{ id = "Spell_Thunderbolt", kind = "Spell", displayName = "Thunderbolt Tome", tier = 3, goldValue = 400, spellId = "Thunderbolt" },

	-- Armor: one 25 HP plate per tier (DESIGN §6)
	{ id = "Armor_ApprenticeRobe", kind = "Armor", displayName = "Apprentice Robe", tier = 1, goldValue = 30, plates = 1 },
	{ id = "Armor_BattlemageCoat", kind = "Armor", displayName = "Battlemage Coat", tier = 2, goldValue = 120, plates = 2 },
	{ id = "Armor_ArchmageMantle", kind = "Armor", displayName = "Archmage Mantle", tier = 3, goldValue = 400, plates = 3 },
	{ id = "Armor_VoidAegis", kind = "Armor", displayName = "Void Aegis", tier = 4, goldValue = 1200, plates = 4 },

	-- Bags: extra slots on top of the base carry slots [DEFAULT sizes]
	{ id = "Bag_Pouch", kind = "Bag", displayName = "Small Pouch", tier = 1, goldValue = 10, bagSlots = 4 },
	{ id = "Bag_Satchel", kind = "Bag", displayName = "Satchel", tier = 1, goldValue = 25, bagSlots = 8 },
	{ id = "Bag_Rucksack", kind = "Bag", displayName = "Enchanted Rucksack", tier = 2, goldValue = 100, bagSlots = 12 },

	-- Consumable spells (single use, carried in the bag) [DEFAULT values]
	{ id = "Scroll_MendPlate", kind = "Consumable", displayName = "Mend Plate Scroll", tier = 1, goldValue = 20, consumable = { effect = "Plate", amount = 1, castTime = 2 } },
	{ id = "Scroll_MinorHeal", kind = "Consumable", displayName = "Minor Heal Scroll", tier = 1, goldValue = 15, consumable = { effect = "Heal", amount = 35, castTime = 1.5 } },
	{ id = "Scroll_GreaterHeal", kind = "Consumable", displayName = "Greater Heal Scroll", tier = 2, goldValue = 45, consumable = { effect = "Heal", amount = 75, castTime = 2.5 } },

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
	assert(template.kind ~= "Consumable" or template.consumable, `{template.id} needs a consumable definition`)
	byId[template.id] = table.freeze(template)
end

return table.freeze(byId)
