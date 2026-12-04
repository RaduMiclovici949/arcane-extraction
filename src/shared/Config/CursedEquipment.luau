--!strict
-- 0.47 C02 (GDE.Curse.*): cursed EQUIPMENT, the gear counterpart of the
-- 0.46 cursed valuables (Config/Items `curse`, CurseService). A cursed
-- wand / armor / trinket carries one disclosed penalty while EQUIPPED; it
-- is never silent:
--   * the penalty text shows in item info and the equip preview
--     (Util/CurseRules.text / equipmentText), and
--   * the first equip of each cursed item in a session is refused with the
--     disclosure; equipping it again accepts it (CursedGearService).
-- Unequipping is always allowed (no sticky curse). Purification is lawful
-- and keeps the same UID: it sets the existing instance field `cleansed`
-- (like cleansing a cursed valuable). No new rolls, no extra power: the
-- penalty simply stops. Gear score is unchanged (it never counted the curse)
-- and is recomputed on the next equip / admission check as always.
--
-- Keyed by the bible item ids (GDE.Equipment.*). Those templates come with
-- the Chapter C01 item catalogue; an entry whose template is not in
-- Config/Items yet is inert (OPEN seam, owner C01 items). ConfigCheck
-- refuses an entry whose template exists but is not a wand / armor / trinket.
--
-- Penalty mapping (bible -> Config/GearStats):
--   mana_flat -8        -> maxMana -8 (Add)
--   ground_speed_pct -3 -> walkSpeed x0.97 (Mult; groundSpeed is floored at 0)
--   mana_cost_pct 8     -> manaCost x1.08 (Mult)
-- Purification: bible station Cauldron; its reagents (GDE.Item.* /
-- GDE.Material.*) are not in the runtime yet, so it costs existing
-- materials (3 Essence + 3 Bone) and the bible gold fee. "Restoration
-- mastery 3" does not exist yet (OPEN seam, Chapter F): the Tavern counts as
-- the public specialist; at home it needs a Cauldron Hut. [DEFAULT] (0.47
-- autonomous design)

export type Penalty = { kind: "ManaFlat" | "Slow" | "ManaCost", stat: string, value: number, amount: number }
export type Entry = {
	id: string, -- bible curse id
	itemId: string, -- item template id
	penalty: Penalty,
	purify: { gold: number, materials: { [string]: number }, reagent: string },
}

local PENALTY: { [string]: Penalty } = {
	ManaFlat = { kind = "ManaFlat", stat = "maxMana", value = -8, amount = 8 },
	Slow = { kind = "Slow", stat = "walkSpeed", value = 0.97, amount = 3 },
	ManaCost = { kind = "ManaCost", stat = "manaCost", value = 1.08, amount = 8 },
}

local rows: { { any } } = {
	-- item, penalty, gold fee, bible reagent
	{ "GDE.Equipment.0061", "ManaFlat", 400, "GDE.Item.TreasurySilverFilings" },
	{ "GDE.Equipment.0074", "ManaFlat", 600, "GDE.Item.ArchiveNullInk" },
	{ "GDE.Equipment.0087", "Slow", 800, "GDE.Item.LastAnchorageVoidglass" },
	{ "GDE.Equipment.0113", "Slow", 400, "GDE.Item.LowwaterLumenMoss" },
	{ "GDE.Equipment.0126", "ManaCost", 600, "GDE.Item.SnowlineRelayCeramic" },
	{ "GDE.Equipment.0139", "ManaCost", 800, "GDE.Item.SuspendedGardenNectar" },
	{ "GDE.Equipment.0165", "ManaCost", 400, "GDE.Item.BreakwaterStormOre" },
	{ "GDE.Equipment.0191", "ManaFlat", 800, "GDE.Material.0061" },
	{ "GDE.Equipment.0217", "ManaFlat", 400, "GDE.Material.0047" },
	{ "GDE.Equipment.0230", "ManaFlat", 600, "GDE.Material.0060" },
	{ "GDE.Equipment.0243", "Slow", 800, "GDE.Material.0073" },
	{ "GDE.Equipment.0269", "ManaFlat", 400, "GDE.Material.0059" },
	{ "GDE.Equipment.0282", "Slow", 600, "GDE.Item.ScreeStarshard" },
	{ "GDE.Equipment.0295", "ManaCost", 800, "GDE.Material.0045" },
	{ "GDE.Equipment.0321", "ManaCost", 400, "GDE.Item.DryDockAnchorScale" },
	{ "GDE.Equipment.0334", "ManaCost", 600, "GDE.Item.QuietstackParchment" },
	{ "GDE.Equipment.0347", "ManaFlat", 800, "GDE.Item.AnchorFoundrySlag" },
}

local PURIFY_MATERIALS = table.freeze({ Essence = 3, Bone = 3 })

local byItem: { [string]: Entry } = {}
local list: { Entry } = {}
for _, row in rows do
	local penalty = PENALTY[row[2]]
	assert(penalty, `Cursed equipment {row[1]}: unknown penalty`)
	assert(not byItem[row[1]], `Duplicate cursed equipment {row[1]}`)
	local entry: Entry = {
		id = `GDE.Curse.{row[1]}`,
		itemId = row[1],
		penalty = penalty,
		purify = table.freeze({ gold = row[3], materials = PURIFY_MATERIALS, reagent = row[4] }),
	}
	byItem[entry.itemId] = table.freeze(entry)
	table.insert(list, byItem[entry.itemId])
end
for _, penalty in PENALTY do
	table.freeze(penalty)
end

return table.freeze({
	List = table.freeze(list),
	ByItem = table.freeze(byItem),
	-- Strings key per penalty kind ({amount} placeholder)
	TextKey = table.freeze({
		ManaFlat = "CursedGear.Penalty.ManaFlat",
		Slow = "CursedGear.Penalty.Slow",
		ManaCost = "CursedGear.Penalty.ManaCost",
	}),
})
