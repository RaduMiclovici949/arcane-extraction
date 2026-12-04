--!strict
-- 0.47 E03 district events and chains: the rules. Pure, unit-tested
-- (tests/Events047.spec). Data: Config/Events047; tuning: Config/World
-- DistrictEvents; runtime: WorldService + server Util/DistrictEventField047.
--
--   ids        runtimeId("EV1:H") = "EV1.H" (the 28 existing variants keep
--              their own runtime, AuthoredFieldEvents); the 52 new ids are
--              the bible ids. allVariantIds() = all 80, unique.
--   schedule   schedulerDefs(region) feeds the EXISTING scheduler
--              (Util/EventScheduler): district events in the Minor track,
--              chains in the Major track. ready() decides at start time; a
--              planned event that is not ready is replaced by
--              EventScheduler.resolve (no second scheduler).
--   ready      not already running, none of its sites busy; anomaly-trigger
--              events only while their region's anomaly weather shows; a
--              chain only after BOTH predecessors RESOLVED on this server
--              (bible trigger "success or failure"; 0.47 E seams OB-E-10;
--              each outcome is consumed when the chain starts).
--   origins    the chain's per-phase state = its predecessor's outcome:
--              a phase whose predecessor failed needs ChainFailedExtra more
--              targets (the manifestation spread there).
--   instance   Active (phase n of m) -> Succeeded | Failed -> Ended.
--              commit() is the only way to progress: one committed, verified
--              target per call, each target once, phase targets in order
--              where the verb needs it. Nothing is credited for presence.
--              tick() fails on timeout or an empty server (cleanup at once)
--              and ends the aftermath; close() = server closing.
--   aftermath  success: the district route(s) restored for RouteRestoredSeconds;
--              failure: a marked hazard (with a safe detour) for HazardSeconds
--              in the event's district (chains: the second district).
--   settle     once per instance: the committed contributors, sorted, and
--              whether the reward is earned (success only).

local Events047 = require(script.Parent.Parent.Config.Events047)
local World = require(script.Parent.Parent.Config.World)
local Modifiers = require(script.Parent.Parent.Config.ExpeditionModifiers)

export type Def = Events047.Def
export type History = { [string]: { outcome: string, at: number, consumed: boolean } }
export type ReadyContext = {
	history: History,
	running: { [string]: boolean }, -- event ids running now
	busySites: { [string]: boolean }, -- site ids used by running events
	weather: string?,
}
export type Instance = {
	id: string,
	eventId: string,
	state: string, -- "Active" | "Succeeded" | "Failed" | "Ended"
	reason: string?, -- failure: "timeout" | "empty" | "closed"
	phase: number,
	startsAt: number,
	endsAt: number,
	players: number,
	required: number, -- targets the current phase needs
	done: number, -- targets of the current phase completed
	targets: { [string]: number }, -- current phase target -> who completed it
	passes: { [string]: { count: number, at: number } }, -- purification nodes
	contributions: { [number]: number }, -- userId -> committed actions
	lockouts: { [number]: number }, -- userId -> may inspect again at
	origins: { string }?, -- chains: predecessor outcome per phase ("success" | "failure")
	quietSince: number?,
	aftermathUntil: number?,
	settled: boolean,
}
export type Effect = { district: string, state: string, seconds: number, site: string }

local Tuning = World.DistrictEvents
local DistrictEvents = {}

DistrictEvents.Verbs = Events047.Kinds -- the eight phase verbs = the eight kinds
-- verbs whose targets must be completed in order (marker 1, 2, ...)
local ORDERED: { [string]: boolean } = { traversal = true }
-- verbs whose count never scales with players
local FIXED: { [string]: boolean } = { investigation = true, escort = true }

-- "EV1:H" -> "EV1.H"; nil for anything that is not an EVn:<region> key.
function DistrictEvents.runtimeId(sourceKey: string): string?
	local event, region = string.match(sourceKey, "^(EV%d+):([HSMA])$")
	return if event and region then `{event}.{region}` else nil
