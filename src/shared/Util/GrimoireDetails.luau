--!strict
-- What a Grimoire entry page says (0.46 FD42.44, WS.49, FD42.28.c). Pure and
-- shared: everything comes from config plus the player's own snapshot.
--   info    : item origin / tier / rarity, enemy habitat / tell / counter,
--             spell school / tier / mastery, region tier, quest giver, lore
--   hints   : how to discover it (acquisition: containers, recipes, shops,
--             quests, drops) and how to catalogue it
--   history : first recorded date where an owner keeps one (quests,
--             achievements, Atlas); plain state otherwise (older saves only
--             kept "extracted at least once")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Config = Shared.Config
local Grimoire = require(Config.Grimoire)
local Items = require(Config.Items)
local LootTables = require(Config.LootTables)
local Crafting = require(Config.Crafting)
local Shops = require(Config.Shops)
local Quests = require(Config.Quests)
local Guards = require(Config.Guards)
local MapBuildings = require(Config.MapBuildings)
local Night = require(Config.Night)
local Regions = require(Config.Regions)
local Secrets = require(Config.Secrets)
local Achievements = require(Config.Achievements)
local Spells = require(Config.Spells)
local Events = require(Config.Events)
local Lore = require(Config.Lore)
local Bestiary047 = require(Config.Bestiary047)
local Wildlife047 = require(Config.Wildlife047)
local Quests047 = require(Config.Quests047)
local Research047 = require(Config.Research047)
local Exploration047 = require(Config.Exploration047)
local Text = require(Shared.Util.Text)
local Progression03 = require(Config.Progression03)
local ItemRules = require(Shared.Util.ItemRules)
local GrimoireRules = require(Shared.Util.GrimoireRules)
local StatNames = require(Shared.Util.StatNames)

export type Extra = {
	dates: { [string]: number }?, -- GrimoireRules.dates
	mastery: { [string]: number }?, -- spell id -> mastery XP
}

export type Page = {
	key: string,
	title: string,
	chapter: string, -- chapter display name ("" = not in the Grimoire)
	state: GrimoireRules.State,
	info: { string },
	hints: { string },
	history: { string },
}

local GrimoireDetails = {}

-- The 0.4.2 regional catalog (same source Config/Items reads): origin region + role.
local readCatalog: (ModuleScript) -> any = require
local regional: { [string]: any } = {}
for _, row in readCatalog(Shared.RegionalItems) do
	regional[row.id] = row
end

local MAX_LIST = 4

local function join(list: { string }): string
	table.sort(list)
	if #list <= MAX_LIST then
		return table.concat(list, ", ")
	end
	return `{table.concat(list, ", ", 1, MAX_LIST)} and {#list - MAX_LIST} more`
end

local function splitKey(key: string): (string, string)
	local prefix, id = string.match(key, "^(%a+):(.+)$")
	if prefix and id then
		return prefix, id
	end
	return "Item", key
end

local function date(at: number?): string
	return if at then os.date("!%Y-%m-%d", at) :: string else ""
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------

