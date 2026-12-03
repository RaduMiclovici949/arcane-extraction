--!strict
-- The staged tutorial's step machine (0.46 WP16; RB.3, MON.10, IP.6). Pure,
-- shared, unit-tested (tests/Tutorial046.spec.luau). Steps are data in
-- Config/Tutorial; the saved state is Onboarding.Tutorial (owner
-- TutorialService):
--   StartedAt   when the tutorial began (the player's first load with it)
--   Steps[id]   when each step was completed (Clock.now seconds)
--   Crime       the explicit crime decision: "Legal" | "Red"
--   FirstRunAt  when the first expedition started (MON.10 measurement)
--   SkippedAt   when the player skipped (skipping is final)
--   DoneAt      when the last step was completed
-- Nothing here grants anything.

local Tutorial = require(script.Parent.Parent.Config.Tutorial)

local TutorialSteps = {}

export type State = {
	StartedAt: number,
	Steps: { [string]: number },
	Crime: string?,
	FirstRunAt: number?,
	SkippedAt: number?,
	DoneAt: number?,
}

function TutorialSteps.newState(now: number): State
	return { StartedAt = now, Steps = {} }
end

function TutorialSteps.isDone(state: State, id: string): boolean
	return state.Steps[id] ~= nil
end

function TutorialSteps.finished(state: State): boolean
	for _, step in Tutorial.Steps do
		if not state.Steps[step.id] then
			return false
		end
	end
	return true
end

-- Still teaching: not skipped and not finished.
function TutorialSteps.active(state: State, skipped: boolean): boolean
	return not skipped and state.SkippedAt == nil and not TutorialSteps.finished(state)
end

-- The step to show at `place` ("Hub" or "Map"): `focus` first (a blocked
-- crime brings up the Crime decision), else the first unfinished step that
-- can be done here. In the hub with only expedition steps left, the map
-- board step is shown again ("set out"); nil = nothing to show here.
function TutorialSteps.view(state: State, place: string, focus: string?): string?
	if focus and Tutorial.ById[focus] and not state.Steps[focus] then
		return focus
	end
	local mapLeft = false
	for _, step in Tutorial.Steps do
		if not state.Steps[step.id] then
			if step.place == "Any" or step.place == place then
				return step.id
			end
			mapLeft = mapLeft or step.place == "Map"
		end
	end
	return if place == "Hub" and mapLeft then "Expedition" else nil
end

local function mark(state: State, id: string, now: number)
	state.Steps[id] = now
	if state.DoneAt == nil and TutorialSteps.finished(state) then
		state.DoneAt = now
	end
end

-- A server-observed fact. Completes the step it belongs to when that step is
-- shown now, or at any time for `early` steps. Returns the completed id.
function TutorialSteps.signal(state: State, signal: string, place: string, now: number): string?
	for _, step in Tutorial.Steps do
		if step.signal == signal and not state.Steps[step.id] then
			if step.early or TutorialSteps.view(state, place) == step.id then
				mark(state, step.id, now)
				return step.id
			end
			return nil
		end
	end
	return nil
end

-- "Got it" / a client-observed step. Only the step shown now, and only if it
-- is a client step or has been shown for its `ackAfter` seconds.
function TutorialSteps.acknowledge(state: State, id: string, place: string, shownFor: number, now: number): boolean
	local step = Tutorial.ById[id]
	if not step or state.Steps[id] or TutorialSteps.view(state, place) ~= id then
		return false
	end
	if step.signal ~= "client" and not (step.ackAfter and shownFor >= step.ackAfter) then
		return false
	end
	mark(state, id, now)
	return true
end

-- The explicit crime decision (any place: a blocked crime shows it early).
function TutorialSteps.decide(state: State, choice: string, now: number): boolean
	local step = Tutorial.ById.Crime
	if state.Steps.Crime or not table.find(step.choices or {}, choice) then
		return false
	end
	state.Crime = choice
	mark(state, "Crime", now)
	return true
end

-- While the tutorial is active and the decision isn't made, no crime may
-- happen (the decision must come first; RB.3 "no accidental crime").
function TutorialSteps.crimeLocked(state: State, skipped: boolean): boolean
	return TutorialSteps.active(state, skipped) and state.Steps.Crime == nil
end

-- Records the first expedition start once. Returns true if it changed.
function TutorialSteps.noteRun(state: State, now: number): boolean
	if state.FirstRunAt ~= nil then
		return false
	end
	state.FirstRunAt = now
	return true
end

function TutorialSteps.skip(state: State, now: number)
	if state.SkippedAt == nil then
		state.SkippedAt = now
	end
end

-- (completed, total)
function TutorialSteps.progress(state: State): (number, number)
	local done = 0
	for _, step in Tutorial.Steps do
		if state.Steps[step.id] then
			done += 1
		end
	end
	return done, #Tutorial.Steps
end

-- 1-based position of a step (0 if unknown).
function TutorialSteps.indexOf(id: string): number
	for index, step in Tutorial.Steps do
		if step.id == id then
			return index
		end
	end
	return 0
end

-- The configured length of the whole tutorial in seconds (MON.10: 180-300).
function TutorialSteps.totalEstimate(): number
	local total = 0
	for _, step in Tutorial.Steps do
		total += step.estimate
	end
	return total
end

-- MON.10: seconds from the tutorial start to the first expedition start.
function TutorialSteps.firstExpeditionSeconds(state: State): number?
	return if state.FirstRunAt then math.max(0, state.FirstRunAt - state.StartedAt) else nil
end

-- Seconds the whole tutorial took (nil until finished).
function TutorialSteps.duration(state: State): number?
	return if state.DoneAt then math.max(0, state.DoneAt - state.StartedAt) else nil
end

-- Per-step seconds since the tutorial start, in step order (completed only).
function TutorialSteps.timeline(state: State): { { id: string, at: number } }
	local out = {}
	for _, step in Tutorial.Steps do
		local at = state.Steps[step.id]
		if at then
			table.insert(out, { id = step.id, at = math.max(0, at - state.StartedAt) })
		end
	end
	return out
end

return TutorialSteps
