--!strict
-- Durable player-to-player trade (0.3 completion, WP6 gate). Pure,
-- unit-tested with an in-memory store; live servers inject a DataStore.
--
-- The TRADE RECORD (one store key per trade, changed only with an atomic
-- update) is the single source of truth: Listed -> Accepted -> Settled, or
-- Listed -> Cancelled. Each PROFILE applies its own side once per step and
-- remembers that it did (save.Trades.Applied["<trade>:<step>"]):
--   seller  "escrow"   item: stash -> save.Trades.Escrow  (still the seller's, unusable)
--   buyer   "pay"      gold -= price (only after the record says Accepted for him)
--   buyer   "receive"  item copy from the record -> stash
--   seller  "release"  item removed from Escrow
--   seller  "proceeds" gold += price - fee
--   seller  "return"   (cancelled) item: Escrow -> stash
-- A profile that wasn't loaded catches up on its next load (sync): nothing
-- is lost and nothing duplicates, whatever crashes in between, because
-- every effect is keyed by (trade, step) in the profile it changes, and the
-- record only moves forward. Ownership: while Listed/Accepted the item is
-- in the seller's Escrow (audited location); the buyer gets it only after
-- he has paid.

local ItemRules = require(game:GetService("ReplicatedStorage").Shared.Util.ItemRules)

export type Record = {
	id: string,
	seller: number,
	buyer: number?,
	item: { [string]: any },
	price: number,
	fee: number,
	state: string, -- "Listed" | "Accepted" | "Cancelled"
	paid: boolean?,
	expiresAt: number?, -- market listings: no purchase after this (os.time)
}

export type Store = { update: (key: string, fn: (Record?) -> Record?) -> Record? }

local TradeLedger = {}

-- Set by the caller before list() for market listings (nil = no expiry).
TradeLedger.expiresAt = nil :: number?

function TradeLedger.memoryStore(): Store
	local records: { [string]: Record } = {}
	return {
		update = function(key, fn)
			local current = records[key]
			local copy = if current then table.clone(current) else nil
			local nextRecord = fn(copy)
			if nextRecord then
				records[key] = nextRecord
			end
			return records[key]
		end,
	}
end

local function once(save: any, tradeId: string, step: string, apply: () -> ()): boolean
	local key = `{tradeId}:{step}`
	if save.Trades.Applied[key] then
		return false
	end
	apply()
	save.Trades.Applied[key] = true
	return true
end

local function indexOf(list: { any }, uid: string): number?
	for index, item in list do
		if item.uid == uid then
			return index
		end
	end
	return nil
end

-- Seller lists a stash item for a specific buyer. Returns the record or nil + reason.
function TradeLedger.list(
	store: Store,
	seller: any,
	sellerId: number,
	tradeId: string,
	uid: string,
	price: number,
	fee: number
): (Record?, string?)
	local index = indexOf(seller.Stash, uid)
	if not index then
		return nil, "not in your stash"
	end
	local item = seller.Stash[index]
	-- one rule for market listings and direct offers (0.45 F02): bound
	-- items and ordinary valuables never trade between players
	local blocked = ItemRules.tradeBlockReason(item)
	if blocked then
		return nil, blocked
	end
	if price ~= price or price <= 0 or price % 1 ~= 0 or fee < 0 or fee > price then
		return nil, "bad price"
	end
	local record = store.update(`trade:{tradeId}`, function(current)
		if current then
			return nil -- id already used
		end
		return {
			id = tradeId,
			seller = sellerId,
			item = table.clone(item),
			price = price,
			fee = fee,
			state = "Listed",
			expiresAt = TradeLedger.expiresAt,
		}
	end)
	if not record or record.seller ~= sellerId then
		return nil, "trade id in use"
	end
	once(seller, tradeId, "escrow", function()
		table.insert(seller.Trades.Escrow, table.remove(seller.Stash, index))
	end)
	return record, nil
end

-- Buyer accepts: the record moves to Accepted for him, then he pays.
function TradeLedger.accept(store: Store, buyer: any, buyerId: number, tradeId: string): (boolean, string?)
	local record = store.update(`trade:{tradeId}`, function(current)
		if not current or current.state ~= "Listed" or current.seller == buyerId then
			return nil
		end
		if current.expiresAt and os.time() >= current.expiresAt then
			return nil -- expired listings can't be bought
		end
		if buyer.Gold < current.price then
			return nil
		end
		current.state = "Accepted"
		current.buyer = buyerId
		return current
	end)
	if record and record.seller == buyerId then
		return false, "that is your own listing"
	end
	if not record or record.buyer ~= buyerId or record.state ~= "Accepted" then
		return false, "no longer available or not enough gold"
	end
	TradeLedger.sync(store, buyer, buyerId, tradeId)
	return true, nil
end

function TradeLedger.cancel(store: Store, seller: any, sellerId: number, tradeId: string): boolean
	local record = store.update(`trade:{tradeId}`, function(current)
		if not current or current.state ~= "Listed" or current.seller ~= sellerId then
			return nil
		end
		current.state = "Cancelled"
		return current
	end)
	if record and record.state == "Cancelled" then
		TradeLedger.sync(store, seller, sellerId, tradeId)
		return true
	end
	return false
end

-- Applies everything this profile still owes for this trade (idempotent).
function TradeLedger.sync(store: Store, save: any, userId: number, tradeId: string)
	local listed = store.update(`trade:{tradeId}`, function()
		return nil
	end)
	if
		listed
		and listed.state == "Listed"
		and listed.seller == userId
		and listed.expiresAt
		and os.time() >= listed.expiresAt
	then
		store.update(`trade:{tradeId}`, function(expired)
			if expired and expired.state == "Listed" then
				expired.state = "Cancelled" -- expired: the item goes back to the seller
				return expired
			end
			return nil
		end)
	end
	local record = store.update(`trade:{tradeId}`, function()
		return nil -- read only
	end)
	if not record then
		return
	end
	if record.buyer == userId and record.state == "Accepted" then
		once(save, tradeId, "pay", function()
			if save.Gold < record.price then
				error("insufficient gold at payment") -- can't happen: checked at accept; fail loudly
			end
			save.Gold -= record.price
		end)
		store.update(`trade:{tradeId}`, function(paymentRecord)
			if paymentRecord and not paymentRecord.paid then
				paymentRecord.paid = true
				return paymentRecord
			end
			return nil
		end)
		once(save, tradeId, "receive", function()
			table.insert(save.Stash, table.clone(record.item))
		end)
	end
	local latest = store.update(`trade:{tradeId}`, function()
		return nil
	end) :: Record
	if latest.seller == userId then
		if latest.state == "Accepted" and latest.paid then
			once(save, tradeId, "release", function()
				local index = indexOf(save.Trades.Escrow, latest.item.uid)
				if index then
					table.remove(save.Trades.Escrow, index)
				end
			end)
			once(save, tradeId, "proceeds", function()
				save.Gold += latest.price - latest.fee
			end)
		elseif latest.state == "Cancelled" then
			once(save, tradeId, "return", function()
				local index = indexOf(save.Trades.Escrow, latest.item.uid)
				if index then
					table.insert(save.Stash, table.remove(save.Trades.Escrow, index))
				end
			end)
		end
	end
end

return TradeLedger