-- Where an item comes from (config-derived acquisition hints).
function GrimoireDetails.itemSources(id: string): { string }
	local template = Items[id]
	local hints: { string } = {}
	if not template then
		return hints
	end
	local containers: { string } = {}
	local anyContainer = false
	for _, container in LootTables.Containers do
		local found = false
		if template.kind == "Valuable" and template.theme then
			found = table.find(container.themes, template.theme) ~= nil or template.theme == "Jackpot"
		end
		for _, extra in (container.extras or {}) :: { any } do
			if extra.id == id or (extra.pool and extra.pool == template.dropPool) then
				found = true
			end
		end
		if found and not table.find(containers, container.displayName) then
			table.insert(containers, container.displayName)
		end
	end
	for _, extra in LootTables.Common do
		if extra.id == id or (extra.pool and extra.pool == template.dropPool) then
			anyContainer = true
		end
	end
	if anyContainer then
		table.insert(hints, "A rare find in any container.")
	elseif #containers > 0 then
		table.insert(hints, `Found in: {join(containers)}.`)
	end
	local recipes: { string } = {}
	for _, recipe in Crafting.Recipes do
		if recipe.output == id then
			local station = if recipe.where == "Tavern" then "the Tavern workbench" else `the {recipe.where}`
			if not table.find(recipes, station) then
				table.insert(recipes, station)
			end
		end
	end
	if #recipes > 0 then
		table.insert(hints, `Crafted at {join(recipes)}.`)
	end
	local tavern = Shops.TavernById[id]
	if tavern then
		table.insert(hints, `Sold in the Tavern for {tavern.price} gold.`)
	end
	local home = Shops.HomeById[id]
	if home then
		table.insert(hints, `Sold in your home shop for {home.price} gold.`)
	end
	local quests: { string } = {}
	for _, quest in Quests.List do
		if quest.reward.items and table.find(quest.reward.items, id) then
			table.insert(quests, quest.displayName)
		end
	end
	if #quests > 0 then
		table.insert(hints, `Quest reward: {join(quests)}.`)
	end
	local droppers: { string } = {}
	for _, guard in Guards do
		if guard.drops and guard.drops.item == id then
			table.insert(droppers, guard.displayName)
		end
	end
	if Night.Bonus.item == id then
		table.insert(droppers, "night creatures")
	end
	if #droppers > 0 then
		table.insert(hints, `Dropped by: {join(droppers)}.`)
	end
	local row = regional[id]
	if row then
		local region = Regions.ById[row.region]
		table.insert(hints, `Found in {if region then region.displayName else row.region}.`)
	end
	if template.kind == "Spell" and template.spellId then
		local spell = Spells[template.spellId]
		if spell and spell.source == "Research" then
			table.insert(hints, "Researched at home (Library).")
		end
	end
	if #hints == 0 then
		table.insert(hints, "Keep exploring: it turns up on expeditions.")
	end
	return hints
end

-- Recipes / quests that use the item.
function GrimoireDetails.itemUses(id: string): { string }
	local recipes: { string } = {}
	for recipeId, recipe in Crafting.Recipes do
		if recipe.valuables and recipe.valuables[id] then
			table.insert(recipes, recipeId)
		end
	end
	local quests: { string } = {}
	for _, quest in Quests.List do
		if quest.task.item == id then
			table.insert(quests, quest.displayName)
		end
	end
	local uses: { string } = {}
	if #recipes > 0 then
		table.insert(uses, `Used in recipes: {join(recipes)}.`)
	end
	if #quests > 0 then
		table.insert(uses, `Wanted by quests: {join(quests)}.`)
	end
	return uses
end

-- 0.48 guidance: how an item of this kind is catalogued (GrimoireService:
-- extracted with it, gear also when extracted wearing it).
local CATALOGUE_HINT: { [string]: string } = {
	Spell = "Grimoire.Hint.TomeExtract",
	Consumable = "Grimoire.Hint.ConsumableExtract",
	Wand = "Grimoire.Hint.GearExtract",
	Armor = "Grimoire.Hint.GearExtract",
	Trinket = "Grimoire.Hint.GearExtract",
	Bag = "Grimoire.Hint.GearExtract",
	Broom = "Grimoire.Hint.GearExtract",
}

local function itemPage(page: Page, id: string)
	local template = Items[id]
	if not template then
		page.title = id
		table.insert(page.info, "A regional find from an older record.")
		return
	end
	page.title = template.displayName
	table.insert(
		page.info,
		`{template.kind} · tier {template.tier} · {ItemRules.rarityOf(template)} · worth {template.goldValue} gold`
	)
	local row = regional[id]
	if row then
		local region = Regions.ById[row.region]
		table.insert(page.info, `Origin: {if region then region.displayName else row.region} ({row.role}).`)
	elseif template.theme then
		table.insert(page.info, `Origin: {template.theme} finds.`)
	end
	if template.kind == "Spell" and template.spellId then
		local spell = Spells[template.spellId]
		if spell then
			table.insert(page.info, `Teaches {spell.displayName} ({spell.element or "Arcane"} school).`)
		end
	end
	local lorePage = string.match(id, "^Lore_(%d+)$")
	if lorePage then
		local entry = Lore[tonumber(lorePage) :: number]
		if entry then
			table.insert(page.info, `"{entry.text}"`)
		end
	end
	for _, use in GrimoireDetails.itemUses(id) do
		table.insert(page.info, use)
	end
	table.insert(page.hints, Text.get("Grimoire.Hint.ItemPickUp"))
	for _, hint in GrimoireDetails.itemSources(id) do
		table.insert(page.hints, hint)
	end
	table.insert(page.hints, Text.get(CATALOGUE_HINT[template.kind] or "Grimoire.Hint.ItemExtract"))
