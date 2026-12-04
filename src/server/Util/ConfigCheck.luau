--!strict
-- One validator for the whole shared configuration (Update 0.3 WP1).
-- Pure: reads config tables, returns every problem found ({} = valid).
-- ConfigCheckService runs it at boot and fails the boot (no profiles load,
-- see Util/BootGuard) if anything is wrong, so a bad data edit can never
-- reach players. tests/Config03.spec.luau runs it on the real config and on
-- broken copies.
--
-- Checks references between config modules (items, loot, quests, shops,
-- regions, maps, flags, crosswalk) and value ranges (rarity, tier, weights).
-- It does NOT check balance.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config

export type Sources = {
	Data: any?, -- 0.46: Stats keys achievements may count
	Items: any,
	Rarity: any,
	LootTables: any,
	Quests: any,
	Quests047: any?, -- 0.47 F: gear projects name the bible chronicle (Config/Quests047)
	Guards: any,
	Night: any?, -- 0.46 M10.4
	Shops: any,
	Player: any,
	Maps: any,
	Regions: any,
	Features: any,
	IdCrosswalk: any,
	Hollowmere: any,
	Buildings: any,
	Lineages: any,
	Paths: any,
	GearStats: any,
	StatCaps: any,
	Events: any,
	Secrets: any,
	NpcSchedules: any,
	Encounters: any,
	Achievements: any,
	SpellBalance: any,
	Spells: any,
	Grimoire: any?, -- 0.46 M9.7/M9.8/CC.8
	Cosmetics: any?,
	Runestones: any?, -- 0.47 C02
	CursedEquipment: any?, -- 0.47 C02
	GearProjects: any?, -- 0.47 C02
}

local ConfigCheck = {}

-- The live configuration.
function ConfigCheck.sources(): Sources
	return {
		Items = require(Config.Items),
		Rarity = require(Config.Rarity),
		LootTables = require(Config.LootTables),
		Quests = require(Config.Quests),
		Quests047 = require(Config.Quests047),
		Guards = require(Config.Guards),
		Night = require(Config.Night),
		Shops = require(Config.Shops),
		Player = require(Config.Player),
		Maps = require(Config.Maps),
		Regions = require(Config.Regions),
		Features = require(Config.Features),
		IdCrosswalk = require(Config.IdCrosswalk),
		Hollowmere = require(Config.Layouts.Hollowmere),
		Buildings = require(Config.Buildings),
		Lineages = require(Config.Lineages),
		Paths = require(Config.Paths),
		GearStats = require(Config.GearStats),
		StatCaps = require(Config.StatCaps),
		Events = require(Config.Events),
		Secrets = require(Config.Secrets),
		NpcSchedules = require(Config.NpcSchedules),
		Encounters = require(Config.Encounters),
		Achievements = require(Config.Achievements),
		Data = require(Config.Data),
		SpellBalance = require(Config.SpellBalance),
		Spells = require(Config.Spells),
		Grimoire = require(Config.Grimoire),
		Cosmetics = require(Config.Cosmetics),
		Runestones = require(Config.Runestones),
		CursedEquipment = require(Config.CursedEquipment),
		GearProjects = require(Config.GearProjects),
	}