end

-- All 80 runtime ids: the 28 existing variants (EVn.<region>) + the 52 new.
function DistrictEvents.allVariantIds(): { string }
	local out: { string } = {}
	for _, row in Events047.Existing do
		table.insert(out, row.runtime)
	end
	for _, def in Events047.List do
		table.insert(out, def.id)
	end
	return out
end

-- "GDE.Site.H.D01.1" -> "H.D01"
function DistrictEvents.siteDistrict(siteId: string): string?
	return string.match(siteId, "^GDE%.Site%.([HSMA]%.D%d+)%.")
end

-- The weather that carries a region's anomaly (Config/ExpeditionModifiers
-- AnomalyWatch: the same weather WorldService shows during that modifier).
function DistrictEvents.anomalyWeather(region: string, anomaly: string?): string?
	local rows: { Modifiers.Modifier } = Modifiers.ByRegion[region] or {}
	for _, row in rows do
		if row.kind == "AnomalyWatch" and (anomaly == nil or row.condition == anomaly) then
			return row.weather
		end
	end
	return nil
end

-- Definitions for Util/EventScheduler.plan, one region.
function DistrictEvents.schedulerDefs(region: string): { any }
	local out: { any } = {}
	for _, def in Events047.List do
		if def.region == region then
			local minutes = def.seconds / 60
			table.insert(out, {
				id = def.id,
				size = if def.chain then "Major" else "Minor",
				weight = if def.chain then Tuning.ChainWeight else Tuning.EventWeight,
				minutes = { min = minutes, max = minutes },
				enabled = true,
			})
		end
	end
	return out
end

function DistrictEvents.sitesOf(def: Def): { string }
	local out: { string } = {}
	for _, phase in def.phases do
		if not table.find(out, phase.site) then
			table.insert(out, phase.site)
		end
	end
	return out
end

-- Can `def` start now? Returns (ok, reason).
function DistrictEvents.ready(def: Def, ctx: ReadyContext): (boolean, string?)
	if ctx.running[def.id] then
		return false, "running"
	end
	for _, site in DistrictEvents.sitesOf(def) do
		if ctx.busySites[site] then
			return false, "site busy"
		end
	end
	if def.trigger == "anomaly" then
		local weather = DistrictEvents.anomalyWeather(def.region, def.anomaly)
		if weather == nil or ctx.weather ~= weather then
			return false, "no anomaly"
		end
	end
	if def.chain then
		local predecessors: { string } = def.predecessors or {}
		for _, predecessor in predecessors do
			local record = ctx.history[predecessor]
			-- resolved = a success or a failure (bible trigger), not yet used
			if not record or (record.outcome ~= "success" and record.outcome ~= "failure") or record.consumed then
				return false, "predecessors"
			end
		end
	end
	return true, nil
end

-- A chain's per-phase state: the outcome of the predecessor that phase
-- continues (phase i <- predecessors[i]). nil for a district event.
function DistrictEvents.origins(def: Def, history: History): { string }?
	if not def.chain then
		return nil
	end
	local out: { string } = {}
	local predecessors: { string } = def.predecessors or {}
	for i, predecessor in predecessors do
		local record = history[predecessor]
		out[i] = if record and record.outcome == "failure" then "failure" else "success"
	end
	return out
end

-- Targets of phase `index` with the chain's origins applied.
local function requiredAt(def: Def, index: number, players: number, origins: { string }?): number
	local base = DistrictEvents.required(def.phases[index].verb, players)
	if origins and origins[index] == "failure" then
		return base + Tuning.ChainFailedExtra
	end
	return base
end

function DistrictEvents.recordOutcome(history: History, eventId: string, outcome: string, now: number)
	history[eventId] = { outcome = outcome, at = now, consumed = false }
end

