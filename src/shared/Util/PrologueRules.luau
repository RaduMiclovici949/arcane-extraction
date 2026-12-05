--!strict
-- 0.48 WP01 protected prologue rules (pure, shared; tests/Prologue048.spec).
-- Data: Config/Prologue048. Owner of the saved state: TutorialService
-- (Onboarding.Tutorial.Prologue = { Stage, StartedAt, Carried? } and
-- Onboarding.Tutorial.Extra[id] = completion time). Grants nothing itself:
-- the one intro bell is paid by TutorialService through ReceiptService.

local Prologue = require(script.Parent.Parent.Config.Prologue048)
local Tutorial = require(script.Parent.Parent.Config.Tutorial)

local PrologueRules = {}

export type State = { Stage: string, StartedAt: number, Carried: boolean? }

-- In-memory fight facts (never saved: a rejoin restarts the fight at its
-- checkpoint, bible FE04 "on a tutorial defeat resume at the encounter").
export type Fight = { hits: number, sweeps: number, sweepHits: number, misses: number, casts: number }

function PrologueRules.new(now: number): State
	return { Stage = "Fight", StartedAt = now }
end

function PrologueRules.newFight(): Fight
	return { hits = 0, sweeps = 0, sweepHits = 0, misses = 0, casts = 0 }
end

-- The prologue runs while the tutorial is active and the stage isn't Done.
function PrologueRules.active(prologue: any, tutorialActive: boolean): boolean
	return tutorialActive
		and type(prologue) == "table"
		and type(prologue.Stage) == "string"
		and prologue.Stage ~= "Done"
		and table.find(Prologue.Stages, prologue.Stage) ~= nil
end

-- Durable stage events. Returns true when the state changed.
--   Yield: Fight -> Recess          Take: Recess -> Carry (the carried bell)
--   Bank:  Carry -> Done (only after the intro claim committed or was a duplicate)
--   Leave: any -> Done (skip / abandon; nothing is paid)
function PrologueRules.advance(state: State, event: string): boolean
	if event == "Yield" and state.Stage == "Fight" then
		state.Stage = "Recess"
	elseif event == "Take" and state.Stage == "Recess" then
		state.Stage = "Carry"
		state.Carried = true
	elseif (event == "Bank" and state.Stage == "Carry") or (event == "Leave" and state.Stage ~= "Done") then
		state.Stage = "Done"
		state.Carried = nil
	else
		return false
	end
	return true
end

-- The sentry yields on an eligible hit once it has been hit enough AND has
-- run at least one full sweep (so the dodge lesson always happens once).
function PrologueRules.concedes(fight: Fight): boolean
	return fight.hits >= Prologue.Sentry.hitsToYield and fight.sweeps >= 1
end

-- Is `offset` (target - sentry, horizontal) inside the sweep sector that
-- faces `facing`? Radius and width are H.E2's authored pattern.
function PrologueRules.inSweep(offset: Vector3, facing: Vector3): boolean
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local distance = flat.Magnitude
	if distance > Prologue.Sentry.radius then
		return false
	end
	if distance < 1e-3 then
		return true
	end
	local look = Vector3.new(facing.X, 0, facing.Z)
	if look.Magnitude < 1e-3 then
		return true
	end
	local cos = flat.Unit:Dot(look.Unit)
	return cos >= math.cos(math.rad(Prologue.Sentry.width / 2))
end

export type HintFacts = {
	stage: string,
	seconds: number, -- in this stage
	idle: number, -- since the last progress fact
	fight: Fight?,
	leftGate: boolean?,
}

-- One contextual hint at a time (PX01-07/08): it appears only when the
-- player seems stuck and gets clearer the more they struggle; competent
-- players never see one. Returns a Strings048 key suffix or nil.
function PrologueRules.hint(facts: HintFacts): string?
	local h = Prologue.Hints
	if facts.leftGate then
		return "LeftGate"
	end
	if facts.stage == "Fight" then
		local fight = facts.fight or PrologueRules.newFight()
		if fight.sweepHits >= h.sweepHitsForClarify then
			return "DodgeClear"
		elseif fight.sweepHits >= 1 then
			return "Dodge"
		elseif fight.misses >= h.missesForClarify and fight.hits == 0 then
			return "AimClear"
		elseif fight.casts == 0 and facts.seconds >= h.aimAfter then
			return "Aim"
		end
	elseif facts.stage == "Recess" and facts.idle >= h.recessIdle then
		return "Recess"
	elseif facts.stage == "Carry" and facts.idle >= h.archIdle then
		return "Arch"
	end
	return nil
