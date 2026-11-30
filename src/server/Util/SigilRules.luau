--!strict
-- Restoration Sigil rules (Update 0.3 WP3, A11). Pure, unit-tested.
--
-- A sigil is armed by hand before entry. At run start the server snapshots
-- the items the player brought (verified pre-entry ownership). Settlement
-- consumes one credit whatever the outcome. On death, it restores only items
-- that are BOTH in the snapshot AND in the death's lost list (so nothing
-- dropped, traded, consumed or found in the run comes back), never bound /
-- free-kit items, most valuable first, until the coverage is used up.

local SigilRules = {}

export type Item = { uid: string, id: string, bound: boolean? }

-- Items to restore. valueOf(item) -> gold value (0 = worthless, skipped).
function SigilRules.restorable(
	snapshot: { Item },
	lost: { { uid: string? } },
	coverage: number,
	valueOf: (Item) -> number
): { Item }
	local lostUids: { [string]: boolean } = {}
	for _, item in lost do
		if item.uid then
			lostUids[item.uid] = true
		end
	end
	local candidates: { { item: Item, value: number } } = {}
	local seen: { [string]: boolean } = {}
	for _, item in snapshot do
		if lostUids[item.uid] and not item.bound and not seen[item.uid] then
			seen[item.uid] = true
			local value = valueOf(item)
			if value == value and value > 0 then
				table.insert(candidates, { item = item, value = value })
			end
		end
	end
	-- most valuable first; ties by uid so the result never depends on order
	table.sort(candidates, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.item.uid < b.item.uid
	end)
	local result: { Item } = {}
	local left = coverage
	for _, candidate in candidates do
		if candidate.value <= left then
			table.insert(result, candidate.item)
			left -= candidate.value
		end
	end
	return result
end

return SigilRules
