--!strict
-- Offline only: characterize pure owners using synthetic profiles and bounded sequences.
local process = require("@lune/process")
local Runtime = require("../../tests/lib/Runtime")
local Saves = require("../../tests/fixtures/Saves")
Runtime.init("sourcemap.json")

local util = "ServerScriptService/Server/Util/"
local SaveGuard = Runtime.require(util .. "SaveGuard")
local ItemLedger = Runtime.require(util .. "ItemLedger")
local Receipt = Runtime.require(util .. "ReceiptLedger")
local Data = Runtime.require("ReplicatedStorage/Shared/Config/Data")
local numberOfSteps = tonumber(process.args[2]) or 128
assert(numberOfSteps >= 1 and numberOfSteps <= 10000 and numberOfSteps % 1 == 0)
local seed = tonumber(process.args[1])
local seeds = if seed then { seed } else { 1, 41, 2701, 20261130, 4096, 16384, 65536, 99991 }

-- This test draws only valid local moves. Runtime storage/escrow authorization is separate.
local function conservation(runSeed: number)
	local rng = Runtime.Random.new(runSeed)
	local state: any = { Stash = {}, Packed = {}, Run = { Carried = {} } }
	local ledgers = { state.Stash, state.Packed, state.Run.Carried }
	for id = 1, 64 do
		ledgers[((id - 1) % 3) + 1][#ledgers[((id - 1) % 3) + 1] + 1] = {
			uid = "fixture-" .. id,
			id = "fixture-template",
			tier = 1,
		}
	end
	for step = 1, numberOfSteps do
		local from = rng:NextInteger(1, 3)
		local to = ((from - 1 + rng:NextInteger(1, 2)) % 3) + 1
		ItemLedger.moveAll(ledgers[from], ledgers[to])
		local check = ItemLedger.audit(state)
		assert(
			check.ok and check.count == 64,
			string.format("UID conservation failed. Replay seed=%d prefix=%d", runSeed, step)
		)
	end
end

for _, runSeed in seeds do
	conservation(runSeed)
end
for i, load in Saves.ByVersion do
	local profile = load()
	assert(SaveGuard.check(profile, Data.Template) == "ok", "valid fixture v" .. i)
	assert(profile.DataVersion == i)
end
local future = Saves.ByVersion[#Saves.ByVersion]()
future.DataVersion += 1
local version = future.DataVersion
assert(SaveGuard.check(future, Data.Template) == "future" and future.DataVersion == version)
local ledger = {}
for index = 1, 128 do
	local key = "fixture:" .. index
	assert(not Receipt.has(ledger, key))
	Receipt.record(ledger, key, "Synthetic", index)
	assert(Receipt.has(ledger, key))
end
assert(Receipt.count(ledger) == 128)
print(
	string.format(
		"PASS: %d seeded sequences, %d moves, %d save fixtures, 128 receipt identifiers",
		#seeds,
		#seeds * numberOfSteps,
		#Saves.ByVersion
	)
)
