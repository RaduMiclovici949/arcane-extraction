--!strict
-- 0.47 G catalogue audit (founder FA-0.47-03): the runtime side of every
-- Chapter G catalogue row. Shared by tools/audit/g047_catalogue.luau (the
-- dump that tools/audit/g047_catalogue.py compares with the bible) and
-- tests/Catalogue047G.spec.luau (which recomputes every row's facts and
-- checks them against tests/fixtures/Catalogue047G.json on every run).
-- Same design as tests/lib/Catalogue047F.
--
-- facts(row) -> a FLAT table: string keys, values string | number | boolean
-- (lists are joined with ","), so a JSON round trip is lossless. A missing
-- runtime record gives { present = false }; a record the founder blocked
-- (FA-0.47-09: the Fish collections, their entries and achievements) gives
-- { present = false, blocked = true, ... } with the facts that prove no
-- substitute exists.
--   index()  -> the runtime ids of every family (to catch runtime records
--               that no catalogue row names)
--   canon(t) -> one deterministic string of a facts table

local fs = require("@lune/fs")

local Catalogue = {}

local SHARED = "ReplicatedStorage/Shared/"
local SERVER = "ServerScriptService/Server/"

local ctx: any = nil

-- every .luau source text under `dir`, by path
local function sources(dir: string, out: { [string]: string }?): { [string]: string }
	local acc = out or {}
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			sources(path, acc)
		elseif string.sub(name, -5) == ".luau" then
			acc[path] = fs.readFile(path)
		end
	end
	return acc
end

local function sortedKeys(t: { [any]: any }): { any }
	local keys = {}
	for k in t do
		table.insert(keys, k)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	return keys
end

local function has(text: string?, needle: string): boolean
	return text ~= nil and string.find(text, needle, 1, true) ~= nil
end

-- the source files (outside `except`) that contain `needle`, sorted, joined
local function referencedBy(c: any, needle: string, except: string?): string
	local out = {}
	for path, text in c.all do
		if path ~= except and has(text, needle) then
			table.insert(out, (string.gsub(path, "^src/", "")))
		end
	end
	table.sort(out)
	return table.concat(out, ",")
end

