--!strict
-- Fishing (UPDATE_0.2 §5.1) [DEFAULT] timing. Fish are Valuables with theme
-- "Fish" (Config/Items/Fish): they sell and salvage. Each fish you ever
-- catch fills the fish index ("Fish_<itemId>" unlocks, UnlockService);
-- catching every kind gives the Angler title.
--
-- A FishingSpot (MapTags) has attribute Pool = a key below. Cast, wait
-- waitMin..waitMax seconds, a bite shows; reel within reelWindow.

export type Catch = { item: string, weight: number }

return table.freeze({
	waitMin = 4,
	waitMax = 12,
	reelWindow = 1,
	latency = 0.25, -- extra grace for ping
	Pools = table.freeze({
		-- Your house pond (safe, needs a Fishing Pond)
		Pond = table.freeze({
			{ item = "Fish_Minnow", weight = 40 },
			{ item = "Fish_Perch", weight = 30 },
			{ item = "Fish_Trout", weight = 18 },
			{ item = "Fish_GoldenCarp", weight = 9 },
			{ item = "Fish_Moonfish", weight = 3 },
		} :: { Catch }),
		-- Hollowmere's river (in a map: Red rules apply)
		River = table.freeze({
			{ item = "Fish_Minnow", weight = 25 },
			{ item = "Fish_Perch", weight = 22 },
			{ item = "Fish_Trout", weight = 16 },
			{ item = "Fish_Pike", weight = 14 },
			{ item = "Fish_RiverEel", weight = 12 },
			{ item = "Fish_GoldenCarp", weight = 6 },
			{ item = "Fish_GlowingSturgeon", weight = 3 },
			{ item = "Fish_Moonfish", weight = 1.5 },
			{ item = "Fish_AncientKoi", weight = 0.5 },
		} :: { Catch }),
	}),
})
