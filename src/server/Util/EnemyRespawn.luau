--!strict
-- Hostile NPC respawn rule (0.3 GC D.4; built in 0.46). Pure.
-- Each enemy slot respawns on its own: 120 s after a normal enemy died,
-- 600 s after an elite, and only while no player is within 60 studs of the
-- spawn point (so nothing appears in combat or inside a player).
-- A spawn part's own RespawnSeconds attribute overrides the delay.

local EnemyRespawn = {}

EnemyRespawn.NormalSeconds = 120
EnemyRespawn.EliteSeconds = 600
EnemyRespawn.ClearRadius = 60

function EnemyRespawn.delay(elite: boolean, override: number?): number
	if override and override == override and override > 0 then
		return override
	end
	return if elite then EnemyRespawn.EliteSeconds else EnemyRespawn.NormalSeconds
end

-- `nearest` = distance from the spawn point to the closest living player
-- (math.huge when nobody is in the map).
function EnemyRespawn.ready(diedAt: number, now: number, delay: number, nearest: number): boolean
	return now - diedAt >= delay and nearest > EnemyRespawn.ClearRadius
end

return EnemyRespawn
