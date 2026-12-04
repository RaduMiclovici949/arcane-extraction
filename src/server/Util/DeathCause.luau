--!strict
-- Death recap cause (0.46 WP16, GC.C.6). Pure. The last hit a player took
-- (CombatService damage fact) becomes a short, public reason:
--   another player  -> "Killed by <name> (<spell>)"
--   enemy / hazard  -> "Killed by <cause>"
--   unknown         -> "Killed"
-- Only names the killer; never positions, gear or gold.

local DeathCause = {}

-- sourceUserId (0.47 H OB-G-46): the attacking player's UserId, if a player
export type Hit = { sourceName: string?, spellName: string?, cause: string?, at: number, sourceUserId: number? }

DeathCause.RecentSeconds = 15 -- an older hit doesn't explain the death

function DeathCause.describe(hit: Hit?, now: number): string
	if not hit or now - hit.at > DeathCause.RecentSeconds then
		return "Killed"
	end
	if hit.sourceName then
		return if hit.spellName then `Killed by {hit.sourceName} ({hit.spellName})` else `Killed by {hit.sourceName}`
	end
	if hit.cause and hit.cause ~= "" then
		return `Killed by {hit.cause}`
	end
	return "Killed"
end

-- 0.47 H (OB-G-46): the cause class of a death, for the intentional-death
-- guard of the veteran recovery contract (Util/RunHistory):
--   "Hostile" a recent hit by another player, an enemy or a hazard
--   "Self"    the victim's own spell
--   "Fall"    fall damage
--   "Unknown" no recent hit (a reset, the void, an unexplained death)
-- Only "Hostile" can count as a loss. Pure.
DeathCause.FallCause = "a fall" -- FallDamageService's damage cause

function DeathCause.lossClass(hit: Hit?, now: number, victimUserId: number): string
	if not hit or now - hit.at > DeathCause.RecentSeconds then
		return "Unknown"
	elseif hit.sourceUserId ~= nil and hit.sourceUserId == victimUserId then
		return "Self"
	elseif hit.sourceUserId == nil and hit.cause == DeathCause.FallCause then
		return "Fall"
	elseif hit.sourceUserId == nil and (hit.cause == nil or hit.cause == "") then
		return "Unknown"
	end
	return "Hostile"
end

return table.freeze(DeathCause)
