--!strict
-- 0.47 F professions: pure rules of gathering (Config/Gathering047). No
-- engine calls; GatherService runs them, tests/Professions047F pins them.
--   access       nodes stand at commission sites: lawful with a district
--                permit / an active district commission; else theft (a Ghost
--                confirms it through CrimeConsentService and turns Red first;
--                a Red player may); the Watch never gathers
--   quality      seeded once per node spawn from the server's own Random
--                (the item condition code), never by the client, never
--                rerolled by reconnecting (it belongs to the spawn)
--   duration     GatherSeconds x the gear stat gatherTime (OB-F-23), clamped
--                to [0.70, 2]
--   work         the extra bible conditions of a work source (see the
--                Config/Gathering047 header)

local Shared = game:GetService("ReplicatedStorage").Shared
local Gathering = require(Shared.Config.Gathering047)

local GatherRules = {}

export type Access = "lawful" | "crime" | "refused"
export type Who = { police: boolean, red: boolean, ghost: boolean, permit: boolean }

-- How gathering at a site of `siteAccess` stands for this player.
function GatherRules.access(siteAccess: string, who: Who): Access
	if who.police then
		return "refused"
	end
	if siteAccess == "public" or who.permit then
		return "lawful"
	end
	if who.red or who.ghost then
		return "crime"
	end
	return "refused"
end

-- Seeded quality of one node spawn (a condition code).
function GatherRules.quality(rng: Random): string
	local total = 0
	for _, q in Gathering.Qualities do
		total += q.weight
	end
	local roll = rng:NextNumber() * total
	for _, q in Gathering.Qualities do
		roll -= q.weight
		if roll < 0 then
			return q.code
		end
	end
	return Gathering.Qualities[#Gathering.Qualities].code
end

-- Hold seconds of a gather with the gear multiplier `gatherTime`.
function GatherRules.duration(base: number, gatherTime: any): number
	local mult = if type(gatherTime) == "number" and gatherTime == gatherTime then gatherTime else 1
	return base * math.clamp(mult, 0.7, 2)
end

-- District water at ebb (the tide cycle of the secret puzzles: 60 s of 120).
function GatherRules.ebb(now: number): boolean
	return now % 120 < 60
end

export type WorkState = {
	now: number,
	weather: string?, -- Workspace "Weather" (nil = no weather system: clear sky)
	eventHere: boolean, -- a world event runs in this district
	sinceDamage: number, -- seconds since the player last took damage
}

-- Why a work source can't be worked now (Strings key), or nil.
function GatherRules.workRefusal(work: Gathering.Work, s: WorkState): string?
	local weather = s.weather or "Clear"
	if work.dry and not work.rack and Gathering.WetWeather[weather] then
		return "Gather.NeedsDryWeather"
	end
	if work.ebb and not GatherRules.ebb(s.now) then
		return "Gather.NeedsEbb"
	end
	if work.weather and not table.find(work.weather, weather) and not s.eventHere then
		return "Gather.NeedsWeather"
	end
	if work.task and s.sinceDamage < Gathering.CombatWindow then
		return "Gather.NotSafe"
	end
	return nil
end

-- Which profession a work source credits (Config/Professions047.Sources).
function GatherRules.workTrack(work: Gathering.Work): string
	return if work.task then "Task" else "Gather"
end

-- Offsets of `count` nodes along the long axis of a room of `size`.
function GatherRules.layout(size: Vector3, count: number): { Vector3 }
	local out: { Vector3 } = {}
	local alongZ = size.Z >= size.X
	local span = math.max(0, (if alongZ then size.Z else size.X) - 4)
	for i = 1, count do
		local t = if count == 1 then 0 else (i - 1) / (count - 1) - 0.5
		local d = t * math.min(span, 4 * (count - 1))
		table.insert(out, if alongZ then Vector3.new(0, 0, d) else Vector3.new(d, 0, 0))
	end
	return out
end

return GatherRules
