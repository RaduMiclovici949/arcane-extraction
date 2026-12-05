--!strict
-- 0.48 WP06 layered item cards (PX02-47..56, PX04-01..10, PX04-51..56;
-- Bible §19 / §26; docs/audits/0.48/LOOT.md). Pure and shared: a card is a
-- read-only PROJECTION of an item the client already holds (InventorySnapshot,
-- StorageOverview, loot cards) plus owner facts the client already has
-- (Grimoire entries, learned spells, active quest items, favorites, gallery
-- uids). It never adds a fact and never reveals one the client must not know:
--   * an unidentified item (`u`, already redacted by Shared/Util/Identification)
--     shows only its teaser name, rarity and "appraise to learn more": no
--     purpose beyond Unknown, no stats, no value, no uses, no collection
--     membership (each would leak the hidden identity, PX02-56 / C-PROJ);
--   * a collection entry the player has not recorded is "in a collection",
--     never which entries are missing (spoilers stay in the collection log).
--
-- Layers:
--   basic(item, ctx)     identity, rarity, purpose, ownership + immediate risk
--                        and badges (PX02-48 / 55, PX04-55)
--   advanced(item, ctx)  known stats, modifiers, condition, provenance, uses,
--                        collections, duplicates, reasons to keep (PX02-49..52,
--                        PX04-03..10 / 28 / 44)
--   compare(a, b)        equipment trade-offs beyond gear score (PX02-50)
--   matches(item, f, ctx) search + filters (PX02-54)
--   warnings(item, action, ctx)  irreversible-action warnings (PX02-53, PX04-51)
--   bulkProtected(item, ctx)     why a bulk sale / salvage must skip it (PX04-52)
-- Text keys only (Strings048/Loot "Loot.Card.*"); the client formats them.

local Shared = script.Parent.Parent
local Items = require(Shared.Config.Items)
local Rarity = require(Shared.Config.Rarity)
local Traits = require(Shared.Config.Traits)
local PlayerConfig = require(Shared.Config.Player)
local Furniture = require(Shared.Config.Furniture)
local Collections = require(Shared.Config.Collections047)
local Research047 = require(Shared.Config.Research047)
local Restoration047 = require(Shared.Config.Restoration047)
local ItemRules = require(script.Parent.ItemRules)
local RecipeIndex = require(script.Parent.RecipeIndex)
local SocketRules = require(script.Parent.SocketRules)
local CurseRules = require(script.Parent.CurseRules)
local Provenance = require(script.Parent.Provenance)
local Identification = require(script.Parent.Identification)
local CollectionRules = require(script.Parent.CollectionRules)

local ItemCard = {}

-- Every purpose a card can show (PX02-47). Order = the filter cycle order.
ItemCard.Purposes = table.freeze({
	"Equipment",
	"Tome",
	"Consumable",
	"Tool",
	"Material",
	"Upgrade",
	"Valuable",
	"Collectible",
	"Quest",
	"Keepsake",
	"Unknown",
})

-- Template kind -> purpose. Valuables are refined in purposeOf (quest /
-- collectible); every ItemKind of Config/Items/Types is listed (a test pins it).
ItemCard.KindPurpose = table.freeze({
	Wand = "Equipment",
	Armor = "Equipment",
	Trinket = "Equipment",
	Bag = "Equipment",
	Broom = "Equipment",
	Spell = "Tome",
	Consumable = "Consumable",
	Tool = "Tool",
	Key = "Tool",
	Material = "Material",
	Runestone = "Upgrade",
	Unlock = "Collectible",
	Valuable = "Valuable",
})

-- Where an item is right now, as the client knows it (snapshot list).
export type Location = "Equipped" | "Carried" | "Packed" | "Stash" | "Storage" | "Displayed" | "Recovery"
-- What the card says about custody and loss (PX02-55, PX04-55).
export type Risk = "Secure" | "AtRisk" | "AtRiskFree" | "NextRun" | "Pending"

export type Ctx = {
	location: Location?,
	inRun: boolean?,
	favorites: { [string]: boolean }?, -- Experience.Favorites (uid -> true)
	displayed: { [string]: boolean }?, -- uids shown in the Trophy Gallery
	questItems: { [string]: boolean }?, -- template ids an active quest asks for
	learned: { [string]: boolean }?, -- spell ids in the Spellbook
	grimoire: { [string]: boolean }?, -- Grimoire entry states (key present = recorded)
	held: { [string]: number }?, -- template id -> copies held across secured storage
	valueWarn: number?, -- sell value at which a destructive action warns
}

