--!strict
-- Death recap cause (0.46 WP16, GC.C.6). Pure. The last hit a player took
-- (CombatService damage fact) becomes a short, public reason:
--   another player  -> "Killed by <name> (<spell>)"
--   enemy / hazard  -> "Killed by <cause>"
--   unknown         -> "Killed"
-- Only names the killer; never positions, gear or gold.

local DeathCause = {}

export type Hit = { sourceName: string?, spellName: string?, cause: string?, at: number }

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

return table.freeze(DeathCause)
