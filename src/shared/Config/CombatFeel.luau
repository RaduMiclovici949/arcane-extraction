--!strict
-- 0.46 WP16 combat feel (M5.3, M5.5, M5.8, M5.10, M5.12, M5.13, M5.15).
-- Every number here is [DEFAULT] (autonomous design, FD46 delegated
-- authority); balance passes change data only.

return table.freeze({
	-- M5.5 movement (candidate walk / sprint / crouch 16 / 23 / 9 studs/s)
	Movement = table.freeze({
		Walk = 16,
		Sprint = 23, -- unlimited (no stamina)
		Crouch = 9,
		DodgeStuds = 8,
		DodgeSeconds = 0.2, -- travel time = brief invulnerability
		DodgeCooldown = 3,
	}),
	-- M5.3 wind-up for powerful spells: casters slow to `Slow` while the
	-- spell winds up; an interrupt (heavy hit, interrupt spell, hard CC)
	-- cancels it and nothing is spent. Basic spells (tier 1-2) are instant;
	-- defensive / movement kinds never wind up.
	WindUp = table.freeze({
		ByTier = table.freeze({ [3] = 0.35, [4] = 0.6 } :: { [number]: number }),
		Slow = 0.35,
		InstantKinds = table.freeze({
			Shield = true,
			Dash = true,
			Teleport = true,
			Self = true,
			Beam = true,
			Police = true,
			SingleUse = true,
		} :: { [string]: boolean }),
	}),
	-- M5.8 only heavy hits (or interrupt-tagged effects) break casts/channels
	HeavyHit = table.freeze({ Flat = 20, MaxHealthShare = 0.15 }),
	-- M5.10 hard crowd control diminishing returns (per target)
	HardCC = table.freeze({
		Window = 15, -- seconds a hit counts toward the next one
		Factors = table.freeze({ 1, 0.5, 0.25 }), -- 1st, 2nd, 3rd application
		Immunity = 4, -- seconds immune after the last factor
	}),
	-- M5.13 heal scrolls heal over this many seconds while you move
	HealOverTimeSeconds = 6,
	-- M10.10 boss health by region tier (solo base; EncounterRules.scale adds
	-- the group difficulty on top as more players take part)
	BossTierHealth = table.freeze({ 1, 1.25, 1.6, 2 }),
	-- M5.15 weak wand strike when out of mana
	Melee = table.freeze({
		ManaBelow = 10,
		Range = 7,
		Damage = 8, -- with a wand equipped
		UnarmedDamage = 4,
		Cooldown = 1,
	}),
})
