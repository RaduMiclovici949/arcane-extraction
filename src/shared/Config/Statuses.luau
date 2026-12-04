--!strict
-- Status effects (UPDATE_0.2 WP1). StatusService owns them; this is the data.
--
--   negative : a debuff (Dispel cleanses your own)
--   buff     : a buff (Dispel strips other people's)
--   speed    : walk speed multiplier while active; "magnitude" = use the
--              applied magnitude (Slow 0.5 = half speed, Haste 1.3 = +30%)
--   noCast / noLoot / noJump / noMoveSpells : what the status blocks
--   invulnerable : takes no damage (Frozen Tomb)
--   damageTaken  : "magnitude" = take (1 + magnitude) x damage (Frailty)
--   dps / hps    : "magnitude" = damage / healing per second (Burn, Regen)
--   healTaken    : healing multiplier while active (Burn: 0.5)
--   breakOnCast / breakOnHit : ends early when you cast / take damage
--   hiddenFromGuards : guards ignore you (Vanish, Glamour)
--   scale : character scale while active (Frog, Cat Form)
--   element : element tag for combos (Frost slows/roots = "frozen")
-- Element tags also come from the spell that applied the status.

export type StatusDef = {
	negative: boolean?,
	buff: boolean?,
	speed: (number | "magnitude")?,
	noCast: boolean?,
	noLoot: boolean?,
	noJump: boolean?,
	noMoveSpells: boolean?,
	invulnerable: boolean?,
	damageTaken: "magnitude"?,
	dps: "magnitude"?,
	hps: "magnitude"?,
	healTaken: number?,
	breakOnCast: boolean?,
	breakOnHit: boolean?,
	hiddenFromGuards: boolean?,
	scale: number?,
	element: string?,
	stacking: ("Strongest" | "Refresh")?, -- default Refresh: newest replaces
	hardCC: boolean?, -- 0.46 M5.10: diminishing returns + brief immunity (Config/CombatFeel.HardCC)
	interrupts: boolean?, -- 0.46 M5.8: applying it interrupts casts and channels
	-- 0.47A marks: a caster-specific debuff another spell cashes in. The
	-- applier's next direct hit of `consumedBy.element` removes it for
	-- `bonus` extra damage (Coalbrand, Radiance). Clients show who marked.
	mark: boolean?,
	consumedBy: { element: string, bonus: number }?,
}

local Statuses: { [string]: StatusDef } = {
	-- Debuffs
	Slow = { negative = true, speed = "magnitude", stacking = "Strongest" },
	Root = { negative = true, speed = 0, noJump = true, noMoveSpells = true, hardCC = true, interrupts = true },
	Burn = { negative = true, dps = "magnitude", healTaken = 0.5, element = "Fire" },
	Frog = {
		negative = true,
		noCast = true,
		noLoot = true,
		speed = 0.6,
		scale = 0.45,
		hardCC = true,
		interrupts = true,
	},
	-- 0.3 completion: downed (DownedService). Crawl, no casting or looting.
	Downed = { negative = true, noCast = true, noLoot = true, speed = 0.25, noJump = true, noMoveSpells = true },
	Silence = { negative = true, noCast = true, hardCC = true, interrupts = true },
	Mark = { negative = true },
	Frailty = { negative = true, damageTaken = "magnitude" },
	Revealed = { negative = true },

	-- Buffs
	Invisible = { buff = true, breakOnCast = true, breakOnHit = true, hiddenFromGuards = true },
	Glamour = { buff = true, breakOnCast = true, hiddenFromGuards = true },
	CatForm = { buff = true, speed = 1.6, noCast = true, noLoot = true, scale = 0.45 },
	Invulnerable = { invulnerable = true, noCast = true, noLoot = true, speed = 0, noJump = true, noMoveSpells = true },
	FeatherFall = { buff = true },
	NightEyes = { buff = true },
	Regen = { buff = true, hps = "magnitude" },
	Reflect = { buff = true },
	Haste = { buff = true, speed = "magnitude" },
	-- 0.47 E closure (Config/FieldKit047): Warmth Elixir wards; magnitude =
	-- the share of natural hazard damage of that class they stop
	ColdWard = { buff = true },
	WeatherWard = { buff = true },
	-- 0.47 F crafted Warmth Elixirs: one exact natural hazard each (Config/FieldKit047)
	TidalColdWard = { buff = true },
	CoastalColdWard = { buff = true },
	AstralPressureWard = { buff = true },
	RockfallWard = { buff = true },
	FloodWard = { buff = true },
	MillFloodWard = { buff = true },
	AstralLightWard = { buff = true },

	-- 0.46 WP16 movement and casting (neither buff nor debuff: Dispel leaves them)
	Sprint = { speed = "magnitude" }, -- M5.5 (MovementService)
	Crouch = { speed = "magnitude" }, -- M5.5
	Dodge = { invulnerable = true }, -- M5.5 brief i-frames while rolling
	WindUp = { speed = "magnitude" }, -- M5.3 powerful spells slow their caster
	Mending = { hps = "magnitude" }, -- M5.13 heal scroll over time (moving allowed)
	CurseWeight = { speed = "magnitude" }, -- GC.D.13 carrying the Cursed Idol (CurseService)

	-- 0.47A spell mechanics
	Coalbrand = { negative = true, mark = true, consumedBy = { element = "Fire", bonus = 9 } },
	Radiance = { negative = true, mark = true, consumedBy = { element = "Light", bonus = 8 } },
	Slipstream = { buff = true, speed = "magnitude", breakOnCast = true }, -- ends when you cast
	Focus = { speed = "magnitude" }, -- slowed while channeling a beam
	Braced = { speed = "magnitude" }, -- heavy wards slow their wearer
	Halo = { buff = true }, -- Searing Halo retaliation window (Spells/Reactive)
	Exchange = { buff = true }, -- Spectral Exchange window (Spells/Reactive)

	-- 0.47 E closure (FA-0.47-06): boss piece trait telegraphs (BossGearService).
	-- Omen: the next hit of a Third Ring tolls (a caster mark, shown to all).
	-- Echo: a Mourner's Echo is pending on the wearer (neither buff nor
	-- debuff, so no cleanse removes the deferred damage).
	Omen = { negative = true, mark = true },
	Echo = {},
}

for _, def in Statuses do
	table.freeze(def)
end

return table.freeze(Statuses)