local function load(Runtime: any): any
	if ctx then
		return ctx
	end
	local c: any = {}
	local function S(name: string): any
		return Runtime.require(SHARED .. name)
	end
	c.Mastery = S("Config/Mastery047")
	c.MasteryRules = S("Util/MasteryRules")
	c.Spells = S("Config/Spells")
	c.Exploration = S("Config/Exploration047")
	c.Collections = S("Config/Collections047")
	c.CollectionRules = S("Util/CollectionRules")
	c.Cosmetics = S("Config/Cosmetics")
	c.Items = S("Config/Items")
	c.Grimoire = S("Config/Grimoire")
	c.Acquisition = S("Config/AcquisitionSources")
	c.Endgame = S("Config/Endgame047")
	c.DeepExpeditions = S("Config/DeepExpeditions")
	c.Modifiers = S("Config/ExpeditionModifiers")
	c.ModifierRules = S("Util/ModifierRules")
	c.LootTables = S("Config/LootTables")
	c.Lineages = S("Config/Lineages")
	c.Paths = S("Config/Paths")
	c.IdentityLore = S("Config/IdentityLore047")
	c.Identity047 = S("Config/Identity047")
	c.Contracts = S("Config/Contracts")
	c.Progression = S("Config/Progression")
	c.Products = S("Config/Products")
	c.Crafting = S("Config/Crafting")
	c.GearProjects = S("Config/GearProjects")
	c.Quests047 = S("Config/Quests047")
	c.Research047 = S("Config/Research047")
	c.Features = S("Config/Features")
	c.GearStats = S("Config/GearStats")
	c.DualLineage = S("Util/DualLineage")
	c.IdentityStats = S("Util/IdentityStats")
	c.EffectivePower = S("Util/EffectivePower")
	c.LineageEvolution = Runtime.require(SERVER .. "Util/LineageEvolution")
	c.PathJourneys = Runtime.require(SERVER .. "Util/PathJourneys")
	c.EndgameRules = Runtime.require(SERVER .. "Util/EndgameRules")
	c.gameplay = c.Features.Profiles.Gameplay

	-- every source file (consumer bindings are read from the code that runs)
	c.all = sources("src")
	local function file(path: string): string
		return c.all["src/" .. path] or ""
	end
	local extras = file("server/Services/Common/ProgressExtrasService.luau")
	local spell = file("server/Services/Common/SpellService.luau")
	-- a mastery choice resolves through SpellService: ProgressExtrasService
	-- registers the resolver and SpellService casts its effective definition
	-- (H02: a normalized practice duel skips mastery; every other cast resolves)
	c.resolver = has(extras, "SpellService:SetMasteryResolver(resolveSpell)")
		and has(extras, "MasteryRules.effective(spell, choiceId")
		and has(spell, "return masteryResolver(player, spell)")
	-- the verified trial is counted at the record's authored site / region
	c.trialHook = has(extras, "MasteryRules.trialCounts(record, place)")
		and has(extras, "Exploration047.SiteById[record.site]")
	-- OB-G-16: a Watch choice runs only on a police run
	c.watchGate = has(extras, "record.watch and not RaidService:IsPolice(player)")
	-- OB-G-17: the rank-6 masterwork look (art_variation) is read by nothing
	-- but its own config
	c.artUses = referencedBy(c, "artName", "src/shared/Config/Mastery047.luau")
	local regional = file("server/Services/Common/RegionalCollectionService.luau")
	c.payMilestones = has(regional, "CollectionRules.dueMilestones(data, collection)")
	c.payAchievements = has(regional, "CollectionRules.dueAchievements(data)")
		and has(regional, "CollectionRules.plaqueId(achievement.collection)")
	c.payJourneys = has(regional, "CollectionRules.dueJourneys(data)")
	c.badges = has(file("server/Util/AchievementBadges.luau"), "CollectionRules.earnedAchievements")
	c.plaqueWall = has(file("server/Services/Neighborhood/HouseService.luau"), "CollectionRules.displayPlaques")
	-- OB-G-26: the journey finale (finale_design) is a scene only when server
	-- code acts on it; today only the client view shows the text
	c.finaleServer = referencedBy(c, ".finale", "src/shared/Config/Collections047.luau")
	local endgame = file("server/Services/Common/EndgameService.luau")
	c.ladderHook = has(endgame, "EndgameRules.verifyLadder(ladder, route")
		and has(endgame, 'RaidService:OnSettle("EndgameLadder"') -- 0.47 H OB-G-52: the settle step (evidence persisted)
	c.vetHook = has(endgame, "ContractService:AddFactSource(factSource)")
		and has(file("server/Util/AuthoredContractBoard.luau"), "FieldBoard.veteranAllows(data, template)")
	c.rulesText = file("server/Util/EndgameRules.luau")
	local identity = file("server/Services/Common/IdentityService.luau")
	c.evolveHook = has(identity, "LineageEvolution.preview(")
	c.journeyHook = has(identity, "PathJourneys.due(data)")
	c.gearProjectHook = has(file("server/Services/Common/GearProjectService.luau"), "GearProjects")
	c.shardText = {
		level = has(file("server/Services/Common/ProgressionService.luau"), "GrantShards(player, `L{level}`"),
		asc = has(file("server/Services/Common/AscensionService.luau"), "Progression.ShardsPerAscension"),
		grimoire = has(file("server/Services/Common/GrimoireService.luau"), "Progression.ShardsGrimoireComplete"),
		vet = has(endgame, "Endgame.Shards.PerContract"),
	}

	-- item -> acquisition source statuses (Config/AcquisitionSources)
	c.acqOf = {}
	for _, id in sortedKeys(c.Acquisition.ById) do
		local s = c.Acquisition.ById[id]
		if s.item then
			c.acqOf[s.item] = c.acqOf[s.item] or {}
			table.insert(c.acqOf[s.item], s.status or "?")
		end
	end
	-- title cosmetic -> what grants it (a live collection milestone,
	-- achievement or journey of Collections047)
	c.grants = {}
	local function grant(title: string, by: string)
		c.grants[title] = c.grants[title] or {}
		table.insert(c.grants[title], by)
	end
	for _, collection in c.Collections.Collections do
		if not collection.blocked then
			for _, m in collection.milestones do
				grant(m.title, `{collection.id}:{m.pct}`)
			end
		end
	end
	for _, a in c.Collections.Achievements do
		if not a.blocked then
			grant(a.title, a.id)
		end
	end
	for _, j in c.Collections.Journeys do
		grant(j.title, j.id)
	end
	c.vetCandidate = {}
	for _, cand in c.Endgame.VeteranCandidates do
		for _, t in cand.templates or {} do
			c.vetCandidate[t] = cand.id
		end
	end
	ctx = c
	return c
