--!strict
-- Practice Yard trials (0.46 GC.E.4; Config/Trials). Pure, unit-tested.
-- A run is timed by the server: rings must be passed in order, targets may
-- be hit in any order; the run ends when done or out of time. Best times are
-- kept per session; practice grants nothing else.

local TrialRules = {}

export type Run = { kind: string, startedAt: number, limit: number, goal: number, progress: number, done: boolean }

function TrialRules.start(kind: string, goal: number, limit: number, now: number): Run
	return { kind = kind, startedAt = now, limit = limit, goal = goal, progress = 0, done = false }
end

-- Ring `index` passed (1-based). Only the next ring counts.
function TrialRules.passRing(run: Run, index: number): boolean
	if run.done or index ~= run.progress + 1 then
		return false
	end
	run.progress = index
	return true
end

-- A target hit (any order; the service removes each target once).
function TrialRules.hitTarget(run: Run): boolean
	if run.done or run.progress >= run.goal then
		return false
	end
	run.progress += 1
	return true
end

-- "finished" (with the time), "failed" (out of time) or nil (running).
function TrialRules.status(run: Run, now: number): (string?, number?)
	if run.progress >= run.goal then
		return "finished", now - run.startedAt
	elseif now - run.startedAt > run.limit then
		return "failed", nil
	end
	return nil, nil
end

-- The new best (lower is better); unchanged when `time` isn't better.
function TrialRules.best(previous: number?, time: number): number
	return if previous and previous <= time then previous else time
end

return table.freeze(TrialRules)