-- A chain that starts uses up its predecessors' outcomes (they must
-- resolve again before the chain can run again).
function DistrictEvents.consume(history: History, def: Def)
	local predecessors: { string } = def.predecessors or {}
	for _, predecessor in predecessors do
		local record = history[predecessor]
		if record then
			record.consumed = true
		end
	end
end

-- Targets a phase of `verb` needs with `players` in the run (>= 1).
function DistrictEvents.required(verb: string, players: number): number
	local base = Tuning.BaseRequired[verb] or 1
	if FIXED[verb] then
		return base
	end
	local extra = math.floor(math.max(0, players - 1) / Tuning.PlayersPerExtra)
	return math.min(base + extra, base * Tuning.MaxScale)
end

local function defOf(inst: Instance): Def
	return Events047.ById[inst.eventId]
end

function DistrictEvents.verbOf(inst: Instance): string
	local phase = defOf(inst).phases[inst.phase]
	return if phase then phase.verb else ""
end

-- `origins` (chains): DistrictEvents.origins(def, history) read BEFORE consume().
function DistrictEvents.start(
	def: Def,
	instanceId: string,
	now: number,
	endsAt: number,
	players: number,
	origins: { string }?
): Instance
	local count = math.max(1, players)
	return {
		id = instanceId,
		eventId = def.id,
		state = "Active",
		phase = 1,
		startsAt = now,
		endsAt = endsAt,
		players = count,
		required = requiredAt(def, 1, count, origins),
		done = 0,
		targets = {},
		passes = {},
		contributions = {},
		lockouts = {},
		origins = origins,
		settled = false,
	}
end

