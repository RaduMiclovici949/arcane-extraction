--!strict
-- What a player's house buildings add up to (Config/Buildings). Pure
-- functions over the saved House.Buildings list, so every owner computes
-- the same numbers: InventoryService (stash slots), BuildingService (gold
-- cap), and the client (display). Unit-tested.

local Buildings = require(script.Parent.Parent.Config.Buildings)

local HouseBonuses = {}

type Building = { Type: string, Level: number }

-- Level of a building type (0 = not built).
function HouseBonuses.level(buildings: { Building }?, buildingType: string): number
	local level = 0
	for _, building in (buildings or {}) :: { Building } do
		if building.Type == buildingType then
			level = math.max(level, building.Level)
		end
	end
	return level
end

-- Extra stash slots from storage buildings (Storage Cellar).
function HouseBonuses.stashSlots(buildings: { Building }?): number
	local total = 0
	for _, building in (buildings or {}) :: { Building } do
		local def = Buildings.ById[building.Type]
		local level = def and def.levels[building.Level]
		if level and level.stashSlots then
			total += level.stashSlots
		end
	end
	return total
end

-- Hours of passive gold a production building holds (Treasury doubles it).
function HouseBonuses.productionCapHours(buildings: { Building }?): number
	return if HouseBonuses.level(buildings, "Treasury") > 0
		then Buildings.TreasuryCapHours
		else Buildings.OfflineCapHours
end

-- Gold back for demolishing a building at this level.
function HouseBonuses.demolishRefund(buildingType: string, level: number): number
	local def = Buildings.ById[buildingType]
	local spent = 0
	for i = 1, math.min(level, if def then #def.levels else 0) do
		spent += (def :: Buildings.BuildingDef).levels[i].cost
	end
	return math.floor(spent * Buildings.DemolishRefund)
end

return HouseBonuses
