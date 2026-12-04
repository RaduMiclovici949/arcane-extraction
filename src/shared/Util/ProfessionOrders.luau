--!strict
-- 0.47 G commissions (OB-F-51): pure rules of the profession rank 3 / 4
-- orders (Config/ProfessionOrders047; ProfessionOrderService applies them,
-- ProfessionService shows them). Lune-tested in tests/Commissions047G.spec.
--   * an order is offered only at its rank (3 service, 4 commission) of its
--     track (ProfessionService:Rank)
--   * once per cycle: receipt proforder:<orderId>:<cycle> (UTC day for a
--     service, UTC week for a commission), so nothing pays twice
--   * the fact is real: owned bag items of the track's own work (taken, each
--     UID once) or committed receipts of the track in this cycle (read)

local Shared = script.Parent.Parent
local Orders = require(Shared.Config.ProfessionOrders047)
local Items = require(Shared.Config.Items)
local Crafting = require(Shared.Config.Crafting)
local Shops = require(Shared.Config.Shops)
local Caravans = require(Shared.Config.Caravans047)
local Gathering = require(Shared.Config.Gathering047)
local Gardening = require(Shared.Config.Gardening047)
local Restoration = require(Shared.Config.Restoration047)
local Research = require(Shared.Config.Research)
local AcquisitionKeys = require(Shared.Util.AcquisitionKeys)

local ProfessionOrders = {}

export type ItemLike = { uid: string, id: string, tier: number?, c: string?, bound: boolean?, u: boolean? }

-- A bought item is never a brew: everything a shop or caravan sells.
local sold: { [string]: boolean } = {}
for _, list in { Shops.Tavern, Shops.Home, Shops.Vendor047.Tavern, Shops.Vendor047.Home } do
	for _, offer in list :: { any } do
		sold[offer.templateId] = true
	end
end
for _, caravan in Caravans.List do
	for _, id in caravan.stock do
		sold[id] = true
	end
end
-- brewed = the consumable output of a Cauldron recipe that nobody sells
local brewed: { [string]: boolean } = {}
for _, recipe in Crafting.Recipes :: { [string]: any } do
	local output = (Items :: any)[recipe.output]
	if recipe.where == "Cauldron" and output and output.kind == "Consumable" and not sold[recipe.output] then
		brewed[recipe.output] = true
	end
end
local harvested: { [string]: boolean } = {}
for _, profile in Gardening.List do
	harvested[profile.item] = true
end

ProfessionOrders.Brewed = table.freeze(brewed)
ProfessionOrders.Harvested = table.freeze(harvested)

-- types -> range of a RequestProfessionOrder argument.
function ProfessionOrders.parse(orderId: unknown): Orders.Order?
	if type(orderId) ~= "string" or #orderId > 80 then
		return nil
	end
	return Orders.ById[orderId]
end

function ProfessionOrders.cycleSeconds(order: Orders.Order): number
	return (Orders.Kinds :: any)[order.kind].cycle
end

function ProfessionOrders.cycle(order: Orders.Order, now: number): number
	return math.floor(now / ProfessionOrders.cycleSeconds(order))
end

function ProfessionOrders.cycleStart(order: Orders.Order, now: number): number
	return ProfessionOrders.cycle(order, now) * ProfessionOrders.cycleSeconds(order)
end

function ProfessionOrders.receiptKind(order: Orders.Order): string
	return (Orders.Kinds :: any)[order.kind].receiptKind
end

function ProfessionOrders.receiptKey(order: Orders.Order, now: number): string
	return `{Orders.ReceiptPrefix}:{order.id}:{ProfessionOrders.cycle(order, now)}`
end

function ProfessionOrders.unlocked(order: Orders.Order, rank: number): boolean
	return type(rank) == "number" and rank >= order.rank
end

local function tierOf(item: ItemLike): number
	local template = (Items :: any)[item.id]
	return item.tier or (if template then template.tier else 0)
end

-- The restoration receipts that prove THIS uid was restored (D -> W, W -> F).
function ProfessionOrders.restoredKeys(item: ItemLike): { string }
	local profile = Restoration.ByItem[item.id]
	if not profile then
		return {}
	end
	return { `{profile.receipt}:{item.uid}:D`, `{profile.receipt}:{item.uid}:W` }
end

-- Does the bag item `item` prove `order` (one unit)? `has(key)` = a committed receipt.
function ProfessionOrders.matches(order: Orders.Order, item: ItemLike, has: (string) -> boolean): boolean
	if type(item) ~= "table" or type(item.id) ~= "string" or item.bound or item.u then
		return false
	end
	if order.minTier and tierOf(item) < order.minTier then
		return false
	end
	local fact = order.fact
	if fact == "gathered" then
		return Gathering.LiveItems[item.id] == true
			and (order.quality == nil or table.find(order.quality, item.c or "F") ~= nil)
	elseif fact == "brewed" then
		return brewed[item.id] == true
	elseif fact == "runestone" then
		local template = (Items :: any)[item.id]
		return template ~= nil and template.kind == "Runestone"
	elseif fact == "harvest" then
		return harvested[item.id] == true
	elseif fact == "restored" then
		if order.grade and (item.c or "F") ~= order.grade then
			return false
		end
		local keys = ProfessionOrders.restoredKeys(item)
		if order.grade == "F" then
			-- fully restored by a restoration: the W -> F service committed
			return keys[2] ~= nil and has(keys[2])
		end
		for _, key in keys do
			if has(key) then
				return true
			end
		end
	end
	return false
end

