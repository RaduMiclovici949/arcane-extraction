--!strict
-- 0.47 F catalogue audit (founder FA-0.47-03): the runtime side of every
-- Chapter F catalogue row. Shared by tools/audit/f047_catalogue.luau (the
-- dump that tools/audit/f047_catalogue.py compares with the bible) and
-- tests/Catalogue047F.spec.luau (which recomputes every row's facts and
-- checks them against tests/fixtures/Catalogue047F.json on every run).
-- Same design as tests/lib/Catalogue047E.
--
-- facts(row) -> a FLAT table: string keys, values string | number | boolean
-- (lists are joined with ","), so a JSON round trip is lossless. A missing
-- runtime record gives { present = false }; a record the founder blocked
-- (FA-0.47-09 fishing; FA-0.47-11 the removed public neighborhood facilities)
-- gives { present = false, blocked = true, ... } with the facts that prove no
-- substitute exists.
--   index()  -> the runtime ids of every family (to catch runtime records
--               that no bible record names)
--   canon(t) -> one deterministic string of a facts table

local fs = require("@lune/fs")

local Catalogue = {}

local SHARED = "ReplicatedStorage/Shared/"
local SERVER = "ServerScriptService/Server/"

local ctx: any = nil

local function read(path: string): string
	return fs.readFile(path)
end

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

local function sortedKeys(t: { [string]: any }): { string }
	local keys = {}
	for k in t do
		table.insert(keys, k)
	end
	table.sort(keys)
	return keys
end

