--!strict
-- Rarity secondaries on dropped equipment (0.3 completion,
-- EQUIPMENT_BALANCE_v0.1). Pure, shared, unit-tested.
-- Budget points by rarity Common..Divine 0/2/4/6/9/12/15 split over
-- 0/1/1/2/2/3/3 distinct attributes, at most 6 points per attribute.
-- Slot pools: Wand damage/crit/mana/cooldown/manaCost/healing; Armor
-- health/mana/speed; Trinket all; Bag none. Stored on the instance as
-- r = rarity, s = { attribute = points }; no rarity multiplier on tier.

local Rarity = require(script.Parent.Parent.Config.Rarity)

local GearRarity = {}

GearRarity.Budget =
	table.freeze({ Common = 0, Uncommon = 2, Rare = 4, Epic = 6, Legendary = 9, Mythical = 12, Divine = 15 })
GearRarity.Attributes =
	table.freeze({ Common = 0, Uncommon = 1, Rare = 1, Epic = 2, Legendary = 2, Mythical = 3, Divine = 3 })
GearRarity.MaxPerAttribute = 6

-- attribute -> { stat, value per point, rule-aware: Mult stats are 1 - x }
GearRarity.PerPoint = table.freeze({
	damage = { stat = "damageBonus", value = 0.01 },
	crit = { stat = "critChance", value = 0.005 },
	health = { stat = "maxHealthPct", value = 0.01 },
	mana = { stat = "maxMana", value = 1 },
	cooldown = { stat = "cooldown", value = -0.005, mult = true },
	manaCost = { stat = "manaCost", value = -0.005, mult = true },
	healing = { stat = "healBonus", value = 0.01 },
	speed = { stat = "groundSpeed", value = 0.005 },
	search = { stat = "searchTime", value = -0.01, mult = true },
})

GearRarity.Pools = table.freeze({
	Wand = { "damage", "crit", "mana", "cooldown", "manaCost", "healing" },
	Armor = { "health", "mana", "speed" },
	Trinket = { "damage", "crit", "health", "mana", "cooldown", "manaCost", "healing", "speed", "search" },
	Bag = {},
})

-- Picks a rarity with Config/Rarity weights (the same odds as valuables).
function GearRarity.rollRarity(rng: Random): string
	local total = 0
	for _, id in Rarity.Order do
		total += Rarity.Weights[id] or 0
	end
	local roll = rng:NextNumber() * total
	for _, id in Rarity.Order do
		roll -= Rarity.Weights[id] or 0
		if roll < 0 then
			return id
		end
	end
	return "Common"
end

-- Secondaries for a gear kind at a rarity: exactly the budget, spread over
-- distinct attributes, each <= MaxPerAttribute.
function GearRarity.roll(rng: Random, kind: string, rarity: string): { [string]: number }
	local pool = table.clone(GearRarity.Pools[kind] or {})
	local budget = GearRarity.Budget[rarity] or 0
	local count = math.min(GearRarity.Attributes[rarity] or 0, #pool)
	local result: { [string]: number } = {}
	if budget <= 0 or count <= 0 then
		return result
	end
	local chosen = {}
	for _ = 1, count do
		table.insert(chosen, table.remove(pool, rng:NextInteger(1, #pool)) :: string)
	end
	local left = budget
	for i, attribute in chosen do
		local remainingSlots = count - i
		local cap = math.min(GearRarity.MaxPerAttribute, left - remainingSlots)
		local minimum = math.max(1, left - remainingSlots * GearRarity.MaxPerAttribute)
		local points = if i == count then left else rng:NextInteger(minimum, math.max(minimum, cap))
		result[attribute] = points
		left -= points
	end
	return result
end

-- Modifiers (Util/Modifiers shape) from an equipped item's secondaries.
function GearRarity.modifiers(slot: string, item: any): { { source: string, stat: string, value: number } }
	local list = {}
	for attribute, points in (item and item.s or {}) :: { [string]: number } do
		local def = GearRarity.PerPoint[attribute]
		if def and type(points) == "number" and points > 0 then
			local value = if def.mult then 1 + def.value * points else def.value * points
			table.insert(list, { source = `rarity:{slot}`, stat = def.stat, value = value })
		end
	end
	return list
end

return GearRarity
