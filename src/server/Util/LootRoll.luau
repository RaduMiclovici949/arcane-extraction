--!strict
-- Rolling a container's loot (Config/LootTables) and a found valuable's
-- condition (Config/Rarity). Pure functions, unit-tested in
-- tests/Logic.spec.luau: pass a Roblox Random (tests pass a seeded
-- stand-in with the same NextNumber()).

local Config = game:GetService("ReplicatedStorage").Shared.Config
local LootTables = require(Config.LootTables)
local Items = require(Config.Items)
local Rarity = require(Config.Rarity)
local Jackpots = require(Config.Jackpots)
local ItemRules = require(game:GetService("ReplicatedStorage").Shared.Util.ItemRules)
local FeatureFlags = require(game:GetService("ReplicatedStorage").Shared.Util.FeatureFlags)
local ReleaseGates = require(game:GetService("ReplicatedStorage").Shared.Util.ReleaseGates)

local Catalog = require(script.Parent.AuthoredCatalog)
local LootRoll = {}
local localItems: { [string]: string } = {}
for _, region in Catalog.Regions do
	for _, pool in region.lootPools do
		assert(Items[pool.localItem], "Unregistered regional drop " .. pool.localItem)
		localItems[pool.id] = pool.localItem
	end
end

-- Provisional chance for the additional regional slot; ordinary rolls keep their original distribution.
local localChance: { [string]: number } = { Common = 0.35, Uncommon = 0.18, Rare = 0.08 }

-- valuables[theme][tier][rarity] = { templateId }
local valuables: { [string]: { [number]: { [string]: { string } } } } = {}
-- pools[dropPool] = { template }
local pools: { [string]: { Items.ItemTemplate } } = {}

for id, template in Items do
	if template.kind == "Valuable" and template.theme then
		local byTier = valuables[template.theme] or {}
		valuables[template.theme] = byTier
		local byRarity = byTier[template.tier] or {}
		byTier[template.tier] = byRarity
		local rarity = ItemRules.rarityOf(template)
		byRarity[rarity] = byRarity[rarity] or {}
		table.insert(byRarity[rarity], id)
	end
	if template.dropPool then
		pools[template.dropPool] = pools[template.dropPool] or {}
		table.insert(pools[template.dropPool], template)
	end
end
-- Stable order so a seed always gives the same result
for _, byTier in valuables do
	for _, byRarity in byTier do
		for _, list in byRarity do
			table.sort(list)
		end
	end
end
for _, list in pools do
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
end

local LEGENDARY = table.find(Rarity.Order, "Legendary") :: number

