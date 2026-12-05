--!strict
-- Central notification orchestration (0.48 WP00 contract C-NOTE; PX08-46,
-- PX02-69 / 70 / 76, Bible §13 "one ordinary foreground notice, critical
-- warnings preempt"). Pure: NotifyController (client) drives it and Lune
-- tests pin it. Presentation only: a notice never grants or confirms
-- anything the server did not already decide.
--
-- Tiers (high to low):
--   critical  safety / loss / law warnings: shown at once, preempt, never held
--   action    the answer to something the player just did: shown at once
--   reward    verified gains: queued, grouped by key
--   info      ordinary updates: queued, grouped, held during combat
--   ambient   flavour / tips: queued, dropped first, held during combat
-- A server Notify may pass meta = { priority?, category?, key?, ttl? }.
-- Without meta the tier comes from the toast kind (bad -> action,
-- good / legendary -> reward, info -> info).

local NoticeRules = {}

export type Tier = "critical" | "action" | "reward" | "info" | "ambient"

export type Notice = {
	text: string,
	kind: string,
	tier: Tier,
	key: string?, -- same key within GROUP_WINDOW = one grouped notice (count)
	count: number,
	at: number, -- when it arrived (os.clock)
	expires: number, -- dropped unshown after this
}

export type State = {
	visible: { Notice },
	queue: { Notice },
}

NoticeRules.RANK = table.freeze({ critical = 5, action = 4, reward = 3, info = 2, ambient = 1 }) :: { [string]: number }
NoticeRules.TTL =
	table.freeze({ critical = 8, action = 6, reward = 30, info = 20, ambient = 10 }) :: { [string]: number }
NoticeRules.GROUP_WINDOW = 3 -- seconds: same key merges into one visible / queued notice
NoticeRules.MAX_QUEUE = 12

local KIND_TIER: { [string]: Tier } = { bad = "action", good = "reward", legendary = "reward", info = "info" }

function NoticeRules.new(): State
	return { visible = {}, queue = {} }
end

-- The tier for a toast (meta wins when valid).
function NoticeRules.tier(kind: string?, meta: any): Tier
	if type(meta) == "table" and type(meta.priority) == "string" and NoticeRules.RANK[meta.priority] then
		return meta.priority :: Tier
	end
	return KIND_TIER[kind or "info"] or "info"
end

-- Builds a notice from a server toast. Unsafe meta fields are ignored.
function NoticeRules.make(text: string, kind: string?, meta: any, now: number): Notice
	local tier: Tier = NoticeRules.tier(kind, meta)
	local key = if type(meta) == "table" and type(meta.key) == "string" and #meta.key <= 80 then meta.key else nil
	local ttl = NoticeRules.TTL[tier]
	if type(meta) == "table" and type(meta.ttl) == "number" and meta.ttl == meta.ttl and meta.ttl > 0 then
		ttl = math.min(meta.ttl, 120)
	end
	return {
		text = text,
		kind = kind or "info",
		tier = tier,
		key = key,
		count = 1,
		at = now,
		expires = now + ttl,
	}
end

local function sameGroup(a: Notice, b: Notice, now: number): boolean
	return a.key ~= nil and a.key == b.key and now - a.at <= NoticeRules.GROUP_WINDOW
end

local function rankOf(n: Notice): number
	return NoticeRules.RANK[n.tier]
end

-- Adds a notice. Returns "grouped" (merged into an existing one, which
-- takes the newer text), "show" (display now), or "queued".
function NoticeRules.push(state: State, notice: Notice, now: number): "grouped" | "show" | "queued"
	for _, list in { state.visible, state.queue } do
		for _, existing in list do
			if sameGroup(existing, notice, now) then
				existing.count += 1
				existing.text = notice.text
				existing.at = now
				existing.expires = math.max(existing.expires, notice.expires)
				return "grouped"
			end
		end
	end
	if notice.tier == "critical" or notice.tier == "action" then
		return "show"
	end
	table.insert(state.queue, notice)
	-- highest tier first, then oldest first
	table.sort(state.queue, function(a, b)
		if rankOf(a) ~= rankOf(b) then
			return rankOf(a) > rankOf(b)
		end
		return a.at < b.at
	end)
	while #state.queue > NoticeRules.MAX_QUEUE do
		table.remove(state.queue) -- the lowest-ranked, newest one
	end
	return "queued"
end

-- Is a queued notice held back right now? Combat holds info / ambient
-- (protected combat visibility, PX02-76); `quiet` (0.48 WP08, PX01-17: the
-- protected opening runs, Player attribute "Prologue") holds every ordinary
-- tier (reward / info / ambient). Critical and action notices never queue.
local ORDINARY: { [string]: boolean } = { reward = true, info = true, ambient = true }
local COMBAT_HELD: { [string]: boolean } = { info = true, ambient = true }

function NoticeRules.held(notice: Notice, inCombat: boolean, quiet: boolean?): boolean
	if quiet and ORDINARY[notice.tier] then
		return true
	end
	return inCombat and COMBAT_HELD[notice.tier] == true
end

-- Which queued notices may appear now. `slots` = free ordinary slots (the
-- device budget minus what is on screen); `inCombat` holds info / ambient
-- (protected combat visibility); `quiet` holds every ordinary tier (see
-- held). Expired notices are dropped unshown.
function NoticeRules.take(state: State, now: number, slots: number, inCombat: boolean, quiet: boolean?): { Notice }
	local out: { Notice } = {}
	local keep: { Notice } = {}
	for _, notice in state.queue do
		if notice.expires < now then
			continue -- stale: never shown late
		end
		local held = NoticeRules.held(notice, inCombat, quiet)
		if not held and #out < slots then
			table.insert(out, notice)
		else
			table.insert(keep, notice)
		end
	end
	state.queue = keep
	return out
end

-- Drops queued notices whose key starts with `prefix` (the fact they
-- describe was invalidated, e.g. a cancelled transfer).
function NoticeRules.cancel(state: State, prefix: string): number
	local keep: { Notice } = {}
	local dropped = 0
	for _, notice in state.queue do
		if notice.key and string.sub(notice.key, 1, #prefix) == prefix then
			dropped += 1
		else
			table.insert(keep, notice)
		end
	end
	state.queue = keep
	return dropped
end

-- On-screen budget: how many ordinary toasts may be visible at once.
function NoticeRules.budget(touch: boolean, smallScreen: boolean): number
	if smallScreen then
		return 1
	end
	return if touch then 2 else 3
end

-- The text shown for a grouped notice.
function NoticeRules.label(notice: Notice): string
	return if notice.count > 1 then `{notice.text} (x{notice.count})` else notice.text
end

return NoticeRules