end

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function ConfigCheck.run(src: Sources): { string }
	local problems: { string } = {}
	local function bad(message: string)
		table.insert(problems, message)
	end
	local rarities: { [string]: boolean } = {}
	for _, id in src.Rarity.Order do
		rarities[id] = true
		if not src.Rarity.Colors[id] then
			bad(`Rarity {id}: no color`)
		end
		if not src.Rarity.Reveal[id] then
			bad(`Rarity {id}: no reveal`)
		end
	end
	local function checkWeights(where: string, weights: { [string]: number })
		local positive = false
		for id, weight in weights do
			if not rarities[id] then
				bad(`{where}: unknown rarity {id}`)
			elseif not finite(weight) or weight < 0 then
				bad(`{where}: weight of {id} must be a finite number >= 0`)
			elseif weight > 0 then
				positive = true
			end
		end
		if not positive then
			bad(`{where}: no rarity has a positive weight`)
		end
	end
	checkWeights("Rarity.Weights", src.Rarity.Weights)

	-- Items
	local pools: { [string]: boolean } = {}
	for id, template in src.Items do
		if type(template.kind) ~= "string" or template.kind == "" then
			bad(`Item {id}: no kind`)
		end
		if template.rarity ~= nil and not rarities[template.rarity] then
			bad(`Item {id}: unknown rarity {template.rarity}`)
		end
		if
			template.tier ~= nil
			and (template.tier ~= math.floor(template.tier) or template.tier < 1 or template.tier > 4)
		then
			bad(`Item {id}: tier must be 1-4`)
		end
		if template.goldValue ~= nil and (not finite(template.goldValue) or template.goldValue < 0) then
			bad(`Item {id}: bad goldValue`)
		end
		if template.dropPool then
			pools[template.dropPool] = true
		end
	end
	local function itemExists(where: string, id: any)
		if type(id) ~= "string" or not src.Items[id] then
			bad(`{where}: unknown item {id}`)
		end
	end

	-- Loot tables
	for containerType, container in src.LootTables.Containers do
		local where = `Container {containerType}`
		if container.rarity then
			checkWeights(where, container.rarity)
		end
		for tier, weight in container.tiers do
			if tier < 1 or tier > 4 or not finite(weight) or weight <= 0 then
				bad(`{where}: bad tier weight {tier}`)
			end
		end
		if container.empty ~= nil and (not finite(container.empty) or container.empty < 0 or container.empty >= 1) then
			bad(`{where}: empty chance must be in [0, 1)`)
		end
	end
	local extraLists = { { name = "Common extras", list = src.LootTables.Common } }
	for containerType, container in src.LootTables.Containers do
		table.insert(extraLists, { name = `Container {containerType} extras`, list = container.extras or {} })
	end
	for _, entry in extraLists do
		for _, extra in entry.list do
			if not finite(extra.chance) or extra.chance <= 0 or extra.chance > 1 then
				bad(`{entry.name}: chance must be in (0, 1]`)
			end
			if extra.id then
				itemExists(entry.name, extra.id)
			elseif not pools[extra.pool] then
				bad(`{entry.name}: pool {extra.pool} has no items`)
			end
		end
	end

	-- 0.47 C01: district pool items are real items of the pool's region tier
	for poolId, pool in src.LootTables.DistrictPools or {} do
		local region = src.Regions.ById[pool.region]
		if not finite(pool.itemChance) or pool.itemChance < 0 or pool.itemChance > 1 then
			bad(`District pool {poolId}: itemChance must be in [0, 1]`)
		end
		for _, entry in pool.items or {} do
			itemExists(`District pool {poolId}`, entry.id)
			if not finite(entry.weight) or entry.weight <= 0 then
				bad(`District pool {poolId}: weight of {entry.id} must be > 0`)
			end
			local template = src.Items[entry.id]
			if template and region and template.tier ~= region.tier then
				bad(`District pool {poolId}: {entry.id} is not tier {region.tier}`)
			end
		end
	end

	-- Feature flags referenced by other config
	local function flagExists(where: string, flag: any)
		if flag ~= nil and not src.Features.Flags[flag] then
			bad(`{where}: unknown feature flag {flag}`)
		end
	end
	-- 0.47 C seams: a flagged loot extra names a real flag; pools some
	-- container (or the Common list) really rolls
	local usedPools: { [string]: boolean } = {}
	for _, entry in extraLists do
		for _, extra in entry.list do
			flagExists(entry.name, extra.flag)
			if extra.pool then
				usedPools[extra.pool] = true
			end
		end
	end

	-- Quests
	for _, def in src.Quests.List do
		local where = `Quest {def.id}`
		if not src.Quests.Givers[def.giver] then
			bad(`{where}: unknown giver {def.giver}`)
		end
		flagExists(where, def.retiredBy)
		local task = def.task
		if task.item then
			itemExists(where, task.item)
		end
		if task.container and not src.LootTables.Containers[task.container] then
			bad(`{where}: unknown container {task.container}`)
		end
		if task.lootIn and not src.LootTables.Containers[task.lootIn] then
			bad(`{where}: unknown container {task.lootIn}`)
		end
		if task.enemy and not src.Guards[task.enemy] then
			bad(`{where}: unknown enemy {task.enemy}`)
		end
		if task.condition and not src.Rarity.Conditions[task.condition] then
			bad(`{where}: unknown condition {task.condition}`)
		end
		if task.pool and not pools[task.pool] then
			bad(`{where}: pool {task.pool} has no items`)
		end
		if task.count ~= nil and (task.count ~= math.floor(task.count) or task.count < 1) then
			bad(`{where}: count must be a whole number >= 1`)
		end
		for _, id in def.reward.items or {} do
			itemExists(`{where} reward`, id)
		end
	end

	-- Shops and free claims
	for _, list in { src.Shops.Tavern, src.Shops.Home } do
		for _, offer in list do
			itemExists("Shop offer", offer.templateId)
		end
	end
	-- 0.47 C04 / C seams: vendor offers sell real, sourced, non-valuable items
	for shop, list in (src.Shops.Vendor047 or {}) :: { [string]: any } do
		for _, offer in list do
			itemExists(`Vendor offer ({shop})`, offer.templateId)
			local template = src.Items[offer.templateId]
			if template and (template.kind == "Valuable" or template.sourcePending) then
				bad(`Vendor offer {offer.templateId}: shops never sell valuables or sourcePending items`)
			end
		end
	end
	for claimId, claim in src.Player.FreeClaims do
		for _, grant in claim.items do
			itemExists(`Free claim {claimId}`, grant.templateId)
		end
	end

	-- Buildings
	for _, def in src.Buildings.List do
		flagExists(`Building {def.id}`, def.retiredBy)
	end

	-- Regions and maps
	for _, region in src.Regions.List do
		local where = `Region {region.id}`
		flagExists(where, region.flag)
		if region.mapId and not src.Maps.ById[region.mapId] then
			bad(`{where}: unknown map {region.mapId}`)
		end
	end

	-- Crosswalk: legacy ids must exist; bound targets must exist
	local legacySockets: { [string]: boolean } = {}
	for _, building in src.Hollowmere.buildings do
		for _, socket in building.containers do
			if socket.socketId then
				legacySockets[socket.socketId] = true
			end
		end
	end
	local socketTargets: { [string]: string } = {}
	local exists = {
		socket = function(id)
			return legacySockets[id] == true
		end,
		map = function(id)
			return src.Maps.ById[id] ~= nil
		end,
		quest = function(id)
			return src.Quests.ById[id] ~= nil
		end,
		building = function(id)
			return src.Buildings.ById[id] ~= nil
		end,
		itemTheme = function(theme)
			for _, template in src.Items do
				if template.theme == theme then
					return true
				end
			end
			return false
		end,
	}
	for _, entry in src.IdCrosswalk.Entries do
		local where = `Crosswalk {entry.kind}:{entry.legacy}`
		local check = exists[entry.kind]
		if not check then
			bad(`{where}: unknown kind`)
		elseif not check(entry.legacy) then
			bad(`{where}: legacy id not found`)
		end
		if entry.status == "bound" and entry.kind == "map" and not src.Regions.ById[entry.target] then
			bad(`{where}: unknown region {entry.target}`)
		end
		if entry.kind == "socket" and entry.status == "bound" then
			local target = entry.target
			if type(target) ~= "string" or not string.match(target, "^H%.C%d+%.%d+$") then
				bad(`{where}: bad socket alias {tostring(target)}`)
			elseif socketTargets[target] then
				bad(`{where}: socket alias {target} already bound to {socketTargets[target]}`)
			else
				socketTargets[target] = entry.legacy
			end
		end
	end

	-- Lineages (0.3 WP2): 7 families x 7 rarities, odds per rarity sum to 100
	local statRules = src.GearStats.Rules
	local function statExists(where: string, stat: any)
		if type(stat) ~= "string" or statRules[stat] == nil then
			bad(`{where}: unknown stat {stat}`)
		end
	end
	for _, element in src.StatCaps.ElementStat do
		statExists("StatCaps.ElementStat", element)
	end
	for stat in src.StatCaps.Caps do
		statExists("StatCaps.Caps", stat)
	end
	local cells: { [string]: string } = {}
	local gameplay: { [string]: number } = {}
	local premium: { [string]: number } = {}
	for _, lineage in src.Lineages.List do
		local where = `Lineage {lineage.id}`
		local family = src.Lineages.Families[lineage.family]
		if not family then
			bad(`{where}: unknown family {lineage.family}`)
		elseif not src.StatCaps.ElementStat[family.element] then
			bad(`{where}: family element {family.element} has no damage stat`)
		end
		if not rarities[lineage.rarity] then
			bad(`{where}: unknown rarity {lineage.rarity}`)
		end
		local cell = `{lineage.family}/{lineage.rarity}`
		if cells[cell] then
			bad(`{where}: {cell} already taken by {cells[cell]}`)
		end
		cells[cell] = lineage.id
		statExists(where, lineage.secondary)
		for _, value in { lineage.elementBonus, lineage.secondaryValue, lineage.gameplayOdds, lineage.premiumOdds } do
			if not finite(value) or value < 0 then
				bad(`{where}: values must be finite and >= 0`)
			end
		end
		if gameplay[lineage.rarity] and gameplay[lineage.rarity] ~= lineage.gameplayOdds then
			bad(`{where}: gameplay odds differ within rarity {lineage.rarity}`)
		end
		if premium[lineage.rarity] and premium[lineage.rarity] ~= lineage.premiumOdds then
			bad(`{where}: premium odds differ within rarity {lineage.rarity}`)
		end
		gameplay[lineage.rarity] = lineage.gameplayOdds
		premium[lineage.rarity] = lineage.premiumOdds
		-- A07/A08: free gameplay rolls never give Mythical or Divine
		if (lineage.rarity == "Mythical" or lineage.rarity == "Divine") and lineage.gameplayOdds ~= 0 then
			bad(`{where}: Mythical/Divine must have 0 gameplay odds`)
		end
	end
	for familyId in src.Lineages.Families do
		for _, rarity in src.Rarity.Order do
			if not cells[`{familyId}/{rarity}`] then
				bad(`Lineages: no {rarity} {familyId} lineage`)
			end
		end
	end
	local oddsPools: { [string]: { [string]: number } } = { gameplay = gameplay, premium = premium }
	for name, odds in oddsPools do
		local sum = 0
		for _, value in odds do
			sum += value
		end
		if math.abs(sum - 100) > 1e-6 then
			bad(`Lineages: {name} rarity odds sum to {sum}, not 100`)
		end
	end
	if #src.Lineages.Commons ~= 7 then
		bad(`Lineages: starting pool must be the 7 Commons, has {#src.Lineages.Commons}`)
	end
	for familyId, family in src.Lineages.Families do
		if not src.Paths.ById[family.path] then
			bad(`Lineage family {familyId}: recommended path {family.path} doesn't exist`)
		end
	end

	-- Paths (0.3 WP2)
	for _, path in src.Paths.List do
		local where = `Path {path.id}`
		if path.primary.element then
			if not src.StatCaps.ElementStat[path.primary.element] then
				bad(`{where}: unknown element {path.primary.element}`)
			end
		else
			statExists(where, path.primary.stat)
		end
		statExists(where, path.secondary.stat)
		if
			not finite(path.primary.level1)
			or not finite(path.primary.level50)
			or path.primary.level1 > path.primary.level50
		then
			bad(`{where}: primary must grow from level 1 to 50`)
		end
		if not finite(path.secondary.level50) or path.secondary.level50 < 0 then
			bad(`{where}: bad secondary`)
		end
	end

	-- World (0.3 WP4)
	local codes: { [string]: boolean } = {}
	for _, event in src.Events.List do
		local where = `Event {event.id}`
		if codes[event.code] then
			bad(`{where}: duplicate code {event.code}`)
		end
		codes[event.code] = true
		if event.enabled and not event.runtime then
			bad(`{where}: enabled without a runtime`)
		end
		if event.reward and (not finite(event.reward.gold) or event.reward.gold < 0) then
			bad(`{where}: bad reward`)
		end
		if event.hunt and not src.Guards[event.hunt.enemy] then
			bad(`{where}: unknown hunt enemy {event.hunt.enemy}`)
		end
	end
	for _, encounter in src.Encounters.List do
		if not src.Guards[encounter.enemy] then
			bad(`Encounter {encounter.id}: unknown enemy {encounter.enemy}`)
		end
		if not finite(encounter.healthScale) or encounter.healthScale <= 0 then
			bad(`Encounter {encounter.id}: bad health scale`)
		end
	end
	for _, key in { "ControlRange", "AreaRadius", "InactiveSeconds" } do
		local value = src.Events.Escort[key]
		if not finite(value) or value <= 0 then
			bad(`Events.Escort: bad {key}`)
		end
	end
	if src.Events.Escort.AreaRadius < src.Events.Escort.ControlRange then
		bad("Events.Escort: AreaRadius must be at least ControlRange")
	end
	if not finite(src.Encounters.PermanentRespawnSeconds) or src.Encounters.PermanentRespawnSeconds <= 0 then
		bad("Encounters: bad PermanentRespawnSeconds")
	end
	for bossId, seconds in src.Encounters.RespawnSecondsByBoss do
		if not (src.Encounters.ById[bossId] or string.match(bossId, "^[HSMA]%.B%d+$")) then
			bad(`Encounters: respawn time for unknown boss {bossId}`)
		end
		if not finite(seconds) or seconds <= 0 then
			bad(`Encounters: bad respawn time for {bossId}`)
		end
	end
	-- 0.46 M10.4: night variants and the night bonus item must exist
	if src.Night then
		for base, night in src.Night.Variants do
			if not src.Guards[base] or not src.Guards[night] then
				bad(`Night: unknown enemy type {base} -> {night}`)
			end
		end
		if src.Night.Bonus.item and not src.Items[src.Night.Bonus.item] then
			bad(`Night: unknown bonus item {src.Night.Bonus.item}`)
		end
	end
	-- Stats.* counters (RaidService) plus the computed Grimoire / Atlas / Ascension
	local achievementStats = { Grimoire = true, Atlas = true, Ascension = true }
	for key in (src.Data and src.Data.Template.Stats) or {} do
		achievementStats[key] = true
	end
	for _, achievement in src.Achievements.List do
		if not achievementStats[achievement.stat] then
			bad(`Achievement {achievement.id}: unknown stat {achievement.stat}`)
		end
		if not finite(achievement.count) or achievement.count < 1 then
			bad(`Achievement {achievement.id}: bad count`)
		end
	end
	for spellId, balance in src.SpellBalance.ById do
		if not src.Spells[spellId] then
			bad(`SpellBalance {spellId}: no such spell`)
		end
		for _, key in { "manaCost", "cooldown", "damage" } do
			local value = balance[key]
			if value ~= nil and (not finite(value) or value < 0) then
				bad(`SpellBalance {spellId}: bad {key}`)
			end
		end
	end
	if #src.Events.List ~= 14 then
		bad(`Events: expected the 14 approved events, found {#src.Events.List}`)
	end
	for _, secret in src.Secrets.List do
		local worldSolution = false
		for _, solution in secret.solutions do
			worldSolution = worldSolution or solution.kind == "World"
		end
		if not worldSolution then
			bad(`Secret {secret.id}: needs a solution that doesn't require a specific spell`)
		end
	end
	-- 0.46 M9.7/M9.8/CC.8: the nine Grimoire chapters and their rewards
	if src.Grimoire and src.Cosmetics then
		local seen: { [string]: boolean } = {}
		for _, chapter in src.Grimoire.Chapters do
			seen[chapter.id] = true
			if #chapter.entries == 0 then
				bad(`Grimoire {chapter.id}: no entries`)
			end
			if not finite(chapter.version) or chapter.version < 1 or chapter.version % 1 ~= 0 then
				bad(`Grimoire {chapter.id}: bad version`)
			end
			local cosmetic = src.Cosmetics[chapter.cosmetic]
			if not cosmetic or cosmetic.slot == "Title" or cosmetic.paid or cosmetic.club then
				bad(`Grimoire {chapter.id}: cosmetic {chapter.cosmetic} must be an earnable non-title cosmetic`)
			end
			local title = src.Cosmetics[chapter.title]
			if not title or title.slot ~= "Title" or title.paid then
				bad(`Grimoire {chapter.id}: title {chapter.title} must be an earnable Title cosmetic`)
			end
		end
		for _, id in
			{
				"Arcana",
				"Artifacts",
				"Bestiary",
				"Armory",
				"Atlas",
				"Chronicles",
				"Feats",
				"SpellMastery",
				"EventRecords",
			}
		do
			if not seen[id] then
				bad(`Grimoire: missing chapter {id}`)
			end
		end
		local last = 0
		for _, milestone in src.Grimoire.Milestones do
			if not finite(milestone.pct) or milestone.pct <= last or milestone.pct > 100 then
				bad("Grimoire: milestones must rise and end at most at 100 %")
			end
			last = milestone.pct
		end
	end

	-- 0.47 C02: runestones, cursed equipment, masterwork projects
	local gearKinds = { Wand = true, Armor = true, Trinket = true }
	for id, profile in (src.Runestones and src.Runestones.ById or {}) :: { [string]: any } do
		local template = src.Items[id]
		if not template or template.kind ~= "Runestone" or template.tier ~= profile.tier then
			bad(`Runestone {id}: needs a Runestone item template of tier {profile.tier}`)
		end
		if not src.GearStats.Rules[profile.stat] or not finite(profile.value) then
			bad(`Runestone {id}: bad modifier {tostring(profile.stat)}`)
		end
		if not finite(profile.fee) or profile.fee < 0 then
			bad(`Runestone {id}: bad fee`)
		end
	end
	for id, entry in (src.CursedEquipment and src.CursedEquipment.ByItem or {}) :: { [string]: any } do
		-- 0.47 C seams: every entry is a real, obtainable piece of gear
		local template = src.Items[id]
		if not template or not gearKinds[template.kind] then
			bad(`Cursed equipment {id}: not a wand, armor or trinket`)
		elseif template.sourcePending or not template.dropPool or not usedPools[template.dropPool] then
			bad(`Cursed equipment {id}: needs a live loot pool`)
		end
		if not src.GearStats.Rules[entry.penalty.stat] or not finite(entry.penalty.value) then
			bad(`Cursed equipment {id}: bad penalty`)
		end
		if not finite(entry.purify.gold) or entry.purify.gold <= 0 then
			bad(`Cursed equipment {id}: bad purification fee`)
		end
	end
	for id, project in (src.GearProjects and src.GearProjects.ById or {}) :: { [string]: any } do
		local base, output, trophy = src.Items[project.base], src.Items[project.output], src.Items[project.trophy]
		if not base or not output or not gearKinds[base.kind] or base.kind ~= output.kind then
			bad(`Gear project {id}: base and output must be gear of the same kind`)
		elseif output.tier <= base.tier then
			bad(`Gear project {id}: the output must be a higher tier`)
		end
		local quest = src.Quests.ById[project.quest] or (src.Quests047 and src.Quests047.ById[project.quest])
		if not trophy or not quest then
			bad(`Gear project {id}: unknown trophy or quest`)
		end
	end

	table.sort(problems)
	return problems
end

return ConfigCheck
