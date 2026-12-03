--!strict
-- Passive business rules (0.46 WP11: M8.28, FB.24, FB.25). Pure: the server
-- (BusinessService) decides with it, the business desk previews with it
-- (FB.24 "shown before purchase"), Lune tests pin it.
--
-- State (save `Businesses`): Owned[id] = tier 1-3, LastCollected = when the
-- shared till was last emptied (Clock.now). All businesses fill one till at
-- their combined rate, capped by the neighborhood's income cap, for at most
-- the production cap hours (8 h, 16 h with a Treasury).

local Businesses = require(script.Parent.Parent.Config.Businesses)

export type State = { Owned: { [string]: number }, LastCollected: number }
export type Preview = {
	id: string,
	action: "Buy" | "Upgrade",
	tier: number, -- tier after the purchase
	cost: number,
	rateBefore: number, -- capped gold/hour now
	rateAfter: number, -- capped gold/hour after
	rawAfter: number, -- uncapped gold/hour after (shows what the cap cuts)
	cap: number,
	blocked: string?,
}

local BusinessRules = {}

function BusinessRules.tierRate(id: string, tier: number): number
	local def = Businesses.ById[id]
	local mult = Businesses.TierRate[tier]
	return if def and mult then math.floor(def.goldPerHour * mult) else 0
end

function BusinessRules.cap(neighborhoodTier: number): number
	return Businesses.IncomeCap[math.clamp(neighborhoodTier, 1, #Businesses.IncomeCap)]
end

-- Uncapped gold/hour of everything owned.
function BusinessRules.rawRate(owned: { [string]: number }): number
	local total = 0
	for id, tier in owned do
		total += BusinessRules.tierRate(id, tier)
	end
	return total
end

-- Gold/hour actually earned (capped), the uncapped rate and the cap.
function BusinessRules.rate(owned: { [string]: number }, neighborhoodTier: number): (number, number, number)
	local raw = BusinessRules.rawRate(owned)
	local cap = BusinessRules.cap(neighborhoodTier)
	return math.min(raw, cap), raw, cap
end

-- Gold in the till right now, and whether it hit the hours cap.
function BusinessRules.pending(state: State, now: number, neighborhoodTier: number, capHours: number): (number, boolean)
	local rate = BusinessRules.rate(state.Owned, neighborhoodTier)
	if rate <= 0 then
		return 0, false
	end
	local capSeconds = capHours * 3600
	local elapsed = math.clamp(now - state.LastCollected, 0, capSeconds)
	return math.floor(rate * elapsed / 3600), elapsed >= capSeconds
end

-- Price of the next tier of this business (nil = max tier / unknown).
function BusinessRules.nextCost(id: string, currentTier: number): number?
	local def = Businesses.ById[id]
	local mult = Businesses.TierCost[currentTier + 1]
	return if def and mult then def.cost * mult else nil
end

-- What buying / upgrading `id` would do, and why it can't (blocked).
function BusinessRules.preview(
	state: State,
	id: string,
	level: number,
	neighborhoodTier: number,
	hasHouse: boolean
): Preview?
	local def = Businesses.ById[id]
	if not def then
		return nil
	end
	local current = state.Owned[id] or 0
	local cost = BusinessRules.nextCost(id, current)
	local after = table.clone(state.Owned)
	after[id] = math.min(current + 1, Businesses.MaxTier)
	local before = BusinessRules.rate(state.Owned, neighborhoodTier)
	local capped, raw, cap = BusinessRules.rate(after, neighborhoodTier)
	local blocked: string? = nil
	if not hasHouse then
		blocked = "buy a house first"
	elseif not cost then
		blocked = "already at the highest tier"
	elseif current == 0 and level < def.level then
		blocked = `unlocks at level {def.level}`
	end
	return {
		id = id,
		action = if current == 0 then "Buy" else "Upgrade",
		tier = after[id],
		cost = cost or 0,
		rateBefore = before,
		rateAfter = capped,
		rawAfter = raw,
		cap = cap,
		blocked = blocked,
	}
end

return BusinessRules
