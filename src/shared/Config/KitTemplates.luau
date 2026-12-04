--!strict
-- 0.47 B05: the 16 exploration kit candidates (bible
-- Exploration_Kit_Presets_16, GDE.Kit.<region>.<n>) as preset TEMPLATES.
-- A template is not a stored slot and gives nothing: RequestPreset(index,
-- "Template", id) writes its wishes into one of the player's existing preset
-- slots (still Expedition.Presets = 3, +Club), keeping that slot's spells and
-- wand. Apply / Buy missing / Refill then work as for any preset: only owned
-- items are equipped (InventoryService:Equip) and queue admission still
-- checks the gear (Util/Admission), so a template never bypasses it.
-- The bible item ids (GDE.Item.*, GDE.Utility.*, GDE.Equipment.*, H.I2...)
-- are kept in `bibleItems`. Since 0.47 C01 each is a runtime item
-- (Config/Items/Catalog047, still sourcePending: no live source to own it
-- yet) or a recorded seam (Config/ItemSeams047). The equipped slots stay
-- existing obtainable Config/Items gear of the region's tier or lower, by
-- role [DEFAULT] (0.47 autonomous design), so "Buy missing" keeps working.
--   Survey    = light armor + a sight / speed trinket + Swiftness draughts
--   Gathering = the biggest bag of the tier + a luck / speed trinket
--   Recovery  = sturdy armor + healing / plate scrolls
--   Research  = caster robe + mana trinket + Mana draughts

export type Template = {
	id: string,
	name: string,
	region: string,
	role: string,
	presetName: string, -- one of Expedition.PresetNames
	Armor: string?,
	Bag: string?,
	Trinket: string?,
	Consumables: { [string]: number },
	bibleItems: { string },
}

