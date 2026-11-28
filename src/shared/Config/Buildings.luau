--!strict
-- Buildings placed at your house in the Neighborhood (DESIGN §8).
-- Not to be confused with Config/MapBuildings (lootable buildings in maps).
--
--   kind = "Production": makes passive gold every hour, also while offline,
--          capped at OfflineCapHours of production. Collect it by hand.
--   kind = "Research"  : lets you run research (Config/Research).

export type BuildingDef = {
	id: string,
	displayName: string,
	kind: "Production" | "Research",
	minHouseTier: number,
	-- One entry per level. levels[1].cost is the build price; levels[n].cost
	-- (n > 1) is the upgrade price to reach level n.
	levels: { { cost: number, goldPerHour: number? } },
}

local list: { BuildingDef } = {
	-- [DEFAULT] all numbers
	{
		id = "AlchemyLab",
		displayName = "Alchemy Lab",
		kind = "Production",
		minHouseTier = 1,
		levels = {
			{ cost = 1500, goldPerHour = 60 },
			{ cost = 4000, goldPerHour = 130 },
			{ cost = 10000, goldPerHour = 250 },
		},
	},
	{
		id = "ArcaneLibrary",
		displayName = "Arcane Library",
		kind = "Research",
		minHouseTier = 1,
		levels = {
			{ cost = 3000 },
		},
	},
}

local byId: { [string]: BuildingDef } = {}
for _, def in list do
	assert(not byId[def.id], `Duplicate building id {def.id}`)
	assert(#def.levels >= 1, `{def.id} needs at least one level`)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	OfflineCapHours = 8, -- DESIGN §8: production stops piling up after this
})
