--!strict
-- House themes (0.46 WP11, M8.6). The house architecture is fixed (shape and
-- size come from the house tier); themes only change its look:
--   Interior : floor and inner trim
--   Exterior : walls and roof
-- Owning a theme: "Plain" is free; `source.kind`:
--   "Gold"  : buy it at the Decor desk (permanent unlock "Theme_<id>")
--   "Level" : owned from that wizard level on
--   "Robux" : MOCK Robux product `sku` (Config/Products kind "Decor")
-- Materials are Enum.Material names (resolved by the server when drawing).
-- [DEFAULT] (0.46 autonomous design) prices, levels and looks.

export type Source = { kind: "Free" | "Gold" | "Level" | "Robux", price: number?, level: number?, sku: string? }
export type Theme = {
	id: string,
	slot: "Interior" | "Exterior",
	displayName: string,
	color: Color3, -- floor (Interior) / walls (Exterior)
	accent: Color3, -- trim (Interior) / roof (Exterior)
	material: string,
	source: Source,
}

local list: { Theme } = {
	{
		id = "PlainFloor",
		slot = "Interior",
		displayName = "Plain Boards",
		color = Color3.fromRGB(150, 120, 90),
		accent = Color3.fromRGB(110, 85, 60),
		material = "WoodPlanks",
		source = { kind = "Free" },
	},
	{
		id = "Oakwood",
		slot = "Interior",
		displayName = "Polished Oak",
		color = Color3.fromRGB(170, 120, 70),
		accent = Color3.fromRGB(90, 60, 35),
		material = "Wood",
		source = { kind = "Gold", price = 1500 },
	},
	{
		id = "StarlitStudy",
		slot = "Interior",
		displayName = "Starlit Study",
		color = Color3.fromRGB(40, 45, 90),
		accent = Color3.fromRGB(220, 200, 120),
		material = "Fabric",
		source = { kind = "Level", level = 20 },
	},
	{
		id = "Moonmarble",
		slot = "Interior",
		displayName = "Moon Marble",
		color = Color3.fromRGB(225, 225, 235),
		accent = Color3.fromRGB(150, 170, 220),
		material = "Marble",
		source = { kind = "Robux", sku = "DecorMoonmarble" },
	},
	{
		id = "PlainWalls",
		slot = "Exterior",
		displayName = "Plain Brick",
		color = Color3.fromRGB(190, 150, 120),
		accent = Color3.fromRGB(110, 45, 40),
		material = "Brick",
		source = { kind = "Free" },
	},
	{
		id = "Fieldstone",
		slot = "Exterior",
		displayName = "Fieldstone Cottage",
		color = Color3.fromRGB(150, 145, 135),
		accent = Color3.fromRGB(70, 75, 85),
		material = "Cobblestone",
		source = { kind = "Gold", price = 2000 },
	},
	{
		id = "IvyManor",
		slot = "Exterior",
		displayName = "Ivy-Clad",
		color = Color3.fromRGB(120, 150, 100),
		accent = Color3.fromRGB(60, 80, 50),
		material = "Brick",
		source = { kind = "Level", level = 10 },
	},
	{
		id = "EmberSlate",
		slot = "Exterior",
		displayName = "Ember Slate",
		color = Color3.fromRGB(80, 60, 60),
		accent = Color3.fromRGB(200, 90, 40),
		material = "Slate",
		source = { kind = "Gold", price = 5000 },
	},
	{
		id = "Crystalspire",
		slot = "Exterior",
		displayName = "Crystalspire",
		color = Color3.fromRGB(170, 200, 240),
		accent = Color3.fromRGB(120, 90, 200),
		material = "Glass",
		source = { kind = "Robux", sku = "DecorCrystalspire" },
	},
}

local byId: { [string]: Theme } = {}
local default: { [string]: string } = {}
for _, theme in list do
	assert(not byId[theme.id], `Duplicate theme {theme.id}`)
	byId[theme.id] = table.freeze(theme)
	if theme.source.kind == "Free" then
		default[theme.slot] = theme.id
	end
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	Slots = table.freeze({ "Interior", "Exterior" }),
	Default = table.freeze(default), -- slot -> the free theme ("" in the save = this)
})
