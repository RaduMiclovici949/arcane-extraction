--!strict
-- 0.47 E catalogue audit (founder FA-0.47-03): the runtime side of every
-- catalogue row. Shared by tools/audit/e047_catalogue.luau (the dump that
-- tools/audit/e047_catalogue.py compares with the bible) and
-- tests/Catalogue047E.spec.luau (which recomputes every row's facts and
-- checks them against tests/fixtures/Catalogue047E.json on every run).
--
-- facts(row) -> a FLAT table: string keys, values string | number | boolean
-- (lists are joined with ","), so a JSON round trip is lossless. A missing
-- runtime record gives { present = false }.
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

local function load(Runtime: any): any
	if ctx then
		return ctx
	end
	local c: any = {}
	local function S(name: string): any
		return Runtime.require(SHARED .. name)
	end
	c.Items = S("Config/Items")
	c.Guards = S("Config/Guards")
	c.Grimoire = S("Config/Grimoire")
	c.Enemies047 = S("Config/Enemies047")
	c.Bosses047 = S("Config/Bosses047")
	c.Encounters = S("Config/Encounters")
	c.BossPools = S("Config/BossPools")
	c.BossGear = S("Config/BossGear047")
	c.BossMaterials = S("Config/BossMaterials047")
	c.Events047 = S("Config/Events047")
	c.World = S("Config/World")
	c.Hazards = S("Config/NaturalHazards047")
	c.Caravans = S("Config/Caravans047")
	c.Wildlife = S("Config/Wildlife047")
	c.Bestiary = S("Config/Bestiary047")
	c.Quests047 = S("Config/Quests047")
	c.Exploration = S("Config/Exploration047")
	c.HomeSites = S("Config/HomeSites047") -- 0.47 F housing (OB-F-02)
	c.Furniture = S("Config/Furniture") -- 0.47 F housing (OB-F-08 displays)
	c.LootTables = S("Config/LootTables")
	c.Crafting = S("Config/Crafting") -- 0.47 F recipes (special loot path Recipe)
	c.SpecialLoot = S("Config/SpecialLoot047")
	c.Unidentified = S("Config/Unidentified047")
	c.FieldKit = S("Config/FieldKit047")
	c.SiteCounters = S("Config/SiteCounters047")
	c.ItemSeams = S("Config/ItemSeams047")
	c.Shops = S("Config/Shops")
	c.Cosmetics = S("Config/Cosmetics")
	c.BossBodies = S("Config/BossBodies047")
	c.Features = S("Config/Features")
	c.BossGearRules = S("Util/BossGearRules")
	c.EnemyFamilies = Runtime.require(SERVER .. "Util/EnemyFamilies")
	c.Catalog = Runtime.require(SERVER .. "Util/AuthoredCatalog")
	c.BossJackpot = Runtime.require(SERVER .. "Util/BossJackpot")
	c.EventLink = Runtime.require(SERVER .. "Util/EventLink047")

	-- server sources read as text (they need Players / workspace to load)
	local world = read("src/server/Util/AuthoredWorld.luau")
	local block = assert(string.match(world, "local enemyTypes: { %[string%]: string } = {(.-)\n}"))
	c.enemyTypes = {}
	for mechanic, guard in string.gmatch(block, '(%a+) = "(%w+)"') do
		c.enemyTypes[mechanic] = guard
	end
	local families = read("src/server/Enemies/Families.luau")
	local handlers = assert(string.match(families, "Families%.Handlers = {(.-)\n}"))
	c.handlers = {}
	for name in string.gmatch(handlers, "\n\t(%a+) = ") do
		c.handlers[name] = true
	end
	local field = read("src/server/Util/DistrictEventField047.luau")
	c.verbs = {}
	for verb in string.gmatch(field, "\nverbs%.(%a+) = function") do
		c.verbs[verb] = true
	end
	c.arena = read("src/server/Util/AuthoredArena.luau")
	c.gearProjects = read("src/shared/Config/GearProjects.luau")
	c.hollowmere = read("src/shared/Config/Layouts/Hollowmere.luau")

	-- derived indexes
	c.dropPools = {}
	for _, template in c.Items do
		if template.dropPool then
			c.dropPools[template.dropPool] = true
		end
	end
	-- catalog regional pools (H.P1 ...): LootRoll's regional slot (Catalog.Regions lootPools)
	for _, region in c.Catalog.Regions do
		for _, pool in region.lootPools or {} do
			if c.Items[pool.localItem] then
				c.dropPools[pool.id] = true
			end
		end
	end
	c.sockets = {}
	for _, site in c.Exploration.Sites do
		for _, socket in site.sockets or {} do
			c.sockets[socket.id] = site.id
		end
	end
	c.poolOf = {} -- item id -> first district pool that lists it
	for poolId, pool in c.LootTables.DistrictPools do
		for _, entry in pool.items do
			c.poolOf[entry.id] = c.poolOf[entry.id] or poolId
		end
	end
	-- 0.47 F recipes: output id -> a live bible recipe making it; boss material -> its forge
	c.recipeOf, c.forgeOf = {}, {}
	local liveOutputs = S("Config/Recipes047F").LiveOutputs
	for recipeId, recipe in c.Crafting.Recipes do
		if liveOutputs[recipe.output] and recipe.facilityTier then
			c.recipeOf[recipe.output] = recipeId
		end
		if recipe.forge then
			c.forgeOf[recipe.forge] = recipeId
		end
	end
	c.shopOf = {}
	for _, list in { c.Shops.Tavern, c.Shops.Home } do
		for _, offer in list do
			if offer.templateId then
				c.shopOf[offer.templateId] = "Shop"
			end
		end
	end
	for shop, list in c.Shops.Vendor047 do
		for _, offer in list do
			if offer.templateId then
				c.shopOf[offer.templateId] = `Vendor047.{shop}:{offer.kind or "Buy"}`
			end
		end
	end
	c.stepById = {}
	for _, quest in c.Quests047.List do
		for index, step in quest.steps do
			c.stepById[step.id] = { quest = quest, step = step, index = index }
		end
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

