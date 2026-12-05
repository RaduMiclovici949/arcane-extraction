--!strict
-- 0.48 WP11 welcome-back recap rules (PX07-41..59; Bible §27 / §28;
-- docs/audits/0.48/RETURN.md). Pure, unit-tested (tests/Return048).
--
-- ReturnService reads FACTS from the real owners (claims, jobs, pins, the
-- readiness model, rested pool, login cycle) and these rules turn them into
-- one recap: what to resume, in priority order, adapted to the time away and
-- the player's preference. The rules never grant, confirm or invent
-- anything: an entry exists only because its owner fact exists.
--
--   tier(absence, priorPlay)           -> absence tier or nil (no recap)
--   priorPlay(data)                    -> the profile played before
--   noteFacts(data)                    -> relevance facts for update notes
--   notes(list, isOn, facts, seen, max) -> note ids to show (live, relevant, unseen)
--   goal(ambition, prev, snapshot)     -> the restored goal entry (or why not)
--   readiness(model)                   -> the gear line from Recovery's readiness model
--   motivations(rows, isOn, facts)     -> veteran ways to play (live features only)
--   entries(facts)                     -> every candidate entry in priority order
--   build(facts)                       -> Recap or nil (nothing worth a card)
--   request(action, arg)               -> validated RequestRecap action or nil
--   urgent(text)                       -> the first pressure phrase in text, or nil

local Config = require(script.Parent.Parent.Config.Return048)

local ReturnRules = {}

export type Entry = {
	id: string,
	group: string, -- Config/Return048.Order
	key: string, -- Config/Strings key (resolved by the service)
	args: { [string]: any }?,
	action: string?, -- Config/Return048.Actions
	critical: boolean?, -- a safety / settlement status: shown before everything
	moreOnly: boolean?, -- on demand only (never prominent)
}

export type Facts = {
	absence: number?, -- seconds since Experience.Return.LastSeen; nil = never recorded
	priorPlay: boolean,
	pref: string, -- "Full" | "Brief" | "Off" (Settings pref ReturnRecap)
	settlementPending: boolean,
	inbox: number,
	login: { day: number, gold: number }?,
	keepsake: boolean,
	goal: Entry?,
	crafts: { string },
	research: boolean,
	garden: number,
	study: boolean,
	business: { gold: number, full: boolean }?,
	contracts: number,
	readiness: { key: string, args: { [string]: any }? }?,
	rested: number?, -- minutes of rested play left
	restedPct: number?,
	notes: { string },
	lessons: boolean, -- the lesson replay is available here (Prologue048, Tavern)
	motivations: { string },
	lastRecap: boolean, -- a last-expedition summary exists (Recovery048)
}

export type Recap = {
	tier: string,
	critical: Entry?,
	entries: { Entry },
	more: { Entry },
	notes: { string },
}

local GROUP_RANK: { [string]: number } = {}
for index, group in Config.Order do
	GROUP_RANK[group] = index
end

-- The absence tier. nil = no recap (too short, or a brand-new profile).
function ReturnRules.tier(absence: number?, priorPlay: boolean): string?
	if absence == nil or absence ~= absence then
		return if priorPlay then "Returning" else nil
	end
	if absence < Config.MinAbsence then
		return nil
	end
	local found: string? = nil
	for _, tier in Config.Tiers do
		if absence >= tier.from then
			found = tier.id
		end
	end
	return found
end

-- True when the save shows play before this recap existed (a migrated
-- profile with no LastSeen yet): expeditions, levels or a finished /
-- skipped tutorial. A brand-new profile is false.
function ReturnRules.priorPlay(data: any): boolean
	if type(data) ~= "table" then
		return false
	end
	local stats = data.Stats
	if type(stats) == "table" and type(stats.Raids) == "number" and stats.Raids > 0 then
		return true
	end
	if type(data.Level) == "number" and data.Level > 1 then
		return true
	end
	local onboarding = data.Onboarding
	if type(onboarding) == "table" then
		if onboarding.Skipped == true then
			return true
		end
		local tutorial = onboarding.Tutorial
		if type(tutorial) == "table" and (tutorial.DoneAt ~= nil or tutorial.SkippedAt ~= nil) then
			return true
		end
	end
	return false
