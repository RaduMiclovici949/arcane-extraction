--!strict
-- 0.47 Chapter B01: pure expedition modifier rules (Config/ExpeditionModifiers).
--   * schedule: time is cut into windows of WindowSeconds; each (region,
--     window) hashes to one of ScheduleSlots slots: slots 1..4 are the
--     region's four modifiers, the rest are quiet. Deterministic from the
--     clock alone, so the Tavern board (QueueService) and the map server
--     (ExpeditionModifierService) agree without any cross-server message.
--   * at most ConcurrencyCap (1) modifier per region at any time: windows
--     never overlap.
--   * once-ledger: run-scoped guards (one rare cache attempt per run).

local Modifiers = require(script.Parent.Parent.Config.ExpeditionModifiers)

local ModifierRules = {}

export type Active = {
	id: string,
	kind: string,
	region: string,
	window: number,
	startsAt: number,
	endsAt: number,
}

-- Stable small hash of a string (no engine randomness, same on every server).
function ModifierRules.hash(text: string): number
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + string.byte(text, i)) % 2147483647
	end
	return h
end

function ModifierRules.window(now: number): number
	return math.floor(now / Modifiers.WindowSeconds)
end

-- The modifier active in `region` at `now` (nil = quiet window / unknown region).
function ModifierRules.at(region: string, now: number): Active?
	local rows = Modifiers.ByRegion[region]
	if not rows then
		return nil
	end
	local window = ModifierRules.window(now)
	local slot = ModifierRules.hash(`{region}:{window}`) % Modifiers.ScheduleSlots + 1
	local def = rows[slot]
	if not def then
		return nil
	end
	local startsAt = window * Modifiers.WindowSeconds
	return {
		id = def.id,
		kind = def.kind,
		region = region,
		window = window,
		startsAt = startsAt,
		endsAt = startsAt + math.min(def.duration, Modifiers.WindowSeconds),
	}
end

-- Every modifier active in `region` at `now` (the cap: never more than one).
function ModifierRules.activeList(region: string, now: number): { Active }
	local active = ModifierRules.at(region, now)
	local list: { Active } = {}
	if active and now >= active.startsAt and now < active.endsAt then
		table.insert(list, active)
	end
	return list
end

-- The next modifier of `region` that starts after `now` (searches a day ahead).
function ModifierRules.nextAfter(region: string, now: number): Active?
	local window = ModifierRules.window(now)
	for step = 1, math.ceil(86400 / Modifiers.WindowSeconds) do
		local active = ModifierRules.at(region, (window + step) * Modifiers.WindowSeconds)
		if active then
			return active
		end
	end
	return nil
end

-- Run-scoped "only once" guard: true the first time `key` is taken.
function ModifierRules.takeOnce(ledger: { [string]: boolean }, key: string): boolean
	if ledger[key] then
		return false
	end
	ledger[key] = true
	return true
end

-- The guard key for the one rare cache attempt of a run (per player: a run
-- belongs to one player; a run spanning two anomaly windows still gets one).
function ModifierRules.cacheKey(runId: string): string
	return `{runId}:rareCache`
end

return table.freeze(ModifierRules)