end

local function join(list: { any }?): string
	local out = {}
	for _, v in list or {} do
		table.insert(out, tostring(v))
	end
	return table.concat(out, ",")
end

-- "k=v,k=v" sorted by key (mastery modifiers)
local function pairsText(map: { [string]: number }?): string
	local out = {}
	for _, k in sortedKeys(map or {}) do
		table.insert(out, `{k}={(map :: any)[k]}`)
	end
	return table.concat(out, ",")
end

local function flagsOn(c: any, flags: { string }): boolean
	for _, flag in flags do
		if c.gameplay[flag] ~= true then
			return false
		end
	end
	return true
end

local function titleName(c: any, id: string?): string
	local t = id and c.Cosmetics[id]
	return if t and t.slot == "Title" then t.displayName else ""
end

-- the stat fields of a Title cosmetic (none: titles carry no power)
local function titleStats(c: any, id: string): string
	local out = {}
	for _, k in sortedKeys(c.Cosmetics[id] or {}) do
		if k ~= "displayName" and k ~= "slot" then
			table.insert(out, k)
		end
	end
	return table.concat(out, ",")
end

-- ===== families =====

local F: { [string]: (any, any) -> { [string]: any } } = {}

F.masteryRecord = function(c, row)
	local record
	for _, r in c.Mastery.Records do
		if r.id == row.id then
			record = r
		end
	end
	if not record then
		return { present = false }
	end
	local spell = c.Spells[record.spell]
	local site = record.site and c.Exploration.SiteById[record.site]
	local sites = { "SpellMastery047", "ProgressExtras" }
	if record.site then
		table.insert(sites, "Exploration047")
		table.insert(sites, "AuthoredWorld")
	end
	return {
		present = true,
		spell = record.spell,
		school = record.school,
		watch = record.watch,
		issued = spell ~= nil and spell.source == "Issued",
		spellExists = spell ~= nil,
		minRank = record.minRank,
		bibleMinRank = if record.adapted then record.adapted.minRank else record.minRank,
		count = record.count,
		bibleCount = if record.adapted then record.adapted.count else record.count,
		useWeight = record.useWeight or 1,
		trial = record.trial,
		site = record.site or "",
		region = record.region or "",
		siteBuilt = site ~= nil,
		siteRegion = if site then site.region else "",
		trialHook = c.trialHook,
		choices = #record.choices,
		artName = record.artName,
		artDrawn = c.artUses ~= "",
		flagOn = flagsOn(c, sites),
	}
end

F.mastery = function(c, row)
	local choice = c.Mastery.ChoiceById[row.id]
	if not choice then
		return { present = false }
	end
	local record = c.Mastery.RecordOfChoice[row.id]
	local spell = c.Spells[record.spell]
	local applied = c.MasteryRules.resolve(row.id)
	local targets = {}
	for _, a in applied or {} do
		table.insert(targets, `{a.key}>{a.target}`)
	end
	local effective = spell and c.MasteryRules.effective(spell, row.id, false)
	return {
		present = true,
		record = record.id,
		name = choice.name,
		letter = choice.letter,
		modifiers = pairsText(choice.modifiers),
		bibleModifiers = pairsText(if choice.adapted then choice.adapted.from else choice.modifiers),
		superseded = pairsText(choice.superseded),
		variant = choice.variant ~= nil,
		variantText = choice.variant or "",
		variantBuilt = choice.variant == nil or c.MasteryRules.Variants[row.id] ~= nil,
		tradeoff = choice.tradeoff or "",
		adapted = choice.adapted ~= nil,
		adaptedReason = if choice.adapted then choice.adapted.reason else "",
		accounting = c.MasteryRules.accounting(row.id),
		applied = table.concat(targets, ","),
		effective = effective ~= nil and effective ~= spell,
		resolver = c.resolver,
		watch = record.watch,
		watchGate = not record.watch or c.watchGate,
		flagOn = flagsOn(c, { "SpellMastery047", "ProgressExtras" }),
	}
