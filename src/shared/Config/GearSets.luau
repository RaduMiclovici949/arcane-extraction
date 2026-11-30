--!strict
-- Equipment set bonuses (0.3 completion, EQUIPMENT_BALANCE_v0.1). Two
-- matching themed items equipped -> one small bonus (candidate values),
-- inside the shared caps. Only one set bonus is ever active. Applied by
-- GearService as modifiers with source "set:<id>".

export type GearSet = { id: string, items: { string }, mods: { [string]: number } }

local list: { GearSet } = {
	{ id = "Fire", items = { "Wand_EmberStaff", "Armor_FirewovenRobe" }, mods = { fireDamage = 0.04 } },
	{ id = "Frost", items = { "Wand_Frostbite", "Armor_FrostweaveRobe" }, mods = { frostDamage = 0.04 } },
	{ id = "Storm", items = { "Wand_Stormcaller", "Armor_StormguardRobe" }, mods = { stormDamage = 0.04 } },
	{ id = "Shadow", items = { "Wand_Shadowthorn", "Armor_NightshadeCloak" }, mods = { noiseReduction = 0.05 } },
}

return table.freeze({ Version = 1, List = table.freeze(list) })
