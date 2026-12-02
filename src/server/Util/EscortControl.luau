--!strict
-- Who drives an escort cart (0.45, founder F05). Pure: AuthoredFieldEvents
-- feeds it what the server observed each tick; unit-tested in Lune.
--
--   * Only an eligible participant controls the cart: in the run, inside the
--     escort area, and event-ready (checked when taking control).
--   * The driver keeps control while near the cart. Control is released at
--     once on disconnect, leaving the run or the area, or ineligibility, and
--     after `inactiveSeconds` away from the cart.
--   * A released cart holds its position (no reset to the start) and is
--     reassigned to the lowest-id eligible, ready player next to it, so one
--     player can neither stall nor rewind it for everyone.

export type Candidate = {
	eligible: boolean, -- in the run (server-checked) and alive
	ready: boolean, -- event-specific readiness (needed to TAKE control)
	near: boolean, -- within control range of the cart
	inArea: boolean, -- within the escort area
}
export type Config = { inactiveSeconds: number }
export type State = { driver: number?, lastActive: number }

local EscortControl = {}

function EscortControl.new(): State
	return { driver = nil, lastActive = 0 }
end

local function canTake(c: Candidate?): boolean
	return c ~= nil and c.eligible and c.ready and c.near
end

-- A prompt press. False when someone else holds control or the player can't.
function EscortControl.claim(state: State, userId: number, candidate: Candidate, now: number): boolean
	if state.driver ~= nil and state.driver ~= userId then
		return false
	end
	if state.driver == nil and not canTake(candidate) then
		return false
	end
	state.driver = userId
	state.lastActive = now
	return true
end

-- One tick. Returns the driver (or nil) and why the previous one lost control.
function EscortControl.update(
	state: State,
	candidates: { [number]: Candidate },
	now: number,
	config: Config
): (number?, string?)
	local released: string? = nil
	local driver = state.driver
	if driver ~= nil then
		local c = candidates[driver]
		if not c then
			released = "left"
		elseif not c.eligible then
			released = "ineligible"
		elseif not c.inArea then
			released = "away"
		elseif c.near then
			state.lastActive = now
		elseif now - state.lastActive >= config.inactiveSeconds then
			released = "inactive"
		end
		if released then
			state.driver = nil
		end
	end
	if state.driver == nil then
		local best: number? = nil
		for userId, c in candidates do
			if canTake(c) and (best == nil or userId < best) then
				best = userId
			end
		end
		if best ~= nil then
			state.driver = best
			state.lastActive = now
		end
	end
	return state.driver, released
end

return EscortControl
