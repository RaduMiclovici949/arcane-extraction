--!strict
-- Durable entitlement fulfilment (Update 0.3 WP9). Pure, unit-tested.
-- Operates on the save's `Entitlements` (owner: PurchaseService):
--   { Owned = { [id] = count }, Balances = { [id] = n },
--     Subscriptions = { [id] = expiresAt }, Pending = { { Receipt, Sku } },
--     History = { { Receipt, Sku, At, Result } } }   (History bounded)
-- Every receipt is applied at most once (the caller also records it in
-- ReceiptService as "purchase:<receipt id>"). Results:
--   "Granted"   applied now
--   "Duplicate" already applied (out-of-order / retried receipts are safe)
--   "Rejected"  unknown SKU, policy forbids, or a cap is reached (refund path)
--   "Pending"   can't be delivered right now (e.g. inventory full): kept
--               and claimable later, never lost
-- Paid random items: exact odds come from the same table the roll uses
-- (Config/Lineages premiumOdds) and must be shown before purchase.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Products = require(ReplicatedStorage.Shared.Config.Products)
local MonetizationRules = require(script.Parent.MonetizationRules)
local Lineages = require(ReplicatedStorage.Shared.Config.Lineages)

export type State = {
	Owned: { [string]: number },
	Balances: { [string]: number },
	Subscriptions: { [string]: number },
	Pending: { { Receipt: string, Sku: string } },
	History: { { Receipt: string, Sku: string, At: number, Result: string } },
}

export type Policy = { paidRandomItemsAllowed: boolean, purchasesAllowed: boolean }

local Entitlements = {}

Entitlements.HistoryLimit = 200

function Entitlements.newState(): State
	return { Owned = {}, Balances = {}, Subscriptions = {}, Pending = {}, History = {} }
end

local function seen(state: State, receipt: string): boolean
	for _, entry in state.History do
		if entry.Receipt == receipt and entry.Result ~= "Rejected" then
			return true
		end
	end
	for _, entry in state.Pending do
		if entry.Receipt == receipt then
			return true
		end
	end
	return false
end

local function log(state: State, receipt: string, sku: string, now: number, result: string)
	table.insert(state.History, { Receipt = receipt, Sku = sku, At = now, Result = result })
	while #state.History > Entitlements.HistoryLimit do
		table.remove(state.History, 1)
	end
end

-- Owned count of an entitlement id (all SKUs that grant it).
function Entitlements.count(state: State, id: string): number
	return state.Owned[id] or 0
end

function Entitlements.active(state: State, id: string, now: number): boolean
	local expires = state.Subscriptions[id]
	return expires ~= nil and now < expires
end

-- Applies one receipt. `canDeliver` (optional) says whether items can be
-- delivered now (inventory space); entitlements and balances always can.
function Entitlements.fulfil(
	state: State,
	receipt: string,
	sku: string,
	policy: Policy,
	now: number,
	canDeliver: boolean?
): string
	if type(receipt) ~= "string" or receipt == "" then
		return "Rejected"
	end
	if seen(state, receipt) then
		return "Duplicate"
	end
	local product = Products.BySku[sku]
	if not product or product.retired or product.available == false or not policy.purchasesAllowed then
		log(state, receipt, sku, now, "Rejected")
		return "Rejected"
	end
	if product.kind == "Random" and not policy.paidRandomItemsAllowed then
		log(state, receipt, sku, now, "Rejected")
		return "Rejected"
	end
	if product.kind == "Entitlement" then
		local owned = Entitlements.count(state, product.grants)
		if product.cap and owned >= product.cap then
			log(state, receipt, sku, now, "Rejected")
			return "Rejected"
		end
		state.Owned[product.grants] = owned + 1
	elseif product.kind == "Consumable" then
		state.Balances[product.grants] = (state.Balances[product.grants] or 0) + (product.amount or 1)
	elseif product.kind == "Subscription" or product.kind == "Pass" then
		local from = math.max(now, state.Subscriptions[product.grants] or 0)
		state.Subscriptions[product.grants] = from + (product.days or 30) * 86400
	elseif product.kind == "Gold" then
		-- M6.3: at most 10,000 paid gold per rolling 7 days, all packs together
		if not MonetizationRules.goldPackAllowed(state.History, now, sku) then
			log(state, receipt, sku, now, "Rejected")
			return "Rejected"
		end
		state.Balances.Gold = (state.Balances.Gold or 0) + (product.amount or 0)
	elseif product.kind == "Boost" then
		-- M12.5: one active boost of each kind, no stacking
		if (state.Balances[product.grants] or 0) > 0 then
			log(state, receipt, sku, now, "Rejected")
			return "Rejected"
		end
		state.Balances[product.grants] = product.seconds or 3600
	elseif product.kind == "Cosmetic" or product.kind == "Decor" then
		if (state.Owned[product.grants] or 0) > 0 then
			log(state, receipt, sku, now, "Rejected")
			return "Rejected"
		end
		state.Owned[product.grants] = 1
	elseif product.kind == "Kit" or product.kind == "Service" or product.kind == "Bundle" then
		-- delivered by PurchaseService inside the same claim (items / research / forge)
		state.Balances[`Deliver:{sku}`] = (state.Balances[`Deliver:{sku}`] or 0) + 1
	elseif product.kind == "Random" then
		if canDeliver == false then
			table.insert(state.Pending, { Receipt = receipt, Sku = sku })
			log(state, receipt, sku, now, "Pending")
			return "Pending"
		end
		state.Balances.LineageRolls = (state.Balances.LineageRolls or 0) + 1
	end
	log(state, receipt, sku, now, "Granted")
	return "Granted"
