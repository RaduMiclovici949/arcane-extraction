--!strict
-- Durable market buy orders (0.46 WP16, GC.F.5). Pure over an atomic store
-- (same update(key, fn) interface as TradeLedger), unit-tested with the
-- memory store. The ORDER RECORD ("order:<id>") is the single source of
-- truth: Open -> Filled, or Open -> Cancelled (by the buyer or on expiry).
--
--   buyer  "fund"     gold -= price BEFORE the record exists (escrowed funds:
--                     an unfunded order can never be filled)
--   seller "escrow"   the exact item: stash -> Trades.Escrow, then the record
--                     moves Open -> Filled with a copy (reserving that item)
--   buyer  "receive"  the copy -> stash
--   seller "release"  the item leaves Escrow;  "proceeds" gold += price - fee
--   seller "return"   (fill refused / order gone) Escrow -> stash
--   buyer  "refund"   Cancelled, or the record was never written: gold back.
--                     A filled order is spent; only unspent funds come back,
--                     and no balance ever goes negative.
-- Both sides track the id in Trades.Orders and catch up on their next load.

local ItemRules = require(game:GetService("ReplicatedStorage").Shared.Util.ItemRules)

export type Record = {
	id: string,
	buyer: number,
	templateId: string,
	rarity: string?,
	price: number,
	fee: number,
	state: string, -- "Open" | "Filled" | "Cancelled"
	createdAt: number,
	expiresAt: number,
	seller: number?,
	item: { [string]: any }?,
}
export type Store = { update: (key: string, fn: (any) -> any) -> any }

local OrderLedger = {}

OrderLedger.Hours = 72 -- [DEFAULT]
OrderLedger.MaxOpen = 5 -- [DEFAULT] per buyer

local function key(id: string): string
	return `order:{id}`
end

local function read(store: Store, id: string): Record?
	return store.update(key(id), function()
		return nil
	end)
end

local function applied(save: any, id: string, step: string): boolean
	return save.Trades.Applied[`order:{id}:{step}`] == true
end

local function once(save: any, id: string, step: string, apply: () -> ()): boolean
	if applied(save, id, step) then
		return false
	end
	apply()
	save.Trades.Applied[`order:{id}:{step}`] = true
	return true
end