function DistrictEvents.aftermath(inst: Instance): { Effect }
	local def = defOf(inst)
	local out: { Effect } = {}
	if inst.state == "Succeeded" then
		local seen: { [string]: boolean } = {}
		for _, phase in def.phases do
			local district = if def.chain then DistrictEvents.siteDistrict(phase.site) else def.district
			if district and not seen[district] then
				seen[district] = true
				table.insert(out, {
					district = district,
					state = "Restored",
					seconds = Tuning.RouteRestoredSeconds,
					site = phase.site,
				})
			end
		end
	elseif inst.state == "Failed" and inst.reason ~= "empty" and inst.reason ~= "closed" then
		local phase = if def.chain then def.phases[#def.phases] else def.phases[inst.phase] or def.phases[1]
		local district = if def.chain then DistrictEvents.siteDistrict(phase.site) else def.district
		table.insert(
			out,
			{ district = district or def.district, state = "Hazard", seconds = Tuning.HazardSeconds, site = phase.site }
		)
	end
	return out
end

local function finish(inst: Instance, state: string, now: number, reason: string?)
	inst.state = state
	inst.reason = reason
	local longest = 0
	for _, effect in DistrictEvents.aftermath(inst) do
		longest = math.max(longest, effect.seconds)
	end
	inst.aftermathUntil = now + longest
end

-- One committed, verified target of phase `phase` (must be the current one:
-- a stale fixture of an earlier phase never counts) by `userId`.
-- countsProgress = false records the contribution only (a first cleanse pass).
-- Returns (accepted, transition: "phase" | "success" | nil).
function DistrictEvents.commit(
	inst: Instance,
	userId: number,
	phase: number,
	target: string,
	now: number,
	countsProgress: boolean?
): (boolean, string?)
	if
		inst.state ~= "Active"
		or phase ~= inst.phase
		or now >= inst.endsAt
		or type(userId) ~= "number"
		or userId == 0
	then
		return false, nil
	end
	if inst.targets[target] ~= nil then
		return false, nil -- each target counts once (no repeated / idle credit)
	end
	local progress = countsProgress ~= false
	if progress and ORDERED[DistrictEvents.verbOf(inst)] and target ~= `marker:{inst.done + 1}` then
		return false, nil
	end
	inst.targets[target] = userId
	inst.contributions[userId] = (inst.contributions[userId] or 0) + 1
	if not progress then
		return true, nil
	end
	inst.done += 1
	if inst.done < inst.required then
		return true, nil
	end
	local def = defOf(inst)
	if inst.phase >= #def.phases then
		finish(inst, "Succeeded", now)
		return true, "success"
	end
	inst.phase += 1
	inst.done = 0
	inst.targets = {}
	inst.passes = {}
	inst.required = requiredAt(def, inst.phase, inst.players, inst.origins)
	return true, "phase"
end

-- Investigation: a wrong inspection locks this player out for a moment.
function DistrictEvents.wrong(inst: Instance, userId: number, now: number)
	inst.lockouts[userId] = now + Tuning.WrongInspectLockout
end

function DistrictEvents.lockedOut(inst: Instance, userId: number, now: number): boolean
	return (inst.lockouts[userId] or 0) > now
end

-- Purification: a node is clean after two passes PurifyGap apart (by anyone).
-- The first pass is a committed contribution, the second completes the node.
-- Returns (accepted, transition, "first" | "clean" | nil).
function DistrictEvents.purifyPass(
	inst: Instance,
	userId: number,
	phase: number,
	node: string,
	now: number
): (boolean, string?, string?)
	if inst.state ~= "Active" or phase ~= inst.phase or inst.targets[node] ~= nil then
		return false, nil, nil
	end
	local pass = inst.passes[node]
	if not pass then
		local ok = DistrictEvents.commit(inst, userId, phase, `{node}:first`, now, false)
		if ok then
			inst.passes[node] = { count = 1, at = now }
		end
		return ok, nil, if ok then "first" else nil
	end
	if now - pass.at < Tuning.PurifyGap then
		return false, nil, nil
	end
	local ok, transition = DistrictEvents.commit(inst, userId, phase, node, now)
	return ok, transition, if ok then "clean" else nil
end

-- Seal / ward windows: open for WindowOpen seconds of every WindowPeriod.
function DistrictEvents.windowOpen(startsAt: number, now: number): boolean
	return (now - startsAt) % Tuning.WindowPeriod < Tuning.WindowOpen
end

function DistrictEvents.fail(inst: Instance, now: number, reason: string): boolean
	if inst.state ~= "Active" then
		return false
	end
	finish(inst, "Failed", now, reason)
	return true
end

-- Server closing: stop, keep committed contributions for settle(), no aftermath.
function DistrictEvents.close(inst: Instance, now: number): boolean
	return DistrictEvents.fail(inst, now, "closed")
end

-- Once a second. present = players in a run on this server.
-- Returns "failure" | "ended" | nil.
function DistrictEvents.tick(inst: Instance, now: number, present: number): string?
	if present > 0 then
		inst.players = present
	end
	if inst.state == "Active" then
		if now >= inst.endsAt then
			finish(inst, "Failed", now, "timeout")
			return "failure"
		end
		if present <= 0 then
			inst.quietSince = inst.quietSince or now
			if now - (inst.quietSince :: number) >= Tuning.EmptyGraceSeconds then
				finish(inst, "Failed", now, "empty")
				return "failure"
			end
		else
			inst.quietSince = nil
		end
		return nil
	end
	if (inst.state == "Succeeded" or inst.state == "Failed") and now >= (inst.aftermathUntil or now) then
		inst.state = "Ended"
		return "ended"
	end
	return nil
end

-- Once per instance (terminal states only): the committed contributors and
-- whether they earned the reward. A second call returns nothing.
function DistrictEvents.settle(inst: Instance): ({ number }, boolean)
	if inst.settled or inst.state == "Active" then
		return {}, false
	end
	inst.settled = true
	local ids: { number } = {}
	for userId, count in inst.contributions do
		if count > 0 then
			table.insert(ids, userId)
		end
	end
	table.sort(ids)
	return ids, inst.state == "Succeeded" or (inst.state == "Ended" and inst.reason == nil)
end

return table.freeze(DistrictEvents)
