--!strict
-- 0.48 WP02 personal ambitions (PX01-27, PX02-20..26; Bible §20). Pure:
-- AdventureGuideService builds the View from the owners' facts and resolves
-- each saved pin ("<Kind>:<id>", Experience.Guide.Pins) into
--   * a milestone breakdown along the REAL prerequisite chain (steps, done),
--   * a legitimate acquisition roadmap that respects spoilers: only public
--     sources (shops, public study, home research, recipes the player knows,
--     ordinary expeditions of a public tier). An item nobody showed the player
--     (no shop, no known recipe, not in their Grimoire) can't be pinned, and a
--     loot source is never more precise than "expeditions in <region>",
--   * the ordinary activity that moves it forward (Config/Activities key),
-- and the preview catalogue (aspirational previews, PX02-23): names, tiers
-- and the public route only, never hidden stats (C-PROJ).
-- New reward, currency or progression: none. Completion is the owners' fact.

local Shared = script.Parent.Parent
local Activities = require(Shared.Config.Activities)
local Spells = require(Shared.Config.Spells)
local Items = require(Shared.Config.Items)
local Shops = require(Shared.Config.Shops)
local Crafting = require(Shared.Config.Crafting)
local Regions = require(Shared.Config.Regions)
local Research = require(Shared.Config.Research)
local Buildings = require(Shared.Config.Buildings)
local Grimoire = require(Shared.Config.Grimoire)
local Rooms = require(Shared.Config.PropertyRooms047)
local SchoolStudyConfig = require(Shared.Config.SchoolStudy)
local SchoolStudy = require(script.Parent.SchoolStudy)
local GrimoireRules = require(script.Parent.GrimoireRules)
local RecipeGates = require(script.Parent.RecipeGates)
local HouseBonuses = require(script.Parent.HouseBonuses)
local ReleaseGates = require(script.Parent.ReleaseGates)
local FeatureFlags = require(script.Parent.FeatureFlags)
local GuideRules = require(script.Parent.GuideRules)

local GuideGoals = {}

export type View = {
	learned: { [string]: boolean },
	level: number,
	starterDue: boolean,
	owned: { [string]: boolean }, -- template ids in stash / equipped
	grimoire: { [string]: boolean }, -- Grimoire entries (false = Discovered, true = Catalogued)
	houseTier: number,
	buildings: any, -- House.Buildings (PropertyRooms.isOpen)
	study: SchoolStudy.View,
	recipe: RecipeGates.Facts,
}
export type Step = { text: string, args: { [string]: any }?, done: boolean }
export type Goal = {
	key: string,
	kind: string,
	id: string,
	name: string,
	tier: number?,
	state: "active" | "done" | "expired",
	reason: string?, -- GuideRules reason enum when expired
	steps: { Step },
	next: string?, -- Config/Activities key that moves it forward
}

local function regionName(tier: number): string
	for _, region in Regions.List do
		if region.tier == tier then
			return region.displayName
		end
	end
	return Regions.List[1].displayName
end