-- The bag uids an item order takes (nil = not enough proof in the bag).
function ProfessionOrders.pick(order: Orders.Order, carried: { ItemLike }, has: (string) -> boolean): { string }?
	if Orders.Facts[order.fact] ~= "item" then
		return nil
	end
	local out: { string } = {}
	for _, item in carried do
		if ProfessionOrders.matches(order, item, has) then
			table.insert(out, item.uid)
			if #out >= order.count then
				return out
			end
		end
	end
	return nil
end

-- Committed receipts of a receipt order's track in the current cycle.
function ProfessionOrders.receiptCount(order: Orders.Order, receipts: any, now: number): number
	local prefix = if order.fact == "discovery"
		then "discovery:"
		elseif order.fact == "research" then "research:"
		else nil
	if not prefix or type(receipts) ~= "table" then
		return 0
	end
	local since = ProfessionOrders.cycleStart(order, now)
	local n = 0
	for key, receipt in receipts do
		if
			type(key) == "string"
			and string.sub(key, 1, #prefix) == prefix
			and type(receipt) == "table"
			and type(receipt.At) == "number"
			and receipt.At >= since
			and receipt.At <= now
		then
			local ok = true
			if order.minTier and order.fact == "research" then
				local def = (Research.ById :: any)[string.sub(key, #prefix + 1)]
				ok = def ~= nil and (def.minHouseTier or 0) >= order.minTier
			end
			if ok then
				n += 1
			end
		end
	end
	return n
end

-- Why `order` can't be fulfilled now (a Strings key), or nil.
export type Context = {
	rank: number,
	done: boolean,
	carried: { ItemLike }?,
	receipts: any?,
	has: (string) -> boolean,
	now: number,
}
function ProfessionOrders.refusal(order: Orders.Order, ctx: Context): string?
	if not ProfessionOrders.unlocked(order, ctx.rank) then
		return "ProfessionOrder.NeedsRank"
	elseif ctx.done then
		return if order.kind == "service" then "ProfessionOrder.DoneToday" else "ProfessionOrder.DoneThisWeek"
	end
	if Orders.Facts[order.fact] == "item" then
		if not ProfessionOrders.pick(order, ctx.carried or {}, ctx.has) then
			return "ProfessionOrder.NeedsGoods"
		end
	elseif ProfessionOrders.receiptCount(order, ctx.receipts, ctx.now) < order.count then
		return "ProfessionOrder.NeedsRecord"
	end
	return nil
end

-- The orders fulfilled in their current cycle (the Professions tab).
function ProfessionOrders.doneMap(has: (string) -> boolean, now: number): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, order in Orders.List do
		if has(ProfessionOrders.receiptKey(order, now)) then
			out[order.id] = true
		end
	end
	return out
end

-- FA-0.47-16 (OB-G-69): the repeatable salvage commission (Orders.Salvage).
-- Verified repairs = the restoration receipts of its profile committed this
-- UTC week; slot n of the week is payable only once n repairs exist, so one
-- repair never pays twice and nothing pays without a repair.
function ProfessionOrders.salvageWeek(now: number): number
	return math.floor(now / Orders.SalvageWeek)
end

function ProfessionOrders.salvageRepairs(entry: Orders.Salvage, receipts: any, now: number): number
	local profile = Restoration.ById[entry.profile]
	if not profile or type(receipts) ~= "table" then
		return 0
	end
	local prefix = profile.receipt .. ":"
	local since = ProfessionOrders.salvageWeek(now) * Orders.SalvageWeek
	local n = 0
	for key, receipt in receipts do
		if
			type(key) == "string"
			and string.sub(key, 1, #prefix) == prefix
			and type(receipt) == "table"
			and type(receipt.At) == "number"
			and receipt.At >= since
			and receipt.At <= now
		then
			n += 1
		end
	end
	return n
end

-- The receipt (key, Kind) of weekly slot `slot` (1..perWeek).
function ProfessionOrders.salvageKey(entry: Orders.Salvage, now: number, slot: number): (string, string)
	local key, kind = AcquisitionKeys.forWork(entry.source, `{ProfessionOrders.salvageWeek(now)}.{slot}`)
	return key :: string, kind :: string
end

-- Slots paid this week.
function ProfessionOrders.salvagePaid(entry: Orders.Salvage, has: (string) -> boolean, now: number): number
	local paid = 0
	for slot = 1, entry.perWeek do
		if has((ProfessionOrders.salvageKey(entry, now, slot))) then
			paid = slot
		end
	end
	return paid
end

-- The next payable slot, or nil and why (a Strings key).
function ProfessionOrders.salvageSlot(
	entry: Orders.Salvage,
	siteId: string?,
	has: (string) -> boolean,
	receipts: any,
	now: number
): (number?, string?)
	if siteId ~= entry.site then
		return nil, "ProfessionOrder.SalvageWrongDesk"
	end
	local paid = ProfessionOrders.salvagePaid(entry, has, now)
	if paid >= entry.perWeek then
		return nil, "ProfessionOrder.SalvageWeekDone"
	end
	if ProfessionOrders.salvageRepairs(entry, receipts, now) <= paid then
		return nil, "ProfessionOrder.SalvageNeedsRepair"
	end
	return paid + 1, nil
end

-- Paid slots this week per salvage commission (the Professions tab).
function ProfessionOrders.salvageView(has: (string) -> boolean, now: number): { [string]: number }
	local out: { [string]: number } = {}
	for _, entry in Orders.Salvage do
		out[entry.id] = ProfessionOrders.salvagePaid(entry, has, now)
	end
	return out
end

return table.freeze(ProfessionOrders)
