--!strict
-- Durable two-sided direct trade (0.46 WP16: GC.F.7 / M6.G6; gifts GC.F.8 are
-- a swap where one side offers nothing). Pure over an atomic store (same
-- update(key, fn) interface as TradeLedger), unit-tested with the memory
-- store; live servers inject a DataStore.
--
-- Both players are online in the same safe hub while they edit the offer
-- (DirectTradeService keeps the revisioned session). Only when both
-- confirmed the SAME revision does anything move:
--   1. open    record "swap:<id>" = Pending, with copies of both offers
--   2. escrow  each profile once: its offered items stash -> Trades.Escrow,
--              its offered gold leaves Gold (re-verified here: a changed or
--              missing item fails the escrow, and then the swap is cancelled)
--   3. commit  Pending -> Accepted (one atomic step), or cancel -> Cancelled
--   4. sync    each profile once: Accepted -> receive the other side's
--              copies + gold, release its own escrow; Cancelled -> return
--              whatever it escrowed. A profile that wasn't loaded catches up
--              on its next load (Trades.Open["swap:<id>"]).
-- A Pending record older than StaleSeconds (a crash between 1 and 3) is
-- cancelled by the next sync, so escrowed items always come back.
-- Every effect is keyed by (swap, step) in the profile it changes, so
-- nothing is lost or duplicated, whatever crashes in between.

local ItemRules = require(game:GetService("ReplicatedStorage").Shared.Util.ItemRules)

export type Offer = { items: { { [string]: any } }, gold: number }
export type Record = {
	id: string,
	a: number,
	b: number,
	offers: { [string]: Offer },
	state: string, -- "Pending" | "Accepted" | "Cancelled"
	createdAt: number,
	gift: boolean?,
}
export type Store = { update: (key: string, fn: (any) -> any) -> any }

local SwapLedger = {}

SwapLedger.MaxItems = 8
SwapLedger.StaleSeconds = 120

local function key(id: string): string
	return `swap:{id}`
end

local function read(store: Store, id: string): Record?
	return store.update(key(id), function()
		return nil
	end)
end

local function once(save: any, id: string, step: string, apply: () -> ()): boolean
	local k = `swap:{id}:{step}`
	if save.Trades.Applied[k] then
		return false
	end
	apply()
	save.Trades.Applied[k] = true
	return true
end

local function indexOf(list: { any }, uid: string): number?
	for i, item in list do
		if item.uid == uid then
			return i
		end
	end
	return nil
end

-- Why this offer can't be made from this save (nil = it can). `uids` are
-- stash items; gold must be a whole non-negative amount the player has.
function SwapLedger.offerProblem(save: any, uids: { string }, gold: number): string?
	if #uids > SwapLedger.MaxItems then
		return `at most {SwapLedger.MaxItems} items`
	end
	if gold ~= gold or gold < 0 or gold % 1 ~= 0 or gold > (save.Gold or 0) then
		return "not enough gold"
	end
	local seen: { [string]: boolean } = {}
	for _, uid in uids do
		if seen[uid] then
			return "an item is listed twice"
		end
		seen[uid] = true
		local index = indexOf(save.Stash, uid)
		if not index then
			return "an item is no longer in the stash"
		end
		local blocked = ItemRules.tradeBlockReason(save.Stash[index])
		if blocked then
			return blocked
		end
	end
	return nil
end

-- Copies of the offered stash items (call after offerProblem said nil).
function SwapLedger.snapshot(save: any, uids: { string }, gold: number): Offer
	local items = {}
	for _, uid in uids do
		local index = indexOf(save.Stash, uid) :: number
		table.insert(items, table.clone(save.Stash[index]))
	end
	return { items = items, gold = gold }
end

function SwapLedger.open(
	store: Store,
	id: string,
	a: number,
	b: number,
	offerA: Offer,
	offerB: Offer,
	now: number,
	gift: boolean?
): Record?
	local record = store.update(key(id), function(current)
		if current then
			return nil -- id already used
		end
		return {
			id = id,
			a = a,
			b = b,
			offers = { [tostring(a)] = offerA, [tostring(b)] = offerB },
			state = "Pending",
			createdAt = now,
			gift = gift,
		}
	end)
	if not record or record.a ~= a or record.b ~= b or record.createdAt ~= now then
		return nil
	end
	return record