end

-- Delivers pending receipts once possible. Returns how many were delivered.
function Entitlements.claimPending(state: State, now: number): number
	local delivered = 0
	for i = #state.Pending, 1, -1 do
		local entry = state.Pending[i]
		table.remove(state.Pending, i)
		state.Balances.LineageRolls = (state.Balances.LineageRolls or 0) + 1
		log(state, entry.Receipt, entry.Sku, now, "Granted")
		delivered += 1
	end
	return delivered
end

-- Spell slots after paid entitlements, never above the 6-slot maximum.
function Entitlements.spellSlots(state: State, ordinary: number): number
	return math.min(Products.MaxSpellSlots, ordinary + Entitlements.count(state, "ExtraSpellSlot"))
end

-- Paid max-health bonus, capped by the shared +20% persistent cap (A06).
-- Each +5 HP upgrade is 5 % of the 100 base; the retired % product still counts.
function Entitlements.paidMaxHealthPct(state: State): number
	return math.min(0.20, 0.05 * (Entitlements.count(state, "MaxHealthPct5") + Entitlements.count(state, "MaxHealth5")))
end

function Entitlements.paidMaxManaPct(state: State): number
	return math.min(0.20, 0.05 * Entitlements.count(state, "MaxMana5"))
end

-- 0.46 A06: every persistent source (Ascension +1 pp per rank, paid upgrades)
-- shares one +20 % cap per resource. Returns the bonus now and after buying
-- `sku`; equal values mean the purchase would be redundant (denied).
function Entitlements.vitalityPreview(state: State, ascensionRank: number, sku: string): (number, number)
	local product = Products.BySku[sku]
	local resource = if product and product.grants == "MaxMana5" then "mana" else "health"
	local function total(extra: number): number
		local paid = if resource == "mana"
			then 0.05 * (Entitlements.count(state, "MaxMana5") + extra)
			else 0.05 * (Entitlements.count(state, "MaxHealthPct5") + Entitlements.count(state, "MaxHealth5") + extra)
		return math.floor(math.min(0.20, 0.01 * math.max(0, ascensionRank) + paid) * 100 + 0.5) / 100
	end
	local room = if product and product.cap then (Entitlements.count(state, product.grants) < product.cap) else false
	return total(0), if room then total(1) else total(0)
end

-- Exact odds for a paid random product (percent per rarity), shown before buying.
function Entitlements.odds(sku: string): { [string]: number }?
	if sku ~= "LineageRoll" then
		return nil
	end
	local odds: { [string]: number } = {}
	for _, lineage in Lineages.List do
		odds[lineage.rarity] = lineage.premiumOdds
	end
	return odds
end

-- Purchase prompts are never shown on the death / loss screen or in the
-- tutorial, and never to players whose policy forbids purchases.
function Entitlements.canPrompt(context: { screen: string?, inTutorial: boolean? }, policy: Policy): boolean
	if not policy.purchasesAllowed or context.inTutorial then
		return false
	end
	return context.screen ~= "Death" and context.screen ~= "RunLost"
end

return Entitlements
