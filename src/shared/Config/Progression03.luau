--!strict
-- 0.3 progression extras (WP7). Candidate defaults, configurable.
return table.freeze({
	Version = 1,
	-- Rested XP: offline time fills a pool; earned XP is doubled from it.
	RestedPerHour = 50,
	RestedCap = 1000,
	-- Login rewards: one claim per server day (UTC); the 7-day cycle never
	-- resets on a missed day (no punitive streaks).
	LoginCycle = table.freeze({ 50, 75, 100, 125, 150, 200, 300 }),
	-- Expedition history kept per profile (oldest dropped).
	HistoryLimit = 20,
	-- Spell mastery (cosmetic): casts needed for each mastery rank.
	MasteryRanks = table.freeze({ 10, 50, 200, 500 }),
	-- Leaderboard categories -> Stats field (practice / Studio never written).
	Leaderboards = table.freeze({ Extractions = "Extractions", Arrests = "Arrests", Level = "Level" }),
})
