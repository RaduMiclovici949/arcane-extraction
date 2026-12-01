--!strict
-- Quest items (UPDATE_0.2 §7.3): worth nothing to merchants, only appear
-- while their quest is active (QuestService), removed when it completes.
-- theme "Quest" keeps them out of every loot table.

local Types = require(script.Parent.Types)

local items: { Types.ItemTemplate } = {
	{
		id = "Quest_PracticeBundle",
		kind = "Valuable",
		displayName = "Practice Bundle",
		tier = 1,
		goldValue = 0,
		theme = "Quest",
	},
	{
		id = "Quest_MayorsLedger",
		kind = "Valuable",
		displayName = "Mayor's Ledger",
		tier = 1,
		goldValue = 0,
		rarity = "Rare",
		theme = "Quest",
	},
}

return items
