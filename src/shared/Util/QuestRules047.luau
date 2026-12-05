--!strict
-- 0.47 D02: pure rules of the 180 new authored quests (Config/Quests047).
-- QuestService owns the save state (Quests.Authored / Quests.Done, same as
-- the 220 catalog quests; no new save field), Util/Quests047Runtime applies
-- these rules to it, DistrictQuestService produces the evidence in the map.
--
-- A quest is an ordered list of steps; a step commits once, with a unique
-- receipt id, only while it is the current step of the player's own active
-- instance. Step kinds (every one an existing system):
--   identify  three candidates; examining shows which one answers the sign;
--             committing a wrong one fails the attempt (cooldown, reshuffle)
--   fixture   utility-magic casts (FixtureService) on the step's own fixtures;
--             a protected decoy or a wrong order resets the sequence
--   route     reach the waypoints in order before the timer runs out
--   defeat    defeat the encounter spawned at the site (AIService); a
--             timeout or the owner's death despawns it (retry)
--   recover   the branch law: a legal branch (records permit, then the
--             attested copy) and a criminal branch (the sealed archive,
--             entered through the ordinary break-in crime path, owner Red)
--             converge on the same proof and the same permit item
--   branch    the bible finale's two branches, each its own mechanic, one
--             proof, identical reward; a branch without a runtime enemy is
--             a recorded seam and simply not offered
--   present   a civic record delivery: legal-only (never while Red) and only
--             for a finale this character really completed
--   extract   a real extraction in the quest's region (RaidService settle)
-- Reward: one receipt per quest ("quest047:<id>", family AuthoredQuest) for
-- whichever branch was used; the branch used is remembered by a second,
-- reward-free receipt ("quest047:<id>:via:<branch>") for the journal.

local Quests047 = require(script.Parent.Parent.Config.Quests047)
local Exploration047 = require(script.Parent.Parent.Config.Exploration047)
local Text = require(script.Parent.Text)

local Rules = {}

Rules.IDENTIFY_COOLDOWN = 15 -- s after a wrong commit [DEFAULT] (0.47 autonomous design)
Rules.ROUTE_SECONDS = 75 -- s to reach every waypoint [DEFAULT]
Rules.WAYPOINT_RADIUS = 8 -- studs [DEFAULT]
Rules.DEFEAT_SECONDS = 180 -- s before an unanswered encounter despawns [DEFAULT]
Rules.SITE_RADIUS = 30 -- studs from the district route anchor to a site [DEFAULT]

export type Instance = {
	id: string,
	characterId: number,
	questId: string,
	acceptedAt: number,
	q047: boolean,
	matched: { [string]: string },
	receipts: { [string]: boolean },
	evidence: { [string]: string }, -- step id -> permit item uid
}

export type Proof = {
	characterId: number,
	questInstanceId: string,
	stepId: string,
	receiptId: string,
	at: number,
	branchId: string?,
	fields: { [string]: any },
}

export type Context = {
	pathId: string?,
	pathLevel: number?,
	secretRevealed: ((string) -> boolean)?,
	police: boolean?,
	bosses047: boolean?, -- 0.47 E seams: the Bosses047 flag (boss finale branches)
}

function Rules.def(id: string): any?
	return Quests047.ById[id]
end

function Rules.isQuest(id: any): boolean
	return type(id) == "string" and Quests047.ById[id] ~= nil
end

function Rules.claimKey(id: string): string
	return "quest047:" .. id
end

function Rules.methodKey(id: string, branchId: string): string
	return "quest047:" .. id .. ":via:" .. branchId
end

local function stepOf(def: any, stepId: string): (number?, any?)
	for index, step in def.steps do
		if step.id == stepId then
			return index, step
		end
	end
	return nil, nil
end
Rules.stepOf = stepOf

-- The branches this player may take at a step. A branch with a seam (no
-- runtime enemy yet) is never offered; a boss branch (0.47 E seams: take
-- part in a successful defeat of that permanent boss) only while Bosses047
-- is on; criminal branches only outside
-- legal-only quests and never for the Watch. A legal branch always remains:
-- declining the criminal branch never locks the quest.
function Rules.branches(def: any, step: any, ctx: Context?): { any }
	local out = {}
	for _, branch in step.branches or {} do
		if
			branch.seam == nil
			and not (branch.boss and not (ctx and ctx.bosses047))
			and not (branch.path == "criminal" and (def.legalOnly or (ctx and ctx.police)))
		then
			table.insert(out, branch)
		end
	end
	return out
end

-- 0.47 D seams: gated secrets that no exploration batch builds yet
-- (Config/Exploration047). A finale gated on one is not offered at all
-- (a recorded seam) instead of waiting on a secret nobody can find.
function Rules.secretSeams(def: any): { string }
	local out = {}
	for _, secret in def.secrets or {} do
		if not Exploration047.SecretById[secret] then
			table.insert(out, secret)
		end
	end
	return out
