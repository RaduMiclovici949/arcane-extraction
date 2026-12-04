--!strict
-- 0.47 Chapter E03 caravans (bible GDE.Caravan.<R>.<n>,
-- Chapters/0.47E/Data/Caravans_8.json). Data only; behind the Caravans047
-- flag. server Util/CaravanRules turns it into schedule, stock and prices;
-- CaravanService (Map) runs the wagon, the stops and the purchases.
--   route          : catalog districts (AuthoredCatalog); a stop is the
--                    district's "<district>.route" anchor
--   schedule       : in-game departure times "HH:MM" (Util/WorldClock)
--   stock          : bible stock_item_ids. Only ids with a runtime template
--                    (Config/Items) are sold; the others are recorded seams
--                    (CaravanRules.offers, docs/audits/0.47/E/CARAVANS_HAZARDS.md)
--   stockCap       : units one trip carries (shared by all its offers)
--   priceBounds    : rolled price = vendor price x [min, max], clamped
--   escortEvent    : the events lane's escort event (CaravanService:OnEscortResult)
-- Names are data (like item names); messages are in Config/Strings (Caravan.*).

export type Caravan = {
	id: string,
	name: string,
	region: string,
	route: { string },
	schedule: { string },
	stock: { string },
	stockCap: number,
	priceBounds: { number },
	escortEvent: string,
}

local STOCK_CAP = 12 -- bible stock_cap
local BOUNDS = { 0.9, 1.1 } -- bible price_bounds
local SCHEDULE = { "08:00", "16:00" } -- bible schedule

local function caravan(id: string, name: string, route: { string }, stock: { string }, escortEvent: string): Caravan
	return table.freeze({
		id = id,
		name = name,
		region = string.sub(id, 13, 13),
		route = table.freeze(route),
		schedule = table.freeze(table.clone(SCHEDULE)),
		stock = table.freeze(stock),
		stockCap = STOCK_CAP,
		priceBounds = table.freeze(table.clone(BOUNDS)),
		escortEvent = escortEvent,
	}) :: Caravan
end

local list: { Caravan } = {
	caravan(
		"GDE.Caravan.H.1",
		"Market Supply Circuit",
		{ "H.D01", "H.D02", "H.D03", "H.D04", "H.D05" },
		{ "GDE.Item.FloodlineReedFiber", "GDE.Material.0038", "GDE.Material.0078" },
		"GDE.Event.H.Chain.1"
	),
	caravan(
		"GDE.Caravan.H.2",
		"Lamplark Supply Circuit",
		{ "H.D06", "H.D07", "H.D08", "H.D09", "H.D10" },
		{ "GDE.Material.0058", "GDE.Material.0098", "GDE.Material.0138" },
		"GDE.Event.H.Chain.1"
	),
	caravan(
		"GDE.Caravan.S.1",
		"Quaymark Supply Circuit",
		{ "S.D01", "S.D02", "S.D03", "S.D04", "S.D05" },
		{ "GDE.Item.BondingLacquer", "GDE.Material.0039", "GDE.Material.0079" },
		"GDE.Event.S.Chain.1"
	),
	caravan(
		"GDE.Caravan.S.2",
		"Giltbloom Supply Circuit",
		{ "S.D06", "S.D07", "S.D08", "S.D09", "S.D10" },
		{ "GDE.Material.0059", "GDE.Material.0099", "GDE.Material.0139" },
		"GDE.Event.S.Chain.1"
	),
	caravan(
		"GDE.Caravan.M.1",
		"Courtscribe Supply Circuit",
		{ "M.D01", "M.D02", "M.D03", "M.D04", "M.D05" },
		{ "GDE.Material.0040", "GDE.Material.0080", "GDE.Material.0120" },
		"GDE.Event.M.Chain.1"
	),
	caravan(
		"GDE.Caravan.M.2",
		"Cloisterink Supply Circuit",
		{ "M.D06", "M.D07", "M.D08", "M.D09", "M.D10" },
		{ "GDE.Material.0060", "GDE.Material.0100", "GDE.Material.0140" },
		"GDE.Event.M.Chain.1"
	),
	caravan(
		"GDE.Caravan.A.1",
		"Ringward Supply Circuit",
		{ "A.D01", "A.D02", "A.D03", "A.D04", "A.D05" },
		{ "GDE.Item.ThresholdGlass", "GDE.Material.0041", "GDE.Material.0081" },
		"GDE.Event.A.Chain.1"
	),
	caravan(
		"GDE.Caravan.A.2",
		"Crownwalk Supply Circuit",
		{ "A.D06", "A.D07", "A.D08", "A.D09", "A.D10" },
		{ "GDE.Material.0061", "GDE.Material.0101", "GDE.Material.0141" },
		"GDE.Event.A.Chain.1"
	),
}

local byId: { [string]: Caravan } = {}
for _, def in list do
	byId[def.id] = def
end

return table.freeze({
	Version = 1,
	List = table.freeze(list),
	ById = table.freeze(byId),
	-- [DEFAULT] (0.47 autonomous design) timing in real seconds. One trip =
	-- stops x DwellSeconds + (stops - 1) x LegSeconds = 420 s, shorter than
	-- the 480 s between the 08:00 and 16:00 departures (20 min day).
	DwellSeconds = 60,
	LegSeconds = 30,
	-- [DEFAULT] units one player may buy from one trip (a public supply: one
	-- runner can't empty it)
	PerPlayerCap = 4,
	-- [DEFAULT] vendor price of a stocked item without a shop offer: one
	-- material is worth Crafting.goldPerMaterial; a caravan asks 2.2x that per
	-- item tier (T2 = 44 g, the bible's Bonding Lacquer vendor price)
	DerivedPricePerTier = 2.2,
	-- [DEFAULT] how far beside the route anchor the wagon stands (studs), and
	-- how close a buyer must be to the wagon / fallback supply
	StopSideOffset = 10,
	Reach = 14,
})
