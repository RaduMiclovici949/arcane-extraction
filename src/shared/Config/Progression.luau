--!strict
-- Wizard level 1-100 (UPDATE_0.2 WP6) [DEFAULT] numbers.
--   XP to the next level = xpBase + xpPerLevel x level (1->2 = 200 XP)
--   Every level-up pays goldPerLevel x new level (capped at goldCap)
--   Some levels give extra rewards (titles, cosmetics, items)
-- Level is shown on nameplates and in the HUD. It never gates maps (gear
-- score does). ProgressionService owns Level / XP / Grimoire.

export type Reward = { cosmetics: { string }?, items: { string }? }

return table.freeze({
	MaxLevel = 100,
	xpBase = 150,
	xpPerLevel = 50,
	goldPerLevel = 50,
	goldCap = 2000,

	-- XP per event (§WP6)
	Xp = table.freeze({
		extraction = 50, -- + 1 per extractPerGold gold of extracted value
		extractPerGold = 10,
		breakIn = 10,
		containerSearched = 2,
		guardKilled = 15,
		playerKilled = 25,
		arrest = 40,
		firstExtract = 5, -- an item you've never extracted before (Grimoire)
		fishCaught = 3,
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
