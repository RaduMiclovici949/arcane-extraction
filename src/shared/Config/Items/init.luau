--!strict
-- Every item template in the game, merged from the files next to this one
-- (Gear, Consumables, Valuables) plus spell tomes generated from
-- Config/Spells. Item INSTANCES (what players own) only store
-- { uid, id, tier, bound? }; everything else is looked up here by id.
-- New item = new entry in one of those files. No code changes needed.

local Types = require(script.Types)

export type ItemKind = Types.ItemKind
export type ConsumableDef = Types.ConsumableDef
export type ItemTemplate = Types.ItemTemplate

-- Spell tomes are generated from Config/Spells: every spell except
-- police-issued ones gets "Spell_<id>" (CONTENT_T1 §1 tome values by tier).
local TOME_VALUE = { 40, 120, 400, 1200 }
local Spells = require(script.Parent.Spells)
local Traits = require(script.Parent.Traits)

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
local parts: { { ItemTemplate } } =
	{ tomes, require(script.Gear), require(script.Consumables), require(script.Valuables) }
for _, part in parts do
	for _, template in part do
		table.insert(list, template)
	end
end

local byId: { [string]: ItemTemplate } = {}
for _, template in list do
	assert(not byId[template.id], `Duplicate item id {template.id}`)
	assert(template.tier >= 1 and template.tier <= 4, `Bad tier on {template.id}`)
	assert(template.kind ~= "Consumable" or template.consumable, `{template.id} needs a consumable definition`)
	assert(template.trait == nil or Traits[template.trait], `{template.id} has unknown trait`)
	assert(
		template.kind ~= "Spell" or (template.spellId and Spells[template.spellId]),
		`{template.id} needs a valid spellId`
	)
	byId[template.id] = table.freeze(template)
end

return table.freeze(byId)
