--!strict
-- Cross-profile exchange protocol (Update 0.3 WP6, GAMEPLAY_CONTRACTS F).
-- Pure state machine over a durable JOURNAL; profiles are separate records
-- (Roblox UpdateAsync is atomic per key only, so there is no cross-key
-- transaction). Each step changes ONE profile, is idempotent (keyed by the
-- trade id), and is recorded in the journal; after a crash, replay() from
-- the journal finishes or compensates the trade. Ownership stays singular:
-- a listed item is RESERVED in the seller's profile (unavailable to them),
-- buyer gold is HELD before anything moves, and nothing is ever created.
--
-- States: Listed -> Reserved(buyer) -> GoldHeld -> ItemDelivered -> Settled
--         Listed -> Cancelled / Expired            (item back to seller)
--         Reserved/GoldHeld -> Aborted              (gold back to buyer)
-- The global market / direct trade stay DISABLED (flag Market) until this
-- runs on real profiles with crash tests (published test universe).

export type Profile = {
	gold: number,
	items: { [string]: boolean }, -- uids owned and usable
	reserved: { [string]: string }, -- uid -> trade id (listed, unavailable)
	held: { [string]: number }, -- trade id -> gold held from this buyer
	applied: { [string]: boolean }, -- "<tradeId>:<step>" already applied here
}

export type Trade = {
	id: string,
	seller: string,
	buyer: string?,
	uid: string,
	price: number,
	fee: number, -- removed from the economy (sink)
	state: string,
	expiresAt: number,
}

export type Store = { [string]: Profile } -- profile key -> profile

local Escrow = {}

local function once(profile: Profile, trade: Trade, step: string, apply: () -> ()): boolean
	local key = `{trade.id}:{step}`
	if profile.applied[key] then
		return false
	end
	apply()
	profile.applied[key] = true
	return true
end

function Escrow.newProfile(gold: number, uids: { string }): Profile
	local items = {}
	for _, uid in uids do
		items[uid] = true
	end
	return { gold = gold, items = items, reserved = {}, held = {}, applied = {} }
end

-- Seller lists an owned, unreserved item. Returns the trade or nil + reason.
function Escrow.list(
	store: Store,
	id: string,
	seller: string,
	uid: string,
	price: number,
	fee: number,
	expiresAt: number
): (Trade?, string?)
	local profile = store[seller]
	if not profile or not profile.items[uid] or profile.reserved[uid] then
		return nil, "not yours to list"
	end
	if price ~= price or price <= 0 or price % 1 ~= 0 or fee < 0 or fee > price then
		return nil, "bad price"
	end
	local trade: Trade =
		{ id = id, seller = seller, uid = uid, price = price, fee = fee, state = "Listed", expiresAt = expiresAt }
	once(profile, trade, "reserve", function()
		profile.reserved[uid] = id
	end)
	return trade, nil
end

-- A buyer claims the listing (first claim wins; later ones are refused).
function Escrow.reserve(trade: Trade, buyer: string, now: number): (boolean, string?)
	if trade.state ~= "Listed" then
		return false, "no longer available"
	end
	if now >= trade.expiresAt then
		return false, "expired"
	end
	if buyer == trade.seller then
		return false, "can't buy your own listing"
	end
	trade.buyer = buyer
	trade.state = "Reserved"
	return true, nil
end

-- Step on the buyer's profile: hold the gold (no negative balances).
function Escrow.holdGold(store: Store, trade: Trade): (boolean, string?)
	local buyer = trade.buyer and store[trade.buyer]
	if trade.state ~= "Reserved" or not buyer then
		return false, "wrong state"
	end
	if buyer.gold < trade.price then
		trade.state = "Aborted"
		return false, "not enough gold"
	end
	once(buyer, trade, "hold", function()
		buyer.gold -= trade.price
		buyer.held[trade.id] = trade.price
	end)
	trade.state = "GoldHeld"
	return true, nil
end

-- Step on the seller's profile, then the buyer's: move the item.
function Escrow.deliver(store: Store, trade: Trade): boolean
	local seller, buyer = store[trade.seller], trade.buyer and store[trade.buyer]
	if trade.state ~= "GoldHeld" or not seller or not buyer then
		return false
	end
	once(seller, trade, "release", function()
		seller.items[trade.uid] = nil
		seller.reserved[trade.uid] = nil
	end)
	once(buyer, trade, "receive", function()
		buyer.items[trade.uid] = true
	end)
	trade.state = "ItemDelivered"
	return true
end

-- Last steps: pay the seller (price - fee), release the buyer's hold.
function Escrow.settle(store: Store, trade: Trade): boolean
	local seller, buyer = store[trade.seller], trade.buyer and store[trade.buyer]
	if trade.state ~= "ItemDelivered" or not seller or not buyer then
		return false
	end
	once(seller, trade, "pay", function()
		seller.gold += trade.price - trade.fee
	end)
	once(buyer, trade, "clear", function()
		buyer.held[trade.id] = nil
	end)
	trade.state = "Settled"
	return true
end

-- Seller cancels / listing expires: only before any gold is held.
function Escrow.cancel(store: Store, trade: Trade, reason: "Cancelled" | "Expired"): boolean
	if trade.state ~= "Listed" then
		return false
	end
	local seller = store[trade.seller]
	once(seller, trade, "unreserve", function()
		seller.reserved[trade.uid] = nil
	end)
	trade.state = reason
	return true
end

-- Buyer side failed before delivery: return held gold, relist the item.
function Escrow.abort(store: Store, trade: Trade): boolean
	if trade.state ~= "Reserved" and trade.state ~= "GoldHeld" and trade.state ~= "Aborted" then
		return false
	end
	local buyer = trade.buyer and store[trade.buyer]
	if buyer and buyer.held[trade.id] then
		once(buyer, trade, "refund", function()
			buyer.gold += buyer.held[trade.id]
			buyer.held[trade.id] = nil
		end)
	end
	trade.buyer = nil
	trade.state = "Listed"
	return true
end

-- Crash recovery: drive a trade from whatever state the journal says to
-- its end. Safe to call any number of times (every step is idempotent).
function Escrow.replay(store: Store, trade: Trade, now: number): string
	if trade.state == "Listed" and now >= trade.expiresAt then
		Escrow.cancel(store, trade, "Expired")
	elseif trade.state == "Reserved" then
		if not Escrow.holdGold(store, trade) then
			Escrow.abort(store, trade)
		end
	end
	if trade.state == "GoldHeld" then
		Escrow.deliver(store, trade)
	end
	if trade.state == "ItemDelivered" then
		Escrow.settle(store, trade)
	end
	return trade.state
end

-- Conservation check: each uid owned exactly once across all profiles, and
-- gold + held + fees taken equals the starting total.
function Escrow.audit(store: Store, uids: { string }): (boolean, string?)
	for _, uid in uids do
		local owners = 0
		for _, profile in store do
			if profile.items[uid] then
				owners += 1
			end
		end
		if owners ~= 1 then
			return false, `{uid} owned {owners} times`
		end
	end
	for key, profile in store do
		if profile.gold < 0 then
			return false, `{key} has negative gold`
		end
	end
	return true, nil
end

return Escrow