end

---------------------------------------------------------------------------
-- Enemies
---------------------------------------------------------------------------

function GrimoireDetails.tell(guard: any): string
	local tells: { string } = {}
	if guard.attack == "Ranged" then
		table.insert(tells, "keeps its distance and fires bolts")
	elseif guard.attack == "None" then
		table.insert(tells, "never attacks")
	else
		table.insert(tells, "rushes in to melee")
	end
	if guard.bomb then
		table.insert(tells, "lobs bombs from range")
	end
	if guard.knockback then
		table.insert(tells, "its blows knock you back")
	end
	if guard.barkRadius then
		table.insert(tells, "barks to alert others")
	end
	if guard.callsConstables then
		table.insert(tells, "raises the alarm when it spots you")
	end
	if guard.hex then
		table.insert(tells, "hexes its target into a frog")
	end
	if guard.blinkOnHit then
		table.insert(tells, "blinks away when hit")
	end
	if guard.summons then
		table.insert(tells, "summons helpers")
	end
	if guard.entangle then
		table.insert(tells, "roots its target")
	end
	if guard.flees then
		table.insert(tells, "runs from players")
	end
	if guard.biteAnyone then
		table.insert(tells, "bites whoever opens it")
	end
	return table.concat(tells, "; ")
end

function GrimoireDetails.counter(guard: any): string
	if guard.flees then
		return "Corner it or root it before it escapes."
	elseif guard.biteAnyone then
		return "Hit it before you search: it is weak at range."
	elseif guard.slowImmune then
		return "Slows and roots do nothing: keep moving and burst it down."
	elseif guard.hex then
		return "Keep a shield up and break line of sight between hexes."
	elseif guard.attack == "Ranged" or guard.bomb then
		return "Close the gap or break line of sight."
	elseif guard.knockback then
		return "Fight with your back to open ground, not a wall."
	end
	return "Slow or root it and fight from range."
end

-- 0.47 E01: a Bestiary journal entry (Config/Bestiary047): lore, habitat and
-- tell once observed, the full counter notes once catalogued; never stats.
local function journalPage(page: Page, entry: Bestiary047.Entry)
	page.title = entry.name
	table.insert(page.info, Text.format("Grimoire.BestiaryHabitat", { habitat = entry.habitat }))
	if page.state ~= "Unknown" then
		table.insert(page.info, Text.format("Grimoire.BestiaryLore", { lore = entry.lore }))
		if entry.tell then
			table.insert(page.info, Text.format("Grimoire.BestiaryTell", { tell = entry.tell }))
		end
	end
	if page.state == "Catalogued" then
		table.insert(page.info, Text.format("Grimoire.BestiaryCounter", { counter = entry.counter }))
	else
		table.insert(page.info, Text.get("Grimoire.BestiaryCounterLocked"))
	end
	table.insert(page.hints, Text.format("Grimoire.BestiaryDiscover", { habitat = entry.habitat }))
	table.insert(page.hints, Text.get("Grimoire.BestiaryCatalogue"))
end

-- 0.47 E seams (OB-E-05): a wildlife creature (observed = catalogued).
local function wildlifePage(page: Page, creature: Wildlife047.Creature)
	page.title = creature.name
	table.insert(page.info, Text.format("Grimoire.BestiaryHabitat", { habitat = creature.habitatName }))
	if page.state ~= "Unknown" then
		table.insert(page.info, Text.format("Grimoire.WildlifeBehavior", { behavior = creature.behaviorText }))
		table.insert(
			page.info,
			Text.format("Grimoire.WildlifeRare", { variant = Text.get(`Wildlife.Variant.{creature.rare}`) })
		)
	end
	table.insert(page.hints, Text.format("Grimoire.WildlifeObserve", { habitat = creature.habitatName }))
