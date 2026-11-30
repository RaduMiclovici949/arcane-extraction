--!strict
-- Living world (Update 0.3 WP4, GAMEPLAY_CONTRACTS D). Candidate values.
-- Read by Util/WorldClock, Util/EventScheduler and WorldService.

return table.freeze({
	Version = 1,

	-- One in-game day = DayLengthMinutes real minutes. Day starts at 06:00.
	DayLengthMinutes = 24,

	-- Weather is cosmetic + information only: it never changes damage.
	Weather = table.freeze({
		{ id = "Clear", weight = 50 },
		{ id = "Overcast", weight = 20 },
		{ id = "Rain", weight = 15 },
		{ id = "Fog", weight = 10 },
		{ id = "Storm", weight = 5 },
	}),
	WeatherMinutes = table.freeze({ min = 10, max = 20 }),

	-- Event scheduler (approved candidate cadence)
	MinorEveryMinutes = table.freeze({ min = 8, max = 15 }),
	MajorEveryMinutes = table.freeze({ min = 25, max = 45 }),
	MaxConcurrentMajor = 1,

	-- F04 recurring eclipse (A.eclipse): every CycleMinutes, open for
	-- WindowMinutes. Cadence is provisional (not final); the window id is
	-- floor(start / cycle) so receipts can key on it.
	Eclipse = table.freeze({ CycleMinutes = 180, WindowMinutes = 15, OffsetMinutes = 30 }),
})
