--!strict
-- Factions and reputation standings (0.46 M9.10, CC.6). Data only.
-- Each faction reads one Extras.Reputation key (ProgressExtrasService owns
-- them). Standing = the highest threshold reached (0/100/400/1000/2500/5000).
-- [DEFAULT] gains (0.46 autonomous design; balance later):
--   Arcane Watch      +10 per extracted police run, +5 per arrest made
--   The Hollow Hand   +10 per extraction as Red, -10 when arrested
--   Merchants' Guild  +5 per extraction with gold (selling to merchants)
--   The Veiled Exchange  +5 per Nameless Merchant purchase
--   Grand Exchange    +5 per completed market / direct trade

export type Faction = { id: string, displayName: string, key: string, blurb: string }

local Factions = {}

Factions.List = table.freeze({
	{ id = "Watch", displayName = "Arcane Watch", key = "Watch", blurb = "Keepers of the law in every region." },
	{ id = "HollowHand", displayName = "The Hollow Hand", key = "Criminal", blurb = "Thieves who never get caught." },
	{ id = "Merchants", displayName = "Merchants' Guild", key = "Merchant", blurb = "Traders of the map towns." },
	{
		id = "VeiledExchange",
		displayName = "The Veiled Exchange",
		key = "Veiled",
		blurb = "The Nameless Merchant's circle.",
	},
	{ id = "GrandExchange", displayName = "Grand Exchange", key = "Exchange", blurb = "The player market." },
} :: { Faction })

Factions.Thresholds = table.freeze({ 0, 100, 400, 1000, 2500, 5000 })
Factions.Standings = table.freeze({ "Unknown", "Recognized", "Trusted", "Respected", "Honored", "Exalted" })

Factions.Gain = table.freeze({
	PoliceExtract = 10,
	ArrestMade = 5,
	RedExtract = 10,
	Arrested = -10,
	ProfitExtract = 5,
	VeiledPurchase = 5,
	Trade = 5,
})

-- Standing index (1..6) and name for reputation points.
function Factions.standing(points: number): (number, string)
	local index = 1
	for i, need in Factions.Thresholds do
		if points >= need then
			index = i
		end
	end
	return index, Factions.Standings[index]
end

-- Points still needed for the next standing (nil at the top).
function Factions.toNext(points: number): number?
	local index = Factions.standing(points)
	local nextNeed = Factions.Thresholds[index + 1]
	return if nextNeed then nextNeed - points else nil
end

return table.freeze(Factions)
