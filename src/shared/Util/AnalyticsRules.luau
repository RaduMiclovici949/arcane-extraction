--!strict
-- 0.48 WP12 analytics rules (pure; Bible §32; docs/audits/0.48/ANALYTICS.md).
-- Schema: Config/Analytics048. Used by ExperienceAnalyticsService (server) and
-- by tests / offline reporting. No engine calls, no clocks: callers pass time.
--
--   payload(name, fields)        privacy whitelist -> ordered custom fields, or
--                                nil + reason (unknown event, extra / unknown
--                                field, value outside its vocabulary, too many)
--   dedupeKey(name, key?)        the per-session dedupe key of an event
--   firstTime(seen, key)         true the first time a key is seen (records it)
--   stepAllowed(logged, name)    funnel order: the event's `after` steps were
--                                logged in this session
--   allow(rate, now)             rate cap (per minute + per session)
--   bucket(seconds)              elapsed bucket label
--   classify(kind, count)        frustration class or nil
--   cohort(facts)                New / Early / Established / Returning
--   streak(n)                    "1" / "2" / "3+" / nil
--   nth(n)                       "First" / "Second" / "Later" / nil
--   family(featureId)            feature family (prefix before the dot)
--   denominator(name)            the event's denominator definition
--   matureAt(cohortDay, window)  first day a retention cohort can be read
--   isMature(cohortDay, today, window)
--   rate(successes, n)           { rate, low, high, n, descriptive } with a
--                                Wilson 95 % interval (PX08-18)

local Config = require(script.Parent.Parent.Config.Analytics048)

local AnalyticsRules = {}

export type Field = { key: string, value: string }
export type Rate = { rate: number?, low: number?, high: number?, n: number, descriptive: boolean }
export type RateState = { windowStart: number, inWindow: number, total: number }

-- The ordered custom fields for `name`, or nil + why. Only keys the event
-- allows, only values in the key's vocabulary, never more than MaxFields.
function AnalyticsRules.payload(name: string, fields: { [string]: any }?): ({ Field }?, string?)
	local event = Config.Events[name]
	if not event then
		return nil, "event"
	end
	local given: { [string]: any } = fields or {}
	for key in pairs(given) do
		if type(key) ~= "string" or not table.find(event.fields, key) then
			return nil, `field:{tostring(key)}`
		end
	end
	if #event.fields > Config.MaxFields then
		return nil, "tooMany"
	end
	local out: { Field } = {}
	for _, key in event.fields do
		local value = given[key]
		if value ~= nil then
			local vocabulary = Config.Fields[key]
			if not vocabulary or type(value) ~= "string" or not vocabulary[value] then
				return nil, `value:{key}`
			end
			table.insert(out, { key = key, value = value })
		end
	end
	return out, nil
end

function AnalyticsRules.dedupeKey(name: string, key: string?): string
	local event = Config.Events[name]
	if event and event.dedupe == "key" and key ~= nil then
		return `{name}|{key}`
	end
	return name
end

function AnalyticsRules.firstTime(seen: { [string]: boolean }, key: string): boolean
	if seen[key] then
		return false
	end
	seen[key] = true
	return true
end

function AnalyticsRules.stepAllowed(logged: { [string]: boolean }, name: string): boolean
	local event = Config.Events[name]
	if not event then
		return false
	end
	local after: { string } = event.after or {}
	for _, before in after do
		if not logged[before] then
			return false
		end
	end
	return true
end

function AnalyticsRules.newRate(now: number): RateState
	return { windowStart = now, inWindow = 0, total = 0 }
end

-- Counts one event if under the caps. Returns false when it must be dropped.
function AnalyticsRules.allow(rate: RateState, now: number): boolean
	if rate.total >= Config.SessionCap then
		return false
	end
	if now - rate.windowStart >= 60 then
		rate.windowStart = now
		rate.inWindow = 0
	end
	if rate.inWindow >= Config.RatePerMinute then
		return false
	end
	rate.inWindow += 1
	rate.total += 1
	return true
end

function AnalyticsRules.bucket(seconds: number?): string?
	if type(seconds) ~= "number" or seconds ~= seconds or seconds < 0 then
		return nil
	end
	for index, edge in Config.BucketEdges do
		if seconds < edge then
			return Config.BucketLabels[index]
		end
	end
	return Config.BucketOver
end

-- Clamped whole seconds for an event value (never an exact long duration).
function AnalyticsRules.value(seconds: number?): number
	if type(seconds) ~= "number" or seconds ~= seconds or seconds < 0 then
		return 0
	end
	return math.min(Config.MaxValueSeconds, math.floor(seconds + 0.5))
end

-- Frustration class of a friction kind seen `count` times this session.
function AnalyticsRules.classify(kind: string, count: number?): string?
	local c = Config.Classification
	if c.Technical[kind] then
		return "Technical"
	elseif c.IntendedDifficulty[kind] then
		return "IntendedDifficulty"
	elseif c.Choice[kind] then
		return "Choice"
	elseif c.Unclear[kind] then
		return "Unclear"
	elseif c.UnclearIfRepeated[kind] then
		return if (count or 1) >= Config.RepeatAfter then "Unclear" else nil
	end
	return nil
end

export type CohortFacts = {
	inTutorial: boolean?,
	extractions: number?,
	beginner: boolean?,
	returning: boolean?,
}

function AnalyticsRules.cohort(facts: CohortFacts): string
	if facts.returning then
		return "Returning"
	elseif facts.inTutorial or (facts.extractions or 0) <= 0 then
		return "New"
	elseif facts.beginner then
		return "Early"
	end
	return "Established"
end

function AnalyticsRules.streak(n: number?): string?
	if type(n) ~= "number" or n < 1 then
		return nil
	end
	return if n >= 3 then "3+" else tostring(math.floor(n))
end

function AnalyticsRules.nth(n: number?): string?
	if type(n) ~= "number" or n < 1 then
		return nil
	end
	return if n == 1 then "First" elseif n == 2 then "Second" else "Later"
end

function AnalyticsRules.family(featureId: string): string
	return string.match(featureId, "^([^%.]+)") or featureId
end

function AnalyticsRules.denominator(name: string): string?
	local event = Config.Events[name]
	return event and event.denominator
end

-- Retention cohorts (PX08-14): day numbers (whole days since epoch). A D7
-- cohort that joined on day d can be read from day d + 7 + MatureBufferDays.
function AnalyticsRules.matureAt(cohortDay: number, window: string): number?
	local days = Config.RetentionWindows[window]
	if not days then
		return nil
	end
	return cohortDay + days + Config.MatureBufferDays
end

function AnalyticsRules.isMature(cohortDay: number, today: number, window: string): boolean
	local at = AnalyticsRules.matureAt(cohortDay, window)
	return at ~= nil and today >= at
end

-- A proportion with its uncertainty (Wilson score interval, z = 1.96). Below
-- MinSample it is flagged descriptive: no claim of a population rate.
function AnalyticsRules.rate(successes: number, n: number): Rate
	if n <= 0 or successes < 0 or successes > n then
		return { rate = nil, low = nil, high = nil, n = math.max(0, n), descriptive = true }
	end
	local z = 1.96
	local p = successes / n
	local denom = 1 + z * z / n
	local centre = (p + z * z / (2 * n)) / denom
	local margin = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / denom
	return {
		rate = p,
		low = math.max(0, centre - margin),
		high = math.min(1, centre + margin),
		n = n,
		descriptive = n < Config.MinSample,
	}
end

return table.freeze(AnalyticsRules)