local function load(Runtime: any): any
	if ctx then
		return ctx
	end
	local c: any = {}
	local function S(name: string): any
		return Runtime.require(SHARED .. name)
	end
	c.Items = S("Config/Items")
	c.Grimoire = S("Config/Grimoire")
	c.Crafting = S("Config/Crafting")
	c.Recipes047F = S("Config/Recipes047F")
	c.QuestCrafts = S("Config/QuestCrafts047")
	c.Research = S("Config/Research")
	c.Research047 = S("Config/Research047")
	c.Gathering = S("Config/Gathering047")
	c.Sinks = S("Config/MaterialSinks047")
	c.Restoration = S("Config/Restoration047")
	c.Gardening = S("Config/Gardening047")
	c.Professions = S("Config/Professions047")
	c.Rooms = S("Config/PropertyRooms047")
	c.Furniture047 = S("Config/Furniture047")
	c.Furniture = S("Config/Furniture")
	c.HomeSites = S("Config/HomeSites047")
	c.Exploration = S("Config/Exploration047")
	c.Features = S("Config/Features")
	c.Buildings = S("Config/Buildings")
	c.Cosmetics = S("Config/Cosmetics")
	c.Quests047 = S("Config/Quests047")
	c.LootTables = S("Config/LootTables")
	c.Shops = S("Config/Shops")
	c.SiteCounters = S("Config/SiteCounters047")
	c.Caravans = S("Config/Caravans047")
	c.FieldKit = S("Config/FieldKit047")
	c.BossMaterials = S("Config/BossMaterials047")
	c.Traits = S("Config/Traits")
	c.Crafted047F = S("Config/Items/Crafted047F")
	c.Acquisition = S("Config/AcquisitionSources")
	c.Knowledge = S("Util/ResearchKnowledge")
	c.FurnitureRules = S("Util/FurnitureRules")
	c.SchoolStudy = S("Util/SchoolStudy")
	c.SchoolConfig = S("Config/SchoolStudy")
	c.GardenRules = S("Util/GardenRules")
	c.RestorationRules = S("Util/RestorationRules")
	c.KitRules = Runtime.require(SERVER .. "Util/CraftedKitRules")
	c.Catalog = Runtime.require(SERVER .. "Util/AuthoredCatalog")
	c.Roster = Runtime.require(SERVER .. "Config/NpcRoster047")

	-- client station windows / actions (a booth is live when a controller handles it)
	c.handlers = {}
	for _, text in sources("src/client") do
		for _, pattern in { ':window%("(%w+)"', ':action%("(%w+)"', 'stationType = "(%w+)"' } do
			for name in string.gmatch(text, pattern) do
				c.handlers[name] = true
			end
		end
	end
	-- profession xp hooks: the outcome sources a committed server path credits
	local server = sources("src/server")
	c.server = server
	c.credits = {}
	for _, text in server do
		for source in string.gmatch(text, 'ProfessionService:Credit%(player, "(%a+)"') do
			c.credits[source] = true
		end
	end
	local gather = server["src/server/Services/Map/GatherService.luau"] or ""
	for source in string.gmatch(gather, 'finish%(player, spot, "(%a+)"') do
		c.credits[source] = true
	end
	if string.find(gather, "finish(player, spot, GatherRules.workTrack(work)", 1, true) then
		local rules = server["src/server/Util/GatherRules.luau"] or ""
		local a, b = string.match(rules, 'workTrack.-return if work%.task then "(%a+)" else "(%a+)"')
		if a then
			c.credits[a] = true
			c.credits[b :: string] = true
		end
	end
	c.fieldRecipe = string.find(
		server["src/server/Services/Common/CraftingService.luau"] or "",
		"function CraftingService:FinishFieldRecipe",
		1,
		true
	) ~= nil and string.find(
		server["src/server/Util/AuthoredFieldQuests.luau"] or "",
		"Shared.Config.QuestCrafts047",
		1,
		true
	) ~= nil and string.find(server["src/server/Util/AuthoredFieldQuests.luau"] or "", ":FinishFieldRecipe(", 1, true) ~= nil
	-- FA-0.47-11: the home Workshop restores stash items (the CraftingWindow
	-- Restoration button + GardenService's Workshop station)
	local garden = server["src/server/Services/Neighborhood/GardenService.luau"] or ""
	c.workshopRestore = string.find(garden, 'restore = "Workshop"', 1, true) ~= nil
		and string.find(garden, "RestorationRules.workshopProfiles", 1, true) ~= nil
		and c.handlers.Workshop == true
		and string.find(
				read("src/client/Controllers/Neighborhood/HomeStationsController.luau"),
				"restore = true",
				1,
				true
			)
			~= nil
	c.quietZone = string.find(
		server["src/server/Services/Common/DuelService.luau"] or "",
		"Duel.QuietPavilion",
		1,
		true
	) ~= nil

	-- item sources (a live way to get the item) and consumers (what uses it up)
	c.sourcesOf = {}
	local function source(item: string, tag: string)
		c.sourcesOf[item] = c.sourcesOf[item] or {}
		if not table.find(c.sourcesOf[item], tag) then
			table.insert(c.sourcesOf[item], tag)
		end
	end
	c.consumersOf = {}
	local function consumer(item: string, tag: string)
		c.consumersOf[item] = c.consumersOf[item] or {}
		table.insert(c.consumersOf[item], tag)
	end
	for _, id in sortedKeys(c.Crafting.Recipes) do
		local recipe = c.Crafting.Recipes[id]
		-- a bible recipe counts once every input is live (Recipes047F.LiveOutputs)
		if recipe.facilityTier == nil or c.Recipes047F.LiveOutputs[recipe.output] then
			source(recipe.output, `recipe:{id}`)
		end
		for item in recipe.valuables or {} do
			consumer(item, `recipe:{id}`)
		end
	end
	for _, def in c.Research.List do
		for _, req in def.valuables do
			consumer(req.templateId, `research:{def.id}`)
		end
	end
	for _, node in c.Gathering.Nodes do
		source(node.item, `gather:{node.id}`)
	end
	for _, work in c.Gathering.Work do
		source(work.item, `work:{work.id}`)
	end
	for _, poolId in sortedKeys(c.LootTables.DistrictPools) do
		for _, entry in c.LootTables.DistrictPools[poolId].items do
			source(entry.id, `pool:{poolId}`)
		end
	end
	for _, list in { c.Shops.Tavern, c.Shops.Home } do
		for _, offer in list do
			if offer.templateId then
				source(offer.templateId, "shop")
			end
		end
	end
	for _, shop in sortedKeys(c.Shops.Vendor047) do
		for _, offer in c.Shops.Vendor047[shop] do
			if offer.templateId then
				source(offer.templateId, `vendor:{shop}:{offer.kind or "Buy"}`)
			end
		end
	end
	-- authored site counters (SiteCounterService; OB-E-20, OB-F-60)
	for _, counter in c.SiteCounters.List do
		for _, offer in counter.stock do
			source(offer.item, `counter:{counter.site}`)
		end
	end
	for _, caravan in c.Caravans.List do
		for _, item in caravan.stock do
			source(item, `caravan:{caravan.id}`)
		end
	end
	for _, cache in c.Restoration.Caches do
		source(cache.item, `cache:{cache.socket}`)
	end
	for _, sink in c.Sinks.List do
		consumer(sink.item, `sink:{sink.id}`)
	end
	for _, profile in c.Restoration.List do
		consumer(profile.input, `restore:{profile.id}`)
	end
	for _, profile in c.Gardening.List do
		consumer(profile.seed, `garden:{profile.id}`)
	end
	c.poolOf = {}
	for _, poolId in sortedKeys(c.LootTables.DistrictPools) do
		for _, entry in c.LootTables.DistrictPools[poolId].items do
			c.poolOf[entry.id] = c.poolOf[entry.id] or poolId
		end
	end
	c.blockedRecipe = {}
	for _, b in c.Recipes047F.Blocked do
		c.blockedRecipe[b.id] = b
	end
	c.blockedResearch = {}
	for _, b in c.Research047.Blocked do
		c.blockedResearch[b.id] = b
	end
	c.gameplay = c.Features.Profiles.Gameplay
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

-- "k=v,k=v" sorted by key (a recipe's materials / valuables)
local function pairsText(map: { [string]: number }?): string
	local out = {}
	for _, k in sortedKeys(map or {}) do
		table.insert(out, `{k}={(map :: any)[k]}`)
	end
	return table.concat(out, ",")
end

local function flagOn(c: any, flag: string): boolean
	return c.gameplay[flag] == true
end

local function grimoire(c: any, key: string): string
	return c.Grimoire.ChapterOf[key] or ""
end

local function live(c: any, id: string): boolean
	local t = c.Items[id]
	return t ~= nil and t.sourcePending ~= true
end

local function siteBuilt(c: any, siteId: string?): boolean
	return siteId ~= nil and c.Exploration.SiteById[siteId] ~= nil
end

local function roomOf(c: any, siteId: string, room: string): boolean
	local s = c.Exploration.SiteById[siteId]
	for _, r in (s and s.rooms) or {} do
		if r.id == room then
			return true
		end
	end
	return false
end

-- the inputs (stash items by template) with no live source, sorted
local function pending(c: any, items: { string }): string
	local out = {}
	for _, id in items do
		if not live(c, id) then
			table.insert(out, id)
		end
	end
	table.sort(out)
	return table.concat(out, ",")
end

-- FA-0.47-11: the runtime fields a removed public station would need
local PUBLIC_FIELDS = { "access", "publicStation", "publicStations", "mandatory" }
local function publicFields(entry: any): string
	local out = {}
	for _, k in PUBLIC_FIELDS do
		if entry[k] ~= nil then
			table.insert(out, k)
		end
	end
	return table.concat(out, ",")
end

-- a recipe made only at the player's own home facility (Workshop / Cauldron)
local function homeFacility(c: any, r: any): boolean
	return c.Crafting.Stations[r.where] ~= nil and c.Crafting.RegionalFacilities[r.where] == nil
end

-- ===== families =====

local F: { [string]: (any, any) -> { [string]: any } } = {}

F.recipe = function(c, row)
	local id = row.id
	local blocked = c.blockedRecipe[id]
	if blocked then
		-- FA-0.47-09: never built, never a substitute (no recipe, no output template)
		return {
			present = false,
			blocked = true,
			output = blocked.output,
			recipe = c.Crafting.Recipes[id] ~= nil,
			outputTemplate = c.Items[blocked.output] ~= nil,
			flagOn = true,
		}
	end
	local r = c.Crafting.Recipes[id]
	if not r then
		return { present = false }
	end
	local inputs = sortedKeys(r.valuables or {})
	local research = r.research and c.Research.ById[r.research]
	local station = r.where == "Tavern"
		or (c.Crafting.Stations[r.where] ~= nil and c.Buildings.ById[c.Crafting.Stations[r.where]] ~= nil)
		or c.Crafting.RegionalFacilities[r.where] ~= nil
	local output = c.Items[r.output]
	local ins = r.inscription
	return {
		present = true,
		output = r.output,
		count = r.count,
		where = r.where,
		tier = r.tier or (output and output.tier) or "",
		facilityTier = r.facilityTier or "",
		workshopLevel = r.workshopLevel or 0,
		gold = r.gold or 0,
		materials = pairsText(r.materials),
		valuables = pairsText(r.valuables),
		publicFields = publicFields(r),
		homeFacility = homeFacility(c, r),
		regional = c.Crafting.RegionalFacilities[r.where] ~= nil,
		research = r.research or "",
		researchOk = r.research == nil
			or (
				research ~= nil
				and research.unlock ~= nil
				and research.unlock.kind == "recipe_knowledge"
				and research.unlock.target == id
			),
		regionTier = r.regionTier or "",
		boss = r.boss or "",
		bossOk = r.boss == nil or grimoire(c, `Enemy:{r.boss}`) ~= "",
		quest = r.quest or "",
		questOk = r.quest == nil or c.Quests047.ById[r.quest] ~= nil,
		spell = if ins then ins.spell else "",
		starter = if ins then ins.starter else "",
		firstGold = if ins then ins.firstGold else "",
		knownGold = if ins then ins.knownGold else "",
		forge = r.forge or "",
		forgeOk = r.forge == nil or (c.BossMaterials.ByItem[r.forge] ~= nil and (r.valuables or {})[r.forge] ~= nil),
		outputKind = if output then output.kind else "",
		stationOk = station,
		outputTemplate = output ~= nil,
		outputLive = live(c, r.output),
		pendingInputs = pending(c, inputs),
		overflow = r.overflow == true,
		flagOn = true, -- hub crafting: neighborhood behaviour, no feature flag
	}
end

F.research = function(c, row)
	local id = row.id
	local blocked = c.blockedResearch[id]
	if blocked then
		return {
			present = false,
			blocked = true,
			research = c.Research.ById[id] ~= nil,
			recipe = c.Crafting.Recipes[blocked.recipe] ~= nil,
			outputTemplate = c.Items[blocked.output] ~= nil,
			flagOn = true,
		}
	end
	local def = c.Research.ById[id]
	if not def then
		return { present = false }
	end
	local inputs, counts = {}, {}
	for _, req in def.valuables do
		table.insert(inputs, req.templateId)
		counts[req.templateId] = (counts[req.templateId] or 0) + req.count
	end
	local out: { [string]: any } = {
		present = true,
		name = def.displayName,
		minHouseTier = def.minHouseTier,
		gold = def.gold,
		seconds = def.seconds,
		valuables = pairsText(counts),
		pendingInputs = pending(c, inputs),
		unlocksItem = def.unlocksItem or "",
		unlocksItemOk = def.unlocksItem == nil or c.Items[def.unlocksItem] ~= nil,
		unlocksSpellSlots = def.unlocksSpellSlots or "",
		publicFields = publicFields(def),
		flagOn = true, -- neighborhood research: no feature flag (home Arcane Library only)
	}
	-- a spell research row: public study at the Tavern School Archive (tier <= 2,
	-- founder FA-0.47-10) or home Arcane Library only
	if def.unlocksItem and string.sub(def.unlocksItem, 1, 6) == "Spell_" then
		local quote = c.SchoolStudy.quote(id)
		out.archive = if quote and quote.tier <= c.SchoolConfig.PublicMaxTier
			then "public"
			elseif quote then "home"
			else ""
	end
	local unlock = def.unlock
	if unlock then
		out.unlockKind = unlock.kind
		out.unlockTarget = unlock.target
		local key = c.Knowledge.grimoireKey(unlock.kind, unlock.target)
		if unlock.kind == "recipe_knowledge" then
			local recipe = c.Crafting.Recipes[unlock.target]
			out.targetOk = recipe ~= nil and recipe.research == id
			out.targetChapter = ""
		else
			out.targetChapter = if key then grimoire(c, key) else ""
			out.targetOk = out.targetChapter ~= ""
		end
		out.region = def.region or ""
		out.district = def.district or ""
		out.site = def.site or ""
		out.siteBuilt = siteBuilt(c, def.site)
		-- the field observation proof: the district's record stone stands
		out.recordStone = siteBuilt(c, `GDE.Site.{def.district}.2`)
		out.observation = def.observation or ""
		out.story = def.story or ""
		-- tier 3-4: a Laboratory experiment (refused for a save with no Laboratory)
		out.labGate = c.Knowledge.laboratory({}, def) ~= nil
		local lore = c.Research047.LoreBySource[id]
		out.lore = if lore then lore.id else ""
	end
	return out
end

F.lore = function(c, row)
	local e = c.Research047.LoreById[row.id]
	if not e then
		return { present = false }
	end
	local def = c.Research.ById[e.source]
	return {
		present = true,
		title = e.title,
		text = e.text,
		source = e.source,
		sourceBuilt = def ~= nil,
		sourceTarget = if def and def.unlock then def.unlock.target else "",
		chapter = grimoire(c, `Lore:{row.id}`),
		flagOn = true,
	}
end

F.questCraft = function(c, row)
	local contract = c.QuestCrafts.ByQuest[row.bind.quest]
	if not contract or contract.binding ~= row.id then
		return { present = false }
	end
	local quest = c.Catalog.Quests[contract.quest]
	local anchors = {}
	for _, req in (quest and quest.objective and quest.objective.requirements) or {} do
		if req.source == "craft.complete" and req.recipeBinding == contract.binding then
			table.insert(anchors, req.anchorId)
		end
	end
	return {
		present = true,
		quest = contract.quest,
		binding = contract.binding,
		input = contract.input,
		count = contract.count,
		anchors = join(contract.anchors),
		catalogQuest = quest ~= nil,
		catalogAnchors = table.concat(anchors, ","),
		consumer = c.fieldRecipe,
		flag = "AuthoredWorld",
		flagOn = flagOn(c, "AuthoredWorld"),
	}
end

F.gatherNode = function(c, row)
	local n = c.Gathering.NodeById[row.id]
	if not n then
		return { present = false }
	end
	return {
		present = true,
		item = n.item,
		district = n.district,
		site = n.site,
		respawn = n.respawn,
		quantity = n.quantity,
		siteBuilt = siteBuilt(c, n.site),
		roomBuilt = roomOf(c, n.site, c.Gathering.Room),
		itemTemplate = c.Items[n.item] ~= nil,
		itemLive = live(c, n.item),
		xpHook = c.credits.Gather == true,
		flag = c.Gathering.Flag,
		flagOn = flagOn(c, c.Gathering.Flag),
	}
end

F.workSource = function(c, row)
	local w = c.Gathering.WorkById[row.id]
	if not w then
		return { present = false }
	end
	local track = if w.task then "Task" else "Gather"
	return {
		present = true,
		source = w.source,
		item = w.item,
		district = w.district,
		site = w.site,
		quantity = w.quantity,
		conditions = join(w.conditions),
		siteBuilt = siteBuilt(c, w.site),
		roomBuilt = roomOf(c, w.site, c.Gathering.Room),
		itemTemplate = c.Items[w.item] ~= nil,
		itemLive = live(c, w.item),
		xpHook = c.credits[track] == true,
		flag = c.Gathering.Flag,
		flagOn = flagOn(c, c.Gathering.Flag),
	}
end

-- each bible `other_uses` id that does not consume this item (blocked fishing rows excluded)
local function unbound(c: any, item: string, uses: { string }?): string
	local out = {}
	for _, use in uses or {} do
		local ok = false
		local recipe = c.Crafting.Recipes[use]
		local research = c.Research.ById[use]
		if c.blockedRecipe[use] or c.blockedResearch[use] then
			ok = true
		elseif recipe then
			ok = (recipe.valuables or {})[item] ~= nil
		elseif research then
			for _, req in research.valuables do
				ok = ok or req.templateId == item
			end
		end
		if not ok then
			table.insert(out, use)
		end
	end
	return table.concat(out, ",")
end

F.sink = function(c, row)
	local s = c.Sinks.ById[row.id]
	if not s then
		return { present = false }
	end
	return {
		present = true,
		item = s.item,
		site = s.site,
		npc = s.npc,
		quantity = s.quantity,
		xp = s.xp,
		reputation = s.reputation,
		boss = s.boss or "",
		bossOk = s.boss == nil
			or (c.BossMaterials.ByItem[s.item] ~= nil and c.BossMaterials.ByItem[s.item].boss == s.boss),
		siteBuilt = siteBuilt(c, s.site),
		roomBuilt = roomOf(c, s.site, c.Sinks.Room),
		npcOk = c.Roster.ById[s.npc] ~= nil,
		itemTemplate = c.Items[s.item] ~= nil,
		itemLive = live(c, s.item),
		otherUnbound = unbound(c, s.item, row.bind.otherUses),
		xpHook = c.credits.Sink == true,
		flag = c.Professions.Flag,
		flagOn = flagOn(c, c.Professions.Flag),
	}
end

F.restoration = function(c, row)
	local p = c.Restoration.ById[row.id]
	if not p then
		return { present = false }
	end
	local workshop = false
	for _, profile in c.RestorationRules.workshopProfiles(p.region) do
		workshop = workshop or profile.id == p.id
	end
	local missing = {}
	for _, id in p.eligible do
		if c.Items[id] == nil then
			table.insert(missing, id)
		end
	end
	return {
		present = true,
		site = p.site,
		eligible = join(p.eligible),
		eligibleMissing = table.concat(missing, ","),
		input = p.input,
		inputQty = p.inputQty,
		fee = p.fee,
		receipt = p.receipt,
		siteBuilt = siteBuilt(c, p.site),
		roomBuilt = roomOf(c, p.site, c.Restoration.Room),
		inputLive = live(c, p.input),
		homeWorkshop = workshop and c.workshopRestore,
		xpHook = c.credits.Restore == true,
		flag = c.Professions.Flag,
		flagOn = flagOn(c, c.Professions.Flag),
	}
end

F.garden = function(c, row)
	local g = c.Gardening.ById[row.id]
	if not g then
		return { present = false }
	end
	local offered = table.find(c.GardenRules.offered(), g.id) ~= nil
	local seed = c.Items[g.seed]
	return {
		present = true,
		name = g.name,
		item = g.item,
		site = g.site,
		seed = g.seed,
		seedQty = g.seedQty,
		growth = g.growth,
		harvest = g.harvest,
		cap = g.cap,
		-- FA-0.47-11: grown in the home Greenhouse only, at a facility tier >= its seed tier
		siteStands = c.HomeSites.ById[g.site] ~= nil,
		greenhouseOnly = offered,
		facilityTier = if seed then seed.tier else "",
		greenhouseHandler = c.handlers.Greenhouse == true,
		itemLive = live(c, g.item),
		seedLive = live(c, g.seed),
		xpHook = c.credits.Garden == true,
		flag = c.Professions.Flag,
		flagOn = flagOn(c, c.Professions.Flag),
	}
end

-- The server paths with a ProfessionService:Rank( call site (not the
-- definition `function ProfessionService:Rank(`): the text before the call on
-- its line (from the line start, or from the previous call on the same line)
-- must not contain "function". The same for every profession row, so it is
-- computed once per catalogue context, one plain-find pass per line. (Same
-- rule as the former per-row `gmatch(text, "([^\n]-)ProfessionService:Rank%(")`,
-- whose unanchored lazy pattern rescanned every server file for every row and
-- took ~15 s of the spec.)
local function rankReadersOf(c: any): { string }
	if c.rankReaders then
		return c.rankReaders
	end
	local needle = "ProfessionService:Rank("
	local readers = {}
	for path, text in c.server do
		if string.find(text, needle, 1, true) then
			for line in string.gmatch(text, "[^\n]+") do
				local from = 1
				while true do
					local at = string.find(line, needle, from, true)
					if not at then
						break
					end
					local before = string.sub(line, from, at - 1)
					if not string.find(before, "function", 1, true) and not table.find(readers, path) then
						table.insert(readers, path)
					end
					from = at + #needle
				end
			end
		end
	end
	table.sort(readers)
	c.rankReaders = readers
	return readers
end

F.profession = function(c, row)
	local id = row.id
	for _, b in c.Professions.Blocked do
		if b.id == id then
			return {
				present = false,
				blocked = true,
				built = c.Professions.ById[id] ~= nil,
				retired = flagOn(c, "RetireFishing"),
				flagOn = true,
			}
		end
	end
	local t = c.Professions.ById[id]
	if not t then
		return { present = false }
	end
	local hooked, unhooked = {}, {}
	for _, source in sortedKeys(c.Professions.Sources) do
		if c.Professions.Sources[source] == t.key then
			table.insert(if c.credits[source] then hooked else unhooked, source)
		end
	end
	-- a rank 3 / 4 reward is live once some server path reads the rank
	local rankReaders = rankReadersOf(c)
	return {
		present = true,
		name = t.name,
		qualifying = t.qualifying,
		sourceKind = t.sourceKind,
		namespace = t.namespace,
		thresholds = join(t.thresholds),
		rewards = table.concat(t.rewards, "|"),
		xpSources = table.concat(hooked, ","),
		xpUnhooked = table.concat(unhooked, ","),
		titles = c.Cosmetics[`TitleProf{t.key}Collector`] ~= nil and c.Cosmetics[`TitleProf{t.key}Grandmaster`] ~= nil,
		rankReaders = table.concat(rankReaders, ","),
		flag = c.Professions.Flag,
		flagOn = flagOn(c, c.Professions.Flag),
	}
end

-- what makes each property room a function of the accepted house model
local ROOM_CONSUMERS: { [string]: { path: string, needle: string } } = {
	["GDE.Room.Library"] = {
		path = "src/server/Services/Neighborhood/ResearchService.luau",
		needle = "Research.BuildAnArcaneLibrary",
	},
	["GDE.Room.Laboratory"] = {
		path = "src/server/Services/Neighborhood/ResearchService.luau",
		needle = "laboratoryAllows",
	},
	["GDE.Room.Greenhouse"] = {
		path = "src/server/Services/Neighborhood/GardenService.luau",
		needle = "PropertyRooms.greenhouseSlots",
	},
	["GDE.Room.TrophyGallery"] = { path = "src/shared/Util/Placement.luau", needle = "Gallery" },
	["GDE.Room.Workshop"] = {
		path = "src/server/Services/Common/CraftingService.luau",
		needle = "Crafting.Stations[where]",
	},
}

F.room = function(c, row)
	local r = c.Rooms.ById[row.id]
	if not r then
		return { present = false }
	end
	local consumer = ROOM_CONSUMERS[row.id]
	local ok
	if consumer then
		ok = string.find(read(consumer.path), consumer.needle, 1, true) ~= nil
	else
		ok = c.handlers[r.name] == true -- a room with its own station window (Observatory)
	end
	return {
		present = true,
		name = r.name,
		cells = join(r.cells),
		capacity = r.capacity,
		building = r.building or "",
		buildingOk = r.building == nil or c.Buildings.ById[r.building] ~= nil,
		minHouseTier = r.minHouseTier,
		galleryCapacity = if row.id == "GDE.Room.TrophyGallery" then c.Furniture.Gallery.Capacity else "",
		consumer = ok,
		flagOn = true,
	}
end

local function furnitureRow(c: any, id: string): any
	local def = c.Furniture.Placeable[id]
	return def and def.row
end

F.finish = function(c, row)
	local r = furnitureRow(c, row.id)
	if not r or r.category ~= "finish" then
		return { present = false }
	end
	local quest = c.FurnitureRules.questOf(row.id)
	return {
		present = true,
		name = r.name,
		region = r.region,
		kind = r.kind,
		source = r.source,
		quest = quest or "",
		questOk = quest ~= nil and c.Quests047.ById[quest] ~= nil,
		greybox = c.FurnitureRules.greybox(row.id) ~= nil,
		flagOn = true,
	}
end

-- FA-0.47-11: the public station was removed; these facts prove nothing
-- stands in for it (no config, no site, no booth, nothing offered there)
F.publicStation = function(c, row)
	local named = 0
	for _, r in c.Crafting.Recipes do
		if r.publicStation == row.id or (r.publicStations and table.find(r.publicStations, row.id)) then
			named += 1
		end
	end
	for _, def in c.Research.List do
		if (def :: any).publicStation == row.id then
			named += 1
		end
	end
	local booth = false
	for _, s in c.HomeSites.List do
		for _, b in s.booths do
			booth = booth or (b :: any).publicStation ~= nil
		end
	end
	return {
		present = false,
		blocked = true,
		config = fs.isFile("src/shared/Config/PublicStations047.luau"),
		siteStands = c.HomeSites.ById[row.bind.site] ~= nil,
		booth = booth,
		named = named,
		flagOn = true,
	}
end

F.fishing = function(c, row)
	-- FA-0.47-09: never built, no substitute source
	return {
		present = false,
		blocked = true,
		template = c.Items[row.id] ~= nil,
		gathered = c.Gathering.LiveItems[row.id] == true,
		retired = flagOn(c, "RetireFishing"),
		flagOn = true,
	}
end

local function crafted(c: any, id: string): any
	for _, t in c.Crafted047F do
		if t.id == id then
			return t
		end
	end
	return nil
end

F.item = function(c, row)
	local id = row.id
	local t = c.Items[id]
	if row.bind.blocked then
		-- a fishing bait the F data names (FA-0.47-09): never a template, no substitute
		return {
			present = false,
			blocked = true,
			template = t ~= nil,
			sources = join(c.sourcesOf[id]),
			flagOn = true,
		}
	end
	if not t or not crafted(c, id) then
		return { present = false }
	end
	local use, flag = "", ""
	local cons = t.consumable
	if t.kind == "Consumable" and cons then
		if c.FieldKit.Effects[cons.effect] then
			use, flag = `effect:{cons.effect}`, "FieldKit047"
		elseif c.KitRules.handles(cons) then
			use = `effect:{cons.effect}`
		end
	elseif t.kind == "Tool" and t.appraises then
		use, flag = `lens:{t.appraises}:{join(t.appraiseScope)}`, "RareProvenance"
	elseif (t.kind == "Wand" or t.kind == "Trinket" or t.kind == "Armor") and t.trait then
		local trait = c.Traits[t.trait]
		use = if trait and trait.crafted then `trait:{t.trait}` else ""
	elseif t.kind == "Broom" and t.broom then
		use = "broom"
	elseif t.kind == "Material" then
		local n = #(c.consumersOf[id] or {})
		use = if n > 0 then `material:{n}` else ""
	end
	-- the bible acquisition records of this item (Config/AcquisitionSources) that
	-- are not live: a live item with one is sold / given by a stand-in route
	local authored = {}
	for _, s in c.Acquisition.Sources do
		if s.item == id and s.status ~= "bound" then
			table.insert(authored, s.id)
		end
	end
	table.sort(authored)
	return {
		present = true,
		name = t.displayName,
		kind = t.kind,
		tier = t.tier,
		rarity = t.rarity or "",
		authoredPending = table.concat(authored, ","),
		sourcePending = t.sourcePending == true,
		sources = join(c.sourcesOf[id]),
		consumers = #(c.consumersOf[id] or {}),
		use = use,
		grimoire = grimoire(c, id),
		flag = flag,
		flagOn = flag == "" or flagOn(c, flag),
	}
end

F.furniture = function(c, row)
	local id = row.id
	local r = furnitureRow(c, id)
	if not r or r.category ~= "furniture" then
		return { present = false }
	end
	local quest = c.FurnitureRules.questOf(id)
	local binding = false
	if r.source == "loot" then
		binding = c.poolOf[id] == r.sourceId
	elseif r.source == "craft" then
		local recipe = c.Crafting.Recipes[r.sourceId]
		binding = recipe ~= nil and recipe.output == id
	elseif r.source == "quest" then
		binding = quest ~= nil and c.Quests047.ById[quest] ~= nil
	elseif r.source == "special" then
		binding = (quest ~= nil and c.Quests047.ById[quest] ~= nil) or c.Restoration.CacheItems[id] == true
	end
	-- obtainable: a rights-based piece (quest / commission) by its quest; a bag
	-- piece (loot / recipe / cache) through a live item template
	local rights = quest ~= nil
	return {
		present = true,
		name = r.name,
		region = r.region,
		tier = r.tier,
		rarity = r.rarity,
		slots = r.slots,
		kind = r.kind,
		source = r.source,
		sourceId = r.sourceId,
		binding = binding,
		quest = quest or "",
		obtainable = if rights then binding else live(c, id),
		itemTemplate = c.Items[id] ~= nil,
		placeable = c.Furniture.Placeable[id] ~= nil,
		greybox = c.FurnitureRules.greybox(id) ~= nil,
		flagOn = true,
	}
end

F.homeBrief = function(c, row)
	local s = c.HomeSites.ById[row.id]
	if row.bind.blocked then
		-- FA-0.47-11: a removed public facility brief: not in the neighborhood
		return { present = false, blocked = true, built = s ~= nil, flagOn = true }
	end
	if not s then
		return { present = false }
	end
	local booths, unhandled = {}, {}
	for _, b in s.booths do
		table.insert(booths, b.station)
		if not c.handlers[b.station] then
			table.insert(unhandled, b.station)
		end
	end
	return {
		present = true,
		name = s.name,
		kind = s.kind,
		hub = s.hub,
		booths = table.concat(booths, ","),
		unhandled = table.concat(unhandled, ","),
		quiet = s.quiet == true,
		quietZone = s.quiet ~= true or c.quietZone,
		flagOn = true, -- neighborhood layout: no feature flag
	}
end

-- ===== API =====

function Catalogue.facts(Runtime: any, row: any): { [string]: any }
	local c = load(Runtime)
	local fn = assert(F[row.family], `Catalogue047F: unknown family {row.family}`)
	return fn(c, row)
end

-- every runtime id per family (a runtime record no bible row names is a finding)
function Catalogue.index(Runtime: any): { [string]: { string } }
	local c = load(Runtime)
	local out: { [string]: { string } } = {
		recipe = {},
		research = {},
		lore = {},
		questCraft = {},
		gatherNode = {},
		workSource = {},
		sink = {},
		restoration = {},
		garden = {},
		profession = {},
		room = {},
		finish = {},
		publicStation = {},
		item = {},
		furniture = {},
		homeBrief = {},
	}
	for id in c.Crafting.Recipes do
		-- C02 runestone recipes (Config/Runestones) are Chapter C content, not Recipes_201
		if string.sub(id, 1, 10) ~= "Runestone_" then
			table.insert(out.recipe, id)
		end
	end
	for id in c.blockedRecipe do
		table.insert(out.recipe, id)
	end
	for _, def in c.Research.List do
		table.insert(out.research, def.id)
	end
	for id in c.blockedResearch do
		table.insert(out.research, id)
	end
	for _, e in c.Research047.Lore do
		table.insert(out.lore, e.id)
	end
	for _, q in c.QuestCrafts.List do
		table.insert(out.questCraft, q.binding)
	end
	for _, n in c.Gathering.Nodes do
		table.insert(out.gatherNode, n.id)
	end
	for _, w in c.Gathering.Work do
		table.insert(out.workSource, w.id)
	end
	for _, s in c.Sinks.List do
		table.insert(out.sink, s.id)
	end
	for _, p in c.Restoration.List do
		table.insert(out.restoration, p.id)
	end
	for _, g in c.Gardening.List do
		table.insert(out.garden, g.id)
	end
	for _, t in c.Professions.List do
		table.insert(out.profession, t.id)
	end
	for _, b in c.Professions.Blocked do
		table.insert(out.profession, b.id)
	end
	for _, r in c.Rooms.List do
		table.insert(out.room, r.id)
	end
	for _, r in c.Furniture047 do
		if r.category == "finish" then
			table.insert(out.finish, r.id)
		elseif r.category == "furniture" then
			table.insert(out.furniture, r.id)
		end
	end
	for _, t in c.Crafted047F do
		table.insert(out.item, t.id)
	end
	for _, s in c.HomeSites.List do
		table.insert(out.homeBrief, s.id)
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

-- The F-BENCH text that still counts as runtime evidence: a section whose
-- first line under its heading is the "Superseded by FA-0.47-11" marker
-- verified a facility the founder removed, so it is skipped (with its
-- heading) up to the next heading (the same rule as tools/audit/f047_catalogue.py `evidence`).
function Catalogue.evidence(text: string): string
	local out = {}
	local skip, heading = false, false
	for _, line in string.split(text, "\n") do
		if string.sub(line, 1, 1) == "#" then
			skip, heading = false, true
			table.insert(out, line)
			continue
		end
		if heading and string.match(line, "%S") then
			heading = false
			if string.sub(line, 1, 28) == "> **Superseded by FA-0.47-11" then
				skip = true
				table.remove(out) -- its heading names the removed facility too
			end
		end
		if not skip then
			table.insert(out, line)
		end
	end
	return table.concat(out, "\n")
end

-- Does `text` name `id` as a whole id (not as the prefix of a longer id such
-- as GDE.Site.H.HOME.1 inside GDE.Site.H.HOME.10)? Used for F-BENCH records.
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
