--!strict
-- Owner of the save's `Receipts` (Update 0.3 WP1). The one way to grant a
-- reward exactly once per fact (quest instance, boss encounter, event
-- instance, contract, purchase...), on top of 0.25's durable settlement.
--
--   ReceiptService:Claim(player, key, kind, apply) -> Outcome, string?
--     "committed": apply(data) ran fully and the receipt is recorded
--     "duplicate": the receipt already exists; apply did NOT run
--     "rejected":  not loaded, bad key, or apply failed/yielded; the whole
--                  save is restored to what it was before, nothing recorded
--
-- `apply` changes the save through owner APIs that don't yield (same rule
-- as Util/Settlement steps). The receipt and every change apply made are in
-- the same save write, so a crash can't leave one without the other. To
-- make it durable before something irreversible (travel), the caller uses
-- DataService:SaveAndWait like RaidService does.
--
-- Pure rules: Util/ReceiptLedger. Contract: docs/coordination/v1/runtime.md.

local Settlement = require(script.Parent.Parent.Parent.Util.Settlement)
local ReceiptLedger = require(script.Parent.Parent.Parent.Util.ReceiptLedger)
local LedgerEvents = require(script.Parent.Parent.Parent.Util.LedgerEvents)
local Clock = require(script.Parent.Parent.Parent.Util.Clock)

export type Outcome = "committed" | "duplicate" | "rejected"

local ReceiptService = {}

local DataService: any

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end

-- The pre-claim snapshot (0.45 AE-SEC-003). Receipts can be thousands of
-- entries and `apply` never changes them (they are recorded after it), so
-- they are not deep-copied: a shallow clone (receipt values are immutable)
-- restores the map exactly. Everything else is deep-copied so a failed
-- apply rolls back completely.
local function snapshotOf(data: any): any
	local copy = {}
	for key, value in data do
		copy[key] = if key == "Receipts" then table.clone(value) else deepCopy(value)
	end
	return copy
end

local function restore(data: any, snapshot: any)
	for key in table.clone(data) do
		data[key] = nil
	end
	for key, value in snapshot do
		data[key] = value
	end
end

function ReceiptService:Has(player: Player, key: string): boolean
	local data = DataService:GetData(player)
	return data ~= nil and data.Receipts ~= nil and ReceiptLedger.has(data.Receipts, key)
end

function ReceiptService:Claim(player: Player, key: string, kind: string, apply: (data: any) -> ()): (Outcome, string?)
	local data = DataService:GetData(player)
	if not data or type(data.Receipts) ~= "table" then
		return "rejected", "profile not loaded"
	end
	if not ReceiptLedger.validKey(key) then
		return "rejected", `invalid receipt key`
	end
	if ReceiptLedger.has(data.Receipts, key) then
		return "duplicate", nil
	end
	if not ReceiptLedger.admit(data.Receipts, kind, Clock.now()) then
		warn(`[ReceiptService] receipt budget full for {kind}; claim {key} refused`)
		return "rejected", "receipt budget full"
	end
	local snapshot = snapshotOf(data)
	local problems = Settlement.run({ { name = key, fn = apply } }, data)
	if #problems > 0 then
		restore(data, snapshot)
		return "rejected", problems[1].problem
	end
	local now = Clock.now()
	ReceiptLedger.record(data.Receipts, key, kind, now)
	LedgerEvents.emit(player, { kind = "ReceiptCommitted", key = key, receiptKind = kind })
	return "committed", nil
end

function ReceiptService:Init(registry)
	DataService = registry.DataService
end

function ReceiptService:Start() end

return ReceiptService
