--!strict
-- 0.46 WP16 GC.B.18: the hub bounty board (Tavern / Watch station). Pure,
-- unit-tested. Each map server posts its district rows (WantedService:Board)
-- as one entry; the hub merges every fresh entry into region + district +
-- count + highest level. Entries come from other servers, so every field is
-- checked and anything that is not a known region / district is dropped:
-- the board can never carry a player name or a position.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Regions = require(ReplicatedStorage.Shared.Config.Regions)

export type BoardRow = { district: string, count: number, level: number }
export type Entry = { r: string, at: number, rows: { { d: string, c: number, l: number } } }
export type HubRow = { region: string, district: string, count: number, level: number }

local HubBounties = {}

-- [DEFAULT] (0.46 autonomous design)
HubBounties.MaxAge = 90 -- seconds: an entry older than this is stale
HubBounties.MaxLevel = 5
HubBounties.MaxCount = 100
HubBounties.MaxRows = 40
HubBounties.Districts = table.freeze({ NorthWest = true, NorthEast = true, SouthWest = true, SouthEast = true })

local regionNames: { [string]: boolean } = {}
for _, region in Regions.List do
	regionNames[region.displayName] = true
end

local function wholeIn(value: any, low: number, high: number): number?
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	local n = math.floor(value)
	return if n >= low and n <= high then n else nil
end

-- This server's rows as one postable entry (nil if there is nothing to post).
function HubBounties.encode(region: string, rows: { BoardRow }, now: number): Entry?
	if not regionNames[region] then
		return nil
	end
	local out = {}
	for _, row in rows do
		local count = wholeIn(row.count, 1, HubBounties.MaxCount)
		local level = wholeIn(row.level, 1, HubBounties.MaxLevel)
		if HubBounties.Districts[row.district] and count and level then
			table.insert(out, { d = row.district, c = count, l = level })
		end
	end
	if #out == 0 then
		return nil
	end
	return { r = region, at = now, rows = out }
end

-- Every fresh, valid entry merged by region + district: counts add up, the
-- highest level wins. Most dangerous first.
function HubBounties.aggregate(entries: { any }, now: number): { HubRow }
	local merged: { [string]: HubRow } = {}
	for _, entry in entries do
		if
			type(entry) == "table"
			and type(entry.r) == "string"
			and regionNames[entry.r]
			and type(entry.at) == "number"
			and now - entry.at <= HubBounties.MaxAge
			and now - entry.at >= -5
			and type(entry.rows) == "table"
		then
			for _, row in entry.rows do
				local count = if type(row) == "table" then wholeIn(row.c, 1, HubBounties.MaxCount) else nil
				local level = if type(row) == "table" then wholeIn(row.l, 1, HubBounties.MaxLevel) else nil
				local district = if type(row) == "table" then row.d else nil
				if count and level and type(district) == "string" and HubBounties.Districts[district] then
					local key = `{entry.r}|{district}`
					local hub: HubRow = merged[key] or { region = entry.r, district = district, count = 0, level = 0 }
					merged[key] = hub
					hub.count = math.min(hub.count + count, HubBounties.MaxCount)
					hub.level = math.max(hub.level, level)
				end
			end
		end
	end
	local list: { HubRow } = {}
	for _, row in merged do
		table.insert(list, row)
	end
	table.sort(list, function(a, b)
		if a.level ~= b.level then
			return a.level > b.level
		elseif a.count ~= b.count then
			return a.count > b.count
		elseif a.region ~= b.region then
			return a.region < b.region
		end
		return a.district < b.district
	end)
	while #list > HubBounties.MaxRows do
		table.remove(list)
	end
	return list
end

return HubBounties
