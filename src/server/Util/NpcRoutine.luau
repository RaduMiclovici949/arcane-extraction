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

return NpcRoutine
