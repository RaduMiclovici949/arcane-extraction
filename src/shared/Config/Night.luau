--!strict
-- Night enemies and night rewards (0.46 M10.4). Data only. While the world
-- clock says night (Util/WorldClock.isNight, LivingWorld flag), an EnemySpawn
-- of a type listed in Variants spawns its night variant instead (Config/Guards,
-- nightOnly). Night variants are wild creatures at camps / habitats: hunting
-- them is legal for a Ghost (never a surprise crime) and they chase only those
-- who attack them or are Red, like every legal creature.
-- Extra rewards: each night variant's `drops` (Config/Guards) plus Bonus:
-- one more roll and a chance of a night valuable. [DEFAULT] values (0.46
-- autonomous design).

return table.freeze({
	Variants = table.freeze({
		GiantRat = "MoonRat",
		GuardHound = "Nightstalker",
		Bandit = "NightBandit",
		BanditArcher = "NightBandit",
	} :: { [string]: string }),
	Bonus = table.freeze({
		extraRolls = 1,
		item = "Val_MoonstonePendant",
		itemChance = 0.25,
	}),
})
