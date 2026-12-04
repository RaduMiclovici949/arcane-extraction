--!strict
-- 0.47 H (OB-G-26): the authored finale scene of each legendary journey
-- (Config/Collections047 `finale`, bible Legendary_Journeys_4
-- `finale_design`). One interaction at an authored public site of the
-- journey's region (bible Buildings_280, built by the D03 site framework):
-- no micro-dungeon, no minigame. Its prompt opens once the journey's five
-- verified facts are done; using it records the finale (UnlockService marker
-- "LegendFinale_<journey>" inside ReceiptService "legendfinale:<journey>"),
-- and only then does the journey pay (Shared/Util/CollectionRules).
-- Service: Services/Map/JourneyFinaleService (Collections047 flag).
-- Greybox per FA-0.47-08: a distinct shape / colour per finale; a Model named
-- `asset` in ServerStorage.MapAssets replaces it (0.5 art drop-in).
--
-- Site choice [DEFAULT] (0.47 autonomous design), each the bible building
-- whose story the finale names:
--   H  ring the memorial bell        Waxwatch Bell Stair (H.D07.3: "restore
--                                    the bell's notes")
--   S  guide the phantom fleet       Breakwatch Breakwater Workshop (S.D10.3:
--                                    "restore the storm bells")
--   M  align the constellation       Starwatch Observation Hall (M.D05.2)
--   A  hold the horizon lock shut    Horizonward Lock Control Hall (A.D08.1)

export type Finale = {
	journey: string, -- Config/Collections047 journey id
	region: string,
	site: string, -- Config/Exploration047 site id (built when "<site>.work" stands)
	room: string, -- the site room the finale stands in
	action: string, -- Config/Strings key: the prompt's action text
	done: string, -- Config/Strings key: the scene's line when it is performed
	shape: string, -- greybox body: Bell | Beacon | StarDial | LockLever
	color: Color3,
	asset: string, -- ServerStorage.MapAssets drop-in model name
}

local list: { Finale } = {
	{
		journey = "GDE.Legendary.H",
		region = "H",
		site = "GDE.Site.H.D07.3",
		room = "archive",
		action = "JourneyFinale.ActionH",
		done = "JourneyFinale.DoneH",
		shape = "Bell",
		color = Color3.fromRGB(196, 150, 70),
		asset = "JourneyFinaleH",
	},
	{
		journey = "GDE.Legendary.S",
		region = "S",
		site = "GDE.Site.S.D10.3",
		room = "archive",
		action = "JourneyFinale.ActionS",
		done = "JourneyFinale.DoneS",
		shape = "Beacon",
		color = Color3.fromRGB(80, 150, 210),
		asset = "JourneyFinaleS",
	},
	{
		journey = "GDE.Legendary.M",
		region = "M",
		site = "GDE.Site.M.D05.2",
		room = "service_gallery",
		action = "JourneyFinale.ActionM",
		done = "JourneyFinale.DoneM",
		shape = "StarDial",
		color = Color3.fromRGB(150, 110, 220),
		asset = "JourneyFinaleM",
	},
	{
		journey = "GDE.Legendary.A",
		region = "A",
		site = "GDE.Site.A.D08.1",
		room = "public_hall",
		action = "JourneyFinale.ActionA",
		done = "JourneyFinale.DoneA",
		shape = "LockLever",
		color = Color3.fromRGB(230, 200, 90),
		asset = "JourneyFinaleA",
	},
}

local byJourney: { [string]: Finale } = {}
local bySite: { [string]: Finale } = {}
for _, finale in list do
	assert(not byJourney[finale.journey], `duplicate finale {finale.journey}`)
	byJourney[finale.journey] = table.freeze(finale)
	bySite[finale.site] = byJourney[finale.journey]
end

return table.freeze({
	Flag = "Collections047",
	Reach = 12, -- studs, the prompt's distance [DEFAULT]
	ReceiptKind = "Collection",
	List = table.freeze(list),
	ByJourney = table.freeze(byJourney),
	BySite = table.freeze(bySite),
})
