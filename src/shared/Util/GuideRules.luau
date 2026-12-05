--!strict
-- 0.48 WP02 Adventure Guide rules (docs/audits/0.48/CONTRACTS.md C-GUIDE,
-- Bible §11 / §30). Pure and deterministic: the same rows, facts and saved
-- record always give the same answer (no RNG, no clock reads, no instances).
-- AdventureGuideService builds the facts from the real owners and owns the
-- save; Lune specs pin every rule (tests/Guide048.spec).
--
--   candidates(rows)        excluded scope + invalid rows dropped BEFORE scoring
--   check(row, ctx)         eligible? else the actual reason enum (+ owner text)
--   score(row, ctx)         §30 defaults; never called on an ineligible row
--   decide(rows, ctx)       §30 decision order:
--     1 unresolved settlement / critical status (a non-activity status)
--     2 valid player pin (the highlighted ambition's next step, or an activity pin)
--     3 incomplete protected intro
--     4 eligible recovery, unless dismissed
--     5 the existing valid objective (stable primary), else an active objective
--     6 the rest, ranked; ties break on the stable key
--   then at most 3 alternatives from distinct categories (never padded).
-- Presentation never authorizes: the owners still refuse anything invalid.

local Activities = require(script.Parent.Parent.Config.Activities)

local GuideRules = {}

export type Facts = { [string]: any }
export type Guide = {
	Pins: { string },
	Primary: string,
	Interests: { string },
	Session: string,
	Dismissed: { [string]: number },
	Mode: string,
}
export type Ctx = {
	facts: Facts,
	members: { Facts }?, -- the other squad members' facts (squad eligibility)
	flagOn: (string) -> boolean,
	place: string,
	now: number,
	guide: Guide,
	tracked: boolean?, -- the saved primary was chosen by the player (Track)
	refresh: boolean?, -- explicit refresh: the current primary is set aside
	pinNext: string?, -- activity the highlighted pin resolves to (GuideGoals)
	goalNext: { [string]: boolean }?, -- activities that advance any saved ambition
}
export type Pick = { key: string, reason: string, score: number }
export type Locked = { key: string, reason: string, detail: string? }
export type Decision = {
	status: string?,
	primary: Pick?,
	alternatives: { Pick },
	eligible: { Pick }, -- every eligible row, ranked (Browse all)
	locked: { Locked }, -- public rows shown as "Not yet" with their actual reason
	stopPoint: boolean,
}

-- Why a row isn't eligible (Guide.Why.<reason>).
GuideRules.Reasons = table.freeze({
	"Off",
	"Place",
	"Busy",
	"Level",
	"Gear",
	"Cooldown",
	"Closed",
	"Squad",
	"Full",
	"NoHouse",
	"InRun",
	"Excluded",
	"Unknown",
	"Expired",
	"Unavailable",
})
-- Why a row was picked (Guide.Reason.<reason>).
GuideRules.Picks = table.freeze({
	"Pinned",
	"Intro",
	"Recovery",
	"LossStreak",
	"Continue",
	"Tracked",
	"Interest",
	"Milestone",
	"Together",
	"Session",
	"Chain",
	"Default",
})

local REASON_SET: { [string]: boolean } = {}
for _, reason in GuideRules.Reasons do
	REASON_SET[reason] = true
end

local CATEGORY_SET: { [string]: boolean } = {}
for _, category in Activities.Categories do
	CATEGORY_SET[category] = true
end

local INTEREST_SET: { [string]: boolean } = {}
for _, interest in Activities.Interests do
	INTEREST_SET[interest] = true
end

local PLACES = { Tavern = true, Neighborhood = true, Map = true }

local function truthy(value: any): boolean
	return value ~= nil and value ~= false and value ~= 0 and value ~= ""
end

local function contains(list: { string }, value: string): boolean
	return table.find(list, value) ~= nil
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

-- A config / registered row's problem, or nil when valid. A destination must
-- be a known public station or menu (never a secret or a site anchor).
function GuideRules.validate(row: any): string?
	if type(row) ~= "table" or type(row.key) ~= "string" or row.key == "" or #row.key > 64 then
		return "key"
	end
	if not string.find(row.key, "^[%a][%w]*%.[%w%.]+$") then
		return "key format"
	end
	if not CATEGORY_SET[row.category] then
		return "category"
	end
	if type(row.when) ~= "table" or #row.when == 0 then
		return "when"
	end
	for _, condition in row.when do
		if type(condition) ~= "table" or type(condition.fact) ~= "string" then
			return "condition"
		end
	end
	if type(row.places) ~= "table" or #row.places == 0 then
		return "places"
	end
	for _, place in row.places do
		if not PLACES[place] then
			return "place"
		end
	end
	if type(row.at) ~= "table" or #row.at == 0 then
		return "destination"
	end
	for _, stop in row.at do
		if type(stop) ~= "table" or type(stop.id) ~= "string" or stop.secret ~= nil then
			return "destination"
		end
		if stop.kind == "Station" then
			if not Activities.GuideStations[stop.id] then
				return "secret destination"
			end
		elseif stop.kind == "Menu" then
			if not Activities.GuideMenus[stop.id] then
				return "secret destination"
			end
		elseif stop.kind ~= "Here" then
			return "destination kind"
		end
	end
	if row.risk ~= "Safe" and row.risk ~= "Guarded" and row.risk ~= "Contested" then
		return "risk"
	end
	if row.squad ~= "Solo" and row.squad ~= "Either" then
		return "squad"
	end
	if type(row.base) ~= "number" or row.base ~= row.base then
		return "base"
	end
	for _, tag in row.tags or {} do
		if not INTEREST_SET[tag] then
			return "tag"
		end
	end
	return nil
end

-- Excluded scope (GDE-C06 / M03 / N01 / N02 / N05) and invalid rows never
-- reach eligibility or scoring. Order kept.
function GuideRules.candidates(rows: { any }): { Activities.Activity }
	local out: { Activities.Activity } = {}
	for _, row in rows do
		local excluded = type(row) == "table"
			and (
				(row.scope ~= nil and Activities.ExcludedScopes[row.scope] == true)
				or Activities.ExcludedCategories[row.category] == true
			)
		if not excluded and GuideRules.validate(row) == nil then
			table.insert(out, row)
		end
	end
	return out
end

-- The destination for this place: the first stop in this place, else the
-- first stop anywhere ("Any" matches every place).
function GuideRules.stopIn(stops: { Activities.Stop }, place: string): Activities.Stop
	for _, stop in stops do
		if stop.place == place or stop.place == "Any" then
			return stop
		end
	end
	return stops[1]
end

function GuideRules.stop(row: Activities.Activity, place: string): Activities.Stop
	return GuideRules.stopIn(row.at, place)
end

---------------------------------------------------------------------------
-- Eligibility
---------------------------------------------------------------------------

local function passes(condition: Activities.Condition, facts: Facts): boolean
	local value = facts[condition.fact]
	if condition.truthy ~= nil and truthy(value) ~= condition.truthy then
		return false
	end
	if condition.is ~= nil and value ~= condition.is then
		return false
	end
	if condition.isNot ~= nil and value == condition.isNot then
		return false
	end
	if condition.min ~= nil and not (type(value) == "number" and value >= condition.min) then
		return false
	end
	if condition.max ~= nil and not (type(value) == "number" and value <= condition.max) then
		return false
	end
	return true
end

local function failure(condition: Activities.Condition, facts: Facts): (string, string?)
	local reason = condition.reason
	if condition.reasonFact then
		local owner = facts[condition.reasonFact]
		if type(owner) == "string" and REASON_SET[owner] then
			reason = owner
		end
	end
	local detail = if condition.detailFact then facts[condition.detailFact] else nil
	return reason or "Unavailable", if type(detail) == "string" and detail ~= "" then detail else nil
end

-- Is the row eligible for this player now? (true) or (false, reason, owner text).
function GuideRules.check(row: Activities.Activity, ctx: Ctx): (boolean, string?, string?)
	if row.scope ~= nil and Activities.ExcludedScopes[row.scope] then
		return false, "Excluded", nil
	end
	local flags: { string } = row.flags or {}
	for _, flag in flags do
		if not ctx.flagOn(flag) then
			return false, "Off", nil
		end
	end
	if not contains(row.places, ctx.place) then
		return false, "Place", nil
	end
	for _, condition in row.when do
		if not passes(condition, ctx.facts) then
			local reason, detail = failure(condition, ctx.facts)
			return false, reason, detail
		end
	end
	if row.squad == "Either" then
		local members: { Facts } = ctx.members or {}
		for _, member in members do
			for _, condition in row.when do
				if condition.squad and not passes(condition, member) then
					local _, detail = failure(condition, member)
					return false, "Squad", detail
				end
			end
		end
	end
	return true, nil, nil
end

---------------------------------------------------------------------------
-- Scoring (§30 defaults; Config/Activities.Score)
---------------------------------------------------------------------------

local function recent(row: Activities.Activity, ctx: Ctx): boolean
	local at = ctx.guide.Dismissed[row.key]
	return type(at) == "number" and ctx.now - at < Activities.DismissSeconds
end

local function interested(row: Activities.Activity, guide: Guide): boolean
	for _, tag in row.tags do
		if contains(guide.Interests, tag) then
			return true
		end
	end
	return contains(guide.Interests, "Peaceful") and row.risk == "Safe"
end

local function together(row: Activities.Activity, ctx: Ctx): boolean
	return row.squad == "Either" and (tonumber(ctx.facts.squadSize) or 1) >= 2
end

-- Score and the strongest reason it earned. Only ever called on eligible rows.
function GuideRules.score(row: Activities.Activity, ctx: Ctx): (number, string)
	local weights = Activities.Score
	local score = row.base
	local reason = "Default"
	local best = 0
	local function add(points: number, why: string)
		score += points
		if points > best then
			best = points
			reason = why
		end
	end
	if interested(row, ctx.guide) then
		add(weights.Interest, "Interest")
	end
	local milestone = (row.milestone ~= nil and truthy(ctx.facts[row.milestone]))
		or (ctx.goalNext ~= nil and ctx.goalNext[row.key] == true)
	if milestone then
		add(weights.Milestone, "Milestone")
	end
	local bands = Activities.SessionBands[ctx.guide.Session]
	if bands and row.duration and bands[row.duration] then
		add(weights.Duration, "Session")
	end
	if row.chain ~= nil and truthy(ctx.facts[row.chain]) then
		add(weights.Chain, "Chain")
	end
	if together(row, ctx) then
		add(weights.Friend, "Together")
	end
	if recent(row, ctx) then
		score += weights.Recent
	end
	return score, reason
end

---------------------------------------------------------------------------
-- Decision (§30 order)
---------------------------------------------------------------------------

local function better(a: Pick, b: Pick): boolean
	if a.score ~= b.score then
		return a.score > b.score
	end
	return a.key < b.key -- deterministic stable-id tie-break
end

local function peaceful(guide: Guide): boolean
	return contains(guide.Interests, "Peaceful")
end

-- The ranked eligible rows plus the public "Not yet" rows.
function GuideRules.evaluate(
	rows: { Activities.Activity },
	ctx: Ctx
): ({ Pick }, { Locked }, { [string]: Activities.Activity })
	local eligible: { Pick } = {}
	local locked: { Locked } = {}
	local byKey: { [string]: Activities.Activity } = {}
	for _, row in GuideRules.candidates(rows) do
		local ok, reason, detail = GuideRules.check(row, ctx)
		if ok then
			local score, why = GuideRules.score(row, ctx)
			table.insert(eligible, { key = row.key, reason = why, score = score })
			byKey[row.key] = row
		elseif reason ~= "Off" and reason ~= "Excluded" and reason ~= "Place" and row.preview then
			local visible = true
			for _, condition in row.preview do
				if not passes(condition, ctx.facts) then
					visible = false
					break
				end
			end
			if visible then
				table.insert(locked, { key = row.key, reason = reason or "Unavailable", detail = detail })
			end
		end
	end
	table.sort(eligible, better)
	table.sort(locked, function(a, b)
		return a.key < b.key
	end)
	return eligible, locked, byKey
end

local function find(eligible: { Pick }, key: string?): Pick?
	if not key or key == "" then
		return nil
	end
	for _, pick in eligible do
		if pick.key == key then
			return pick
		end
	end
	return nil
end

local function first(
	eligible: { Pick },
	byKey: { [string]: Activities.Activity },
	test: (Activities.Activity, Pick) -> boolean
): Pick?
	for _, pick in eligible do
		if test(byKey[pick.key], pick) then
			return pick
		end
	end
	return nil
end

local function relabel(pick: Pick, reason: string): Pick
	return { key = pick.key, reason = reason, score = pick.score }
end

-- Is this a natural stopping point (§20 / PX02-25): a safe extraction just
-- settled, or a pinned ambition just completed (facts from the service).
function GuideRules.stopPoint(facts: Facts): boolean
	return truthy(facts.justSettled) or truthy(facts.goalDone)
end

function GuideRules.decide(rows: { Activities.Activity }, ctx: Ctx): Decision
	local eligible, locked, byKey = GuideRules.evaluate(rows, ctx)
	local decision: Decision = {
		status = nil,
		primary = nil,
		alternatives = {},
		eligible = eligible,
		locked = locked,
		stopPoint = GuideRules.stopPoint(ctx.facts),
	}
	-- 1. unresolved settlement / critical status: a status, not an activity
	for _, status in Activities.Statuses do
		if truthy(ctx.facts[`status.{status}`]) then
			decision.status = status
			return decision
		end
	end
	local guide = ctx.guide
	local primary: Pick? = nil
	-- 2. a valid player pin
	local pinned = find(eligible, ctx.pinNext)
	if pinned then
		primary = relabel(pinned, "Pinned")
	end
	-- 3. the incomplete protected intro
	if not primary then
		local intro = first(eligible, byKey, function(row)
			return row.intro == true
		end)
		primary = if intro then relabel(intro, "Intro") else nil
	end
	-- 4. eligible recovery that the player hasn't dismissed
	if not primary then
		local rescue = first(eligible, byKey, function(row)
			return row.recovery == true and not recent(row, ctx)
		end)
		if rescue then
			local streak = tonumber(ctx.facts.lossStreak) or 0
			primary = relabel(rescue, if streak >= Activities.LossStreakRecovery then "LossStreak" else "Recovery")
		end
	end
	-- 5. the existing valid objective stays (stable) until completion, an
	-- explicit refresh or invalidation; else an objective already under way
	local setAside = if ctx.refresh then guide.Primary else nil
	if not primary and not ctx.refresh then
		local kept = find(eligible, guide.Primary)
		if kept then
			primary = relabel(kept, if ctx.tracked then "Tracked" else "Continue")
		end
	end
	if not primary then
		local active = first(eligible, byKey, function(row, pick)
			return row.objective ~= nil and truthy(ctx.facts[row.objective]) and pick.key ~= setAside
		end)
		primary = if active then relabel(active, "Continue") else nil
	end
	-- 6. rank the rest (a peaceful preference never gets an unsolicited
	-- adversarial primary; a refresh never hands back the same primary)
	if not primary then
		primary = first(eligible, byKey, function(row, pick)
			return pick.key ~= setAside and not (peaceful(guide) and row.risk ~= "Safe")
		end)
	end
	decision.primary = primary
	-- at most three alternatives from distinct categories, never padded
	local used: { [string]: boolean } = {}
	if primary then
		used[byKey[primary.key].category] = true
	end
	for _, pick in eligible do
		if #decision.alternatives >= Activities.MaxAlternatives then
			break
		end
		local category = byKey[pick.key].category
		if not used[category] and (not primary or pick.key ~= primary.key) then
			used[category] = true
			table.insert(decision.alternatives, pick)
		end
	end
	return decision
end

---------------------------------------------------------------------------
-- Saved record (Experience.Guide) and requests
---------------------------------------------------------------------------

local GOAL_KIND: { [string]: string } = {} -- lower-case kind -> canonical kind
for _, kind in Activities.GoalKinds do
	GOAL_KIND[string.lower(kind)] = kind
end

-- "<Kind>:<id>" -> canonical kind, id (nil when malformed). The kind is read
-- case-insensitively ("spell:Fireball" in an early v34 save is "Spell").
function GuideRules.parseGoal(key: any): (string?, string?)
	if type(key) ~= "string" or #key > 80 then
		return nil, nil
	end
	local kind, id = string.match(key, "^(%a+):([%w_%.%-]+)$")
	local canonical = if kind then GOAL_KIND[string.lower(kind)] else nil
	if not canonical or not id or #id > 64 then
		return nil, nil
	end
	return canonical, id
end

-- The canonical spelling of a goal key ("Spell:Fireball"), nil when malformed.
function GuideRules.goalKey(key: any): string?
	local kind, id = GuideRules.parseGoal(key)
	return if kind and id then `{kind}:{id}` else nil
end

-- A clean copy of a saved / loaded record (save reload): unknown or malformed
-- fields fall back, stale dismissals and duplicate pins are dropped, an
-- unknown primary is cleared. Never grants or removes anything else.
function GuideRules.sanitize(record: any, now: number, knownKey: (string) -> boolean): Guide
	local source = if type(record) == "table" then record else {}
	local guide: Guide = {
		Pins = {},
		Primary = "",
		Interests = {},
		Session = "",
		Dismissed = {},
		Mode = "Full",
	}
	if type(source.Pins) == "table" then
		for _, raw in source.Pins do
			local key = GuideRules.goalKey(raw)
			if key and #guide.Pins < Activities.MaxPins and not contains(guide.Pins, key) then
				table.insert(guide.Pins, key)
			end
		end
	end
	if type(source.Primary) == "string" and knownKey(source.Primary) then
		guide.Primary = source.Primary
	end
	if type(source.Interests) == "table" then
		for _, tag in source.Interests do
			if type(tag) == "string" and INTEREST_SET[tag] and not contains(guide.Interests, tag) then
				table.insert(guide.Interests, tag)
			end
		end
	end
	if type(source.Session) == "string" and contains(Activities.Sessions, source.Session) then
		guide.Session = source.Session
	end
	if type(source.Mode) == "string" and contains(Activities.Modes, source.Mode) then
		guide.Mode = source.Mode
	end
	if type(source.Dismissed) == "table" then
		for key, at in source.Dismissed do
			if
				type(key) == "string"
				and knownKey(key)
				and type(at) == "number"
				and at == at
				and now - at < Activities.DismissSeconds
				and at <= now + 60
			then
				guide.Dismissed[key] = at
			end
		end
	end
	return guide
end

export type Request = { action: string, arg: any }

local ACTIONS = {
	View = "none",
	Refresh = "none",
	Pin = "goal",
	Unpin = "goal",
	Highlight = "goal",
	Dismiss = "key",
	Track = "key",
	Prefs = "prefs",
	Catalog = "kind",
}

-- Validates a RequestGuide(action, arg) call (types and ranges only; the
-- service then rate-limits and checks the flag and state). nil = refuse.
function GuideRules.request(action: any, arg: any): Request?
	if type(action) ~= "string" or #action > 16 then
		return nil
	end
	local shape = ACTIONS[action]
	if not shape then
		return nil
	end
	if shape == "none" then
		return { action = action, arg = nil }
	elseif shape == "goal" then
		local key = GuideRules.goalKey(arg)
		return if key then { action = action, arg = key } else nil
	elseif shape == "key" then
		if type(arg) ~= "string" or #arg > 64 or not string.find(arg, "^[%a][%w]*%.[%w%.]+$") then
			return nil
		end
		return { action = action, arg = arg }
	elseif shape == "kind" then
		return if type(arg) == "string"
				and GOAL_KIND[string.lower(arg)] == arg
				and arg ~= "Activity"
			then { action = action, arg = arg }
			else nil
	end
	-- prefs: { interests = { string }?, session = string?, mode = string? }
	if type(arg) ~= "table" then
		return nil
	end
	local prefs: { [string]: any } = {}
	local count = 0
	for key, value in arg do
		count += 1
		if count > 3 then
			return nil
		end
		if key == "interests" then
			if type(value) ~= "table" then
				return nil
			end
			local list: { string } = {}
			local n = 0
			for _, tag in value do
				n += 1
				if n > #Activities.Interests or type(tag) ~= "string" or not INTEREST_SET[tag] then
					return nil
				end
				if not contains(list, tag) then
					table.insert(list, tag)
				end
			end
			prefs.interests = list
		elseif key == "session" then
			if type(value) ~= "string" or not contains(Activities.Sessions, value) then
				return nil
			end
			prefs.session = value
		elseif key == "mode" then
			if type(value) ~= "string" or not contains(Activities.Modes, value) then
				return nil
			end
			prefs.mode = value
		else
			return nil
		end
	end
	if count == 0 then
		return nil
	end
	return { action = action, arg = prefs }
end

-- Prefs are reversible and carry no penalty (PX01-22 / PX01-23): they only
-- change scoring and how the card shows, never access.
function GuideRules.applyPrefs(guide: Guide, prefs: { [string]: any })
	if prefs.interests then
		guide.Interests = table.clone(prefs.interests)
	end
	if prefs.session then
		guide.Session = prefs.session
	end
	if prefs.mode then
		guide.Mode = prefs.mode
	end
end

-- Pins an ambition (idempotent: a duplicate is "Duplicate", nothing changes).
function GuideRules.pin(guide: Guide, raw: string): string?
	local key = GuideRules.goalKey(raw)
	if not key then
		return "Invalid"
	end
	if contains(guide.Pins, key) then
		return "Duplicate"
	end
	if #guide.Pins >= Activities.MaxPins then
		return "Full"
	end
	table.insert(guide.Pins, key)
	return nil
end

function GuideRules.unpin(guide: Guide, key: string): boolean
	local index = table.find(guide.Pins, key)
	if not index then
		return false
	end
	table.remove(guide.Pins, index)
	return true
end

-- Moves a saved ambition to the front (the highlighted one, PX02-26).
function GuideRules.highlight(guide: Guide, key: string): boolean
	local index = table.find(guide.Pins, key)
	if not index then
		return false
	end
	table.remove(guide.Pins, index)
	table.insert(guide.Pins, 1, key)
	return true
end

function GuideRules.dismiss(guide: Guide, key: string, now: number)
	guide.Dismissed[key] = now
	if guide.Primary == key then
		guide.Primary = ""
	end
end

return table.freeze(GuideRules)
