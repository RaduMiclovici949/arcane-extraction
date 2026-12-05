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
--
-- 0.48 guidance pass (founder: "percentage milestones alone are
-- insufficient"): every goal also says
--   how       one short line: how this kind of goal progresses
--   progress  numbers (have / need), never a bare percentage
--   counts    Collection: entries per state (catalogued / discovered / not found)
--   targets   Collection: a few next entries that may be shown, with where they
--             are found (spoiler rules: an unsolved secret is never named, an
--             unseen item only when a shop / known recipe shows it, a creature
--             only in a region the player can enter, a boss only once seen)
--   reward    what reaching it (or the next milestone) gives
--   nav       the book page that shows it ({ destination, section }, Util/Nav)
-- and each step may carry `at`: the known public stops where it is done
-- (Config/Activities stops; the first in this place wins, GuideRules.stopIn).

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
local Achievements = require(Shared.Config.Achievements)
local Bestiary047 = require(Shared.Config.Bestiary047)
local Wildlife047 = require(Shared.Config.Wildlife047)
local Guards = require(Shared.Config.Guards)
local Quests = require(Shared.Config.Quests)
local Quests047 = require(Shared.Config.Quests047)
local Research047 = require(Shared.Config.Research047)
local Exploration047 = require(Shared.Config.Exploration047)
local Events = require(Shared.Config.Events)
local Secrets = require(Shared.Config.Secrets)
local Cosmetics = require(Shared.Config.Cosmetics)
local Progression03 = require(Shared.Config.Progression03)
local SchoolStudy = require(script.Parent.SchoolStudy)
local GrimoireRules = require(script.Parent.GrimoireRules)
local RecipeGates = require(script.Parent.RecipeGates)
local HouseBonuses = require(script.Parent.HouseBonuses)
local ReleaseGates = require(script.Parent.ReleaseGates)
local FeatureFlags = require(script.Parent.FeatureFlags)
local GuideRules = require(script.Parent.GuideRules)
local ItemRules = require(script.Parent.ItemRules)
local StatNames = require(script.Parent.StatNames)
local Text = require(script.Parent.Text)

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
	stats: { [string]: number }?, -- feat stat values (GrimoireRules.statValue), Feats targets
	mastery: { [string]: number }?, -- spell id -> mastery XP, Spell Mastery targets
}
export type Step = { text: string, args: { [string]: any }?, done: boolean, at: { Activities.Stop }? }
export type Nav = { destination: string, section: string? }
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
	how: Step?,
	progress: { have: number, need: number, label: string }?,
	counts: Step?,
	targets: { Step }?,
	reward: Step?,
	nav: Nav?,
}

-- Known public stops (Config/Activities.GuideStations): the first one in the
-- player's place wins; from the other hub the road there is the next stop.
local function stops(place: string, id: string, other: string): { Activities.Stop }
	return {
		{ place = place, kind = "Station", id = id },
		{ place = other, kind = "Station", id = if place == "Tavern" then "TravelTavern" else "TravelNeighborhood" },
	}
end
local AT = table.freeze({
	SchoolArchive = stops("Tavern", "SchoolArchive", "Neighborhood"),
	Shop = stops("Tavern", "Shop", "Neighborhood"),
	Workbench = stops("Tavern", "Workbench", "Neighborhood"),
	HomeShop = stops("Neighborhood", "HomeShop", "Tavern"),
	Library = stops("Neighborhood", "Library", "Tavern"),
	Workshop = stops("Neighborhood", "Workshop", "Tavern"),
	Cauldron = stops("Neighborhood", "Cauldron", "Tavern"),
	Home = {
		{ place = "Neighborhood", kind = "Here", id = "Home" },
		{ place = "Tavern", kind = "Station", id = "TravelNeighborhood" },
	} :: { Activities.Stop },
	CommunityHall = {
		{ place = "Neighborhood", kind = "Here", id = "CommunityHall" },
		{ place = "Tavern", kind = "Station", id = "TravelNeighborhood" },
	} :: { Activities.Stop },
})
-- Crafting.Recipes `where` -> its bench
local BENCH: { [string]: string } = { Tavern = "Workbench", Workshop = "Workshop", Cauldron = "Cauldron" }

