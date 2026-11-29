--!strict
-- Every item template in the game, merged from the files next to this one
-- (Gear, Consumables, Valuables) plus spell tomes generated from
-- Config/Spells. Item INSTANCES (what players own) only store
-- { uid, id, tier, bound? }; everything else is looked up here by id.
-- New item = new entry in one of those files. No code changes needed.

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
	slots: number?, -- bag slots it takes (default 1; big valuables take 2)
	research: boolean?, -- kind == "Valuable": also used as a research material (CONTENT_T1 §2)
}

-- Spell tomes are generated from Config/Spells: every spell except
-- police-issued ones gets "Spell_<id>" (CONTENT_T1 §1 tome values by tier).
local TOME_VALUE = { 40, 120, 400, 1200 }
local Spells = require(script.Parent.Spells)

local tomes: { ItemTemplate } = {}
for spellId, spell in Spells do
	if spell.source ~= "Issued" then
		table.insert(tomes, {
			id = `Spell_{spellId}`,
			kind = "Spell",
			displayName = `{spell.displayName} Tome`,
			tier = spell.tier,
			goldValue = TOME_VALUE[spell.tier],
			spellId = spellId,
		})
	end
end

local list: { ItemTemplate } = {}
for _, part in { tomes, require(script.Gear) :: any, require(script.Consumables) :: any, require(script.Valuables) :: any } do
	for _, template in part :: { ItemTemplate } do
		table.insert(list, template)
	end
end

local byId: { [string]: ItemTemplate } = {}
for _, template in list do
	assert(not byId[template.id], `Duplicate item id {template.id}`)
	assert(template.tier >= 1 and template.tier <= 4, `Bad tier on {template.id}`)
	assert(template.kind ~= "Consumable" or template.consumable, `{template.id} needs a consumable definition`)
	assert(template.kind ~= "Spell" or (template.spellId and Spells[template.spellId]), `{template.id} needs a valid spellId`)
	byId[template.id] = table.freeze(template)
end

return table.freeze(byId)
