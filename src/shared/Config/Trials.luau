--!strict
-- Practice Yard trials (0.46 GC.E.4), next to the training dummies. Data only.
--   Course     : fly / run through Rings checkpoints in order (broom allowed)
--   SpellTrial : hit every target with spells before the time runs out
-- Practice only: no XP, gold, mastery or items. The server times each run;
-- the best time is kept for the session and shown to the player. [DEFAULT]
-- layout and limits (0.46 autonomous design).

return table.freeze({
	Course = table.freeze({
		Rings = 8,
		Radius = 45, -- ring circle around the yard's first dummy stand
		RingSize = 10,
		Heights = table.freeze({ 6, 14, 22, 30, 22, 14, 6, 10 }),
		TimeLimit = 120,
	}),
	SpellTrial = table.freeze({
		Targets = 6,
		Radius = 30,
		TargetHealth = 1,
		TimeLimit = 60,
	}),
	StartRange = 40, -- studs from a dummy stand to start a trial
})
