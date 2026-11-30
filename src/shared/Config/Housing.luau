--!strict
-- Housing structure (Update 0.3 WP6, MASTER_DESIGN housing). Candidate
-- values; prices pending the economy pass. Data only in 0.3: the 0.25 house
-- tiers (Config/Houses) keep working; these map onto them when WP6's
-- property migration is enabled (not yet).
--   Neighborhoods: 4 tiers, govern crafting / research tier.
--   Properties: 5 cosmetic tiers (space, chest spots); never gate combat or
--   tier facilities. A20: the free rented Tavern room is the baseline.
--   Chests: 10 / 20 / 35 / 50 slots; ownership survives Ascension (A21).

return table.freeze({
	Version = 1,
	Neighborhoods = table.freeze({
		{ id = "Willowbrook", tier = 1 },
		{ id = "Silvergrove", tier = 2 },
		{ id = "Mooncrest", tier = 3 },
		{ id = "Aetherhaven", tier = 4 },
	}),
	Properties = table.freeze({
		{ id = "TavernRoom", chestSpots = 1, rent = 0 }, -- A20 baseline, no rent
		{ id = "Cottage", chestSpots = 2, rent = 0 },
		{ id = "Townhouse", chestSpots = 3, rent = 0 },
		{ id = "Manor", chestSpots = 4, rent = 0 },
		{ id = "Tower", chestSpots = 5, rent = 0 },
		{ id = "AstralEstate", chestSpots = 6, rent = 0 },
	}),
	ChestSizes = table.freeze({ 10, 20, 35, 50 }),
	ChestPrices = table.freeze({ 500, 1500, 4000, 9000 }), -- candidate gold prices (economy defaults)
})