-- Facts kept as true-valued Applied keys (SaveGuard: Applied values are true):
-- "order:<id>:amount:<price>" funded amount, "order:<id>:uid:<uid>" escrowed item.
local function fact(save: any, id: string, name: string): string?
	local prefix = `order:{id}:{name}:`
	for k in save.Trades.Applied do
		if string.sub(k, 1, #prefix) == prefix then
			return string.sub(k, #prefix + 1)
		end
	end
	return nil
end

local function indexOf(list: { any }, uid: string): number?
	for i, item in list do
		if item.uid == uid then
			return i
		end
	end
	return nil
end

-- Buyer places an order: funds first, then the record. Returns the record
-- or nil + reason (the funds come back at once if the record can't be made).
function OrderLedger.place(
	store: Store,
	save: any,
	buyerId: number,
	id: string,
	templateId: string,
	rarity: string?,
	price: number,
	fee: number,
	now: number
): (Record?, string?)
	if price ~= price or price <= 0 or price % 1 ~= 0 or fee < 0 or fee > price then
		return nil, "bad price"
	end
	if save.Gold < price then
		return nil, "not enough gold"
	end
	local open = 0
	for orderId in save.Trades.Orders do
		if applied(save, orderId, "fund") then
			open += 1 -- only orders this player placed (fills in progress don't count)
		end
	end
	if open >= OrderLedger.MaxOpen then
		return nil, `at most {OrderLedger.MaxOpen} open orders`
	end
	save.Trades.Orders[id] = true
	once(save, id, "fund", function()
		save.Gold -= price
		save.Trades.Applied[`order:{id}:amount:{price}`] = true
	end)
	local record = store.update(key(id), function(current)
		if current then
			return nil
		end
		return {
			id = id,
			buyer = buyerId,
			templateId = templateId,
			rarity = rarity,
			price = price,
			fee = fee,
			state = "Open",
			createdAt = now,
			expiresAt = now + OrderLedger.Hours * 3600,
		}
	end)
	if not record or record.buyer ~= buyerId or record.createdAt ~= now then
		OrderLedger.sync(store, save, buyerId, id, now) -- no record of ours: refund
		return nil, "order id in use"
	end
	return record, nil
end

-- Why this stash item can't fill this order (nil = it can).
function OrderLedger.fillProblem(record: Record?, save: any, sellerId: number, uid: string, now: number): string?
	if not record or record.state ~= "Open" or now >= record.expiresAt then
		return "the order is gone"
	end
	if record.buyer == sellerId then
		return "that is your own order"
	end
	local index = indexOf(save.Stash, uid)
	if not index then
		return "not in your stash"
	end
	local item = save.Stash[index]
	if item.id ~= record.templateId then
		return "a different item"
	end
	if record.rarity and ItemRules.rarityOf(item) ~= record.rarity then
		return "a different rarity"
	end
	return ItemRules.tradeBlockReason(item)
end

-- Seller fills an order with one stash item. `escrowed` (optional) runs
-- after the item is in escrow and before the record changes (the live
-- service saves the profile there); returning false cancels the fill.
function OrderLedger.fill(
	store: Store,
	save: any,
	sellerId: number,
	id: string,
	uid: string,
	now: number,
	escrowed: (() -> boolean)?
): (boolean, string?)
	local problem = OrderLedger.fillProblem(read(store, id), save, sellerId, uid, now)
	if problem then
		return false, problem
	end
	save.Trades.Orders[id] = true
	local index = indexOf(save.Stash, uid) :: number
	local copy = table.clone(save.Stash[index])
	once(save, id, "escrow", function()
		table.insert(save.Trades.Escrow, table.remove(save.Stash, index))
		save.Trades.Applied[`order:{id}:uid:{uid}`] = true
	end)
	if escrowed and not escrowed() then
		once(save, id, "return", function()
			local escrowIndex = indexOf(save.Trades.Escrow, uid)
			if escrowIndex then
				table.insert(save.Stash, table.remove(save.Trades.Escrow, escrowIndex))
			end
		end)
		OrderLedger.sync(store, save, sellerId, id, now)
		return false, "could not save, try again"
	end
	local record = store.update(key(id), function(current)
		if not current or current.state ~= "Open" or now >= current.expiresAt or current.buyer == sellerId then
			return nil
		end
		current.state = "Filled"
		current.seller = sellerId
		current.item = copy
		return current
	end)
	local ok = record ~= nil and record.state == "Filled" and record.seller == sellerId
	if not ok then
		-- refused: the item comes straight back (a later sync still settles a
		-- fill that did land, taking the item from the stash instead)
		once(save, id, "return", function()
			local escrowIndex = indexOf(save.Trades.Escrow, uid)
			if escrowIndex then
				table.insert(save.Stash, table.remove(save.Trades.Escrow, escrowIndex))
			end
		end)
	end
	OrderLedger.sync(store, save, sellerId, id, now)
	return ok, if ok then nil else "the order is gone"
end

function OrderLedger.cancel(store: Store, save: any, buyerId: number, id: string, now: number): boolean
	local changed = false
	store.update(key(id), function(current)
		if not current or current.state ~= "Open" or current.buyer ~= buyerId then
			return nil
		end
		current.state = "Cancelled"
		changed = true
		return current
	end)
	OrderLedger.sync(store, save, buyerId, id, now)
	return changed
end

-- Applies everything this profile still owes for this order (idempotent).
-- Returns true once nothing more is owed (the id can leave Trades.Orders).
function OrderLedger.sync(store: Store, save: any, userId: number, id: string, now: number): boolean
	local record = read(store, id)
	if record and record.state == "Open" and now >= record.expiresAt then
		store.update(key(id), function(current)
			if current and current.state == "Open" then
				current.state = "Cancelled" -- expired: unspent funds go back
				return current
			end
			return nil
		end)
		record = read(store, id)
	end
	local done = true
	if applied(save, id, "fund") then
		-- this profile is the buyer
		if not record or record.buyer ~= userId or record.state == "Cancelled" then
			once(save, id, "refund", function()
				save.Gold += tonumber(fact(save, id, "amount")) or 0
			end)
		elseif record.state == "Filled" and record.item then
			local item = record.item :: any
			once(save, id, "receive", function()
				table.insert(save.Stash, table.clone(item))
			end)
		else
			done = false -- still open
		end
	end
	local escrowedUid = fact(save, id, "uid")
	if applied(save, id, "escrow") and escrowedUid then
		-- this profile filled (or tried to fill) it
		local escrowIndex = indexOf(save.Trades.Escrow, escrowedUid)
		if record and record.state == "Filled" and record.seller == userId then
			once(save, id, "release", function()
				if escrowIndex then
					table.remove(save.Trades.Escrow, escrowIndex)
				else
					-- the escrow was lost to a crash before this profile saved
					local index = indexOf(save.Stash, escrowedUid)
					if index then
						table.remove(save.Stash, index)
					end
				end
			end)
			once(save, id, "proceeds", function()
				save.Gold += record.price - record.fee
			end)
		elseif not record or record.state ~= "Open" or record.seller ~= nil then
			once(save, id, "return", function()
				if escrowIndex then
					table.insert(save.Stash, table.remove(save.Trades.Escrow, escrowIndex))
				end
			end)
		else
			done = false -- escrowed, the fill hasn't happened yet
		end
	end
	if done then
		save.Trades.Orders[id] = nil
	end
	return done
end

return OrderLedger
