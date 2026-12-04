--!strict
-- House furniture (UPDATE_0.2 §3.6 blueprints, §5 furniture spots; 0.46 WP11
-- free placement M8.7 / FD42.56, sources FDL.R7.41).
-- Owning a piece = the permanent unlock "Furniture_<id>" (UnlockService).
-- Every piece drops as a "Blueprint_<id>" loot item (Config/Items, loot);
-- `sources` lists the other ways to get it:
--   gold        : buy it at the Decor desk (DecorService)
--   sku         : MOCK Robux product (Config/Products kind "Decor"; PurchaseService)
--   recipe      : a Config/Crafting recipe that makes its blueprint
--   achievement : a Config/Achievements id whose `furniture` grants it
-- Legacy spots (`spot`): the 0.2 fixed spots still work (HouseService).
-- Free placement (`zones`): inside the house ("Interior") or the yard
-- ("Garden"); Util/Placement validates zone, collision, limits and the
-- bounded transform. `size` = placeholder look and footprint (X by Z).
--
-- 0.47 F housing: `ById` stays the 0.46 set (14 pieces, unchanged rights);
-- `Catalog047` adds the generated Config/Furniture047 rows (220 curated
-- furniture, 16 architectural finishes, 32 item-backed boss displays) and
-- `Placeable` is both (what Util/Placement and DecorService place). A 0.47
-- piece has `row` (its Furniture047 row: kind, cells, source, colours); its
-- greybox comes from Util/FurnitureRules.greybox and ServerStorage
-- FurnitureAssets.<id> replaces it (FA-0.47-08 drop-in). Bag items: every
-- curated furniture piece is also an "Unlock" item with its bible id
-- (`Items047`, added by Config/Items), like the 0.46 blueprints.

local Furniture047 = require(script.Parent.Furniture047)
local ItemTypes = require(script.Parent.Items.Types)

export type Source = { gold: number?, sku: string?, recipe: string?, achievement: string?, loot: boolean? }
export type FurnitureDef = {
	displayName: string,
	spot: string?,
	size: Vector3,
	color: Color3,
	zones: { string },
	sources: Source,
	row: Furniture047.Row?, -- 0.47 pieces only
	display: boolean?, -- 0.47 item-backed display (Trophy Gallery): owning = the item in your stash
}

local INSIDE = { "Interior" }
local OUTSIDE = { "Garden" }
local BOTH = { "Interior", "Garden" }

-- [DEFAULT] (0.46 autonomous design) prices, sizes and sources
local Furniture: { [string]: FurnitureDef } = {
	Armchair = {
		displayName = "Velvet Armchair",
		spot = "Seat",
		size = Vector3.new(3, 4, 3),
		color = Color3.fromRGB(130, 40, 50),
		zones = INSIDE,
		sources = { gold = 600, loot = true },
	},
	ReadingChair = {
		displayName = "Reading Chair",
		spot = "Seat",
		size = Vector3.new(3, 4, 3),
		color = Color3.fromRGB(90, 60, 40),
		zones = INSIDE,
		sources = { loot = true },
	},
	Bookcase = {
		displayName = "Tall Bookcase",
		spot = "Wall",
		size = Vector3.new(6, 8, 2),
		color = Color3.fromRGB(100, 70, 45),
		zones = INSIDE,
		sources = { recipe = "BookcaseBlueprint", loot = true },
	},
	Tapestry = {
		displayName = "Star Tapestry",
		spot = "Wall",
		size = Vector3.new(6, 6, 0.4),
		color = Color3.fromRGB(60, 50, 120),
		zones = INSIDE,
		sources = { recipe = "TapestryBlueprint", loot = true },
	},
	CrystalLamp = {
		displayName = "Crystal Lamp",
		spot = "Light",
		size = Vector3.new(1.5, 4, 1.5),
		color = Color3.fromRGB(170, 220, 255),
		zones = BOTH,
		sources = { sku = "DecorCrystalLamp", loot = true },
	},
	Brazier = {
		displayName = "Brazier",
		spot = "Light",
		size = Vector3.new(2, 3, 2),
		color = Color3.fromRGB(255, 140, 60),
		zones = BOTH,
		sources = { gold = 400, loot = true },
	},
	Rug = {
		displayName = "Woven Rug",
		spot = "Floor",
		size = Vector3.new(8, 0.2, 6),
		color = Color3.fromRGB(150, 60, 40),
		zones = INSIDE,
		sources = { gold = 300, loot = true },
	},
	StarMap = {
		displayName = "Star Map Rug",
		spot = "Floor",
		size = Vector3.new(8, 0.2, 6),
		color = Color3.fromRGB(30, 40, 90),
		zones = INSIDE,
		sources = { achievement = "Cartographer", loot = true },
	},
	-- 0.46 WP11 free-placement pieces
	OakTable = {
		displayName = "Oak Table",
		size = Vector3.new(5, 3, 3),
		color = Color3.fromRGB(120, 85, 50),
		zones = INSIDE,
		sources = { recipe = "OakTableBlueprint", gold = 700, loot = true },
	},
	GardenBench = {
		displayName = "Garden Bench",
		size = Vector3.new(5, 2.5, 2),
		color = Color3.fromRGB(110, 80, 55),
		zones = OUTSIDE,
		sources = { gold = 500, loot = true },
	},
	Planter = {
		displayName = "Herb Planter",
		size = Vector3.new(3, 2, 3),
		color = Color3.fromRGB(80, 140, 70),
		zones = BOTH,
		sources = { gold = 250, recipe = "PlanterBlueprint", loot = true },
	},
	StoneFountain = {
		displayName = "Moonstone Fountain",
		size = Vector3.new(6, 4, 6),
		color = Color3.fromRGB(170, 180, 200),
		zones = OUTSIDE,
		sources = { sku = "DecorStoneFountain", loot = true },
	},
	WizardStatue = {
		displayName = "Archmage Statue",
		size = Vector3.new(3, 7, 3),
		color = Color3.fromRGB(150, 150, 160),
		zones = OUTSIDE,
		sources = { achievement = "Bossbane", loot = true },
	},
	FrostLantern = {
		displayName = "Cold-Bound Lantern",
		size = Vector3.new(1.5, 5, 1.5),
		color = Color3.fromRGB(150, 210, 255),
		zones = BOTH,
		sources = { recipe = "FrostLanternBlueprint", loot = true },
	},
}