end

local function enemyPage(page: Page, typeName: string)
	local entry = Bestiary047.ByKey[`Enemy:{typeName}`]
	if entry then
		journalPage(page, entry)
		return
	end
	local creature = Wildlife047.ById[typeName]
	if creature then
		wildlifePage(page, creature)
		return
	end
	local guard = Guards[typeName]
	if not guard then
		page.title = typeName
		return
	end
	page.title = guard.displayName
	table.insert(page.info, `Health {guard.health} · hits for {guard.damage}`)
	local homes: { string } = {}
	for _, building in MapBuildings do
		if building.guards and building.guards.type == typeName then
			table.insert(homes, building.displayName)
		end
	end
	local habitat = Grimoire.Habitats[typeName]
	table.insert(page.info, `Habitat: {habitat or (if #homes > 0 then `guards the {join(homes)}` else "unknown")}`)
	table.insert(page.info, `Tell: {GrimoireDetails.tell(guard)}.`)
	table.insert(page.info, `Counter: {GrimoireDetails.counter(guard)}`)
	if guard.drops then
		local from = LootTables.Containers[guard.drops.from]
		table.insert(
			page.info,
			`Drops: {guard.drops.rolls} roll(s) of {if from then from.displayName else guard.drops.from}.`
		)
	end
	local where: string? = nil
	if habitat then
		local short = string.gsub(habitat, "%.$", "")
		where = string.lower(string.sub(short, 1, 1)) .. string.sub(short, 2)
	elseif #homes > 0 then
		where = join(homes)
	end
	table.insert(
		page.hints,
		Text.format("Grimoire.Hint.GuardDiscover", { where = where or Regions.List[1].displayName })
	)
	table.insert(page.hints, Text.get("Grimoire.Hint.GuardCatalogue"))
end

---------------------------------------------------------------------------
-- Other chapters
---------------------------------------------------------------------------

local function placePage(page: Page, id: string)
	local region = Regions.ById[id]
	if region then
		page.title = region.displayName
		table.insert(page.info, `Tier {region.tier} region · from level {region.minLevel}`)
		table.insert(
			page.hints,
			Text.format("Grimoire.Hint.RegionDiscover", { region = region.displayName, level = region.minLevel })
		)
		table.insert(page.hints, Text.format("Grimoire.Hint.RegionCatalogue", { region = region.displayName }))
		return
	end
	local secret = Secrets.ById[id]
	if secret then
		local where = Regions.ById[secret.region]
		local regionName = if where then where.displayName else secret.region
		page.title = if page.state == "Catalogued" then secret.displayName else "Undiscovered secret"
		table.insert(page.info, `A secret of {regionName}.`)
		if page.state == "Catalogued" then
			for _, solution in secret.solutions do
				table.insert(page.info, `Solved by: {solution.detail}.`)
			end
		else
			table.insert(page.hints, `Search {regionName} closely; read the lore pages.`)
			-- 0.47 F research clue_index: a studied clue (Discovered) shows the
			-- secret's clue and district; the solution stays hidden
			local explored = Exploration047.SecretById[id]
			if page.state == "Discovered" and explored then
				table.insert(page.info, Text.format("Grimoire.ResearchClue", { clue = explored.clue }))
				table.insert(page.hints, Text.format("Grimoire.ResearchClueWhere", { district = explored.district }))
			end
		end
		return
	end
	page.title = id
end

-- 0.47 F research: the Path oath quests (Config/Quests047) in the Chronicles.
local function quest047Page(page: Page, quest: Quests047.QuestDef)
	page.title = quest.title
	table.insert(page.info, quest.offer)
	table.insert(
		page.info,
		Text.format(
			"Grimoire.PathOathInfo",
			{ giver = quest.giverName, gold = quest.reward.gold, xp = quest.reward.xp, level = quest.pathLevel or 1 }
		)
	)
	table.insert(page.hints, Text.get("Grimoire.PathOathDiscover"))
	table.insert(page.hints, Text.get("Grimoire.PathOathCatalogue"))
