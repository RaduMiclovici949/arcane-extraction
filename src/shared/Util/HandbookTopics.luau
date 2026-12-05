--!strict
-- 0.48 founder amendment (Home lane): Journal › How it works. The topics of
-- the handbook (Ghost / Red / Watch, crime, the wanted level, the Arcane
-- Watch, how a run ends) and EVERY currency in the game with its purpose, how
-- you get it, what it is for and where to spend it. Data only: the client
-- (HandbookController) draws it; text is Strings keys (Ui.Handbook.*) with
-- numbers filled from config, never typed twice.
--
-- The law numbers live in server Util/LawRules / Util/SigilRules (the
-- client cannot require them), so `Law` mirrors the ones the text quotes and
-- tests/Home048 proves the mirror equals the rules. Each currency names its
-- save field (`save`, a path in Config/Data.Template), its balance key
-- (`balance`, Entitlements.Balances) or its run attribute (`attribute`), and
-- the test proves every one exists, so the list can't drift from the game.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Watch = require(Shared.Config.Watch)
local Identity = require(Shared.Config.Identity)
local Progression = require(Shared.Config.Progression) :: any
local Progression03 = require(Shared.Config.Progression03) :: any
local Expedition = require(Shared.Config.Expedition) :: any
local Products = require(Shared.Config.Products) :: any
local Crafting = require(Shared.Config.Crafting)
local Factions = require(Shared.Config.Factions) :: any
local Season = require(Shared.Config.Season) :: any
local Housing = require(Shared.Config.Housing)
local Houses = require(Shared.Config.Houses)

export type Go = { destination: string, section: string? }
export type Card = {
	title: string,
	badge: string?,
	accent: string?, -- "Ghost" | "Red" | "Watch" | "Gold" | "Info" (Ui.Colors)
	lines: { string },
	chips: { { key: string, good: boolean? } }?,
	go: Go?,
}
export type Block = {
	kind: "text" | "heading" | "cards",
	key: string?,
	cards: { Card }?,
}
export type Topic = { id: string, title: string, summary: string, blocks: { Block } }
export type Currency = {
	id: string,
	name: string, -- Strings key
	accent: string,
	what: string,
	earn: string,
	spend: string,
	risk: string,
	save: string?, -- path in Config/Data.Template
	balance: string?, -- Entitlements.Balances key (written by the server)
	attribute: string?, -- the Player attribute that shows it live
	go: Go?,
}

local HandbookTopics = {}

-- Mirror of server Util/LawRules + Util/SigilRules numbers quoted below
-- (tests/Home048 keeps them equal).
HandbookTopics.Law = table.freeze({
	CrimeHeat = table.freeze({
		BreakIn = 1,
		SearchContainer = 1,
		PickUpItem = 1,
		SellToMerchant = 1,
		HealPlayer = 1,
		RevivePlayer = 1,
		AttackPlayer = 2,
		Kill = 3,
	}),
	LevelAt = table.freeze({ 1, 3, 6, 10, 15 }),
	WitnessMultiplier = 2,
	WitnessRange = 80,
	DecayPerMinute = 1,
	WatchMinLevel = 20,
	WatchCap = 4,
	BountyPerLevel = 50,
	RepeatPairHours = 24,
	SigilGoldShare = 0.3,
})
local Law = HandbookTopics.Law

local function ranks(): string
	local parts: { string } = {}
	for _, rank in Watch.Ranks do
		table.insert(parts, `{rank.title} {rank.threshold}`)
	end
	return table.concat(parts, ", ")
end

