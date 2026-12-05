--!strict
-- Identity economy (0.46 WP16: A07, A09, A19, M5.B1, M5.B2, FB.13, FB.32,
-- MON.4). Data only; rules in server Util/IdentityRules.
--   Paths: the first is free (IdentityService); each further Path costs
--     1000 gold (FB.13) or a mock Robux unlock (PathUnlock 199 / PathRandom 49,
--     uniform over Paths you don't own). Owned Paths keep their own mastery.
--   Essence Archive: saved lineages, 2 slots + paid ArchiveSlot + 1 at
--     Ascension ranks 2/4/6/8/10, max 48 (FA-0.48-04: 1 active + 48 = 49
--     lineage slots, one for every unique lineage; paid slots are permanent
--     entitlements, so Ascension keeps them). A new lineage goes into the
--     archive; when full it waits as a pending claim until you choose what it
--     replaces (or discard it). Nothing is replaced silently.
--   Switching the active lineage / Path: only in the Tavern or at home, for
--     SwitchGoldCost gold or the mock Robux fee (IdentitySwitch 19).
--   Lineage tickets (earned only): 2 per week from weekly contracts, levels
--     10/35/60/100, one per Ascension; a roll uses the gameplay odds
--     45/30/16/7/2 % (Common..Legendary).
--   Aether Shards redeem a chosen lineage (deterministic) at ShardCost.
-- [DEFAULT] shard costs (0.46 autonomous design; balance later).
--   0.48 founder amendment (Entry048, docs/audits/0.48/ENTRY.md):
--   InitialRollOdds: the free initial roll of the Lineage Awakening Chamber
--     (percent per rarity; a lineage of that rarity is then picked uniformly,
--     Shared/Util/EntryRules). Every rarity, Divine included, can come out.
--     FA-0.48-04 (founder, 2026-12-05): approved for private-alpha testing
--     (10 / 20 / 30 / 23 / 12 / 4 / 1 %, the premium-roll distribution); may be
--     reconsidered on balance evidence.
--   CharacterSlots: slots shown in Character Selection; only
--     CharacterSlotsUsable work (one persistent character; more in 0.6).
--   Lineage slots = the active lineage + the Essence Archive (ArchiveBase),
--     so a new character has 1 + 2 = 3 lineage slots.

return table.freeze({
	PathGoldCost = 1000,
	SwitchGoldCost = 250,
	ArchiveBase = 2,
	ArchiveMax = 48, -- FA-0.48-04: 49 lineage slots in all (was 12)
	ArchiveRankSlots = table.freeze({ 2, 4, 6, 8, 10 }),
	TicketLevels = table.freeze({ 10, 35, 60, 100 }),
	TicketsPerWeek = 2,
	InitialRollOdds = table.freeze({
		Common = 10,
		Uncommon = 20,
		Rare = 30,
		Epic = 23,
		Legendary = 12,
		Mythical = 4,
		Divine = 1,
	} :: { [string]: number }),
	CharacterSlots = 3,
	CharacterSlotsUsable = 1,
	ShardCost = table.freeze({
		Common = 5,
		Uncommon = 15,
		Rare = 30,
		Epic = 60,
		Legendary = 120,
		Mythical = 250,
		Divine = 500,
	} :: { [string]: number }),
})
