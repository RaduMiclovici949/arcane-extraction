--!strict
-- Identity economy (0.46 WP16: A07, A09, A19, M5.B1, M5.B2, FB.13, FB.32,
-- MON.4). Data only; rules in server Util/IdentityRules.
--   Paths: the first is free (IdentityService); each further Path costs
--     1000 gold (FB.13) or a mock Robux unlock (PathUnlock 199 / PathRandom 49,
--     uniform over Paths you don't own). Owned Paths keep their own mastery.
--   Essence Archive: saved lineages, 2 slots + paid ArchiveSlot + 1 at
--     Ascension ranks 2/4/6/8/10, max 12. A new lineage goes into the
--     archive; when full it waits as a pending claim until you choose what it
--     replaces (or discard it). Nothing is replaced silently.
--   Switching the active lineage / Path: only in the Tavern or at home, for
--     SwitchGoldCost gold or the mock Robux fee (IdentitySwitch 19).
--   Lineage tickets (earned only): 2 per week from weekly contracts, levels
--     10/35/60/100, one per Ascension; a roll uses the gameplay odds
--     45/30/16/7/2 % (Common..Legendary).
--   Aether Shards redeem a chosen lineage (deterministic) at ShardCost.
-- [DEFAULT] shard costs (0.46 autonomous design; balance later).

return table.freeze({
	PathGoldCost = 1000,
	SwitchGoldCost = 250,
	ArchiveBase = 2,
	ArchiveMax = 12,
	ArchiveRankSlots = table.freeze({ 2, 4, 6, 8, 10 }),
	TicketLevels = table.freeze({ 10, 35, 60, 100 }),
	TicketsPerWeek = 2,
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
