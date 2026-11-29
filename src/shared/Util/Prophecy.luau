--!strict
-- The Observatory's daily prophecy (UPDATE_0.2 §5): for each map, one
-- lootable building type gets +1 roll on its containers today (UTC day).
-- Deterministic from the day number, so every server and every client
-- agrees without saving anything. Pure, unit-tested.

local MapBuildings = require(script.Parent.Parent.Config.MapBuildings)

local Prophecy = {}

-- Today's UTC day number (seconds since epoch / 86400).
function Prophecy.dayNumber(unixTime: number): number
	return math.floor(unixTime / 86400)
end

-- The building type blessed on this map on this day.
function Prophecy.blessedBuilding(mapId: string, day: number): string
	local types: { string } = {}
	for buildingType in MapBuildings do
		table.insert(types, buildingType)
	end
	table.sort(types)
	local hash = day
	for i = 1, #mapId do
		hash = (hash * 31 + string.byte(mapId, i)) % 2147483647
	end
	return types[(hash % #types) + 1]
end

return Prophecy
