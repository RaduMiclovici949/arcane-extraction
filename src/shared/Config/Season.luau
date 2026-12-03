--!strict
-- Arcane Chronicle season (0.46 A22 / MON.8; Claude autonomous design of the
-- season-1 contents; candidate values). MOCK pass: the premium track needs
-- the ArcaneChronicle pass (a mock product); the free track is for everyone.
-- 30 levels x 100 season XP. Claims are season-versioned and idempotent
-- (receipt "season:<id>:<level>:<track>"), possible until 7 days after the
-- season ends; there is no paid level skip. Rewards are cosmetics and
-- consumables only (no exclusive stats).

export type Reward = { gold: number?, items: { string }?, cosmetic: string?, essence: number? }

local Season = {}

Season.Id = "S1"
Season.StartsAt = 1796083200 -- 2026-12-01 00:00 UTC [DEFAULT]
Season.Days = 30
Season.GraceDays = 7
Season.Levels = 30
Season.XpPerLevel = 100
-- MON.8 season XP sources
Season.Xp = table.freeze({
	DailyContract = 50,
	WeeklyContract = 200,
	GrandContract = 100,
	Expedition = 10, -- a settled expedition with >= 5 active minutes
})
Season.ExpeditionMinSeconds = 300
Season.ExpeditionDailyCap = 60

local free: { [number]: Reward } = {}
local premium: { [number]: Reward } = {}
for level = 1, Season.Levels do
	if level % 5 == 0 then
		free[level] = { gold = 50 * level }
	elseif level % 2 == 0 then
		free[level] = { essence = 1 }
	end
	premium[level] = if level % 3 == 0
		then { items = { "Scroll_MinorHeal", "Scroll_MendPlate" } }
		else { gold = 40 + 10 * level }
end
free[30] = { cosmetic = "TitleChronicler" }
premium[10] = { cosmetic = "ChronicleTrail" }
premium[30] = { cosmetic = "ChronicleHat" }
Season.Free = table.freeze(free)
Season.Premium = table.freeze(premium)

function Season.endsAt(): number
	return Season.StartsAt + Season.Days * 86400
end

function Season.active(now: number): boolean
	return now >= Season.StartsAt and now < Season.endsAt()
end

function Season.claimable(now: number): boolean
	return now >= Season.StartsAt and now < Season.endsAt() + Season.GraceDays * 86400
end

function Season.level(xp: number): number
	return math.clamp(math.floor(xp / Season.XpPerLevel), 0, Season.Levels)
end

return table.freeze(Season)