export type Basic = {
	name: string,
	rarity: string,
	purpose: string,
	location: Location,
	risk: Risk,
	badges: { string }, -- Loot.Card.Badge.* keys
	unknown: boolean,
}

export type Line = { key: string, args: { [string]: any }? }
export type Advanced = {
	hidden: boolean, -- unidentified: nothing below is filled
	stats: { Line },
	modifiers: { Line },
	condition: string?,
	provenance: { string },
	uses: { string }, -- recipe / research labels
	collections: { { id: string, name: string, recorded: boolean } },
	duplicates: number, -- copies held beyond this one
	reasons: { string }, -- Loot.Card.Reason.* keys (keep / equip / restore ...)
	origin: string?, -- known regional tradition (catalogue region / certificate place)
}

-- [DEFAULT] (0.48 autonomous design): a sale / salvage of an item worth at
-- least this much gold, or of Epic rarity and above, asks for confirmation.
ItemCard.ValueWarn = 250
ItemCard.RarityWarn = "Epic"

local REGION_NAMES = Collections.RegionNames

local function rarityRank(rarity: string): number
	return table.find(Rarity.Order, rarity :: any) or 1
end
ItemCard.rarityRank = rarityRank

local function isQuestTemplate(template: any): boolean
	return template ~= nil and template.theme == "Quest"
end

-- Collections (active only: not blocked, the entry is live) that list this id.
local membership: { [string]: { string } } = {}
for _, collection in Collections.Collections do
	if not collection.blocked then
		for _, entryId in collection.entries do
			if Items[entryId] then
				local list = membership[entryId] or {}
				table.insert(list, collection.id)
				membership[entryId] = list
			end
		end
	end
end

-- The purpose of a template id or an item (PX02-47). Unidentified = Unknown.
function ItemCard.purposeOf(item: any): string
	if type(item) ~= "table" then
		item = { id = item }
	end
	if Identification.isUnidentified(item) then
		return "Unknown"
	end
	if item.o == "intro" then
		return "Keepsake"
	end
	local template = Items[item.id]
	if not template then
		return "Unknown"
	end
	if template.kind == "Valuable" then
		if isQuestTemplate(template) then
			return "Quest"
		end
		if template.collection or template.lore or membership[template.id] or Furniture.Placeable[template.id] then
			return "Collectible"
		end
	end
	return ItemCard.KindPurpose[template.kind] or "Unknown"
end

-- Every collection (active) an identified template belongs to.
function ItemCard.collectionsOf(templateId: string): { string }
	return membership[templateId] or {}
end

local function riskOf(item: any, location: Location, ctx: Ctx): Risk
	if location == "Recovery" then
		return "Pending"
	elseif location == "Packed" then
		return "NextRun"
	elseif location == "Carried" or (location == "Equipped" and ctx.inRun) then
		-- free-kit items are lost on death too, but cost nothing to replace
		return if item.bound then "AtRiskFree" else "AtRisk"
	end
	return "Secure"
end

-- Identity, rarity, purpose, custody and immediate risk first (PX02-48).
function ItemCard.basic(item: any, ctx: Ctx?): Basic
	local c: Ctx = ctx or {}
	local location: Location = c.location or "Stash"
	if location == "Stash" and c.displayed and c.displayed[item.uid] then
		location = "Displayed"
	end
	local unknown = Identification.isUnidentified(item)
	local badges: { string } = {}
	local function badge(key: string)
		table.insert(badges, key)
	end
	if (c.favorites and c.favorites[item.uid]) or item.fav then
		badge("Loot.Card.Badge.Favorite")
	end
	if item.lk then
		badge("Loot.Card.Badge.Locked")
	end
	if item.bound then
		badge("Loot.Card.Badge.Bound")
	end
	if item.o == "intro" then
		badge("Loot.Card.Badge.Keepsake")
	end
	if unknown then
		badge("Loot.Card.Badge.Unidentified")
	else
		if CurseRules.text(item, Items) or CurseRules.equipmentText(item, Items) then
			badge("Loot.Card.Badge.Cursed")
		end
		if c.questItems and c.questItems[item.id] then
			badge("Loot.Card.Badge.Quest")
		end
		if type(item.pv) == "table" then
			badge("Loot.Card.Badge.Certified")
		end
	end
	return {
		name = Identification.name(item),
		rarity = ItemRules.rarityOf(item),
		purpose = ItemCard.purposeOf(item),
		location = location,
		risk = riskOf(item, location, c),
		badges = badges,
		unknown = unknown,
	}
