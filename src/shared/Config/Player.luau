--!strict
-- Player-wide tuning values.

-- One item of a free claim: where it goes (equipIndex only for spells; nil =
-- first empty spell slot).
export type ClaimGrant = { templateId: string, equipKind: "Spell" | "Armor" | "Bag", equipIndex: number? }
-- lessonOnly / flag (0.48 WP01): granted only by its lesson
-- (InventoryService:GrantLessonClaim), never through RequestClaim, and only
-- while `flag` is on; not listed in ClaimOrder.
export type FreeClaim = {
	displayName: string,
	cooldown: number,
	onlyEmptySlots: boolean,
	items: { ClaimGrant },
	lessonOnly: boolean?,
	flag: string?,
}

local freeClaims: { [string]: FreeClaim } = {
	StarterKit = {
		displayName = "Starter kit",
		cooldown = 0,
		onlyEmptySlots = true,
		items = {
			{ templateId = "Spell_Fireball", equipKind = "Spell", equipIndex = 1 },
			{ templateId = "Armor_ApprenticeRobe", equipKind = "Armor" },
			{ templateId = "Bag_Pouch", equipKind = "Bag" },
		},
	},
	FrostBolt = {
		displayName = "Frost Bolt",
		cooldown = 30 * 60,
		onlyEmptySlots = false,
		items = {
			{ templateId = "Spell_FrostBolt", equipKind = "Spell" },
		},
	},
	-- 0.48 WP01 (ED-0.48-07, FE11): the Ward lesson's bound introductory
	-- Arcane Ward (first empty spell slot, else the stash). Bound like every
	-- claim: never sold, 0 gear score, lost on death. Cooldown as Frost Bolt
	-- [DEFAULT] (0.48 autonomous design).
	WardLesson = {
		displayName = "Arcane Ward",
		cooldown = 30 * 60,
		onlyEmptySlots = false,
		lessonOnly = true,
		flag = "Prologue048",
		items = {
			{ templateId = "Spell_ArcaneWard", equipKind = "Spell" },
		},
	},
}

return table.freeze({
	MaxHealth = 100, -- 0.3 WP2: base before identity maxHealthPct (Roblox default)
	MaxMana = 100,
	ManaRegenPerSecond = 8,
	BaseWalkSpeed = 16,
	MaxCastsPerSecond = 6, -- hard rate limit, well above any legit cooldown

	-- Spell slots: everyone has BaseSpellSlots; research unlocks more, up to
	-- MaxSpellSlots (Config/Research `unlocksSpellSlots`, Util/SpellSlots).
	BaseSpellSlots = 2,
	MaxSpellSlots = 6, -- 0.3: 4 ordinary (research) + up to 2 paid entitlement slots

	-- Carry slots everyone has, bag or not. A bag adds its bagSlots on top.
	BaseCarrySlots = 4, -- [DEFAULT]

	-- Armor plates (DESIGN §6): each plate absorbs this much damage before
	-- health. An armor item gives `plates` of them (one per tier).
	PlateHealth = 25,

	-- Fall damage in maps (FallDamageService) [DEFAULT]: falls up to safeHeight
	-- studs are free, then perStud damage per stud. Feather Charm and Feather
	-- Fall prevent it; riding a broom isn't falling.
	FallDamage = table.freeze({ safeHeight = 24, perStud = 2 }),

	-- An EMPTY spell or armor slot gives nothing (no spell, no plates).
	-- Claim the free starter kit in the Tavern.

	-- Free claims in the Tavern (DESIGN §6). Every claimed item is BOUND
	-- (item.bound = true): usable and lost on death like normal gear, but it
	-- can never be sold and counts 0 toward gear score. That's what keeps
	-- free, repeatable gear from becoming an infinite money glitch.
	--
	--   cooldown       : seconds between claims (0 = any time)
	--   onlyEmptySlots : items whose slot is taken are skipped (no stockpiling)
	--   items          : equipKind/equipIndex = where it goes. A Spell without
	--                    equipIndex goes to the first empty spell slot. If the
	--                    slot is taken (and onlyEmptySlots is false) it goes
	--                    to the stash instead.
	FreeClaims = table.freeze(freeClaims),
	ClaimOrder = table.freeze({ "StarterKit", "FrostBolt" }), -- display order in the Tavern

	-- Claimed automatically once, the first time a player ever joins.
	NewPlayerClaims = table.freeze({ "StarterKit", "FrostBolt" }),
})