local function num(value: any): any
	if type(value) == "number" then
		return value
	end
	return if value == nil then "" else value
end

local function grimoire(c: any, key: string): string
	return c.Grimoire.ChapterOf[key] or ""
end

local function siteBuilt(c: any, siteId: string?): boolean
	return siteId ~= nil and c.Exploration.SiteById[siteId] ~= nil
end

-- "<site>.<room>" when that built site has that room, else "unresolved:<exit>"
local function exitAnchor(c: any, exit: string?): string
	local siteId, roomId = string.match(exit or "", "^(.+)%.([%w_]+)$")
	local site = siteId and c.Exploration.SiteById[siteId]
	for _, room in (site and site.rooms or {}) :: { any } do
		if room.id == roomId then
			return exit :: string
		end
	end
	return `unresolved:{exit or ""}`
end

local function flagOn(c: any, flag: string): boolean
	return c.gameplay[flag] == true
end

local function listed(list: { any }, item: string): boolean
	for _, row in list do
		if row.item == item then
			return true
		end
	end
	return false
end

-- ===== families =====

local F: { [string]: (any, any) -> { [string]: any } } = {}

F.enemy = function(c, row)
	local id = row.id
	local rec = c.Catalog.Enemies[id]
	if rec then
		local guardType = c.enemyTypes[rec.mechanic] or ""
		-- OB-E-29: its own behavior binding (family handler, shaped tell, counter)
		local binding = c.Enemies047.CatalogById[id]
		return {
			present = true,
			source = "catalog",
			name = rec.name,
			region = rec.region,
			habitat = rec.habitat,
			mechanic = rec.mechanic,
			telegraph = rec.telegraph,
			counter = rec.counter,
			pool = rec.dropPool,
			poolLive = c.dropPools[rec.dropPool] == true,
			guardType = guardType,
			guardOk = c.Guards[guardType] ~= nil,
			bestiary = grimoire(c, `Enemy:{id}`),
			flag = "AuthoredWorld",
			flagOn = flagOn(c, "AuthoredWorld"),
			family = if binding then binding.family else "",
			handler = binding ~= nil and c.handlers[binding.family] == true,
			bindingOk = binding ~= nil
				and binding.telegraph == rec.telegraph
				and binding.counter == rec.counter
				and binding.pool == rec.dropPool
				and c.EnemyFamilies.validateBinding(binding) == nil,
			bindingFlagOn = flagOn(c, "Enemies047"),
		}
	end
	local e = c.Enemies047.ById[id]
	if not e then
		return { present = false }
	end
	local guard = c.Guards[id]
	return {
		present = true,
		source = "Enemies047",
		name = e.name,
		region = e.region,
		district = e.district,
		family = e.family,
		habitat = e.habitat,
		habitatBuilt = siteBuilt(c, e.habitat),
		hp = e.stats.hp,
		damage = e.stats.damage,
		telegraph = e.stats.telegraph,
		cooldown = e.stats.cooldown,
		leash = e.stats.leash,
		rare = join(e.rare),
		pool = e.pool,
		poolLive = c.LootTables.DistrictPools[e.pool] ~= nil,
		poolItems = c.LootTables.DistrictPools[e.pool] and #c.LootTables.DistrictPools[e.pool].items or 0,
		handler = c.handlers[e.family] == true,
		guardHp = num(guard and guard.health),
		guardDamage = num(guard and guard.damage),
		guardFamily = (guard and guard.family) or "",
		bestiary = grimoire(c, `Enemy:{id}`),
		flag = "Enemies047",
		flagOn = flagOn(c, "Enemies047"),
	}
