--!strict
-- Run debrief XP split (0.46 WP16, RB.4). Pure. The result screen shows
-- where a run's XP came from: action XP earned during the expedition, the
-- extraction bonus, and Grimoire discoveries (first extraction of an item).
-- Totals are measured, not re-derived: `startTotal` at run start,
-- `endTotal` when the run ended (before its settlement), `settledTotal`
-- after it. Bonuses (Ascension, rested) are already inside the totals.

local Debrief = {}

export type Split = { action: number, extraction: number, discoveries: number, discoveryXp: number }

-- New Grimoire entries a settled extraction adds: distinct item ids not yet
-- Catalogued (0.46 M9.7: a Discovered entry is false and still counts).
function Debrief.discoveries(items: { { id: string } }, known: { [string]: any }): number
	local seen: { [string]: boolean } = {}
	local count = 0
	for _, item in items do
		if type(item) == "table" and type(item.id) == "string" and known[item.id] ~= true and not seen[item.id] then
			seen[item.id] = true
			count += 1
		end
	end
	return count
end

function Debrief.split(
	startTotal: number,
	endTotal: number,
	settledTotal: number,
	discoveries: number,
	xpPerDiscovery: number
): Split
	local action = math.max(0, endTotal - startTotal)
	local settled = math.max(0, settledTotal - endTotal)
	local discoveryXp = math.min(settled, discoveries * xpPerDiscovery)
	return {
		action = action,
		extraction = settled - discoveryXp,
		discoveries = discoveries,
		discoveryXp = discoveryXp,
	}
end

return table.freeze(Debrief)