end

-- 0.47 F research: a research lore entry (Config/Research047.Lore). The
-- text is readable once catalogued (its research finished).
local function lorePage(page: Page, id: string)
	local entry = Research047.LoreById[id]
	if not entry then
		page.title = id
		return
	end
	local source = Research047.ById[entry.source]
	page.title = entry.title
	if page.state == "Catalogued" then
		table.insert(page.info, entry.text)
	end
	table.insert(
		page.hints,
		Text.format("Grimoire.LoreResearch", { name = if source then source.displayName else entry.source })
	)
end

local function questPage(page: Page, id: string)
	local quest = Quests.ById[id]
	if not quest and Quests047.ById[id] then
		quest047Page(page, Quests047.ById[id])
		return
	end
	if not quest then
		page.title = id
		return
	end
	page.title = quest.displayName
	local giver = Quests.Givers[quest.giver]
	table.insert(page.info, quest.description)
	table.insert(
		page.info,
		`Giver: {if giver then giver.displayName else quest.giver} · reward {quest.reward.gold or 0} gold, {quest.reward.xp} XP`
	)
	table.insert(
		page.hints,
		Text.format("Grimoire.Hint.QuestDiscover", { giver = if giver then giver.displayName else quest.giver })
	)
	table.insert(page.hints, Text.format("Grimoire.Hint.QuestCatalogue", { task = quest.description }))
end

local function featPage(page: Page, id: string)
	local feat = Achievements.ById[id]
	if not feat then
		page.title = id
		return
	end
	page.title = feat.displayName
	table.insert(page.info, `{feat.category} feat · reach {feat.count} {StatNames.feat(feat.stat)}`)
	if feat.title then
		table.insert(page.info, "Rewards a title.")
	end
	local stat = StatNames.feat(feat.stat)
	table.insert(page.hints, Text.format("Grimoire.Hint.FeatDiscover", { stat = stat }))
	table.insert(page.hints, Text.format("Grimoire.Hint.FeatCatalogue", { count = feat.count, stat = stat }))
end

local SOURCE_TEXT = {
	Buy = "bought as a tome in shops",
	Research = "researched at home",
	Loot = "found only as loot",
	Issued = "issued to the Watch",
}

local function spellPage(page: Page, id: string, extra: Extra?)
	local spell = Spells[id]
	if not spell then
		page.title = id
		return
	end
	page.title = spell.displayName
	table.insert(
		page.info,
		`{spell.element or "Arcane"} school · tier {spell.tier} · {spell.kind} · {(SOURCE_TEXT :: any)[spell.source] or spell.source}`
	)
	table.insert(page.info, spell.description)
	local xp = extra and extra.mastery and extra.mastery[id] or 0
	local rank = GrimoireRules.masteryRank(xp)
	table.insert(page.info, `Mastery: {Progression03.MasteryNames[rank]} ({xp} XP)`)
	local how = (SOURCE_TEXT :: any)[spell.source]
	if how then
		table.insert(page.hints, Text.format("Grimoire.Hint.SpellLearn", { source = how }))
	else
		table.insert(page.hints, Text.get("Grimoire.Hint.SpellCast"))
	end
	local need = Progression03.MasteryRanks[Grimoire.SpellCatalogueRank]
	table.insert(
		page.hints,
		`Catalogue it: reach {Progression03.MasteryNames[Grimoire.SpellCatalogueRank]} mastery ({need} XP).`
	)
end

local function eventPage(page: Page, id: string)
	local event = Events.ById[id]
	if not event then
		page.title = id
		return
	end
	page.title = event.displayName
	table.insert(
		page.info,
		`{event.size} world event · {event.minutes.min}-{event.minutes.max} minutes · {if event.legal
			then "legal to join"
			else "joining is a crime"}`
	)
	if event.reward then
		table.insert(page.info, `Helpers earn {event.reward.gold} gold.`)
	end
	table.insert(page.hints, Text.format("Grimoire.Hint.EventDiscover", { name = event.displayName }))
	table.insert(page.hints, Text.format("Grimoire.Hint.EventCatalogue", { name = event.displayName }))