end

F.elite = function(c, row)
	local e = c.Enemies047.EliteById[row.id]
	if not e then
		return { present = false }
	end
	local users = 0
	for _, enemy in c.Enemies047.List do
		if table.find(enemy.rare, row.id) then
			users += 1
		end
	end
	return {
		present = true,
		telegraph = e.telegraph,
		mechanic = e.mechanic,
		counter = e.counter,
		hpPct = num(e.hpPct),
		damagePct = num(e.damagePct),
		speedPct = num(e.speedPct),
		users = users,
		chance = c.Enemies047.EliteChance,
		flag = "Enemies047",
		flagOn = flagOn(c, "Enemies047"),
	}
end

local HOOKED = { warning = true, hold = true, lure = true, turn = true, cover = true, match = true, sequence = true }

F.boss = function(c, row)
	local id = row.id
	local summon = c.Bosses047.SummonByBoss[id]
	local wander = nil
	for _, variant in c.Bosses047.Wandering do
		if variant.boss == id then
			wander = variant
		end
	end
	local common = {
		respawn = num(c.Encounters.RespawnSecondsByBoss[id]),
		summon = summon and summon.id or "",
		ritual = summon and summon.ritual or "",
		ritualBuilt = summon ~= nil and c.Exploration.RiteById[summon.ritual] ~= nil,
		pool = (c.BossPools.Signature.ByBoss[id] and c.BossPools.Signature.ByBoss[id].id) or "",
		bestiary = grimoire(c, `Enemy:{id}`),
		wandering = wander and wander.id or "",
		wanderRoute = wander and join(wander.route) or "",
		wanderEvent = wander and wander.event or "",
		wanderEventLive = wander ~= nil and c.Events047.ById[wander.event] ~= nil,
		wanderLinked = wander ~= nil and c.EventLink.Wander[wander.event] == wander.id,
		wanderChance = wander and wander.chance or "",
		seal = c.BossGear.Seals[id] or "",
		-- OB-E-30a: its own greybox body (Config/BossBodies047, Enemies/BossBody; BossAssets drop-in);
		-- "" = still the shared Config/Guards stand-in body
		ownBody = (c.BossBodies.ById[id] and c.BossBodies.ById[id].silhouette) or "",
	}
	-- the challenge title (Util/BossRules047.challengeTitle: own title, else the inherited bible title)
	local titleId = (c.Bosses047.ById[id] and c.Bosses047.ById[id].title) or c.Bosses047.InheritedTitles[id] or ""
	common.title = titleId
	common.titleName = (c.Cosmetics[titleId] and c.Cosmetics[titleId].displayName) or ""
	local rec = c.Catalog.Bosses[id]
	if rec then
		local escaped = string.gsub(id, "%.", "%%.")
		local body = string.match(c.arena, `%["{escaped}"%] = encounter%((.-)%),\n`)
		local verbs = {}
		for verb in string.gmatch(body or "", '{ "(%a+)"') do
			table.insert(verbs, verb)
		end
		local distinct, hooked = true, #verbs == 3
		for i, verb in verbs do
			hooked = hooked and HOOKED[verb] == true
			for j = i + 1, #verbs do
				distinct = distinct and verbs[j] ~= verb
			end
		end
		local out: { [string]: any } = {
			present = true,
			source = "catalog",
			-- inherited arenas: Util/AuthoredArena.fixtures (the bible "marked public recovery lane" + gate)
			exit = "AuthoredArena.fixtures",
			body = string.match(body or "", '^%s*"(%w+)"') or "",
			name = rec.name,
			region = rec.region,
			arena = rec.arena,
			phases = #rec.phases,
			stageVerbs = join(verbs),
			phasesDistinct = distinct,
			challenge = hooked,
			flag = "Encounters",
			flagOn = flagOn(c, "Encounters") and flagOn(c, "Bosses047"),
		}
		for k, v in common do
			out[k] = v
		end
		return out
	end
	local b = c.Bosses047.ById[id]
	if not b then
		return { present = false }
	end
	local verbs, thresholds, distinct, challenge = {}, {}, true, true
	for _, phase in b.phases do
		table.insert(verbs, phase.mechanic.verb)
		table.insert(thresholds, phase.threshold)
		challenge = challenge and phase.mechanic ~= nil
	end
	for i = 1, #verbs do
		for j = i + 1, #verbs do
			distinct = distinct and verbs[i] ~= verbs[j]
		end
	end
	local out: { [string]: any } = {
		present = true,
		source = "Bosses047",
		body = b.enemy,
		name = b.name,
		region = b.region,
		district = b.district,
		family = b.family,
		habitat = b.habitat,
		habitatBuilt = siteBuilt(c, b.habitat),
		hp = b.stats.hp,
		damage = b.stats.damage,
		telegraph = b.stats.telegraphSeconds,
		cooldown = b.stats.cooldownSeconds,
		leash = b.stats.leash,
		phases = #b.phases,
		thresholds = join(thresholds),
		stageVerbs = join(verbs),
		phasesDistinct = distinct,
		challenge = challenge and c.Cosmetics[b.title] ~= nil,
		encounterBound = c.Encounters.ById[id] ~= nil,
		-- OB-E-31: the lane + gate face the bible exit room when its site is built
		-- (Util/BossRules047.exitRoom; unbuilt = fail closed, no arena)
		exit = exitAnchor(c, b.exit),
		flag = "Bosses047",
		flagOn = flagOn(c, "Bosses047") and flagOn(c, "Encounters"),
	}
	for k, v in common do
		out[k] = v
	end
	return out
