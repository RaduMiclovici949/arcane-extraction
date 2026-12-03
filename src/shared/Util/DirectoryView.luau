--!strict
-- Searchable NPC directory of the safe hubs (0.4.2 F-14 "Safe hubs have a
-- searchable NPC directory"; selector ported from the approved offline
-- qol_views.directory: trimmed, case-insensitive substring match). Pure:
-- the menu filters the server's DirectorySnapshot with it; Lune tests pin it.

local DirectoryView = {}

export type Row = {
	id: string,
	name: string,
	role: string,
	site: string,
	region: string,
	hours: string,
	services: { string },
}

local function normalize(query: string): string
	return string.lower((string.gsub(query, "^%s*(.-)%s*$", "%1")))
end

local function has(needle: string, text: string): boolean
	return string.find(string.lower(text), needle, 1, true) ~= nil
end

-- Rows whose name, profession, place, region or any service matches.
function DirectoryView.filter(rows: { Row }, query: string): { Row }
	local needle = normalize(query)
	local out: { Row } = {}
	for _, row in rows do
		local match = needle == ""
			or has(needle, row.name)
			or has(needle, row.role)
			or has(needle, row.site)
			or has(needle, row.region)
		if not match then
			for _, service in row.services do
				if has(needle, service) then
					match = true
					break
				end
			end
		end
		if match then
			table.insert(out, row)
		end
	end
	return out
end

return table.freeze(DirectoryView)
