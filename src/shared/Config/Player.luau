--!strict
-- Player-wide tuning values.

return table.freeze({
	MaxMana = 100,
	ManaRegenPerSecond = 8,
	BaseWalkSpeed = 16,
	MaxCastsPerSecond = 6, -- hard rate limit, well above any legit cooldown

	-- Spell slots: everyone has BaseSpellSlots; research unlocks more, up to
	-- MaxSpellSlots (Config/Research `unlocksSpellSlots`, Util/SpellSlots).
	BaseSpellSlots = 2,
	MaxSpellSlots = 4,

	-- Carry slots everyone has, bag or not. A bag adds its bagSlots on top.
	BaseCarrySlots = 4, -- [DEFAULT]

	-- Armor plates (DESIGN §6): each plate absorbs this much damage before
	-- health. An armor item gives `plates` of them (one per tier).
	PlateHealth = 25,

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
	FreeClaims = table.freeze({
		StarterKit = table.freeze({
			displayName = "Starter kit",
			cooldown = 0,
			onlyEmptySlots = true,
			items = table.freeze({
				table.freeze({ templateId = "Spell_Fireball", equipKind = "Spell", equipIndex = 1 }),
				table.freeze({ templateId = "Armor_ApprenticeRobe", equipKind = "Armor" }),
				table.freeze({ templateId = "Bag_Pouch", equipKind = "Bag" }),
			}),
		}),
		FrostBolt = table.freeze({
			displayName = "Frost Bolt",
			cooldown = 30 * 60,
			onlyEmptySlots = false,
			items = table.freeze({
				table.freeze({ templateId = "Spell_FrostBolt", equipKind = "Spell" }),
			}),
		}),
	}),
	ClaimOrder = table.freeze({ "StarterKit", "FrostBolt" }), -- display order in the Tavern

	-- Claimed automatically once, the first time a player ever joins.
	NewPlayerClaims = table.freeze({ "StarterKit", "FrostBolt" }),
})
