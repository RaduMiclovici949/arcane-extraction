--!strict
-- Consumed-receipt ledger (Update 0.3 WP1, shared contract v1 runtime.md:
-- "a retry resumes the same operation or returns the stored result").
-- Pure functions over a save's `Receipts` table (owner: ReceiptService):
--   Receipts[key] = { Kind = string, At = number }
-- A receipt key names ONE reward-granting fact forever (a quest instance
-- completion, a boss encounter claim, an event-instance claim...). Seeing a
-- key again means the reward was already given: never give it twice.
--
-- Keys: 1-120 chars of letters, digits and _ . : - ("quest:MayorsLedger:inst-7").
-- Pruning only drops receipts older than the retention window whose facts
-- can't recur (instance ids are never reused); recent ones are never dropped,
-- even over the soft cap.

export type Receipt = { Kind: string, At: number }
export type Receipts = { [string]: Receipt }

local ReceiptLedger = {}

ReceiptLedger.MaxKeyLength = 120
ReceiptLedger.SoftCap = 2000
ReceiptLedger.RetentionSeconds = 90 * 24 * 3600

function ReceiptLedger.validKey(key: any): boolean
	return type(key) == "string"
		and #key >= 1
		and #key <= ReceiptLedger.MaxKeyLength
		and string.match(key, "^[%w_%.:%-]+$") ~= nil
end

function ReceiptLedger.has(receipts: Receipts, key: string): boolean
	return receipts[key] ~= nil
end

-- Records `key`. Errors if it's invalid or already recorded (callers check
-- `has` first; recording twice is a bug, not a retry).
function ReceiptLedger.record(receipts: Receipts, key: string, kind: string, now: number)
	assert(ReceiptLedger.validKey(key), `invalid receipt key {key}`)
	assert(receipts[key] == nil, `receipt {key} already recorded`)
	receipts[key] = { Kind = kind, At = now }
end

function ReceiptLedger.count(receipts: Receipts): number
	local n = 0
	for _ in receipts do
		n += 1
	end
	return n
end

-- Drops the oldest receipts past the retention window while over the soft
-- cap. Returns how many were dropped.
function ReceiptLedger.prune(receipts: Receipts, now: number): number
	local total = ReceiptLedger.count(receipts)
	if total <= ReceiptLedger.SoftCap then
		return 0
	end
	local old: { { key: string, at: number } } = {}
	for key, receipt in receipts do
		if now - receipt.At > ReceiptLedger.RetentionSeconds then
			table.insert(old, { key = key, at = receipt.At })
		end
	end
	table.sort(old, function(a, b)
		return a.at < b.at
	end)
	local dropped = 0
	for _, entry in old do
		if total - dropped <= ReceiptLedger.SoftCap then
			break
		end
		receipts[entry.key] = nil
		dropped += 1
	end
	return dropped
end

return ReceiptLedger
