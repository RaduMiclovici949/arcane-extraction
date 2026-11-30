--!strict
-- Ledger / telemetry event contract (Update 0.3 WP1, ARCHITECTURE "post-commit
-- events"). Owners emit an event AFTER a change is committed; events are
-- records, never instructions. Each event kind lists its required fields and
-- their types; emit() refuses anything that doesn't match (it errors in
-- tests, warns in live servers). Sinks (analytics, audit logs) subscribe
-- with LedgerEvents.subscribe; there are none by default.
--
-- Version 1 kinds. Add kinds or optional fields freely (bump Version);
-- never change or remove a required field (that's a contract v2).

export type Event = { kind: string, [string]: any }

local Kinds: { [string]: { [string]: string } } = {
	ItemCreated = { uid = "string", id = "string", reason = "string" },
	ItemDestroyed = { uid = "string", id = "string", reason = "string" },
	ItemMoved = { uid = "string", from = "string", to = "string" },
	GoldChanged = { delta = "number", reason = "string" },
	ReceiptCommitted = { key = "string", receiptKind = "string" },
	SettlementCommitted = { runId = "string", outcome = "string" },
}

local LedgerEvents = {}

LedgerEvents.Version = 1
LedgerEvents.Kinds = Kinds

local sinks: { (player: Player?, event: Event) -> () } = {}

-- Returns nil if `event` matches its kind, else the problem.
function LedgerEvents.validate(event: any): string?
	if type(event) ~= "table" or type(event.kind) ~= "string" then
		return "event needs a kind"
	end
	local fields = Kinds[event.kind]
	if not fields then
		return `unknown event kind {event.kind}`
	end
	for field, expected in fields do
		local value = event[field]
		if type(value) ~= expected or (expected == "number" and value ~= value) then
			return `{event.kind}.{field} must be a {expected}`
		end
	end
	return nil
end

function LedgerEvents.emit(player: Player?, event: Event)
	local problem = LedgerEvents.validate(event)
	if problem then
		warn(`[LedgerEvents] dropped invalid event: {problem}`)
		return
	end
	for _, sink in sinks do
		task.spawn(sink, player, event)
	end
end

-- Returns an unsubscribe function.
function LedgerEvents.subscribe(sink: (player: Player?, event: Event) -> ()): () -> ()
	table.insert(sinks, sink)
	return function()
		local index = table.find(sinks, sink)
		if index then
			table.remove(sinks, index)
		end
	end
end

return LedgerEvents
