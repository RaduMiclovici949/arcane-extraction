--!strict
-- Event / encounter contribution ledger (Update 0.3 WP4, F02/F03). Pure.
--
-- Credit comes only from committed, server-authorized actions (never from
-- presence or squad membership). close() freezes the eligible set: actions
-- after it don't count, players who disconnected stay eligible. Each
-- (instance, player) claim is then granted once through ReceiptService
-- with key `event:<instanceId>` (the receipt lives in the player's save).

export type Ledger = {
	instanceId: string,
	closed: boolean,
	actions: { [number]: number }, -- userId -> authorized action count
	succeeded: boolean?, -- encounters (F02): claims only on terminal success
}

local Contribution = {}

function Contribution.new(instanceId: string): Ledger
	return { instanceId = instanceId, closed = false, actions = {} }
end

-- Records one authorized action. Returns false if the ledger is closed.
function Contribution.record(ledger: Ledger, userId: number, amount: number?): boolean
	if ledger.closed then
		return false
	end
	local n = amount or 1
	if type(n) ~= "number" or n ~= n or n <= 0 then
		return false
	end
	ledger.actions[userId] = (ledger.actions[userId] or 0) + n
	return true
end

function Contribution.close(ledger: Ledger, succeeded: boolean?)
	ledger.closed = true
	ledger.succeeded = succeeded
end

-- Frozen eligible user ids (sorted). Encounters pass requireSuccess.
function Contribution.eligible(ledger: Ledger, requireSuccess: boolean?): { number }
	if not ledger.closed or (requireSuccess and not ledger.succeeded) then
		return {}
	end
	local ids: { number } = {}
	for userId, count in ledger.actions do
		if count > 0 then
			table.insert(ids, userId)
		end
	end
	table.sort(ids)
	return ids
end

-- 0.46 WP16 (IC.F03.4): this player's authorized actions and everyone's.
function Contribution.share(ledger: Ledger, userId: number): (number, number)
	local total = 0
	for _, count in ledger.actions do
		total += count
	end
	return ledger.actions[userId] or 0, total
end

function Contribution.receiptKey(ledger: Ledger): string
	return `event:{ledger.instanceId}`
end

return Contribution
