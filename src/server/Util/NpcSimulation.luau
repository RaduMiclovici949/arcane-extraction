--!strict
-- 0.46 WP16 WS.28: only NPCs near players simulate. Pure, unit-tested.
--   * "Active": a player is within ActiveRadius (stays active until every
--     player is beyond ReleaseRadius): the NPC walks, pathfinds, observes,
--     witnesses and reacts.
--   * "Dormant": nobody can see it. It does not move or observe; its
--     schedule and occupancy still advance logically: it is placed where
--     the schedule says, but only when that spot is also out of every
--     player's view (an NPC never pops into sight).

export type Mode = "Active" | "Dormant"

local NpcSimulation = {}

-- [DEFAULT] (0.46 autonomous design)
NpcSimulation.ActiveRadius = 160
NpcSimulation.ReleaseRadius = 200 -- hysteresis: no flicker at the edge
NpcSimulation.ViewRadius = 200 -- a logical snap never lands this close to a player

local function nearestDistance(position: Vector3, players: { Vector3 }): number
	local best = math.huge
	for _, at in players do
		best = math.min(best, (at - position).Magnitude)
	end
	return best
end

function NpcSimulation.mode(position: Vector3, players: { Vector3 }, current: Mode?): Mode
	local d = nearestDistance(position, players)
	if d <= NpcSimulation.ActiveRadius then
		return "Active"
	elseif current == "Active" and d <= NpcSimulation.ReleaseRadius then
		return "Active"
	end
	return "Dormant"
end

-- A dormant NPC's logical step: where to place it now (nil = stay). It
-- moves to its scheduled spot only when it is not there yet and neither
-- where it is nor where it goes can be seen by a player.
function NpcSimulation.logicalStep(position: Vector3, scheduled: Vector3?, players: { Vector3 }): Vector3?
	if not scheduled or (scheduled - position).Magnitude <= 4 then
		return nil
	end
	if nearestDistance(position, players) <= NpcSimulation.ViewRadius then
		return nil
	end
	if nearestDistance(scheduled, players) <= NpcSimulation.ViewRadius then
		return nil
	end
	return scheduled
end

-- Who occupies which anchor (NPC id -> anchor id) as a count per anchor.
function NpcSimulation.occupancy(assignments: { [string]: string? }): { [string]: number }
	local out: { [string]: number } = {}
	for _, anchor in assignments do
		if anchor then
			out[anchor] = (out[anchor] or 0) + 1
		end
	end
	return out
end

return NpcSimulation
