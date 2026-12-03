--!strict
-- 0.46 WP16 M4.15 / M4.10: lootable remains after a Red death (pure ledger,
-- unit-tested in CombatLaw046). CorpseService owns the live ledger.
--   * eligible: only items that are not bound and were not insured (the
--     Restoration Sigil snapshot) may lie on the ground: no duplication with
--     a later Sigil restore, starter kit never drops.
--   * take: an item leaves the ledger BEFORE it is put anywhere; if the put
--     fails it goes back. A second take of the same uid finds nothing.
--   * The Watch confiscates: `confiscate` removes everything, nobody gets it.

export type Bag = { id: string, owner: number, items: { any }, expires: number }
export type Ledger = { bags: { [string]: Bag }, counter: number }

local Remains = {}

function Remains.new(): Ledger
	return { bags = {}, counter = 0 }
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

function Remains.add(ledger: Ledger, owner: number, items: { any }, now: number, seconds: number): Bag?
	if #items == 0 then
		return nil
	end
	ledger.counter += 1
	local bag = { id = `remains:{owner}:{ledger.counter}`, owner = owner, items = items, expires = now + seconds }
	ledger.bags[bag.id] = bag
	return bag
end

-- Moves items out one at a time through `put` (true = it fit). Returns the
-- items taken; anything that didn't fit stays in the bag.
function Remains.take(ledger: Ledger, bagId: string, now: number, put: (any) -> boolean): { any }
	local bag = ledger.bags[bagId]
	local taken = {}
	if not bag or now >= bag.expires then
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
	end
	return taken
end

function Remains.confiscate(ledger: Ledger, bagId: string): number
	local bag = ledger.bags[bagId]
	if not bag then
		return 0
	end
	ledger.bags[bagId] = nil
	return #bag.items
end

function Remains.expire(ledger: Ledger, now: number): { string }
	local gone = {}
	for id, bag in ledger.bags do
		if now >= bag.expires then
			ledger.bags[id] = nil
			table.insert(gone, id)
		end
	end
	return gone
end

return Remains
