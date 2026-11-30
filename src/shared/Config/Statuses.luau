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
}

local Statuses: { [string]: StatusDef } = {
	-- Debuffs
	Slow = { negative = true, speed = "magnitude", stacking = "Strongest" },
	Root = { negative = true, speed = 0, noJump = true, noMoveSpells = true },
	Burn = { negative = true, dps = "magnitude", healTaken = 0.5, element = "Fire" },
	Frog = { negative = true, noCast = true, noLoot = true, speed = 0.6, scale = 0.45 },
	-- 0.3 completion: downed (DownedService). Crawl, no casting or looting.
	Downed = { negative = true, noCast = true, noLoot = true, speed = 0.25, noJump = true, noMoveSpells = true },
	Silence = { negative = true, noCast = true },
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
}

for _, def in Statuses do
	table.freeze(def)
end

return table.freeze(Statuses)
