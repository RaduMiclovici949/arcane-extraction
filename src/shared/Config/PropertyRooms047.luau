--!strict
-- 0.47 F housing (bible F02, Data/Property_Rooms_7.json: 6 rooms). A room is
-- a FUNCTION of the accepted 0.46 house + facility model, never a new paid
-- entitlement or a second ledger: it opens when the house (House.Tier) and
-- the facility building it names (Config/Buildings, BuildingService levels)
-- exist, and its capacity reads from that model (Shared/Util/PropertyRooms).
-- The house architecture stays fixed per tier (M8.6), so `cells` (the bible
-- footprint, 6 x 6 cells each) is kept as data for the 0.5 visual update.
-- Founder FA-0.47-10: rooms are home-exclusive services; public stations
-- never stand in for them (see each `homeOnly`).
-- Visitors (bible visitor_rule "owner permission; inspect only; never move or
-- claim owner item"): EstateRules visit permissions apply (look only; edit
-- and take stay owner-only), as for the whole estate.
-- [DEFAULT] (0.47 autonomous design): `building`, `minHouseTier`, the
-- capacity meanings and the scaling rules.

export type Room = {
	id: string, -- bible id
	name: string,
	cells: { number },
	capacity: number, -- bible capacity
	building: string?, -- Config/Buildings id that must be built (nil = the house itself)
	minHouseTier: number,
	rule: string, -- what the room does in the runtime
	homeOnly: string, -- FA-0.47-10: the home-exclusive service it carries
}

local list: { Room } = {
	{
		id = "GDE.Room.Library",
		name = "Library",
		cells = { 6, 6 },
		capacity = 8,
		building = "ArcaneLibrary",
		minHouseTier = 1,
		rule = "Arcane Library research (ResearchService); up to 8 placed reading pieces count as its shelves",
		homeOnly = "research queues (0.46 M8.27)",
	},
	{
		id = "GDE.Room.Laboratory",
		name = "Laboratory",
		cells = { 6, 6 },
		capacity = 1,
		building = "ArcaneLibrary",
		minHouseTier = 3,
		rule = "experiments for tier 3-4 research, one at a time (the Arcane Library job), at facility tier >= the research tier",
		homeOnly = "tier 3-4 research experiments",
	},
	{
		id = "GDE.Room.Greenhouse",
		name = "Greenhouse",
		cells = { 6, 6 },
		capacity = 4,
		building = "HerbGarden",
		minHouseTier = 1,
		rule = "cultivation slots: one per facility tier, at most 4, on top of the 1 public plot slot",
		homeOnly = "cultivation slots beyond the public plot",
	},
	{
		id = "GDE.Room.TrophyGallery",
		name = "Trophy Gallery",
		cells = { 6, 6 },
		capacity = 12,
		minHouseTier = 1,
		rule = "places up to 12 boss displays (Arena Dioramas, Witness Trophies), each showing an owned item UID",
		homeOnly = "Trophy Gallery displays",
	},
	{
		id = "GDE.Room.Workshop",
		name = "Workshop",
		cells = { 6, 6 },
		capacity = 1,
		building = "WandWorkshop",
		minHouseTier = 1,
		rule = "the Wand Workshop crafting job (one at a time, 0.46 M8.22)",
		homeOnly = "tier 3-4 recipes, boss material recipes and masterwork upgrades",
	},
	{
		id = "GDE.Room.Observatory",
		name = "Observatory",
		cells = { 6, 6 },
		capacity = 2,
		building = "Observatory",
		minHouseTier = 3,
		rule = "shows the daily prophecy and the world clock record (2 star records)",
		homeOnly = "the daily prophecy",
	},
}

local byId: { [string]: Room } = {}
for _, room in list do
	assert(not byId[room.id], `Duplicate room {room.id}`)
	table.freeze(room.cells)
	byId[room.id] = table.freeze(room)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	PublicPlotSlots = 1, -- FA-0.47-10: cultivation without a home (public garden plot)
	LaboratoryMinTier = 3, -- research tiers that need the Laboratory
})