end

-- 0.47 D seams: who serves a quest (offer and turn-in). Its bible giver
-- (a roster NPC, NpcRoster047) while that NPC is in this map and not
-- resting; otherwise, or with the roster off, the district's public intake
-- desk (the D02 fallback). Never both: with the NPC on duty the desk sends
-- the player to the NPC.
function Rules.giverMode(rosterOn: boolean, actorOnDuty: boolean): "npc" | "desk"
	return if rosterOn and actorOnDuty then "npc" else "desk"
end

function Rules.deskAnchor(def: any): string
	return def.district .. ".public-intake"
end

-- Can this character be offered the quest (ignoring where they stand)?
function Rules.available(def: any, data: any, ctx: Context?): (boolean, string?)
	if def.blocked then
		return false, "blocked"
	end
	if #Rules.secretSeams(def) > 0 then
		return false, "seam"
	end
	local quests = data.Quests
	if quests.Done[def.id] then
		return false, "done"
	end
	if quests.Authored and quests.Authored[def.id] then
		return false, "active"
	end
	for _, id in def.prerequisites do
		if not quests.Done[id] then
			return false, "prerequisite"
		end
	end
	if def.path and (not ctx or ctx.pathId ~= def.path or (ctx.pathLevel or 0) < (def.pathLevel or 1)) then
		return false, "path"
	end
	for _, secret in def.secrets or {} do
		if not ctx or not ctx.secretRevealed or not ctx.secretRevealed(secret) then
			return false, "secret"
		end
	end
	return true, nil
end

function Rules.new(characterId: number, def: any, instanceId: string, now: number): Instance
	return {
		id = instanceId,
		characterId = characterId,
		questId = def.id,
		acceptedAt = now,
		q047 = true,
		matched = {},
		receipts = {},
		evidence = {},
	}
end

-- The first step this instance has not committed (steps are ordered).
function Rules.current(def: any, instance: any): (number?, any?)
	for index, step in def.steps do
		if not instance.matched[step.id] then
			return index, step
		end
	end
	return nil, nil
end

function Rules.progress(def: any, instance: any): (number, number)
	local done = 0
	for _, step in def.steps do
		if instance.matched[step.id] then
			done += 1
		end
	end
	return done, #def.steps
end

-- What a proof must carry for a step / branch (all server-observed facts).
local function satisfied(def: any, step: any, branch: any?, proof: Proof): boolean
	local fields = proof.fields
	local kind = if branch and branch.kind then branch.kind else step.kind
	if step.kind == "recover" then
		if not branch then
			return false
		end
		if branch.path == "criminal" then
			-- the ordinary crime path: the sealed archive was broken open and the owner is Red
			return fields.buildingOpen == true and fields.red == true
		end
		return type(fields.authorizationReceiptId) == "string" and fields.red ~= true
	end
	if kind == "present" then
		return fields.red ~= true and fields.recordDone == true
	end
	if kind == "extract" then
		return fields.extracted == true and fields.regionId == def.region
	end
	if kind == "defeat" then
		return fields.encounterKilled == true
	end
	if kind == "fixture" then
		return fields.fixturesDone == true
	end
	if kind == "route" then
		return fields.routeDone == true
	end
	if kind == "identify" then
		return fields.identified == true
	end
	return false
end

-- Commits a proof to the instance. Returns true once; any mismatch (wrong
-- character / instance, not the current step, reused receipt, unsupported
-- branch, a Red player on a legal-only quest) changes nothing.
function Rules.record(def: any, instance: any, proof: Proof, ctx: Context?): boolean
	if
		proof.characterId ~= instance.characterId
		or proof.questInstanceId ~= instance.id
		or type(proof.receiptId) ~= "string"
		or instance.receipts[proof.receiptId]
		or proof.at < instance.acceptedAt
	then
		return false
	end
	local _, step = Rules.current(def, instance)
	if not step or step.id ~= proof.stepId then
		return false
	end
	if def.legalOnly and proof.fields.red == true then
		return false
	end
	local branch = nil
	if step.branches then
		for _, option in Rules.branches(def, step, ctx) do
			if option.id == proof.branchId then
				branch = option
			end
		end
		if not branch or proof.fields.convergenceId ~= step.converge then
			return false
		end
	end
	if not satisfied(def, step, branch, proof) then
		return false
	end
	instance.matched[step.id] = if branch then branch.id else "done"
	instance.receipts[proof.receiptId] = true
	return true
end

