--!strict
-- How far a character may legally move between two server samples
-- (0.25 WP5). Pure (unit-tested); MovementGuardService applies it.
--
-- Characters are client-simulated (responsive movement); the server only
-- checks that the distance covered since the last accepted position fits the
-- player's current mode:
--   walk / climb : Humanoid.WalkSpeed (already includes Haste, Slow, Cat form)
--   broom        : "BroomSpeed" attribute while "Flying" (BroomService)
--   granted      : a server-issued burst (knockback, impulses) for a short window
-- Falling is never limited (gravity, knockback down, jumping off the tower);
-- rising is limited to jump height or the broom / granted climb speed.
-- `slack` and `allowance` absorb latency, physics jitter and streaming, so one
-- odd sample never triggers anything (the guard also needs several in a row).

export type State = {
	walkSpeed: number,
	flying: boolean,
	broomSpeed: number,
	jumpHeight: number,
	grantSpeed: number, -- 0 when no grant is active
}

export type Limits = { horizontal: number, rise: number, slack: number, allowance: number, jump: number }

local MovementEnvelope = {}

MovementEnvelope.SLACK = 1.5 -- x speed
MovementEnvelope.ALLOWANCE = 12 -- studs, for latency / jitter
MovementEnvelope.BROOM_CLIMB = 0.6 -- Config/Brooms VerticalSpeed

local function finite(value: number, fallback: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value < 0 then
		return fallback
	end
	return value
end

function MovementEnvelope.limits(state: State): Limits
	local walk = finite(state.walkSpeed, 16)
	local broom = if state.flying then finite(state.broomSpeed, 0) else 0
	local grant = finite(state.grantSpeed, 0)
	return {
		horizontal = math.max(walk, broom, grant),
		rise = math.max(broom * MovementEnvelope.BROOM_CLIMB, grant),
		jump = finite(state.jumpHeight, 7.2),
		slack = MovementEnvelope.SLACK,
		allowance = MovementEnvelope.ALLOWANCE,
	}
end

-- Is moving from `from` to `to` in `seconds` legal under `limits`?
-- Returns (ok, horizontal distance, horizontal allowed).
function MovementEnvelope.check(from: Vector3, to: Vector3, seconds: number, limits: Limits): (boolean, number, number)
	local dt = math.max(0, finite(seconds, 0))
	local offset = to - from
	local horizontal = Vector3.new(offset.X, 0, offset.Z).Magnitude
	local allowedHorizontal = limits.horizontal * dt * limits.slack + limits.allowance
	local allowedRise = limits.rise * dt * limits.slack + limits.jump + limits.allowance
	local ok = horizontal <= allowedHorizontal and offset.Y <= allowedRise
	if offset.X ~= offset.X or offset.Y ~= offset.Y or offset.Z ~= offset.Z then
		ok = false -- NaN position
	end
	return ok, horizontal, allowedHorizontal
end

return MovementEnvelope
