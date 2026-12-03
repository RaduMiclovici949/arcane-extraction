--!strict
-- Crafting (UPDATE_0.2 WP4) [DEFAULT] numbers. Materials stack in the
-- stash (save field Materials, InventoryService), can't be sold and have no
-- gold value, so salvaging is never worth more than selling.
--
-- Salvage: destroys a valuable from your stash. You get about one material
-- per `goldPerMaterial` of its value (at least 1), split over its theme's
-- materials, +1 Essence for Epic and Legendary. The Wand Workshop gives
-- `workshopBonus` more.
--
-- Recipes: `where` = Tavern (the workbench), Workshop (Wand Workshop) or
-- Cauldron (Cauldron Hut). `workshopLevel` = building level needed (Wand
-- Workshop L2 unlocks tier-3 recipes). `valuables` are taken from the stash.

export type Recipe = {
	output: string, -- Config/Items id
	count: number,
	where: "Tavern" | "Workshop" | "Cauldron",
	workshopLevel: number?,
	materials: { [string]: number },
	valuables: { [string]: number }?,
	gold: number?,
}

local Materials = table.freeze({ "Cloth", "Metal", "Glass", "Wood", "Gem", "Bone", "Essence" })

-- Theme -> materials it salvages into (§4.2)
local SalvageByTheme: { [string]: { string } } = {
	Kitchen = { "Metal", "Glass" },
	Bedroom = { "Cloth", "Gem" },
	Living = { "Wood", "Glass", "Metal" },
	Farm = { "Wood", "Cloth" },
	Study = { "Essence", "Wood" },
	Chapel = { "Metal", "Essence" },
	Crypt = { "Bone", "Essence" },
	Market = { "Cloth", "Wood" },
	Cargo = { "Cloth", "Wood" },
	Witch = { "Essence" },
	Mine = { "Metal", "Gem" },
	Treasure = { "Gem", "Metal" },
	-- not in §4.2 [DEFAULT]
	Inn = { "Cloth", "Wood" },
	Bandit = { "Metal", "Cloth" },
	Jackpot = { "Gem", "Metal" },
	Event = { "Gem", "Essence" },
	Cursed = { "Bone", "Essence" },
	Fish = { "Bone" },
}

local function recipe(
	output: string,
	count: number,
	where: "Tavern" | "Workshop" | "Cauldron",
	materials: { [string]: number },
	gold: number?,
	workshopLevel: number?,
	valuables: { [string]: number }?
): Recipe
	return {
		output = output,
		count = count,
		where = where,
		materials = materials,
		gold = gold,
		workshopLevel = workshopLevel,
		valuables = valuables,
	}
end

-- §4.3. Ids are what clients request.
local Recipes: { [string]: Recipe } = {
	Lockpicks = recipe("Tool_Lockpick", 3, "Tavern", { Metal = 3 }),
	BreachCharge = recipe("Tool_BreachCharge", 1, "Tavern", { Metal = 2, Essence = 1 }),
	MinorHealTavern = recipe("Scroll_MinorHeal", 2, "Tavern", { Glass = 1 }, nil, nil, { Val_HerbBundle = 2 }),
	MinorHeal = recipe("Scroll_MinorHeal", 2, "Cauldron", { Glass = 1 }, nil, nil, { Val_HerbBundle = 2 }),
	MendPlate = recipe("Scroll_MendPlate", 1, "Cauldron", { Metal = 2, Cloth = 1 }),
	ManaDraughts = recipe("Draught_Mana", 2, "Cauldron", { Glass = 1, Essence = 2 }),

	WillowWand = recipe("Wand_Willow", 1, "Workshop", { Wood = 8, Essence = 2 }, 100),
	EmberStaff = recipe("Wand_EmberStaff", 1, "Workshop", { Wood = 12, Essence = 6, Gem = 2 }, 500),
	FrostbiteWand = recipe("Wand_Frostbite", 1, "Workshop", { Wood = 12, Essence = 6, Gem = 2 }, 500),
	QuickwoodWand = recipe("Wand_Quickwood", 1, "Workshop", { Wood = 12, Essence = 6, Gem = 2 }, 500),
	HealersBranch = recipe("Wand_HealersBranch", 1, "Workshop", { Wood = 12, Essence = 6, Gem = 2 }, 500),
	StormcallerRod = recipe("Wand_Stormcaller", 1, "Workshop", { Wood = 20, Essence = 12, Gem = 6 }, 2000, 2),

	CatsEyeRing = recipe("Trinket_CatsEyeRing", 1, "Workshop", { Metal = 4, Gem = 2 }),
	QuickFingersRing = recipe("Trinket_QuickFingers", 1, "Workshop", { Metal = 8, Gem = 4, Essence = 4 }, 600),
	ManaPearl = recipe("Trinket_ManaPearl", 1, "Workshop", { Metal = 8, Gem = 4, Essence = 4 }, 600),
	WardStone = recipe("Trinket_WardStone", 1, "Workshop", { Metal = 8, Gem = 4, Essence = 4 }, 600),
	RunnersAnklet = recipe("Trinket_RunnersAnklet", 1, "Workshop", { Metal = 8, Gem = 4, Essence = 4 }, 600),
	StormBottleCharm = recipe("Trinket_StormBottle", 1, "Workshop", { Glass = 6, Essence = 10, Gem = 4 }, 1800, 2),

	PaddedVest = recipe("Armor_PaddedVest", 1, "Workshop", { Cloth = 10, Metal = 4 }),
	FirewovenRobe = recipe("Armor_FirewovenRobe", 1, "Workshop", { Cloth = 16, Essence = 6, Gem = 2 }, 700),
	FrostweaveRobe = recipe("Armor_FrostweaveRobe", 1, "Workshop", { Cloth = 16, Essence = 6, Gem = 2 }, 700),
	ThiefsLeathers = recipe("Armor_ThiefsLeathers", 1, "Workshop", { Cloth = 16, Essence = 6, Gem = 2 }, 700),
	StormguardRobe = recipe("Armor_StormguardRobe", 1, "Workshop", { Cloth = 24, Essence = 12, Gem = 6 }, 2500, 2),
	WardensPlate = recipe("Armor_WardensPlate", 1, "Workshop", { Metal = 24, Essence = 12, Gem = 6 }, 2500, 2),

	-- 0.46 FD46-04 (Claude): five Star Shards, Starfall's exclusive reward, forge
	-- the Meteor tome: a deterministic route to a Loot-only tier-4 spell.
	-- Provisional numbers (0.65 calibration).
	StarforgedMeteor = recipe("Spell_Meteor", 1, "Workshop", { Essence = 12, Gem = 4 }, 1500, 2, { Val_StarShard = 5 }),
}

for id, def in Recipes do
	for material in def.materials do
		assert(table.find(Materials, material), `Recipe {id} uses unknown material {material}`)
	end
	table.freeze(def.materials)
	table.freeze(def)
end
for _, list in SalvageByTheme do
	table.freeze(list)
end

return table.freeze({
	Materials = Materials,
	SalvageByTheme = table.freeze(SalvageByTheme),
	goldPerMaterial = 10,
	workshopBonus = 0.25,
	-- Enchanting Table reroll cost (UPDATE_0.2 §5): 10 Essence + 2 Gem + 500g x item tier
	Enchant = table.freeze({ essence = 10, gem = 2, goldPerTier = 500 }),
	Recipes = table.freeze(Recipes),
	-- Building types (Config/Buildings) that act as crafting stations at home
	Stations = table.freeze({ Workshop = "WandWorkshop", Cauldron = "CauldronHut" }),
})
