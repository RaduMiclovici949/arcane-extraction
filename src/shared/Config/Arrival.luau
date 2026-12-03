--!strict
-- Safe arrival in a map (0.46 GC.A.9). Data only; rules in server
-- Util/SafeSpawn. A player arriving at a map spawn is placed at a spawn point
-- at least MinHostileDistance from every living hostile enemy, outside hostile
-- zones and outside buildings. With no safe point, entry is deferred: the
-- player waits protected (anchored, force field) and the check repeats every
-- RetrySeconds up to MaxWaitSeconds, then the farthest point is used.
-- [DEFAULT] timings (0.46 autonomous design).

return table.freeze({
	MinHostileDistance = 60,
	ArrivalRadius = 20, -- a character this close to a map spawn has just arrived
	RetrySeconds = 2,
	MaxWaitSeconds = 30,
})
