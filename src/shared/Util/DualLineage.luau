--!strict
-- Dual identity rules (0.47 G01; founder A2 + amendment D04; Config/Identity047).
-- Pure, shared, unit-tested. RULES ONLY: no save field holds a chosen
-- secondary yet (OB-G-64), so nothing in the live game calls this for a
-- player; EffectivePower scores a secondary when one is given.
--
--   * the secondary is a different lineage of a DIFFERENT family (same family
--     and duplicates are rejected): 49 x 48 - 7 x 7 x 6 = 2058 ordered pairs;
--   * primary effects at 100 %, the secondary's NUMERIC effects x 0.5, each
--     applied exactly once as its own modifier source ("race2:<id>"), then the
--     shared caps (Util/Modifiers + Config/StatCaps) clamp the combined build;
--   * D04: a non-scalar (Flag) effect is disabled on the secondary, never
--     halved or kept at full strength. The 49 runtime lineages only have
--     numeric "Add" effects (pinned by tests), so nothing is disabled today;
--   * each family bonus targets its own element stat, so it only helps the
--     matching school.

local Config = script.Parent.Parent.Config
local Lineages = require(Config.Lineages)
local GearStats = require(Config.GearStats)
local Identity047 = require(Config.Identity047)
local IdentityStats = require(script.Parent.IdentityStats)

local DualLineage = {}

export type Mode = "numeric" | "disabled"

-- D04 registry entry for a stat: how a secondary lineage's effect on it applies.
function DualLineage.mode(stat: string): Mode
	local rule = (GearStats.Rules :: any)[stat]
	return if rule == "Add" or rule == "Mult" then "numeric" else "disabled"
end

function DualLineage.unlocked(rank: number?): boolean
	return type(rank) == "number" and rank >= Identity047.Dual.UnlockRank
end

-- Can `secondary` be paired with `primary`? (ok, reason)
function DualLineage.pairAllowed(primary: string?, secondary: string?): (boolean, string?)
	local a = primary and Lineages.ById[primary]
	local b = secondary and Lineages.ById[secondary]
	if not a or not b then
		return false, "unknown"
	elseif a.id == b.id then
		return false, "same"
	elseif a.family == b.family then
		return false, "family"
	end
	return true, nil
end

-- Every allowed ordered pair (the A2 design test matrix).
function DualLineage.pairs(): { { string } }
	local list = {}
	for _, a in Lineages.List do
		for _, b in Lineages.List do
			if DualLineage.pairAllowed(a.id, b.id) then
				table.insert(list, { a.id, b.id })
			end
		end
	end
	return list
end

-- The secondary's contribution: numeric effects scaled once, disabled ones dropped.
function DualLineage.secondaryModifiers(secondary: string): { IdentityStats.Modifier }
	local list: { IdentityStats.Modifier } = {}
	local k = Identity047.Dual.Coefficient
	for _, modifier in IdentityStats.modifiers(secondary, nil, nil) do
		if DualLineage.mode(modifier.stat) == "numeric" then
			local rule = (GearStats.Rules :: any)[modifier.stat]
			table.insert(list, {
				source = `{Identity047.Dual.SourcePrefix}{secondary}`,
				stat = modifier.stat,
				value = if rule == "Mult" then 1 + (modifier.value - 1) * k else modifier.value * k,
			})
		end
	end
	return list
end

-- Primary lineage + Path at full strength, plus a valid secondary at its
-- coefficient. An invalid pair contributes no secondary (fail closed).
function DualLineage.modifiers(
	primary: string?,
	secondary: string?,
	pathId: string?,
	pathLevel: number?
): { IdentityStats.Modifier }
	local list = IdentityStats.modifiers(primary, pathId, pathLevel)
	if secondary and DualLineage.pairAllowed(primary, secondary) then
		for _, modifier in DualLineage.secondaryModifiers(secondary) do
			table.insert(list, modifier)
		end
	end
	return list
end

return DualLineage