end

F.bossPool = function(c, row)
	local pool = nil
	for _, p in c.BossPools.Signature.List do
		if p.id == row.id then
			pool = p
		end
	end
	if not pool then
		return { present = false }
	end
	local entries = {}
	for _, e in pool.entries do
		table.insert(
			entries,
			`{e.item}:{e.weight}{if e.requiresChallenge then ":C" else ""}{if e.excluded then ":X" else ""}`
		)
	end
	return {
		present = true,
		boss = pool.boss,
		denominator = pool.denominator,
		entries = table.concat(entries, ","),
		flag = "Bosses047",
		flagOn = flagOn(c, "Bosses047"),
	}
end

local function itemFacts(c: any, id: string): { [string]: any }
	local t = c.Items[id]
	if not t then
		return { template = false, seam = (c.ItemSeams[id] and c.ItemSeams[id].owner) or "" }
	end
	return {
		template = true,
		kind = t.kind,
		rarity = t.rarity or "",
		name = t.displayName,
		tier = t.tier or "",
		sourcePending = t.sourcePending == true,
		grimoire = grimoire(c, id),
		seam = (c.ItemSeams[id] and c.ItemSeams[id].owner) or "",
	}
end

F.bossReward = function(c, row)
	local id, boss = row.id, row.bind.boss
	local out = itemFacts(c, id)
	local t = c.Items[id]
	local plain = c.BossJackpot.signatureWeights(boss, false)
	local challenged = c.BossJackpot.signatureWeights(boss, true)
	local special = c.SpecialLoot.ById[id]
	local paths = {}
	if listed(plain, id) then
		table.insert(paths, "signature")
	elseif listed(challenged, id) then
		table.insert(paths, "challenge")
	end
	if special and special.path == "Jackpot" and special.source == boss then
		table.insert(paths, if special.challenge then "jackpot-challenge" else "jackpot")
	end
	out.paths = join(paths)
	-- 0.47 F housing (OB-F-08): a placeable display piece backed by this item
	local placeable = c.Furniture.Placeable[id]
	out.display = placeable ~= nil and placeable.display == true
	-- function / purpose (FA-0.47-05 / 06)
	local fn = ""
	if t then
		if t.kind == "Wand" or t.kind == "Armor" then
			fn = if t.trait and c.BossGear.Traits[t.trait] then `trait:{t.trait}` else ""
		elseif t.kind == "Material" then
			local m = nil
			for _, r in c.BossMaterials.List do
				if r.item == id then
					m = r
				end
			end
			if m then
				local uses = {}
				if string.find(c.gearProjects, `"{id}"`, 1, true) then
					table.insert(uses, "GearProjects")
				end
				for _, recipe in m.masterworks do
					table.insert(uses, recipe)
				end
				if c.forgeOf[id] then -- 0.47 F recipes: the OB-F-04 boss forge
					table.insert(uses, c.forgeOf[id])
				end
				fn = `material:{m.role}:{if #uses > 0 then table.concat(uses, "+") else m.gap or ""}`
				out.distinct = t.materialId == nil
			end
		elseif t.kind == "Valuable" then
			fn = `collectible:{if t.collection then "collection" else "value"}{if t.lore then "+lore" else ""}`
		end
	end
	out["function"] = fn
	out.flag = "Bosses047"
	out.flagOn = flagOn(c, "Bosses047")
	return out
end

