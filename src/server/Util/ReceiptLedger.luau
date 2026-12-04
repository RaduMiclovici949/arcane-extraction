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
-- can't recur (instance ids are never reused); recent ones are never dropped.
-- Storage is bounded (0.45 AE-SEC-003): each receipt family (Kind) has a
-- budget and the ledger a hard cap. A claim that would exceed them after
-- pruning is refused (`admit` false) instead of growing the save or dropping
-- a recent receipt (which could let its reward be granted twice).

export type Receipt = { Kind: string, At: number }
export type Receipts = { [string]: Receipt }

local ReceiptLedger = {}

ReceiptLedger.MaxKeyLength = 120
ReceiptLedger.SoftCap = 2000
ReceiptLedger.RetentionSeconds = 90 * 24 * 3600
ReceiptLedger.HardCap = 4000
-- Receipts per family. Far above legitimate use inside the retention window
-- (one login a day, a handful of contracts / events a day).
ReceiptLedger.Budgets = table.freeze({
	Login = 200,
	Quest = 1000,
	Contract = 1000,
	Boss = 1000,
	Event = 1000,
	Purchase = 1000,
	-- 0.45 R6.5: 220 permanent quest completions + authored contract instances
	AuthoredQuest = 1500,
	-- activity awards (ActivityAwardService, key activity:<guid>)
	Encounter = 1000,
	WorldEvent = 1000,
	-- 0.47 B01: deep expedition stage payouts (key deep:<runId>:<stage receipt>)
	DeepExpedition = 1000,
	-- 0.47 D04 faction credit (FactionService): Faction = permanent facts (one
	-- per research / spell / rune / Atlas entry / trail / Grimoire milestone,
	-- bounded by content), FactionRun = run-scoped facts (run GUID keys)
	Faction = 1000,
	FactionRun = 1000,
	-- 0.47 F professions: work-source instances (acqwork:<source>:<instance>) and
	-- restoration services (<service>.receipt:<uid>:<grade>, permanent facts)
	AcquisitionWork = 1000,
	Restoration = 1000,
	Garden = 1000, -- garden:<slot>:<plantedAt>: one harvest per planting
	MaterialSink = 1000, -- sink:<id>:<UTC day>: one verified commission per server cycle
	-- 0.47 H02 social (Config/Social047): cup:<cup> titles + cupwin:<cup>:<opponent>
	-- (one per distinct opponent beaten), comm:<region>:<week> (one per region a week)
	Tournament = 500,
	Community = 200,
} :: { [string]: number })
ReceiptLedger.DefaultBudget = 500
-- 0.45 R6.5: shorter retention for instance-scoped, high-frequency families.
-- Their keys embed a server-generated id that is never reused (event:<id>,
-- boss:<id>, activity:<guid>) or the current day (login:<day>), and they are
-- only claimed while that instance settles, so a duplicate can only arrive
-- minutes after the first claim. A week is far beyond that window, and keeps
-- an active player (a Minor event every 8-15 minutes) inside the budget
-- instead of having rewards refused after ~2 months. Permanent facts (quest
-- completions, discoveries, purchases) keep the full window and also have a
-- second durable guard (Quests.Done, Quests.ItemClaims, Entitlements).
ReceiptLedger.RetentionByKind = table.freeze({
	Event = 7 * 24 * 3600,
	Boss = 7 * 24 * 3600,
	Encounter = 7 * 24 * 3600,
	WorldEvent = 7 * 24 * 3600,
	Login = 7 * 24 * 3600,
	DeepExpedition = 7 * 24 * 3600, -- 0.47: run-scoped keys (run GUID), settled once
	AcquisitionWork = 7 * 24 * 3600, -- 0.47 F: server instance ids, never reused
	MaterialSink = 7 * 24 * 3600, -- 0.47 F: day-scoped keys
	Garden = 7 * 24 * 3600, -- 0.47 F: a planting is emptied by its harvest
	FactionRun = 7 * 24 * 3600, -- 0.47 D04: fac:run:<runId> / fac:deep:<runId>:..., claimed once at settlement
} :: { [string]: number })

function ReceiptLedger.budget(kind: string): number
	return ReceiptLedger.Budgets[kind] or ReceiptLedger.DefaultBudget
end

function ReceiptLedger.retention(kind: string): number
	return ReceiptLedger.RetentionByKind[kind] or ReceiptLedger.RetentionSeconds
end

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
function ReceiptLedger.prune(receipts: Receipts, now: number, target: number?): number
	local cap = target or ReceiptLedger.SoftCap
	local total = ReceiptLedger.count(receipts)
	if total <= cap then
		return 0
	end
	local old: { { key: string, at: number } } = {}
	for key, receipt in receipts do
		if now - receipt.At > ReceiptLedger.retention(receipt.Kind) then
			table.insert(old, { key = key, at = receipt.At })
		end
	end
	table.sort(old, function(a, b)
		return a.at < b.at
	end)
	local dropped = 0
	for _, entry in old do
		if total - dropped <= cap then
			break
		end
		receipts[entry.key] = nil
		dropped += 1
	end
	return dropped
end

-- Drops expired receipts of one family, oldest first, until it has fewer
-- than `keepBelow`. Returns how many were dropped.
local function pruneKind(receipts: Receipts, kind: string, keepBelow: number, count: number, now: number): number
	local old: { { key: string, at: number } } = {}
	for key, receipt in receipts do
		if receipt.Kind == kind and now - receipt.At > ReceiptLedger.retention(receipt.Kind) then
			table.insert(old, { key = key, at = receipt.At })
		end
	end
	table.sort(old, function(a, b)
		return a.at < b.at
	end)
	local dropped = 0
	for _, entry in old do
		if count - dropped < keepBelow then
			break
		end
		receipts[entry.key] = nil
		dropped += 1
	end
	return dropped
end

-- May one more receipt of `kind` be recorded? Prunes expired receipts first
-- (only when a limit is reached, so the usual cost is one counting pass
-- with no copying). Pure apart from pruning `receipts`.
function ReceiptLedger.admit(receipts: Receipts, kind: string, now: number): boolean
	local total, ofKind = 0, 0
	for _, receipt in receipts do
		total += 1
		if receipt.Kind == kind then
			ofKind += 1
		end
	end
	local budget = ReceiptLedger.budget(kind)
	if ofKind >= budget then
		local dropped = pruneKind(receipts, kind, budget, ofKind, now)
		ofKind -= dropped
		total -= dropped
	end
	if total >= ReceiptLedger.HardCap then
		total -= ReceiptLedger.prune(receipts, now, ReceiptLedger.HardCap - 1)
	end
	return ofKind < budget and total < ReceiptLedger.HardCap
end

return ReceiptLedger
