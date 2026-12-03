--!strict
-- Noise (0.3 master design M10.15; 0.4.2 W&S "a sound-only report is a
-- lead"). Pure, unit-tested; NoiseService emits, AIService:Hear reacts.
--
-- Actions make noise with an approved radius (studs): walk 8, sprint 20,
-- force a door 45, breach 80, spells 25 / 60+. Quiet entries (lockpick,
-- key, window) make none. The radius shrinks with the wizard's
-- noiseReduction stat (gear, sets, lineage, path; capped by Config/StatCaps)
-- and halves through walls (no line of sight). A guard who hears a noise
-- walks to where it was made (last heard position) and looks; hearing is
-- never a sighting, so it does not reveal or chase anyone by itself.
--
-- Mapping of spells (Claude 0.46, inside the approved 25 / 60+): quiet
-- single-target kinds 25; area, zone, beam and wall kinds or tier 3+ 60;
-- tier 4 area kinds 80 (the "+").

local StatCaps = require(game:GetService("ReplicatedStorage").Shared.Config.StatCaps)

local Noise = {}

Noise.Radius = table.freeze({
	walk = 8,
	sprint = 20,
	forceDoor = 45,
	breach = 80,
	spell = 25,
	loudSpell = 60,
	thunderousSpell = 80,
	decoy = 30, -- 0.47A False Footsteps: a thrown sound, no wizard at the spot
})
Noise.SprintSpeed = 22 -- studs/s: faster than a walk (brooms, dashes)
Noise.WalkSpeed = 4
Noise.OccludedFactor = 0.5
Noise.MaxReduction = StatCaps.Caps.noiseReduction.max
Noise.InvestigateSeconds = 6

local LOUD_KINDS = table.freeze({ Area = true, Zone = true, Beam = true, Wall = true })

-- Noise kind of a break-in by how it opened (BreakInService `how` text).
function Noise.entryKind(how: string): string?
	if how == "broke into" then
		return "forceDoor"
	elseif how == "blasted open" then
		return "breach"
	end
	return nil -- picked, unlocked, climbed into, knocked open: quiet
end

function Noise.spellKind(spell: { kind: string, tier: number? }): string
	local tier = spell.tier or 1
	if LOUD_KINDS[spell.kind] and tier >= 4 then
		return "thunderousSpell"
	elseif LOUD_KINDS[spell.kind] or tier >= 3 then
		return "loudSpell"
	end
	return "spell"
end

function Noise.movementKind(speed: number): string?
	if speed ~= speed then
		return nil
	elseif speed >= Noise.SprintSpeed then
		return "sprint"
	elseif speed >= Noise.WalkSpeed then
		return "walk"
	end
	return nil
end

-- 0.46 M10.3: weather that muffles sound (Config/World weather ids).
Noise.WeatherFactor = table.freeze({ Rain = 0.8, Thunderstorm = 0.8 } :: { [string]: number })

-- Effective radius of a noise of `kind` made by a wizard with `reduction`
-- in `weather` (nil = clear).
function Noise.radius(kind: string, reduction: number?, weather: string?): number
	local base: number = (Noise.Radius :: any)[kind] or error(`unknown noise kind {kind}`)
	local r = reduction or 0
	if r ~= r then
		r = 0
	end
	local muffle = Noise.WeatherFactor[weather or ""] or 1
	return base * (1 - math.clamp(r, 0, Noise.MaxReduction :: number)) * muffle
end

-- Does a listener `distance` away hear a noise of `radius`?
function Noise.heard(radius: number, distance: number, lineOfSight: boolean): boolean
	if distance ~= distance then
		return false
	end
	local reach = if lineOfSight then radius else radius * Noise.OccludedFactor
	return distance <= reach
end

return table.freeze(Noise)
