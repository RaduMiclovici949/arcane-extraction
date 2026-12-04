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
			-- loot-only spells drop as tomes; FA-0.47-01: every Research spell's
			-- tome is also expedition loot (pool "ResearchTome", sources in
			-- Config/LootTables, Chapter B); Buy tomes stay shop-only
			dropPool = if spell.source == "Loot"
				then "Tome"
				elseif spell.source == "Research" then "ResearchTome"
				else nil,
		})
	end
end

local list: { ItemTemplate } = {}

-- Generated loot (UPDATE_0.2 §3.6): spell scrolls for every Loot spell,
-- lore pages, droppable cosmetics and furniture blueprints. The last three
-- are "Unlock" items: UnlockService turns them into permanent unlocks when
-- you bring them home.
local Lore = require(script.Parent.Lore)
local Cosmetics = require(script.Parent.Cosmetics)
local Furniture = require(script.Parent.Furniture)
local generated: { ItemTemplate } = {}
for spellId, spell in Spells do
	if spell.source == "Loot" and spell.kind ~= "SingleUse" then
		table.insert(generated, {
			id = `SpellScroll_{spellId}`,
			kind = "Consumable",
			displayName = `Scroll of {spell.displayName}`,
			tier = spell.tier,
			goldValue = 0,
			rarity = "Epic",
			dropPool = "SpellScroll",
			consumable = { effect = "Spell", amount = 1, castTime = 0, spellId = spellId },
		})
	end
end
for index, page in Lore do
	table.insert(generated, {
		id = `Lore_{index}`,
		kind = "Unlock",
		displayName = `Lore Page: {page.title}`,
		tier = 1,
		goldValue = 0,
		rarity = "Common",
		dropPool = "Lore",
		unlockId = `Lore_{index}`,
	})
end
for cosmeticId, cosmetic in Cosmetics do
	if cosmetic.droppable then
		table.insert(generated, {
			id = `Cosmetic_{cosmeticId}`,
			kind = "Unlock",
			displayName = cosmetic.displayName,
			tier = 1,
			goldValue = 0,
			rarity = "Rare",
			dropPool = "Cosmetic",
			unlockId = `Cosmetic_{cosmeticId}`,
		})
	end
end
for furnitureId, furniture in Furniture.ById do
	table.insert(generated, {
		id = `Blueprint_{furnitureId}`,
		kind = "Unlock",
		displayName = `Blueprint: {furniture.displayName}`,
		tier = 1,
		goldValue = 0,
		rarity = "Uncommon",
		dropPool = "Blueprint",
		unlockId = `Furniture_{furnitureId}`,
	})
end
-- 0.47 F housing: the 220 curated furniture pieces are Unlock items with
-- their bible id (Config/Furniture.Items047; district pools bind them)
for _, template in Furniture.Items047 do
	table.insert(generated, template)
end

-- Provisional regional sale values follow the inherited common-to-rare curve.
local regionalTier: { [string]: number } = { H = 1, S = 2, M = 3, A = 4 }
local basePrice: { [string]: number } = { Common = 8, Uncommon = 20, Rare = 45 }
local readCatalog: (ModuleScript) -> any = require
for _, row in readCatalog(game:GetService("ReplicatedStorage").Shared.RegionalItems) do
	local tier = regionalTier[row.region]
	table.insert(generated, {
		id = row.id,
		displayName = row.name,
		kind = "Valuable",
		tier = tier,
		rarity = row.rarityCandidate,
		goldValue = tier * basePrice[row.rarityCandidate],
		research = row.role == "documented survey sample",
	})
end

local parts: { { ItemTemplate } } = {
	tomes,
	require(script.Gear),
	require(script.Consumables),
	require(script.Valuables),
	require(script.Extras),
	require(script.Fish),
	require(script.Quest),
	require(script.Catalog047), -- 0.47 C01 curated candidates (bible ids)
	require(script.Runestones), -- 0.47 C02
	require(script.Quests047), -- 0.47 D02 quest permits (bible GDE.Key.*)
	require(script.Bosses047), -- 0.47 E02 boss signature pool items (bible GDE.Boss.*)
	require(script.Special047), -- 0.47 E closure special loot (FA-0.47-05; Config/SpecialLoot047)
	require(script.Crafted047F), -- 0.47 F crafted kit, gear and named materials (bible ids)
	generated,
}
-- 0.47 F recipes: an item whose bible recipe is live (every input has a live
-- source, Config/Recipes047F.LiveOutputs) has a live source now
local CraftedLive = require(script.Parent.Recipes047F).LiveOutputs
-- 0.47 F professions: an item a gather node or work source gives
-- (Config/Gathering047.LiveItems) has a live source now
local GatheredLive = require(script.Parent.Gathering047).LiveItems
-- ... or that a restoration cache overlay gives (Config/Restoration047.CacheItems, OB-F-28)
local CacheLive = require(script.Parent.Restoration047).CacheItems
-- 0.47 G commissions (OB-F-50): ... or that a bound Commission source gives
-- (Config/AcquisitionSources; its trigger quest's completion grants it)
local CommissionLive: { [string]: boolean } = {}
for _, source in require(script.Parent.AcquisitionSources).Sources do
	if source.family == "Commission" and source.status == "bound" then
		CommissionLive[source.item] = true
	end
end
for _, part in parts do
	for _, template in part do
		if
			template.sourcePending
			and (
				CraftedLive[template.id]
				or GatheredLive[template.id]
				or CacheLive[template.id]
				or CommissionLive[template.id]
			)
		then
			template = table.clone(template)
			template.sourcePending = nil
		end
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
	assert(template.kind ~= "Broom" or template.broom, `{template.id} needs a broom definition`)
	byId[template.id] = table.freeze(template)
end

return table.freeze(byId)
