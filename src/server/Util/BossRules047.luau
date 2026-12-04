--!strict
-- 0.47 E02 boss rules (Config/Bosses047). Pure, unit-tested
-- (tests/Bosses047.spec). Runtime: Util/BossArena047 + EncounterService.
--   * phase thresholds: health stops at the threshold (no phase skip),
--   * marked hazard zones (offsets from the arena center, XZ plane),
--   * the boss challenge: every phase's mechanic receipt + no hit from a
--     marked phase hazard, per player, cleared with the failed attempt,
--   * summon gate (a verified regional clue) and wandering single instance.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Bosses047 = require(ReplicatedStorage.Shared.Config.Bosses047)
local ExploreRules = require(ReplicatedStorage.Shared.Util.ExploreRules)

local Rules = {}

-- [DEFAULT] (0.47 autonomous design) zone geometry, studs
Rules.LaneWidth = 10
Rules.LaneLength = 56
Rules.CellSize = 12 -- 3 x 3 grid around the center
Rules.FloodRadius = 32
Rules.IslandAt = Vector3.new(20, 0, 0)

---------------------------------------------------------------------------
-- Arena exit (0.47 E OB-E-31)
---------------------------------------------------------------------------

-- The built exit room a new boss's recovery lane and permanent gate lead
-- toward: its bible `exit` "<site id>.<room id>" in Config/Exploration047.
-- Returns (room center, site) or (nil, reason) when the site or its room is
-- not built: the caller then fails closed (no arena, no start; never a
-- default direction). Pure.
function Rules.exitRoom(boss: Bosses047.Boss, siteById: { [string]: any }): (Vector3?, any)
	local siteId, roomId = string.match(boss.exit or "", "^(.+)%.([%w_]+)$")
	if not siteId or not roomId then
		return nil, `{boss.id}: malformed exit "{tostring(boss.exit)}"`
	end
	local site = siteById[siteId]
	if not site then
		return nil, `{boss.id}: exit site {siteId} is not built`
	end
	for _, room in site.rooms or {} do
		if room.id == roomId then
			return room.at, site
		end
	end
	return nil, `{boss.id}: exit site {siteId} has no "{roomId}" room`
end

-- Unit XZ direction from `center` toward `target` (nil when they coincide).
function Rules.flatDirection(center: Vector3, target: Vector3): Vector3?
	local flat = Vector3.new(target.X - center.X, 0, target.Z - center.Z)
	return if flat.Magnitude > 0.5 then flat.Unit else nil
end

---------------------------------------------------------------------------
-- Phases
---------------------------------------------------------------------------

-- The health fraction a phase ends at (phase 3: 0 = defeat).
function Rules.threshold(boss: Bosses047.Boss, phase: number): number
	local def = boss.phases[math.clamp(phase, 1, 3)]
	return def.threshold
end

-- After a hit: (health fraction to keep, did the phase end?). A phase never
-- ends below its threshold, so one big hit cannot skip a phase.
function Rules.clamp(boss: Bosses047.Boss, phase: number, fraction: number): (number, boolean)
	if phase >= 3 then
		return fraction, false
	end
	local threshold = Rules.threshold(boss, phase)
	if fraction ~= fraction or fraction <= threshold then
		return threshold, true
	end
	return fraction, false
end

---------------------------------------------------------------------------
-- Zones (offset = position - arena center)
---------------------------------------------------------------------------

export type Zone = {
	kind: "lane" | "wedge" | "cell" | "ring" | "disc" | "flood",
	index: number?, -- lane / wedge / cell
	count: number?, -- lanes / wedges
	inner: number?,
	outer: number?,
	center: Vector3?, -- disc
}

local function flat(offset: Vector3): Vector3
	return Vector3.new(offset.X, 0, offset.Z)
end

-- X of lane `index` of `count` (centered on the arena).
function Rules.laneX(index: number, count: number): number
	return (index - (count + 1) / 2) * Rules.LaneWidth