end

-- Filled channel segments (0..Segments) after `elapsed` of `total` seconds.
function PrologueRules.segments(elapsed: number, total: number): number
	if total <= 0 or elapsed ~= elapsed then
		return 0
	end
	local ratio = math.clamp(elapsed / total, 0, 1)
	return math.floor(ratio * Prologue.Segments + 1e-6)
end

export type KeepsakeFacts = {
	flagOn: boolean,
	hasReceipt: boolean,
	tutorial: any, -- Onboarding.Tutorial or nil
	onboardingSkipped: boolean,
	runs: number, -- Stats.Raids
	inRun: boolean,
	hub: boolean,
}

-- ED-0.48-05: the opt-in keepsake catch-up. A profile that never received
-- the intro bell (no receipt) and whose tutorial is over (finished or
-- skipped), or that predates the tutorial (no tutorial state but runs
-- played), may claim it once at the Tavern counter. Never during an active
-- tutorial (the opening pays it), never in a run.
function PrologueRules.keepsakeEligible(facts: KeepsakeFacts): boolean
	if not facts.flagOn or facts.hasReceipt or facts.inRun or not facts.hub then
		return false
	end
	local tutorial = facts.tutorial
	if type(tutorial) == "table" then
		if type(tutorial.Steps) == "table" and tutorial.Steps.Bell ~= nil and tutorial.Steps.Bell >= 0 then
			return false -- the step's durable guard: paid before (receipt pruned)
		end
		return tutorial.DoneAt ~= nil or tutorial.SkippedAt ~= nil or facts.onboardingSkipped
	end
	return facts.onboardingSkipped or facts.runs > 0
end

-- ED-0.48-07: the optional extra step to show in the hub (nil = none):
-- the first extra not done whose `after` steps / extras are all done. An
-- extra whose feature flag is off (isOn) is skipped, never shown.
function PrologueRules.extraView(tutorial: any, isOn: ((string) -> boolean)?): string?
	if type(tutorial) ~= "table" or type(tutorial.Steps) ~= "table" then
		return nil
	end
	local done: { [string]: any } = type(tutorial.Extra) == "table" and tutorial.Extra or {}
	for _, extra in Prologue.Extras do
		local flag = extra.flag
		if flag and isOn and not isOn(flag) then
			continue
		end
		if done[extra.id] == nil then
			local ready = true
			for _, before in extra.after do
				if tutorial.Steps[before] == nil and done[before] == nil then
					ready = false
					break
				end
			end
			if ready then
				return extra.id
			end
		end
	end
	return nil
end

-- Completes an extra on its fact (any time it happens). Returns its id.
function PrologueRules.extraSignal(tutorial: any, signal: string, now: number): string?
	if type(tutorial) ~= "table" then
		return nil
	end
	for _, extra in Prologue.Extras do
		if extra.signal == signal then
			tutorial.Extra = if type(tutorial.Extra) == "table" then tutorial.Extra else {}
			if tutorial.Extra[extra.id] ~= nil then
				return nil
			end
			tutorial.Extra[extra.id] = now
			return extra.id
		end
	end
	return nil
end

-- "Got it" on the extra shown now after its ackAfter. Returns true if done.
function PrologueRules.extraAcknowledge(
	tutorial: any,
	id: string,
	shownFor: number,
	now: number,
	isOn: ((string) -> boolean)?
): boolean
	local extra = Prologue.ExtraById[id]
	if not extra or PrologueRules.extraView(tutorial, isOn) ~= id or shownFor < extra.ackAfter then
		return false
	end
	tutorial.Extra = if type(tutorial.Extra) == "table" then tutorial.Extra else {}
	tutorial.Extra[id] = now
	return true
end

export type ReplayFacts = { flagOn: boolean, hub: boolean, inRun: boolean, inPrologue: boolean, busy: boolean }

-- ED-0.48-08: a lesson replay may start (it pays nothing either way).
function PrologueRules.replayAllowed(lessonId: string, facts: ReplayFacts): boolean
	return facts.flagOn
		and facts.hub
		and not facts.inRun
		and not facts.inPrologue
		and not facts.busy
		and Prologue.LessonById[lessonId] ~= nil
end

-- The intro bell's display origin (ED-0.48-04): only the item the receipt
-- paid carries o = "intro"; nothing is guessed for older bells.
function PrologueRules.isIntroBell(item: any): boolean
	return type(item) == "table" and item.o == "intro" and item.id == Tutorial.FirstBank.item
end

return PrologueRules
