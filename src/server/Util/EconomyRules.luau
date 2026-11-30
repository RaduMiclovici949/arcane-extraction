--!strict
-- Economy rules (Update 0.3 WP6). Pure, unit-tested. Candidate numbers
-- (FINAL_BALANCE_AND_ECONOMY / GAMEPLAY_CONTRACTS E-F); not live tuning.
--
-- Market: wizard level 5 + trade training; 3 free listings; 24 h expiry;
--   1% listing fee + 5% sale tax (both gold sinks); no negative gold.
-- Offline jobs (craft / research / business): server timestamps only;
--   completing twice, claiming twice, or the clock going backwards never
--   pays twice or early. Passive income is capped (never exceeds the cap
--   however long the player is away, or how often they claim).
-- Property: visitors may look, never take or store; only the owner withdraws.

local EconomyRules = {}

EconomyRules.MarketMinLevel = 5
EconomyRules.FreeListings = 3
EconomyRules.ListingHours = 24
EconomyRules.ListingFee = 0.01
EconomyRules.SaleTax = 0.05

function EconomyRules.canTrade(level: number, trained: boolean): boolean
	return trained and level >= EconomyRules.MarketMinLevel
end

function EconomyRules.canList(activeListings: number, extraSlots: number?): boolean
	return activeListings < EconomyRules.FreeListings + (extraSlots or 0)
end

-- Fee paid when listing, tax kept from the sale, seller's proceeds.
function EconomyRules.marketCosts(price: number): (number, number, number)
	local fee = math.ceil(price * EconomyRules.ListingFee)
	local tax = math.ceil(price * EconomyRules.SaleTax)
	return fee, tax, price - tax
end

export type Job = { startedAt: number, seconds: number, claimed: boolean }

function EconomyRules.newJob(now: number, seconds: number): Job
	return { startedAt = now, seconds = math.max(0, seconds), claimed = false }
end

function EconomyRules.jobDone(job: Job, now: number): boolean
	return now >= job.startedAt + job.seconds
end

-- Claims a finished job once. Returns true only the first time it's done.
function EconomyRules.claimJob(job: Job, now: number): boolean
	if job.claimed or not EconomyRules.jobDone(job, now) then
		return false
	end
	job.claimed = true
	return true
end

-- Passive income since `lastCollected`, capped. Never negative (a clock
-- that goes backwards gives 0), never above `cap` per collection.
function EconomyRules.passiveIncome(perHour: number, lastCollected: number, now: number, cap: number): number
	local hours = math.max(0, now - lastCollected) / 3600
	return math.floor(math.min(cap, perHour * hours))
end

export type Role = "Owner" | "Visitor"

function EconomyRules.propertyAllows(role: Role, action: string): boolean
	if role == "Owner" then
		return true
	end
	return action == "View" or action == "Sit" -- visitors never store, take or edit
end

return EconomyRules
