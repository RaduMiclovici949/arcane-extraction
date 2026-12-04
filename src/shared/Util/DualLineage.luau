--!strict
-- Dual identity rules (0.47 G01; founder A2 + amendment D04; Config/Identity047).
-- Pure, shared, unit-tested. 0.47 G-dual makes it live: the chosen secondary
-- is saved in Identity.Secondary (v32, owner IdentityService,
-- RequestSetSecondary, DualLineage047 flag); GearService gets it through
-- IdentityService:GetModifiers and EffectivePower scores it (OB-G-64 / 65).
--
--   * eligibility: Ascension V (free), or the MOCK early-access entitlement
--     (founder A3, OB-G-66): it only removes the rank gate;
--   * the secondary is a saved, non-pending Essence Archive entry (never the
--     active lineage and never a pending claim);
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
local StatCaps = require(Config.StatCaps)
local IdentityStats = require(script.Parent.IdentityStats)
local Modifiers = require(script.Parent.Modifiers)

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

-- Founder A2 / A3: Ascension V, or the mock early-access entitlement.
function DualLineage.eligible(rank: number?, earlyAccess: boolean?): boolean
	return DualLineage.unlocked(rank) or earlyAccess == true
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

-- Is `lineageId` a saved (non-pending) Essence Archive entry?
function DualLineage.inArchive(identity: any, lineageId: string): boolean
	for _, entry in identity.Archive or {} do
		if entry.Lineage == lineageId and not entry.Pending then
			return true
		end
	end
	return false
end

export type Problem = "unknown" | "unowned" | "same" | "family" | "rank"

-- Why `secondary` can't be this identity's secondary (nil = it can).
function DualLineage.problem(identity: any, secondary: string, rank: number?, earlyAccess: boolean?): Problem?
	if not Lineages.ById[secondary] then
		return "unknown"
	end
	local ok, why = DualLineage.pairAllowed(identity.Lineage, secondary)
	if not ok then
		return if why == "family" then "family" elseif why == "same" then "same" else "unknown"
	end
	if not DualLineage.inArchive(identity, secondary) then
		return "unowned"
	end
	if not DualLineage.eligible(rank, earlyAccess) then
		return "rank"
	end
	return nil
end

-- The secondary that applies (nil when none or no longer valid: fail closed).
function DualLineage.active(identity: any, rank: number?, earlyAccess: boolean?): string?
	local secondary = identity and identity.Secondary
	if type(secondary) ~= "string" or secondary == "" then
		return nil
	end
	return if DualLineage.problem(identity, secondary, rank, earlyAccess) then nil else secondary
end

-- The picker: every archive entry with whether it can be the secondary.
function DualLineage.candidates(identity: any, rank: number?, earlyAccess: boolean?): { any }
	local list = {}
	for index, entry in identity.Archive or {} do
		local why: string? = if entry.Pending
			then "pending"
			else DualLineage.problem(identity, entry.Lineage, rank, earlyAccess)
		table.insert(list, { index = index, lineage = entry.Lineage, problem = why })
	end
	return list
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

-- Combination preview (client display; the server sends it): per stat the
-- primary identity (lineage + Path), the secondary's x0.5 part and the combined
-- value after the shared caps, sorted by stat.
function DualLineage.preview(primary: string?, secondary: string?, pathId: string?, pathLevel: number?): { any }
	local base: { [string]: number } = {}
	for _, modifier in IdentityStats.modifiers(primary, pathId, pathLevel) do
		base[modifier.stat] = (base[modifier.stat] or 0) + modifier.value
	end
	local extra: { [string]: number } = {}
	if secondary and DualLineage.pairAllowed(primary, secondary) then
		for _, modifier in DualLineage.secondaryModifiers(secondary) do
			extra[modifier.stat] = (extra[modifier.stat] or 0) + modifier.value
		end
	end
	local combined =
		Modifiers.combine(DualLineage.modifiers(primary, secondary, pathId, pathLevel), GearStats.Rules, StatCaps.Caps)
	local rows = {}
	for stat, value in combined do
		if base[stat] or extra[stat] then
			local cap = (StatCaps.Caps :: any)[stat]
			table.insert(rows, {
				stat = stat,
				primary = base[stat] or 0,
				secondary = extra[stat] or 0,
				combined = value,
				cap = cap and cap.max,
			})
		end
	end
	table.sort(rows, function(a, b)
		return a.stat < b.stat
	end)
	return rows
end

return DualLineage
