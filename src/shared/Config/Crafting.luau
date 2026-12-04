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
--
-- 0.46 WP11 (M8.22): basic crafting (output tier 1, and everything at the
-- Tavern workbench) is instant. Advanced crafting (output tier 2/3/4 at a
-- home or Community Hall facility) is a timed job: TimedSeconds[tier], paid
-- when it starts, finishing in real time (also offline), claimed into the
-- stash. One job per facility (Util/JobRules). `tier` overrides the output
-- item's tier where the output is not gear (furniture blueprints).
-- CAT.nb.5: each neighborhood's Community Hall has one regional facility
-- (RegionalFacilities: facility -> neighborhood site id), usable by anyone
-- in that neighborhood; its recipes have `where` = that facility.

export type Where = "Tavern" | "Workshop" | "Cauldron" | "DryingRack" | "GasketBench" | "ColdBinding" | "BrassBench"
export type Recipe = {
	output: string, -- Config/Items id
	count: number,
	where: Where,
	tier: number?, -- job tier override (default: the output item's tier)
	workshopLevel: number?,
	materials: { [string]: number },
	valuables: { [string]: number }?,
	gold: number?,
	-- 0.47 F housing (founder FA-0.47-10): "public" = also served at the
	-- public station `publicStation` (Config/PublicStations047) when it is
	-- basic (tier <= 2) or `mandatory`; nil / "home" = home facility only
	access: string?,
	publicStation: string?,
	publicStations: { string }?, -- 0.47 F: the same-kind stations of the other hubs
	mandatory: boolean?,
	-- 0.47 F recipes (Config/Recipes047F; gates in Shared/Util/RecipeGates):
	facilityTier: number?, -- home facility tier needed (Util/Relocation.facilityTier)
	research: string?, -- known only once this research id is done (Research.Done)
	regionTier: number?, -- extraction proof (Study.Proven, SchoolStudy.proofTier)
	boss: string?, -- this boss catalogued in your Grimoire (verified defeat)
	quest: string?, -- this quest finished (Quests.Done)
	inscription: { spell: string, starter: string, firstGold: number, knownGold: number }?,
	forge: string?, -- boss forge: the boss material it is the exclusive sink of (OB-F-04)
	overflow: boolean?, -- a full stash sends the output to the recovery inbox (FB.14)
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
	where: Where,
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

	-- 0.46 WP11 FDL.R7.41: furniture blueprints from crafting [DEFAULT] (0.46 autonomous design)
	BookcaseBlueprint = recipe("Blueprint_Bookcase", 1, "Workshop", { Wood = 14, Metal = 2 }, 200),
	OakTableBlueprint = recipe("Blueprint_OakTable", 1, "Workshop", { Wood = 10 }, 150),
	PlanterBlueprint = recipe("Blueprint_Planter", 1, "Cauldron", { Wood = 4, Glass = 2 }),

	-- 0.46 WP11 CAT.nb.5: Community Hall regional facilities [DEFAULT] (0.46 autonomous design)
	DriedHerbScrolls = recipe("Scroll_MinorHeal", 3, "DryingRack", { Cloth = 1 }, nil, nil, { Val_HerbBundle = 2 }),
	TapestryBlueprint = recipe("Blueprint_Tapestry", 1, "DryingRack", { Cloth = 10, Essence = 2 }, 250),
	GasketCharges = recipe("Tool_BreachCharge", 2, "GasketBench", { Metal = 3, Essence = 1 }),
	SealedMendPlate = recipe("Scroll_MendPlate", 2, "GasketBench", { Metal = 3, Cloth = 2 }),
	ColdBoundDraughts = recipe("Draught_Mana", 3, "ColdBinding", { Glass = 2, Essence = 3 }),
	FrostLanternBlueprint = recipe(
		"Blueprint_FrostLantern",
		1,
		"ColdBinding",
		{ Glass = 4, Gem = 2, Essence = 2 },
		300
	),
	BrassLockpicks = recipe("Tool_Lockpick", 5, "BrassBench", { Metal = 4 }),
	AnchorWardStone = recipe("Trinket_WardStone", 1, "BrassBench", { Metal = 10, Gem = 4, Essence = 4 }, 500),
}

-- 0.47 C02: one Workshop recipe per runestone (Config/Runestones), recipe
-- id "Runestone_<region><n>" (e.g. Runestone_H1). Inputs are existing
-- materials until the bible's socket reagents exist (OPEN seam, C01/F).
for _, profile in require(script.Parent.Runestones).List do
	local key = "Runestone_" .. (string.gsub(string.sub(profile.id, 15), "%.", ""))
	assert(Recipes[key] == nil, `Duplicate recipe {key}`)
	Recipes[key] = recipe(profile.id, 1, "Workshop", table.clone(profile.materials))
end

-- 0.47 F recipes (bible F03 Recipes_201 + the OB-F-04 boss forges), keyed by
-- their bible id. Generated data (tools/audit/recipes047f.py); the 36
-- canonical recipes above are untouched (tests/Recipes047F).
for _, row in require(script.Parent.Recipes047F).List do
	assert(Recipes[row.id] == nil, `Duplicate recipe {row.id}`)
	Recipes[row.id] = {
		output = row.output,
		count = row.count,
		where = row.where :: Where,
		tier = row.tier,
		workshopLevel = row.workshopLevel,
		materials = table.clone(row.materials),
		valuables = if row.valuables then table.freeze(table.clone(row.valuables)) else nil,
		gold = row.gold,
		access = row.access,
		publicStation = row.publicStation,
		publicStations = if row.publicStations then table.freeze(table.clone(row.publicStations)) else nil,
		facilityTier = row.facilityTier,
		research = row.research,
		regionTier = row.regionTier,
		boss = row.boss,
		quest = row.quest,
		inscription = if row.inscription then table.freeze(table.clone(row.inscription)) else nil,
		forge = row.forge,
		overflow = true,
	}
	assert(row.where == "Workshop" or row.where == "Cauldron", `Recipe {row.id}: bad station {row.where}`)
end

-- Blueprints are not gear: they craft as advanced (timed) tier-2 jobs
for _, id in { "BookcaseBlueprint", "OakTableBlueprint", "TapestryBlueprint", "FrostLanternBlueprint" } do
	Recipes[id].tier = 2
end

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
	-- 0.46 M8.22: advanced job length by tier (approved T2/3/4 = 1/5/15 min)
	TimedSeconds = table.freeze({ [2] = 60, [3] = 300, [4] = 900 }),
	-- 0.46 CAT.nb.5: Community Hall facility -> the neighborhood site that has it
	RegionalFacilities = table.freeze({
		DryingRack = "H.HOME",
		GasketBench = "S.HOME",
		ColdBinding = "M.HOME",
		BrassBench = "A.HOME",
	} :: { [string]: string }),
	-- Display names of every crafting place (jobs overview, windows)
	FacilityNames = table.freeze({
		Tavern = "Tavern workbench",
		Workshop = "Wand Workshop",
		Cauldron = "Cauldron Hut",
		DryingRack = "Willow drying rack",
		GasketBench = "Shared gasket bench",
		ColdBinding = "Cold binding station",
		BrassBench = "Anchor brass bench",
		PublicStation = "Public station", -- 0.47 F: the one public job slot (Config/PublicStations047)
	} :: { [string]: string }),
	MaxTracked = 5, -- QOL.13: recipes you can track at once
})
