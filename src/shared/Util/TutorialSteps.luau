--!strict
-- The staged tutorial's step machine (0.46 WP16; RB.3, MON.10, IP.6). Pure,
-- shared, unit-tested (tests/Tutorial046.spec.luau). Steps are data in
-- Config/Tutorial; the saved state is Onboarding.Tutorial (owner
-- TutorialService):
--   StartedAt   when the tutorial began (the player's first load with it)
--   Steps[id]   when each step was completed (Clock.now seconds), or
--               PASSED (-1): never shown because its feature flag is off
--               (FA-0.47-16); it counts as done but not in the progress
--   Crime       the explicit crime decision: "Legal" | "Red"
--   FirstRunAt  when the first expedition started (MON.10 measurement)
--   SkippedAt   when the player skipped (skipping is final)
--   DoneAt      when the last step was completed (final: a tutorial finished
--               before 0.47 H01 added steps stays finished)
-- Nothing here grants anything (the 0.47 H01 first-extraction keepsake is
-- paid by TutorialService; `bankDue` is its rule).

local Tutorial = require(script.Parent.Parent.Config.Tutorial)

local TutorialSteps = {}

-- FA-0.47-16: Steps[id] of a step passed because its feature flag is off.
TutorialSteps.PASSED = -1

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

-- Still teaching: not skipped and not finished. DoneAt is final, so a 0.46
-- save that finished the 14 original steps never reopens for the 0.47 ones.
function TutorialSteps.active(state: State, skipped: boolean): boolean
	return not skipped and state.SkippedAt == nil and state.DoneAt == nil and not TutorialSteps.finished(state)
end

-- 0.47 H01: a step is shown only once every step in its `after` is done.
function TutorialSteps.ready(state: State, id: string): boolean
	local step = Tutorial.ById[id]
	if not step then
		return false
	end
	local after: { string } = step.after or {}
	for _, before in after do
		if not state.Steps[before] then
			return false
		end
	end
	return true
end

-- The step to show at `place` ("Hub" or "Map"): `focus` first (a blocked
-- crime brings up the Crime decision), else the first unfinished step that
-- can be done here and is ready (its `after` steps are done). In the hub
-- with only expedition steps left, the map board step is shown again ("set
-- out"); nil = nothing to show here.
function TutorialSteps.view(state: State, place: string, focus: string?): string?
	if focus and Tutorial.ById[focus] and not state.Steps[focus] then
		return focus
	end
	local mapLeft = false
	for _, step in Tutorial.Steps do
		if not state.Steps[step.id] then
			if (step.place == "Any" or step.place == place) and TutorialSteps.ready(state, step.id) then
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

-- FA-0.47-16: steps whose `flag` is off (isOn(flag) false) are never shown:
-- they are marked PASSED (done, outside the progress count). Returns the
-- ids passed.
function TutorialSteps.passGated(state: State, isOn: (string) -> boolean, now: number): { string }
	local passed: { string } = {}
	for _, step in Tutorial.Steps do
		local flag = step.flag
		if flag and not state.Steps[step.id] and not isOn(flag) then
			state.Steps[step.id] = TutorialSteps.PASSED
			table.insert(passed, step.id)
		end
	end
	if #passed > 0 and state.DoneAt == nil and TutorialSteps.finished(state) then
		state.DoneAt = now
	end
	return passed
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

-- 0.47 H01: does this settled run pay the first-extraction keepsake? Only
-- an extraction through a Waygate channel (`gateId`: RaidService sets it for
-- a completed bound 8 s channel; a map closing or a safe return has none),
-- only while the tutorial is active, and only while the Bell step is open.
function TutorialSteps.bankDue(state: State, skipped: boolean, outcome: string?, gateId: unknown): boolean
	return outcome == "Extracted"
		and type(gateId) == "string"
		and gateId ~= ""
		and state.Steps.Bell == nil
		and TutorialSteps.active(state, skipped)
end

-- The position shown to the player ("n of total"): completed steps + 1.
-- (0.47 steps wait through `after`, so the list index is not the order seen.)
function TutorialSteps.shownIndex(state: State): number
	local done, total = TutorialSteps.progress(state)
	return math.min(done + 1, total)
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

-- (completed, total); PASSED steps count in neither
function TutorialSteps.progress(state: State): (number, number)
	local done, total = 0, 0
	for _, step in Tutorial.Steps do
		local at = state.Steps[step.id]
		if at ~= TutorialSteps.PASSED then
			total += 1
			if at then
				done += 1
			end
		end
	end
	return done, total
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
		if at and at ~= TutorialSteps.PASSED then
			table.insert(out, { id = step.id, at = math.max(0, at - state.StartedAt) })
		end
	end
	return out
end

return TutorialSteps
