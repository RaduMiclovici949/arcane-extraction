--!strict
-- Rolling a container's loot (Config/LootTables) and a found valuable's
-- condition (Config/Rarity). Pure functions, unit-tested in
-- tests/Logic.spec.luau: pass a Roblox Random (tests pass a seeded
-- stand-in with the same NextNumber()).

local Config = game:GetService("ReplicatedStorage").Shared.Config
local LootTables = require(Config.LootTables)
local Items = require(Config.Items)
local Rarity = require(Config.Rarity)
local ItemRules = require(game:GetService("ReplicatedStorage").Shared.Util.ItemRules)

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

local function rollValuable(container: LootTables.Container, rng: Random, rareLuck: number): string?
	local weights = table.clone(container.rarity or Rarity.Weights) :: { [string]: number }
	if rareLuck > 0 then
		weights.Epic = (weights.Epic or 0) * (1 + rareLuck)
		weights.Legendary = (weights.Legendary or 0) * (1 + rareLuck)
	end
	local rarity = pickWeighted(weights, Rarity.Order, rng)
	-- Walk down the rarities until this container has something
	local start = table.find(Rarity.Order, rarity) or 1
	for index = start, 1, -1 do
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

local function rollExtra(extra: LootTables.Extra, rng: Random): string?
	if rng:NextNumber() >= extra.chance then
		return nil
	end
	if extra.id then
		return extra.id
	end
	local list: { string } = {}
	for _, template in (pools[extra.pool or ""] or {}) :: { Items.ItemTemplate } do
		if template.tier <= (extra.maxTier or 4) then
			table.insert(list, template.id)
		end
	end
	if #list == 0 then
		return nil
	end
	return list[math.floor(rng:NextNumber() * #list) + 1]
end

-- Template ids this container gives (empty if the type is unknown).
-- rareLuck: Lucky Clover bonus to Epic/Legendary weights (0 = none).
-- bonusRolls: extra valuable rolls (Observatory prophecy).
function LootRoll.roll(
	containerType: string,
	rng: Random,
	rareLuck: number?,
	bonusRolls: number?,
	regionalPool: string?
): { string }
	local container = LootTables.Containers[containerType]
	local result: { string } = {}
	if not container then
		return result
	end
	for _ = 1, container.rolls + (bonusRolls or 0) do
		if rng:NextNumber() >= (container.empty or 0) then
			local id = rollValuable(container, rng, rareLuck or 0)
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
function LootRoll.possibleValuables(containerType: string): { string }
	local container = LootTables.Containers[containerType]
	local result: { string } = {}
	if container then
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
