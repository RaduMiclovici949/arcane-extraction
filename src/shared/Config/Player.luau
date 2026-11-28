--!strict
-- Player-wide tuning values.

return table.freeze({
	MaxMana = 100,
	ManaRegenPerSecond = 8,
	BaseWalkSpeed = 16,
	MaxCastsPerSecond = 6, -- hard rate limit, well above any legit cooldown

	SpellSlots = 2, -- number of spell slots on the hotbar

	-- Free starter kit (DESIGN §6). Never stored as items, never lost: used
	-- whenever the matching equipment slot is empty.
	Starter = table.freeze({
		Spells = table.freeze({ "Fireball" }), -- by slot; missing slots stay empty
		BagSlots = 6,
		ArmorHealth = 0,
	}),

	-- Real items every new player receives once (they CAN be lost on death).
	-- equipKind/equipIndex puts it straight into that slot.
	-- These are created BOUND (item.bound = true): they can never be sold, so
	-- free starting gear can't be turned into gold.
	NewPlayerItems = table.freeze({
		table.freeze({ templateId = "Spell_FrostBolt", equipKind = "Spell", equipIndex = 2 }),
	}),
})
