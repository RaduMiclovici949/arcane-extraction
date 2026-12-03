--!strict
-- 0.3 progression extras (WP7). Candidate defaults, configurable.
return table.freeze({
	Version = 1,
	-- Rested XP (M9.18): one grant after RestedAwayHours away = +RestedBonus
	-- action XP for the first RestedActiveSeconds played (Pool = seconds left).
	RestedAwayHours = 72,
	RestedActiveSeconds = 3600,
	RestedBonus = 0.25,
	-- Every XP bonus together (Ascension, rested, VIP) is capped at +55 %.
	XpBonusCap = 0.55,
	-- Login rewards: one claim per server day (UTC); the 7-day cycle never
	-- resets on a missed day (no punitive streaks).
	LoginCycle = table.freeze({ 50, 75, 100, 125, 150, 200, 300 }),
	-- Expedition history kept per profile (oldest dropped), M9.21.
	HistoryLimit = 50,
	-- Spell mastery (M5.B5, cosmetic): 6 ranks by mastery XP from meaningful
	-- use (an accepted cast inside an expedition, never training targets),
	-- capped per rolling 15 min per spell and shared across spells.
	MasteryRanks = table.freeze({ 0, 250, 1000, 3000, 7500, 15000 }),
	MasteryNames = table.freeze({ "Initiate", "Apprentice", "Adept", "Expert", "Master", "Grandmaster" }),
	MasteryPerUse = 10,
	MasterySpellCap = 120,
	MasterySharedCap = 400,
	MasteryWindowSeconds = 900,
	-- Leaderboard categories -> Stats field (practice / Studio never written).
	Leaderboards = table.freeze({ Extractions = "Extractions", Arrests = "Arrests", Level = "Level" }),
})