end

local function collectionOf(c: any, id: string): any
	return c.Collections.ById[id]
end

F.collection = function(c, row)
	local collection = collectionOf(c, row.id)
	if not collection then
		return { present = false }
	end
	local pcts, names, registered = {}, {}, 0
	local plaque = false
	for _, m in collection.milestones do
		table.insert(pcts, m.pct)
		table.insert(names, titleName(c, m.title))
		if titleName(c, m.title) ~= "" then
			registered += 1
		end
		plaque = plaque or (m.pct == 100 and m.plaque == true)
	end
	local live, pending = 0, {}
	for _, e in collection.entries do
		if c.CollectionRules.isLive(e) then
			live += 1
		else
			table.insert(pending, e)
		end
	end
	if collection.blocked then
		-- FA-0.47-09: never built, no substitute (no live entry, no title)
		return {
			present = false,
			blocked = true,
			configBlocked = collection.blocked,
			live = live,
			titles = registered,
			entries = #collection.entries,
		}
	end
	return {
		present = true,
		name = collection.name,
		region = collection.region,
		kind = collection.kind,
		entries = join(collection.entries),
		milestonePcts = join(pcts),
		milestoneNames = table.concat(names, "|"),
		titles = registered,
		plaque = plaque,
		live = live,
		pending = join(pending),
		payHook = c.payMilestones and c.plaqueWall,
		flagOn = flagsOn(c, { "Collections047" }),
	}
end

F.collectionEntry = function(c, row)
	local id = row.id
	local item = c.Items[id]
	local kind = c.CollectionRules.kindOf(id)
	local key = c.CollectionRules.recordKey(id)
	if row.bind.blocked then
		-- FA-0.47-09: a fish species: no template, no record, no source
		return {
			present = false,
			blocked = true,
			template = item ~= nil,
			kind = kind or "",
			live = c.CollectionRules.isLive(id),
			sources = join(c.acqOf[id]),
		}
	end
	if not kind then
		return { present = false }
	end
	return {
		present = true,
		kind = kind,
		recordKey = key or "",
		grimoire = (key and c.Grimoire.ChapterOf[key]) or "",
		live = c.CollectionRules.isLive(id),
		sourcePending = item ~= nil and item.sourcePending == true,
		acquisition = join(c.acqOf[id]),
		inCollection = table.find(collectionOf(c, row.bind.collection).entries, id) ~= nil,
		flagOn = flagsOn(c, { "Collections047" }),
	}
end

F.achievement = function(c, row)
	local a = c.Collections.AchievementById[row.id]
	if not a then
		return { present = false }
	end
	if a.blocked then
		return {
			present = false,
			blocked = true,
			configBlocked = a.blocked,
			title = titleName(c, a.title),
			collectionLive = c.CollectionRules.progress({}, collectionOf(c, a.collection)).live,
		}
	end
	return {
		present = true,
		displayName = a.displayName,
		collection = a.collection,
		percent = a.percent,
		titleName = titleName(c, a.title),
		payHook = c.payAchievements,
		badges = c.badges,
		flagOn = flagsOn(c, { "Collections047" }),
	}
end

F.journey = function(c, row)
	local j = c.Collections.JourneyById[row.id]
	if not j then
		return { present = false }
	end
	local steps, unresolved = {}, {}
	for _, s in j.steps do
		table.insert(steps, if s.percent then `{s.kind}:{s.target}:{s.percent}` else `{s.kind}:{s.target}`)
		if not c.CollectionRules.stepFact(s) then
			table.insert(unresolved, s.kind)
		end
	end
	return {
		present = true,
		name = j.name,
		region = j.region,
		steps = table.concat(steps, ","),
		unresolved = join(unresolved),
		titleName = titleName(c, j.title),
		titleStats = titleStats(c, j.title),
		finale = j.finale,
		finaleScene = string.find(c.finaleServer, "server/", 1, true) ~= nil,
		payHook = c.payJourneys,
		flagOn = flagsOn(c, { "Collections047" }),
	}
end

