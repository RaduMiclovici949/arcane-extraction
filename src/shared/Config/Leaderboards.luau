--!strict
-- Leaderboards (0.46 M9.20). Data only; rules in server Util/LeaderboardRules.
-- Each category has a lifetime board (the current value), a weekly board and
-- a seasonal board (gains during that week / Config/Season season). Updated
-- only from committed run settlements; never from practice (no settlement),
-- Studio test players (UserId <= 0) or excluded accounts. Boards show user ids
-- and values only (no positions, gold balances or items).
--   Wealth      : Stats.GoldEarned (gold banked from extractions)
--   Discoveries : Atlas discoveries + Grimoire entries
--   Mastery     : spell mastery XP + Path mastery XP (all owned Paths)
--   Prestige    : Ascension rank x 100 + wizard level
--   Combat      : creature kills (Stats.Kills) + 10 per boss (Stats.Bosses)
--   Police      : arrests made (Stats.Arrests)
-- [DEFAULT] formulas (0.46 autonomous design).

return table.freeze({
	Categories = table.freeze({ "Wealth", "Discoveries", "Mastery", "Prestige", "Combat", "Police" }),
	Periods = table.freeze({ "Lifetime", "Weekly", "Seasonal" }),
	Top = 10,
	-- Accounts that never appear (fraud / moderation review); user ids.
	ExcludedUserIds = table.freeze({} :: { number }),
})
