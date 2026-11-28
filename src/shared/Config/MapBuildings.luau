--!strict
-- Lootable building types inside maps (DESIGN §4 "Buildings and containers").
-- Not to be confused with Config/Buildings (Neighborhood house buildings, later).
--
-- A building in a map is a Model tagged "Building" with a string attribute
-- "BuildingType" matching a key here, a BasePart child named "Door", and
-- containers (tagged "Container") somewhere inside it.

export type BuildingTypeDef = {
	displayName: string,
	breakInSeconds: number, -- hold time on the door
	resetSeconds: number, -- after being broken into: door relocks and containers refill
}

return table.freeze({
	-- [DEFAULT] timings
	House = table.freeze({ displayName = "House", breakInSeconds = 3, resetSeconds = 300 }),
	Library = table.freeze({ displayName = "Library", breakInSeconds = 5, resetSeconds = 450 }),
	Vault = table.freeze({ displayName = "Vault", breakInSeconds = 8, resetSeconds = 600 }),
} :: { [string]: BuildingTypeDef })
