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
	-- 0.49 CH05 F16 (founder: fog materially reduced readability): the mood
	-- stays (fog still reads as fog) but enemies and loot stay readable at
	-- gameplay distances (~60-100 studs). Before: Fog 0.62 / haze 3, Rain
	-- 0.4 / 1.5, Thunderstorm 0.5 / 2. tests/World049.spec pins the caps.
	WeatherLook = table.freeze({
		Clear = table.freeze({ density = 0.22, haze = 0, brightness = 2, tint = Color3.fromRGB(255, 255, 255) }),
		Rain = table.freeze({ density = 0.3, haze = 1, brightness = 1.6, tint = Color3.fromRGB(190, 200, 215) }),
		Fog = table.freeze({ density = 0.38, haze = 1.5, brightness = 1.7, tint = Color3.fromRGB(210, 210, 210) }),
		Thunderstorm = table.freeze({
			density = 0.34,
			haze = 1.2,
			brightness = 1.3,
			tint = Color3.fromRGB(160, 165, 190),
		}),
		Aurora = table.freeze({ density = 0.26, haze = 0.5, brightness = 1.8, tint = Color3.fromRGB(170, 255, 220) }),
	}),

	-- Hollowmere production H01: regional base light, layered under the
	-- weather look (WorldService). VB04: warm golden sun, warm horizon, gently
	-- graded colour; it never darkens shade (the Readability floor below wins).
	--   sunTint: Lighting.ColorShift_Top (warms sunlit faces)
	--   grade: ColorCorrection "RegionGrade" (brightness/contrast/saturation/tint)
	--   sunRays: SunRays intensity/spread
	--   airTint: multiplies the weather's Atmosphere colour; decay: Atmosphere.Decay
	-- [DEFAULT] (Hollowmere H01 design), pending founder review.
	RegionLight = table.freeze({
		H = table.freeze({
			sunTint = Color3.fromRGB(214, 186, 140),
			grade = table.freeze({
				brightness = 0.02,
				contrast = 0.1,
				saturation = 0.12,
				tint = Color3.fromRGB(255, 246, 232),
			}),
			sunRays = table.freeze({ intensity = 0.06, spread = 0.55 }),
			airTint = Color3.fromRGB(255, 238, 214),
			decay = Color3.fromRGB(150, 128, 106),
		}),
	}),

	-- 0.49 CH05 F16: readability floor for every map (WorldService, MapBuilderService).
	--   Ambient: light in shadow and indoors (Lighting.Ambient); the place had
	--     none, so a farmhouse at night was near-black. A cool moonlit grey
	--     keeps night dark outside but interiors and their containers readable.
	--   OutdoorAmbient: open-air fill light (night stays dim, never black).
	--   Ground: the playable ground's terrain material. Terrain "Grass" grows
	--     animated grass blades (Terrain.Decoration, not scriptable) that hide
	--     loot, containers and low enemies; "LeafyGrass" keeps the green look
	--     without blades. BorderGround keeps the blades outside the playable
	--     area (forest ring), so the mood stays where nobody plays.
	-- [DEFAULT] (0.49 autonomous design) values; final lighting is 0.5 art.
	Readability = table.freeze({
		Ambient = Color3.fromRGB(105, 105, 120),
		OutdoorAmbient = Color3.fromRGB(130, 130, 140),
		Ground = "LeafyGrass",
		BorderGround = "Grass",
	}),

	-- Event scheduler (approved candidate cadence)
	MinorEveryMinutes = table.freeze({ min = 8, max = 15 }),
	MajorEveryMinutes = table.freeze({ min = 25, max = 45 }),
	MaxConcurrentMajor = 1,

	-- F04 recurring eclipse (A.eclipse): every CycleMinutes, open for
	-- WindowMinutes. Cadence is provisional (not final); the window id is
	-- floor(start / cycle) so receipts can key on it.
	Eclipse = table.freeze({ CycleMinutes = 180, WindowMinutes = 15, OffsetMinutes = 30 }),

	-- 0.47 E03 district events and chains (Config/Events047, Util/DistrictEvents047,
	-- WorldEvents047 flag). Every number is [DEFAULT] (0.47 autonomous design)
	-- unless marked bible.
	DistrictEvents = table.freeze({
		EventWeight = 1, -- per district event in the Minor track (legacy minors weigh 1)
		ChainWeight = 3, -- per chain in the Major track (legacy majors weigh 3)
		-- targets a phase needs with one player in the run (quiet server: solo can finish)
		BaseRequired = table.freeze({
			rescue = 2,
			containment = 3,
			defense = 3,
			traversal = 4,
			investigation = 1,
			restoration = 2,
			escort = 1,
			purification = 3,
		}),
		PlayersPerExtra = 2, -- one more target for every 2 more players in the run ...
		MaxScale = 2, -- ... up to twice the solo count; investigation / escort never scale
		RouteRestoredSeconds = 600, -- bible: eligible public route restored for 10 minutes
		HazardSeconds = 300, -- bible: hazard zone persists 5 minutes (safe detour marked)
		EmptyGraceSeconds = 90, -- no player in a run this long: the event fails, cleaned up at once
		WrongInspectLockout = 12, -- seconds before the same player may inspect again
		WindowPeriod = 10, -- seal / ward windows: every 10 s ...
		WindowOpen = 5, -- ... open for 5 s (telegraphed by the fixture)
		PurifyGap = 3, -- seconds between the two cleanse passes of one node
		ProtectedRadius = 40, -- no hostile is drawn to a site this close to a waygate or spawn
		DrawRadius = 250, -- defense draws existing living hostiles from this far
		FixtureRing = 14, -- studs: fixtures stand on a ring around the phase site
		EscortDistance = 36, -- studs: an escort cart travels this far from its site
		RewardContainer = "WarehouseCrate", -- the existing container rolled with the event's district pool
		RewardAttempts = 3, -- pool rolls per eligible contributor until one gives an item
		-- 0.47 E seams (OB-E-10): a chain opens once both predecessors RESOLVED
		-- (bible "success or failure"); a chain phase whose predecessor failed
		-- needs this many more targets (the manifestation spread)
		ChainFailedExtra = 1,
	}),
})
