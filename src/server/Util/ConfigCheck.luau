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
	Items: any,
	Rarity: any,
	LootTables: any,
	Quests: any,
	Guards: any,
	Shops: any,
	Player: any,
	Maps: any,
	Regions: any,
	Features: any,
	IdCrosswalk: any,
	Buildings: any,
}

local ConfigCheck = {}

-- The live configuration.
function ConfigCheck.sources(): Sources
	return {
		Items = require(Config.Items),
		Rarity = require(Config.Rarity),
		LootTables = require(Config.LootTables),
		Quests = require(Config.Quests),
		Guards = require(Config.Guards),
		Shops = require(Config.Shops),
		Player = require(Config.Player),
		Maps = require(Config.Maps),
		Regions = require(Config.Regions),
		Features = require(Config.Features),
		IdCrosswalk = require(Config.IdCrosswalk),
		Buildings = require(Config.Buildings),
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

	-- Feature flags referenced by other config
	local function flagExists(where: string, flag: any)
		if flag ~= nil and not src.Features.Flags[flag] then
			bad(`{where}: unknown feature flag {flag}`)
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
	local exists = {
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
	end

	table.sort(problems)
	return problems
end

return ConfigCheck