F.bossMaterial = function(c, row)
	local id = row.id
	local out = itemFacts(c, id)
	local m = nil
	for _, r in c.BossMaterials.List do
		if r.item == id then
			m = r
		end
	end
	out.listed = m ~= nil
	if m then
		out.boss = m.boss
		out.role = m.role
		out.commission = m.commission.id
		out.commissionSite = m.commission.site
		out.masterworks = join(m.masterworks)
		out.gap = m.gap or ""
		out.dropped = listed((c.BossJackpot.signatureWeights(m.boss, false)), id)
	end
	out.distinct = c.Items[id] ~= nil and c.Items[id].materialId == nil
	out.gearProject = string.find(c.gearProjects, `"{id}"`, 1, true) ~= nil
	out.forge = c.forgeOf[id] or "" -- 0.47 F recipes (OB-F-04)
	out.flag = "Bosses047"
	out.flagOn = flagOn(c, "Bosses047")
	return out
end

F.witnessSeal = function(c, row)
	local boss = row.id
	local seal = c.BossGear.Seals[boss]
	if not seal then
		return { present = false }
	end
	local out = itemFacts(c, seal)
	out.present = true
	out.seal = seal
	local granted = c.BossGearRules.challengeRewards(boss, { [1] = true })
	out.challengeGrant = granted["1"] == seal
	out.notForNonChallenger = next(c.BossGearRules.challengeRewards(boss, {})) == nil
	out.consumer = c.BossGear.SealBoss[seal] == boss and c.BossGearRules.attuneTransaction ~= nil
	out.flag = "Bosses047"
	out.flagOn = flagOn(c, "Bosses047")
	return out
end

local function eventPoolLive(c: any, pool: string): boolean
	return c.LootTables.DistrictPools[pool] ~= nil or c.dropPools[pool] == true
end

-- bound items of a district pool (a catalog regional pool: its one local item)
local function poolItems(c: any, pool: string): number
	local district = c.LootTables.DistrictPools[pool]
	if district then
		return #district.items
	end
	return if c.dropPools[pool] then 1 else 0
end

F.event = function(c, row)
	if row.bind.kind == "inherited" then
		local rec = nil
		for _, r in c.Events047.Existing do
			if r.source == row.id then
				rec = r
			end
		end
		if not rec then
			return { present = false }
		end
		local variant = nil
		local event = c.Catalog.Events[rec.event]
		for _, v in (event and event.variants) or {} do
			if v.region == rec.region then
				variant = v
			end
		end
		return {
			present = true,
			runtime = rec.runtime,
			region = rec.region,
			district = rec.district,
			name = rec.name,
			reward = rec.reward,
			poolLive = eventPoolLive(c, rec.reward),
			poolItems = poolItems(c, rec.reward),
			runner = variant ~= nil and variant.name == rec.name and variant.district == rec.district,
			flag = "LivingWorld",
			flagOn = flagOn(c, "LivingWorld") and flagOn(c, "AuthoredWorld"),
		}
	end
	local def = c.Events047.ById[row.id]
	if not def then
		return { present = false }
	end
	local sites, verbs, targets, built, handled, forced = {}, {}, {}, true, true, def.chain
	for _, phase in def.phases do
		table.insert(sites, phase.site)
		table.insert(targets, phase.target)
		table.insert(verbs, phase.verb)
		built = built and siteBuilt(c, phase.site)
		handled = handled and c.verbs[phase.verb] == true
		forced = forced or phase.verb == def.kind
	end
	local enemy = def.encounter and def.encounter.enemy or ""
	local enemyType = ""
	if enemy ~= "" then
		if c.Guards[enemy] then
			enemyType = enemy
		elseif c.Catalog.Enemies[enemy] then
			enemyType = c.enemyTypes[c.Catalog.Enemies[enemy].mechanic] or ""
		end
	end
	local de = c.World.DistrictEvents
	return {
		present = true,
		region = def.region,
		district = def.district,
		kind = def.kind,
		trigger = def.trigger,
		anomaly = def.anomaly or "",
		seconds = def.seconds,
		rewardPool = def.rewardPool,
		poolLive = eventPoolLive(c, def.rewardPool),
		poolItems = poolItems(c, def.rewardPool),
		encounter = enemy,
		encounterType = enemyType,
		predecessors = join(def.predecessors),
		phases = #def.phases,
		phaseSites = table.concat(sites, ","),
		phaseTargets = table.concat(targets, ","),
		sitesBuilt = built,
		phaseVerbs = table.concat(verbs, ","),
		verbsHandled = handled,
		kindPhase = forced,
		successSeconds = de.RouteRestoredSeconds,
		failureSeconds = de.HazardSeconds,
		chainFailedExtra = if def.chain then de.ChainFailedExtra else "",
		escort = join(c.EventLink.Escort[def.id]),
		hazards = join(c.EventLink.Hazards[def.id]),
		wander = c.EventLink.Wander[def.id] or "",
		flag = "WorldEvents047",
		flagOn = flagOn(c, "WorldEvents047"),
	}
