--!strict
-- The four regions of Aetheria and their equipment tiers (Update 0.3 WP1,
-- MASTER_DESIGN §World). Region ids (H/S/M/A) are stable and shared with the
-- 0.4 content catalogues; they are NOT map ids or place ids:
--   region id  -> logical world area (this file)
--   map id     -> Config/Maps entry the runtime builds (e.g. "Map1")
--   place id   -> Roblox place (Config/Places)
-- A region is playable only when it has a map id AND its flag (if any) is on.
-- Legacy Map2/Map3 are not mapped to any region (Config/IdCrosswalk).

export type TierId = "Apprentice" | "Adept" | "Master" | "Archmage"

export type RegionDef = {
	id: string,
	displayName: string,
	tier: number, -- 1-4, equipment tier allowed inside
	minLevel: number, -- wizard level needed to enter (with gear score)
	mapId: string?, -- Config/Maps id once a runtime map exists
	flag: string?, -- Config/Features flag that must be on (nil = always on)
}

local Tiers: { TierId } = { "Apprentice", "Adept", "Master", "Archmage" }

local list: { RegionDef } = {
	{ id = "H", displayName = "Hollowmere", tier = 1, minLevel = 1, mapId = "Map1" },
	{ id = "S", displayName = "Silverport", tier = 2, minLevel = 10, mapId = "Silverport", flag = "RegionSilverport" },
	{ id = "M", displayName = "Moonspire", tier = 3, minLevel = 35, mapId = "Moonspire", flag = "RegionMoonspire" },
	{
		id = "A",
		displayName = "The Astral Dominion",
		tier = 4,
		minLevel = 60,
		mapId = "AstralDominion",
		flag = "RegionAstralDominion",
	},
}

local byId: { [string]: RegionDef } = {}
local byMap: { [string]: RegionDef } = {}
for index, def in list do
	assert(not byId[def.id], `Duplicate region {def.id}`)
	assert(def.tier == index, `Region {def.id} must be tier {index}`)
	byId[def.id] = table.freeze(def)
	if def.mapId then
		assert(not byMap[def.mapId], `Map {def.mapId} belongs to two regions`)
		byMap[def.mapId] = def
	end
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	ByMapId = table.freeze(byMap),
	Tiers = table.freeze(Tiers),
})
