--!strict
-- 0.48 founder amendment (Home lane): the card model of a recipe and of a
-- research project, for the crafting / research windows and the Home page.
-- Pure: display facts only, never a decision (CraftingService and
-- ResearchService still decide every request). A card says what it makes,
-- what it needs with have / need, which gates apply (with whether this
-- wizard meets them, when the client knows), how long it takes and its state:
--   Ready    every ingredient and known gate met (the server may still refuse
--            on a gate the client cannot see: shown as "checked when you craft")
--   Busy     a timed recipe whose facility is running another job
--   Missing  a gate is met but an ingredient or gold is short
--   Locked   a gate the client knows is not met (facility tier, station level,
--            research)
-- Text is returned as Strings keys + args; the client formats them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Crafting = require(Shared.Config.Crafting)
local Items = require(Shared.Config.Items) :: any
local Research = require(Shared.Config.Research)
local Spells = require(Shared.Config.Spells) :: any
local Quests047 = require(Shared.Config.Quests047) :: any
local JobRules = require(Shared.Util.JobRules)
local RecipeGates = require(Shared.Util.RecipeGates)
local SchoolStudy = require(Shared.Util.SchoolStudy)
local ResearchKnowledge = require(Shared.Util.ResearchKnowledge)
local DisplayNames = require(Shared.Util.DisplayNames)

export type Line = { key: string, args: { [string]: any } }
export type Need = { name: string, have: number, need: number, met: boolean, gold: boolean? }
export type Gate = { key: string, args: { [string]: any }, met: boolean? } -- nil = the server checks
export type State = "Ready" | "Busy" | "Missing" | "Locked"
export type Card = {
	id: string,
	title: string,
	count: number,
	tier: number,
	category: string,
	needs: { Need },
	gates: { Gate },
	seconds: number,
	state: State,
	tracked: boolean,
	reason: Line?, -- the first thing in the way, as a Strings key
}
export type Facts = {
	materials: { [string]: number },
	counts: { [string]: number }, -- stash template id -> count (RecipeIndex.counts)
	gold: number,
	facilityTier: number?, -- nil = unknown here (not at home)
	stationLevel: number?, -- level of this facility's building (nil = unknown)
	researchDone: { [string]: boolean }?, -- nil = unknown here
	busy: boolean, -- the facility is running a job
	tracked: { string },
}

local RecipeCards = {}

-- Output kinds grouped into the window's categories.
local CATEGORY: { [string]: string } = {
	Wand = "Gear",
	Armor = "Gear",
	Trinket = "Gear",
	Bag = "Gear",
	Broom = "Gear",
	Consumable = "Supplies",
	Tool = "Supplies",
	Key = "Supplies",
	Material = "Materials",
	Valuable = "Materials",
	Runestone = "Materials",
	Unlock = "Furniture",
}
RecipeCards.Categories = table.freeze({ "Gear", "Supplies", "Materials", "Furniture", "Other" })
RecipeCards.States = table.freeze({ "Ready", "Busy", "Missing", "Locked" })
local STATE_ORDER = { Ready = 1, Busy = 2, Missing = 3, Locked = 4 }

local function itemName(templateId: string): string
	local template = Items[templateId]
	return if template then template.displayName else DisplayNames.item(templateId)
end

function RecipeCards.category(recipe: Crafting.Recipe): string
	local template = Items[recipe.output]
	if template and string.find(recipe.output, "^Tome_") then
		return "Supplies"
	end
	return (template and CATEGORY[template.kind]) or "Other"
end

-- Every gate a recipe carries, as display lines; `met` where the client knows.
function RecipeCards.gates(recipe: Crafting.Recipe, facts: Facts): { Gate }
	local out: { Gate } = {}
	if recipe.workshopLevel and recipe.workshopLevel > 1 then
		table.insert(out, {
			key = "Ui.Home.Gate.StationLevel",
			args = {
				level = recipe.workshopLevel,
				station = Crafting.FacilityNames[recipe.where] or DisplayNames.words(recipe.where),
			},
			met = if facts.stationLevel then facts.stationLevel >= recipe.workshopLevel else nil,
		})
	end
	if recipe.facilityTier and recipe.facilityTier > 1 then
		table.insert(out, {
			key = "Ui.Home.Gate.FacilityTier",
			args = { tier = recipe.facilityTier },
			met = if facts.facilityTier then facts.facilityTier >= recipe.facilityTier else nil,
		})
	end
	if recipe.research then
		local def = Research.ById[recipe.research]
		table.insert(out, {
			key = "Ui.Home.Gate.Research",
			args = { name = if def then def.displayName else DisplayNames.words(recipe.research) },
			met = if facts.researchDone then facts.researchDone[recipe.research] == true else nil,
		})
	end
	if recipe.regionTier and SchoolStudy.proofTier(recipe.regionTier) > 1 then
		table.insert(out, {
			key = "Ui.Home.Gate.Region",
			args = { tier = SchoolStudy.proofTier(recipe.regionTier) },
		})
	end
	if recipe.boss then
		table.insert(out, { key = "Ui.Home.Gate.Boss", args = { boss = RecipeGates.bossName(recipe.boss) } })
	end
	if recipe.quest then
		local quest = Quests047.ById[recipe.quest]
		table.insert(out, {
			key = "Ui.Home.Gate.Quest",
			args = { quest = if quest then quest.title else DisplayNames.quest(recipe.quest) },
		})
	end
	local inscription = recipe.inscription
	if inscription then
		local starter = Spells[inscription.starter]
		table.insert(out, {
			key = "Ui.Home.Gate.Inscription",
			args = {
				spell = if starter then starter.displayName else DisplayNames.spell(inscription.starter),
				first = inscription.firstGold,
				known = inscription.knownGold,
			},
		})
	end
	return out
