--!strict
-- Builds the NPC directory rows (DirectoryService -> DirectorySnapshot) from
-- the authored catalog: name, profession, where they work, work hours from
-- their schedule, and what they offer (AuthoredNpcServices roles, duties,
-- quest giving). Only public facts: confidential offers are never listed.

local Catalog = require(script.Parent.AuthoredCatalog)
local Roles = require(script.Parent.AuthoredNpcServices).Roles

local NpcDirectory = {}

local STATION_NAMES: { [string]: string } = {
	TravelNeighborhood = "travel home",
	LoreBook = "research",
	Workbench = "crafting",
	Shop = "shop",
	MapBoard = "expedition board",
	MarketDesk = "Exchange",
	HouseOffice = "property office",
	Library = "facilities",
	JournalDesk = "journal",
}

local siteNames: { [string]: string } = { TAVERN = "The Tavern" }
local regionNames: { [string]: string } = { T = "Tavern" }
for id, region in Catalog.Regions do
	regionNames[id] = region.name
	for _, district in region.districts do
		siteNames[district.id] = `{district.name} ({region.name})`
	end
end
for id, hood in Catalog.Neighborhoods do
	siteNames[id] = `{hood.name} (neighborhood)`
end

-- "HH:MM-HH:MM" spans of the rows whose activity is "work".
function NpcDirectory.hours(schedule: { { string } }): string
	local spans: { string } = {}
	for i, row in schedule do
		if row[2] == "work" then
			local nextRow = schedule[i + 1] or schedule[1]
			local last = spans[#spans]
			local start = row[1]
			if last and string.sub(last, -5) == start then
				spans[#spans] = string.sub(last, 1, -6) .. nextRow[1]
			else
				table.insert(spans, `{start}-{nextRow[1]}`)
			end
		end
	end
	return if #spans > 0 then table.concat(spans, ", ") else "no fixed hours"
end

function NpcDirectory.services(role: string, gives: boolean): { string }
	local out: { string } = {}
	if Roles.stations[role] then
		table.insert(out, STATION_NAMES[Roles.stations[role]] or Roles.stations[role])
	end
	if Roles.buyers[role] then
		table.insert(out, "buys valuables")
	end
	if Roles.smiths[role] then
		table.insert(out, "armor repair")
	end
	if Roles.healers[role] then
		table.insert(out, "curse cleansing")
	end
	if Roles.vendors[role] then
		table.insert(out, "sells " .. Roles.vendors[role])
	end
	if Roles.watch[role] then
		table.insert(out, "Watch standing")
	end
	if Roles.duties[role] then
		table.insert(out, string.lower(Roles.duties[role]))
	end
	if gives then
		table.insert(out, "quests")
	end
	return out
end

function NpcDirectory.rows(): { any }
	local givers: { [string]: boolean } = {}
	for _, quest in Catalog.Quests do
		if not quest.secret then
			givers[quest.giver] = true
		end
	end
	local rows = {}
	for id, npc in Catalog.Npcs do
		local regionKey = string.sub(id, 1, 1)
		table.insert(rows, {
			id = id,
			name = npc.name,
			role = npc.role,
			site = siteNames[npc.work] or npc.work,
			region = regionNames[regionKey] or regionKey,
			hours = NpcDirectory.hours(npc.schedule),
			services = NpcDirectory.services(npc.role, givers[id] == true),
		})
	end
	table.sort(rows, function(a, b)
		return a.name < b.name
	end)
	return rows
end

return table.freeze(NpcDirectory)
