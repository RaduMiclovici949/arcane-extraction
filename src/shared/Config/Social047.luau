--!strict
-- 0.47 H02 social activities (bible Chapters/0.47H Data/Social_Activities.json),
-- behind the Social047 flag. Data only; rules: server Util/TournamentRules,
-- Util/ExhibitionRules, Util/CommunityRules. Services: TournamentService,
-- ExhibitionService, CommunityRestorationService.
-- Founder: no ranked PvP, minigames, guilds, Social Capital or permanent
-- companions; every core progression step keeps a solo alternative. The
-- three historical tavern games of the bible are AUTHORIZED_NA and never built.
--
-- Cups: unranked, voluntary (mutual challenge through DuelService), no wager,
-- nothing lost; recognition titles paid once per cup (ReceiptService).
--   bestOf      : bouts per cup match (first to ceil(bestOf / 2) knockouts).
--                 The bible's "three best-of-three bouts" is read as one match
--                 of up to three bouts [DEFAULT] (0.47 autonomous design).
--   normalized  : Equal Focus: the practice loadout below, no gear / identity /
--                 Ascension / mastery stats, 0 plates, 100 HP and 100 MP.
--   bracket     : Bracket Masters: both duelists' gear scores sit inside one
--                 Config/Maps gear-score bracket (the existing admission check),
--                 checked before every bout.
--   distinctWins: recognition needs this many knockout wins against different
--                 accounts (a repeated pair never counts twice) [DEFAULT].
-- Exhibition GDE.Exhibit.Property: the owner opts in per session (no save
-- field, default unlisted [DEFAULT]); rows carry fixed facts only.
-- Community GDE.Community.<R>: weekly cycle [DEFAULT]; goal 20 distinct
-- restoration / survey receipts, 5 per character; solo scaling = max(3,
-- 3 x contributors) capped at 20 [DEFAULT: 3 per participant]; reward = region
-- standing 5 + one roll of the linked chain event's work pool (the ordinary
-- event work reward), contributors only.

export type Cup = {
	id: string,
	name: string,
	bestOf: number,
	normalized: boolean,
	bracket: boolean,
	loadout: { string }?,
	plates: number?,
	title: string,
	distinctWins: number,
}

export type Community = {
	id: string,
	name: string,
	region: string,
	eventId: string,
}

local cups: { Cup } = {
	{
		id = "GDE.Duel.Training",
		name = "Equal Focus Cup",
		bestOf = 3,
		normalized = true,
		bracket = false,
		-- the free starter spells every wizard can claim (Config/Player.FreeClaims)
		loadout = { "Fireball", "FrostBolt" },
		plates = 0,
		title = "TitleEqualFocusVictor",
		distinctWins = 1,
	},
	{
		id = "GDE.Duel.Bracket",
		name = "Bracket Masters",
		bestOf = 3,
		normalized = false,
		bracket = true,
		title = "TitleBracketMaster",
		distinctWins = 3, -- [DEFAULT] (0.47 autonomous design)
	},
}

local communities: { Community } = {
	{
		id = "GDE.Community.H",
		name = "Hollowmere Public Restoration",
		region = "H",
		eventId = "GDE.Event.H.Chain.3",
	},
	{
		id = "GDE.Community.S",
		name = "Silverport Public Restoration",
		region = "S",
		eventId = "GDE.Event.S.Chain.3",
	},
	{
		id = "GDE.Community.M",
		name = "Moonspire Public Restoration",
		region = "M",
		eventId = "GDE.Event.M.Chain.3",
	},
	{
		id = "GDE.Community.A",
		name = "Astral Dominion Public Restoration",
		region = "A",
		eventId = "GDE.Event.A.Chain.3",
	},
}

local cupById: { [string]: Cup } = {}
for _, cup in cups do
	assert(cupById[cup.id] == nil, `duplicate cup {cup.id}`)
	cupById[cup.id] = table.freeze(cup)
end
local communityByRegion: { [string]: Community } = {}
for _, community in communities do
	communityByRegion[community.region] = table.freeze(community)
end

return table.freeze({
	Cups = table.freeze(cups),
	CupById = table.freeze(cupById),
	Tournament = table.freeze({
		ReceiptKind = "Tournament",
		ChallengeSeconds = 60, -- an unanswered cup challenge lapses [DEFAULT]
		BoutGapSeconds = 4, -- pause between bouts (both healed) [DEFAULT]
	}),
	Exhibition = table.freeze({
		MaxDisplays = 12, -- displays listed per gallery (Config/Furniture.Gallery.Capacity or fewer)
		ReportReasons = table.freeze({ "Offensive", "Misleading", "Spam" }), -- fixed codes, never text
		ReportHide = 3, -- distinct reporters that hide a listing for everyone [DEFAULT]
		ReportSeconds = 24 * 3600, -- how long reports live [DEFAULT]
	}),
	Communities = table.freeze(communities),
	CommunityByRegion = table.freeze(communityByRegion),
	Community = table.freeze({
		ReceiptKind = "Community",
		Goal = 20, -- distinct verified restoration / survey receipts per cycle
		PerCharacter = 5, -- counted receipts per character per cycle
		MinRequired = 3, -- solo scaling floor
		PerParticipant = 3, -- [DEFAULT] required receipts per contributor, up to Goal
		CycleSeconds = 7 * 86400, -- [DEFAULT] one UTC week
		ReputationPoints = 5, -- region standing (Extras.Reputation "Region<R>")
		CheckSeconds = 60, -- how often online contributors look for a reached goal
	}),
	-- Recognition titles (Config/Cosmetics merges them; no stats)
	Titles = table.freeze({
		TitleEqualFocusVictor = "Equal Focus Victor",
		TitleBracketMaster = "Bracket Master",
	} :: { [string]: string }),
})
