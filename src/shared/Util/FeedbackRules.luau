--!strict
-- 0.48 WP04 gameplay feedback: pure rules (Config/Feedback; flag Feedback048).
-- Presentation only: every function maps a server fact or a saved setting to
-- what the client draws. Nothing here decides a hit, damage or reward.
--
--   effects(prefs)            the player's effect settings (scale / motion / safe)
--   spell(id)                 school profile + tier look of a Config/Spells id
--   decor(fx, n)              decorative pieces after Effect intensity
--   cue(level, fx)            a telegraph look; critical cues are never reduced
--   gate(cap) / allowFlash    photosensitivity flash cap (per second)
--   outcome(hit, result)      a SpellEnded fact -> hit / blocked / surface / fizzle / ...
--   tellLevel(kind, info)     telegraph hierarchy level (1 Notice .. 4 Deadly)
--   encounter(attrs)          family / personality / boss of an enemy model
--   bossDefeat / event / hazard / broom / station / gatherMotif
--   landing(height, vy)       landing approach cue while flying
--   ackEdges(prev, now)       spells whose local cooldown just started (input acknowledged)
--   appraisalSteps(report)    the staged reveal of an AppraisalReport's real fields
--   craftChanges / newlyDone / rankUps   snapshot transitions (started / ready / collected ...)

local Feedback = require(script.Parent.Parent.Config.Feedback)
local Spells = require(script.Parent.Parent.Config.Spells)
local Enemies047 = require(script.Parent.Parent.Config.Enemies047)
local Events047 = require(script.Parent.Parent.Config.Events047)
local Hazards047 = require(script.Parent.Parent.Config.NaturalHazards047)
local Items = require(script.Parent.Parent.Config.Items)

local FeedbackRules = {}

export type Fx = {
	scale: number, -- decorative multiplier (Effect intensity)
	motion: boolean, -- false under Reduced motion: no moving / pulsing decoration
	safe: boolean, -- photosensitivity safe mode
	captions: boolean, -- sound captions on
}

export type SpellLook = {
	id: string,
	school: string,
	look: Feedback.School,
	tier: number,
	tierLook: Feedback.Tier,
}

export type Cue = {
	level: number,
	id: string,
	glyph: string,
	outlines: number,
	pulseHz: number,
	caption: string?,
	visible: boolean,
}

export type Gate = { times: { number } }

export type Encounter = {
	id: string,
	family: string,
	personality: string,
	reaction: string,
	tell: string,
	boss: boolean,
}

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

function FeedbackRules.effects(prefs: { [string]: any }?): Fx
	local p: { [string]: any } = prefs or {}
	local scale = Feedback.Intensity[p.EffectIntensity :: any] or Feedback.Intensity.Full
	return {
		scale = scale,
		motion = p.ReducedMotion ~= true,
		safe = p.PhotosensitiveSafe == true,
		captions = p.Captions == true,
	}
end

-- Decorative pieces (sparks, embers, trails) after Effect intensity.
function FeedbackRules.decor(fx: Fx, count: number): number
	if count ~= count or count <= 0 then
		return 0
	end
	return math.floor(count * fx.scale + 0.5)
end

---------------------------------------------------------------------------
-- Spells
---------------------------------------------------------------------------

function FeedbackRules.schoolOf(spell: Spells.SpellDef): string
	local element = spell.element
	local school = if element then Feedback.SchoolOfElement[element] else nil
	if school then
		return school
	end
	return "Watch" -- the Watch-issued Police kind (no element)
end

