--!strict
-- Achievements (0.3 completion WP7; 0.46 M9.9 / CC.10 categories). Data only:
-- each counts a stat and is earned once. `title` = a Config/Cosmetics Title id
-- granted as Cosmetic_<title> (wearable in the wardrobe, shown on inspect).
-- Stats: Stats.* (RaidService owns them), plus "Grimoire" (entries), "Atlas"
-- (discoveries) and "Ascension" (rank). [DEFAULT] counts (0.46 autonomous design).

export type Category =
	"Combat"
	| "Exploration"
	| "Wealth"
	| "Collection"
	| "Police"
	| "Crime"
	| "Crafting"
	| "Social"
	| "Expedition"
export type Achievement = {
	id: string,
	displayName: string,
	category: Category,
	stat: string,
	count: number,
	title: string?,
	furniture: string?, -- 0.46 FDL.R7.41: Config/Furniture id granted as Furniture_<id>
}

local list: { Achievement } = {
	-- Expedition
	{
		id = "FirstEscape",
		displayName = "First Escape",
		category = "Expedition",
		stat = "Extractions",
		count = 1,
		title = "TitleFirstEscape",
	},
	{
		id = "Seasoned",
		displayName = "Seasoned Thief",
		category = "Expedition",
		stat = "Extractions",
		count = 25,
		title = "TitleSeasoned",
	},
	{ id = "Unlucky", displayName = "Lessons Learned", category = "Expedition", stat = "Deaths", count = 10 },
	{
		id = "Unseen",
		displayName = "The Unseen",
		category = "Expedition",
		stat = "CleanExtractions",
		count = 10,
		title = "TitleUnseen",
	},
	{
		id = "AgainstAllOdds",
		displayName = "Against All Odds",
		category = "Expedition",
		stat = "CloseCalls",
		count = 1,
		title = "TitleAgainstAllOdds",
	},
	{
		id = "Timeless",
		displayName = "The Timeless",
		category = "Expedition",
		stat = "Ascension",
		count = 10,
		title = "TitleTimeless",
	},
	-- Combat
	{ id = "FirstHunt", displayName = "First Hunt", category = "Combat", stat = "Kills", count = 1 },
	{
		id = "MonsterHunter",
		displayName = "Monster Hunter",
		category = "Combat",
		stat = "Kills",
		count = 100,
		title = "TitleMonsterHunter",
	},
	{
		id = "Bossbane",
		displayName = "Bossbane",
		category = "Combat",
		stat = "Bosses",
		count = 5,
		title = "TitleBossSlayer",
		furniture = "WizardStatue",
	},
	-- Exploration
	{
		id = "Cartographer",
		displayName = "Cartographer",
		category = "Exploration",
		stat = "Atlas",
		count = 5,
		furniture = "StarMap",
	},
	{
		id = "Pathfinder",
		displayName = "Pathfinder",
		category = "Exploration",
		stat = "Atlas",
		count = 25,
		title = "TitlePathfinder",
	},
	{
		id = "TreasureHunter",
		displayName = "Treasure Hunter",
		category = "Exploration",
		stat = "TreasureMaps",
		count = 5,
		title = "TitleTreasureHunter",
	},
	-- Wealth
	{ id = "Prosperous", displayName = "Prosperous", category = "Wealth", stat = "GoldEarned", count = 10000 },
	{
		id = "Magnate",
		displayName = "Magnate",
		category = "Wealth",
		stat = "GoldEarned",
		count = 250000,
		title = "TitleMagnate",
	},
	-- Collection
	{
		id = "Collector",
		displayName = "Collector",
		category = "Collection",
		stat = "Grimoire",
		count = 50,
		title = "TitleCollector",
	},
	{ id = "Curator", displayName = "Curator", category = "Collection", stat = "Grimoire", count = 150 },
	-- Police
	{
		id = "Lawbringer",
		displayName = "Lawbringer",
		category = "Police",
		stat = "Arrests",
		count = 10,
		title = "TitleLawbringer",
	},
	-- Crime
	{ id = "FirstJob", displayName = "First Job", category = "Crime", stat = "Burglaries", count = 1 },
	{
		id = "MasterThief",
		displayName = "Master Thief",
		category = "Crime",
		stat = "Burglaries",
		count = 50,
		title = "TitleMasterThief",
	},
	-- Crafting
	{ id = "Tinkerer", displayName = "Tinkerer", category = "Crafting", stat = "Crafts", count = 5 },
	{
		id = "Artificer",
		displayName = "Artificer",
		category = "Crafting",
		stat = "Crafts",
		count = 50,
		title = "TitleArtificer",
	},
	-- Social
	{ id = "Handshake", displayName = "Handshake", category = "Social", stat = "Trades", count = 1 },
	{
		id = "TrustedTrader",
		displayName = "Trusted Trader",
		category = "Social",
		stat = "Trades",
		count = 25,
		title = "TitleTrader",
	},
}

local byId: { [string]: Achievement } = {}
for _, a in list do
	assert(not byId[a.id], `Duplicate achievement {a.id}`)
	byId[a.id] = table.freeze(a)
end

return table.freeze({ Version = 2, List = table.freeze(list), ById = table.freeze(byId) })
