--!strict
-- Owner-reserved ground loot (founder decision QA46-01, 0.46). Pure ledger,
-- unit-tested in tests/ReservedDrops.spec.luau; ReservedDropService owns the
-- one live ledger per Map server and the parts in the world.
--
-- A reward that does not fit the recipient's bag is not sent to the stash and
-- not discarded: it lies on the ground reserved for that recipient AND that
-- run. Only the owner, during the same run, can take it, and taking it is a
-- single step (the record leaves the ledger before the item enters the bag,
-- and goes back if the bag refuses it), so it is collected at most once and
-- never copied. The item instance lives only here while on the ground
-- (quantity conservation: ledger + bag hold it exactly once). When the run
-- ends the drop goes with it, like anything else not extracted.

local ReservedDrops = {}

export type Drop = {
	id: string,
	owner: number,
	run: string,
	item: any,
	source: string,
	at: number,
}

export type Ledger = {
	drops: { [string]: Drop },
	counts: { [number]: number },
	cap: number,
	nextId: number,
}

-- Most drops one player can have lying around at once (resource bound; a full
-- bag plus every reward source in one run stays far below it).
ReservedDrops.CAP = 64

function ReservedDrops.new(cap: number?): Ledger
	return { drops = {}, counts = {}, cap = cap or ReservedDrops.CAP, nextId = 0 }
end

-- Registers a drop. Returns nil (and changes nothing) when the owner is at
-- the cap or the arguments are bad; callers must then keep the reward where
-- it was (pending claim, container), never drop it silently.
function ReservedDrops.add(ledger: Ledger, owner: number, run: string, item: any, source: string, now: number): Drop?
	if type(item) ~= "table" or type(item.uid) ~= "string" or type(item.id) ~= "string" then
		return nil
	end
	if (ledger.counts[owner] or 0) >= ledger.cap then
		return nil
	end
	for _, drop in ledger.drops do
		if drop.item.uid == item.uid then
			return nil -- the same instance can lie in one place only
		end
	end
	ledger.nextId += 1
	local drop: Drop = {
		id = `{owner}:{ledger.nextId}`,
		owner = owner,
		run = run,
		item = item,
		source = source,
		at = now,
	}
	ledger.drops[drop.id] = drop
	ledger.counts[owner] = (ledger.counts[owner] or 0) + 1
	return drop
end

local function remove(ledger: Ledger, drop: Drop)
	ledger.drops[drop.id] = nil
	local left = (ledger.counts[drop.owner] or 1) - 1
	ledger.counts[drop.owner] = (if left > 0 then left else nil) :: any
end

export type TakeResult = "taken" | "missing" | "not_owner" | "other_run" | "no_room"

-- One pickup attempt. `put(item)` moves the item into the bag and returns
-- whether it did. The drop is removed first, so a second attempt (another
-- prompt, a repeated remote) finds nothing; if put refuses, it is restored.
function ReservedDrops.take(
	ledger: Ledger,
	id: string,
	userId: number,
	run: string?,
	put: (item: any) -> boolean
): (TakeResult, any?)
	local drop = ledger.drops[id]
	if not drop then
		return "missing", nil
	end
	if drop.owner ~= userId then
		return "not_owner", nil
	end
	if run ~= drop.run then
		return "other_run", nil
	end
	remove(ledger, drop)
	local ok, accepted = pcall(put, drop.item)
	if not ok or not accepted then
		ledger.drops[drop.id] = drop
		ledger.counts[drop.owner] = (ledger.counts[drop.owner] or 0) + 1
		return "no_room", nil
	end
	return "taken", drop.item
end

-- Removes every drop of an owner (run ended, left the server) or only those
-- not from `keepRun`. Returns the removed drops.
function ReservedDrops.release(ledger: Ledger, owner: number, keepRun: string?): { Drop }
	local removed: { Drop } = {}
	for _, drop in table.clone(ledger.drops) do
		if drop.owner == owner and (keepRun == nil or drop.run ~= keepRun) then
			remove(ledger, drop)
			table.insert(removed, drop)
		end
	end
	table.sort(removed, function(a, b)
		return a.id < b.id
	end)
	return removed
end

function ReservedDrops.count(ledger: Ledger, owner: number): number
	return ledger.counts[owner] or 0
end

return ReservedDrops
