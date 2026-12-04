--!strict
-- 0.47 H release (FA-0.47-16 "Gate it", bible H04 "Release defaults remain
-- 0.45"; docs/audits/0.47/H/INTEGRITY.md "Release reachability"): which
-- Config/Features flag releases a piece of 0.47 content that a 0.46 owner
-- offers, crafts, researches or rolls. nil = always live (0.46 content).
-- With the Release defaults every one of these flags is off, so none of it
-- reaches a player; the Gameplay profile turns them on (unchanged play).
--
--   spell     Config/Spells `flag` (the 72 Chapter A spells: Spells047)
--   item      a spell tome / spell scroll follows its spell
--   offer     Config/Shops offer: its item
--   recipe    Config/Recipes047F rows (recipes + boss forges): Recipes047;
--             a runestone recipe (Config/Runestones output): GearProgression,
--             the C02 flag that owns runestones; else its output item
--   research  Config/Research047 projects: Recipes047; spell research: the spell
--
-- Owners refuse gated content as unknown (ShopService, CraftingService,
-- ResearchService, LootRoll pool draws, MapBuilderService / FixtureService
-- fixtures) and the windows leave it out. tests/Release047H.spec pins it.

local Config = script.Parent.Parent.Config
local Spells = require(Config.Spells)
local Items = require(Config.Items)
local Recipes047F = require(Config.Recipes047F)
local Research047 = require(Config.Research047)
local Runestones = require(Config.Runestones)
local Shops = require(Config.Shops)
local FeatureFlags = require(script.Parent.FeatureFlags)

local ReleaseGates = {}

ReleaseGates.RecipeFlag = "Recipes047"
ReleaseGates.RunestoneFlag = "GearProgression"

local recipes047: { [string]: boolean } = {}
for _, row in Recipes047F.List do
	recipes047[row.id] = true
end

function ReleaseGates.live(flag: string?): boolean
	return flag == nil or FeatureFlags.isEnabled(flag)
end

function ReleaseGates.spellFlag(spellId: string): string?
	local spell = Spells[spellId]
	return spell and spell.flag
end

-- A spell tome or spell scroll follows its spell; other items are not gated here.
function ReleaseGates.itemFlag(templateId: string): string?
	local template = Items[templateId]
	if not template then
		return nil
	end
	if template.kind == "Spell" and template.spellId then
		return ReleaseGates.spellFlag(template.spellId)
	end
	local consumable = template.consumable
	if consumable and consumable.effect == "Spell" and consumable.spellId then
		return ReleaseGates.spellFlag(consumable.spellId)
	end
	return nil
end

function ReleaseGates.recipeFlag(recipeId: string, recipe: { output: string }): string?
	if recipes047[recipeId] then
		return ReleaseGates.RecipeFlag
	end
	if Runestones.ById[recipe.output] then
		return ReleaseGates.RunestoneFlag
	end
	return ReleaseGates.itemFlag(recipe.output)
end

function ReleaseGates.researchFlag(def: { id: string, unlocksItem: string? }): string?
	if Research047.ById[def.id] then
		return ReleaseGates.RecipeFlag
	end
	if def.unlocksItem then
		return ReleaseGates.itemFlag(def.unlocksItem)
	end
	return nil
end

function ReleaseGates.spellLive(spellId: string): boolean
	return ReleaseGates.live(ReleaseGates.spellFlag(spellId))
end

function ReleaseGates.itemLive(templateId: string): boolean
	return ReleaseGates.live(ReleaseGates.itemFlag(templateId))
end

function ReleaseGates.offerLive(offer: { templateId: string }): boolean
	return ReleaseGates.live(ReleaseGates.itemFlag(offer.templateId))
end

function ReleaseGates.recipeLive(recipeId: string, recipe: { output: string }): boolean
	return ReleaseGates.live(ReleaseGates.recipeFlag(recipeId, recipe))
end

function ReleaseGates.researchLive(def: { id: string, unlocksItem: string? }): boolean
	return ReleaseGates.live(ReleaseGates.researchFlag(def))
end

-- The live offers of a list / an id-keyed table (a new table; order kept).
function ReleaseGates.liveOffers(offers: { Shops.Offer }): { Shops.Offer }
	local out: { Shops.Offer } = {}
	for _, offer in offers do
		if ReleaseGates.offerLive(offer) then
			table.insert(out, offer)
		end
	end
	return out
end

function ReleaseGates.liveOffersById(offers: { [string]: Shops.Offer }): { [string]: Shops.Offer }
	local out: { [string]: Shops.Offer } = {}
	for id, offer in offers do
		if ReleaseGates.offerLive(offer) then
			out[id] = offer
		end
	end
	return out
end

return table.freeze(ReleaseGates)