end

F.hazard = function(c, row)
	local h = c.Hazards.ById[row.id]
	if not h then
		return { present = false }
	end
	local classes = c.FieldKit.HazardClasses[row.id]
	local out: { [string]: any } = {
		present = true,
		event = h.event,
		eventLive = c.Events047.ById[h.event] ~= nil,
		linked = table.find(c.EventLink.Hazards[h.event] or {}, row.id) ~= nil,
		site = h.site,
		siteBuilt = siteBuilt(c, h.site),
		kind = h.kind,
		damagePerTick = h.damagePerTick,
		tickSeconds = num(h.tickSeconds),
		maxExposure = h.maxExposure,
		speedPct = h.speedPct,
		duration = h.duration,
		warning = h.warning,
		radius = h.radius,
		counterRecipe = h.counterRecipe,
		classes = join(classes),
		flag = "NaturalHazards047",
		flagOn = flagOn(c, "NaturalHazards047"),
	}
	local itemId = row.bind.counterItem
	if itemId then
		local t = c.Items[itemId]
		local cons = t and t.consumable
		out.counterTemplate = t ~= nil
		out.counterEffect = (cons and cons.effect) or ""
		out.counterClass = (cons and cons.hazardClass) or ""
		out.counterWorks = cons ~= nil
			and (cons.effect == "NaturalWard" or cons.effect == "NaturalCleanse")
			and table.find(classes or {}, cons.hazardClass) ~= nil
		out.counterSeam = (c.ItemSeams[itemId] and c.ItemSeams[itemId].owner) or ""
	end
	return out
end

F.caravan = function(c, row)
	local v = nil
	for _, r in c.Caravans.List do
		if r.id == row.id then
			v = r
		end
	end
	if not v then
		return { present = false }
	end
	local resolved, missing = {}, {}
	for _, id in v.stock do
		table.insert(if c.Items[id] then resolved else missing, id)
	end
	local districts = {}
	for _, d in c.Catalog.Regions[v.region].districts do
		districts[d.id] = true
	end
	local routeOk = true
	for _, d in v.route do
		routeOk = routeOk and districts[d] == true
	end
	local escort = c.Events047.ById[v.escortEvent]
	return {
		present = true,
		name = v.name,
		region = v.region,
		route = join(v.route),
		routeOk = routeOk,
		schedule = join(v.schedule),
		stock = join(v.stock),
		stockResolved = join(resolved),
		stockMissing = join(missing),
		stockCap = v.stockCap,
		priceBounds = join(v.priceBounds),
		escortEvent = v.escortEvent,
		escortChain = escort ~= nil and escort.chain == true,
		escortLinked = table.find(c.EventLink.Escort[v.escortEvent] or {}, v.id) ~= nil,
		flag = "Caravans047",
		flagOn = flagOn(c, "Caravans047"),
	}
end

F.wildlife = function(c, row)
	local w = c.Wildlife.ById[row.id]
	if not w then
		return { present = false }
	end
	return {
		present = true,
		name = w.name,
		district = w.district,
		habitat = w.habitat,
		habitatBuilt = siteBuilt(c, w.habitat),
		behavior = w.behaviorText,
		anchor = w.anchor,
		rare = w.rare,
		noDamage = w.noDamage == true,
		bestiary = grimoire(c, `Enemy:{w.id}`),
		flag = "Enemies047",
		flagOn = flagOn(c, "Enemies047"),
	}
end

F.bestiary = function(c, row)
	local e = c.Bestiary.BySubject[row.bind.subject]
	if not e or e.id ~= row.id then
		return { present = false }
	end
	return {
		present = true,
		subject = e.subject,
		key = e.key,
		kind = e.kind,
		name = e.name,
		lore = e.lore,
		district = e.district,
		counter = e.counter,
		live = e.live == true,
		grimoire = grimoire(c, e.key),
		flag = if e.kind == "boss" then "Bosses047" else "Enemies047",
		flagOn = flagOn(c, if e.kind == "boss" then "Bosses047" else "Enemies047"),
	}
end