end

local function count(list: any): number
	return if type(list) == "table" then #list else 0
end

local function anyKey(map: any): boolean
	return type(map) == "table" and next(map) ~= nil
end

-- Relevance facts for Config/UpdateNotes048 `when`.
function ReturnRules.noteFacts(data: any): { [string]: boolean }
	local d = if type(data) == "table" then data else {}
	local house = d.House
	local spellbook = d.Spellbook
	return {
		any = true,
		hasRuns = type(d.Stats) == "table" and type(d.Stats.Raids) == "number" and d.Stats.Raids > 0,
		houseOwned = type(house) == "table" and type(house.Tier) == "number" and house.Tier > 0,
		hasLearned = type(spellbook) == "table" and anyKey(spellbook.Learned),
		hasGrimoire = anyKey(d.Grimoire),
		hasStash = count(d.Stash) > 0,
	}
end

-- Note ids to show now: every flag on, relevant, not shown before; at most `max`.
function ReturnRules.notes(
	list: { any },
	isOn: (string) -> boolean,
	facts: { [string]: boolean },
	seen: { [string]: any }?,
	max: number
): { string }
	local out: { string } = {}
	for _, note in list do
		if #out >= max then
			break
		end
		local live = true
		for _, flag in note.flags do
			if not isOn(flag) then
				live = false
				break
			end
		end
		if live and facts[note.when] == true and not (seen and seen[note.id]) then
			table.insert(out, note.id)
		end
	end
	return out
end

-- Every live note id (a new profile marks these as seen: no backlog later).
function ReturnRules.liveNotes(list: { any }, isOn: (string) -> boolean): { string }
	local out: { string } = {}
	for _, note in list do
		local live = true
		for _, flag in note.flags do
			if not isOn(flag) then
				live = false
				break
			end
		end
		if live then
			table.insert(out, note.id)
		end
	end
	return out
end

local function findCard(list: any, key: string): any?
	if type(list) ~= "table" then
		return nil
	end
	for _, card in list do
		if type(card) == "table" and card.key == key then
			return card
		end
	end
	return nil
end

-- PX07-42: restore the previous goal or say why it is unavailable. `ambition`
-- = the highlighted pin of the guide's read model (GuideSnapshot.ambitions[1]),
-- `prev` = the saved Experience.Guide.Primary from before this session's
-- evaluation, `snapshot` = the guide's read model now. Text only from the
-- guide's own read model (titles, reasons); nothing is re-decided here.
function ReturnRules.goal(ambition: any?, prev: string?, snapshot: any?): Entry?
	if type(ambition) == "table" and type(ambition.name) == "string" then
		if ambition.state == "expired" then
			return {
				id = "Goal",
				group = "Goal",
				key = "Return.Goal.PinUnavailable",
				args = { name = ambition.name, why = ambition.why or ambition.stateLabel or "" },
			}
		elseif ambition.state == "done" then
			return { id = "Goal", group = "Goal", key = "Return.Goal.PinDone", args = { name = ambition.name } }
		end
		local nextStep: string? = if type(ambition.next) == "string" then ambition.next else nil
		if not nextStep and type(ambition.steps) == "table" then
			for _, step in ambition.steps do
				if type(step) == "table" and not step.done and type(step.text) == "string" then
					nextStep = step.text
					break
				end
			end
		end
		if nextStep then
			return {
				id = "Goal",
				group = "Goal",
				key = "Return.Goal.Pin",
				args = { name = ambition.name, step = nextStep },
			}
		end
		return { id = "Goal", group = "Goal", key = "Return.Goal.PinNoStep", args = { name = ambition.name } }
	end
	if type(prev) ~= "string" or prev == "" or type(snapshot) ~= "table" then
		return nil
	end
	local current = snapshot.primary
	if type(current) == "table" and current.key == prev then
		return { id = "Goal", group = "Goal", key = "Return.Goal.Continue", args = { title = current.title } }
	end
	local eligible = findCard(snapshot.all, prev) or findCard(snapshot.alternatives, prev)
	if eligible then
		return { id = "Goal", group = "Goal", key = "Return.Goal.Continue", args = { title = eligible.title } }
	end
	local locked = findCard(snapshot.locked, prev)
	if locked then
		return {
			id = "Goal",
			group = "Goal",
			key = "Return.Goal.Unavailable",
			args = { title = locked.title, why = locked.why or "" },
		}
	end
	return { id = "Goal", group = "Goal", key = "Return.Goal.Changed" }