F.ladder = function(c, row)
	local l = c.Endgame.ById[row.id]
	if not l then
		return { present = false }
	end
	local modifier = c.Modifiers.ById[l.modifier]
	local route = c.DeepExpeditions.ById[l.route]
	-- the windows of one week (from clock 0) in which the region schedule
	-- (Util/ModifierRules, the Tavern board clock) runs this ladder's modifier
	local windows = 0
	local size = c.Modifiers.WindowSeconds
	for w = 0, math.floor(7 * 86400 / size) - 1 do
		local active = c.ModifierRules.at(l.region, w * size)
		if active and active.id == l.modifier then
			windows += 1
		end
	end
	return {
		present = true,
		name = l.name,
		region = l.region,
		ascensionMin = l.ascensionMin,
		modifier = l.modifier,
		modifierOk = modifier ~= nil and modifier.region == l.region,
		modifierWindows = windows,
		route = l.route,
		routeOk = route ~= nil and route.region == l.region and #route.stages >= l.stagesNeeded,
		stagesNeeded = l.stagesNeeded,
		titleName = titleName(c, l.title),
		titleStats = titleStats(c, l.title),
		pool = l.pool,
		poolOk = c.LootTables.DistrictPools[l.pool] ~= nil,
		additionalRolls = l.additionalRolls,
		verifyHook = c.ladderHook,
		flagOn = flagsOn(c, { "Endgame047", "DeepExpeditions", "ExpeditionModifiers", "Ascension" }),
	}
end

F.lineage = function(c, row)
	local l = c.Lineages.ById[row.bind.runtime]
	if not l then
		return { present = false }
	end
	local target = c.LineageEvolution.nextOf(l.id)
	local t = target and c.Lineages.ById[target]
	local lore = c.IdentityLore.Lineages[l.id]
	return {
		present = true,
		displayName = l.displayName,
		family = l.family,
		rarity = l.rarity,
		elementBonus = l.elementBonus,
		secondary = l.secondary,
		secondaryValue = l.secondaryValue,
		gameplayOdds = l.gameplayOdds,
		premiumOdds = l.premiumOdds,
		evolveTarget = target or "",
		targetFamily = if t then t.family else "",
		targetRarity = if t then t.rarity else "",
		targetRank = (t and c.LineageEvolution.requiredRank(t.rarity)) or 0,
		lore = lore ~= nil and lore.lore ~= "" and lore.art ~= "",
		evolveHook = c.evolveHook,
		flagOn = flagsOn(c, { "Identities", "Identity047" }),
	}
end

F.path = function(c, row)
	local p = c.Paths.ById[row.id]
	if not p then
		return { present = false }
	end
	local lore = c.IdentityLore.Paths[p.id]
	return {
		present = true,
		primaryKind = if p.primary.element then "element" else "stat",
		primaryTarget = p.primary.element or p.primary.stat,
		level1 = p.primary.level1,
		level50 = p.primary.level50,
		secondary = p.secondary.stat,
		secondary50 = p.secondary.level50,
		lore = lore ~= nil and lore.lore ~= "" and lore.use ~= "",
		journey = c.PathJourneys.ByPath[p.id] ~= nil,
		flagOn = flagsOn(c, { "Identities" }),
	}
end

F.endgameProject = function(c, row)
	local recipe = c.Crafting.Recipes[row.bind.recipe]
	local project = c.GearProjects.ById[row.id]
	local inputs = recipe and recipe.valuables or {}
	return {
		present = recipe ~= nil,
		recipe = recipe ~= nil,
		recipeOutput = if recipe then recipe.output else "",
		recipeQuest = (recipe and recipe.quest) or "",
		recipeBoss = (recipe and recipe.boss) or "",
		bossInput = join(sortedKeys(inputs)),
		upgrade = project ~= nil,
		upgradeOutput = if project then project.output else "",
		upgradeRecipe = if project then project.recipe else "",
		upgradeQuest = if project then project.quest else "",
		upgradeTrophy = if project then project.trophy else "",
		upgradeHook = c.gearProjectHook,
		flagOn = flagsOn(c, { "GearProgression" }),
	}
end

-- ===== runtime-only families =====

