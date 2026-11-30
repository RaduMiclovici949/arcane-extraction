--!strict
-- Persistent stat modifiers from a character's identity (Update 0.3 WP2).
-- Pure, shared, unit-tested. Feeds Util/Modifiers like gear does, with
-- source ids "race:<lineageId>" and "path:<pathId>".
--
-- Lineage: elementBonus on its family's element stat + its secondary stat.
-- Path (level 1-50): primary = level1 + (level50 - level1)(level-1)/49 on its
-- element stat or primary stat; secondary = level50 (level-1)/49.
-- Levels are clamped to 1..50 and not rounded.

local Config = script.Parent.Parent.Config
local Lineages = require(Config.Lineages)
local Paths = require(Config.Paths)
local StatCaps = require(Config.StatCaps)

export type Modifier = { source: string, stat: string, value: number }

local IdentityStats = {}

function IdentityStats.clampLevel(level: number?): number
	local n = if type(level) == "number" and level == level then level else 1
	return math.clamp(n, 1, Paths.MaxLevel)
end

function IdentityStats.pathPrimary(path: Paths.PathDef, level: number?): number
	local t = (IdentityStats.clampLevel(level) - 1) / (Paths.MaxLevel - 1)
	return path.primary.level1 + (path.primary.level50 - path.primary.level1) * t
end

function IdentityStats.pathSecondary(path: Paths.PathDef, level: number?): number
	local t = (IdentityStats.clampLevel(level) - 1) / (Paths.MaxLevel - 1)
	return path.secondary.level50 * t
end

-- Modifiers for this identity. Unknown ids give nothing (fail closed).
function IdentityStats.modifiers(lineageId: string?, pathId: string?, pathLevel: number?): { Modifier }
	local list: { Modifier } = {}
	local lineage = lineageId and Lineages.ById[lineageId]
	if lineage then
		local family = Lineages.Families[lineage.family]
		local source = `race:{lineage.id}`
		table.insert(
			list,
			{ source = source, stat = StatCaps.ElementStat[family.element], value = lineage.elementBonus }
		)
		table.insert(list, { source = source, stat = lineage.secondary, value = lineage.secondaryValue })
	end
	local path = pathId and Paths.ById[pathId]
	if path then
		local source = `path:{path.id}`
		local primaryStat = if path.primary.element
			then StatCaps.ElementStat[path.primary.element]
			else path.primary.stat :: string
		local primary = IdentityStats.pathPrimary(path, pathLevel)
		local secondary = IdentityStats.pathSecondary(path, pathLevel)
		if path.secondary.stat == primaryStat then
			-- one modifier per (source, stat): Wayfarer, Spellwarden
			table.insert(list, { source = source, stat = primaryStat, value = primary + secondary })
		else
			table.insert(list, { source = source, stat = primaryStat, value = primary })
			table.insert(list, { source = source, stat = path.secondary.stat, value = secondary })
		end
	end
	return list
end

-- The tutorial's recommendation for a lineage.
function IdentityStats.recommendedPath(lineageId: string): string?
	local lineage = Lineages.ById[lineageId]
	return lineage and Lineages.Families[lineage.family].path
end

return IdentityStats
