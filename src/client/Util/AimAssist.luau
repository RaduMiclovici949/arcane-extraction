--!strict
-- Touch aim assist (0.3 completion, WP8). Pure, unit-tested. Picks the
-- valid target whose SCREEN position is nearest the aim point, within a
-- radius (pixels). Intent only: the server still validates the cast; this
-- never reveals hidden targets (callers pass only what's on screen).

local AimAssist = {}

AimAssist.RadiusPixels = 90

export type Candidate = { screen: Vector2, world: Vector3, onScreen: boolean }

function AimAssist.pick(candidates: { Candidate }, aim: Vector2, radius: number?): Vector3?
	local best: Vector3? = nil
	local bestDistance = radius or AimAssist.RadiusPixels
	for _, candidate in candidates do
		if candidate.onScreen then
			local distance = (candidate.screen - aim).Magnitude
			if distance <= bestDistance then
				bestDistance = distance
				best = candidate.world
			end
		end
	end
	return best
end

return AimAssist
