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

-- 0.46 M6.S1: gold price = ceil(30 % of the covered appraisal); appraisal of an
-- item = max(replacement price, instance valuation). One unused gold-bought
-- credit at a time; Robux band credits cover 200/650/2000/6000 gold
-- (credits worth 60/195/600/1800 g at 30 %).
SigilRules.GoldShare = 0.3
SigilRules.MaxCover = 6000
SigilRules.Bands = table.freeze({ 200, 650, 2000, 6000 })

type Bought = { Cover: number, Gold: boolean }

-- Appraised value of the items a player would bring (bound / free-kit items
-- are never covered and add nothing).
function SigilRules.appraise(
	items: { { id: string, bound: boolean? } },
	replacement: (any) -> number,
	valuation: (any) -> number
): number
	local total = 0
	for _, item in items do
		if not item.bound then
			local value = math.max(replacement(item), valuation(item))
			if value == value and value > 0 then
				total += value
			end
		end
	end
	return total
end

-- Coverage + gold price of a sigil bought now for an appraisal (price 0 =
-- nothing worth covering).
function SigilRules.goldQuote(appraisal: number): (number, number)
	local cover = math.min(math.max(0, math.floor(appraisal)), SigilRules.MaxCover)
	if cover <= 0 then
		return 0, 0
	end
	return cover, math.ceil(cover * SigilRules.GoldShare)
end

-- Coverage of the next credit to be consumed (oldest bought credit first,
-- else the default coverage of earned / pack credits).
function SigilRules.nextCover(bought: { Bought }, default: number): number
	local first = bought[1]
	return if first then first.Cover else default
end

function SigilRules.goldPending(bought: { Bought }): number
	local count = 0
	for _, entry in bought do
		if entry.Gold then
			count += 1
		end
	end
	return count
end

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
