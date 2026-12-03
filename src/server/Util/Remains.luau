--!strict
-- 0.46 WP16 M4.15 / M4.10: lootable remains after a Red death (pure ledger,
-- unit-tested in CombatLaw046). CorpseService owns the live ledger.
--   * eligible: only items that are not bound and were not insured (the
--     Restoration Sigil snapshot) may lie on the ground: no duplication with
--     a later Sigil restore, starter kit never drops.
--   * take: an item leaves the ledger BEFORE it is put anywhere; if the put
--     fails it goes back. A second take of the same uid finds nothing.
--   * The Watch confiscates: `confiscate` removes everything, nobody gets it.
--   * 0.46 M7.3: the same ledger holds items a player dropped (kind "drop").
--   * 0.46 GC.C.2: a bag someone is interacting with never expires (`busy`),
--     and every bag that leaves the ledger is logged with a reason
--     (emptied / confiscated / expired), newest last, capped at LogSize.

export type Bag = { id: string, owner: number, items: { any }, expires: number, kind: string }
export type LogEntry = { id: string, reason: string, at: number, items: number }
export type Ledger = { bags: { [string]: Bag }, counter: number, log: { LogEntry } }

local Remains = {}

Remains.LogSize = 200

function Remains.new(): Ledger
	return { bags = {}, counter = 0, log = {} }
end

local function record(ledger: Ledger, id: string, reason: string, now: number, items: number)
	table.insert(ledger.log, { id = id, reason = reason, at = now, items = items })
	while #ledger.log > Remains.LogSize do
		table.remove(ledger.log, 1)
	end
end

function Remains.eligible(lost: { any }, insured: { [string]: boolean }): { any }
	local result = {}
	local seen: { [string]: boolean } = {}
	for _, item in lost do
		if
			type(item) == "table"
			and type(item.uid) == "string"
			and not item.bound
			and not insured[item.uid]
			and not seen[item.uid]
		then
			seen[item.uid] = true
			table.insert(result, item)
		end
	end
	return result
end

function Remains.add(ledger: Ledger, owner: number, items: { any }, now: number, seconds: number, kind: string?): Bag?
	if #items == 0 then
		return nil
	end
	ledger.counter += 1
	local bagKind = kind or "remains"
	local bag = {
		id = `{bagKind}:{owner}:{ledger.counter}`,
		owner = owner,
		items = items,
		expires = now + seconds,
		kind = bagKind,
	}
	ledger.bags[bag.id] = bag
	return bag
end

-- Moves items out one at a time through `put` (true = it fit). Returns the
-- items taken; anything that didn't fit stays in the bag.
function Remains.take(ledger: Ledger, bagId: string, now: number, put: (any) -> boolean): { any }
	local bag = ledger.bags[bagId]
	local taken = {}
	-- a bag past its time is still takeable until the sweep removes it (the
	-- sweep keeps bags someone is interacting with: GC.C.2)
	if not bag then
		return taken
	end
	local index = 1
	while index <= #bag.items do
		local item = table.remove(bag.items, index)
		if put(item) then
			table.insert(taken, item)
		else
			table.insert(bag.items, index, item)
			index += 1
		end
	end
	if #bag.items == 0 then
		ledger.bags[bagId] = nil
		record(ledger, bagId, "emptied", now, #taken)
	end
	return taken
end

function Remains.confiscate(ledger: Ledger, bagId: string, now: number?): number
	local bag = ledger.bags[bagId]
	if not bag then
		return 0
	end
	ledger.bags[bagId] = nil
	record(ledger, bagId, "confiscated", now or bag.expires, #bag.items)
	return #bag.items
end

-- Removes expired bags nobody is interacting with (`busy` ids are kept until
-- the interaction ends).
function Remains.expire(ledger: Ledger, now: number, busy: { [string]: any }?): { string }
	local gone = {}
	for id, bag in ledger.bags do
		if now >= bag.expires and not (busy and busy[id]) then
			ledger.bags[id] = nil
			record(ledger, id, "expired", now, #bag.items)
			table.insert(gone, id)
		end
	end
	return gone
end

return Remains