F.questEncounter = function(c, row)
	local hit = c.stepById[row.bind.step]
	if not hit then
		return { present = false }
	end
	local node = hit.step
	if row.bind.branch ~= "" then
		node = nil
		for _, b in hit.step.branches or {} do
			if b.id == row.bind.branch then
				node = b
			end
		end
		if not node then
			return { present = false, quest = hit.quest.id }
		end
	end
	local enemyType = node.enemyType or ""
	return {
		present = true,
		quest = hit.quest.id,
		blocked = hit.quest.blocked or "",
		kind = node.kind or hit.step.kind,
		encounter = node.encounter or "",
		enemyType = enemyType,
		typeLive = enemyType ~= "" and (c.Guards[enemyType] ~= nil or c.Bosses047.ById[enemyType] ~= nil),
		boss = node.boss == true,
		seam = node.seam or "",
		flag = "Quests047",
		flagOn = flagOn(c, "Quests047"),
	}
end

F.building = function(c, row)
	local s = c.Exploration.SiteById[row.id]
	if not s then
		-- 0.47 F housing: the *.HOME.* neighborhood briefs (Config/HomeSites047;
		-- no flag: neighborhood layout). A brief founder FA-0.47-11 removed has
		-- no record (ACCEPTED_BLOCKED, OB-F-61).
		local home = c.HomeSites.ById[row.id]
		if home then
			local booths = {}
			for _, booth in home.booths do
				table.insert(booths, booth.station)
			end
			return {
				present = true,
				hub = home.hub,
				booths = table.concat(booths, ","),
				quiet = home.quiet == true,
				flagOn = true,
			}
		end
		return { present = false }
	end
	local rooms = {}
	for _, room in s.rooms do
		table.insert(rooms, room.id)
	end
	table.sort(rooms)
	return {
		present = true,
		district = s.district,
		sizeX = s.size.X,
		sizeZ = s.size.Z,
		floor = s.floor,
		rooms = table.concat(rooms, ","),
		sockets = #(s.sockets or {}),
		flag = "Exploration047",
		flagOn = flagOn(c, "Exploration047"),
	}
end

local function sourceResolves(c: any, s: any): boolean
	if s.path == "Jackpot" then
		return c.BossPools.Signature.ByBoss[s.source] ~= nil
	elseif s.path == "Secret" then
		return c.Exploration.SecretById[s.source] ~= nil
	elseif s.path == "Cache" or s.path == "PuzzleCache" then
		local socket = c.sockets[s.source] ~= nil
			or (s.container ~= nil and string.find(c.hollowmere, `"{s.container}"`, 1, true) ~= nil)
		return socket and (s.requires == nil or c.Exploration.SecretById[s.requires] ~= nil)
	elseif s.path == "Event" then
		for _, r in c.Events047.Existing do
			if r.source == s.source then
				return true
			end
		end
		return c.Events047.ById[s.source] ~= nil
	elseif s.path == "Pool" then
		local pool = c.LootTables.DistrictPools[s.source]
		for _, entry in (pool and pool.items) or {} do
			if entry.id == s.id then
				return true
			end
		end
		return false
	elseif s.path == "Vendor" then
		return c.shopOf[s.id] ~= nil
	elseif s.path == "Recipe" then -- 0.47 F recipes
		local recipe = c.Crafting.Recipes[s.source]
		return recipe ~= nil and recipe.output == s.id
	end
	return false
end

F.special = function(c, row)
	local id = row.id
	local out = itemFacts(c, id)
	local s = c.SpecialLoot.ById[id]
	out.listed = s ~= nil
	if s then
		out.group = s.group
		out.path = s.path
		out.source = s.source
		out.share = num(s.share)
		out.challenge = s.challenge == true
		out.requires = s.requires or ""
		out.resolves = sourceResolves(c, s)
	end
	local t = c.Items[id]
	local fn = ""
	if t then
		if t.kind == "Valuable" then
			fn = `collectible:{if t.collection then "collection" else "value"}{if t.lore then "+lore" else ""}`
		elseif t.kind == "Broom" then
			fn = if t.broom then "broom" else ""
		elseif t.kind == "Tool" then
			fn = if t.appraises then `lens:{t.appraises}` else ""
		end
	end
	out["function"] = fn
	out.unidentified = c.Unidentified.Set[id] == true
	out.flag = "SpecialLoot047"
	out.flagOn = flagOn(c, "SpecialLoot047")
	return out
end

F.unidentified = function(c, row)
	local out = F.special(c, row)
	out.inSet = c.Unidentified.Set[row.id] == true
	out.flag = "Unidentified047"
	out.flagOn = flagOn(c, "Unidentified047")
	return out
end

