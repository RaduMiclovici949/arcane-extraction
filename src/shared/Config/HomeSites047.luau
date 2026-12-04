--!strict
-- 0.47 F housing, OB-F-02: the 40 neighborhood site briefs GDE.Site.<R>.HOME.1-10
-- (bible Buildings_280 `.HOME.` rows: same ten kinds in each hub, 24 x 24
-- studs, public, owner property stays permission gated). Each brief binds
-- to a real place in its hub (Server/Util/HomeSites builds it: a site
-- building with its name and the station booths that do its function).
-- Bible reuse policy "reuse existing service fixture if equivalent": a site
-- whose function already exists gets a booth of that EXISTING station type
-- (same window / action, no copy of the logic):
--   1 Arrival lodge       safe return to Tavern      TravelTavern (HomeController)
--   2 Property registry   directory + visit rights   PropertyRow (EstateController)
--   3 Community workshop  public crafting            PublicWorkshop + PublicCauldron
--                                                    (SP.Public.<R>.*, founder FA-0.47-10)
--   4 Reading room        research access            PublicResearch (0.47 F research: the
--                                                    public research desk, ReadingRoomController)
--                                                    on the SP.Public.<R>.Research anchor
--   5 Public garden       bounded gardening          PublicGarden (0.47 F professions: the one
--                                                    public plot slot, GardenService)
--   6 Furnishing showroom preview without grant      Showroom (catalogue preview, no grant)
--   7 Guest gallery       opt-in property exhibition PropertyRow (showcase + visits)
--   8 Courier kiosk       authorized delivery        Stash (stash + recovery inbox, FB.14)
--   9 Maintenance court   restoration practice       MaintenanceCourt (0.47 F professions:
--                                                    restoration of stash items, GardenService)
--  10 Quiet pavilion      noncombat social space     seats + a quiet zone (no duel starts)
-- `area` = the hub service area it belongs to (content/0.4.2 neighborhoods).
-- `built = false` = not placed (no building without its function, FA-0.47-02):
-- an OPEN row in docs/audits/0.47/OBLIGATIONS.md.

export type Booth = { station: string, publicStation: string? }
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
	built: boolean,
	open: string?, -- the OPEN obligation when not built
}

local HUB_NAMES: { [string]: string } = {
	H = "Willowbrook",
	S = "Silvergrove",
	M = "Mooncrest",
	A = "Aetherhaven",
}

type Kind = { kind: string, area: string, booths: (string) -> { Booth }, quiet: boolean?, open: string? }
local KINDS: { Kind } = {
	{
		kind = "Arrival lodge",
		area = "Arrival",
		booths = function()
			return { { station = "TravelTavern" } }
		end,
	},
	{
		kind = "Property registry",
		area = "Property Row",
		booths = function()
			return { { station = "PropertyRow" } }
		end,
	},
	{
		kind = "Community workshop",
		area = "Community Hall",
		booths = function(r)
			return {
				{ station = "PublicWorkshop", publicStation = `SP.Public.{r}.Workshop` },
				{ station = "PublicCauldron", publicStation = `SP.Public.{r}.Cauldron` },
			}
		end,
	},
	{
		kind = "Reading room",
		area = "Community Hall",
		booths = function(r)
			return { { station = "PublicResearch", publicStation = `SP.Public.{r}.Research` } }
		end,
	},
	{
		kind = "Public garden",
		area = "Hearth Lane",
		booths = function()
			return { { station = "PublicGarden" } }
		end,
	},
	{
		kind = "Furnishing showroom",
		area = "Property Row",
		booths = function()
			return { { station = "Showroom" } }
		end,
	},
	{
		kind = "Guest gallery",
		area = "Property Row",
		booths = function()
			return { { station = "PropertyRow" } }
		end,
	},
	{
		kind = "Courier kiosk",
		area = "Cart Court",
		booths = function()
			return { { station = "Stash" } }
		end,
	},
	{
		kind = "Maintenance court",
		area = "Cart Court",
		booths = function()
			return { { station = "MaintenanceCourt" } }
		end,
	},
	{
		kind = "Quiet pavilion",
		area = "Hearth Lane",
		booths = function()
			return {}
		end,
		quiet = true,
	},
}

local list: { Site } = {}
local byId: { [string]: Site } = {}
for _, region in { "H", "S", "M", "A" } do
	for index, def in KINDS do
		local site: Site = {
			id = `GDE.Site.{region}.HOME.{index}`,
			hub = `{region}.HOME`,
			region = region,
			index = index,
			name = `{HUB_NAMES[region]} {def.kind}`,
			kind = def.kind,
			area = def.area,
			booths = def.booths(region),
			quiet = def.quiet,
			built = def.open == nil,
			open = def.open,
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
