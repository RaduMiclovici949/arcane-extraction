--!strict
-- Touch aim assist (0.3 completion, WP8). Pure, unit-tested. Picks the
-- valid target whose SCREEN position is nearest the aim point, within a
-- radius (pixels). Intent only: the server still validates the cast; this
-- never reveals hidden targets (callers pass only what's on screen).
--
-- 0.48 (FA-0.48-02, contract C-TGT): folded into the adaptive targeting
-- system. With Targeting048 on, InputController no longer snaps through
-- pick(); TargetingController owns the assistance (Shared/Util/TargetSelect)
-- and uses pickIndex() only for touch tap-to-lock (which on-screen target
-- did the tap land on). With the flag off, pick() is the 0.3 behaviour.

local AimAssist = {}

AimAssist.RadiusPixels = 90

export type Candidate = { screen: Vector2, world: Vector3, onScreen: boolean }

-- Index of the on-screen candidate nearest `aim` within `radius`, or nil.
function AimAssist.pickIndex(candidates: { Candidate }, aim: Vector2, radius: number?): number?
	local best: number? = nil
	local bestDistance = radius or AimAssist.RadiusPixels
	for index, candidate in candidates do
		if candidate.onScreen then
			local distance = (candidate.screen - aim).Magnitude
			if distance <= bestDistance then
				bestDistance = distance
				best = index
			end
		end
	end
	return best
end

function AimAssist.pick(candidates: { Candidate }, aim: Vector2, radius: number?): Vector3?
	local index = AimAssist.pickIndex(candidates, aim, radius)
	return if index then candidates[index].world else nil
end

return AimAssist
