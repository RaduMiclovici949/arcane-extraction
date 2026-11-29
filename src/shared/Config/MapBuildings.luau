--!strict
-- Lootable building types inside maps (DESIGN §4, CONTENT_T1 §4).
-- Not to be confused with Config/Buildings (Neighborhood house buildings).
--
-- A building in a map is a Model tagged "Building" with a string attribute
-- "BuildingType" matching a key here, a BasePart child "Door", and
-- containers (tagged "Container") somewhere inside it.
-- Secret rooms: if the model has a BasePart named "Lever", the break-in
-- prompt sits on the lever instead of the door (crypt candle, mill plank).

export type BuildingTypeDef = {
	displayName: string,
	breakInSeconds: number, -- hold time on the door (or lever)
	actionText: string?, -- prompt text (default "Break in")
	resetSeconds: number, -- after being broken into: door relocks, containers refill, guards respawn
	guards: { type: string, count: number }?, -- Config/Guards. Spawned at parts named "GuardPost" inside, else the center
}

local types: { [string]: BuildingTypeDef } = {
	-- [DEFAULT] break-in times; resets from CONTENT_T1 §4
	Cottage = { displayName = "Cottage", breakInSeconds = 3, resetSeconds = 300 },
	Farmhouse = { displayName = "Farmhouse", breakInSeconds = 3, resetSeconds = 300 },
	Barn = { displayName = "Barn", breakInSeconds = 2, resetSeconds = 300 },
	InnRoom = { displayName = "Inn Room", breakInSeconds = 3, resetSeconds = 300 },
	MayorsHouse = { displayName = "Mayor's House", breakInSeconds = 4, resetSeconds = 300 },
	Library = {
		displayName = "Library",
		breakInSeconds = 5,
		resetSeconds = 450,
		guards = { type = "Warden", count = 1 },
	},
	Chapel = { displayName = "Chapel", breakInSeconds = 5, resetSeconds = 450 },
	Crypt = {
		displayName = "Crypt",
		breakInSeconds = 2,
		actionText = "Pull the candle",
		resetSeconds = 600,
		guards = { type = "RestlessBones", count = 2 },
	},
	Strongroom = {
		displayName = "Moneylender's Strongroom",
		breakInSeconds = 8,
		resetSeconds = 600,
		guards = { type = "VaultKeeper", count = 2 },
	},
	OldMill = { displayName = "Old Mill", breakInSeconds = 3, resetSeconds = 300 },
	MillBasement = {
		displayName = "Hidden Basement",
		breakInSeconds = 2,
		actionText = "Lift the loose plank",
		resetSeconds = 300,
	},

	-- Hollowmere v2 districts (UPDATE_0.2 WP8) [DEFAULT]
	-- Market Street
	Bakery = { displayName = "Bakery", breakInSeconds = 3, resetSeconds = 300 },
	Tailor = { displayName = "Tailor", breakInSeconds = 3, resetSeconds = 300 },
	Jeweler = { displayName = "Jeweler", breakInSeconds = 5, resetSeconds = 450 },
	Apothecary = { displayName = "Apothecary", breakInSeconds = 3, resetSeconds = 360 },
	Blacksmith = { displayName = "Blacksmith", breakInSeconds = 4, resetSeconds = 360 },
	-- Docks & Warehouses
	Warehouse = { displayName = "Warehouse", breakInSeconds = 4, resetSeconds = 300 },
	HarborOffice = { displayName = "Harbor Office", breakInSeconds = 3, resetSeconds = 300 },
	FishMarket = { displayName = "Fish Market", breakInSeconds = 2, resetSeconds = 300 },
	-- Lord's Manor (hounds + Patrol Captain come from the layout's enemy spawns)
	Manor = {
		displayName = "Lord's Manor",
		breakInSeconds = 6,
		resetSeconds = 600,
		guards = { type = "ManorGuard", count = 2 },
	},
	ManorVault = { displayName = "Manor Vault", breakInSeconds = 9, resetSeconds = 600 },
	-- Witch's Hut
	WitchHut = {
		displayName = "Witch's Hut",
		breakInSeconds = 4,
		resetSeconds = 450,
		guards = { type = "SwampWitch", count = 1 },
	},
	-- Bandit Camp (walking in turns you Red: HostileZone; bandits from enemy spawns)
	BanditTent = { displayName = "Bandit Tent", breakInSeconds = 2, resetSeconds = 600 },
	BanditStrongbox = { displayName = "Chief's Tent", breakInSeconds = 6, resetSeconds = 600 },
	-- Old Mine
	MineCabin = { displayName = "Foreman's Cabin", breakInSeconds = 3, resetSeconds = 600 },
	MineGate = {
		displayName = "Old Mine",
		breakInSeconds = 6,
		resetSeconds = 600,
		guards = { type = "MineGolem", count = 1 },
	},
	-- Sewers (Giant Rats from enemy spawns)
	Sewer = { displayName = "Sewers", breakInSeconds = 2, actionText = "Lift the grate", resetSeconds = 300 },
}

for _, def in types do
	table.freeze(def)
end

return table.freeze(types)
