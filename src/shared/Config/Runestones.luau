--!strict
-- 0.47 C02 (GDE.Runestone.*): runestone sockets. Each runestone is an item
-- (kind "Runestone", templates in Config/Items/Runestones) that can be set
-- into the ONE socket of an eligible wand, armor or trinket of the SAME tier
-- (so a socket never lifts an item above its region's admission tier).
-- The socketed runestone id is saved on the gear instance itself (`rs`), so
-- it travels with the item (stash, equipped, bag, trade, death) like an
-- enhancement level. Its modifier joins the gear stat pipeline
-- (GearService -> Util/Modifiers, capped by Config/StatCaps) and every
-- socket adds ScorePerSocket to the gear score (Util/GearScore), which
-- QueueService / admission read live. Removing a runestone destroys it (no
-- refund, no duplicated reagent). RunestoneService owns both operations;
-- InventoryService:Transact makes each one all or nothing.
--
-- Families (bible modifier -> runtime stat; stats are Config/GearStats ids):
--   Focus : mana_cost_reduction_pp 2 -> manaCost x0.98 (Mult)
--   Reach : damage_pct 2              -> damageBonus +0.02 (Add; shared damage cap)
--   Ward  : health_flat 3             -> maxHealthPct +0.03 (= +3 HP of the 100 base; cap 0.20)
--   Flow  : cooldown_reduction_pp 2   -> cooldown x0.98 (Mult)
-- Same modifier at every tier (bible); a runestone fits only gear of its
-- own tier, so tiers differ by where the gear can be used and by the fee.
--
-- Reagents: the bible's GDE.Material.0046-0061 socket reagents are not in
-- the runtime catalogue yet (OPEN seam, Chapter C01 items / F crafting).
-- Until they land, a runestone is crafted at the Workshop from the existing
-- materials below. [DEFAULT] (0.47 autonomous design)

export type Family = "Focus" | "Reach" | "Ward" | "Flow"
export type Profile = {
	id: string, -- item template id (bible id kept as the runtime id)
	displayName: string,
	region: string, -- Config/Regions id (H/S/M/A)
	tier: number,
	family: Family,
	stat: string, -- Config/GearStats id
	value: number, -- the modifier (Mult stats: the factor; Add stats: the amount)
	slots: { [string]: boolean }, -- gear kinds it fits
	fee: number, -- gold to set it into a socket (bible fee_candidate)
	reagent: string, -- bible reagent item id (not in the runtime yet: OPEN seam)
	materials: { [string]: number }, -- Workshop recipe inputs (Config/Crafting materials)
}

local FAMILY: { [Family]: { stat: string, value: number, slots: { string } } } = {
	Focus = { stat = "manaCost", value = 0.98, slots = { "Wand", "Trinket" } },
	Reach = { stat = "damageBonus", value = 0.02, slots = { "Wand", "Trinket" } },
	Ward = { stat = "maxHealthPct", value = 0.03, slots = { "Wand", "Armor", "Trinket" } },
	Flow = { stat = "cooldown", value = 0.98, slots = { "Wand", "Trinket" } },
}

-- Recipe inputs per tier [DEFAULT] (0.47 autonomous design): Gem + Essence,
-- doubling with the tier like the other Workshop recipes.
local MATERIALS: { { [string]: number } } = {
	{ Gem = 1, Essence = 2 },
	{ Gem = 2, Essence = 4 },
	{ Gem = 4, Essence = 8 },
	{ Gem = 8, Essence = 16 },
}

local rows: { { any } } = {
	-- id, name, region, tier, family, fee, reagent
	{ "GDE.Runestone.H.1", "Barleywake Focus Runestone", "H", 1, "Focus", 50, "GDE.Material.0046" },
	{ "GDE.Runestone.H.2", "Reedwheel Reach Runestone", "H", 1, "Reach", 50, "GDE.Material.0050" },
	{ "GDE.Runestone.H.3", "Saltwake Ward Runestone", "H", 1, "Ward", 50, "GDE.Material.0054" },
	{ "GDE.Runestone.H.4", "Lamplark Flow Runestone", "H", 1, "Flow", 50, "GDE.Material.0058" },
	{ "GDE.Runestone.S.1", "Bondwake Focus Runestone", "S", 2, "Focus", 100, "GDE.Material.0047" },
	{ "GDE.Runestone.S.2", "Mintward Reach Runestone", "S", 2, "Reach", 100, "GDE.Material.0051" },
	{ "GDE.Runestone.S.3", "Bridgegleam Ward Runestone", "S", 2, "Ward", 100, "GDE.Material.0055" },
	{ "GDE.Runestone.S.4", "Giltbloom Flow Runestone", "S", 2, "Flow", 100, "GDE.Material.0059" },
	{ "GDE.Runestone.M.1", "Frostglass Focus Runestone", "M", 3, "Focus", 150, "GDE.Material.0048" },
	{ "GDE.Runestone.M.2", "Stairfrost Reach Runestone", "M", 3, "Reach", 150, "GDE.Material.0052" },
	{ "GDE.Runestone.M.3", "Starwatch Ward Runestone", "M", 3, "Ward", 150, "GDE.Material.0056" },
	{ "GDE.Runestone.M.4", "Cloisterink Flow Runestone", "M", 3, "Flow", 150, "GDE.Material.0060" },
	{ "GDE.Runestone.A.1", "Starbloom Focus Runestone", "A", 4, "Focus", 200, "GDE.Material.0049" },
	{ "GDE.Runestone.A.2", "Mirrorway Reach Runestone", "A", 4, "Reach", 200, "GDE.Material.0053" },
	{ "GDE.Runestone.A.3", "Anchorforge Ward Runestone", "A", 4, "Ward", 200, "GDE.Material.0057" },
	{ "GDE.Runestone.A.4", "Crownwalk Flow Runestone", "A", 4, "Flow", 200, "GDE.Material.0061" },
}

local list: { Profile } = {}
local byId: { [string]: Profile } = {}
for _, row in rows do
	local family = FAMILY[row[5] :: Family]
	assert(family, `Runestone {row[1]}: unknown family`)
	local slots: { [string]: boolean } = {}
	for _, kind in family.slots do
		slots[kind] = true
	end
	local profile: Profile = {
		id = row[1],
		displayName = row[2],
		region = row[3],
		tier = row[4],
		family = row[5],
		stat = family.stat,
		value = family.value,
		slots = table.freeze(slots),
		fee = row[6],
		reagent = row[7],
		materials = table.freeze(table.clone(MATERIALS[row[4]])),
	}
	assert(not byId[profile.id], `Duplicate runestone {profile.id}`)
	byId[profile.id] = table.freeze(profile)
	table.insert(list, byId[profile.id])
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	-- gear score added by each socketed runestone [DEFAULT] (0.47 autonomous
	-- design): conservative, so socketing can only move a wizard UP brackets
	ScorePerSocket = 1,
	-- gear kinds that have a socket
	SocketKinds = table.freeze({ Wand = true, Armor = true, Trinket = true }),
	-- the instance field that holds the socketed runestone id
	Field = "rs",
})