-- Fixed spots in every house (HouseService), in display order
local Spots = table.freeze({ "Seat", "Wall", "Light", "Floor" })

for _, def in Furniture do
	table.freeze(def.sources)
	table.freeze(def)
end

-- 0.47 F housing [DEFAULT] (0.47 autonomous design): studs per bible footprint
-- cell, greybox height per kind, the zones each kind goes in
local CELL_STUDS = 2
local KIND_HEIGHT: { [string]: number } = {
	floor = 0.2,
	wall = 5,
	lighting = 5,
	display = 4,
	work = 3,
	reading = 6,
	seating = 4,
	garden = 2.5,
	diorama = 3,
	trophy = 3,
}
local KIND_ZONES: { [string]: { string } } = { garden = OUTSIDE, lighting = BOTH }

local catalog: { [string]: FurnitureDef } = {}
local items047: { ItemTypes.ItemTemplate } = {}
for _, row in Furniture047 do
	assert(not Furniture[row.id] and not catalog[row.id], `Duplicate furniture id {row.id}`)
	local height = assert(KIND_HEIGHT[row.kind], `{row.id}: unknown kind {row.kind}`)
	-- the trim finish is a low strip (its own look) [DEFAULT]
	if row.category == "finish" and string.sub(row.id, -2) == ".4" then
		height = 1.5
	end
	catalog[row.id] = table.freeze({
		displayName = row.name,
		size = Vector3.new(row.cells[1] * CELL_STUDS, height, row.cells[2] * CELL_STUDS),
		color = row.color,
		zones = KIND_ZONES[row.kind] or INSIDE,
		sources = table.freeze({}),
		row = row,
		display = if row.category == "display" then true else nil,
	})
	-- the curated furniture are bag items too (district loot, later recipes):
	-- "Unlock" items that become the permanent unlock at home (UnlockService),
	-- no sale value like the 0.46 blueprints [DEFAULT] (0.47 autonomous design)
	if row.category == "furniture" then
		table.insert(items047, {
			id = row.id,
			kind = "Unlock",
			displayName = row.name,
			tier = row.tier,
			goldValue = 0,
			rarity = row.rarity,
			slots = if row.slots >= 2 then 2 else nil,
			unlockId = `Furniture_{row.id}`,
			sourcePending = if row.pending then true else nil,
		})
	end
end

local placeable: { [string]: FurnitureDef } = table.clone(Furniture)
for id, def in catalog do
	placeable[id] = def
end

return table.freeze({
	ById = table.freeze(Furniture),
	Catalog047 = table.freeze(catalog),
	Placeable = table.freeze(placeable),
	Items047 = table.freeze(items047),
	CellStuds = CELL_STUDS,
	Gallery = table.freeze({
		-- GDE.Room.TrophyGallery capacity: item-backed displays per house
		Capacity = 12,
	}),
	Spots = Spots,
	-- Free placement rules (M8.7, FD42.56) [DEFAULT] (0.46 autonomous design)
	Placement = table.freeze({
		Grid = 1, -- studs: positions snap to this
		RotationStep = 90, -- degrees: rotation snaps to this (0 / 90 / 180 / 270)
		MaxCopies = 4, -- copies of one owned piece
		MaxPieces = table.freeze({ 8, 14, 20, 28 }), -- placed pieces per house tier 1-4
		Zones = table.freeze({ "Interior", "Garden" }),
		UndoDepth = 10, -- placement actions you can undo this session
	}),
})