end

local function statLines(item: any, template: any): { Line }
	local lines: { Line } = {}
	if template.kind == "Armor" and template.plates then
		table.insert(lines, {
			key = "Loot.Card.Stat.Plates",
			args = { plates = template.plates, hp = template.plates * PlayerConfig.PlateHealth },
		})
	elseif template.kind == "Bag" and template.bagSlots then
		table.insert(lines, { key = "Loot.Card.Stat.Slots", args = { slots = template.bagSlots } })
	elseif template.kind == "Spell" and template.spellId then
		table.insert(lines, { key = "Loot.Card.Stat.Spell", args = { tier = template.tier } })
	elseif template.kind == "Consumable" and template.consumable then
		table.insert(lines, {
			key = "Loot.Card.Stat.Consumable",
			args = { effect = template.consumable.effect, amount = template.consumable.amount },
		})
	elseif template.kind == "Broom" and template.broom then
		table.insert(lines, { key = "Loot.Card.Stat.Broom", args = { speed = template.broom.speed or 0 } })
	end
	local traitId = ItemRules.traitOf(item)
	local trait = traitId and Traits[traitId]
	if trait then
		table.insert(lines, { key = "Loot.Card.Stat.Trait", args = { trait = trait.description } })
	end
	local slots = ItemRules.slotsOf(item)
	if slots > 1 then
		table.insert(lines, { key = "Loot.Card.Stat.BagSpace", args = { slots = slots } })
	end
	return lines
end

local function modifierLines(item: any): { Line }
	local lines: { Line } = {}
	if (item.e or 0) > 0 then
		table.insert(lines, { key = "Loot.Card.Mod.Enhanced", args = { level = item.e } })
	end
	local rune = SocketRules.profileOf(item)
	if rune then
		table.insert(lines, { key = "Loot.Card.Mod.Rune", args = { name = rune.displayName } })
	end
	local curse = CurseRules.text(item, Items) or CurseRules.equipmentText(item, Items)
	if curse then
		table.insert(lines, { key = "Loot.Card.Mod.Curse", args = { curse = curse } })
	end
	return lines
end

-- Recipes and research projects that take this item (PX02-51): live recipes
-- (RecipeIndex honours the release gates) and Research047 specimen inputs.
function ItemCard.usesOf(templateId: string): { string }
	local out: { string } = {}
	for _, recipeId in RecipeIndex.using(templateId) do
		table.insert(out, RecipeIndex.label(recipeId))
	end
	local template = Items[templateId]
	local materialId = template and template.materialId
	if materialId then
		for _, recipeId in RecipeIndex.using(materialId) do
			local label = RecipeIndex.label(recipeId)
			if not table.find(out, label) then
				table.insert(out, label)
			end
		end
	end
	for _, row in Research047.List do
		for _, input in row.valuables do
			if input.templateId == templateId then
				table.insert(out, row.displayName)
				break
			end
		end
	end
	return out
end

-- Reasons to keep, equip, restore, research, display or sell (PX04-10).
function ItemCard.reasons(item: any, ctx: Ctx?): { string }
	local c: Ctx = ctx or {}
	local template = Items[item.id]
	local out: { string } = {}
	if not template or Identification.isUnidentified(item) then
		return out
	end
	local purpose = ItemCard.purposeOf(item)
	if purpose == "Equipment" then
		table.insert(out, "Loot.Card.Reason.Equip")
	elseif purpose == "Tome" then
		local learned = c.learned and template.spellId and c.learned[template.spellId]
		table.insert(out, if learned then "Loot.Card.Reason.TomeKnown" else "Loot.Card.Reason.TomeStudy")
	elseif purpose == "Upgrade" then
		table.insert(out, "Loot.Card.Reason.Socket")
	elseif purpose == "Quest" then
		table.insert(out, "Loot.Card.Reason.Quest")
	elseif purpose == "Keepsake" then
		table.insert(out, "Loot.Card.Reason.Keepsake")
	end
	if #ItemCard.collectionsOf(item.id) > 0 then
		table.insert(out, "Loot.Card.Reason.Collection")
	end
	if Furniture.Placeable[item.id] and Furniture.Placeable[item.id].display then
		table.insert(out, "Loot.Card.Reason.Display")
	end
	if item.c and Restoration047.Restorable[item.c] and Restoration047.ByItem[item.id] then
		table.insert(out, "Loot.Card.Reason.Restore")
	end
	if template.research or #ItemCard.usesOf(item.id) > 0 then
		table.insert(out, "Loot.Card.Reason.Craft")
	end
	if not item.bound and (ItemRules.sellPrice(item) or 0) > 0 then
		table.insert(out, "Loot.Card.Reason.Sell")
	end
	return out
