--!strict
-- Rolling a container's loot table (Config/LootTables). Pure function, so it
-- can be unit-tested (tests/Logic.spec.luau): pass a Roblox Random (tests
-- pass a seeded stand-in with the same NextNumber()).
-- Each roll picks one entry by weight; an entry without templateId = nothing.

local LootTables = require(game:GetService("ReplicatedStorage").Shared.Config.LootTables)

local LootRoll = {}

-- Template ids rolled for this loot table (empty if the table is unknown).
function LootRoll.roll(tableId: string, rng: Random): { string }
	local lootTable = LootTables[tableId]
	local result: { string } = {}
	if not lootTable then
		return result
	end
	local total = 0
	for _, entry in lootTable.entries do
		total += entry.weight
	end
	for _ = 1, lootTable.rolls do
		local pick = rng:NextNumber() * total
		for _, entry in lootTable.entries do
			pick -= entry.weight
			if pick <= 0 then
				if entry.templateId then
					table.insert(result, entry.templateId)
				end
				break
			end
		end
	end
	return result
end

return LootRoll
