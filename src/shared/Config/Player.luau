--!strict
-- Player-wide tuning values.

return table.freeze({
	MaxMana = 100,
	ManaRegenPerSecond = 8,
	BaseWalkSpeed = 16,
	MaxCastsPerSecond = 6, -- hard rate limit, well above any legit cooldown

	SpellSlots = 2, -- number of spell slots on the hotbar

	-- What an EMPTY equipment slot gives you: nothing (DESIGN §6). No spell,
	-- no bag space, no armor. Claim the free starter kit in the Tavern.
	Unarmed = table.freeze({
		BagSlots = 0,
		ArmorHealth = 0,
	}),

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