end

-- Full authorized detail on demand (PX02-49). Unidentified = hidden.
function ItemCard.advanced(item: any, ctx: Ctx?): Advanced
	local c: Ctx = ctx or {}
	local out: Advanced = {
		hidden = true,
		stats = {},
		modifiers = {},
		condition = nil,
		provenance = {},
		uses = {},
		collections = {},
		duplicates = 0,
		reasons = {},
		origin = nil,
	}
	local template = Items[item.id]
	if Identification.isUnidentified(item) or not template then
		return out
	end
	out.hidden = false
	out.stats = statLines(item, template)
	out.modifiers = modifierLines(item)
	if item.c then
		out.condition = ItemRules.conditionOf(item)
	end
	out.provenance = Provenance.lines(item)
	out.uses = ItemCard.usesOf(item.id)
	for _, collectionId in ItemCard.collectionsOf(item.id) do
		local collection = Collections.ById[collectionId]
		if collection and CollectionRules.isLive(item.id) then
			local key = CollectionRules.recordKey(item.id)
			table.insert(out.collections, {
				id = collectionId,
				name = collection.name,
				recorded = key ~= nil and c.grimoire ~= nil and c.grimoire[key] ~= nil,
			})
			out.origin = out.origin or REGION_NAMES[collection.region]
		end
	end
	if type(item.pv) == "table" and type(item.pv.p) == "string" then
		out.origin = out.origin or item.pv.p
	end
	local held = c.held and c.held[item.id] or 0
	out.duplicates = math.max(0, held - 1)
	out.reasons = ItemCard.reasons(item, c)
	return out
end

-- Equipment trade-offs beyond gear score (PX02-50): what changes when
-- `candidate` replaces `current` (nil = an empty slot). Lines are text keys.
function ItemCard.compare(current: any?, candidate: any): { Line }
	local lines: { Line } = {}
	local new = Items[candidate.id]
	if not new or Identification.isUnidentified(candidate) then
		return lines
	end
	local old = current and Items[current.id]
	local function delta(key: string, before: number, after: number)
		if before ~= after then
			table.insert(lines, {
				key = if after > before then `Loot.Compare.{key}Up` else `Loot.Compare.{key}Down`,
				args = { before = before, after = after, diff = math.abs(after - before) },
			})
		end
	end
	delta("Tier", if old then old.tier else 0, new.tier)
	delta(
		"Rarity",
		if current then rarityRank(ItemRules.rarityOf(current)) else 0,
		rarityRank(ItemRules.rarityOf(candidate))
	)
	if new.kind == "Armor" then
		delta("Plates", if old and old.plates then old.plates else 0, new.plates or 0)
	elseif new.kind == "Bag" then
		delta("Slots", if old and old.bagSlots then old.bagSlots else 0, new.bagSlots or 0)
	end
	delta("Enhancement", if current then current.e or 0 else 0, candidate.e or 0)
	local beforeTrait = current and ItemRules.traitOf(current)
	local afterTrait = ItemRules.traitOf(candidate)
	if beforeTrait ~= afterTrait then
		if beforeTrait and Traits[beforeTrait] then
			table.insert(lines, { key = "Loot.Compare.TraitLost", args = { trait = Traits[beforeTrait].description } })
		end
		if afterTrait and Traits[afterTrait] then
			table.insert(lines, { key = "Loot.Compare.TraitGained", args = { trait = Traits[afterTrait].description } })
		end
	end
	local beforeCurse = current and CurseRules.equipmentText(current, Items)
	local afterCurse = CurseRules.equipmentText(candidate, Items)
	if afterCurse and afterCurse ~= beforeCurse then
		table.insert(lines, { key = "Loot.Compare.CurseGained", args = { curse = afterCurse } })
	elseif beforeCurse and not afterCurse then
		table.insert(lines, { key = "Loot.Compare.CurseLost", args = { curse = beforeCurse } })
	end
	if candidate.bound and not (current and current.bound) then
		table.insert(lines, { key = "Loot.Compare.Bound" })
	end
	if #lines == 0 then
		table.insert(lines, { key = "Loot.Compare.Same" })
	end
	return lines