-- A permit handed out by a step was lost (death, arrest): the step opens
-- again so it can be recovered; nothing else changes.
function Rules.reopen(_def: any, instance: any, uid: string): string?
	for stepId, held in instance.evidence do
		if held == uid then
			instance.evidence[stepId] = nil
			instance.matched[stepId] = nil
			return stepId
		end
	end
	return nil
end

-- Steps whose permit is no longer held (`holds(uid)`).
function Rules.missing(def: any, instance: any, holds: (string) -> boolean): { string }
	local out = {}
	for _, step in def.steps do
		if step.evidence and instance.matched[step.id] then
			local uid = instance.evidence[step.id]
			if not uid or not holds(uid) then
				table.insert(out, step.id)
			end
		end
	end
	return out
end

function Rules.ready(def: any, instance: any): boolean
	local done, total = Rules.progress(def, instance)
	return total > 0 and done == total
end

-- The branch each committed branching step used (journal "method").
function Rules.methods(def: any, instance: any): { string }
	local out = {}
	for _, step in def.steps do
		local used = instance.matched[step.id]
		if step.branches and used and used ~= "done" then
			table.insert(out, used)
		end
	end
	return out
end

-- identify: which candidate (1..count) answers the sign for this attempt seed.
function Rules.identifyAnswer(seed: number, count: number): number
	return (math.floor(math.abs(seed)) % count) + 1
end

-- fixture: one successful cast on the step's fixture `index` (decoy = the
-- protected object). state = { hits = { [index] = true }, next = number }.
-- Returns "progress" | "done" | "reset".
function Rules.fixtureHit(step: any, state: any, index: number, decoy: boolean): string
	if decoy then
		table.clear(state.hits)
		state.next = 1
		return "reset"
	end
	if state.hits[index] then
		return "progress" -- the same fixture again changes nothing
	end
	if step.ordered and index ~= state.next then
		table.clear(state.hits)
		state.next = 1
		return "reset"
	end
	state.hits[index] = true
	state.next = index + 1
	local count = 0
	for _ in state.hits do
		count += 1
	end
	return if count >= (step.count or 1) then "done" else "progress"
end

-- route: the waypoint just reached. state = { next = number, startedAt = number }.
-- Returns "progress" | "done" | "expired" | "ignored".
function Rules.routeReach(step: any, state: any, index: number, now: number): string
	if now - state.startedAt > Rules.ROUTE_SECONDS then
		return "expired"
	end
	if index ~= state.next then
		return "ignored"
	end
	state.next += 1
	return if state.next > (step.count or 3) then "done" else "progress"
end

-- Where a site's props stand, relative to its district's route anchor: a
-- ring by the site's ordinal (GDE.Site.<region>.<district>.<n>) so sites of
-- one district never overlap. A placed GDE.Site anchor (exploration lane)
-- takes precedence at runtime.
function Rules.siteOffset(siteId: string): Vector3
	local ordinal = tonumber(string.match(siteId, "%.(%d+)$")) or 1
	local angle = math.rad((ordinal - 1) * 60 + 15)
	return Vector3.new(math.cos(angle) * Rules.SITE_RADIUS, 0, math.sin(angle) * Rules.SITE_RADIUS)
end

function Rules.districtOfSite(siteId: string): string?
	return string.match(siteId, "^GDE%.Site%.([HSMA]%.D%d+)%.")
end

-- The journal row (same shape as the catalog quest rows QuestController lists).
-- `turnInAnchor`: where the finished quest is handed in (the giver NPC's id,
-- or the intake desk anchor); the waypoint points there once every step is done.
function Rules.row(def: any, instance: any?, userId: number, turnInAnchor: string?): any
	local remaining: { [string]: string } = {}
	local nextLabel, nextAnchor = nil, nil
	local stepId: string? = nil -- 0.49: the current step (QuestText writes its action)
	local progress, required = 0, #def.steps
	if instance then
		progress = Rules.progress(def, instance)
		local _, step = Rules.current(def, instance)
		if step then
			remaining[step.id] = step.label
			stepId = step.id
			nextLabel = step.label
			nextAnchor = `{step.id}@{userId}`
		elseif turnInAnchor then
			nextLabel = Text.format("Quest.Quest047ReturnTo", { name = def.giverName })
			nextAnchor = turnInAnchor
		end
	end
	local prerequisites = {}
	for _, id in def.prerequisites do
		local other = Quests047.ById[id]
		table.insert(prerequisites, if other then other.title else id)
	end
	return {
		id = def.id,
		title = def.title,
		category = string.lower(def.kind),
		giver = def.giverName,
		where = def.district,
		detail = def.offer,
		remaining = remaining,
		stepId = stepId,
		nextLabel = nextLabel,
		nextAnchor = nextAnchor,
		prerequisites = prerequisites,
		hint = def.lore,
		active = instance ~= nil,
		progress = progress,
		required = required,
	}
end

return table.freeze(Rules)