end

-- XZ center of grid cell 1..9 (row-major).
function Rules.cellCenter(index: number): Vector3
	local row, col = math.floor((index - 1) / 3), (index - 1) % 3
	return Vector3.new((col - 1) * Rules.CellSize, 0, (row - 1) * Rules.CellSize)
end

function Rules.inZone(zone: Zone, offset: Vector3): boolean
	local o = flat(offset)
	local d = o.Magnitude
	if zone.kind == "lane" then
		local x = Rules.laneX(zone.index :: number, zone.count :: number)
		return math.abs(o.X - x) < Rules.LaneWidth / 2 and math.abs(o.Z) < Rules.LaneLength / 2
	elseif zone.kind == "wedge" then
		if d > Bosses047.ArenaRadius * 0.6 then
			return false
		end
		local angle = math.atan2(o.Z, o.X) % (2 * math.pi)
		local size = 2 * math.pi / (zone.count :: number)
		return math.floor(angle / size) + 1 == zone.index
	elseif zone.kind == "cell" then
		local c = Rules.cellCenter(zone.index :: number)
		return math.abs(o.X - c.X) < Rules.CellSize / 2 and math.abs(o.Z - c.Z) < Rules.CellSize / 2
	elseif zone.kind == "ring" then
		return d >= (zone.inner :: number) and d <= (zone.outer :: number)
	elseif zone.kind == "disc" then
		return (o - flat(zone.center or Vector3.zero)).Magnitude <= (zone.outer :: number)
	elseif zone.kind == "flood" then
		return d <= Rules.FloodRadius and (o - Rules.IslandAt).Magnitude > (zone.inner :: number)
	end
	return false
end

function Rules.inAny(zones: { Zone }, offset: Vector3): boolean
	for _, zone in zones do
		if Rules.inZone(zone, offset) then
			return true
		end
	end
	return false
end