end

-- Have / need of every ingredient (materials, stash items, gold).
function RecipeCards.needs(recipe: Crafting.Recipe, facts: Facts): { Need }
	local out: { Need } = {}
	for material, count in recipe.materials do
		local have = facts.materials[material] or 0
		table.insert(out, { name = material, have = have, need = count, met = have >= count })
	end
	for templateId, count in (recipe.valuables or {}) :: { [string]: number } do
		local have = facts.counts[templateId] or 0
		table.insert(out, { name = itemName(templateId), have = have, need = count, met = have >= count })
	end
	table.sort(out, function(a, b)
		return a.name < b.name
	end)
	local gold = recipe.gold or 0
	if gold > 0 then
		table.insert(out, { name = "", have = facts.gold, need = gold, met = facts.gold >= gold, gold = true })
	end
	return out
end

function RecipeCards.recipe(id: string, facts: Facts): Card?
	local recipe = Crafting.Recipes[id]
	if not recipe or not Items[recipe.output] then
		return nil
	end
	local needs = RecipeCards.needs(recipe, facts)
	local gates = RecipeCards.gates(recipe, facts)
	local seconds = JobRules.craftSeconds(recipe)
	local state: State = "Ready"
	local reason: Line? = nil
	for _, gate in gates do
		if gate.met == false then
			state = "Locked"
			reason = { key = gate.key, args = gate.args }
			break
		end
	end
	if state == "Ready" and seconds > 0 and facts.busy then
		state = "Busy"
		reason = { key = "Ui.Home.Reason.Busy", args = {} }
	end
	if state == "Ready" then
		for _, need in needs do
			if not need.met then
				state = "Missing"
				reason = if need.gold
					then { key = "Ui.Home.Reason.Gold", args = { need = need.need - need.have } }
					else { key = "Ui.Home.Reason.Missing", args = { name = need.name, n = need.need - need.have } }
				break
			end
		end
	end
	local template = Items[recipe.output]
	return {
		id = id,
		title = template.displayName,
		count = recipe.count,
		tier = JobRules.recipeTier(recipe),
		category = RecipeCards.category(recipe),
		needs = needs,
		gates = gates,
		seconds = seconds,
		state = state,
		tracked = table.find(facts.tracked, id) ~= nil,
		reason = reason,
	}
end

-- Cards sorted for reading: state (Ready first), then tier, then name.
function RecipeCards.sort(cards: { Card })
	table.sort(cards, function(a, b)
		if a.state ~= b.state then
			return STATE_ORDER[a.state] < STATE_ORDER[b.state]
		end
		if a.tier ~= b.tier then
			return a.tier < b.tier
		end
		return a.title < b.title
	end)
end