local function shardCosts(): string
	local parts: { string } = {}
	for _, rarity in { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Divine" } do
		local cost = Identity.ShardCost[rarity]
		if cost then
			table.insert(parts, `{rarity} {cost}`)
		end
	end
	return table.concat(parts, ", ")
end

local function list(values: { any }): string
	local parts: { string } = {}
	for _, value in values do
		table.insert(parts, tostring(value))
	end
	return table.concat(parts, ", ")
end

local function standings(): string
	local parts: { string } = {}
	for index, name in Factions.Standings do
		table.insert(parts, `{name} {Factions.Thresholds[index]}`)
	end
	return table.concat(parts, ", ")
end

local function shardLevels(): string
	local levels: { number } = {}
	for level in Progression.ShardLevels do
		table.insert(levels, level)
	end
	table.sort(levels)
	return list(levels)
end

-- Values the handbook text quotes ({name} placeholders), all from config.
HandbookTopics.Args = table.freeze({
	extract = Expedition.ExtractionSeconds,
	bleedout = Expedition.BleedoutSeconds,
	levels = list(Law.LevelAt),
	witnessRange = Law.WitnessRange,
	witnessX = Law.WitnessMultiplier,
	decay = Law.DecayPerMinute,
	marker = Watch.MarkerSeconds,
	watchLevel = Law.WatchMinLevel,
	watchCap = Law.WatchCap,
	bounty = Law.BountyPerLevel,
	repeatHours = Law.RepeatPairHours,
	surrender = Watch.SurrenderHoldSeconds,
	surrenderRange = Watch.SurrenderRange,
	corrupt = -Watch.CorruptionReputation,
	ranks = ranks(),
	ticketsWeek = Identity.TicketsPerWeek,
	ticketLevels = list(Identity.TicketLevels),
	shardCosts = shardCosts(),
	shardsAscension = Progression.ShardsPerAscension,
	shardLevels = shardLevels(),
	shardsGrimoire = Progression.ShardsGrimoireComplete,
	pathGold = Identity.PathGoldCost,
	switchGold = Identity.SwitchGoldCost,
	sigilShare = math.floor(Law.SigilGoldShare * 100 + 0.5),
	materials = table.concat(Crafting.Materials, ", "),
	restedHours = Progression03.RestedAwayHours,
	restedMinutes = math.floor(Progression03.RestedActiveSeconds / 60),
	standings = standings(),
	seasonLevels = Season.Levels,
	paidGoldWeek = Products.PaidGoldPerWeek,
	cottage = Houses.Tiers[1].displayName,
	cottagePrice = Houses.Tiers[1].price,
	chestPrice = Housing.ChestPrices[1],
})

local function heat(crime: string): { key: string, good: boolean? }
	return { key = `Ui.Handbook.Heat{Law.CrimeHeat[crime]}`, good = false }
end

local topics: { Topic } = {
	{
		id = "States",
		title = "Ui.Handbook.States.Title",
		summary = "Ui.Handbook.States.Summary",
		blocks = {
			{ kind = "text", key = "Ui.Handbook.States.Intro" },
			{
				kind = "cards",
				cards = {
					{
						title = "Ui.Handbook.Ghost.Title",
						badge = "Ui.Handbook.Ghost.Badge",
						accent = "Ghost",
						chips = {
							{ key = "Ui.Handbook.Chip.SafeFromHarm", good = true },
							{ key = "Ui.Handbook.Chip.NoFighting", good = false },
							{ key = "Ui.Handbook.Chip.NoBurglary", good = false },
						},
						lines = {
							"Ui.Handbook.Ghost.What",
							"Ui.Handbook.Ghost.Can",
							"Ui.Handbook.Ghost.Ends",
						},
					},
					{
						title = "Ui.Handbook.Red.Title",
						badge = "Ui.Handbook.Red.Badge",
						accent = "Red",
						chips = {
							{ key = "Ui.Handbook.Chip.CanBeHurt", good = false },
							{ key = "Ui.Handbook.Chip.CanFight", good = true },
							{ key = "Ui.Handbook.Chip.CanLoot", good = true },
						},
						lines = {
							"Ui.Handbook.Red.What",
							"Ui.Handbook.Red.How",
							"Ui.Handbook.Red.Ends",
						},
					},
					{
						title = "Ui.Handbook.Watch.Title",
						badge = "Ui.Handbook.Watch.Badge",
						accent = "Watch",
						chips = {
							{ key = "Ui.Handbook.Chip.HuntsRed", good = true },
							{ key = "Ui.Handbook.Chip.IssuedKit", good = true },
							{ key = "Ui.Handbook.Chip.NoLooting", good = false },
						},
						lines = {
							"Ui.Handbook.Watch.What",
							"Ui.Handbook.Watch.Join",
							"Ui.Handbook.Watch.Ends",
						},
					},
				},
			},
			{ kind = "heading", key = "Ui.Handbook.States.SquadHeading" },
			{ kind = "text", key = "Ui.Handbook.States.Squad" },
		},
	},
	{
		id = "Crime",
		title = "Ui.Handbook.Crime.Title",
		summary = "Ui.Handbook.Crime.Summary",
		blocks = {
			{ kind = "text", key = "Ui.Handbook.Crime.Intro" },
			{
				kind = "cards",
				cards = {
					{
						title = "Ui.Handbook.Crime.BreakIn",
						accent = "Red",
						chips = { heat("BreakIn") },
						lines = { "Ui.Handbook.Crime.BreakInLine" },
					},
					{
						title = "Ui.Handbook.Crime.Theft",
						accent = "Red",
						chips = { heat("SearchContainer") },
						lines = { "Ui.Handbook.Crime.TheftLine" },
					},
					{
						title = "Ui.Handbook.Crime.Sell",
						accent = "Red",
						chips = { heat("SellToMerchant") },
						lines = { "Ui.Handbook.Crime.SellLine" },
					},
					{
						title = "Ui.Handbook.Crime.Attack",
						accent = "Red",
						chips = { heat("AttackPlayer") },
						lines = { "Ui.Handbook.Crime.AttackLine" },
					},
					{
						title = "Ui.Handbook.Crime.Kill",
						accent = "Red",
						chips = { heat("Kill") },
						lines = { "Ui.Handbook.Crime.KillLine" },
					},
					{
						title = "Ui.Handbook.Crime.Help",
						accent = "Red",
						chips = { heat("HealPlayer") },
						lines = { "Ui.Handbook.Crime.HelpLine" },
					},
					{
						title = "Ui.Handbook.Crime.Restricted",
						accent = "Red",
						chips = {},
						lines = { "Ui.Handbook.Crime.RestrictedLine" },
					},
					{
						title = "Ui.Handbook.Crime.Legal",
						accent = "Ghost",
						chips = { { key = "Ui.Handbook.Chip.StaysGhost", good = true } },
						lines = { "Ui.Handbook.Crime.LegalLine" },
					},
				},
			},
			{ kind = "heading", key = "Ui.Handbook.Crime.ConfirmHeading" },
			{ kind = "text", key = "Ui.Handbook.Crime.Confirm" },
		},
	},
	{
		id = "Wanted",
		title = "Ui.Handbook.Wanted.Title",
		summary = "Ui.Handbook.Wanted.Summary",
		blocks = {
			{ kind = "text", key = "Ui.Handbook.Wanted.Intro" },
			{
				kind = "cards",
				cards = {
					{
						title = "Ui.Handbook.Wanted.LevelsTitle",
						accent = "Red",
						lines = { "Ui.Handbook.Wanted.Levels" },
					},
					{
						title = "Ui.Handbook.Wanted.WitnessTitle",
						accent = "Gold",
						lines = { "Ui.Handbook.Wanted.Witness" },
					},
					{
						title = "Ui.Handbook.Wanted.CoolTitle",
						accent = "Ghost",
						lines = { "Ui.Handbook.Wanted.Cool" },
					},
					{
						title = "Ui.Handbook.Wanted.BoardTitle",
						accent = "Watch",
						lines = { "Ui.Handbook.Wanted.Board" },
					},
				},
			},
		},
	},
	{
		id = "Watch",
		title = "Ui.Handbook.WatchTopic.Title",
		summary = "Ui.Handbook.WatchTopic.Summary",
		blocks = {
			{ kind = "text", key = "Ui.Handbook.WatchTopic.Intro" },
			{
				kind = "cards",
				cards = {
					{
						title = "Ui.Handbook.WatchTopic.JoinTitle",
						accent = "Watch",
						lines = { "Ui.Handbook.WatchTopic.Join" },
					},
					{
						title = "Ui.Handbook.WatchTopic.ArrestTitle",
						accent = "Watch",
						lines = { "Ui.Handbook.WatchTopic.Arrest" },
					},
					{
						title = "Ui.Handbook.WatchTopic.SurrenderTitle",
						accent = "Red",
						lines = { "Ui.Handbook.WatchTopic.Surrender" },
					},
					{
						title = "Ui.Handbook.WatchTopic.BountyTitle",
						accent = "Gold",
						lines = { "Ui.Handbook.WatchTopic.Bounty" },
					},
					{
						title = "Ui.Handbook.WatchTopic.CorruptTitle",
						accent = "Red",
						lines = { "Ui.Handbook.WatchTopic.Corrupt" },
					},
					{
						title = "Ui.Handbook.WatchTopic.RanksTitle",
						accent = "Watch",
						lines = { "Ui.Handbook.WatchTopic.Ranks" },
					},
				},
			},
		},
	},
	{
		id = "Outcomes",
		title = "Ui.Handbook.Outcomes.Title",
		summary = "Ui.Handbook.Outcomes.Summary",
		blocks = {
			{ kind = "text", key = "Ui.Handbook.Outcomes.Intro" },
			{
				kind = "cards",
				cards = {
					{
						title = "Ui.Handbook.Outcomes.ExtractTitle",
						badge = "Ui.Handbook.Outcomes.ExtractBadge",
						accent = "Ghost",
						chips = {
							{ key = "Ui.Handbook.Chip.KeepGear", good = true },
							{ key = "Ui.Handbook.Chip.KeepLoot", good = true },
							{ key = "Ui.Handbook.Chip.KeepCoins", good = true },
						},
						lines = { "Ui.Handbook.Outcomes.Extract" },
					},
					{
						title = "Ui.Handbook.Outcomes.ArrestTitle",
						badge = "Ui.Handbook.Outcomes.ArrestBadge",
						accent = "Watch",
						chips = {
							{ key = "Ui.Handbook.Chip.KeepGear", good = true },
							{ key = "Ui.Handbook.Chip.LoseLoot", good = false },
							{ key = "Ui.Handbook.Chip.LoseCoins", good = false },
						},
						lines = { "Ui.Handbook.Outcomes.Arrest" },
					},
					{
						title = "Ui.Handbook.Outcomes.DeathTitle",
						badge = "Ui.Handbook.Outcomes.DeathBadge",
						accent = "Red",
						chips = {
							{ key = "Ui.Handbook.Chip.LoseGear", good = false },
							{ key = "Ui.Handbook.Chip.LoseLoot", good = false },
							{ key = "Ui.Handbook.Chip.LoseCoins", good = false },
						},
						lines = { "Ui.Handbook.Outcomes.Death", "Ui.Handbook.Outcomes.DeathSoft" },
					},
				},
			},
			{ kind = "heading", key = "Ui.Handbook.Outcomes.GhostHeading" },
			{ kind = "text", key = "Ui.Handbook.Outcomes.Ghost" },
		},
	},
	{
		id = "Currencies",
		title = "Ui.Handbook.Currencies.Title",
		summary = "Ui.Handbook.Currencies.Summary",
		blocks = {
			{ kind = "text", key = "Ui.Handbook.Currencies.Intro" },
		},
	},
}

-- Every currency, counter and balance a player earns or spends.
local currencies: { Currency } = {
	{
		id = "Gold",
		name = "Ui.Handbook.Cur.Gold",
		accent = "Gold",
		what = "Ui.Handbook.Cur.GoldWhat",
		earn = "Ui.Handbook.Cur.GoldEarn",
		spend = "Ui.Handbook.Cur.GoldSpend",
		risk = "Ui.Handbook.Cur.GoldRisk",
		save = "Gold",
		attribute = "Gold",
		go = { destination = "Journal", section = "Contracts" },
	},
	{
		id = "Coins",
		name = "Ui.Handbook.Cur.Coins",
		accent = "Red",
		what = "Ui.Handbook.Cur.CoinsWhat",
		earn = "Ui.Handbook.Cur.CoinsEarn",
		spend = "Ui.Handbook.Cur.CoinsSpend",
		risk = "Ui.Handbook.Cur.CoinsRisk",
		attribute = "CarriedGold",
	},
	{
		id = "Shards",
		name = "Ui.Handbook.Cur.Shards",
		accent = "Info",
		what = "Ui.Handbook.Cur.ShardsWhat",
		earn = "Ui.Handbook.Cur.ShardsEarn",
		spend = "Ui.Handbook.Cur.ShardsSpend",
		risk = "Ui.Handbook.Cur.ShardsRisk",
		balance = "AetherShards",
		go = { destination = "Character", section = "Lineage" },
	},
	{
		id = "Tickets",
		name = "Ui.Handbook.Cur.Tickets",
		accent = "Info",
		what = "Ui.Handbook.Cur.TicketsWhat",
		earn = "Ui.Handbook.Cur.TicketsEarn",
		spend = "Ui.Handbook.Cur.TicketsSpend",
		risk = "Ui.Handbook.Cur.TicketsRisk",
		save = "Identity.Tickets",
		go = { destination = "Character", section = "Lineage" },
	},
	{
		id = "Rolls",
		name = "Ui.Handbook.Cur.Rolls",
		accent = "Info",
		what = "Ui.Handbook.Cur.RollsWhat",
		earn = "Ui.Handbook.Cur.RollsEarn",
		spend = "Ui.Handbook.Cur.RollsSpend",
		risk = "Ui.Handbook.Cur.RollsRisk",
		balance = "LineageRolls",
		go = { destination = "Character", section = "Lineage" },
	},
	{
		id = "Sigils",
		name = "Ui.Handbook.Cur.Sigils",
		accent = "Ghost",
		what = "Ui.Handbook.Cur.SigilsWhat",
		earn = "Ui.Handbook.Cur.SigilsEarn",
		spend = "Ui.Handbook.Cur.SigilsSpend",
		risk = "Ui.Handbook.Cur.SigilsRisk",
		save = "Sigils.Credits",
		attribute = "SigilCredits",
	},
	{
		id = "Materials",
		name = "Ui.Handbook.Cur.Materials",
		accent = "Gold",
		what = "Ui.Handbook.Cur.MaterialsWhat",
		earn = "Ui.Handbook.Cur.MaterialsEarn",
		spend = "Ui.Handbook.Cur.MaterialsSpend",
		risk = "Ui.Handbook.Cur.MaterialsRisk",
		save = "Materials",
		go = { destination = "World", section = "Home" },
	},
	{
		id = "Ingredients",
		name = "Ui.Handbook.Cur.Ingredients",
		accent = "Gold",
		what = "Ui.Handbook.Cur.IngredientsWhat",
		earn = "Ui.Handbook.Cur.IngredientsEarn",
		spend = "Ui.Handbook.Cur.IngredientsSpend",
		risk = "Ui.Handbook.Cur.IngredientsRisk",
		save = "Stash",
		go = { destination = "Character", section = "Progress" },
	},
	{
		id = "Xp",
		name = "Ui.Handbook.Cur.Xp",
		accent = "Info",
		what = "Ui.Handbook.Cur.XpWhat",
		earn = "Ui.Handbook.Cur.XpEarn",
		spend = "Ui.Handbook.Cur.XpSpend",
		risk = "Ui.Handbook.Cur.XpRisk",
		save = "XP",
		attribute = "Level",
		go = { destination = "Character", section = "Overview" },
	},
	{
		id = "Rested",
		name = "Ui.Handbook.Cur.Rested",
		accent = "Info",
		what = "Ui.Handbook.Cur.RestedWhat",
		earn = "Ui.Handbook.Cur.RestedEarn",
		spend = "Ui.Handbook.Cur.RestedSpend",
		risk = "Ui.Handbook.Cur.RestedRisk",
		save = "Extras.Rested.Pool",
	},
	{
		id = "PathXp",
		name = "Ui.Handbook.Cur.PathXp",
		accent = "Info",
		what = "Ui.Handbook.Cur.PathXpWhat",
		earn = "Ui.Handbook.Cur.PathXpEarn",
		spend = "Ui.Handbook.Cur.PathXpSpend",
		risk = "Ui.Handbook.Cur.PathXpRisk",
		save = "Identity.PathXP",
		go = { destination = "Character", section = "Paths" },
	},
	{
		id = "Mastery",
		name = "Ui.Handbook.Cur.Mastery",
		accent = "Info",
		what = "Ui.Handbook.Cur.MasteryWhat",
		earn = "Ui.Handbook.Cur.MasteryEarn",
		spend = "Ui.Handbook.Cur.MasterySpend",
		risk = "Ui.Handbook.Cur.MasteryRisk",
		save = "Extras.Mastery",
		go = { destination = "Spells", section = "Mastery" },
	},
	{
		id = "Professions",
		name = "Ui.Handbook.Cur.Professions",
		accent = "Gold",
		what = "Ui.Handbook.Cur.ProfessionsWhat",
		earn = "Ui.Handbook.Cur.ProfessionsEarn",
		spend = "Ui.Handbook.Cur.ProfessionsSpend",
		risk = "Ui.Handbook.Cur.ProfessionsRisk",
		save = "Professions.Xp",
		go = { destination = "Character", section = "Progress" },
	},
	{
		id = "Standing",
		name = "Ui.Handbook.Cur.Standing",
		accent = "Gold",
		what = "Ui.Handbook.Cur.StandingWhat",
		earn = "Ui.Handbook.Cur.StandingEarn",
		spend = "Ui.Handbook.Cur.StandingSpend",
		risk = "Ui.Handbook.Cur.StandingRisk",
		save = "Extras.Reputation",
		go = { destination = "Character", section = "Overview" },
	},
	{
		id = "WatchRep",
		name = "Ui.Handbook.Cur.WatchRep",
		accent = "Watch",
		what = "Ui.Handbook.Cur.WatchRepWhat",
		earn = "Ui.Handbook.Cur.WatchRepEarn",
		spend = "Ui.Handbook.Cur.WatchRepSpend",
		risk = "Ui.Handbook.Cur.WatchRepRisk",
		save = "Extras.Reputation.Watch",
		attribute = "Rep_Watch",
	},
	{
		id = "Season",
		name = "Ui.Handbook.Cur.Season",
		accent = "Info",
		what = "Ui.Handbook.Cur.SeasonWhat",
		earn = "Ui.Handbook.Cur.SeasonEarn",
		spend = "Ui.Handbook.Cur.SeasonSpend",
		risk = "Ui.Handbook.Cur.SeasonRisk",
		balance = "SeasonXP",
	},
	{
		id = "Store",
		name = "Ui.Handbook.Cur.Store",
		accent = "Info",
		what = "Ui.Handbook.Cur.StoreWhat",
		earn = "Ui.Handbook.Cur.StoreEarn",
		spend = "Ui.Handbook.Cur.StoreSpend",
		risk = "Ui.Handbook.Cur.StoreRisk",
		save = "Entitlements",
		go = { destination = "Items", section = "Trade" },
	},
}

for _, topic in topics do
	table.freeze(topic)
end
for _, currency in currencies do
	table.freeze(currency)
end

HandbookTopics.Topics = table.freeze(topics)
HandbookTopics.Currencies = table.freeze(currencies)

local byId: { [string]: Topic } = {}
for _, topic in topics do
	byId[topic.id] = topic
end
HandbookTopics.ById = table.freeze(byId)
HandbookTopics.First = topics[1].id

-- The topic to open for a concept met in play (unknown = the first topic).
function HandbookTopics.resolve(id: string?): string
	if id and byId[id] then
		return id
	end
	return HandbookTopics.First
end

return table.freeze(HandbookTopics)