end

export type Filter = {
	text: string?,
	tier: number?,
	rarity: string?,
	kind: string?,
	purpose: string?,
	collection: ("Member" | "Missing")?, -- in an active collection / not yet recorded there
	favorites: boolean?,
}

-- Search + filters (PX02-54). An unidentified item matches only on what the
-- player may know (teaser name, rarity, tier, purpose Unknown).
function ItemCard.matches(item: any, filter: Filter, ctx: Ctx?): boolean
	local c: Ctx = ctx or {}
	local unknown = Identification.isUnidentified(item)
	local template = Items[item.id]
	if filter.tier and (item.tier or (template and template.tier)) ~= filter.tier then
		return false
	end
	if filter.rarity and ItemRules.rarityOf(item) ~= filter.rarity then
		return false
	end
	if filter.kind and (unknown or not template or template.kind ~= filter.kind) then
		return false
	end
	if filter.purpose and ItemCard.purposeOf(item) ~= filter.purpose then
		return false
	end
	if filter.favorites and not ((c.favorites and c.favorites[item.uid]) or item.fav) then
		return false
	end
	if filter.collection then
		if unknown then
			return false
		end
		local member = #ItemCard.collectionsOf(item.id) > 0 and CollectionRules.isLive(item.id)
		if not member then
			return false
		end
		if filter.collection == "Missing" then
			local key = CollectionRules.recordKey(item.id)
			if key and c.grimoire and c.grimoire[key] ~= nil then
				return false
			end
		end
	end
	if filter.text and filter.text ~= "" then
		local name = string.lower(Identification.name(item))
		if not string.find(name, string.lower(filter.text), 1, true) then
			return false
		end
	end
	return true
end

-- Why an irreversible action on this item deserves a confirmation (PX02-53,
-- PX04-51). Reversible actions (move, equip, pack) never ask (§19).
ItemCard.Irreversible = table.freeze({ Sell = true, Salvage = true, Study = true, Discard = true, Trade = true })

function ItemCard.warnings(item: any, action: string, ctx: Ctx?): { string }
	local c: Ctx = ctx or {}
	local out: { string } = {}
	if not ItemCard.Irreversible[action] then
		return out
	end
	if (c.favorites and c.favorites[item.uid]) or item.fav then
		table.insert(out, "Loot.Warn.Favorite")
	end
	if c.displayed and c.displayed[item.uid] then
		table.insert(out, "Loot.Warn.Displayed")
	end
	if c.questItems and c.questItems[item.id] then
		table.insert(out, "Loot.Warn.Quest")
	end
	if item.o == "intro" or type(item.pv) == "table" then
		table.insert(out, "Loot.Warn.Irreplaceable")
	end
	if not Identification.isUnidentified(item) then
		local value = ItemRules.sellPrice(item) or 0
		if
			value >= (c.valueWarn or ItemCard.ValueWarn)
			or rarityRank(ItemRules.rarityOf(item)) >= rarityRank(ItemCard.RarityWarn)
		then
			table.insert(out, "Loot.Warn.Valuable")
		end
	end
	return out
end

-- Why a BULK sale / salvage skips this item, beyond the 0.46 rules
-- (locked / bound / quest item: BulkQuote.protectedReason). nil = it may go.
function ItemCard.bulkProtected(item: any, ctx: Ctx?): string?
	local c: Ctx = ctx or {}
	if (c.favorites and c.favorites[item.uid]) or item.fav then
		return "favorite"
	elseif c.displayed and c.displayed[item.uid] then
		return "on display"
	elseif item.o == "intro" or type(item.pv) == "table" then
		return "irreplaceable"
	elseif c.questItems and c.questItems[item.id] then
		return "quest item"
	end
	return nil
end

-- Template id -> copies held across the given lists (duplicate clarity).
function ItemCard.heldCounts(lists: { { any } }): { [string]: number }
	local counts: { [string]: number } = {}
	for _, list in lists do
		for _, item in list do
			if type(item) == "table" and type(item.id) == "string" and not Identification.isUnidentified(item) then
				counts[item.id] = (counts[item.id] or 0) + 1
			end
		end
	end
	return counts
end

return table.freeze(ItemCard)