end

-- 0.48 guidance: how a chapter progresses, in one line (the Guide's
-- collection ambitions use the same text).
function GrimoireDetails.chapterHow(chapterId: string): string
	local rank = Grimoire.SpellCatalogueRank
	return Text.format(
		`Guide.How.Chapter.{chapterId}`,
		{ rank = Progression03.MasteryNames[rank], xp = Progression03.MasteryRanks[rank] }
	)
end

-- The entry's name for lists (cheap; an unsolved secret stays hidden).
function GrimoireDetails.title(key: string, state: string): string
	local prefix, id = splitKey(key)
	local def: any = nil
	if prefix == "Enemy" then
		def = Bestiary047.BySubject[id] or Wildlife047.ById[id] or Guards[id]
		if def and def.name then
			return def.name
		end
	elseif prefix == "Place" then
		def = Regions.ById[id]
		if not def and Secrets.ById[id] then
			return if state == "Catalogued" then Secrets.ById[id].displayName else "Undiscovered secret"
		end
	elseif prefix == "Quest" then
		def = Quests.ById[id]
		if not def and Quests047.ById[id] then
			return Quests047.ById[id].title
		end
	elseif prefix == "Lore" then
		local entry = Research047.LoreById[id]
		return if entry then entry.title else id
	elseif prefix == "Feat" then
		def = Achievements.ById[id]
	elseif prefix == "Spell" then
		def = Spells[id]
	elseif prefix == "Event" then
		def = Events.ById[id]
	else
		def = Items[key]
	end
	return if def then def.displayName else id
end

-- The full entry page for a Grimoire key.
function GrimoireDetails.page(key: string, entries: GrimoireRules.Entries?, extra: Extra?): Page
	local chapterId = Grimoire.ChapterOf[key]
	local chapter = chapterId and Grimoire.ById[chapterId]
	local page: Page = {
		key = key,
		title = key,
		chapter = if chapter then chapter.displayName else "",
		state = GrimoireRules.state(entries, key),
		info = {},
		hints = {},
		history = {},
	}
	local prefix, id = splitKey(key)
	if prefix == "Enemy" then
		enemyPage(page, id)
	elseif prefix == "Place" then
		placePage(page, id)
	elseif prefix == "Quest" then
		questPage(page, id)
	elseif prefix == "Lore" then
		lorePage(page, id)
	elseif prefix == "Feat" then
		featPage(page, id)
	elseif prefix == "Spell" then
		spellPage(page, id, extra)
	elseif prefix == "Event" then
		eventPage(page, id)
	else
		itemPage(page, key)
	end
	local at = extra and extra.dates and extra.dates[key]
	if page.state == "Catalogued" then
		table.insert(page.history, if at then `Catalogued {date(at)}.` else "Catalogued.")
		page.hints = {}
	elseif page.state == "Discovered" then
		table.insert(page.history, "Discovered, not yet catalogued.")
	else
		table.insert(page.history, "Unknown.")
	end
	if chapter then
		local progress = GrimoireRules.progress(entries, chapter)
		table.insert(
			page.history,
			`{chapter.displayName}: {progress.catalogued}/{progress.total} catalogued ({progress.pct}%).`
		)
	end
	return page
end

-- One line for item inspection (FD42.28.c): Grimoire relevance + status.
function GrimoireDetails.itemLine(id: string, entries: GrimoireRules.Entries?): string
	local chapterId = Grimoire.ChapterOf[id]
	if not chapterId then
		return "Not a Grimoire entry."
	end
	local chapter = Grimoire.ById[chapterId]
	local state = GrimoireRules.state(entries, id)
	local progress = GrimoireRules.progress(entries, chapter)
	local next = if state == "Catalogued"
		then ""
		else " Extract with it to catalogue it (counts toward chapter rewards)."
	return `Grimoire ({chapter.displayName}, {progress.pct}%): {state}.{next}`
end

return GrimoireDetails