-- `count` distinct indices out of 1..n.
local function pick(rng: Random, n: number, count: number): { number }
	local pool: { number } = {}
	for i = 1, n do
		table.insert(pool, i)
	end
	local out: { number } = {}
	for _ = 1, math.min(count, n) do
		table.insert(out, table.remove(pool, rng:NextInteger(1, #pool)) :: number)
	end
	table.sort(out)
	return out
end

-- The zones one firing of a hazard marks.
function Rules.hazardZones(hazard: Bosses047.Hazard, rng: Random): { Zone }
	local zones: { Zone } = {}
	if hazard.kind == "lanes" then
		local of = hazard.of or 3
		for _, index in pick(rng, of, hazard.marked or 1) do
			table.insert(zones, { kind = "lane", index = index, count = of })
		end
	elseif hazard.kind == "squares" then
		for _, index in pick(rng, 9, hazard.marked or 3) do
			table.insert(zones, { kind = "cell", index = index })
		end
	elseif hazard.kind == "ring" then
		table.insert(zones, { kind = "ring", inner = hazard.inner or 0, outer = hazard.outer or 10 })
	elseif hazard.kind == "pulse" then
		table.insert(zones, { kind = "disc", outer = hazard.radius or 10, center = Vector3.zero })
	elseif hazard.kind == "flood" then
		table.insert(zones, { kind = "flood", inner = hazard.island or 8 })
	end
	return zones
end

-- One round of a path mechanic: the lit safe zones and the marked rest.
function Rules.pathRound(mechanic: Bosses047.Mechanic, rng: Random): ({ Zone }, { Zone })
	local shape = mechanic.shape or "lanes"
	local count = mechanic.count or 3
	local safeCount = if shape == "grid" then mechanic.safe or 3 else 1
	local n = if shape == "grid" then 9 else count
	local safeSet: { [number]: boolean } = {}
	for _, index in pick(rng, n, safeCount) do
		safeSet[index] = true
	end
	local kind: "lane" | "wedge" | "cell" = if shape == "grid"
		then "cell"
		elseif shape == "wedge" then "wedge"
		else "lane"
	local safe: { Zone }, marked: { Zone } = {}, {}
	for index = 1, n do
		table.insert(if safeSet[index] then safe else marked, { kind = kind, index = index, count = count })
	end
	return safe, marked
end

---------------------------------------------------------------------------
-- Challenge (per encounter attempt, server memory; never saved)
---------------------------------------------------------------------------

export type Challenge = {
	mechanics: { [number]: { [number]: boolean } }, -- userId -> phase -> receipt
	hits: { [number]: boolean }, -- userId -> hit by a marked phase hazard
}

function Rules.newChallenge(): Challenge
	return { mechanics = {}, hits = {} }
end

-- A phase-specific mechanic receipt (once per phase and player).
function Rules.recordMechanic(state: Challenge, userId: number, phase: number)
	local row = state.mechanics[userId] or {}
	state.mechanics[userId] = row
	row[phase] = true
end

function Rules.recordHit(state: Challenge, userId: number)
	state.hits[userId] = true
end

-- A full wipe: the failed attempt's receipts and hits are cleared.
function Rules.resetChallenge(state: Challenge)
	table.clear(state.mechanics)
	table.clear(state.hits)
end

function Rules.passed(state: Challenge, userId: number): boolean
	local row = state.mechanics[userId]
	return row ~= nil and row[1] == true and row[2] == true and row[3] == true and not state.hits[userId]
end

-- The eligible contributors who passed, each verified on their own.
function Rules.challengers(state: Challenge, eligible: { number }): { [number]: boolean }
	local out: { [number]: boolean } = {}
	for _, userId in eligible do
		if Rules.passed(state, userId) then
			out[userId] = true
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Summon contracts
---------------------------------------------------------------------------

-- The clues that verify a summon: the explored secrets of its ritual
-- district, else every explored secret of the boss's region.
function Rules.clueSecrets(summon: Bosses047.Summon, secrets: { any }): { string }
	local district = string.match(summon.ritual, "^GDE%.Ritual%.(%a%.D%d+)$") or ""
	local region = string.sub(district, 1, 1)
	local own: { string }, regional: { string } = {}, {}
	for _, secret in secrets do
		if secret.district == district then
			table.insert(own, secret.id)
		end
		if secret.region == region then
			table.insert(regional, secret.id)
		end
	end
	table.sort(own)
	table.sort(regional)
	return if #own > 0 then own else regional
end

-- Does this save hold a verified clue for the summon? (the one discovery
-- predicate, ExploreRules.discovered)
function Rules.hasClue(data: any, clues: { string }): boolean
	for _, secretId in clues do
		if ExploreRules.discovered(data, secretId) then
			return true
		end
	end
	return false
end

---------------------------------------------------------------------------
-- Wandering variants
---------------------------------------------------------------------------

-- May this wandering variant start? One active wanderer per region, never
-- while its boss already runs (permanent or wandering), only in its own
-- region's server, and only once the boss's respawn time has passed.
function Rules.canWander(
	variant: Bosses047.Wandering,
	regionId: string?,
	runningBosses: { [string]: boolean },
	wanderingRegions: { [string]: boolean },
	respawnReady: boolean
): (boolean, string?)
	if regionId ~= variant.region then
		return false, "region"
	elseif wanderingRegions[variant.region] then
		return false, "active"
	elseif runningBosses[variant.boss] then
		return false, "running"
	elseif not respawnReady then
		return false, "respawn"
	end
	return true, nil
end

-- The Config/Cosmetics title a passed challenge grants: a new boss's own
-- `title`, an inherited boss's bible title (0.47 E catalogue audit), else nil
-- (event and quest bosses have no challenge).
function Rules.challengeTitle(defId: string): string?
	local boss = Bosses047.ById[defId]
	return if boss then boss.title else Bosses047.InheritedTitles[defId]
end

return table.freeze(Rules)
