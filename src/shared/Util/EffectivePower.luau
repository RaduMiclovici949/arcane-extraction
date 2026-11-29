--!strict
-- Effective-power snapshot (0.25 WP6), SHADOW ONLY: nothing reads it for
-- gameplay or matchmaking yet. Today it is exactly the 0.2 gear score
-- (Util/GearScore); 0.3 will add its own weights through an approved spec.
--
-- A snapshot is taken from persistent sources only (equipped gear now; later
-- race / path / mastery / prestige / premium), never from transient buffs,
-- and is recomputed whenever those sources change (equip, run start / end).

local GearScore = require(script.Parent.GearScore)

export type Snapshot = { gearScore: number, power: number }

local EffectivePower = {}

function EffectivePower.snapshot(equipped: GearScore.Equipped): Snapshot
	local gearScore = GearScore.compute(equipped)
	return { gearScore = gearScore, power = gearScore }
end

return EffectivePower