end

-- Moves this profile's side into escrow once. False (nothing moved) if the
-- offer no longer matches the save exactly.
function SwapLedger.escrow(store: Store, save: any, userId: number, id: string): boolean
	local record = read(store, id)
	if not record or record.state ~= "Pending" then
		return false
	end
	if save.Trades.Applied[`swap:{id}:escrow`] then
		return true
	end
	local offer = record.offers[tostring(userId)]
	if not offer then
		return false
	end
	local uids = {}
	for _, item in offer.items do
		table.insert(uids, item.uid)
		local index = indexOf(save.Stash, item.uid)
		-- the exact instance the other player saw (same template, tier, condition)
		if not index or save.Stash[index].id ~= item.id or save.Stash[index].tier ~= item.tier then
			return false
		end
		if save.Stash[index].c ~= item.c then
			return false
		end
	end
	if SwapLedger.offerProblem(save, uids, offer.gold) then
		return false
	end
	once(save, id, "escrow", function()
		for _, item in offer.items do
			local index = indexOf(save.Stash, item.uid) :: number
			table.insert(save.Trades.Escrow, table.remove(save.Stash, index))
		end
		save.Gold -= offer.gold
	end)
	return true
end

function SwapLedger.commit(store: Store, id: string): boolean
	local record = store.update(key(id), function(current)
		if not current or current.state ~= "Pending" then
			return nil
		end
		current.state = "Accepted"
		return current
	end)
	return record ~= nil and record.state == "Accepted"
end

function SwapLedger.cancel(store: Store, id: string): boolean
	local record = store.update(key(id), function(current)
		if not current or current.state ~= "Pending" then
			return nil
		end
		current.state = "Cancelled"
		return current
	end)
	return record ~= nil and record.state == "Cancelled"
end

-- Applies everything this profile still owes for this swap (idempotent).
-- Returns true once nothing more is owed (the id can leave Trades.Open).
function SwapLedger.sync(store: Store, save: any, userId: number, id: string, now: number): boolean
	local record = read(store, id)
	if not record then
		return true -- never created: nothing was escrowed against it
	end
	if record.state == "Pending" and now - record.createdAt > SwapLedger.StaleSeconds then
		SwapLedger.cancel(store, id)
		record = read(store, id) :: Record
	end
	local mine = record.offers[tostring(userId)]
	if not mine then
		return true
	end
	local otherId = if record.a == userId then record.b else record.a
	local theirs = record.offers[tostring(otherId)]
	if record.state == "Accepted" then
		once(save, id, "receive", function()
			for _, item in theirs.items do
				table.insert(save.Stash, table.clone(item))
			end
			save.Gold += theirs.gold
		end)
		local escrowed = save.Trades.Applied[`swap:{id}:escrow`] == true
		once(save, id, "release", function()
			for _, item in mine.items do
				if escrowed then
					local index = indexOf(save.Trades.Escrow, item.uid)
					if index then
						table.remove(save.Trades.Escrow, index)
					end
				else
					-- the escrow was lost to a crash before this profile saved:
					-- the side it gave still leaves now (no duplicate)
					local index = indexOf(save.Stash, item.uid)
					if index then
						table.remove(save.Stash, index)
					end
				end
			end
			if not escrowed then
				save.Gold = math.max(0, save.Gold - mine.gold)
			end
		end)
		return true
	elseif record.state == "Cancelled" then
		if save.Trades.Applied[`swap:{id}:escrow`] then
			once(save, id, "return", function()
				for _, item in mine.items do
					local index = indexOf(save.Trades.Escrow, item.uid)
					if index then
						table.insert(save.Stash, table.remove(save.Trades.Escrow, index))
					end
				end
				save.Gold += mine.gold
			end)
		end
		return true
	end
	return false -- still pending
end

return SwapLedger
