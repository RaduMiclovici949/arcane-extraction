--!strict
-- Wizard level 1-100 (UPDATE_0.2 WP6) [DEFAULT] numbers.
--   XP to the next level = xpBase + xpPerLevel x level (1->2 = 200 XP)
--   Every level-up pays goldPerLevel x new level (capped at goldCap) plus a
--   one-time milestone bonus (FB.30; never regranted: Levels.add only reports
--   levels actually crossed)
--   Some levels give extra rewards (titles, cosmetics, items)
-- Level is shown on nameplates and in the HUD. It never gates maps (gear
-- score does). ProgressionService owns Level / XP / Grimoire.

export type Reward = { cosmetics: { string }?, items: { string }? }

return table.freeze({
	MaxLevel = 100,
	xpBase = 150,
	xpPerLevel = 50,
	goldPerLevel = 10,
	goldCap = 500,
	MilestoneGold = table.freeze({ [10] = 100, [35] = 250, [60] = 500, [100] = 1000 } :: { [number]: number }),
	-- M6.2 earned Aether Shards (each once per character: receipt "shards:<key>")
	ShardLevels = table.freeze({ [35] = 5, [60] = 10, [100] = 15 } :: { [number]: number }),
	ShardsPerAscension = 10,
	ShardsGrimoireComplete = 5,
	-- M9.3: each Ascension rank makes every level need this much more XP [DEFAULT]
	XpGrowthPerAscension = 0.1,

	-- Action XP lives in server Util/ActionXp (0.46 FB.27/FB.28); only the
	-- Grimoire first-extraction bonus stays here.
	Xp = table.freeze({
		firstExtract = 5, -- an item you've never extracted before (Grimoire)
	}),

	-- level -> reward (Config/Cosmetics ids, Config/Items ids)
	Rewards = table.freeze({
		[5] = { cosmetics = { "TitleApprentice" } },
		[10] = { cosmetics = { "ApprenticeDye" } },
		[15] = { cosmetics = { "FrostTrail" } },
		[20] = { items = { "Bag_Satchel" } },
		[25] = { cosmetics = { "TitleAdept" } },
		[30] = { cosmetics = { "StarCrown" } },
		[40] = { items = { "Trinket_ManaPearl" } },
		[50] = { cosmetics = { "TitleMagister", "MagisterBroom" } },
		[60] = { items = { "Trinket_QuickFingers" } },
		[75] = { cosmetics = { "TitleArchmage", "ArchmageAura" } },
		[100] = { cosmetics = { "TitleGrandArchmage", "GrandArchmageRobe" } },
	} :: { [number]: Reward }),
})
