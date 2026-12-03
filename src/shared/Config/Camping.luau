--!strict
-- Waygate camping (0.46 GC.A.16). Data only; rules in server Util/CampingRules.
-- Lingering within Radius of a Waygate for NearSeconds (without extracting),
-- or standing still (within StillRadius) near a gate (FarmRadius) for
-- StillSeconds, draws an NPC investigation: nearby guards come to look and
-- the camper gets a legal prompt. Only a Red camper gets law pressure (the
-- constables are called); nobody is forced to extract and neutrals are never
-- hurt. One response per player per CooldownSeconds. [DEFAULT] numbers
-- beyond the 90 s / 25 studs of the requirement (0.46 autonomous design).

return table.freeze({
	Radius = 25,
	NearSeconds = 90,
	FarmRadius = 50,
	StillRadius = 3,
	StillSeconds = 90,
	ResetSeconds = 10, -- away from the gate this long resets the timer
	CooldownSeconds = 120,
	HearRadius = 90, -- guards that come to look
	TickSeconds = 1,
})