end

local GEAR_ROWS: { [string]: boolean } = {
	["Recovery.Ready.NoGear"] = true,
	["Recovery.Ready.NoGearKit"] = true,
	["Recovery.Ready.GearBelow"] = true,
	["Recovery.Ready.KitGap"] = true,
}

-- PX07-47: the gear line of Recovery's readiness model (Util/Readiness048)
-- for the highest region the owner admits the player to. Its own warning
-- row when there is one, otherwise a plain match line (never a win claim).
function ReturnRules.readiness(model: any?): { key: string, args: { [string]: any }? }?
	if type(model) ~= "table" or not model.admitted then
		return nil
	end
	for _, row in (if type(model.rows) == "table" then model.rows else {}) :: { any } do
		if type(row) == "table" and GEAR_ROWS[row.key] then
			return { key = row.key, args = row.args }
		end
	end
	return { key = "Return.Ready.Match", args = { name = model.name } }
end

-- PX07-59: ways to play beyond levels, live features only.
function ReturnRules.motivations(rows: { any }, isOn: (string) -> boolean, facts: { [string]: any }): { string }
	local out: { string } = {}
	for _, row in rows do
		if row.flag and not isOn(row.flag) then
			continue
		end
		if row.fact and not facts[row.fact] then
			continue
		end
		if row.notFact and facts[row.notFact] then
			continue
		end
		table.insert(out, row.id)
	end
	return out
end

