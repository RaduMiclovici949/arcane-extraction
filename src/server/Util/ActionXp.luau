--!strict
-- Action XP rules (0.46 WP16; FB.27, FB.28, M5.B4). Pure, unit-tested.
--   Action XP per canonical event x region tier factor, capped per rolling
--   15 minutes (no XP for PvP farming, passive claims, transfers, buying or
--   training targets: those events simply don't exist here).
--   Extraction bonus = tier target x meaningful-activity fraction, where the
--   fraction is the run's action XP over the tier target (max 1); nothing on
--   death, arrest or a safe return.
--   Path mastery: level 1-50, next level = 100 + 20 x level, from the
--   action XP whose school matches the Path (cap 2000 per rolling hour).
-- Numbers marked [DEFAULT] are 0.46 autonomous candidates pending BF calibration.

local ActionXp = {}

ActionXp.Events = table.freeze({
	delivery = 80,
	landmark = 40,
	container = 10,
	burglary = 30,
	creature = 40,
	down = 25,
	arrest = 60,
	boss = 100,
})
ActionXp.TierFactor = table.freeze({ 1, 1.25, 1.5, 2 }) -- [DEFAULT]
ActionXp.WindowSeconds = 15 * 60
ActionXp.WindowCap = 600 -- action XP per rolling 15 min before the tier factor [DEFAULT]
ActionXp.ExtractionTarget = table.freeze({ 200, 430, 490, 1125 })
ActionXp.DownRepeatSeconds = 10 * 60 -- the same victim pays nothing again for 10 min (anti PvP farming)

ActionXp.PathMaxLevel = 50
ActionXp.PathHourCap = 2000
-- Cosmetic milestone levels (M5.B4): announced; titles shown on the nameplate.
ActionXp.PathMilestones = table.freeze({ [1] = true, [10] = true, [25] = true, [40] = true, [50] = true })
-- Paths without an element: the event kinds / spell traits that are their school.
ActionXp.PathSchools = table.freeze({
	Lifebinder = table.freeze({ casts = "heal" }),
	Spellwarden = table.freeze({ casts = "ward" }),
	Trickster = table.freeze({ events = table.freeze({ burglary = true, container = true }) }),
	Wayfarer = table.freeze({ events = table.freeze({ landmark = true, delivery = true }) }),
	Battlemage = table.freeze({ events = table.freeze({ creature = true, down = true, boss = true, arrest = true }) }),
})
ActionXp.CombatEvents = table.freeze({ creature = true, down = true, boss = true, arrest = true })

local function tierOf(tier: number?): number
	local t = if type(tier) == "number" and tier == tier then math.floor(tier) else 1
	return math.clamp(t, 1, #ActionXp.TierFactor)
end

-- Base XP for `event` in a region of `tier` (0 for unknown events).
function ActionXp.amount(event: string, tier: number?): number
	local base = (ActionXp.Events :: any)[event]
	if not base then
		return 0
	end
	return math.floor(base * ActionXp.TierFactor[tierOf(tier)])
end

export type Log = { { at: number, amount: number } }

-- Grants up to `amount` inside a rolling window of `window` seconds capped at
-- `cap`; records the grant in `log` (mutated) and returns what was granted.
function ActionXp.take(log: Log, now: number, amount: number, cap: number, window: number): number
	local i = 1
	local used = 0
	while i <= #log do
		if now - log[i].at >= window then
			table.remove(log, i)
		else
			used += log[i].amount
			i += 1
		end
	end
	local granted = math.max(0, math.min(math.floor(amount), cap - used))
	if granted > 0 then
		table.insert(log, { at = now, amount = granted })
	end
	return granted
end

-- Action XP cap for a region tier (the window cap scales with the tier factor).
function ActionXp.windowCap(tier: number?): number
	return math.floor(ActionXp.WindowCap * ActionXp.TierFactor[tierOf(tier)])
end

-- FB.28: extraction bonus for a settled run.
function ActionXp.extractionBonus(outcome: string, tier: number?, runActionXp: number): number
	if outcome ~= "Extracted" then
		return 0
	end
	local target = ActionXp.ExtractionTarget[tierOf(tier)]
	local earned = if runActionXp == runActionXp then math.max(0, runActionXp) else 0
	return math.floor(target * math.min(1, earned / target))
end

-- M5.B4: XP from `level` to the next Path level (0 at max).
function ActionXp.pathNext(level: number): number
	if level >= ActionXp.PathMaxLevel then
		return 0
	end
	return 100 + 20 * level
end

-- Path level for total mastery XP (bad input = level 1).
function ActionXp.pathLevel(xp: number): number
	local left = if type(xp) == "number" and xp == xp then math.max(0, xp) else 0
	local level = 1
	while level < ActionXp.PathMaxLevel and left >= ActionXp.pathNext(level) do
		left -= ActionXp.pathNext(level)
		level += 1
	end
	return level
end

export type Cast = { element: string?, heal: boolean?, ward: boolean?, at: number }

-- Does action XP from `event` (with the player's last accepted cast) count
-- toward `pathId`'s mastery? Element Paths need a combat event made with a
-- spell of their element in the last 30 s.
function ActionXp.pathMatches(path: any, event: string, cast: Cast?, now: number): boolean
	local recent = cast ~= nil and now - cast.at <= 30
	if path.primary.element then
		return ActionXp.CombatEvents[event] == true and recent and (cast :: Cast).element == path.primary.element
	end
	local school = (ActionXp.PathSchools :: any)[path.id]
	if not school then
		return false
	end
	if school.events then
		return school.events[event] == true
	end
	return recent and (cast :: any)[school.casts] == true
end

return table.freeze(ActionXp)
