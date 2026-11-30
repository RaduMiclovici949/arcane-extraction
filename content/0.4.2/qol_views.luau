--!strict
-- Presentation-only selectors for already authorized, read-only snapshots.
local Views = {}

export type Item = {
	uid: string,
	name: string,
	kind: string,
	rarityRank: number,
	tier: number,
	value: number,
	acquiredAt: number?,
	favorite: boolean?,
	locked: boolean?,
}
export type InventoryOptions = {
	query: string?,
	kind: string?,
	tier: number?,
	rarityRank: number?,
	favoritesOnly: boolean?,
	sort: ("name" | "rarityRank" | "tier" | "value" | "acquiredAt")?,
	descending: boolean?,
}

local function matches(query: string, label: string): boolean
	return string.find(string.lower(label), query, 1, true) ~= nil
end

local function normalize(query: string): string
	return string.lower((string.gsub(query, "^%s*(.-)%s*$", "%1")))
end

function Views.inventory(snapshot: { Item }, options: InventoryOptions): { Item }
	local query = normalize(options.query or "")
	local rows: { Item } = {}
	for _, item in snapshot do
		if
			(query == "" or matches(query, item.name) or matches(query, item.kind))
			and (options.kind == nil or item.kind == options.kind)
			and (options.tier == nil or item.tier == options.tier)
			and (options.rarityRank == nil or item.rarityRank == options.rarityRank)
			and (not options.favoritesOnly or item.favorite)
		then
			table.insert(rows, table.clone(item))
		end
	end
	local field = options.sort or "name"
	table.sort(rows, function(left, right)
		local a, b = left[field], right[field]
		if type(a) == "string" and type(b) == "string" then
			a, b = string.lower(a), string.lower(b)
		end
		if a == b then
			return left.uid < right.uid
		end
		if a == nil or b == nil then
			return b == nil
		end
		if type(a) == "number" and type(b) == "number" then
			return if options.descending then a > b else a < b
		elseif type(a) == "string" and type(b) == "string" then
			return if options.descending then a > b else a < b
		end
		error("Invalid inventory sort values")
	end)
	return rows
end

export type Destination = {
	id: string,
	label: string,
	kind: string,
}
export type Link = { id: string, label: string, available: boolean }
export type HudOptions = { compass: boolean, minimap: boolean, objectives: boolean }

function Views.directory(snapshot: { Destination }, query: string): { Destination }
	local rows: { Destination } = {}
	local needle = normalize(query)
	for _, destination in snapshot do
		if needle == "" or matches(needle, destination.label) or matches(needle, destination.kind) then
			table.insert(rows, table.clone(destination))
		end
	end
	return rows
end

function Views.menu(links: { Link }): { Link }
	local visible: { Link } = {}
	for _, link in links do
		if link.available then
			table.insert(visible, table.clone(link))
		end
	end
	return visible
end

function Views.hud(options: HudOptions): { string }
	local visible = { "combat" }
	for _, section in { "compass", "minimap", "objectives" } do
		if options[section] then
			table.insert(visible, section)
		end
	end
	return visible
end

export type Facility = {
	id: string,
	label: string,
	readyAt: number?,
	state: "idle" | "running" | "claimable",
}

function Views.facilities(snapshot: { Facility }, now: number)
	local rows = {}
	for _, facility in snapshot do
		table.insert(rows, {
			id = facility.id,
			label = facility.label,
			state = facility.state,
			remainingSeconds = if facility.readyAt then math.max(0, math.ceil(facility.readyAt - now)) else nil,
		})
	end
	return rows
end

return Views
