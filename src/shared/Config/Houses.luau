--!strict
-- House tiers (DESIGN §8). Buying tier 1 gives you a house; each upgrade
-- costs the next tier's price. House tier gates the home shop and how many
-- buildings you can place.

export type HouseTier = {
	tier: number,
	displayName: string,
	price: number, -- gold to buy (tier 1) or upgrade to (tier 2+)
	buildingSlots: number,
}

local tiers: { HouseTier } = {
	-- [DEFAULT] prices and slots
	{ tier = 1, displayName = "Cottage", price = 2000, buildingSlots = 3 },
	{ tier = 2, displayName = "Townhouse", price = 8000, buildingSlots = 4 },
	{ tier = 3, displayName = "Manor", price = 25000, buildingSlots = 5 },
	{ tier = 4, displayName = "Wizard's Tower", price = 80000, buildingSlots = 6 }, -- slots 3/4/5/6: UPDATE_0.2 §5
}

for i, def in tiers do
	assert(def.tier == i, "House tiers must be listed in order 1..4")
	table.freeze(def)
end

return table.freeze({
	Tiers = table.freeze(tiers),
	MaxTier = #tiers,
})
