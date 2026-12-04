--!strict
-- 0.47 F housing, OB-F-02: the neighborhood site briefs GDE.Site.<R>.HOME.1-10 (24 of the 40 stand;
-- FA-0.47-11 removed 16; bible Buildings_280 `.HOME.` rows: same kinds in each hub, 24 x 24
-- studs, public, owner property stays permission gated). Each brief binds
-- to a real place in its hub (Server/Util/HomeSites builds it: a site
-- building with its name and the station booths that do its function).
-- Bible reuse policy "reuse existing service fixture if equivalent": a site
-- whose function already exists gets a booth of that EXISTING station type
-- (same window / action, no copy of the logic):
--   1 Arrival lodge       safe return to Tavern      TravelTavern (HomeController)
--   2 Property registry   directory + visit rights   PropertyRow (EstateController)
--   6 Furnishing showroom preview without grant      Showroom (catalogue preview, no grant)
--   7 Guest gallery       opt-in property exhibition PropertyRow (showcase + visits)
--   8 Courier kiosk       authorized delivery        Stash (stash + recovery inbox, FB.14)
--  10 Quiet pavilion      noncombat social space     seats + a quiet zone (no duel starts)
-- Founder FA-0.47-11 (house ownership unlocks crafting, gardening, research
-- and restoration) REMOVED the public facilities: briefs 3 Community workshop,
-- 4 Reading room, 5 Public garden and 9 Maintenance court are not part of the
-- neighborhood (no record here; the audits list them ACCEPTED_BLOCKED,
-- OB-F-61). Their activities run at the player's own home facilities.
-- `index` is the bible brief number (GDE.Site.<R>.HOME.<index>).
-- `area` = the hub service area it belongs to (content/0.4.2 neighborhoods).

export type Booth = { station: string }
export type Site = {
	id: string,
	hub: string, -- neighborhood site id
	region: string,
	index: number,
	name: string, -- bible name
	kind: string,
	area: string,
	booths: { Booth },
	quiet: boolean?,
}

local HUB_NAMES: { [string]: string } = {
	H = "Willowbrook",
	S = "Silvergrove",
	M = "Mooncrest",
	A = "Aetherhaven",
}

type Kind = { index: number, kind: string, area: string, booths: { Booth }, quiet: boolean? }
local KINDS: { Kind } = {
	{ index = 1, kind = "Arrival lodge", area = "Arrival", booths = { { station = "TravelTavern" } } },
	{ index = 2, kind = "Property registry", area = "Property Row", booths = { { station = "PropertyRow" } } },
	{ index = 6, kind = "Furnishing showroom", area = "Property Row", booths = { { station = "Showroom" } } },
	{ index = 7, kind = "Guest gallery", area = "Property Row", booths = { { station = "PropertyRow" } } },
	{ index = 8, kind = "Courier kiosk", area = "Cart Court", booths = { { station = "Stash" } } },
	{ index = 10, kind = "Quiet pavilion", area = "Hearth Lane", booths = {}, quiet = true },
}

local list: { Site } = {}
local byId: { [string]: Site } = {}
for _, region in { "H", "S", "M", "A" } do
	for _, def in KINDS do
		local site: Site = {
			id = `GDE.Site.{region}.HOME.{def.index}`,
			hub = `{region}.HOME`,
			region = region,
			index = def.index,
			name = `{HUB_NAMES[region]} {def.kind}`,
			kind = def.kind,
			area = def.area,
			booths = def.booths,
			quiet = def.quiet,
		}
		table.insert(list, site)
		byId[site.id] = site
	end
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	Footprint = 24, -- bible suggested_footprint_studs (24 x 24)
	QuietTag = "QuietZone", -- CollectionService tag of the pavilion's quiet zone (DuelService)
})
