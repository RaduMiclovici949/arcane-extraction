--!strict
-- Light spells (CONTENT_T1 §1 #49-50). Field meanings: Config/Spells (init).

local Types = require(script.Parent.Types)

local spells: { Types.SpellDef } = {
	{
		id = "RadiantBeam",
		displayName = "Radiant Beam",
		kind = "Beam",
		element = "Light",
		tier = 3,
		source = "Research",
		manaCost = 15, -- per second
		cooldown = 1,
		description = "Hold: 40-stud beam, 22 damage per second. Double vs guards.",
		color = Color3.fromRGB(255, 250, 200),
		range = 40,
		width = 2.5,
		damage = 22, -- per second
		vsNpcMultiplier = 2,
	},
	{
		id = "Sanctuary",
		displayName = "Sanctuary",
		kind = "Zone",
		element = "Light",
		tier = 4,
		source = "Loot",
		manaCost = 70,
		cooldown = 45,
		description = "8-stud dome for 4s that blocks all projectiles both ways.",
		color = Color3.fromRGB(255, 240, 170),
		center = "Self",
		radius = 8,
		duration = 4,
		blocksProjectiles = true,
	},
}

return spells