function FeedbackRules.spell(spellId: any): SpellLook?
	if type(spellId) ~= "string" then
		return nil
	end
	local spell = (Spells :: any)[spellId] :: Spells.SpellDef?
	if type(spell) ~= "table" or type(spell.kind) ~= "string" then
		return nil
	end
	local school = FeedbackRules.schoolOf(spell)
	local tier = math.clamp(math.floor(tonumber(spell.tier) or 1), 1, #Feedback.Tiers)
	return {
		id = spellId,
		school = school,
		look = Feedback.Schools[school],
		tier = tier,
		tierLook = Feedback.Tiers[tier],
	}
end

-- A SpellEnded fact. `result` is the optional 6th argument FeedbackService's
-- flag adds (Spells/Projectile): "hit" (the target was affected), "blocked"
-- (struck a body that could not be affected), "surface", "barrier",
-- "expire", "blast" or "reflect". Without it (older server / flag off) the
-- 0.46 `hit` flag only proves a body was struck, never that it was hurt.
local RESULTS = {
	hit = "hit",
	blocked = "blocked",
	surface = "surface",
	barrier = "barrier",
	expire = "fizzle",
	blast = "blast",
	reflect = "reflect",
}
function FeedbackRules.outcome(hit: any, result: any): string
	local mapped = if type(result) == "string" then (RESULTS :: any)[result] else nil
	if mapped then
		return mapped
	end
	return if hit == true then "blocked" else "surface"
end

-- Only a confirmed hit may draw a hit flourish (no false hit or loot signal).
function FeedbackRules.isConfirmedHit(outcome: string): boolean
	return outcome == "hit"
end

-- A non-hit end point close to you: a readable near miss (never a hit signal).
function FeedbackRules.nearMiss(outcome: string, endPoint: Vector3, me: Vector3?, radius: number): boolean
	if outcome == "hit" or outcome == "blast" or not me then
		return false
	end
	return (endPoint - me).Magnitude <= radius
end

-- Local input acknowledgement: a spell whose local cooldown just rose from
-- (about) ready to running was sent by SpellController:TryCast. The server
-- may still reject it (CastRejected), so this is never a confirmation.
function FeedbackRules.ackEdges(prev: { [string]: number }, now: { [string]: number }): { string }
	local out: { string } = {}
	for spellId, remaining in now do
		local before = prev[spellId] or 0
		if remaining > 0.05 and before <= 0.05 then
			table.insert(out, spellId)
		end
	end
	table.sort(out)
	return out
end

-- A shield (ShieldHP attribute) went down: how much it absorbed (0 = none).
function FeedbackRules.absorbed(before: any, after: any): number
	local b = if type(before) == "number" and before == before then before else 0
	local a = if type(after) == "number" and after == after then after else 0
	return math.max(0, b - a)
end

---------------------------------------------------------------------------
-- Telegraphs and photosensitivity
---------------------------------------------------------------------------

function FeedbackRules.tellLevel(
	kind: any,
	info: { rank: number?, elite: boolean?, boss: boolean?, hazard: string? }?
): number
	local i: { rank: number?, elite: boolean?, boss: boolean?, hazard: string? } = info or {}
	local base = if type(kind) == "string" then Feedback.TelegraphBase[kind] else nil
	local level = base or 2
	if i.hazard then
		local row = Feedback.HazardKinds[i.hazard]
		level = if row then row.level else level
	end
	local rank = if type(i.rank) == "number" then i.rank else 1
	if rank >= 3 then
		level += 1
	end
	if rank >= 4 or i.elite == true then
		level += 1
	end
	if i.boss == true then
		level += 1
	end
	return math.clamp(level, 1, #Feedback.Levels)
end

-- A telegraph's look. Critical information (the outline, its glyph and the
-- caption) is never reduced by Effect intensity or Reduced motion: only the
-- pulse stops under Reduced motion, and it is capped at TellPulseCap.
function FeedbackRules.cue(level: number, fx: Fx): Cue
	local l = math.clamp(math.floor(level), 1, #Feedback.Levels)
	local row = Feedback.Levels[l]
	local pulse = if fx.motion and not fx.safe then math.min(row.pulseHz, Feedback.TellPulseCap) else 0
	return {
		level = l,
		id = row.id,
		glyph = row.glyph,
		outlines = row.outlines,
		pulseHz = pulse,
		caption = if l >= row.captionAt then row.caption else nil,
		visible = true,
	}
end

function FeedbackRules.gate(): Gate
	return { times = {} }
end

-- One flash at `now` (seconds). Allowed while fewer than the cap flashed in
-- the last second (3 normally, 1 in safe mode). A refused flash is drawn as
-- a soft mark instead (FeedbackRules.flashStyle), so no information is lost.
function FeedbackRules.allowFlash(gate: Gate, now: number, fx: Fx): boolean
	local cap = if fx.safe then Feedback.Flash.SafeMaxPerSecond else Feedback.Flash.MaxPerSecond
	local kept: { number } = {}
	for _, t in gate.times do
		if now - t < 1 then
			table.insert(kept, t)
		end
	end
	gate.times = kept
	if #kept >= cap then
		return false
	end
	table.insert(kept, now)
	return true
end

-- How a flash is drawn: white core only when allowed and not in safe mode.
function FeedbackRules.flashStyle(fx: Fx, allowed: boolean): { white: boolean, transparency: number }
	if not allowed then
		return { white = false, transparency = 0.8 }
	end
	if fx.safe then
		return { white = false, transparency = Feedback.Flash.SafeMinTransparency }
	end
	return { white = true, transparency = 0.15 }
end

---------------------------------------------------------------------------
-- Encounters, events, hazards
---------------------------------------------------------------------------

local function familyRow(family: string): any
	return Feedback.Families[family]
end

-- An enemy model's attributes (EnemyType, AuthoredEnemyId, EncounterId).
function FeedbackRules.encounter(attrs: { [string]: any }): Encounter?
	local authored = attrs.AuthoredEnemyId
	local enemyType = attrs.EnemyType
	local encounterId = attrs.EncounterId
	local id: string? = nil
	local family: string? = nil
	if type(authored) == "string" then
		local row = (Enemies047.CatalogById :: any)[authored] or (Enemies047.ById :: any)[authored]
		if row then
			id, family = authored, row.family
		end
	end
	if not family and type(enemyType) == "string" then
		local row = (Enemies047.ById :: any)[enemyType]
		if row then
			id, family = enemyType, row.family
		elseif Feedback.LegacyGuards[enemyType] then
			id, family = enemyType, Feedback.LegacyGuards[enemyType]
		end
	end
	local boss = type(encounterId) == "string" and Feedback.BossDefeats[encounterId] ~= nil
	if boss then
		id = encounterId
		family = family or "guardian"
	end
	if not id or not family then
		return nil
	end
	local look = familyRow(family :: string)
	if not look then
		return nil
	end
	local personality = look.personality
	if type(enemyType) == "string" and Feedback.Territorial[enemyType] then
		personality = "Territorial"
	end
	return {
		id = id :: string,
		family = family :: string,
		personality = personality,
		reaction = look.reaction,
		tell = look.tell,
		boss = boss,
	}
end

function FeedbackRules.bossDefeat(encounterId: any): { style: string, color: Color3 }?
	return if type(encounterId) == "string" then Feedback.BossDefeats[encounterId] else nil
end

-- A boss phase attribute change: a transition only when it goes up (a reset
-- back to phase 1 is not a moment).
function FeedbackRules.phaseUp(before: any, after: any): boolean
	return type(before) == "number" and type(after) == "number" and after > before
end

-- An authored event folder (workspace.AuthoredEvents): ActivityId + District.
-- 0.47 events use their GDE id; the 0.46 events (EV1-14) are found through
-- Events047.Existing (event + district -> runtime "EVn.R").
function FeedbackRules.event(
	activityId: any,
	district: any
): { runtime: string, kind: string, motif: string, color: Color3 }?
	if type(activityId) ~= "string" then
		return nil
	end
	local def = (Events047.ById :: any)[activityId]
	if def then
		local row = Feedback.EventKinds[def.kind]
		return if row then { runtime = activityId, kind = def.kind, motif = row.motif, color = row.color } else nil
	end
	local kind = Feedback.ExistingEvents[activityId]
	if not kind then
		return nil
	end
	local runtime = activityId
	for _, existing in Events047.Existing do
		if existing.event == activityId and (district == nil or existing.district == district) then
			runtime = existing.runtime
			break
		end
	end
	local row = Feedback.EventKinds[kind]
	return { runtime = runtime, kind = kind, motif = row.motif, color = row.color }
end

-- Bible event candidate "EVn:R" -> runtime id (Events047.Existing), else the id.
function FeedbackRules.candidateEvent(source: string): string?
	for _, existing in Events047.Existing do
		if existing.source == source then
			return existing.runtime
		end
	end
	return if (Events047.ById :: any)[source] then source else nil
end

function FeedbackRules.hazard(hazardId: any): { level: number, motif: string, name: string }?
	local def = if type(hazardId) == "string" then (Hazards047.ById :: any)[hazardId] else nil
	local row = def and Feedback.HazardKinds[def.kind]
	if not row then
		return nil
	end
	return { level = row.level, motif = row.motif, name = def.name }
end

---------------------------------------------------------------------------
-- Traversal
---------------------------------------------------------------------------

function FeedbackRules.broom(broomId: any): { trail: string, color: Color3 }
	return (if type(broomId) == "string" then Feedback.Brooms[broomId] else nil)
		or Feedback.Brooms[Feedback.DefaultBroom]
end

-- Height above ground and vertical speed (studs/s, negative = down).
function FeedbackRules.landing(height: number, vy: number): string
	local f = Feedback.Flight
	if height ~= height or height > f.ApproachStuds or vy > -f.DescendSpeed then
		return "none"
	end
	return if height <= f.ImminentStuds then "imminent" else "approach"
end

---------------------------------------------------------------------------
-- Production
---------------------------------------------------------------------------

function FeedbackRules.station(name: any): { motif: string, color: Color3 }
	return (if type(name) == "string" then Feedback.Stations[name] else nil)
		or Feedback.Stations[Feedback.DefaultStation]
end

function FeedbackRules.gatherMotif(itemId: any): string
	local template = if type(itemId) == "string" then (Items :: any)[itemId] else nil
	local material = template and template.materialId
	return (if type(material) == "string" then Feedback.Gather[material] else nil) or Feedback.DefaultGather
end

-- The staged appraisal reveal: only fields the report really carries, in
-- Config order. Never invents a value (an absent field is skipped).
function FeedbackRules.appraisalSteps(report: any): { { field: string, value: any } }
	local out: { { field: string, value: any } } = {}
	if type(report) ~= "table" then
		return out
	end
	for _, field in Feedback.Appraisal.Order do
		local value = report[field]
		local present = value ~= nil and (value ~= false or field == "tradable")
		if present then
			table.insert(out, { field = field, value = value })
		end
	end
	return out
end

-- CraftJobs snapshots ({ [facility] = { recipe, endsAt } }): what changed.
-- started = a new job; collected = it is gone (claimed into the stash).
-- Readiness follows the client clock (readyNow).
function FeedbackRules.craftChanges(
	prev: { [string]: any },
	nextJobs: { [string]: any }
): { { facility: string, stage: string } }
	local out: { { facility: string, stage: string } } = {}
	for facility, job in nextJobs do
		local before = prev[facility]
		if
			type(job) == "table"
			and (type(before) ~= "table" or before.recipe ~= job.recipe or before.endsAt ~= job.endsAt)
		then
			table.insert(out, { facility = facility, stage = "started" })
		end
	end
	for facility in prev do
		if nextJobs[facility] == nil then
			table.insert(out, { facility = facility, stage = "collected" })
		end
	end
	table.sort(out, function(a, b)
		return a.facility < b.facility
	end)
	return out
end

-- A job crossing its end time between two checks (client clock).
function FeedbackRules.readyNow(job: any, before: number, now: number): boolean
	local endsAt = type(job) == "table" and tonumber(job.endsAt) or nil
	return endsAt ~= nil and endsAt > before and endsAt <= now
end

-- Research `done` (a set { [id] = true } or a list { id }): ids new in `nextDone`.
local function asSet(done: any): { [string]: boolean }
	local set: { [string]: boolean } = {}
	if type(done) ~= "table" then
		return set
	end
	for k, v in done do
		if type(k) == "string" and v then
			set[k] = true
		elseif type(v) == "string" then
			set[v] = true
		end
	end
	return set
end
function FeedbackRules.newlyDone(prevDone: any, nextDone: any): { string }
	local before, after = asSet(prevDone), asSet(nextDone)
	local out: { string } = {}
	for id in after do
		if not before[id] then
			table.insert(out, id)
		end
	end
	table.sort(out)
	return out
end

-- ProfessionSnapshot tracks: a rank that went up (a real, settled milestone).
function FeedbackRules.rankUps(prev: any, nextTracks: any): { { key: string, name: string, rank: number } }
	local out: { { key: string, name: string, rank: number } } = {}
	if type(prev) ~= "table" or type(nextTracks) ~= "table" then
		return out
	end
	local before: { [string]: number } = {}
	for _, track in prev do
		if type(track) == "table" and type(track.key) == "string" and type(track.rank) == "number" then
			before[track.key] = track.rank
		end
	end
	for _, track in nextTracks do
		if type(track) == "table" and type(track.key) == "string" and type(track.rank) == "number" then
			local was = before[track.key]
			if was and track.rank > was then
				table.insert(out, { key = track.key, name = tostring(track.name or track.key), rank = track.rank })
			end
		end
	end
	return out
end

return FeedbackRules