F.fieldKit = function(c, row)
	local id = row.id
	local out = itemFacts(c, id)
	local t = c.Items[id]
	local cons = t and t.consumable
	out.effect = (cons and cons.effect) or ""
	out.hazardClass = (cons and cons.hazardClass) or ""
	out.siteTool = (t and t.siteTool) or ""
	out.siteToolDefined = t ~= nil and t.siteTool ~= nil and c.FieldKit.SiteToolById[t.siteTool] ~= nil
	out.works = cons ~= nil and c.FieldKit.Effects[cons.effect] == true
		or (t ~= nil and t.siteTool ~= nil and c.FieldKit.SiteToolById[t.siteTool] ~= nil)
	local sources = {}
	if c.poolOf[id] then
		table.insert(sources, `pool:{c.poolOf[id]}`)
	end
	if c.SiteCounters.ByItem[id] then
		table.insert(sources, `counter:{c.SiteCounters.ByItem[id].id}`)
	end
	if c.shopOf[id] then
		table.insert(sources, `shop:{c.shopOf[id]}`)
	end
	if c.recipeOf[id] then -- 0.47 F recipes: a live bible recipe
		table.insert(sources, `recipe:{c.recipeOf[id]}`)
	end
	out.sources = table.concat(sources, ",")
	out.flag = "FieldKit047"
	out.flagOn = flagOn(c, "FieldKit047")
	return out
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

F.siteCounter = function(c, row)
	local v = c.SiteCounters.ById[row.id]
	if not v then
		return { present = false }
	end
	local stock = {}
	for _, offer in v.stock do
		table.insert(stock, `{offer.item}@{offer.price}{if c.Items[offer.item] then "" else "!"}`)
	end
	return {
		present = true,
		site = v.site,
		siteBuilt = siteBuilt(c, v.site),
		room = v.room,
		roomBuilt = roomOf(c, v.site, v.room),
		npc = v.npc,
		stock = table.concat(stock, ","),
		flag = "FieldKit047",
		flagOn = flagOn(c, "FieldKit047"),
	}
end

F.siteTool = function(c, row)
	local v = c.FieldKit.SiteToolById[row.id]
	if not v then
		return { present = false }
	end
	return {
		present = true,
		item = v.item,
		itemTemplate = c.Items[v.item] ~= nil and c.Items[v.item].siteTool == v.id,
		site = v.site,
		siteBuilt = siteBuilt(c, v.site),
		room = v.room,
		roomBuilt = roomOf(c, v.site, v.room),
		fixtures = v.fixtures,
		flag = "FieldKit047",
		flagOn = flagOn(c, "FieldKit047"),
	}
end

-- ===== API =====

function Catalogue.facts(Runtime: any, row: any): { [string]: any }
	local c = load(Runtime)
	local fn = assert(F[row.family], `Catalogue047E: unknown family {row.family}`)
	return fn(c, row)
end

-- every runtime id per family (a runtime record no bible row names is a finding)
function Catalogue.index(Runtime: any): { [string]: { string } }
	local c = load(Runtime)
	local out: { [string]: { string } } = {
		enemy = {},
		boss = {},
		event = {},
		hazard = {},
		caravan = {},
		wildlife = {},
		bestiary = {},
		special = {},
		unidentified = {},
		fieldKit = {},
		siteCounter = {},
		siteTool = {},
		bossMaterial = {},
		building = {},
	}
	for _, e in c.Enemies047.List do
		table.insert(out.enemy, e.id)
	end
	for id in c.Catalog.Enemies do
		table.insert(out.enemy, id)
	end
	for _, b in c.Bosses047.List do
		table.insert(out.boss, b.id)
	end
	for id in c.Catalog.Bosses do
		table.insert(out.boss, id)
	end
	for _, d in c.Events047.List do
		table.insert(out.event, d.id)
	end
	for _, r in c.Events047.Existing do
		table.insert(out.event, r.source)
	end
	for _, h in c.Hazards.List do
		table.insert(out.hazard, h.id)
	end
	for _, v in c.Caravans.List do
		table.insert(out.caravan, v.id)
	end
	for _, w in c.Wildlife.List do
		table.insert(out.wildlife, w.id)
	end
	for _, e in c.Bestiary.List do
		table.insert(out.bestiary, e.id)
	end
	for _, s in c.SpecialLoot.List do
		table.insert(out.special, s.id)
	end
	for _, id in c.Unidentified.Ids do
		table.insert(out.unidentified, id)
	end
	for id, t in c.Items do
		if (t.consumable and c.FieldKit.Effects[t.consumable.effect]) or t.siteTool then
			table.insert(out.fieldKit, id)
		end
	end
	for _, v in c.SiteCounters.List do
		table.insert(out.siteCounter, v.id)
	end
	for _, v in c.FieldKit.SiteTools do
		table.insert(out.siteTool, v.id)
	end
	for _, m in c.BossMaterials.List do
		table.insert(out.bossMaterial, m.item)
	end
	for _, s in c.Exploration.Sites do
		table.insert(out.building, s.id)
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

return Catalogue
