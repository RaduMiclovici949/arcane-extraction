--!strict
-- Hollowmere Village (Map 1) as data: CONTENT_T1 §4. Built by
-- MapBuilderService. Positions are studs; north is -Z, the village square is
-- at the origin, ground level is y = 0. Playable area ~520 x 520 with a forest
-- border and a river on the east.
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
--
-- Every number here is [DEFAULT]: tune freely, no code changes needed.

export type ContainerSpec = { type: string, at: Vector3 }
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
		containers = {
			{ type = "SmugglersLockbox", at = V(0, 0, -4) },
		},
	},
}

return table.freeze({
	displayName = "Hollowmere Village",
	groundSize = 640, -- terrain square (playable ~520 plus border)
	playableHalf = 260,

	buildings = buildings,

	-- Extraction channels (CONTENT_T1 §4)
	channels = {
		{ name = "North Gate", at = V(0, 0, -246) },
		{ name = "Mill Dock", at = V(196, 0, 120) },
		{ name = "Old Oak Shrine", at = V(-214, 0, 214), openEvery = 360, openFor = 120 }, -- temporary
	},

	-- Pip the Fence on the village square
	merchants = {
		{ name = "Pip the Fence", at = V(-16, 0, 12) },
	},

	-- Where ghosts arrive. Spread out so arrivals don't stack.
	spawns = { V(0, 0, -222), V(-232, 0, -10), V(-10, 0, 236), V(150, 0, 200) },

	-- Ground and scenery
	roads = {
		{ from = V(0, 0, -250), to = V(0, 0, 205), width = 12 }, -- main road north-south
		{ from = V(-150, 0, 0), to = V(186, 0, 0), width = 10 }, -- east-west road
		{ from = V(-150, 0, -135), to = V(-150, 0, 225), width = 10 }, -- west lane
		{ from = V(-150, 0, 168), to = V(-60, 0, 205), width = 8 }, -- farm track
		{ from = V(0, 0, -100), to = V(118, 0, -118), width = 8 }, -- chapel path
		{ from = V(150, 0, 0), to = V(196, 0, 120), width = 8 }, -- mill path
	},
	square = { at = V(0, 0, 0), size = 76 },
	river = { x1 = 208, x2 = 248, depth = 8 },
	hill = { at = V(-92, 0, -196), radius = 48, height = 26 }, -- Watchtower Hill
	tower = V(-92, 0, -196),
	well = V(0, 0, 0),
	noticeBoard = V(14, 0, -20),
	constablePost = V(-78, 0, 6), -- police spawn later; NPC constables later
	inn = { at = V(-40, 0, -30), size = V(44, 12, 26), facing = "E" }, -- ground-floor taproom (x -53..-27, z -52..-8 once turned east), roof terrace at y 13, stairs up the south side
	oak = V(-214, 0, 214), -- Old Oak around the shrine channel
	waterwheel = V(190, 0, 70),
	treeCount = 170,
})