local function pickWeighted(weights: { [string]: number } | { [number]: number }, keys: { any }, rng: Random): any
	local total = 0
	for _, key in keys do
		total += (weights :: any)[key] or 0
	end
	if total <= 0 then
		return nil
	end
	local pick = rng:NextNumber() * total
	for _, key in keys do
		pick -= (weights :: any)[key] or 0
		if pick <= 0 then
			return key
		end
	end
	return keys[#keys]
end

-- Candidates for one rarity in this container (themes + Jackpot, allowed tiers).
local function candidates(container: LootTables.Container, rarity: string, tier: number): { string }
	local result: { string } = {}
	local themes = table.clone(container.themes)
	table.insert(themes, "Jackpot")
	for _, theme in themes do
		local list = valuables[theme] and valuables[theme][tier] and valuables[theme][tier][rarity]
		if list then
			for _, id in list do
				table.insert(result, id)
			end
		end
	end
	return result
end

local function rollValuable(
	container: LootTables.Container,
	rng: Random,
	rareLuck: number,
	source: Jackpots.Source,
	site: LootTables.SiteProfile?,
	walkUp: boolean?
): string?
	local weights = table.clone(container.rarity or Rarity.Weights) :: { [string]: number }
	-- 0.49 F4: a guarded / secured site shifts the container's own weights
	if site then
		for rarity, factor in site.rarity do
			weights[rarity] = (weights[rarity] or 0) * factor
		end
	end
	-- 0.46 FD46-02: Mythical / Divine by the source's risk (not raised by luck)
	weights.Mythical = Jackpots.Rates[source].Mythical
	weights.Divine = Jackpots.Rates[source].Divine
	if rareLuck > 0 then
		weights.Epic = (weights.Epic or 0) * (1 + rareLuck)
		weights.Legendary = (weights.Legendary or 0) * (1 + rareLuck)
	end
	local rarity = pickWeighted(weights, Rarity.Order, rng)
	-- Walk down the rarities until this container has something; a placed
	-- 0.49 roll then walks up (never past Legendary) instead of coming up dead
	local start = table.find(Rarity.Order, rarity) or 1
	local order: { number } = {}
	for index = start, 1, -1 do
		table.insert(order, index)
	end
	if walkUp then
		for index = start + 1, LEGENDARY do
			table.insert(order, index)
		end
	end
	for _, index in order do
		local wanted = Rarity.Order[index]
		local tiers: { number } = {}
		for tier in container.tiers do
			if #candidates(container, wanted, tier) > 0 then
				table.insert(tiers, tier)
			end
		end
		table.sort(tiers)
		local tier = pickWeighted(container.tiers, tiers, rng)
		if tier then
			local list = candidates(container, wanted, tier)
			return list[math.floor(rng:NextNumber() * #list) + 1]
		end
	end
	return nil
end

-- 0.46 FB.8: how long a depleted container takes to refresh, by where it
-- stands: outside buildings (legal) / in a home / in a secure building.
function LootRoll.refreshSeconds(buildingType: string?, inBuilding: boolean): number
	if not inBuilding then
		return LootTables.RefreshSeconds.Legal
	end
	return if buildingType and LootTables.SecureBuildings[buildingType]
		then LootTables.RefreshSeconds.Secure
		else LootTables.RefreshSeconds.Residential
end

-- [DEFAULT] (0.46 autonomous design, M3.6 "~0.5%")
LootRoll.TierUpChance = 0.005

-- M3.6: the tier cap of one gear draw (`roll` in [0, 1)).
function LootRoll.gearCap(maxTier: number, roll: number): number
	if maxTier < 4 and roll < LootRoll.TierUpChance then
		return maxTier + 1
	end
	return maxTier
end

-- Template ids of a pool within [minTier, maxTier] (0.47: minTier for the
-- FA-0.47-01 tome bands), in the pool's stable id order.
function LootRoll.poolCandidates(pool: string, minTier: number, maxTier: number): { string }
	local list: { string } = {}
	for _, template in (pools[pool] or {}) :: { Items.ItemTemplate } do
		if template.tier <= maxTier and template.tier >= minTier then
			table.insert(list, template.id)
		end
	end
	return list
end

-- 0.47 H release: the candidates a pool draw can give now, without items a
-- flag holds back (a Chapter A spell's tome / scroll, Shared/Util/ReleaseGates).
-- Equals poolCandidates whenever those flags are on (same RNG, same picks).
function LootRoll.liveCandidates(pool: string, minTier: number, maxTier: number): { string }
	local list: { string } = {}
	for _, id in LootRoll.poolCandidates(pool, minTier, maxTier) do
		if ReleaseGates.itemLive(id) then
			table.insert(list, id)
		end
	end
	return list
end

local function rollExtra(extra: LootTables.Extra, rng: Random): string?
	-- 0.47 C seams: a flagged extra is skipped (no RNG draw) while its flag is off
	if extra.flag and not FeatureFlags.isEnabled(extra.flag) then
		return nil
	end
	if rng:NextNumber() >= extra.chance then
		return nil
	end
	if extra.id then
		return extra.id
	end
	if extra.items then
		local total = 0
		for _, entry in extra.items do
			total += entry.weight
		end
		local pick = rng:NextNumber() * total
		for _, entry in extra.items do
			pick -= entry.weight
			if pick <= 0 then
				return entry.id
			end
		end
		return nil
	end
	-- 0.46 M3.6: a very rare gear draw reaches one tier higher (T4 cap); it can
	-- be carried and extracted but not equipped in this region (GearRules).
	local maxTier = extra.maxTier or 4
	if extra.pool == "Gear" and maxTier < 4 then
		maxTier = LootRoll.gearCap(maxTier, rng:NextNumber())
	end
	local list = LootRoll.liveCandidates(extra.pool or "", extra.minTier or 1, maxTier)
	if #list == 0 then
		return nil
	end
	return list[math.floor(rng:NextNumber() * #list) + 1]
end

-- Template ids this container gives (empty if the type is unknown).
-- rareLuck: Lucky Clover bonus to Epic/Legendary weights (0 = none).
-- bonusRolls: extra valuable rolls (Observatory prophecy).
-- 0.46 (audit F-01): the four regions are the four equipment tiers (MASTER
-- DESIGN §3, "one per equipment tier"; 0.4.2 "existing weighted tier
-- tables"). A container in a tier-N region rolls its own tier weights moved
-- up N-1 tiers (capped at 4), and its pool extras reach N-1 tiers higher.
-- A weight moves only as far as the container's own themes have valuables
-- (a kitchen cupboard has tier-1 kitchenware in any region; studies, crypts,
-- treasure rooms scale): never down, never into a tier with nothing to roll.
-- Tier 1 (Hollowmere) is unchanged. Weights stay [DEFAULT] (balance: 0.65).
local function themesHaveTier(themes: { string }, tier: number): boolean
	for _, theme in themes do
		if valuables[theme] and valuables[theme][tier] then
			return true
		end
	end
	return false
end

local function forRegion(container: LootTables.Container, regionTier: number?): LootTables.Container
	local shift = math.clamp(math.floor(regionTier or 1) - 1, 0, 3)
	if shift == 0 then
		return container
	end
	local tiers: { [number]: number } = {}
	for tier, weight in container.tiers do
		local moved = math.min(4, tier + shift)
		while moved > tier and not themesHaveTier(container.themes, moved) do
			moved -= 1
		end
		tiers[moved] = (tiers[moved] or 0) + weight
	end
	local extras: { LootTables.Extra } = {}
	for _, extra in (container.extras or {}) :: { LootTables.Extra } do
		table.insert(
			extras,
			if extra.pool
				then {
					pool = extra.pool,
					chance = extra.chance,
					minTier = if extra.minTier then math.min(4, extra.minTier + shift) else nil,
					maxTier = math.min(4, (extra.maxTier or 4) + shift),
					flag = extra.flag,
				}
				else extra
		)
	end
	return {
		displayName = container.displayName,
		rolls = container.rolls,
		searchSeconds = container.searchSeconds,
		themes = container.themes,
		tiers = tiers,
		empty = container.empty,
		rarity = container.rarity,
		extras = extras,
	}
end
LootRoll.forRegion = forRegion

-- 0.47 B02: a container of `containerType` searched at a socket that names a
-- district pool (LootTables.DistrictPools) rolls the district's themes and
-- the pool kind's empty chance; everything else stays the container's. An
-- unknown or absent pool leaves the container unchanged (never empty).
-- 0.47 C01: plus one extra pick among the pool's bound candidate items.
local function withPool(container: LootTables.Container, districtPool: string?): LootTables.Container
	local pool = districtPool and LootTables.DistrictPools[districtPool]
	if not pool then
		return container
	end
	local extras: { LootTables.Extra } = table.clone(container.extras or {})
	if #pool.items > 0 then
		table.insert(extras, { items = pool.items, chance = pool.itemChance })
	end
	return {
		displayName = container.displayName,
		rolls = container.rolls,
		searchSeconds = container.searchSeconds,
		themes = pool.themes,
		tiers = container.tiers,
		empty = pool.empty,
		rarity = container.rarity,
		extras = extras,
	}
end
LootRoll.withPool = withPool

-- 0.49 F4: a placed world container's capacity and site (LootTables.Capacity049).
-- `site` is the building's risk (LootRoll.siteRisk), nil = an ordinary site
-- (Capacity049.Sites.Ordinary).
export type Placed = { site: string? }

-- The risk of a building type (LootTables.Capacity049.SiteRisk), or nil.
function LootRoll.siteRisk(buildingType: string?): string?
	return if buildingType then LootTables.Capacity049.SiteRisk[buildingType] else nil
end

-- The 0.49 capacity class of a container type (nil = keeps its own table).
function LootRoll.capacityOf(containerType: string): LootTables.CapacityClass?
	local class = LootTables.Capacity049.ByType[containerType]
	return if class then LootTables.Capacity049.Classes[class] else nil
end

-- regionTier: tier of the region the container is in (nil = 1, Hollowmere).
-- districtPool: the socket's DistrictLootPool (0.47 B02), nil = none.
-- placed: a container placed in the world (LootService, 0.49 F4); while
-- Capacity049.Flag is on it rolls its class's count and its site's rarity.
-- Every other caller (enemy drops, ladders, caches) leaves it nil: unchanged.
function LootRoll.roll(
	containerType: string,
	rng: Random,
	rareLuck: number?,
	bonusRolls: number?,
	regionalPool: string?,
	regionTier: number?,
	districtPool: string?,
	placed: Placed?
): { string }
	local base = LootTables.Containers[containerType]
	local result: { string } = {}
	if not base then
		return result
	end
	local container = forRegion(withPool(base, districtPool), regionTier)
	local rolls, empty = container.rolls, container.empty or 0
	local site: LootTables.SiteProfile? = nil
	local walkUp = false
	if placed and FeatureFlags.isEnabled(LootTables.Capacity049.Flag) then
		walkUp = true
		local class = LootRoll.capacityOf(containerType)
		if class then
			rolls = class.minRolls
			if class.rolls > class.minRolls then
				rolls += math.floor(rng:NextNumber() * (class.rolls - class.minRolls + 1))
			end
			empty = math.min(empty, class.maxEmpty)
		end
		site = LootTables.Capacity049.Sites[placed.site or "Ordinary"]
		if site and site.empty then
			empty = math.min(empty, site.empty)
		end
	end
	for _ = 1, rolls + (bonusRolls or 0) do
		if rng:NextNumber() >= empty then
			local id = rollValuable(container, rng, rareLuck or 0, Jackpots.sourceOf(containerType), site, walkUp)
			if id then
				table.insert(result, id)
			end
		end
	end
	local lists: { { LootTables.Extra } } = { container.extras or {}, LootTables.Common }
	for _, list in lists do
		for _, extra in list do
			local id = rollExtra(extra, rng)
			if id then
				table.insert(result, id)
			end
		end
	end
	local localId = regionalPool and localItems[regionalPool]
	if localId and rng:NextNumber() < localChance[ItemRules.rarityOf(Items[localId])] then
		table.insert(result, localId)
	end
	return result
end

-- 0.46 FD46-02: one independent major-source jackpot draw (bosses, event
-- bosses) at an item tier: a Mythical or Divine collectible, or nil.
function LootRoll.rollJackpot(rng: Random, tier: number): string?
	local rate = (Jackpots.Rates :: any).major :: { Mythical: number, Divine: number }
	local pick = rng:NextNumber() * 100
	local rarity = if pick < rate.Divine then "Divine" elseif pick < rate.Divine + rate.Mythical then "Mythical" else nil
	if not rarity then
		return nil
	end
	local list = valuables.Jackpot and valuables.Jackpot[math.clamp(tier, 1, 4)]
	local ids = list and list[rarity]
	return if ids and #ids > 0 then ids[math.floor(rng:NextNumber() * #ids) + 1] else nil
end

-- Condition code ("D"/"W"/"F"/"P") for a found valuable. pristineBonus is
-- added to Pristine's share (Rabbit's Foot: 0.03 = +3 percentage points).
function LootRoll.rollCondition(rng: Random, pristineBonus: number?): string
	local weights: { [string]: number } = {}
	local total = 0
	for id, def in Rarity.Conditions :: any do
		weights[id] = def.weight
		total += def.weight
	end
	weights.Pristine += (pristineBonus or 0) * total
	local condition = pickWeighted(weights, Rarity.ConditionOrder, rng) or "Fine"
	return Rarity.Conditions[condition].code
end

-- Valuables this container can roll at all (for tests and tools).
function LootRoll.possibleValuables(containerType: string, regionTier: number?, districtPool: string?): { string }
	local base = LootTables.Containers[containerType]
	local result: { string } = {}
	if base then
		local container = forRegion(withPool(base, districtPool), regionTier)
		for _, rarity in Rarity.Order do
			for tier in container.tiers do
				for _, id in candidates(container, rarity, tier) do
					table.insert(result, id)
				end
			end
		end
	end
	return result
end

return LootRoll
