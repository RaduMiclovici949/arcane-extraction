--!strict
-- 0.46 GC.A.11 / M3.6: equipping looted gear during a run. Pure.
-- Allowed only out of combat (10 s after hostile damage taken or dealt, or an
-- accepted cast), never while downed, extracting or once the run is ending,
-- never for Watch officers (issued kit), and never gear above the region's
-- tier (a rare one-tier-higher drop is carried and extracted, not used here).
-- The swap is bag <-> equipped slot; the gear score for the next queue is
-- recomputed from Equipped as always. There is no in-run trade or inspection
-- state (trades happen in hubs), so those cases can't arise.

local RunEquip = {}

RunEquip.CombatSeconds = 10 -- [DEFAULT] GC.A.11

export type State = {
	now: number,
	lastCombat: number?,
	downed: boolean,
	extracting: boolean,
	ending: boolean,
	police: boolean,
	itemTier: number,
	regionTier: number,
}

-- Why the swap is refused now (nil = allowed).
function RunEquip.refusal(state: State): string?
	if state.police then
		return "Watch officers keep their issued kit"
	elseif state.ending then
		return "the run is ending"
	elseif state.extracting then
		return "you are extracting"
	elseif state.downed then
		return "you are downed"
	end
	if state.lastCombat and state.now - state.lastCombat < RunEquip.CombatSeconds then
		local wait = math.ceil(RunEquip.CombatSeconds - (state.now - state.lastCombat))
		return `you are in combat (wait {wait} s)`
	end
	if state.itemTier > state.regionTier then
		return `tier {state.itemTier} gear can't be used in a tier {state.regionTier} region; extract it`
	end
	return nil
end

return RunEquip
