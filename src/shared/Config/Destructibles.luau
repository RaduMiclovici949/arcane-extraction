--!strict
-- Destructible objects (0.46 M10.14, M5.16). Data only. DestructibleService
-- gives each a server-owned health; spells damage it like a creature (no crime
-- by itself, no kill credit). At 0 health:
--   Crate / Barrel (layout props with these names, and props tagged
--     "Destructible"): breaks, drops nothing, comes back after `respawn` s.
--   Door / Window of a building: smashing it is breaking in, through the
--     normal BreakInService rules (crime confirmation for a Ghost, police may
--     not): if the break-in is refused nothing breaks and health is restored.
--     It comes back when the building relocks.
-- [DEFAULT] values (0.46 autonomous design).

return table.freeze({
	Props = table.freeze({
		Crate = table.freeze({ health = 60, respawn = 120 }),
		Barrel = table.freeze({ health = 45, respawn = 120 }),
	} :: { [string]: { health: number, respawn: number } }),
	-- Crates placed beside this many townsfolk waypoints (outdoor road spots)
	Scatter = table.freeze({ kind = "Crate", every = 3, offset = 6 }),
	Door = table.freeze({ health = 150 }),
	Window = table.freeze({ health = 40 }),
})
