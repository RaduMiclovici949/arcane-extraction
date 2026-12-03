--!strict
-- The Veiled Exchange (0.46 WP16; M10.19-M10.21, WS.3, CAT.q.17). Pure, unit-tested.
--   The Nameless Merchant relocates about every WindowSeconds; each
--   appearance (window) rolls 5-8 offers from tomes, materials, cursed
--   artifacts, treasure maps and burglary tools, each rare with 10 %
--   chance (a higher-tier tome or a strong cursed artifact). Stock is
--   limited: each offer sells once per server (the caller keeps `left`).
--   Never bound or quest items (they aren't in the pools).
--   Prices are banked gold; what you buy is run loot (MerchantService).
-- Cosmetics are not sold here: cosmetics are unlock rights, not run loot.
-- Numbers are [DEFAULT] 0.46 autonomous candidates.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Items = require(ReplicatedStorage.Shared.Config.Items)
local Spells = require(ReplicatedStorage.Shared.Config.Spells)

local VeiledStock = {}

VeiledStock.WindowSeconds = 600
VeiledStock.MinOffers = 5
VeiledStock.MaxOffers = 8
VeiledStock.RareChance = 0.10

export type Offer = { id: string, price: number, rare: boolean, left: number }

local TOOLS = table.freeze({
	Tool_Lockpick = 38,
	Tool_BreachCharge = 45,
	Key_Strongroom = 90,
	Key_ManorVault = 140,
	Key_BanditStrongbox = 80,
	Key_Warehouse = 70,
	Key_MineGate = 110,
})

local function cursedOf(maxTier: number, minTier: number): { string }
	local list: { string } = {}
	for id, template in Items :: any do
		if template.cursed and template.tier <= maxTier and template.tier >= minTier then
			table.insert(list, id)
		end
	end
	table.sort(list)
	return list
end

local function tomesOf(tier: number): { string }
	local list: { string } = {}
	for spellId, spell in Spells :: any do
		local id = `Spell_{spellId}`
		if spell.source == "Loot" and spell.tier == tier and (Items :: any)[id] then
			table.insert(list, id)
		end
	end
	table.sort(list)
	return list
end

-- Price of one offer: tools fixed; tomes and cursed artifacts above their
-- merchant value, so buying here and selling to a merchant always loses gold.
function VeiledStock.price(id: string, rare: boolean): number
	local template = (Items :: any)[id]
	local base = TOOLS[id]
		or (if id == "Val_TreasureMap" then 160 elseif id == "Material_Essence" then 55 else nil)
		or math.max(30, math.ceil((template and template.goldValue or 30) * 1.25))
	return if rare then math.ceil(base * 1.5) else base
end

local function pick(rng: Random, list: { string }): string?
	if #list == 0 then
		return nil
	end
	return list[rng:NextInteger(1, #list)]
end

-- Offers for one appearance: deterministic from the server seed, the
-- window index and the region tier.
function VeiledStock.roll(seed: number, window: number, tier: number): { Offer }
	local t = math.clamp(math.floor(tier), 1, 4)
	local rng = Random.new(seed * 104729 + window)
	local count = rng:NextInteger(VeiledStock.MinOffers, VeiledStock.MaxOffers)
	local toolIds: { string } = {}
	for id: string in TOOLS :: any do
		if (Items :: any)[id] then
			table.insert(toolIds, id)
		end
	end
	table.sort(toolIds)
	local offers: { Offer } = {}
	local used: { [string]: boolean } = {}
	local guard = 0
	while #offers < count and guard < 100 do
		guard += 1
		local rare = rng:NextNumber() < VeiledStock.RareChance
		local id: string?
		if rare then
			id = if rng:NextNumber() < 0.5
				then pick(rng, tomesOf(math.min(4, t + 1)))
				else pick(rng, cursedOf(4, math.max(3, t)))
		else
			local kind = rng:NextInteger(1, 5)
			id = if kind == 1
				then pick(rng, tomesOf(t))
				elseif kind == 2 then "Material_Essence"
				elseif kind == 3 then pick(rng, cursedOf(t, 1))
				elseif kind == 4 then "Val_TreasureMap"
				else pick(rng, toolIds)
		end
		if id and (Items :: any)[id] and not used[id] then
			used[id] = true
			table.insert(offers, { id = id, price = VeiledStock.price(id, rare), rare = rare, left = 1 })
		end
	end
	return offers
end

-- The window (appearance index) at `now` and when it ends.
function VeiledStock.window(now: number): (number, number)
	local index = math.floor(now / VeiledStock.WindowSeconds)
	return index, (index + 1) * VeiledStock.WindowSeconds
end

return table.freeze(VeiledStock)
