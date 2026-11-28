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
	-- Unlocked through research (Config/Research) [DEFAULT stats]
	ArcaneMissile = {
		id = "ArcaneMissile",
		displayName = "Arcane Missile",
		manaCost = 10,
		cooldown = 0.45,
		speed = 160,
		range = 240,
		damage = 12,
		radius = 0.8,
		color = Color3.fromRGB(200, 120, 255),
	},
	Thunderbolt = {
		id = "Thunderbolt",
		displayName = "Thunderbolt",
		manaCost = 35,
		cooldown = 2.5,
		speed = 200,
		range = 300,
		damage = 45,
		radius = 1.2,
		color = Color3.fromRGB(255, 240, 120),
	},
}

return table.freeze(Spells)