local list: { Template } = {
	-- Hollowmere (tier 1)
	{
		id = "GDE.Kit.H.1",
		name = "Hollowmere Survey Preset",
		region = "H",
		role = "Survey",
		presetName = "Explorer",
		Armor = "Armor_RunnersGarb",
		Trinket = "Trinket_CatsEyeRing",
		Consumables = { Draught_Swiftness = 2 },
		bibleItems = { "GDE.Item.HarborSignalChalk", "GDE.Utility.0012", "GDE.Utility.0016" },
	},
	{
		id = "GDE.Kit.H.2",
		name = "Hollowmere Gathering Preset",
		region = "H",
		role = "Gathering",
		presetName = "Treasure maps",
		Bag = "Bag_Satchel",
		Trinket = "Trinket_RabbitsFoot",
		Consumables = {},
		bibleItems = { "GDE.Item.FloodlineReedFiber", "GDE.Item.AmberBarleyHusk", "GDE.Item.MillstoneGrit" },
	},
	{
		id = "GDE.Kit.H.3",
		name = "Hollowmere Recovery Preset",
		region = "H",
		role = "Recovery",
		presetName = "Healer",
		Armor = "Armor_PaddedVest",
		Consumables = { Scroll_MinorHeal = 3, Scroll_MendPlate = 1 },
		bibleItems = { "GDE.Equipment.0048", "GDE.Equipment.0052", "GDE.Equipment.0056" },
	},
	{
		id = "GDE.Kit.H.4",
		name = "Hollowmere Research Preset",
		region = "H",
		role = "Research",
		presetName = "Explorer",
		Armor = "Armor_ApprenticeRobe",
		Trinket = "Trinket_FeatherCharm",
		Consumables = { Draught_Mana = 2 },
		bibleItems = { "GDE.Utility.0012", "GDE.Utility.0016", "H.I2" },
	},
	-- Silverport (tier 2)
	{
		id = "GDE.Kit.S.1",
		name = "Silverport Survey Preset",
		region = "S",
		role = "Survey",
		presetName = "Explorer",
		Armor = "Armor_ThiefsLeathers",
		Trinket = "Trinket_RunnersAnklet",
		Consumables = { Draught_Swiftness = 2 },
		bibleItems = { "GDE.Item.CargoInspectionLens", "GDE.Utility.0013", "GDE.Utility.0017" },
	},
	{
		id = "GDE.Kit.S.2",
		name = "Silverport Gathering Preset",
		region = "S",
		role = "Gathering",
		presetName = "Treasure maps",
		Bag = "Bag_Rucksack",
		Trinket = "Trinket_QuickFingers",
		Consumables = {},
		bibleItems = { "GDE.Item.BondingLacquer", "GDE.Item.CanalPearlSilt", "GDE.Item.TreasurySilverFilings" },
	},
	{
		id = "GDE.Kit.S.3",
		name = "Silverport Recovery Preset",
		region = "S",
		role = "Recovery",
		presetName = "Healer",
		Armor = "Armor_BattlemageCoat",
		Trinket = "Trinket_WardStone",
		Consumables = { Scroll_GreaterHeal = 2, Scroll_MendPlate = 1 },
		bibleItems = { "GDE.Equipment.0049", "GDE.Equipment.0053", "GDE.Equipment.0057" },
	},
	{
		id = "GDE.Kit.S.4",
		name = "Silverport Research Preset",
		region = "S",
		role = "Research",
		presetName = "Explorer",
		Armor = "Armor_FrostweaveRobe",
		Trinket = "Trinket_ManaPearl",
		Consumables = { Draught_Mana = 2 },
		bibleItems = { "GDE.Utility.0013", "GDE.Utility.0017", "S.I2" },
	},
	-- Moonspire (tier 3)
	{
		id = "GDE.Kit.M.1",
		name = "Moonspire Survey Preset",
		region = "M",
		role = "Survey",
		presetName = "Explorer",
		Armor = "Armor_NightshadeCloak",
		Trinket = "Trinket_GhostLantern",
		Consumables = { Draught_Swiftness = 2 },
		bibleItems = { "GDE.Item.ThermalWitnessStrip", "GDE.Utility.0014", "GDE.Utility.0018" },
	},
	{
		id = "GDE.Kit.M.2",
		name = "Moonspire Gathering Preset",
		region = "M",
		role = "Gathering",
		presetName = "Treasure maps",
		Bag = "Bag_Bottomless",
		Trinket = "Trinket_LuckyClover",
		Consumables = {},
		bibleItems = { "GDE.Item.QuietstackParchment", "GDE.Item.CryostaticSalt", "GDE.Item.GlacierStairMica" },
	},
	{
		id = "GDE.Kit.M.3",
		name = "Moonspire Recovery Preset",
		region = "M",
		role = "Recovery",
		presetName = "Healer",
		Armor = "Armor_WardensPlate",
		Trinket = "Trinket_WardStone",
		Consumables = { Scroll_GreaterHeal = 3, Scroll_MendPlate = 1 },
		bibleItems = { "GDE.Equipment.0050", "GDE.Equipment.0054", "GDE.Equipment.0058" },
	},
	{
		id = "GDE.Kit.M.4",
		name = "Moonspire Research Preset",
		region = "M",
		role = "Research",
		presetName = "Explorer",
		Armor = "Armor_ArchmageMantle",
		Trinket = "Trinket_ManaPearl",
		Consumables = { Draught_Mana = 3 },
		bibleItems = { "GDE.Utility.0014", "GDE.Utility.0018", "M.I2" },
	},
	-- The Astral Dominion (tier 4)
	{
		id = "GDE.Kit.A.1",
		name = "Astral Dominion Survey Preset",
		region = "A",
		role = "Survey",
		presetName = "Explorer",
		Armor = "Armor_ShadowmasterGarb",
		Trinket = "Trinket_GhostLantern",
		Consumables = { Draught_Swiftness = 2 },
		bibleItems = { "GDE.Item.AnchorAlignmentPlumb", "GDE.Utility.0015", "GDE.Utility.0019" },
	},
	{
		id = "GDE.Kit.A.2",
		name = "Astral Dominion Gathering Preset",
		region = "A",
		role = "Gathering",
		presetName = "Treasure maps",
		Bag = "Bag_DimensionalSatchel",
		Trinket = "Trinket_LuckyClover",
		Consumables = {},
		bibleItems = { "GDE.Item.ThresholdGlass", "GDE.Item.SuspendedGardenNectar", "GDE.Item.CausewayMirrorSliver" },
	},
	{
		id = "GDE.Kit.A.3",
		name = "Astral Dominion Recovery Preset",
		region = "A",
		role = "Recovery",
		presetName = "Healer",
		Armor = "Armor_PhoenixRaiment",
		Trinket = "Trinket_PhoenixCharm",
		Consumables = { Scroll_GreaterHeal = 3, Scroll_MendPlate = 2 },
		bibleItems = { "GDE.Equipment.0051", "GDE.Equipment.0055", "GDE.Equipment.0059" },
	},
	{
		id = "GDE.Kit.A.4",
		name = "Astral Dominion Research Preset",
		region = "A",
		role = "Research",
		presetName = "Explorer",
		Armor = "Armor_CelestialRobe",
		Trinket = "Trinket_CollectorsMonocle",
		Consumables = { Draught_Mana = 3 },
		bibleItems = { "GDE.Utility.0015", "GDE.Utility.0019", "A.I2" },
	},
}

local byId: { [string]: Template } = {}
for _, template in list do
	assert(byId[template.id] == nil, `duplicate kit template {template.id}`)
	table.freeze(template.Consumables)
	table.freeze(template.bibleItems)
	byId[template.id] = table.freeze(template)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
})
