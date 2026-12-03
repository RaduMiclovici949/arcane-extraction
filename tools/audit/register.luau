--!strict
-- 0.46 completeness register (static + automated part).
-- Loads the real configs and authored catalogs under Lune (same harness as
-- tests/) and writes one JSON file per entity category into
-- docs/audits/0.46/entities/. Runtime (Studio) evidence is merged in by
-- hand from docs/audits/0.46/runtime/*.json.
--
--   rojo sourcemap default.project.json -o sourcemap.json
--   lune run tools/audit/register
--
-- It only reads game data. Every check here is derived from what the game
-- itself consumes (Config/*, content/0.4.2/catalog, the Authored* adapters),
-- so a new catalog row without a runtime binding shows up as a gap.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Runtime = require("../../tests/lib/Runtime")
local Services = require("../../tests/lib/Services")

Runtime.init("sourcemap.json")

local OUT = "docs/audits/0.46/entities"
local function req(path: string): any
	return Runtime.require(path)
end

local Catalog = req("ServerScriptService/Server/Util/AuthoredCatalog")
local Items = req("ReplicatedStorage/Shared/Config/Items")
local LootTables = req("ReplicatedStorage/Shared/Config/LootTables")
local LootRoll = req("ServerScriptService/Server/Util/LootRoll")
local Shops = req("ReplicatedStorage/Shared/Config/Shops")
local Crafting = req("ReplicatedStorage/Shared/Config/Crafting")
local Research = req("ReplicatedStorage/Shared/Config/Research")
local Spells = req("ReplicatedStorage/Shared/Config/Spells")
local Guards = req("ReplicatedStorage/Shared/Config/Guards")
local Encounters = req("ReplicatedStorage/Shared/Config/Encounters")
local Events = req("ReplicatedStorage/Shared/Config/Events")
local Secrets = req("ReplicatedStorage/Shared/Config/Secrets")
local PlayerConfig = req("ReplicatedStorage/Shared/Config/Player")
local Regions = req("ReplicatedStorage/Shared/Config/Regions")
local Rarity = req("ReplicatedStorage/Shared/Config/Rarity")
local Hollowmere = req("ReplicatedStorage/Shared/Config/Layouts/Hollowmere")
local ItemRules = req("ReplicatedStorage/Shared/Util/ItemRules")
local LegacyQuests = req("ReplicatedStorage/Shared/Config/Quests")
local Fishing = req("ReplicatedStorage/Shared/Config/Fishing")
local Features = req("ReplicatedStorage/Shared/Config/Features")
local engineEnv = Services.engine(Runtime, {
	CollectionService = {
		GetTagged = function()
			return {}
		end,
		GetInstanceAddedSignal = function()
			return Services.signal()
		end,
		AddTag = function() end,
	},
})
local Roles = Services.load(Runtime, "ServerScriptService/Server/Util/AuthoredNpcServices", engineEnv, {
	Net = Services.net(),
}).Roles
local AuthoredWorld = Services.load(Runtime, "ServerScriptService/Server/Util/AuthoredWorld", engineEnv)
local Arena = Services.load(Runtime, "ServerScriptService/Server/Util/AuthoredArena", engineEnv)
local Progression = req("ReplicatedStorage/Shared/Config/Progression")
local Buildings = req("ReplicatedStorage/Shared/Config/Buildings")

local function sorted(map: { [string]: any }): { string }
	local keys = {}
	for k in map do
		table.insert(keys, k)
	end
	table.sort(keys)
	return keys
end
local function add(map: { [string]: { string } }, key: string, value: string)
	local list = map[key] or {}
	map[key] = list
	if not table.find(list, value) then
		table.insert(list, value)
	end
end
local function write(name: string, rows: any)
	fs.writeDir(OUT)
	fs.writeFile(`{OUT}/{name}.json`, serde.encode("json", rows, true))
end
local function readSource(path: string): string
	return fs.readFile(path)
end

---------------------------------------------------------------------------
-- Where container types exist, per region (what a player can actually open)
---------------------------------------------------------------------------
local containerTypesByRegion: { [string]: { [string]: number } } = { H = {}, S = {}, M = {}, A = {} }
for _, building in Hollowmere.buildings do
	for _, c in building.containers or {} do
		containerTypesByRegion.H[c.type] = (containerTypesByRegion.H[c.type] or 0) + 1
	end
end
for _, region in Catalog.Regions do
	for _, t in AuthoredWorld.containerTypesFor(region.id) do
		containerTypesByRegion[region.id][t] = (containerTypesByRegion[region.id][t] or 0) + 1
	end
end

---------------------------------------------------------------------------
-- Item sources and uses
---------------------------------------------------------------------------
local sources: { [string]: { string } } = {}
local uses: { [string]: { string } } = {}
local regionsOf: { [string]: { string } } = {}

-- containers (valuables) per region
for regionId, types in containerTypesByRegion do
	local regionTier = Regions.ById[regionId].tier
	for containerType in types do
		for _, id in LootRoll.possibleValuables(containerType, regionTier) do
			add(sources, id, "container:" .. containerType)
			add(regionsOf, id, regionId)
		end
		local container = LootRoll.forRegion(LootTables.Containers[containerType], regionTier)
		local extras = {}
		for _, e in container and container.extras or {} do
			table.insert(extras, e)
		end
		for _, e in LootTables.Common do
			table.insert(extras, e)
		end
		for _, e in extras do
			if e.id then
				add(sources, e.id, "container-extra:" .. containerType)
				add(regionsOf, e.id, regionId)
			elseif e.pool then
				for id, t in Items do
					if t.dropPool == e.pool and t.tier <= (e.maxTier or 4) then
						add(sources, id, `container-pool:{e.pool}@{containerType}`)
						add(regionsOf, id, regionId)
					end
				end
			end
		end
	end
end
-- regional local items (container local chance, enemy drop pools, events)
local localItemByPool: { [string]: string } = {}
for _, region in Catalog.Regions do
	for _, pool in region.lootPools do
		localItemByPool[pool.id] = pool.localItem
		add(sources, pool.localItem, "regional-pool:" .. pool.id)
		add(regionsOf, pool.localItem, region.id)
	end
end
for id, enemy in Catalog.Enemies do
	local item = localItemByPool[enemy.dropPool]
	if item then
		add(sources, item, "enemy:" .. id)
	end
end
for id, boss in Catalog.Bosses do
	add(sources, boss.reward, "boss:" .. id)
end
for _, event in Catalog.Events do
	for _, v in event.variants do
		local item = localItemByPool[v.reward] or v.reward
		add(sources, item, `event:{event.id}.{v.region}`)
	end
end
for id, quest in Catalog.Quests do
	if quest.reward.item and (quest.reward.itemQuantity or 0) > 0 then
		add(sources, quest.reward.item, "quest:" .. id)
	end
end
-- legacy enemy drops
for typeName, def in Guards do
	if type(def) == "table" and def.drops then
		if def.drops.item then
			add(sources, def.drops.item, "guard-drop:" .. typeName)
		end
		for _, id in LootRoll.possibleValuables(def.drops.from) do
			add(sources, id, `guard-drop:{typeName}({def.drops.from})`)
		end
	end
end
-- shops, crafting, research unlocks, free claims
for _, offer in Shops.Tavern do
	add(sources, offer.templateId, "shop:Tavern")
end
for _, offer in Shops.Home do
	add(sources, offer.templateId, "shop:Home" .. (if offer.research then "+research" else ""))
end
for recipeId, recipe in Crafting.Recipes do
	add(sources, recipe.output, "recipe:" .. recipeId)
	for id in recipe.valuables or {} do
		add(uses, id, "recipe-input:" .. recipeId)
	end
end
for _, r in Research.List do
	for _, v in r.valuables do
		add(uses, v.templateId, "research-input:" .. r.id)
	end
	if r.unlocksItem then
		add(uses, r.unlocksItem, "unlocked-by-research:" .. r.id)
	end
end
for level, reward in Progression.Rewards do
	for _, id in reward.items or {} do
		add(sources, id, "level-reward:" .. tostring(level))
	end
end
for buildingId, def in Buildings.ById or Buildings do
	if type(def) == "table" then
		for _, level in def.levels or {} do
			for _, grow in level.grows or {} do
				add(sources, grow.item, "building-production:" .. tostring(buildingId))
			end
		end
	end
end
for id, secret in Catalog.Secrets do
	add(sources, secret.reward, "secret:" .. id)
end
-- legacy (0.2) quests: an ExtractItem quest item is placed in its container
-- while the quest is active (QuestService); TUTORIAL.002 hands out the
-- practice bundle (QuestService, InventoryService:PackedPracticeBundle)
for _, q in LegacyQuests.List or LegacyQuests do
	if type(q) == "table" and q.task and q.task.kind == "ExtractItem" and q.task.item then
		add(sources, q.task.item, `legacy-quest:{q.id}@{q.task.lootIn or "?"}`)
	end
end
if
	string.find(
		readSource("src/server/Services/Common/QuestService.luau"),
		'CreateItem("Quest_PracticeBundle"',
		1,
		true
	)
then
	add(sources, "Quest_PracticeBundle", "quest-issued:TUTORIAL.002")
end
-- fishing (retired in 0.3 by RetireFishing; items stay valid in saves)
for poolName, pool in Fishing.Pools do
	for _, catch in pool do
		add(sources, catch.item, `fishing:{poolName}(retired:RetireFishing)`)
	end
end
local _ = Features
-- 0.46 FD46-04: Starfall (EV3) settlement bonus; FD46-02: boss / event-boss
-- jackpot draw (major source) for every Mythical / Divine collectible
local eventsSrc = readSource("src/server/Util/AuthoredFieldEvents.luau")
if string.find(eventsSrc, 'STAR_SHARD = "Val_StarShard"', 1, true) and string.find(eventsSrc, '"EV3"', 1, true) then
	add(sources, "Val_StarShard", "event-bonus:EV3")
end
if string.find(readSource("src/server/Services/Map/EncounterService.luau"), "rollJackpot", 1, true) then
	for id, t in Items do
		if t.theme == "Jackpot" then
			add(sources, id, "boss-jackpot:major")
		end
	end
end
for claimId, claim in PlayerConfig.FreeClaims do
	for _, g in claim.items do
		add(sources, g.templateId, "free-claim:" .. claimId)
	end
end

-- every source of the item is a retired feature (kept valid in saves)
local function retiredOnly(src: { string }): boolean
	for _, s in src do
		if not string.find(s, "(retired:", 1, true) then
			return false
		end
	end
	return #src > 0
end
local itemRows = {}
local itemCounts = { total = 0, noSource = 0, noUse = 0, byKind = {} :: { [string]: number } }
for _, id in sorted(Items) do
	local t = Items[id]
	local use: { string } = table.clone(uses[id] or {})
	if t.kind == "Valuable" then
		if ItemRules.tradeBlockReason == nil or true then
			table.insert(use, "sell:expedition-merchant")
		end
		table.insert(use, "salvage")
	elseif t.kind == "Armor" or t.kind == "Wand" or t.kind == "Trinket" or t.kind == "Bag" then
		table.insert(use, "equip")
	elseif t.kind == "Spell" then
		table.insert(use, "learn/equip spell")
	elseif t.kind == "Consumable" then
		table.insert(use, "consume:" .. (t.consumable and t.consumable.effect or "?"))
	elseif t.kind == "Tool" then
		table.insert(use, "entry tool")
	elseif t.kind == "Key" then
		table.insert(use, "opens:" .. tostring(t.opens))
	elseif t.kind == "Unlock" then
		table.insert(use, "unlock:" .. tostring(t.unlockId))
	elseif t.kind == "Material" then
		table.insert(use, "material:" .. tostring(t.materialId))
	end
	local src = sources[id] or {}
	table.sort(src)
	itemCounts.total += 1
	itemCounts.byKind[t.kind] = (itemCounts.byKind[t.kind] or 0) + 1
	if #src == 0 then
		itemCounts.noSource += 1
	end
	local regions = regionsOf[id] or {}
	table.sort(regions)
	table.insert(itemRows, {
		id = id,
		kind = t.kind,
		tier = t.tier,
		rarity = ItemRules.rarityOf({ id = id }),
		theme = t.theme,
		dropPool = t.dropPool,
		sources = src,
		containerRegions = regions,
		uses = use,
		status = if #src == 0 then "MISSING_SOURCE" elseif retiredOnly(src) then "RETIRED_SOURCE" else "HAS_SOURCE",
	})
end
write("items", itemRows)

-- Valuables per region and tier: what a region's containers can give.
local regionLoot = {}
for _, regionId in { "H", "S", "M", "A" } do
	local byTier = { 0, 0, 0, 0 }
	local byRarity: { [string]: number } = {}
	local seen: { [string]: boolean } = {}
	for containerType in containerTypesByRegion[regionId] do
		for _, id in LootRoll.possibleValuables(containerType, Regions.ById[regionId].tier) do
			if not seen[id] then
				seen[id] = true
				local t = Items[id]
				byTier[t.tier] += 1
				local r = ItemRules.rarityOf({ id = id })
				byRarity[r] = (byRarity[r] or 0) + 1
			end
		end
	end
	table.insert(regionLoot, {
		region = regionId,
		tier = Regions.ById[regionId].tier,
		containerTypes = containerTypesByRegion[regionId],
		valuablesByTier = byTier,
		valuablesByRarity = byRarity,
	})
end
write("region_loot", regionLoot)

---------------------------------------------------------------------------
-- Quests: registration, giver, prerequisites, anchors, rewards
---------------------------------------------------------------------------
local bound: { [string]: boolean } = {}
do
	local field = Services.load(Runtime, "ServerScriptService/Server/Util/AuthoredFieldQuests", engineEnv)
	field.start({
		contractsEnabled = true,
		QuestService = {
			BindAuthored = function(_, id: string)
				bound[id] = true
			end,
		},
	})
end
local fieldSource = readSource("src/server/Util/AuthoredFieldQuests.luau")
local function flagsFor(def: any): { string }
	local flags = { "AuthoredWorld" }
	local reputation = def.reward.progress == "trade reputation"
		or def.reward.progress == "Watch reputation"
		or def.reward.progress == "Hollow Hand reputation"
	if def["repeat"] then
		table.insert(flags, "Contracts")
	end
	if def.objective.kind == "defeat" then
		table.insert(flags, "Encounters")
	end
	if def.id == "CONTRACT.029" or def.id == "CONTRACT.026" or def.id == "HAND.009" then
		table.insert(flags, "LivingWorld")
	end
	if def.id == "HAND.002" then
		table.insert(flags, "LivingNpcs")
	end
	if def.secret then
		table.insert(flags, "Achievements")
	end
	if reputation then
		table.insert(flags, "ProgressExtras")
	end
	return flags
end
local questRows = {}
local questCounts = {
	total = 0,
	bound = 0,
	giverOk = 0,
	prereqOk = 0,
	anchorsOk = 0,
	rewardItemOk = 0,
	byCategory = {} :: { [string]: number },
}
-- prerequisite graph: cycles
local visiting: { [string]: number } = {}
local cyclic: { [string]: boolean } = {}
local function visit(id: string)
	if visiting[id] == 2 then
		return
	end
	if visiting[id] == 1 then
		cyclic[id] = true
		return
	end
	visiting[id] = 1
	local def = Catalog.Quests[id]
	for _, p in def and def.prerequisites or {} do
		if Catalog.Quests[p] then
			visit(p)
			if cyclic[p] then
				cyclic[id] = true
			end
		end
	end
	visiting[id] = 2
end
for _, id in sorted(Catalog.Quests) do
	visit(id)
end
for _, id in sorted(Catalog.Quests) do
	local def = Catalog.Quests[id]
	local giver = Catalog.Npcs[def.giver]
	local primary = def.service and def.service.primary
	local primaryNpc = primary and Catalog.Npcs[primary]
	local fallbackOk = def.service ~= nil
		and def.service.fallback ~= nil
		and Catalog.ProvidersByAnchor[def.service.fallback] ~= nil
	local missingPrereq = {}
	for _, p in def.prerequisites do
		if not Catalog.Quests[p] then
			table.insert(missingPrereq, p)
		end
	end
	local missingAnchors = {}
	local sourcesUsed = {}
	for _, r in def.objective.requirements do
		table.insert(sourcesUsed, r.source)
		if r.anchorId and not Catalog.Anchors[r.anchorId] then
			table.insert(missingAnchors, r.anchorId)
		end
		if r.handoff then
			for _, a in { r.handoff.item, r.handoff.recipient } do
				if not Catalog.Anchors[a] then
					table.insert(missingAnchors, a)
				end
			end
		end
		if r.route then
			for _, a in { r.route.start, r.route.arrival } do
				if a and not Catalog.Anchors[a] then
					table.insert(missingAnchors, a)
				end
			end
		end
		if
			r.encounterId
			and not (
				Catalog.Bosses[r.encounterId]
				or Catalog.QuestEncounters[r.encounterId]
				or Catalog.Enemies[r.encounterId]
			)
		then
			table.insert(missingAnchors, "encounter:" .. r.encounterId)
		end
	end
	local rewardItem = def.reward.item
	local rewardOk = not rewardItem or (def.reward.itemQuantity or 0) == 0 or Items[rewardItem] ~= nil
	local giverRegion = giver and string.sub(def.giver, 1, 1)
	local giverOk = giver ~= nil and (giverRegion == def.region or giverRegion == "T")
	local row = {
		id = id,
		category = def.category,
		title = def.title,
		region = def.region,
		location = def.location,
		giver = def.giver,
		giverRole = giver and giver.role,
		primaryProvider = primary,
		primaryIsNpc = primaryNpc ~= nil,
		tavernActivation = def.service and def.service.tavernActivationNpc,
		fallback = def.service and def.service.fallback,
		fallbackProviderOk = fallbackOk,
		prerequisites = def.prerequisites,
		missingPrerequisites = missingPrereq,
		cyclicPrerequisite = cyclic[id] == true,
		objectiveKind = def.objective.kind,
		aggregate = def.objective.aggregate,
		sources = sourcesUsed,
		requirementCount = #def.objective.requirements,
		constraints = sorted(def.objective.constraints),
		missingBindings = missingAnchors,
		repeatable = def["repeat"] ~= nil,
		secret = def.secret,
		rewardItem = rewardItem,
		rewardItemOk = rewardOk,
		rewardPolicy = def.reward.policy,
		rewardProgress = def.reward.progress,
		requiredFlags = flagsFor(def),
		registered = bound[id] == true,
		specialCased = string.find(fieldSource, `"{id}"`, 1, true) ~= nil,
	}
	questCounts.total += 1
	questCounts.byCategory[def.category] = (questCounts.byCategory[def.category] or 0) + 1
	if row.registered then
		questCounts.bound += 1
	end
	if giverOk and fallbackOk then
		questCounts.giverOk += 1
	end
	if #missingPrereq == 0 and not row.cyclicPrerequisite then
		questCounts.prereqOk += 1
	end
	if #missingAnchors == 0 then
		questCounts.anchorsOk += 1
	end
	if rewardOk then
		questCounts.rewardItemOk += 1
	end
	table.insert(questRows, row)
end
write("quests", questRows)

---------------------------------------------------------------------------
-- NPCs: role -> service, quests, work hours
---------------------------------------------------------------------------
local questsByGiver: { [string]: { string } } = {}
for id, def in Catalog.Quests do
	add(questsByGiver, def.giver, id)
	if def.service and def.service.primary and def.service.primary ~= def.giver then
		add(questsByGiver, def.service.primary, id)
	end
end
local function minutes(hhmm: string): number
	local h, m = string.match(hhmm, "^(%d+):(%d+)$")
	return tonumber(h) :: number * 60 + tonumber(m) :: number
end
local npcRows = {}
for _, id in sorted(Catalog.Npcs) do
	local npc = Catalog.Npcs[id]
	local services = {}
	if Roles.stations[npc.role] then
		table.insert(services, "station:" .. Roles.stations[npc.role])
	end
	if Roles.buyers[npc.role] then
		table.insert(services, "buys valuables")
	end
	if Roles.smiths[npc.role] then
		table.insert(services, "repair armor")
	end
	if Roles.healers[npc.role] then
		table.insert(services, "cleanse cursed item")
	end
	if Roles.vendors[npc.role] then
		table.insert(services, "sells " .. Roles.vendors[npc.role])
	end
	if Roles.watch[npc.role] then
		table.insert(services, "Watch standing")
	end
	if Roles.duties and Roles.duties[npc.role] then
		table.insert(services, "duty:" .. Roles.duties[npc.role])
	end
	local workMinutes = 0
	local schedule = npc.schedule
	for i, row in schedule do
		local nextRow = schedule[i + 1] or schedule[1]
		local span = (minutes(nextRow[1]) - minutes(row[1])) % 1440
		if row[2] == "work" then
			workMinutes += span
		end
	end
	local quests = questsByGiver[id] or {}
	table.sort(quests)
	table.insert(npcRows, {
		id = id,
		name = npc.name,
		role = npc.role,
		site = npc.work,
		region = string.sub(id, 1, 1),
		services = services,
		quests = quests,
		workMinutesPerDay = workMinutes,
		fallback = npc.fallback,
	})
end
write("npcs", npcRows)

---------------------------------------------------------------------------
-- Enemies, bosses, quest encounters, events, secrets
---------------------------------------------------------------------------
local enemyRows = {}
for _, id in sorted(Catalog.Enemies) do
	local e = Catalog.Enemies[id]
	local base = AuthoredWorld.enemyTypes[e.mechanic]
	table.insert(enemyRows, {
		id = id,
		name = e.name,
		region = e.region,
		mechanic = e.mechanic,
		runtimeArchetype = base,
		archetypeExists = base ~= nil and Guards[base] ~= nil,
		habitat = e.habitat,
		dropPool = e.dropPool,
		dropPoolLocalItem = localItemByPool[e.dropPool],
		telegraph = e.telegraph,
		counter = e.counter,
	})
end
write("enemies", enemyRows)

local bossRows = {}
for _, id in sorted(Catalog.Bosses) do
	local b = Catalog.Bosses[id]
	local binding = Arena.defs[id] or Encounters.ById[id]
	table.insert(bossRows, {
		id = id,
		name = b.name,
		region = b.region,
		arena = b.arena,
		phases = b.phases,
		reward = b.reward,
		rewardItemExists = Items[b.reward] ~= nil,
		runtimeBinding = binding ~= nil,
		standIn = binding and binding.enemy,
		respawnSeconds = Encounters.RespawnSecondsByBoss and Encounters.RespawnSecondsByBoss[id],
	})
end
local eventBosses: { [string]: any } = {}
for id, def in Arena.defs do
	if not Catalog.Bosses[id] then
		eventBosses[id] = def
	end
end
for id, def in Encounters.ById do
	if string.sub(id, 1, 2) == "EB" and not eventBosses[id] then
		eventBosses[id] = def
	end
end
for _, id in sorted(eventBosses) do
	do
		local binding = eventBosses[id]
		table.insert(bossRows, {
			id = id,
			name = binding.displayName,
			region = binding.region,
			arena = binding.arena,
			phases = binding.phases,
			runtimeBinding = true,
			standIn = binding.enemy,
			eventBossVariant = true,
		})
	end
end
write("bosses", bossRows)

local encounterRows = {}
for _, id in sorted(Catalog.QuestEncounters) do
	local q = Catalog.QuestEncounters[id]
	local usedBy = {}
	for qid, def in Catalog.Quests do
		for _, r in def.objective.requirements do
			if r.encounterId == id then
				table.insert(usedBy, qid)
			end
		end
	end
	table.sort(usedBy)
	table.insert(encounterRows, {
		id = id,
		name = q.name,
		at = q.at,
		base = q.base,
		baseExists = Catalog.Enemies[q.base] ~= nil,
		usedBy = usedBy,
	})
end
write("quest_encounters", encounterRows)

local eventsSource = readSource("src/server/Util/AuthoredFieldEvents.luau")
local eventRows = {}
for _, event in Catalog.Events do
	local handled = string.find(eventsSource, `"{event.id}"`, 1, true) ~= nil
	local legacy = Events.ById and Events.ById[string.format("EV%02d", tonumber(string.sub(event.id, 3)) :: number)]
	for _, v in event.variants do
		table.insert(eventRows, {
			id = `{event.id}.{v.region}`,
			event = event.id,
			name = event.name,
			variant = v.name,
			region = v.region,
			district = v.district,
			mechanic = v.mechanic,
			reward = v.reward,
			rewardItem = localItemByPool[v.reward],
			-- a variant with an encounter starts through the generic arena branch
			-- (AuthoredFieldEvents -> EncounterService:Start_ -> AuthoredArena)
			arenaEncounter = v.encounter and v.encounter.id,
			authoredRuntimeBranch = handled or (v.encounter ~= nil and Arena.defs[v.encounter.id] ~= nil),
		})
	end
	local _ = legacy
end
table.sort(eventRows, function(a, b)
	return a.id < b.id
end)
write("events", eventRows)

local puzzleSource = readSource("src/server/Util/SecretPuzzles.luau")
local secretRows = {}
for _, id in sorted(Catalog.Secrets) do
	local s = Catalog.Secrets[id]
	table.insert(secretRows, {
		id = id,
		region = s.region,
		name = s.name or s.title,
		puzzleRuntime = string.find(puzzleSource, `"{id}"`, 1, true) ~= nil,
		configEntry = Secrets.ById[id] ~= nil,
	})
end
write("secrets", secretRows)

---------------------------------------------------------------------------
-- Spells, recipes, research
---------------------------------------------------------------------------
local handlerKinds = {
	Projectile = true,
	Status = true,
	Beam = true,
	Area = true,
	Zone = true,
	Wall = true,
	Shield = true,
	Dash = true,
	Teleport = true,
	Self = true,
	Summon = true,
	Utility = true,
	SingleUse = true,
	Police = true,
}
local spellRows = {}
for _, id in sorted(Spells) do
	local s = Spells[id]
	local tome = `Spell_{id}`
	local src = sources[tome] or {}
	table.insert(spellRows, {
		id = id,
		kind = s.kind,
		element = s.element,
		tier = s.tier,
		source = s.source,
		handler = handlerKinds[s.kind] == true,
		tomeSources = src,
		acquirable = s.source == "Issued" or #src > 0,
	})
end
write("spells", spellRows)

local recipeRows = {}
for _, id in sorted(Crafting.Recipes) do
	local r = Crafting.Recipes[id]
	local missing = {}
	for v in r.valuables or {} do
		if not sources[v] or #sources[v] == 0 then
			table.insert(missing, v)
		end
	end
	table.insert(recipeRows, {
		id = id,
		output = r.output,
		outputExists = Items[r.output] ~= nil,
		where = r.where,
		workshopLevel = r.workshopLevel,
		materials = r.materials,
		valuables = r.valuables,
		unobtainableInputs = missing,
	})
end
write("recipes", recipeRows)

local researchRows = {}
for _, r in Research.List do
	local missing = {}
	for _, v in r.valuables do
		if not sources[v.templateId] or #sources[v.templateId] == 0 then
			table.insert(missing, v.templateId)
		end
	end
	table.insert(researchRows, {
		id = r.id,
		minHouseTier = r.minHouseTier,
		inputs = r.valuables,
		unobtainableInputs = missing,
		unlocksItem = r.unlocksItem,
		unlocksSpellSlots = r.unlocksSpellSlots,
	})
end
write("research", researchRows)

---------------------------------------------------------------------------
-- Summary
---------------------------------------------------------------------------
local function count(rows: { any }, pred: (any) -> boolean): number
	local n = 0
	for _, r in rows do
		if pred(r) then
			n += 1
		end
	end
	return n
end
local summary = {
	items = {
		total = itemCounts.total,
		byKind = itemCounts.byKind,
		withoutSource = itemCounts.noSource,
		retiredSourceOnly = count(itemRows, function(r)
			return r.status == "RETIRED_SOURCE"
		end),
		valuablesWithoutSource = count(itemRows, function(r)
			return r.kind == "Valuable" and #r.sources == 0
		end),
	},
	regionLoot = regionLoot,
	quests = questCounts,
	npcs = {
		total = #npcRows,
		withService = count(npcRows, function(r)
			return #r.services > 0
		end),
		withQuests = count(npcRows, function(r)
			return #r.quests > 0
		end),
		neither = count(npcRows, function(r)
			return #r.services == 0 and #r.quests == 0
		end),
	},
	enemies = { total = #enemyRows, archetypeOk = count(enemyRows, function(r)
		return r.archetypeExists
	end) },
	bosses = {
		permanent = count(bossRows, function(r)
			return not r.eventBossVariant
		end),
		eventVariants = count(bossRows, function(r)
			return r.eventBossVariant == true
		end),
		bound = count(bossRows, function(r)
			return r.runtimeBinding
		end),
	},
	questEncounters = #encounterRows,
	events = {
		variants = #eventRows,
		withBranch = count(eventRows, function(r)
			return r.authoredRuntimeBranch
		end),
	},
	secrets = { total = #secretRows, withPuzzle = count(secretRows, function(r)
		return r.puzzleRuntime
	end) },
	spells = {
		total = #spellRows,
		withHandler = count(spellRows, function(r)
			return r.handler
		end),
		acquirable = count(spellRows, function(r)
			return r.acquirable
		end),
	},
	recipes = {
		total = #recipeRows,
		withUnobtainableInput = count(recipeRows, function(r)
			return #r.unobtainableInputs > 0
		end),
	},
	research = {
		total = #researchRows,
		withUnobtainableInput = count(researchRows, function(r)
			return #r.unobtainableInputs > 0
		end),
	},
	rarityOrder = Rarity.Order,
}
-- Feature flag matrix (final report section 8): release default vs the
-- intended gameplay profile, with the gate that keeps a flag off.
local Features = req("ReplicatedStorage/Shared/Config/Features")
local flagRows = {}
for name, flag in Features.Flags do
	table.insert(flagRows, {
		id = name,
		since = flag.since,
		default = flag.default,
		gameplay = Features.Profiles.Gameplay[name],
		gate = flag.gate,
		offReason = Features.ProfileReasons.Gameplay[name],
	})
end
table.sort(flagRows, function(a, b)
	return a.id < b.id
end)
write("flags", flagRows)
write("summary", summary)
print(serde.encode("json", summary, true))
