--!strict
-- House furniture (UPDATE_0.2 §3.6 blueprints, §5 furniture spots) [DEFAULT].
-- A blueprint ("Blueprint_<id>" loot item) unlocks a piece; each house has
-- fixed spots and you pick which unlocked piece stands on each spot.
--   spot  : which spot it fits (HouseService places it)
--   size / color : placeholder look

export type FurnitureDef = { displayName: string, spot: string, size: Vector3, color: Color3 }

local Furniture: { [string]: FurnitureDef } = {
	Armchair = {
		displayName = "Velvet Armchair",
		spot = "Seat",
		size = Vector3.new(3, 4, 3),
		color = Color3.fromRGB(130, 40, 50),
	},
	ReadingChair = {
		displayName = "Reading Chair",
		spot = "Seat",
		size = Vector3.new(3, 4, 3),
		color = Color3.fromRGB(90, 60, 40),
	},
	Bookcase = {
		displayName = "Tall Bookcase",
		spot = "Wall",
		size = Vector3.new(6, 8, 2),
		color = Color3.fromRGB(100, 70, 45),
	},
	Tapestry = {
		displayName = "Star Tapestry",
		spot = "Wall",
		size = Vector3.new(6, 6, 0.4),
		color = Color3.fromRGB(60, 50, 120),
	},
	CrystalLamp = {
		displayName = "Crystal Lamp",
		spot = "Light",
		size = Vector3.new(1.5, 4, 1.5),
		color = Color3.fromRGB(170, 220, 255),
	},
	Brazier = {
		displayName = "Brazier",
		spot = "Light",
		size = Vector3.new(2, 3, 2),
		color = Color3.fromRGB(255, 140, 60),
	},
	Rug = {
		displayName = "Woven Rug",
		spot = "Floor",
		size = Vector3.new(8, 0.2, 6),
		color = Color3.fromRGB(150, 60, 40),
	},
	StarMap = {
		displayName = "Star Map Rug",
		spot = "Floor",
		size = Vector3.new(8, 0.2, 6),
		color = Color3.fromRGB(30, 40, 90),
	},
}

-- Fixed spots in every house (HouseService), in display order
local Spots = table.freeze({ "Seat", "Wall", "Light", "Floor" })

for _, def in Furniture do
	table.freeze(def)
end

return table.freeze({
	ById = table.freeze(Furniture),
	Spots = Spots,
})