local function tierActivity(tier: number?): string
	local list = Activities.TierExpedition
	return list[math.clamp(tier or 1, 1, #list)]
end

local function step(text: string, done: boolean, args: { [string]: any }?): Step
	return { text = text, args = args, done = done }
end

-- The first not-done step's activity, from parallel lists.
local function nextOf(steps: { Step }, nexts: { string | false }): string?
	for index, s in steps do
		if not s.done then
			local key = nexts[index]
			return if type(key) == "string" then key else nil
		end
	end
	return nil
end

local function expired(key: string, kind: string, id: string, reason: string): Goal
	return { key = key, kind = kind, id = id, name = id, state = "expired", reason = reason, steps = {} }
end

local function finish(goal: Goal): Goal
	if goal.state ~= "expired" then
		local all = #goal.steps > 0
		for _, s in goal.steps do
			all = all and s.done
		end
		if all then
			goal.state = "done"
			goal.next = nil
		end
	end
	return goal
end

---------------------------------------------------------------------------
-- Spells
---------------------------------------------------------------------------

local starterOf: { [string]: string } = {}
for _, school in SchoolStudyConfig.Schools do
	starterOf[school.starter] = school.id
end

local function tavernTome(spellId: string): boolean
	for _, offer in Shops.Tavern do
		local template = Items[offer.templateId]
		if template and template.kind == "Spell" and template.spellId == spellId and ReleaseGates.offerLive(offer) then
			return true
		end
	end
	return false
end

local function spellGoal(key: string, id: string, view: View): Goal
	local spell = (Spells :: any)[id]
	if not spell or spell.source == "Issued" or not ReleaseGates.spellLive(id) then
		return expired(key, "Spell", id, "Unavailable")
	end
	local goal: Goal = {
		key = key,
		kind = "Spell",
		id = id,
		name = spell.displayName,
		tier = spell.tier,
		state = "active",
		steps = {},
	}
	if view.learned[id] then
		goal.steps = { step("Guide.Step.Learned", true) }
		return finish(goal)
	end
	local nexts: { string | false } = {}
	local function add(s: Step, nextKey: string | false)
		table.insert(goal.steps, s)
		table.insert(nexts, nextKey)
	end
	local quote = SchoolStudy.quote(id)
	if view.starterDue and starterOf[id] then
		-- the free School Starter teaches it at once (FA-0.47-16 flag owner-side)
		add(step("Guide.Step.ChooseSchool", false, { school = starterOf[id] }), "School.Starter")
	elseif quote and quote.tier > SchoolStudyConfig.PublicMaxTier then
		add(step("Guide.Step.OwnHouse", view.houseTier > 0), "Home.Visit")
		add(step("Guide.Step.ResearchHome", false), "Home.Research")
	elseif quote then
		local why = SchoolStudy.check(view.study, id)
		local level = SchoolStudy.lessonLevel(quote.tier)
		local proof = SchoolStudy.proofTier(quote.tier)
		add(step("Guide.Step.KnowSchool", why ~= "School", { school = quote.school }), false)
		add(step("Guide.Step.Level", view.level >= level, { level = level }), tierActivity(1))
		if proof > 0 then
			add(
				step("Guide.Step.Proof", view.study.proven >= proof, { region = regionName(proof) }),
				tierActivity(proof)
			)
		end
		add(step("Guide.Step.Study", false), "School.Study")
	elseif spell.source == "Loot" and view.grimoire[`Spell_{id}`] == nil and view.grimoire[`Spell:{id}`] == nil then
		return expired(key, "Spell", id, "Unknown") -- spoiler-safe: an unseen loot-only spell
	elseif spell.source == "Buy" and tavernTome(id) then
		add(step("Guide.Step.BuyTavern", false), false)
		add(step("Guide.Step.LearnTome", false), false)
	else
		-- found as a tome on expeditions: never more precise than the region
		add(step("Guide.Step.FindTier", false, { region = regionName(spell.tier or 1) }), tierActivity(spell.tier))
		add(step("Guide.Step.LearnTome", false), false)
	end
	goal.next = nextOf(goal.steps, nexts)
	return finish(goal)
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------

local function homeOffer(id: string): Shops.Offer?
	for _, offer in Shops.Home do
		if offer.templateId == id and ReleaseGates.offerLive(offer) then
			return offer
		end
	end
	return nil
end

local function tavernOffer(id: string): boolean
	for _, offer in Shops.listFor("Tavern", FeatureFlags.isEnabled(Shops.VendorFlag)) do
		if offer.templateId == id and ReleaseGates.offerLive(offer) then
			return true
		end
	end
	return false
end

-- A live recipe the player knows (never a hidden research recipe).
local function knownRecipe(id: string, view: View): (string?, any)
	local bestId, best = nil, nil
	for recipeId, recipe in Crafting.Recipes :: any do
		if
			recipe.output == id
			and ReleaseGates.recipeLive(recipeId, recipe)
			and RecipeGates.known(recipe, view.recipe)
			and (bestId == nil or recipeId < bestId)
		then
			bestId, best = recipeId, recipe
		end
	end
	return bestId, best
end

local HOME_BENCH = { Workshop = true, Cauldron = true }

local function itemPublic(id: string, view: View): boolean
	return tavernOffer(id) or homeOffer(id) ~= nil or knownRecipe(id, view) ~= nil or view.grimoire[id] ~= nil
end

local function itemGoal(key: string, id: string, view: View): Goal
	local template = (Items :: any)[id]
	if
		not template
		or template.sourcePending
		or template.kind == "Quest"
		or template.issued
		or not ReleaseGates.itemLive(id)
	then
		return expired(key, "Item", id, "Unavailable")
	end
	if not view.owned[id] and not itemPublic(id, view) then
		return expired(key, "Item", id, "Unknown") -- spoiler-safe: nothing public about it yet
	end
	local goal: Goal = {
		key = key,
		kind = "Item",
		id = id,
		name = template.displayName,
		tier = template.tier,
		state = "active",
		steps = {},
	}
	if view.owned[id] then
		goal.steps = { step("Guide.Step.Owned", true) }
		return finish(goal)
	end
	local nexts: { string | false } = {}
	local function add(s: Step, nextKey: string | false)
		table.insert(goal.steps, s)
		table.insert(nexts, nextKey)
	end
	local offer = homeOffer(id)
	local recipeId, recipe = knownRecipe(id, view)
	if tavernOffer(id) then
		add(step("Guide.Step.BuyTavern", false), false)
	elseif offer then
		add(step("Guide.Step.OwnHouse", view.houseTier > 0), "Home.Visit")
		if offer.houseTier and offer.houseTier > 1 then
			add(
				step("Guide.Step.HouseTier", view.houseTier >= offer.houseTier, { tier = offer.houseTier }),
				"Home.Visit"
			)
		end
		if offer.research then
			local def = Research.ById[offer.research]
			add(
				step(
					"Guide.Step.ResearchNamed",
					view.recipe.researchDone[offer.research] == true,
					{ name = if def then def.displayName else offer.research }
				),
				"Home.Research"
			)
		end
		add(step("Guide.Step.BuyHome", false), false)
	elseif recipeId and recipe then
		if HOME_BENCH[recipe.where] then
			add(step("Guide.Step.OwnHouse", view.houseTier > 0), "Home.Visit")
		end
		local blockedKey, blockedArgs = RecipeGates.blocked(recipe, view.recipe)
		if blockedKey then
			add(step(blockedKey, false, blockedArgs), tierActivity(recipe.regionTier))
		end
		add(step("Guide.Step.Craft", false, { where = recipe.where }), false)
	else
		add(
			step("Guide.Step.FindTier", false, { region = regionName(template.tier or 1) }),
			tierActivity(template.tier)
		)
	end
	goal.next = nextOf(goal.steps, nexts)
	return finish(goal)
end

---------------------------------------------------------------------------
-- Rooms (0.47 F home rooms, Housing047) and collections (Grimoire chapters)
---------------------------------------------------------------------------

local function roomGoal(key: string, id: string, view: View): Goal
	local room = Rooms.ById[id]
	if not room or not FeatureFlags.isEnabled("Housing047") then
		return expired(key, "Room", id, "Unavailable")
	end
	local goal: Goal = { key = key, kind = "Room", id = id, name = room.name, state = "active", steps = {} }
	local nexts: { string | false } = {}
	local function add(s: Step, nextKey: string | false)
		table.insert(goal.steps, s)
		table.insert(nexts, nextKey)
	end
	add(step("Guide.Step.OwnHouse", view.houseTier > 0), "Home.Visit")
	if room.minHouseTier > 1 then
		add(
			step("Guide.Step.HouseTier", view.houseTier >= room.minHouseTier, { tier = room.minHouseTier }),
			"Home.Visit"
		)
	end
	if room.building then
		local building = Buildings.ById[room.building]
		local built = HouseBonuses.level(view.buildings, room.building) > 0
		add(
			step("Guide.Step.Build", built, { building = if building then building.displayName else room.building }),
			"Home.Visit"
		)
	end
	goal.next = nextOf(goal.steps, nexts)
	return finish(goal)
end

local function collectionGoal(key: string, id: string, view: View): Goal
	local chapter = (Grimoire.ById :: any)[id]
	if not chapter then
		return expired(key, "Collection", id, "Unavailable")
	end
	local progress = GrimoireRules.progress(view.grimoire, chapter)
	local goal: Goal =
		{ key = key, kind = "Collection", id = id, name = chapter.displayName, state = "active", steps = {} }
	for _, milestone in Grimoire.Milestones do
		table.insert(goal.steps, step("Guide.Step.Milestone", progress.pct >= milestone.pct, { pct = milestone.pct }))
	end
	goal.next = Activities.ChapterActivity[id]
	return finish(goal)
end

local function activityGoal(key: string, id: string, rows: { Activities.Activity }): Goal
	for _, row in GuideRules.candidates(rows) do
		if row.key == id then
			return {
				key = key,
				kind = "Activity",
				id = id,
				name = id,
				state = "active",
				steps = { step("Guide.Step.Activity", false) },
				next = id,
			}
		end
	end
	return expired(key, "Activity", id, "Expired")
end

-- Resolves a saved pin. An unknown, retired or gated target is "expired"
-- with the actual reason (the pin is kept until the player removes it).
function GuideGoals.resolve(key: string, view: View, rows: { Activities.Activity }): Goal
	local kind, id = GuideRules.parseGoal(key)
	if not kind or not id then
		return expired(key, "Unknown", key, "Unknown")
	end
	if kind == "Spell" then
		return spellGoal(key, id, view)
	elseif kind == "Item" then
		return itemGoal(key, id, view)
	elseif kind == "Room" then
		return roomGoal(key, id, view)
	elseif kind == "Collection" then
		return collectionGoal(key, id, view)
	end
	return activityGoal(key, id, rows)
end

export type Preview = { key: string, name: string, tier: number?, state: string }

local function sortPreviews(list: { Preview }): { Preview }
	table.sort(list, function(a, b)
		if (a.tier or 0) ~= (b.tier or 0) then
			return (a.tier or 0) < (b.tier or 0)
		end
		return a.key < b.key
	end)
	return list
end

-- Aspirational previews of one kind (PX02-23): only what may be shown.
function GuideGoals.catalog(kind: string, view: View, limit: number): { Preview }
	local out: { Preview } = {}
	local function add(key: string, rows: { Activities.Activity })
		local goal = GuideGoals.resolve(key, view, rows)
		if goal.state ~= "expired" then
			table.insert(out, { key = key, name = goal.name, tier = goal.tier, state = goal.state :: string })
		end
	end
	if kind == "Spell" then
		for id in Spells :: any do
			add(`Spell:{id}`, {})
		end
	elseif kind == "Item" then
		local seen: { [string]: boolean } = {}
		local function consider(id: string)
			if not seen[id] then
				seen[id] = true
				add(`Item:{id}`, {})
			end
		end
		for _, offer in Shops.listFor("Tavern", FeatureFlags.isEnabled(Shops.VendorFlag)) do
			consider(offer.templateId)
		end
		for _, offer in Shops.Home do
			consider(offer.templateId)
		end
		for _, recipe in Crafting.Recipes :: any do
			consider(recipe.output)
		end
	elseif kind == "Room" then
		for _, room in Rooms.List do
			add(`Room:{room.id}`, {})
		end
	elseif kind == "Collection" then
		for _, chapter in Grimoire.Chapters do
			add(`Collection:{chapter.id}`, {})
		end
	end
	sortPreviews(out)
	while #out > limit do
		table.remove(out)
	end
	return out
end

return table.freeze(GuideGoals)