F.pathJourney = function(c, row)
	local j = c.PathJourneys.ById[row.id]
	if not j then
		return { present = false }
	end
	local steps, unresolved = {}, {}
	for _, s in j.steps do
		local text = s.kind
		if s.target then
			text ..= `:{s.target}`
		elseif s.level then
			text ..= `:{s.level}`
		end
		table.insert(steps, text)
		local ok = true
		if s.kind == "research" then
			ok = s.target ~= nil and c.Research047.ById[s.target] ~= nil
		elseif s.kind == "quest" then
			ok = s.target ~= nil and c.Quests047.ById[s.target] ~= nil
		end
		if not ok then
			table.insert(unresolved, s.kind)
		end
	end
	return {
		present = true,
		path = j.path,
		steps = table.concat(steps, ","),
		unresolved = join(unresolved),
		titleName = titleName(c, j.title),
		titleStats = titleStats(c, j.title),
		payHook = c.journeyHook,
		flagOn = flagsOn(c, { "Identities", "Identity047" }),
	}
end

F.title = function(c, row)
	local name = c.Collections.Titles[row.id]
	if not name then
		return { present = false }
	end
	return {
		present = true,
		displayName = name,
		registered = titleName(c, row.id) == name,
		titleStats = titleStats(c, row.id),
		grantedBy = join(c.grants[row.id]),
		flagOn = flagsOn(c, { "Collections047" }),
	}
end

F.veteran = function(c, row)
	local t = c.Contracts.ById[row.id]
	if not t then
		return { present = false }
	end
	return {
		present = true,
		veteran = t.veteran == true,
		category = t.category,
		kind = t.kind,
		condition = t.condition or "",
		count = t.count,
		gold = t.reward.gold,
		xp = t.reward.xp,
		factProduced = has(c.rulesText, `facts["{t.kind}:{t.condition}"]`),
		candidate = c.vetCandidate[row.id] or 0,
		boardHook = c.vetHook,
		flagOn = flagsOn(c, { "Endgame047", "Contracts" }),
	}
end

F.veteranCandidate = function(c, row)
	for _, cand in c.Endgame.VeteranCandidates do
		if `Veteran.Candidate.{cand.id}` == row.id then
			local live = {}
			for _, t in cand.templates or {} do
				if c.Contracts.ById[t] and c.Contracts.ById[t].veteran then
					table.insert(live, t)
				end
			end
			return {
				present = true,
				aspiration = cand.aspiration,
				templates = join(cand.templates),
				liveTemplates = join(live),
				open = cand.open or "",
				never = cand.never == true,
				flagOn = flagsOn(c, { "Endgame047", "Contracts" }),
			}
		end
	end
	return { present = false }
end

local SHARD_SOURCES = {
	["Shards.Level35"] = function(c)
		return c.Progression.ShardLevels[35], c.shardText.level, {}
	end,
	["Shards.Level60"] = function(c)
		return c.Progression.ShardLevels[60], c.shardText.level, {}
	end,
	["Shards.Level100"] = function(c)
		return c.Progression.ShardLevels[100], c.shardText.level, {}
	end,
	["Shards.Ascension"] = function(c)
		return c.Progression.ShardsPerAscension, c.shardText.asc, { "Ascension" }
	end,
	["Shards.GrimoireComplete"] = function(c)
		return c.Progression.ShardsGrimoireComplete, c.shardText.grimoire, {}
	end,
	["Shards.Veteran"] = function(c)
		return c.Endgame.Shards.PerContract, c.shardText.vet, { "Endgame047", "Contracts" }
	end,
}

F.shardSource = function(c, row)
	local fn = SHARD_SOURCES[row.id]
	if not fn then
		return { present = false }
	end
	local amount, hook, flags = fn(c)
	local out: { [string]: any } = {
		present = amount ~= nil,
		amount = amount or 0,
		grantHook = hook,
		flagOn = flagsOn(c, flags),
	}
	if row.id == "Shards.Veteran" then
		out.perWeek = c.Endgame.Shards.ContractsPerWeek
		-- OB-G-47: weeks of veteran contracts to a Divine lineage after Ascension X
		local divine = 0
		for _, m in c.EndgameRules.earnModel(10) do
			if m.rarity == "Divine" then
				divine = m.weeksAtX
			end
		end
		out.divineWeeks = divine
	end
	return out
end

