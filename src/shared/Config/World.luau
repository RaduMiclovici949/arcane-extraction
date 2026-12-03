--!strict
-- Living world (Update 0.3 WP4, GAMEPLAY_CONTRACTS D). Candidate values.
-- Read by Util/WorldClock, Util/EventScheduler and WorldService.

return table.freeze({
	Version = 1,

	-- 0.46 M10.1: one in-game day = 20 real minutes: daytime 06:00-18:00 lasts
	-- DayMinutes, night 18:00-06:00 lasts NightMinutes. Time 0 = 06:00.
	DayLengthMinutes = 20,
	DayMinutes = 12,
	NightMinutes = 8,

	-- 0.46 M10.2: five weathers, weighted 50/20/15/10/5, each lasting 4-8 min.
	-- Weather never changes damage; it changes visibility and sound only
	-- (M10.3: rain and thunderstorms carry noise 20 % less far, Util/Noise).
	Weather = table.freeze({
		{ id = "Clear", weight = 50 },
		{ id = "Rain", weight = 20 },
		{ id = "Fog", weight = 15 },
		{ id = "Thunderstorm", weight = 10 },
		{ id = "Aurora", weight = 5 },
	}),
	WeatherMinutes = table.freeze({ min = 4, max = 8 }),
	-- How each weather looks (Lighting.Atmosphere density/haze, brightness, tint).
	WeatherLook = table.freeze({
		Clear = table.freeze({ density = 0.25, haze = 0, brightness = 2, tint = Color3.fromRGB(255, 255, 255) }),
		Rain = table.freeze({ density = 0.4, haze = 1.5, brightness = 1.4, tint = Color3.fromRGB(190, 200, 215) }),
		Fog = table.freeze({ density = 0.62, haze = 3, brightness = 1.5, tint = Color3.fromRGB(210, 210, 210) }),
		Thunderstorm = table.freeze({
			density = 0.5,
			haze = 2,
			brightness = 1,
			tint = Color3.fromRGB(160, 165, 190),
		}),
		Aurora = table.freeze({ density = 0.3, haze = 0.5, brightness = 1.8, tint = Color3.fromRGB(170, 255, 220) }),
	}),

	-- Event scheduler (approved candidate cadence)
	MinorEveryMinutes = table.freeze({ min = 8, max = 15 }),
	MajorEveryMinutes = table.freeze({ min = 25, max = 45 }),
	MaxConcurrentMajor = 1,

	-- F04 recurring eclipse (A.eclipse): every CycleMinutes, open for
	-- WindowMinutes. Cadence is provisional (not final); the window id is
	-- floor(start / cycle) so receipts can key on it.
	Eclipse = table.freeze({ CycleMinutes = 180, WindowMinutes = 15, OffsetMinutes = 30 }),
})
