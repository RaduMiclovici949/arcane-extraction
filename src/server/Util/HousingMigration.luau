--!strict
-- 0.25 house -> 0.3 property plan (0.3 completion, WP6). Pure, unit-tested.
-- NOT run on saves yet: switching property data needs the founder's
-- approval of the migration (it changes what players own); until then the
-- 0.25 House keeps working. This produces the exact, reviewable plan:
--   * House.Tier 0 -> the free Tavern room (A20); 1-4 -> Cottage, Townhouse,
--     Manor, Tower (same names as 0.25 tiers; never a downgrade).
--   * Neighborhood tier 1 (Willowbrook) for everyone: 0.25 had one
--     neighborhood; higher neighborhoods unlock by progression later.
--   * Buildings, furniture and levels carry over unchanged (whole plot moves).
--   * Nothing is deleted; the plan keeps the source tier for rollback.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Housing = require(ReplicatedStorage.Shared.Config.Housing)

local HousingMigration = {}

-- index = 0.25 House.Tier + 1
local PROPERTY_BY_TIER = { "TavernRoom", "Cottage", "Townhouse", "Manor", "Tower" }

export type Plan = {
	property: string,
	neighborhood: string,
	buildings: { any },
	furniture: { [string]: string },
	sourceTier: number,
}

function HousingMigration.plan(house: any): Plan
	local tier = if type(house) == "table" and type(house.Tier) == "number" then house.Tier else 0
	tier = math.clamp(math.floor(tier), 0, 4)
	return {
		property = PROPERTY_BY_TIER[tier + 1],
		neighborhood = Housing.Neighborhoods[1].id,
		buildings = if type(house) == "table" and type(house.Buildings) == "table" then house.Buildings else {},
		furniture = if type(house) == "table" and type(house.Furniture) == "table" then house.Furniture else {},
		sourceTier = tier,
	}
end

-- Chest spots of a planned property (never fewer than the free room's).
function HousingMigration.chestSpots(plan: Plan): number
	for _, property in Housing.Properties do
		if property.id == plan.property then
			return property.chestSpots
		end
	end
	return Housing.Properties[1].chestSpots
end

return HousingMigration
