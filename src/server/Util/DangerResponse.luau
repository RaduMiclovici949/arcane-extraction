--!strict
-- 0.46 WP16 WS.29: one explicit priority resolver for how an NPC responds
-- to danger. Pure, unit-tested. Used by TownsfolkService and NpcService.
--   4  Shelter / Flee : a threat is close (shelter when one is reachable)
--   3  Observe / Report : it saw a crime (watch first, then run to report)
--   2  Investigate : it heard something
--   1  Routine : its schedule / wandering
-- A higher priority always wins; the same signals always give the same answer.

export type Action = "Shelter" | "Flee" | "Observe" | "Report" | "Investigate" | "Routine"
export type Signals = {
	threat: boolean?, -- a wanted wizard / fight within the NPC's threat radius
	shelter: boolean?, -- a shelter is bound / reachable
	witnessed: boolean?, -- saw a crime it has not reported yet
	watchedFor: number?, -- seconds it has watched so far
	heard: boolean?, -- heard a noise it has not looked at yet
}
export type Response = { action: Action, priority: number, reason: string }

local DangerResponse = {}

DangerResponse.WatchSeconds = 3 -- GC B.16: report after 3 s of line of sight, if safe
DangerResponse.Priority = table.freeze({
	Shelter = 4,
	Flee = 4,
	Observe = 3,
	Report = 3,
	Investigate = 2,
	Routine = 1,
} :: { [Action]: number })

local function response(action: Action, reason: string): Response
	return { action = action, priority = DangerResponse.Priority[action], reason = reason }
end

function DangerResponse.resolve(signals: Signals): Response
	if signals.threat then
		return if signals.shelter
			then response("Shelter", "threat close, shelter reachable")
			else response("Flee", "threat close, no shelter")
	end
	if signals.witnessed then
		if (signals.watchedFor or 0) >= DangerResponse.WatchSeconds then
			return response("Report", "watched long enough and safe")
		end
		return response("Observe", "watching a crime")
	end
	if signals.heard then
		return response("Investigate", "heard a noise")
	end
	return response("Routine", "nothing wrong")
end

return DangerResponse