local DUAL = { "UnlockRank", "Coefficient", "PrimaryCoefficient", "SourcePrefix", "ScoreWeight", "ScoreShareCap" }

F.dualRule = function(c, row)
	local Dual = c.Identity047.Dual
	local DL = c.DualLineage
	local key = string.match(row.id, "^Dual%.(%w+)$") or ""
	local flags = { "DualLineage047", "Identities", "Identity047" }
	local out: { [string]: any } = { present = true }
	if table.find(DUAL, key) then
		out.value = Dual[key]
		out.consumers = referencedBy(c, `Dual.{key}`, "src/shared/Config/Identity047.luau")
	end
	if key == "UnlockRank" then
		out.eligibleBelow = DL.eligible(Dual.UnlockRank - 1, false)
		out.eligibleAt = DL.eligible(Dual.UnlockRank, false)
	elseif key == "Coefficient" or key == "SourcePrefix" then
		-- every secondary numeric effect = its lineage value x the coefficient, once, own source
		local bad = 0
		for _, l in c.Lineages.List do
			local raw = c.IdentityStats.modifiers(l.id, nil, nil)
			local half = DL.secondaryModifiers(l.id)
			if #half ~= #raw then
				bad += 1
			end
			for i, m in half do
				local want = raw[i] and raw[i].value * Dual.Coefficient
				if not want or math.abs(m.value - want) > 1e-9 or m.source ~= `{Dual.SourcePrefix}{l.id}` then
					bad += 1
				end
			end
		end
		out.mismatches = bad
	elseif key == "PrimaryCoefficient" then
		-- the primary's modifiers are untouched by any secondary (all ordered pairs)
		local bad = 0
		for _, pair in DL.pairs() do
			local single = c.IdentityStats.modifiers(pair[1], nil, nil)
			local dual = DL.modifiers(pair[1], pair[2], nil, nil)
			for i, m in single do
				if dual[i].stat ~= m.stat or dual[i].value ~= m.value then
					bad += 1
				end
			end
		end
		out.mismatches = bad
	elseif key == "ScoreWeight" or key == "ScoreShareCap" then
		local lo, hi = math.huge, 0
		for _, pair in DL.pairs() do
			local f = c.EffectivePower.dualFactor(pair[1], pair[2])
			lo, hi = math.min(lo, f), math.max(hi, f)
		end
		out.factorMin = math.floor(lo * 1000 + 0.5) / 1000
		out.factorMax = math.floor(hi * 1000 + 0.5) / 1000
	elseif key == "Pairs" then
		-- different family only: 49 x 48 - 7 x 7 x 6
		local same = 0
		for _, a in c.Lineages.List do
			for _, b in c.Lineages.List do
				if a.family == b.family and DL.pairAllowed(a.id, b.id) then
					same += 1
				end
			end
		end
		out.value = #DL.pairs()
		out.sameFamilyAllowed = same
	elseif key == "Binary" then
		-- D04: a Flag stat is disabled on the secondary; lineages carry none today
		local flagStats, lineageFlags = {}, 0
		for _, stat in sortedKeys(c.GearStats.Rules) do
			if c.GearStats.Rules[stat] ~= "Add" and c.GearStats.Rules[stat] ~= "Mult" then
				table.insert(flagStats, `{stat}={DL.mode(stat)}`)
			end
		end
		for _, l in c.Lineages.List do
			for _, m in c.IdentityStats.modifiers(l.id, nil, nil) do
				if DL.mode(m.stat) ~= "numeric" then
					lineageFlags += 1
				end
			end
		end
		out.flagModes = table.concat(flagStats, ",")
		out.lineageFlagEffects = lineageFlags
	elseif key == "EarlyAccess" then
		-- founder A3: a MOCK entitlement only (A24 gates a live product)
		local product
		for _, p in c.Products.List do
			if p.sku == Dual.EarlyAccessEntitlement then
				product = p
			end
		end
		out.value = Dual.PaidEarlyAccess
		out.entitlement = Dual.EarlyAccessEntitlement
		out.product = if product then `{product.kind}:{product.cap}` else ""
		out.productPower = product ~= nil and product.power ~= nil
		out.consumers = referencedBy(c, "Dual.EarlyAccessEntitlement", "src/shared/Config/Identity047.luau")
		table.insert(flags, "Monetization")
	else
		return { present = false }
	end
	out.flagOn = flagsOn(c, flags)
	return out