-- Every candidate entry, in priority order (Bible §27): claims first (a
-- pending settlement is critical), then the goal, finished work, status,
-- update notes, the optional refresher, veteran ways to play.
function ReturnRules.entries(f: Facts): { Entry }
	local out: { Entry } = {}
	local function add(entry: Entry)
		table.insert(out, entry)
	end
	-- Claim (PX07-43): verified pending rewards / settlement before suggestions
	if f.settlementPending then
		add({ id = "Settlement", group = "Claim", key = "Return.Claim.Settlement", critical = true })
	end
	if f.inbox > 0 then
		add({ id = "Inbox", group = "Claim", key = "Return.Claim.Inbox", args = { count = f.inbox }, action = "Inbox" })
	end
	if f.login then
		add({
			id = "Login",
			group = "Claim",
			key = "Return.Claim.Login",
			args = { day = f.login.day, gold = f.login.gold },
			action = "Login",
		})
	end
	if f.keepsake then
		add({ id = "Keepsake", group = "Claim", key = "Return.Claim.Keepsake", action = "Keepsake" })
	end
	-- Goal (PX07-42)
	if f.goal then
		add(f.goal)
	end
	-- Done (PX07-44): actual finished work, from the owners' records
	for _, facility in f.crafts do
		add({
			id = `Craft.{facility}`,
			group = "Done",
			key = if Config.Facilities[facility] then `Return.Done.Craft.{facility}` else "Return.Done.Craft",
		})
	end
	if f.research then
		add({ id = "Research", group = "Done", key = "Return.Done.Research" })
	end
	if f.garden > 0 then
		add({ id = "Garden", group = "Done", key = "Return.Done.Garden", args = { count = f.garden } })
	end
	if f.study then
		add({ id = "Study", group = "Done", key = "Return.Done.Study" })
	end
	if f.business and f.business.gold > 0 then
		add({
			id = "Business",
			group = "Done",
			key = if f.business.full then "Return.Done.BusinessFull" else "Return.Done.Business",
			args = { gold = f.business.gold },
		})
	end
	-- Status (PX07-47 / PX07-52 / PX07-54)
	if f.readiness then
		add({ id = "Ready", group = "Status", key = f.readiness.key, args = f.readiness.args })
	end
	if f.rested and f.rested > 0 then
		add({
			id = "Rested",
			group = "Status",
			key = "Return.Status.Rested",
			args = { minutes = f.rested, pct = f.restedPct or 0 },
		})
	end
	if f.contracts > 0 then
		add({ id = "Contracts", group = "Status", key = "Return.Status.Contracts", args = { count = f.contracts } })
	end
	if f.lastRecap then
		add({ id = "LastRecap", group = "Status", key = "Return.Status.LastRecap", action = "Recap", moreOnly = true })
	end
	-- Update (PX07-46)
	for _, id in f.notes do
		add({ id = `Note.{id}`, group = "Update", key = `Return.Note.{id}` })
	end
	-- Refresher (PX07-45): optional practical relearning
	add({
		id = "Refresher",
		group = "Refresher",
		key = if f.lessons then "Return.Refresher.Lessons" else "Return.Refresher.Practice",
		action = if f.lessons then "Lessons" else nil,
	})
	-- Veteran (PX07-59)
	for _, id in f.motivations do
		add({ id = `Way.{id}`, group = "Veteran", key = `Return.Way.{id}` })
	end
	return out
end

-- The recap, or nil when there is nothing worth a card (PX07-49: no recap
-- for a short absence, a brand-new profile, the Off preference, or when
-- nothing prominent exists).
function ReturnRules.build(f: Facts): Recap?
	local tier = ReturnRules.tier(f.absence, f.priorPlay)
	if not tier or f.pref == "Off" then
		return nil
	end
	local allowed: { [string]: boolean } = if f.pref == "Brief"
		then Config.BriefGroups :: any
		else (Config.Show :: any)[tier] or Config.BriefGroups
	local critical: Entry? = nil
	local entries: { Entry } = {}
	local more: { Entry } = {}
	local notes: { string } = {}
	for _, entry in ReturnRules.entries(f) do
		if entry.critical and not critical then
			critical = entry
		elseif allowed[entry.group] and not entry.moreOnly and #entries < Config.MaxProminent then
			table.insert(entries, entry)
		elseif #more < Config.MaxMore then
			table.insert(more, entry)
		else
			continue
		end
		if entry.group == "Update" then
			table.insert(notes, (string.gsub(entry.id, "^Note%.", "")))
		end
	end
	if not critical and #entries == 0 then
		return nil
	end
	return { tier = tier, critical = critical, entries = entries, more = more, notes = notes }
end

-- The rank of an entry's group (tests: claims before suggestions).
function ReturnRules.rank(entry: Entry): number
	return GROUP_RANK[entry.group] or math.huge
end

local ACTIONS: { [string]: boolean } = { Open = true, Dismiss = true, Keepsake = true }

-- RequestRecap(action): a known action name, no argument.
function ReturnRules.request(action: unknown, arg: unknown): string?
	if typeof(action) ~= "string" or #(action :: string) > 12 or arg ~= nil then
		return nil
	end
	return if ACTIONS[action :: string] then action :: string else nil
end

-- The first pressure / shame phrase in a text (PX07-56 / PX07-58), or nil.
function ReturnRules.urgent(text: string): string?
	local lower = string.lower(text)
	for _, phrase in Config.BannedPhrases do
		if string.find(lower, phrase, 1, true) then
			return phrase
		end
	end
	return nil
end

return table.freeze(ReturnRules)