local GRIMOIRE_NAV: Nav = table.freeze({ destination = "World", section = "Grimoire" })
local MAX_TARGETS = 3 -- [DEFAULT] (0.48 autonomous design) next entries shown per collection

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

local function step(text: string, done: boolean, args: { [string]: any }?, at: { Activities.Stop }?): Step
	return { text = text, args = args, done = done, at = at }
end

local function line(text: string, args: { [string]: any }?): Step
	return { text = text, args = args, done = false }
end

-- Steps done / steps, as numbers (Spell / Item / Room).
local function stepProgress(goal: Goal)
	local done = 0
	for _, s in goal.steps do
		if s.done then
			done += 1
		end
	end
	goal.progress = { have = done, need = #goal.steps, label = Text.get("Guide.Progress.Steps") }
end

local function regionByTier(tier: number): any
	for _, region in Regions.List do
		if region.tier == tier then
			return region
		end
	end
	return Regions.List[1]
end

-- A region the player may enter now (level + release flag); spoiler-safe
-- targets only point there.
local function regionOpen(region: any, view: View): boolean
	return region ~= nil
		and view.level >= region.minLevel
		and (region.flag == nil or FeatureFlags.isEnabled(region.flag))
end

-- "H.D09" -> the Hollowmere region record.
local function regionOfDistrict(district: string?): any
	local id = if type(district) == "string" then string.match(district, "^(%a+)%.") else nil
	return if id then Regions.ById[id] else nil
end

-- The highest region tier the player may enter now (at least 1).
local function reachableTier(view: View): number
	local tier = 1
	for _, region in Regions.List do
		if regionOpen(region, view) and region.tier > tier then
			tier = region.tier
		end
	end
	return tier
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
	goal.nav = { destination = "Spells", section = "Spellbook" }
	goal.reward = line("Guide.Gain.Spell", { tier = spell.tier or 1, school = spell.element or "Arcane" })
	if view.learned[id] then
		goal.steps = { step("Guide.Step.Learned", true) }
		goal.how = line("Guide.How.Spell.Known")
		stepProgress(goal)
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
		goal.how = line("Guide.How.Spell.Starter")
		add(step("Guide.Step.ChooseSchool", false, { school = starterOf[id] }, AT.SchoolArchive), "School.Starter")
	elseif quote and quote.tier > SchoolStudyConfig.PublicMaxTier then
		goal.how = line("Guide.How.Spell.Research")
		add(step("Guide.Step.OwnHouse", view.houseTier > 0), "Home.Visit")
		add(step("Guide.Step.ResearchHome", false, nil, AT.Library), "Home.Research")
	elseif quote then
		goal.how = line("Guide.How.Spell.Study")
		local why = SchoolStudy.check(view.study, id)
		local level = SchoolStudy.lessonLevel(quote.tier)
		local proof = SchoolStudy.proofTier(quote.tier)
		add(step("Guide.Step.KnowSchool", why ~= "School", { school = quote.school }, AT.SchoolArchive), false)
		add(step("Guide.Step.Level", view.level >= level, { level = level }), tierActivity(1))
		if proof > 0 then
			add(
				step("Guide.Step.Proof", view.study.proven >= proof, { region = regionName(proof) }),
				tierActivity(proof)
			)
		end
		add(step("Guide.Step.Study", false, nil, AT.SchoolArchive), "School.Study")
	elseif spell.source == "Loot" and view.grimoire[`Spell_{id}`] == nil and view.grimoire[`Spell:{id}`] == nil then
		return expired(key, "Spell", id, "Unknown") -- spoiler-safe: an unseen loot-only spell
	elseif spell.source == "Buy" and tavernTome(id) then
		goal.how = line("Guide.How.Spell.Buy")
		add(step("Guide.Step.BuyTavern", false, nil, AT.Shop), false)
		add(step("Guide.Step.LearnTome", false), false)
	else
		-- found as a tome on expeditions: never more precise than the region
		goal.how = line("Guide.How.Spell.Find")
		add(step("Guide.Step.FindTier", false, { region = regionName(spell.tier or 1) }), tierActivity(spell.tier))
		add(step("Guide.Step.LearnTome", false), false)
	end
	goal.next = nextOf(goal.steps, nexts)
	stepProgress(goal)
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

-- A live recipe the player knows (never a hidden research recipe); a home /
-- Tavern bench first, then the lowest id (deterministic).
local function knownRecipe(id: string, view: View): (string?, any)
	local bestId, best = nil, nil
	for recipeId, recipe in Crafting.Recipes :: any do
		if
			recipe.output == id
			and ReleaseGates.recipeLive(recipeId, recipe)
			and RecipeGates.known(recipe, view.recipe)
		then
			local onBench = BENCH[recipe.where] ~= nil
			local bestOnBench = best ~= nil and BENCH[best.where] ~= nil
			if bestId == nil or (onBench and not bestOnBench) or (onBench == bestOnBench and recipeId < bestId) then
				bestId, best = recipeId, recipe
			end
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
	goal.reward = line(
		"Guide.Gain.Item",
		{ rarity = ItemRules.rarityOf(template), kind = template.kind, tier = template.tier or 1 }
	)
	if view.owned[id] then
		goal.steps = { step("Guide.Step.Owned", true) }
		goal.how = line("Guide.How.Item.Owned")
		goal.nav = { destination = "Items", section = "Storage" }
		stepProgress(goal)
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
		goal.how = line("Guide.How.Item.Tavern")
		add(step("Guide.Step.BuyTavern", false, nil, AT.Shop), false)
	elseif offer then
		goal.how = line("Guide.How.Item.Home")
		add(step("Guide.Step.OwnHouse", view.houseTier > 0), "Home.Visit")
		if offer.houseTier and offer.houseTier > 1 then
			add(
				step("Guide.Step.HouseTier", view.houseTier >= offer.houseTier, { tier = offer.houseTier }, AT.Home),
				"Home.Visit"
			)
		end
		if offer.research then
			local def = Research.ById[offer.research]
			add(
				step(
					"Guide.Step.ResearchNamed",
					view.recipe.researchDone[offer.research] == true,
					{ name = if def then def.displayName else offer.research },
					AT.Library
				),
				"Home.Research"
			)
		end
		add(step("Guide.Step.BuyHome", false, nil, AT.HomeShop), false)
	elseif recipeId and recipe then
		local bench = BENCH[recipe.where]
		local facility = (Crafting.FacilityNames :: any)[recipe.where]
		local where = if bench
			then Text.get(`Guide.Dest.Station.{bench}`)
			else Text.format("Guide.Dest.Facility", { name = facility or recipe.where })
		goal.how = line("Guide.How.Item.Craft", { where = where })
		if HOME_BENCH[recipe.where] then
			add(step("Guide.Step.OwnHouse", view.houseTier > 0), "Home.Visit")
		end
		local blockedKey, blockedArgs = RecipeGates.blocked(recipe, view.recipe)
		if blockedKey then
			add(step(blockedKey, false, blockedArgs), tierActivity(recipe.regionTier))
		end
		-- a Community Hall regional bench when it is not a home / Tavern bench
		local at = if bench then (AT :: any)[bench] else AT.CommunityHall
		add(step("Guide.Step.Craft", false, { where = where }, at), false)
	else
		goal.how = line("Guide.How.Item.Find", { region = regionName(template.tier or 1) })
		add(
			step("Guide.Step.FindTier", false, { region = regionName(template.tier or 1) }),
			tierActivity(template.tier)
		)
	end
	goal.next = nextOf(goal.steps, nexts)
	stepProgress(goal)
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
	goal.how = line("Guide.How.Room")
	goal.reward = line("Guide.Gain.Room", { name = room.name })
	goal.nav = { destination = "World", section = "Home" }
	local nexts: { string | false } = {}
	local function add(s: Step, nextKey: string | false)
		table.insert(goal.steps, s)
		table.insert(nexts, nextKey)
	end
	add(step("Guide.Step.OwnHouse", view.houseTier > 0), "Home.Visit")
	if room.minHouseTier > 1 then
		add(
			step("Guide.Step.HouseTier", view.houseTier >= room.minHouseTier, { tier = room.minHouseTier }, AT.Home),
			"Home.Visit"
		)
	end
	if room.building then
		local building = Buildings.ById[room.building]
		local built = HouseBonuses.level(view.buildings, room.building) > 0
		add(
			step(
				"Guide.Step.Build",
				built,
				{ building = if building then building.displayName else room.name },
				AT.Home
			),
			"Home.Visit"
		)
	end
	goal.next = nextOf(goal.steps, nexts)
	stepProgress(goal)
	return finish(goal)
end

---------------------------------------------------------------------------
-- Collections: how a chapter works, counts, the next entries, rewards
---------------------------------------------------------------------------

local function cosmeticName(id: string, fallback: string): string
	local def = (Cosmetics :: any)[id]
	return if def and type(def.displayName) == "string" then def.displayName else fallback
end

-- What one milestone grants, in words (Config/Grimoire.Milestones).
local function milestoneReward(chapter: any, milestone: any, level: number): string
	local parts: { string } = {}
	if milestone.gold then
		table.insert(parts, Text.format("Guide.Milestone.Gold", { gold = GrimoireRules.goldFor(level) }))
	end
	if milestone.emblem then
		table.insert(parts, Text.format("Guide.Milestone.Emblem", { chapter = chapter.displayName }))
	end
	if milestone.cosmetic then
		table.insert(
			parts,
			Text.format("Guide.Milestone.Cosmetic", { name = cosmeticName(chapter.cosmetic, chapter.displayName) })
		)
	end
	if milestone.title then
		table.insert(
			parts,
			Text.format("Guide.Milestone.Title", { name = cosmeticName(chapter.title, chapter.displayName) })
		)
	end
	if milestone.trophy then
		table.insert(parts, Text.get("Guide.Milestone.Trophy"))
	end
	return table.concat(parts, ", ")
end

-- Entries needed for a milestone: pct is floored, so catalogued * 100 >= pct * total.
local function milestoneNeed(total: number, pct: number): number
	return (total * pct + 99) // 100
end

-- Targets: entries the player has already met first (closest to cataloguing),
-- then new ones that may be shown; `summary` lines are never capped.
type Targets = { seen: { Step }, fresh: { Step }, summary: { Step }, tier: number? }

local function newTargets(): Targets
	return { seen = {}, fresh = {}, summary = {}, tier = nil }
end

local function entryId(key: string): (string, string)
	local prefix, id = string.match(key, "^(%a+):(.+)$")
	if prefix and id then
		return prefix, id
	end
	return "Item", key
end

-- Name, where (readable), region record and kind of a Bestiary subject.
local function creature(id: string): (string, string, any, string)
	local journal = Bestiary047.ByKey[`Enemy:{id}`] or Bestiary047.BySubject[id]
	if journal then
		local region = regionOfDistrict(journal.district)
		local where = if region then `{journal.habitat}, {region.displayName}` else journal.habitat
		return journal.name, where, region, journal.kind
	end
	local wild = Wildlife047.ById[id]
	if wild then
		local region = Regions.ById[wild.region]
		local where = if region then `{wild.habitatName}, {region.displayName}` else wild.habitatName
		return wild.name, where, region, "wildlife"
	end
	local guard = (Guards :: any)[id]
	local region = regionByTier(tonumber(string.match(id, "^ConstableT(%d)$")) or 1)
	local where = region.displayName
	local habitat = Grimoire.Habitats[id]
	if habitat then
		local short = string.gsub(habitat, "%.$", "")
		where = `{string.lower(string.sub(short, 1, 1))}{string.sub(short, 2)}, {region.displayName}`
	end
	local words = string.gsub(id, "(%l)(%u)", "%1 %2")
	return if guard then guard.displayName else words, where, region, "enemy"
end

local function bestiaryTargets(live: { string }, view: View, t: Targets)
	local fresh: { { tier: number, step: Step } } = {}
	for _, key in live do
		local state = view.grimoire[key]
		if state ~= true then
			local _, id = entryId(key)
			local name, where, region, kind = creature(id)
			if state == false then
				table.insert(t.seen, line("Guide.Target.Enemy.Seen", { name = name, where = where }))
				t.tier = t.tier or (region and region.tier)
			elseif kind ~= "boss" and regionOpen(region, view) then
				local text = if kind == "wildlife" then "Guide.Target.Wildlife" else "Guide.Target.Enemy.New"
				table.insert(fresh, { tier = region.tier, step = line(text, { name = name, where = where }) })
			end
		end
	end
	table.sort(fresh, function(a, b)
		return a.tier < b.tier
	end)
	for _, row in fresh do
		table.insert(t.fresh, row.step)
	end
	if not t.tier and fresh[1] then
		t.tier = fresh[1].tier
	end
end

local function openRegionNames(view: View): string
	local names: { string } = {}
	for _, region in Regions.List do
		if regionOpen(region, view) then
			table.insert(names, region.displayName)
		end
	end
	return table.concat(names, ", ")
end

-- Arcana / Artifacts / Armory. An unseen item is named only when a shop or a
-- recipe the player knows shows it; the rest is one count per open region.
local function itemTargets(live: { string }, view: View, t: Targets)
	local sold: { [string]: string } = {}
	for _, offer in Shops.listFor("Tavern", FeatureFlags.isEnabled(Shops.VendorFlag)) do
		if ReleaseGates.offerLive(offer) then
			sold[offer.templateId] = Text.get("Guide.Dest.Station.Shop")
		end
	end
	for _, offer in Shops.Home do
		if ReleaseGates.offerLive(offer) and not sold[offer.templateId] then
			sold[offer.templateId] = Text.get("Guide.Dest.Station.HomeShop")
		end
	end
	local crafted: { [string]: string } = {}
	for recipeId, recipe in Crafting.Recipes :: any do
		local bench = BENCH[recipe.where]
		if bench and ReleaseGates.recipeLive(recipeId, recipe) and RecipeGates.known(recipe, view.recipe) then
			crafted[recipe.output] = Text.get(`Guide.Dest.Station.{bench}`)
		end
	end
	local reach = reachableTier(view)
	local rest = 0
	for _, key in live do
		local state = view.grimoire[key]
		local template = (Items :: any)[key]
		if state ~= true and template then
			if state == false then
				table.insert(t.seen, line("Guide.Target.Item.Seen", { name = template.displayName }))
			elseif sold[key] then
				table.insert(
					t.fresh,
					line("Guide.Target.Item.Shop", { name = template.displayName, where = sold[key] })
				)
			elseif crafted[key] then
				table.insert(
					t.fresh,
					line("Guide.Target.Item.Craft", { name = template.displayName, where = crafted[key] })
				)
			elseif (template.tier or 1) <= reach then
				rest += 1
			end
		end
	end
	if rest > 0 then
		table.insert(t.summary, line("Guide.Target.Item.Rest", { count = rest, region = openRegionNames(view) }))
		t.tier = 1
	end
end

local function atlasTargets(live: { string }, view: View, t: Targets)
	local hidden = 0
	for _, key in live do
		local state = view.grimoire[key]
		local _, id = entryId(key)
		local region = Regions.ById[id]
		if state ~= true and region then
			if state == false then
				table.insert(t.seen, line("Guide.Target.Region.Seen", { name = region.displayName }))
				t.tier = t.tier or region.tier
			elseif regionOpen(region, view) then
				table.insert(
					t.fresh,
					line("Guide.Target.Region.New", { name = region.displayName, level = region.minLevel })
				)
				t.tier = t.tier or region.tier
			end
		elseif state ~= true and Secrets.ById[id] then
			-- a secret is never named before it is solved; a studied clue points
			local clue = Exploration047.SecretById[id]
			if state == false and clue then
				local where = Regions.ById[clue.region] or regionOfDistrict(clue.district)
				table.insert(
					t.seen,
					line(
						"Guide.Target.Secret.Clue",
						{ region = if where then where.displayName else openRegionNames(view) }
					)
				)
			else
				hidden += 1
			end
		end
	end
	if hidden > 0 then
		table.insert(t.summary, line("Guide.Target.Secret.Hidden", { count = hidden }))
	end
end

local function chronicleTargets(live: { string }, view: View, t: Targets)
	local later: { Step } = {}
	for _, key in live do
		local state = view.grimoire[key]
		local prefix, id = entryId(key)
		if state ~= true and prefix == "Quest" then
			local board = Quests.ById[id]
			local q047 = Quests047.ById[id]
			if board then
				local giver = Quests.Givers[board.giver]
				local giverName = if giver then giver.displayName else Text.get("QuestText.Giver.Unknown")
				if state == false then
					table.insert(
						t.seen,
						line("Guide.Target.Quest.Seen", { name = board.displayName, giver = giverName })
					)
				elseif not board.police and not board.remediation then
					table.insert(
						t.fresh,
						line("Guide.Target.Quest.New", { name = board.displayName, giver = giverName })
					)
				end
			elseif q047 then
				local region = regionOfDistrict(q047.district)
				if state == false then
					table.insert(t.seen, line("Guide.Target.Quest.Seen", { name = q047.title, giver = q047.giverName }))
				elseif regionOpen(region, view) then
					table.insert(
						later,
						line(
							"Guide.Target.Quest.Region",
							{ name = q047.title, giver = q047.giverName, region = region.displayName }
						)
					)
				end
			end
		elseif state ~= true and prefix == "Lore" then
			local entry = Research047.LoreById[id]
			local source = entry and Research047.ById[entry.source]
			if entry and source then
				table.insert(later, line("Guide.Target.Lore", { name = entry.title, research = source.displayName }))
			end
		end
	end
	for _, s in later do
		table.insert(t.fresh, s)
	end
end

local function featTargets(live: { string }, view: View, t: Targets)
	local seen: { { share: number, step: Step } } = {}
	local fresh: { { need: number, step: Step } } = {}
	for _, key in live do
		local state = view.grimoire[key]
		local _, id = entryId(key)
		local feat = Achievements.ById[id]
		if state ~= true and feat then
			local have = view.stats and view.stats[feat.stat]
			local stat = StatNames.feat(feat.stat)
			local args = { name = feat.displayName, have = have, need = feat.count, stat = stat }
			if state == false and type(have) == "number" then
				table.insert(seen, { share = have / math.max(1, feat.count), step = line("Guide.Target.Feat", args) })
			else
				table.insert(fresh, { need = feat.count, step = line("Guide.Target.FeatNew", args) })
			end
		end
	end
	table.sort(seen, function(a, b)
		return a.share > b.share
	end)
	table.sort(fresh, function(a, b)
		return a.need < b.need
	end)
	for _, row in seen do
		table.insert(t.seen, row.step)
	end
	for _, row in fresh do
		table.insert(t.fresh, row.step)
	end
end

local function masteryNeed(): number
	return Progression03.MasteryRanks[Grimoire.SpellCatalogueRank]
end

local function spellTargets(live: { string }, view: View, t: Targets)
	local need = masteryNeed()
	local training: { { xp: number, step: Step } } = {}
	local unlearned = 0
	for _, key in live do
		local state = view.grimoire[key]
		local _, id = entryId(key)
		local spell = (Spells :: any)[id]
		if state ~= true and spell then
			local xp = (view.mastery and view.mastery[id]) or 0
			if state == false then
				table.insert(training, {
					xp = xp,
					step = line("Guide.Target.Spell.Train", { name = spell.displayName, have = xp, need = need }),
				})
			elseif view.learned[id] then
				table.insert(t.fresh, line("Guide.Target.Spell.Cast", { name = spell.displayName }))
			else
				unlearned += 1
			end
		end
	end
	table.sort(training, function(a, b)
		return a.xp > b.xp
	end)
	for _, row in training do
		table.insert(t.seen, row.step)
	end
	if unlearned > 0 then
		table.insert(t.summary, line("Guide.Target.Spell.Learn", { count = unlearned }))
	end
end

local function eventTargets(live: { string }, view: View, t: Targets)
	for _, key in live do
		local state = view.grimoire[key]
		local _, id = entryId(key)
		local event = Events.ById[id]
		if state ~= true and event then
			if state == false then
				table.insert(t.seen, line("Guide.Target.Event.Seen", { name = event.displayName }))
			else
				table.insert(t.fresh, line("Guide.Target.Event.New", { name = event.displayName }))
			end
		end
	end
end

local CHAPTER_TARGETS: { [string]: (live: { string }, view: View, t: Targets) -> () } = {
	Arcana = itemTargets,
	Artifacts = itemTargets,
	Armory = itemTargets,
	Bestiary = bestiaryTargets,
	Atlas = atlasTargets,
	Chronicles = chronicleTargets,
	Feats = featTargets,
	SpellMastery = spellTargets,
	EventRecords = eventTargets,
}

local function collectionGoal(key: string, id: string, view: View): Goal
	local chapter = (Grimoire.ById :: any)[id]
	if not chapter then
		return expired(key, "Collection", id, "Unavailable")
	end
	local progress = GrimoireRules.progress(view.grimoire, chapter)
	local total = progress.total
	if total == 0 then
		return expired(key, "Collection", id, "Unavailable") -- nothing live to collect (ED-0.48-01)
	end
	local goal: Goal =
		{ key = key, kind = "Collection", id = id, name = chapter.displayName, state = "active", steps = {} }
	goal.nav = GRIMOIRE_NAV
	goal.how = line(
		`Guide.How.Chapter.{id}`,
		{ rank = Progression03.MasteryNames[Grimoire.SpellCatalogueRank], xp = masteryNeed() }
	)
	goal.counts = line("Guide.Counts", {
		catalogued = progress.catalogued,
		discovered = progress.discovered,
		unknown = math.max(0, total - progress.catalogued - progress.discovered),
		total = total,
	})
	local nextNeed: number? = nil
	for _, milestone in Grimoire.Milestones do
		local need = milestoneNeed(total, milestone.pct)
		local reward = milestoneReward(chapter, milestone, view.level)
		local reached = progress.pct >= milestone.pct
		table.insert(
			goal.steps,
			step(
				"Guide.Step.MilestoneCount",
				reached,
				{ need = need, total = total, pct = milestone.pct, reward = reward }
			)
		)
		if not reached and not nextNeed then
			nextNeed = need
			goal.reward = line("Guide.NextReward", { need = need, reward = reward })
		end
	end
	goal.reward = goal.reward or line("Guide.ChapterDone")
	goal.progress = {
		have = progress.catalogued,
		need = nextNeed or total,
		label = Text.get("Guide.Progress.Catalogued"),
	}
	local t = newTargets()
	local pick = CHAPTER_TARGETS[id]
	if pick then
		pick(GrimoireRules.liveEntries(chapter), view, t)
	end
	local targets: { Step } = {}
	for _, list in { t.seen, t.fresh } do
		for _, s in list do
			if #targets < MAX_TARGETS then
				table.insert(targets, s)
			end
		end
	end
	for _, s in t.summary do
		table.insert(targets, s)
	end
	if #targets == 0 and progress.catalogued < total then
		table.insert(targets, line("Guide.Target.None"))
	end
	goal.targets = targets
	goal.next = if t.tier then tierActivity(t.tier) else Activities.ChapterActivity[id]
	return finish(goal)
end

local function activityGoal(key: string, id: string, rows: { Activities.Activity }): Goal
	for _, row in GuideRules.candidates(rows) do
		if row.key == id then
			local nav: Nav? = nil
			for _, stop in row.at do
				local page = if stop.kind == "Menu" then (Activities.MenuNav :: any)[stop.id] else nil
				if page then
					nav = page
					break
				end
			end
			return {
				key = key,
				kind = "Activity",
				id = id,
				name = id,
				state = "active",
				steps = { step("Guide.Step.Activity", false) },
				next = id,
				how = line(`Guide.How.Activity.{row.category}`),
				nav = nav,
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
