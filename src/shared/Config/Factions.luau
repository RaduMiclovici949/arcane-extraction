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

-- 0.47 D04 (Factions047 flag): faction identities merged with the bible's
-- candidate five (Chapter D Data/Factions_5.json). The five accepted ids and
-- their Extras.Reputation keys never change. Two new identities (approved
-- scope) keep their points in the same map under new keys, created on the
-- first credit (ProgressExtrasService:AddReputation, LazyKeys), so no save
-- version change. GDE.Faction.Merchants ("The Honest Measures Compact":
-- crafting commissions and lawful trade) is an ALIAS of Merchants: lawful
-- trade is exactly what the Merchants' Guild already rewards, and commissions
-- are a service, not a separate allegiance. 7 logical identities.
-- No player guild. Standing only ever adds cosmetic recognition (titles);
-- it never gates a gate, shop, quest or region, and nothing is ever revoked.
Factions.List047 = table.freeze({
	{
		id = "Scholars",
		displayName = "The Collegium of Witnesses",
		key = "Scholar",
		blurb = "Rediscover pre-Fracturing knowledge.",
	},
	{
		id = "Explorers",
		displayName = "The Far Route Survey",
		key = "Explorer",
		blurb = "Map lost roads and return with verified discoveries.",
	},
} :: { Faction })

-- Bible candidate id -> runtime faction id (the merge decision, D04).
Factions.Aliases = table.freeze({
	Watch = "Watch",
	HollowHand = "HollowHand",
	["GDE.Faction.Scholars"] = "Scholars",
	["GDE.Faction.Merchants"] = "Merchants", -- alias, not a distinct identity
	["GDE.Faction.Explorers"] = "Explorers",
} :: { [string]: string })

-- Rivalries are shown, never enforced (no lockout, no loss).
Factions.Rivals = table.freeze({ Watch = "HollowHand", HollowHand = "Watch" } :: { [string]: string })

-- Extras.Reputation keys that may be created on first credit (0.47).
Factions.LazyKeys = table.freeze({
	Scholar = true,
	Explorer = true,
	RegionH = true,
	RegionS = true,
	RegionM = true,
	RegionA = true,
} :: { [string]: boolean })

-- [DEFAULT] (0.47 autonomous design) identity gains per verified fact, each
-- credited once (receipt fac:<fact>, server Util/FactionCredit).
Factions.Gain047 = table.freeze({
	Research = 25, -- Scholars: a research finished at home
	Study = 20, -- Scholars: a public School Archive study collected
	Tome = 10, -- Scholars: a spell learned (tome studied / starter / study)
	Rune = 15, -- Scholars: a rune inscription read (Chapter A fixtures)
	Grimoire = 30, -- Scholars: a Grimoire chapter milestone (25/50/75/100 %)
	Secret = 25, -- Explorers: a secret recorded in the Atlas
	District = 10, -- Explorers: a district recorded in the Atlas (new district visited)
	Trail = 40, -- Explorers: a treasure trail completed
	DeepStage = 15, -- Explorers: a deep expedition stage cashed in
	ConditionalRoute = 20, -- Explorers: extracted through a conditional (temporary) route
	SecretRoute = 30, -- Explorers: extracted through a secret route
	SiteTool = 10, -- Explorers: a site tool survey finished (0.47 E closure, Config/FieldKit047)
})

-- Regional standing (GDE-H05): one score per region, independent of every
-- other region and of the factions. Starts at 0; optional recognition at
-- 20 / 60 / 120 (bible ACTIVE_SYSTEM_CONTRACTS); only verified work counts.
Factions.Regional = table.freeze({
	KeyPrefix = "Region", -- Extras.Reputation["Region" .. regionId]
	Thresholds = table.freeze({ 0, 20, 60, 120 }),
	Standings = table.freeze({ "Newcomer", "Familiar", "Trusted", "Local Hero" }),
	-- [DEFAULT] (0.47 autonomous design)
	Gain = table.freeze({
		Extract = 2, -- an extraction from the region (any lawful outcome "Extracted")
		Route = 3, -- extra for a conditional / secret route
		Secret = 5,
		District = 3,
		Trail = 5,
		DeepStage = 3,
		SiteTool = 2, -- 0.47 E closure
	}),
})

