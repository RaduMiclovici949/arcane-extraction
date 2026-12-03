--!strict
-- Waygate camping (0.46 GC.A.16; Config/Camping). Pure, unit-tested.
-- One tracker per player in a run, stepped every tick with the distance to
-- the nearest Waygate and the player's flat position. Returns true when a
-- response is due (at most once per CooldownSeconds); the counters reset then.

local CampingRules = {}

export type Tracker = {
	near: number,
	away: number,
	still: number,
	anchorX: number?,
	anchorZ: number?,
	lastAlertAt: number,
}

function CampingRules.new(): Tracker
	return { near = 0, away = 0, still = 0, anchorX = nil, anchorZ = nil, lastAlertAt = -math.huge }
end

function CampingRules.step(
	tracker: Tracker,
	cfg: any,
	dt: number,
	gateDistance: number,
	x: number,
	z: number,
	now: number,
	extracting: boolean
): boolean
	if extracting then
		-- an extraction channel is the legal use of a gate
		tracker.near, tracker.still, tracker.away = 0, 0, 0
		return false
	end
	if gateDistance <= cfg.Radius then
		tracker.near += dt
		tracker.away = 0
	else
		tracker.away += dt
		if tracker.away >= cfg.ResetSeconds then
			tracker.near = 0
		end
	end
	local ax, az = tracker.anchorX, tracker.anchorZ
	if ax and az and math.sqrt((x - ax) ^ 2 + (z - az) ^ 2) <= cfg.StillRadius then
		tracker.still += dt
	else
		tracker.anchorX, tracker.anchorZ = x, z
		tracker.still = 0
	end
	local camping = tracker.near >= cfg.NearSeconds
		or (tracker.still >= cfg.StillSeconds and gateDistance <= cfg.FarmRadius)
	if camping and now - tracker.lastAlertAt >= cfg.CooldownSeconds then
		tracker.lastAlertAt = now
		tracker.near, tracker.still = 0, 0
		return true
	end
	return false
end

return table.freeze(CampingRules)
