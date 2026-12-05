--!strict
-- 0.48 final acceptance (founder, 2026-12-05): no live spellcasting inside the
-- Tavern (Shared/Util/CastZones, flag IndoorMagic048).
--   PracticeRadius: horizontal studs around a training-corner stand where
--     casting stays allowed (the Ward lesson lane sits 12 studs from the stand
--     and ends at 22; the tutorial's Attack step casts at the dummy).
--   KeeperEvery: seconds between two "take your magic outside" lines from the
--     Tavern keeper for the same wizard (no dialogue spam).
-- Outdoor practice: the Tavern place has no exterior yet. Its functional
-- construction is recorded for 0.49 and the environment for 0.5
-- (docs/audits/0.48/HANDOFFS.md, docs/UPDATE_0.48.md §B).

return table.freeze({
	PracticeRadius = 24, -- [DEFAULT] (0.48 final acceptance)
	KeeperEvery = 12, -- [DEFAULT] (0.48 final acceptance)
})
