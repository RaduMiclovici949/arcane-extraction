--!strict
-- Scheduled NPC decisions (0.3 completion; shared contract v1 "NPCs").
-- Pure, unit-tested. Given the world time and the NPC's schedule rows, plus
-- which logical anchors the map has bound, decide where the NPC should be:
--   * the current row's anchor, if bound;
--   * if danger is near, the shelter anchor (if bound) or stay put;
--   * an unbound anchor fails closed: stay where you are (never guess).
-- A route id ("X.route.Y", Codex npcs.json) is not one physical place: it
-- resolves to the route's LAST point when the route is known.

local Schedule = require(game:GetService("ReplicatedStorage").Shared.Util.Schedule)

export type Route = { id: string, points: { string } }
export type Decision = { anchor: string?, activity: string, reason: string }

local NpcRoutine = {}

-- Logical destination for an anchor or route id.
function NpcRoutine.destination(anchorOrRoute: string, routes: { Route }?): string
	for _, route in (routes or {}) :: { Route } do
		if route.id == anchorOrRoute and #route.points > 0 then
			return route.points[#route.points]
		end
	end
	return anchorOrRoute
end

function NpcRoutine.decide(
	rows: { Schedule.Row },
	hhmm: string,
	bound: { [string]: boolean },
	danger: boolean,
	shelter: string?,
	routes: { Route }?
): Decision
	local row = Schedule.at(rows, hhmm)
	if not row then
		return { anchor = nil, activity = "idle", reason = "no schedule" }
	end
	if danger then
		if shelter and bound[shelter] then
			return { anchor = shelter, activity = "shelter", reason = "danger nearby" }
		end
		return { anchor = nil, activity = "cower", reason = "danger nearby, no bound shelter" }
	end
	local target = NpcRoutine.destination(row.anchor, routes)
	if not bound[target] then
		return { anchor = nil, activity = row.activity, reason = `anchor {target} not bound` }
	end
	return { anchor = target, activity = row.activity, reason = "schedule" }
end

-- Blocked-route recovery (0.4.2 W&S: "Next-node failure attempts an
-- alternate authored edge, then resets to a safe local anchor out of player
-- view"). Called every step with how many steps in a row the NPC has not
-- closed in on its destination. Thresholds are Claude 0.46 (steps of 2 s).
NpcRoutine.AlternateAfter = 3
NpcRoutine.ResetAfter = 6
NpcRoutine.ResetHiddenRange = 90 -- studs: no player this close when it resets
NpcRoutine.Progress = 1 -- studs per step that count as moving

export type Recovery = { stuck: number, action: "none" | "alternate" | "reset" }

function NpcRoutine.recovery(stuck: number, last: Vector3?, position: Vector3, destination: Vector3?): Recovery
	if not destination or not last or (destination - position).Magnitude <= 4 then
		return { stuck = 0, action = "none" }
	end
	if (position - last).Magnitude >= NpcRoutine.Progress then
		return { stuck = 0, action = "none" }
	end
	local n = stuck + 1
	if n >= NpcRoutine.ResetAfter then
		return { stuck = n, action = "reset" }
	elseif n == NpcRoutine.AlternateAfter then
		return { stuck = n, action = "alternate" }
	end
	return { stuck = n, action = "none" }
end

return NpcRoutine
