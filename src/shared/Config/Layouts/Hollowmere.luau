--!strict
-- Hollowmere Village (Map 1) as data: CONTENT_T1 §4. Built by
-- MapBuilderService. Positions are studs; north is -Z, the village square is
-- at the origin, ground level is y = 0. Playable area ~900 x 900 (v2, UPDATE_0.2
-- WP8) with a forest border and a river on the east. The old village is the
-- core; Market Street, the Docks, Lord's Manor, the Witch's Hut, the Bandit
-- Camp, the Old Mine and the Sewers sit around it.
--
-- Buildings:
--   type       Config/MapBuildings key
--   at         ground position of the building's center (underground rooms: floor height in y)
--   size       (width, wall height, depth)
--   facing     "N" | "S" | "E" | "W": where the door points
--   asset      optional model name in ServerStorage.MapAssets to use as the
--              shell instead of greybox walls (door + containers still come from here)
--   containers { type = Config/LootTables key, at = offset from the floor center,
--              in the building's own space: +x right, +z toward the door }
--   guardPosts offsets like containers, where guards stand
--   floorY     floor height (default 0); used by the inn rooms upstairs
--   shape      "house" (default) | "underground" (room carved below ground,
--              entered through a trapdoor shaft at `hatch`, opened by `lever`)
--   shafts     underground: extra open shafts with ladders (world positions)
--
-- Every number here is [DEFAULT]: tune freely, no code changes needed.

export type ContainerSpec = { type: string, at: Vector3 }
export type PropSpec = {
	kind: string,
	name: string,
	at: Vector3,
	size: Vector3,
	color: Color3?,
	material: Enum.Material?,
	landmark: string?,
}
export type BuildingSpec = {
	name: string,
	type: string,
	at: Vector3,
	size: Vector3,
	facing: string,
	asset: string?,
	style: string?,
	containers: { ContainerSpec },
	guardPosts: { Vector3 }?,
	floorY: number?,
	shape: string?,
	hatch: Vector3?, -- underground: world position of the trapdoor (top of the shaft)
	lever: Vector3?, -- world position of the lever / secret switch
	switchDiscovery: string?, -- Atlas id recorded for opening this door with its switch
	shafts: { Vector3 }?,
}

local V = Vector3.new

local function cottage(name: string, x: number, z: number, facing: string): BuildingSpec
	return {
		name = name,
		type = "Cottage",
		asset = "Cottage",
		style = "cottage",
		at = V(x, 0, z),
		size = V(20, 11, 16),
		facing = facing,
		containers = {
			{ type = "Cupboard", at = V(-6, 0, -5) },
			{ type = "HouseChest", at = V(6, 0, -5) },
		},
	}
end

local function farmhouse(name: string, x: number, z: number): BuildingSpec
	return {
		name = name,
		type = "Farmhouse",
		asset = "Farmhouse",
		style = "farmhouse",
		at = V(x, 0, z),
		size = V(24, 12, 18),
		facing = "N",
		containers = {
			{ type = "Cupboard", at = V(-8, 0, -6) },
			{ type = "Wardrobe", at = V(0, 0, -6) },
			{ type = "HouseChest", at = V(8, 0, -6) },
		},
	}
end

local function barn(name: string, x: number, z: number): BuildingSpec
	return {
		name = name,
		type = "Barn",
		asset = "Barn",
		style = "barn",
		at = V(x, 0, z),
		size = V(20, 14, 24),
		facing = "N",
		containers = {
			{ type = "SupplyCrate", at = V(-5, 0, -8) },
			{ type = "SupplyCrate", at = V(5, 0, -8) },
		},
	}
end

local function innRoom(name: string, z: number): BuildingSpec
	-- Upstairs at the Crooked Inn: rooms stand in a row on the roof terrace
	-- (top of the 12-stud taproom + its 1-stud roof = 13), backs to the west
	-- wall, doors facing east onto the open half of the terrace
	return {
		name = name,
		type = "InnRoom",
		style = "inn",
		at = V(-46, 13, z),
		floorY = 13,
		size = V(9, 9, 10),
		facing = "E",
		containers = {
			{ type = "Wardrobe", at = V(-2.5, 0, -3) },
			{ type = "HouseChest", at = V(2.5, 0, -3) },
		},
	}
end

local function shop(
	name: string,
	buildingType: string,
	x: number,
	z: number,
	facing: string,
	containers: { ContainerSpec }
): BuildingSpec
	return {
		name = name,
		type = buildingType,
		asset = buildingType,
		style = "cottage",
		at = V(x, 0, z),
		size = V(20, 12, 16),
		facing = facing,
		containers = containers,
	}
end

local function warehouse(name: string, x: number, z: number, facing: string): BuildingSpec
	return {
		name = name,
		type = "Warehouse",
		asset = "Warehouse",
		style = "barn",
		at = V(x, 0, z),
		size = V(28, 14, 22),
		facing = facing,
		containers = { -- a crate maze
			{ type = "WarehouseCrate", at = V(-9, 0, -6) },
			{ type = "WarehouseCrate", at = V(9, 0, -6) },
			{ type = "WarehouseCrate", at = V(-3, 0, 0) },
			{ type = "WarehouseCrate", at = V(5, 0, 5) },
		},
	}
end

local function tent(
	name: string,
	x: number,
	z: number,
	facing: string,
	buildingType: string,
	chests: { string }
): BuildingSpec
	local containers: { ContainerSpec } = {}
	for i, containerType in chests do
		table.insert(containers, { type = containerType, at = V(if i == 1 then -3 else 3, 0, -3) })
	end
	return {
		name = name,
		type = buildingType,
		style = "barn",
		at = V(x, 0, z),
		size = V(14, 8, 12),
		facing = facing,
		containers = containers,
	}
end

local buildings: { BuildingSpec } = {
	-- West lane: 6 cottages
	cottage("Cottage 1", -178, -110, "E"),
	cottage("Cottage 2", -122, -70, "W"),
	cottage("Cottage 3", -178, -30, "E"),
	cottage("Cottage 4", -122, 10, "W"),
	cottage("Cottage 5", -178, 50, "E"),
	cottage("Cottage 6", -122, 90, "W"),

	-- Southwest farms
	farmhouse("Farmhouse 1", -170, 150),
	barn("Barn 1", -138, 152),
	farmhouse("Farmhouse 2", -105, 185),
	barn("Barn 2", -73, 187),
	farmhouse("Farmhouse 3", -170, 215),
	barn("Barn 3", -138, 217),

	-- The Crooked Inn: 4 upstairs rooms, each its own small break-in
	innRoom("Inn Room 1", -46),
	innRoom("Inn Room 2", -36),
	innRoom("Inn Room 3", -26),
	innRoom("Inn Room 4", -16),

	-- Mayor's House on the square (the Strongroom Key will come with entry methods)
	{
		name = "Mayor's House",
		type = "MayorsHouse",
		asset = "MayorsHouse",
		style = "manor",
		at = V(44, 0, -26),
		size = V(26, 14, 20),
		facing = "W",
		containers = {
			{ type = "Wardrobe", at = V(-9, 0, -7) },
			{ type = "HouseChest", at = V(-3, 0, -7) },
			{ type = "HouseChest", at = V(3, 0, -7) },
			{ type = "MayorsDesk", at = V(9, 0, -6) }, -- 25% Strongroom Key (UPDATE_0.2 §3.6)
		},
	},

	-- Hollowmere Library (east): 4 bookshelves, 2 study desks, a lectern, 1 Warden
	{
		name = "Hollowmere Library",
		type = "Library",
		asset = "Library",
		style = "library",
		at = V(112, 0, -18),
		size = V(36, 16, 26),
		facing = "W",
		containers = {
			{ type = "Bookshelf", at = V(-12, 0, -11) },
			{ type = "Bookshelf", at = V(-4, 0, -11) },
			{ type = "Bookshelf", at = V(4, 0, -11) },
			{ type = "Bookshelf", at = V(12, 0, -11) },
			{ type = "StudyDesk", at = V(-10, 0, -2) },
			{ type = "StudyDesk", at = V(10, 0, -2) },
			{ type = "Lectern", at = V(0, 0, -4) },
		},
		guardPosts = { V(0, 0, 3) },
	},

	-- Chapel (northeast): 2 offering boxes + reliquary. The altar candle opens the crypt.
	{
		name = "Chapel",
		type = "Chapel",
		asset = "Chapel",
		style = "chapel",
		at = V(118, 0, -138),
		size = V(22, 18, 34),
		facing = "S",
		containers = {
			{ type = "OfferingBox", at = V(-7, 0, 12) },
			{ type = "OfferingBox", at = V(7, 0, 12) },
			{ type = "ChapelReliquary", at = V(0, 0, -14) },
		},
	},
	-- The Crypt: secret room under the chapel
	{
		name = "The Crypt",
		type = "Crypt",
		style = "crypt",
		shape = "underground",
		at = V(118, -18, -138),
		size = V(24, 10, 28),
		facing = "S",
		hatch = V(118, 0, -128), -- trapdoor in the chapel floor
		lever = V(114, 0, -150), -- the altar candle (inside the chapel)
		containers = {
			{ type = "Sarcophagus", at = V(-6, 0, -9) },
			{ type = "Sarcophagus", at = V(6, 0, -9) },
		},
		guardPosts = { V(-4, 0, -2), V(4, 0, -2) },
	},

	-- Moneylender's Strongroom (south, far from every exit)
	{
		name = "Moneylender's Strongroom",
		type = "Strongroom",
		asset = "Strongroom",
		style = "strongroom",
		at = V(40, 0, 192),
		size = V(24, 12, 20),
		facing = "N",
		containers = {
			{ type = "Lockbox", at = V(-8, 0, 6) },
			{ type = "Lockbox", at = V(-8, 0, 0) },
			{ type = "Lockbox", at = V(-8, 0, -6) },
			{ type = "Safe", at = V(7, 0, -5) },
		},
		guardPosts = { V(-3, 0, 4), V(4, 0, 4) },
	},

	-- Old Mill on the riverbank + its hidden basement
	{
		name = "Old Mill",
		type = "OldMill",
		asset = "OldMill",
		style = "mill",
		at = V(176, 0, 70),
		size = V(18, 20, 18),
		facing = "W",
		containers = {
			{ type = "GrainSack", at = V(-5, 0, -6) },
			{ type = "GrainSack", at = V(5, 0, -6) },
		},
	},
	{
		name = "Mill Basement",
		type = "MillBasement",
		style = "cellar",
		shape = "underground",
		at = V(176, -14, 70),
		size = V(14, 8, 14),
		facing = "W",
		hatch = V(180, 0, 74),
		lever = V(172, 0, 66), -- the loose plank
		switchDiscovery = "SEC.H.01",
		containers = {
			{ type = "SmugglersLockbox", at = V(0, 0, -4) },
		},
	},
	---------------------------------------------------------------------------
	-- Hollowmere v2 (UPDATE_0.2 WP8): the outer districts
	---------------------------------------------------------------------------

	-- Market Street (north of the chapel, along z = -200): 18 containers
	shop("Bakery", "Bakery", 30, -224, "S", {
		{ type = "MarketCounter", at = V(0, 0, 3) },
		{ type = "Cupboard", at = V(-6, 0, -5) },
		{ type = "GrainSack", at = V(6, 0, -5) },
	}),
	shop("Tailor", "Tailor", 62, -224, "S", {
		{ type = "MarketCounter", at = V(0, 0, 3) },
		{ type = "Wardrobe", at = V(-6, 0, -5) },
		{ type = "Wardrobe", at = V(6, 0, -5) },
	}),
	shop("Jeweler", "Jeweler", 94, -224, "S", {
		{ type = "Lockbox", at = V(-6, 0, -5) },
		{ type = "Lockbox", at = V(0, 0, -5) },
		{ type = "Lockbox", at = V(6, 0, -5) },
		{ type = "JewelCase", at = V(0, 0, 2) }, -- the T1 mini-jackpot
	}),
	shop("Apothecary", "Apothecary", 126, -224, "S", {
		{ type = "ApothecaryShelf", at = V(-6, 0, -5) },
		{ type = "ApothecaryShelf", at = V(0, 0, -5) },
		{ type = "ApothecaryShelf", at = V(6, 0, -5) },
		{ type = "MarketCounter", at = V(0, 0, 3) },
	}),
	shop("Blacksmith", "Blacksmith", 60, -176, "N", {
		{ type = "BlacksmithRack", at = V(-6, 0, -5) },
		{ type = "BlacksmithRack", at = V(0, 0, -5) },
		{ type = "BlacksmithRack", at = V(6, 0, -5) },
		{ type = "SupplyCrate", at = V(-7, 0, 3) },
	}),

	-- Docks & Warehouses (east bank, over the bridge): 16 containers
	warehouse("Warehouse 1", 280, -232, "S"),
	warehouse("Warehouse 2", 316, -232, "S"),
	warehouse("Warehouse 3", 280, -168, "N"),
	{
		name = "Harbor Office",
		type = "HarborOffice",
		style = "cottage",
		at = V(318, 0, -170),
		size = V(18, 11, 14),
		facing = "N",
		containers = {
			{ type = "HarborDesk", at = V(-4, 0, -4) }, -- Warehouse Key chance
			{ type = "HarborDesk", at = V(4, 0, -4) },
		},
	},
	{
		name = "Fish Market",
		type = "FishMarket",
		style = "barn",
		at = V(274, 0, -128),
		size = V(20, 9, 14),
		facing = "W",
		containers = {
			{ type = "MarketCounter", at = V(-5, 0, -3) },
			{ type = "MarketCounter", at = V(5, 0, -3) },
		},
	},

	-- Lord's Manor (northwest, walled, cliffs behind): 14 containers
	{
		name = "Lord's Manor",
		type = "Manor",
		asset = "Manor",
		style = "manor",
		at = V(-336, 0, -348),
		size = V(44, 16, 30),
		facing = "S",
		containers = {
			{ type = "ManorStudy", at = V(-16, 0, -10) }, -- Manor Vault Key 20%
			{ type = "ManorStudy", at = V(-10, 0, -10) },
			{ type = "Wardrobe", at = V(16, 0, -10) }, -- bedrooms
			{ type = "Wardrobe", at = V(10, 0, -10) },
			{ type = "HouseChest", at = V(16, 0, 0) },
			{ type = "HouseChest", at = V(10, 0, 0) },
			{ type = "ManorGallery", at = V(-4, 0, -12) }, -- 2-slot paintings
			{ type = "ManorGallery", at = V(4, 0, -12) },
			{ type = "ManorGallery", at = V(0, 0, -6) },
			{ type = "Bookshelf", at = V(-16, 0, 2) },
			{ type = "Bookshelf", at = V(-10, 0, 2) },
		},
		guardPosts = { V(-6, 0, 8), V(6, 0, 8) },
	},
	{
		name = "Manor Vault",
		type = "ManorVault",
		style = "strongroom",
		at = V(-290, 0, -350),
		size = V(18, 12, 16),
		facing = "S",
		containers = {
			{ type = "Safe", at = V(-5, 0, -4) },
			{ type = "Safe", at = V(5, 0, -4) },
			{ type = "JewelCase", at = V(0, 0, 2) },
		},
	},

	-- Witch's Hut (swamp, south): 5 containers
	{
		name = "Witch's Hut",
		type = "WitchHut",
		style = "mill",
		at = V(60, 0, 392),
		size = V(18, 10, 14),
		facing = "N",
		containers = {
			{ type = "WitchShelf", at = V(-6, 0, -4) },
			{ type = "WitchShelf", at = V(0, 0, -4) },
			{ type = "WitchShelf", at = V(6, 0, -4) },
			{ type = "Cauldron", at = V(-4, 0, 2) }, -- 10% Cursed Doll
			{ type = "Cauldron", at = V(4, 0, 2) },
		},
		guardPosts = { V(0, 0, 4) },
	},

	-- Bandit Camp (woods, west): 8 containers
	tent("Bandit Tent 1", -412, 8, "E", "BanditTent", { "BanditChest", "BanditChest" }),
	tent("Bandit Tent 2", -412, 44, "E", "BanditTent", { "BanditChest", "BanditChest" }),
	tent("Bandit Tent 3", -372, 84, "N", "BanditTent", { "BanditChest", "BanditChest" }),
	tent("Chief's Tent", -412, 80, "E", "BanditStrongbox", { "ChiefStrongbox", "BanditChest" }),

	-- Old Mine (cliffs, north): 10 containers
	{
		name = "Foreman's Cabin",
		type = "MineCabin",
		style = "cottage",
		at = V(136, 0, -364),
		size = V(14, 10, 12),
		facing = "E",
		containers = {
			{ type = "ForemansDesk", at = V(-3, 0, -3) }, -- Mine Gate Key chance
			{ type = "Cupboard", at = V(3, 0, -3) },
		},
	},
	{
		name = "Old Mine",
		type = "MineGate",
		style = "strongroom",
		at = V(184, 0, -404),
		size = V(40, 16, 30),
		facing = "S",
		containers = {
			{ type = "OreCart", at = V(-14, 0, 8) },
			{ type = "OreCart", at = V(-14, 0, 0) },
			{ type = "OreCart", at = V(-14, 0, -8) },
			{ type = "OreCart", at = V(14, 0, 8) },
			{ type = "OreCart", at = V(14, 0, 0) },
			{ type = "OreCart", at = V(14, 0, -8) },
			{ type = "VaultSafe", at = V(-4, 0, -12) }, -- the deep chamber
			{ type = "VaultSafe", at = V(4, 0, -12) },
		},
		guardPosts = { V(0, 0, -4) },
	},

	-- Sewers: one long tunnel under Market Street, from the main road past
	-- the chapel and under the river to the docks. Manhole grate by the main
	-- road (the break-in), open shafts by the chapel and the docks. 6 containers.
	{
		name = "Sewers",
		type = "Sewer",
		style = "cellar",
		shape = "underground",
		at = V(155, -16, -200),
		size = V(340, 6, 14),
		facing = "S",
		hatch = V(10, 0, -200),
		shafts = { V(118, 0, -196), V(300, 0, -200) },
		containers = {
			{ type = "SewerNook", at = V(-120, 0, -5) },
			{ type = "SewerNook", at = V(-40, 0, 5) },
			{ type = "SewerNook", at = V(40, 0, -5) },
			{ type = "SewerNook", at = V(120, 0, 5) },
			{ type = "SmugglersLockbox", at = V(150, 0, -5) }, -- the smuggler's nook
			{ type = "SmugglersLockbox", at = V(158, 0, 5) },
		},
	},
}

return table.freeze({
	displayName = "Hollowmere Village",
	groundSize = 1000, -- terrain square (playable ~900 plus border)
	playableHalf = 450,

	buildings = buildings,

	-- Extraction channels (CONTENT_T1 §4 + UPDATE_0.2 WP8)
	channels = {
		{ name = "North Gate", at = V(0, 0, -432) },
		{ name = "Mill Dock", at = V(196, 0, 120) },
		{ name = "Old Oak Shrine", at = V(-214, 0, 214), openEvery = 360, openFor = 120 }, -- temporary
		{ name = "Harbor Boat", at = V(258, 0, -292) },
		{ name = "Sewer Outfall", at = V(318, -16, -200), hidden = true }, -- in the sewers, no sign
	},

	-- Merchants: Pip the Fence on the square, a dockside fence
	merchants = {
		{ name = "Pip the Fence", at = V(-16, 0, 12) },
		{ name = "Dockside Fence", at = V(322, 0, -128) },
	},

	-- Quest givers (Config/Quests Givers)
	questGivers = {
		{ giver = "Pip", at = V(-6, 0, 18) },
		{ giver = "Mayor", at = V(24, 0, -34) },
		{ giver = "Marta", at = V(72, 0, 378) },
		{ giver = "Brann", at = V(-68, 0, 16) },
	},

	-- Where ghosts arrive. Spread out so arrivals don't stack.
	spawns = {
		V(20, 0, -420),
		V(-430, 0, -150),
		V(-250, 0, 410),
		V(150, 0, 420),
		V(410, 0, 60),
		V(-180, 0, -420),
	},

	-- Enemy camps (Config/Guards types; AIService keeps Count alive)
	enemySpawns = {
		{ type = "Bandit", at = V(-372, 0, 30), count = 4 },
		{ type = "BanditArcher", at = V(-396, 0, 62), count = 2 },
		{ type = "BanditBrute", at = V(-360, 0, 56), count = 1 },
		{ type = "BanditChief", at = V(-398, 0, 80), count = 1 },
		{ type = "GuardHound", at = V(-336, 0, -306), count = 2 },
		{ type = "PatrolCaptain", at = V(-300, 0, -262), count = 1 },
		{ type = "GiantRat", at = V(60, -16, -200), count = 4, respawn = 300 },
		{ type = "GiantRat", at = V(230, -16, -200), count = 4, respawn = 300 },
	},
	hostileZones = {
		{ name = "the bandit camp", at = V(-384, 0, 46), size = V(110, 30, 110) },
	},

	-- Ground and scenery
	roads = {
		{ from = V(0, 0, -440), to = V(0, 0, 205), width = 12 }, -- main road north-south
		{ from = V(-150, 0, 0), to = V(186, 0, 0), width = 10 }, -- east-west road
		{ from = V(-150, 0, -135), to = V(-150, 0, 225), width = 10 }, -- west lane
		{ from = V(-150, 0, 168), to = V(-60, 0, 205), width = 8 }, -- farm track
		{ from = V(0, 0, -100), to = V(118, 0, -118), width = 8 }, -- chapel path
		{ from = V(150, 0, 0), to = V(196, 0, 120), width = 8 }, -- mill path
		{ from = V(-20, 0, -200), to = V(340, 0, -200), width = 10 }, -- Market Street -> docks
		{ from = V(0, 0, -290), to = V(-320, 0, -280), width = 8 }, -- manor road
		{ from = V(0, 0, -370), to = V(184, 0, -380), width = 8 }, -- mine road
		{ from = V(-150, 0, 40), to = V(-330, 0, 40), width = 8 }, -- trail to the bandit camp
		{ from = V(0, 0, 205), to = V(60, 0, 372), width = 8 }, -- swamp path
	},
	square = { at = V(0, 0, 0), size = 76 },
	river = { x1 = 208, x2 = 248, depth = 8 },
	hill = { at = V(-92, 0, -196), radius = 48, height = 26 }, -- Watchtower Hill
	tower = V(-92, 0, -196),
	swamp = { at = V(60, 0, 392), size = 110, island = 34 },
	well = V(0, 0, 0),
	noticeBoard = V(14, 0, -20),
	constablePost = V(-78, 0, 6), -- NPC constables come out here (ConstableService)
	inn = { at = V(-40, 0, -30), size = V(44, 12, 26), facing = "E" }, -- ground-floor taproom (x -53..-27, z -52..-8 once turned east), roof terrace at y 13, stairs up the south side
	oak = V(-214, 0, 214), -- Old Oak around the shrine channel
	waterwheel = V(190, 0, 70),
	treeCount = 260,
	woods = { -- extra forest clumps; `clear` keeps the middle open
		{ at = V(-384, 0, 46), radius = 90, clear = 62, count = 45 }, -- around the bandit camp
		{ at = V(60, 0, 392), radius = 80, clear = 58, count = 25 }, -- the swamp
	},

	-- Extra parts (no code needed): kind "block" | "truss" (climbable).
	-- landmark = a sight for the Village Watch quest.
	props = {
		-- Bridge over the river on Market Street
		{
			kind = "block",
			name = "MarketBridge",
			at = V(228, 0.5, -200),
			size = V(52, 1, 14),
			color = Color3.fromRGB(120, 90, 60),
			material = Enum.Material.WoodPlanks,
		},
		-- Sewer ceiling under the river (the tunnel passes beneath it)
		{
			kind = "block",
			name = "SewerCeiling",
			at = V(228, -9, -200),
			size = V(44, 2, 16),
			color = Color3.fromRGB(90, 85, 80),
			material = Enum.Material.Slate,
		},
		-- Bell tower beside the chapel: climb it to scout
		{ kind = "truss", name = "BellTowerLadder", at = V(133, 20, -150), size = V(2, 40, 2) },
		{
			kind = "block",
			name = "BellTower",
			at = V(137, 40, -150),
			size = V(10, 1, 10),
			color = Color3.fromRGB(150, 140, 125),
			material = Enum.Material.Cobblestone,
			landmark = "Bell Tower",
		},
		{
			kind = "block",
			name = "BellTowerRoof",
			at = V(137, 48, -150),
			size = V(11, 1, 11),
			color = Color3.fromRGB(90, 55, 45),
			material = Enum.Material.Slate,
		},
		{
			kind = "block",
			name = "Bell",
			at = V(137, 45, -150),
			size = V(3, 3, 3),
			color = Color3.fromRGB(200, 170, 80),
			material = Enum.Material.Metal,
		},
		-- Rooftop ladders on Market Street (walkable roofs)
		{ kind = "truss", name = "BakeryLadder", at = V(19, 7, -228), size = V(2, 14, 2) },
		{ kind = "truss", name = "ApothecaryLadder", at = V(137, 7, -228), size = V(2, 14, 2) },
		-- Lord's Manor: walls with a south gate, cliffs behind
		{
			kind = "block",
			name = "ManorWallN",
			at = V(-320, 4, -394),
			size = V(120, 8, 2),
			color = Color3.fromRGB(130, 125, 115),
			material = Enum.Material.Cobblestone,
		},
		{
			kind = "block",
			name = "ManorWallW",
			at = V(-380, 4, -334),
			size = V(2, 8, 120),
			color = Color3.fromRGB(130, 125, 115),
			material = Enum.Material.Cobblestone,
		},
		{
			kind = "block",
			name = "ManorWallE",
			at = V(-260, 4, -334),
			size = V(2, 8, 120),
			color = Color3.fromRGB(130, 125, 115),
			material = Enum.Material.Cobblestone,
		},
		{
			kind = "block",
			name = "ManorWallSW",
			at = V(-350, 4, -274),
			size = V(60, 8, 2),
			color = Color3.fromRGB(130, 125, 115),
			material = Enum.Material.Cobblestone,
		},
		{
			kind = "block",
			name = "ManorWallSE",
			at = V(-278, 4, -274),
			size = V(36, 8, 2),
			color = Color3.fromRGB(130, 125, 115),
			material = Enum.Material.Cobblestone,
		},
		{
			kind = "block",
			name = "ManorCliff",
			at = V(-320, 20, -420),
			size = V(160, 40, 30),
			color = Color3.fromRGB(105, 100, 95),
			material = Enum.Material.Rock,
		},
		-- Old Mine cliffs
		{
			kind = "block",
			name = "MineCliff",
			at = V(184, 24, -436),
			size = V(140, 48, 30),
			color = Color3.fromRGB(105, 100, 95),
			material = Enum.Material.Rock,
		},
		{
			kind = "block",
			name = "MineCliffW",
			at = V(118, 14, -420),
			size = V(20, 28, 40),
			color = Color3.fromRGB(105, 100, 95),
			material = Enum.Material.Rock,
		},
		-- Bandit campfire
		{
			kind = "block",
			name = "Campfire",
			at = V(-384, 0.6, 46),
			size = V(4, 1.2, 4),
			color = Color3.fromRGB(255, 120, 40),
			material = Enum.Material.Neon,
		},
		-- Harbor crane
		{
			kind = "block",
			name = "HarborCrane",
			at = V(262, 12, -250),
			size = V(2, 24, 2),
			color = Color3.fromRGB(110, 80, 50),
			material = Enum.Material.Wood,
			landmark = "Harbor Crane",
		},
	} :: { PropSpec },

	-- Townsfolk walk between these (TownsfolkService)
	waypoints = {
		V(0, 0, -380),
		V(0, 0, -260),
		V(0, 0, -150),
		V(0, 0, -60),
		V(0, 0, 60),
		V(0, 0, 180),
		V(-150, 0, -100),
		V(-150, 0, 0),
		V(-150, 0, 120),
		V(-100, 0, 200),
		V(90, 0, 0),
		V(170, 0, 0),
		V(60, 0, -200),
		V(150, 0, -200),
		V(300, 0, -200),
		V(80, 0, -112),
		V(-40, 0, 30),
		V(30, 0, -30),
	},
})