-- 0.47 D seams: standing a finished Quests047 quest credits, inside that
-- quest's own receipt claim (quest047:<id>), so once per quest ever.
-- Regional: the bible district reputation (+2 district quest, +5 finale)
-- bound to the quest region's standing; Region chronicles [DEFAULT] +5,
-- Path trials 0 (a Path is not a region).
-- Scholar / Explorer [DEFAULT] (0.47 autonomous design): a quest counts as
-- scholarly when one of its own steps is a record / study step (step kind or
-- bible verb below), as exploration when one is a route / survey step.
Factions.Quest047 = table.freeze({
	Regional = table.freeze({ District = 2, Finale = 5, Region = 5, Path = 0 }),
	Scholar = table.freeze({
		points = 10,
		kinds = table.freeze({ present = true }),
		verbs = table.freeze({
			Identify = true,
			Trace = true,
			Name = true,
			Match = true,
			Observe = true,
			Listen = true,
			Reconstruct = true,
			Record = true,
			Unfold = true,
			Discover = true,
			Expose = true,
		}),
	}),
	Explorer = table.freeze({
		points = 10,
		kinds = table.freeze({ route = true }),
		verbs = table.freeze({
			Follow = true,
			Cross = true,
			Guide = true,
			Navigate = true,
			Escort = true,
			Land = true,
			Climb = true,
			Descend = true,
			Find = true,
			Locate = true,
			Track = true,
			Enter = true,
		}),
	}),
})

-- [DEFAULT] (0.47 autonomous design) recognition: cosmetic titles only
-- (UnlockService, permanent once granted). Keys are Extras.Reputation keys.
Factions.Rewards047 = table.freeze({
	Scholar = table.freeze({
		table.freeze({ at = 400, unlock = "Cosmetic_TitleCollegiumWitness" }),
		table.freeze({ at = 2500, unlock = "Cosmetic_TitleCollegiumArchivist" }),
	}),
	Explorer = table.freeze({
		table.freeze({ at = 400, unlock = "Cosmetic_TitleFarRouteSurveyor" }),
		table.freeze({ at = 2500, unlock = "Cosmetic_TitleFarRoutePathmaster" }),
	}),
	RegionH = table.freeze({ table.freeze({ at = 120, unlock = "Cosmetic_TitleLocalHeroH" }) }),
	RegionS = table.freeze({ table.freeze({ at = 120, unlock = "Cosmetic_TitleLocalHeroS" }) }),
	RegionM = table.freeze({ table.freeze({ at = 120, unlock = "Cosmetic_TitleLocalHeroM" }) }),
	RegionA = table.freeze({ table.freeze({ at = 120, unlock = "Cosmetic_TitleLocalHeroA" }) }),
} :: { [string]: { { at: number, unlock: string } } })

-- Runtime id for a bible or runtime faction id (nil if unknown).
function Factions.resolve(id: string): string?
	return Factions.Aliases[id] or (if Factions.byId(id) then id else nil)
end

-- The faction (List or List047) with this runtime id.
function Factions.byId(id: string): Faction?
	for _, faction in Factions.List do
		if faction.id == id then
			return faction
		end
	end
	for _, faction in Factions.List047 do
		if faction.id == id then
			return faction
		end
	end
	return nil
end

-- Regional standing index (1..4) and name.
function Factions.regionalStanding(points: number): (number, string)
	local index = 1
	for i, need in Factions.Regional.Thresholds do
		if points >= need then
			index = i
		end
	end
	return index, Factions.Regional.Standings[index]
end

function Factions.regionalToNext(points: number): number?
	local index = Factions.regionalStanding(points)
	local nextNeed = Factions.Regional.Thresholds[index + 1]
	return if nextNeed then nextNeed - points else nil
end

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
