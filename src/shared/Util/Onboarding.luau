--!strict
-- First-session onboarding (Update 0.3 WP8). Pure, shared, unit-tested.
-- A linear list of goals; each is completed by a real server event, in any
-- order (a player who already did something later isn't asked again).
-- Skipping is always allowed and final. It never grants anything: the
-- starter kit stays the existing once-only free claim (NewPlayerItemsGiven
-- / FreeClaims), so onboarding can't repeat a grant.

local Onboarding = {}

Onboarding.Steps = table.freeze({ "Identity", "ChoosePath", "ClaimKit", "JoinMap", "FirstLoot", "Extract" })

export type State = { Done: { [string]: boolean }, Skipped: boolean }

function Onboarding.newState(): State
	return { Done = {}, Skipped = false }
end

-- Marks a step done (ignores unknown steps). Returns true if it changed.
function Onboarding.complete(state: State, step: string): boolean
	if not table.find(Onboarding.Steps, step) or state.Done[step] then
		return false
	end
	state.Done[step] = true
	return true
end

function Onboarding.skip(state: State)
	state.Skipped = true
end

-- The next goal ("Done" when finished, "Skipped" when skipped).
function Onboarding.next(state: State, identitiesOn: boolean): string
	if state.Skipped then
		return "Skipped"
	end
	for _, step in Onboarding.Steps do
		local applies = identitiesOn or (step ~= "Identity" and step ~= "ChoosePath")
		if applies and not state.Done[step] then
			return step
		end
	end
	return "Done"
end

return Onboarding