end

-- ===== API =====

function Catalogue.facts(Runtime: any, row: any): { [string]: any }
	local c = load(Runtime)
	local fn = assert(F[row.family], `Catalogue047G: unknown family {row.family}`)
	return fn(c, row)
end

Catalogue.ShardSources = sortedKeys(SHARD_SOURCES)
Catalogue.DualRules = { "Dual.Binary", "Dual.EarlyAccess", "Dual.Pairs" }
for _, key in DUAL do
	table.insert(Catalogue.DualRules, `Dual.{key}`)
end
table.sort(Catalogue.DualRules)

-- every runtime id per family (a runtime record no catalogue row names is a finding)
function Catalogue.index(Runtime: any): { [string]: { string } }
	local c = load(Runtime)
	local out: { [string]: { string } } = {
		masteryRecord = {},
		mastery = {},
		collection = {},
		collectionEntry = {},
		achievement = {},
		journey = {},
		ladder = {},
		lineage = {},
		path = {},
		endgameProject = {},
		pathJourney = {},
		title = {},
		veteran = {},
		veteranCandidate = {},
		shardSource = table.clone(Catalogue.ShardSources),
		dualRule = table.clone(Catalogue.DualRules),
	}
	for _, r in c.Mastery.Records do
		table.insert(out.masteryRecord, r.id)
		for _, ch in r.choices do
			table.insert(out.mastery, ch.id)
		end
	end
	for _, col in c.Collections.Collections do
		table.insert(out.collection, col.id)
		for _, e in col.entries do
			table.insert(out.collectionEntry, e)
		end
	end
	for _, a in c.Collections.Achievements do
		table.insert(out.achievement, a.id)
	end
	for _, j in c.Collections.Journeys do
		table.insert(out.journey, j.id)
	end
	for _, l in c.Endgame.Ladders do
		table.insert(out.ladder, l.id)
	end
	for _, l in c.Lineages.List do
		table.insert(out.lineage, l.displayName)
	end
	for _, p in c.Paths.List do
		table.insert(out.path, p.id)
	end
	for _, p in c.GearProjects.List do
		table.insert(out.endgameProject, p.id)
	end
	for _, j in c.PathJourneys.List do
		table.insert(out.pathJourney, j.id)
	end
	for id in c.Collections.Titles do
		table.insert(out.title, id)
	end
	for _, t in c.Contracts.List do
		if t.veteran then
			table.insert(out.veteran, t.id)
		end
	end
	for _, cand in c.Endgame.VeteranCandidates do
		table.insert(out.veteranCandidate, `Veteran.Candidate.{cand.id}`)
	end
	for _, list in out do
		table.sort(list)
	end
	return out
end

local function fmt(v: any): string
	if type(v) == "number" then
		if v == math.floor(v) and math.abs(v) < 1e15 then
			return string.format("%d", v)
		end
		return string.format("%.6g", v)
	end
	return tostring(v)
end

function Catalogue.canon(t: { [string]: any }): string
	local keys = {}
	for k in t do
		table.insert(keys, k)
	end
	table.sort(keys)
	local parts = {}
	for _, k in keys do
		table.insert(parts, `{k}={fmt(t[k])}`)
	end
	return table.concat(parts, ";")
end

-- Does `text` name `id` as a whole id (not as the prefix of a longer id such
-- as GDE.Mastery.Fireball inside GDE.Mastery.Fireball.A)? Used for G-BENCH
-- records (the same rule as tools/audit/g047_catalogue.py `names`).
function Catalogue.names(text: string, id: string): boolean
	local from = 1
	while true do
		local i, j = string.find(text, id, from, true)
		if not i then
			return false
		end
		local before = if i > 1 then string.sub(text, i - 1, i - 1) else ""
		local after = string.sub(text, j + 1, j + 1)
		local after2 = string.sub(text, j + 2, j + 2)
		local okBefore = not string.match(before, "[%w_%.]")
		local okAfter = not string.match(after, "[%w_]") and not (after == "." and string.match(after2, "[%w_]"))
		if okBefore and okAfter then
			return true
		end
		from = i + 1
	end
end

return Catalogue
