--!strict
-- Single source of truth for spell stats. Server uses it for authority,
-- client uses it for prediction/UI. Balance changes happen ONLY here.

export type SpellDef = {
	id: string,
	displayName: string,
	manaCost: number,
	cooldown: number, -- seconds
	speed: number, -- studs/second
	range: number, -- max travel distance in studs
	damage: number,
	radius: number, -- projectile hit radius
	color: Color3,
	slow: { multiplier: number, duration: number }?,
}

local Spells: { [string]: SpellDef } = {
	Fireball = {
		id = "Fireball",
		displayName = "Fireball",
		manaCost = 20,
		cooldown = 0.8,
		speed = 90,
		range = 220,
		damage = 25,
		radius = 1.5,
		color = Color3.fromRGB(255, 120, 30),
	},
	FrostBolt = {
		id = "FrostBolt",
		displayName = "Frost Bolt",
		manaCost = 15,
		cooldown = 1.2,
		speed = 120,
		range = 260,
		damage = 15,
		radius = 1,
		color = Color3.fromRGB(120, 200, 255),
		slow = { multiplier = 0.5, duration = 2 },
	},
}

return table.freeze(Spells)