-- How many cards are in each state (for the filter chips).
function RecipeCards.tally(cards: { Card }): { [string]: number }
	local out: { [string]: number } = { All = #cards, Tracked = 0 }
	for _, state in RecipeCards.States do
		out[state] = 0
	end
	for _, card in cards do
		out[card.state] += 1
		if card.tracked then
			out.Tracked += 1
		end
	end
	return out
end

-- Cards passing a filter: "All", a state, "Tracked" or a category ("Cat:Gear").
function RecipeCards.filter(cards: { Card }, filter: string): { Card }
	if filter == "All" then
		return cards
	end
	local out: { Card } = {}
	local category = string.match(filter, "^Cat:(%a+)$")
	for _, card in cards do
		local keep = if filter == "Tracked"
			then card.tracked
			elseif category then card.category == category
			else card.state == filter
		if keep then
			table.insert(out, card)
		end
	end
	return out
end

-- A page of a long list: items, page clamped to range, page count.
function RecipeCards.page<T>(list: { T }, page: number, perPage: number): ({ T }, number, number)
	local pages = math.max(1, math.ceil(#list / perPage))
	local index = math.clamp(page, 1, pages)
	local out: { T } = {}
	for i = (index - 1) * perPage + 1, math.min(#list, index * perPage) do
		table.insert(out, list[i])
	end
	return out, index, pages
end

---------------------------------------------------------------------------
-- Research
---------------------------------------------------------------------------

export type ResearchState = "Done" | "Active" | "Queued" | "Locked" | "Waiting" | "Ready" | "Missing"
export type ResearchCard = {
	id: string,
	title: string,
	tier: number,
	kind: string?, -- Strings key of a knowledge project's kind
	needs: { Need },
	seconds: number,
	remaining: number?, -- the running project's seconds left
	state: ResearchState,
	reason: Line?,
	waiting: string?, -- the server's own reason text (already player-facing)
	unlocks: { Line },
}
export type ResearchView = {
	done: { string },
	active: { id: string, endsAt: number }?,
	queue: { { id: string, seconds: number? } }?,
	queues: number?,
	waiting: { [string]: string }?,
}
export type ResearchFacts = {
	facilityTier: number,
	hasLibrary: boolean,
	gold: number,
	counts: { [string]: number },
	now: number,
}

local RESEARCH_ORDER = { Active = 1, Ready = 2, Queued = 3, Missing = 4, Waiting = 5, Locked = 6, Done = 7 }

-- Shop offers and recipes a research project opens, as display lines.
function RecipeCards.unlocksOf(def: Research.ResearchDef, offers: { any }?): { Line }
	local out: { Line } = {}
	if def.unlocksItem then
		table.insert(out, { key = "Ui.Home.Unlock.ShopItem", args = { name = itemName(def.unlocksItem) } })
	end
	local offerList: { any } = offers or {}
	for _, offer in offerList do
		if offer.research == def.id and offer.templateId ~= def.unlocksItem then
			table.insert(out, { key = "Ui.Home.Unlock.ShopItem", args = { name = itemName(offer.templateId) } })
		end
	end
	if def.unlocksSpellSlots then
		table.insert(out, { key = "Ui.Home.Unlock.Slots", args = { n = def.unlocksSpellSlots } })
	end
	local recipes = 0
	for _, recipe in Crafting.Recipes do
		if recipe.research == def.id then
			recipes += 1
		end
	end
	if recipes > 0 then
		table.insert(out, { key = "Ui.Home.Unlock.Recipes", args = { n = recipes } })
	end
	local kind = ResearchKnowledge.kindLabel(def)
	if kind ~= "" then
		table.insert(out, { key = kind, args = {} })
	end
	return out
end

function RecipeCards.research(
	def: Research.ResearchDef,
	view: ResearchView,
	facts: ResearchFacts,
	offers: { any }?
): ResearchCard
	local needs: { Need } = {}
	for _, req in def.valuables do
		local have = facts.counts[req.templateId] or 0
		table.insert(needs, { name = itemName(req.templateId), have = have, need = req.count, met = have >= req.count })
	end
	table.insert(needs, { name = "", have = facts.gold, need = def.gold, met = facts.gold >= def.gold, gold = true })
	local queued = false
	local queue: { { id: string, seconds: number? } } = view.queue or {}
	for _, entry in queue do
		if entry.id == def.id then
			queued = true
		end
	end
	local state: ResearchState
	local reason: Line? = nil
	local remaining: number? = nil
	local waiting = view.waiting and view.waiting[def.id]
	if table.find(view.done, def.id) then
		state = "Done"
	elseif view.active and view.active.id == def.id then
		state = "Active"
		remaining = math.max(0, view.active.endsAt - facts.now)
	elseif queued then
		state = "Queued"
	elseif not facts.hasLibrary then
		state = "Locked"
		reason = { key = "Ui.Home.Reason.NeedLibrary", args = {} }
	elseif facts.facilityTier < def.minHouseTier then
		state = "Locked"
		reason = { key = "Ui.Home.Gate.FacilityTier", args = { tier = def.minHouseTier } }
	elseif waiting then
		state = "Waiting"
	else
		state = "Ready"
		for _, need in needs do
			if not need.met then
				state = "Missing"
				reason = if need.gold
					then { key = "Ui.Home.Reason.Gold", args = { need = need.need - need.have } }
					else { key = "Ui.Home.Reason.Missing", args = { name = need.name, n = need.need - need.have } }
				break
			end
		end
	end
	local kind = ResearchKnowledge.kindLabel(def)
	return {
		id = def.id,
		title = def.displayName,
		tier = def.minHouseTier,
		kind = if kind ~= "" then kind else nil,
		needs = needs,
		seconds = def.seconds,
		remaining = remaining,
		state = state,
		reason = reason,
		waiting = waiting,
		unlocks = RecipeCards.unlocksOf(def, offers),
	}
end

function RecipeCards.sortResearch(cards: { ResearchCard })
	table.sort(cards, function(a, b)
		if a.state ~= b.state then
			return RESEARCH_ORDER[a.state] < RESEARCH_ORDER[b.state]
		end
		if a.tier ~= b.tier then
			return a.tier < b.tier
		end
		return a.title < b.title
	end)
end

return table.freeze(RecipeCards)
