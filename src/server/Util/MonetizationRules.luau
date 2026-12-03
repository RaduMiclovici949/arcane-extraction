--!strict
-- 0.46 WP16 mock monetization rules (M6.3, M12.5, M12.13, A23). Pure,
-- unit-tested. Operates on the save's Entitlements (owner: PurchaseService).
-- Nothing here can make a real purchase; every product stays MOCK (A24).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Products = require(ReplicatedStorage.Shared.Config.Products)

local MonetizationRules = {}

local WEEK = 7 * 86400
local MONTH = 30 * 86400

-- Paid gold granted in the rolling 7 days before `now` (all gold packs).
function MonetizationRules.paidGoldLastWeek(history: { any }, now: number): number
	local total = 0
	for _, entry in history do
		local product = Products.BySku[entry.Sku]
		if product and product.kind == "Gold" and entry.Result == "Granted" and now - entry.At < WEEK then
			total += product.amount or 0
		end
	end
	return total
end

function MonetizationRules.goldPackAllowed(history: { any }, now: number, sku: string): boolean
	local product = Products.BySku[sku]
	if not product or product.kind ~= "Gold" then
		return false
	end
	return MonetizationRules.paidGoldLastWeek(history, now) + (product.amount or 0) <= Products.PaidGoldPerWeek
end

-- Candidate Robux spent in the last 30 days (granted purchases only).
function MonetizationRules.spentLast30(history: { any }, now: number): number
	local total = 0
	for _, entry in history do
		local product = Products.BySku[entry.Sku]
		if product and entry.Result == "Granted" and now - entry.At < MONTH then
			total += product.displayPrice
		end
	end
	return total
end

-- M12.13 spending control: 0 = no limit.
function MonetizationRules.spendAllowed(limit: number, spent: number, price: number): boolean
	return limit <= 0 or spent + price <= limit
end

function MonetizationRules.clubActive(state: any, now: number): boolean
	local expires = state and state.Subscriptions and state.Subscriptions.ArchmageClub
	return expires ~= nil and now < expires
end

-- Extra wizard-XP and mastery multipliers (added inside the shared caps).
function MonetizationRules.extras(state: any, now: number): (number, number)
	if not state then
		return 0, 0
	end
	local xp, mastery = 0, 0
	local balances = state.Balances or {}
	if (balances.BoostXP or 0) > 0 then
		xp += Products.BoostXp
	end
	if (balances.BoostMastery or 0) > 0 then
		mastery += Products.BoostMastery
	end
	if MonetizationRules.clubActive(state, now) then
		xp += Products.ClubXp
		mastery += Products.ClubMastery
	end
	return xp, mastery
end

-- Boost time only runs while the player is online (call per online tick).
function MonetizationRules.tickBoosts(state: any, seconds: number)
	local balances = state and state.Balances
	if not balances then
		return
	end
	for _, id in { "BoostXP", "BoostMastery" } do
		if (balances[id] or 0) > 0 then
			balances[id] = math.max(0, balances[id] - seconds)
		end
	end
end

return MonetizationRules
