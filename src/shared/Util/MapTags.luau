--!strict
-- CollectionService tags that map builders put on instances in Studio.
-- Services find map content by tag, so a real map built by hand works the
-- same as the generated test map.
--
--   Building : Model, attribute BuildingType (Config/MapBuildings), child BasePart "Door"
--   Container: BasePart, attribute ContainerType (Config/LootTables), inside a Building
--   Merchant : BasePart (or Model with PrimaryPart) where valuables are sold
--   Channel  : BasePart, extraction portal
--
-- Lobby tags (Tavern, Neighborhood):
--   Station  : BasePart, attribute Station = what it does. Tavern: "Stash",
--              "Quartermaster", "MapBoard", "Shop", "TravelNeighborhood".
--              Neighborhood: "HouseOffice", "Builder", "Library", "HomeShop",
--              "Stash", "TravelTavern". Walking up opens that screen
--              (client: src/client/Util/Stations).
--   HomePlot : BasePart, attribute Index (1..n). A house lot in the Neighborhood.
--
-- Runtime tags (set by the server, not by map builders):
--   Npc      : Model with a Humanoid that spells can target (guards, decoys)

return table.freeze({
	Building = "Building",
	Destructible = "Destructible", -- 0.46: BasePart, attribute Kind (Config/Destructibles.Props) breakable by spells
	Container = "Container",
	Merchant = "Merchant",
	Channel = "Channel",
	Station = "Station",
	HomePlot = "HomePlot",
	FishingSpot = "FishingSpot",
	PracticeDummy = "PracticeDummy",
	NoCastZone = "NoCastZone", -- 0.48 final acceptance: box volume where live casting is refused (Util/CastZones)
	EnemySpawn = "EnemySpawn", -- Part: attributes EnemyType (Config/Guards), Count, RespawnSeconds
	HostileZone = "HostileZone", -- Part: a box; Ghosts who walk in turn Red (bandit camp). Attribute ZoneName
	ConstablePost = "ConstablePost", -- Part: where NPC constables come out (ConstableService)
	Waypoint = "Waypoint", -- Part: townsfolk walk between these (TownsfolkService)
	Landmark = "Landmark", -- Part: a sight for the Village Watch quest. Attribute LandmarkName
	QuestGiver = "QuestGiver", -- Part: a quest giver stands here. Attribute Giver (Config/Quests givers)
	Guard = "Guard", -- Model: a hostile AI enemy (AIService), counts as a guard kill -- BasePart: a training dummy stands here (Neighborhood) -- BasePart, attribute Pool (Config/Fishing): where you can fish
	Npc = "Npc",
	AtlasSite = "AtlasSite", -- BasePart, attribute AtlasId
	EncounterArena = "EncounterArena", -- BasePart, attribute EncounterId
	Anchor = "Anchor", -- BasePart, attribute Anchor: exact authored world locator
	SpellCrossing = "SpellCrossing", -- 0.47A BasePart spanning a gap/shallow water; attribute Crossing = "Ice" | "Root" (Ice Bridge, Rootbridge)
	GlyphAnchor = "GlyphAnchor", -- 0.47A BasePart: a hidden glyph Beacon Glyph lights; attribute ClueKey (Config/Strings), optional PuzzleId
	MagicFixture = "MagicFixture", -- 0.47A BasePart a noncombat utility spell works on; attribute Fixture (Config/Fixtures.Kinds) + kind attributes (FixtureService)
	WorldReactive = "WorldReactive", -- 0.48 WP05 cosmetic BasePart; attribute React (Config/World048.Reactions); presentation only (World048)
	WorldVignette = "WorldVignette", -- 0.48 WP05 cosmetic BasePart; attribute MomentId (Config/WorldMoments048); presentation only (World048)
})
