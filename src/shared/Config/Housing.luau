--!strict
-- Housing structure (Update 0.3 WP6, MASTER_DESIGN housing). Candidate
-- values; prices pending the economy pass. Data only in 0.3: the 0.25 house
-- tiers (Config/Houses) keep working; these map onto them when WP6's
-- property migration is enabled (not yet).
--   Neighborhoods: 4 tiers, govern crafting / research tier (Util/Relocation).
--   Properties: 5 cosmetic tiers (space, chest spots); never gate combat or
--   tier facilities. A20: the free rented Tavern room is the baseline.
--   Chests: 10 / 20 / 35 / 50 slots; ownership survives Ascension (A21).

return table.freeze({
	Version = 1,
	-- FD46-01 (founder 2026-12-03): relocation at the property clerk. Level
	-- gates 1/10/35/60 are the approved ones (FB, "same as map"); `price` is
	-- the gold to move INTO that tier (provisional, Claude 0.46; calibration
	-- 0.65). Moving up several tiers pays every tier passed. `siteId` is the
	-- authored neighborhood place (AuthoredCatalog.NeighborhoodIdsByPropertyName).
	Neighborhoods = table.freeze({
		table.freeze({ id = "Willowbrook", tier = 1, level = 1, price = 0, siteId = "H.HOME" }),
		table.freeze({ id = "Silvergrove", tier = 2, level = 10, price = 6000, siteId = "S.HOME" }),
		table.freeze({ id = "Mooncrest", tier = 3, level = 35, price = 20000, siteId = "M.HOME" }),
		table.freeze({ id = "Aetherhaven", tier = 4, level = 60, price = 55000, siteId = "A.HOME" }),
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
