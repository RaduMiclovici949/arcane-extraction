--!strict
-- Wizard level math (Config/Progression). Pure, shared by ProgressionService
-- and the HUD, unit-tested.

local Progression = require(script.Parent.Parent.Config.Progression)

local Levels = {}

-- XP needed to go from `level` to level + 1 (0 at max level). M9.3: each
-- Ascension rank adds XpGrowthPerAscension (10 %) to every level.
function Levels.xpToNext(level: number, rank: number?): number
	if level >= Progression.MaxLevel then
		return 0
	end
	local growth = 1 + Progression.XpGrowthPerAscension * math.max(0, rank or 0)
	return math.floor((Progression.xpBase + Progression.xpPerLevel * level) * growth)
end

-- Adds XP. Returns the new level, the XP into it, and the levels reached
-- on the way (for rewards).
function Levels.add(level: number, xp: number, amount: number, rank: number?): (number, number, { number })
	local reached: { number } = {}
	xp += math.max(0, amount)
	while level < Progression.MaxLevel and xp >= Levels.xpToNext(level, rank) do
		xp -= Levels.xpToNext(level, rank)
		level += 1
		table.insert(reached, level)
	end
	if level >= Progression.MaxLevel then
		xp = 0
	end
	return level, xp, reached
end

-- Gold for reaching `level`.
function Levels.goldFor(level: number): number
	return math.min(Progression.goldCap, Progression.goldPerLevel * level) + (Progression.MilestoneGold[level] or 0)
end

-- Total XP from level 1 to `level`.
function Levels.totalTo(level: number): number
	local total = 0
	for l = 1, level - 1 do
		total += Levels.xpToNext(l)
	end
	return total
end

return Levels
