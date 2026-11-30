--!strict
-- The committed JSON is the server's catalog. Rojo imports it directly.
local source = script.Parent.Parent.Catalog
local requireCatalog: (ModuleScript) -> any = require

local function read(name: string): any
	local module = source:FindFirstChild(name)
	assert(module and module:IsA("ModuleScript"), "Missing authored catalog: " .. name)
	return requireCatalog(module)
end

local function index(rows: { any }): { [string]: any }
	local result: { [string]: any } = {}
	for _, row in rows do
		assert(type(row.id) == "string" and result[row.id] == nil, "Invalid or duplicate authored ID")
		result[row.id] = row
	end
	return table.freeze(result)
end

local anchors = read("anchors") :: { any }
local bySite: { [string]: { any } } = {}
for _, anchor in anchors do
	local rows = bySite[anchor.site] or {}
	bySite[anchor.site] = rows
	table.insert(rows, anchor)
end
for _, rows in bySite do
	table.sort(rows, function(a, b)
		return a.id < b.id
	end)
	table.freeze(rows)
end

local neighborhoods = index(read("neighborhoods"))
local neighborhoodIds: { [string]: string } = {}
for id, hub in neighborhoods do
	assert(neighborhoodIds[hub.name] == nil, "Duplicate neighborhood name")
	neighborhoodIds[hub.name] = id
end

local providers = index(read("service_providers"))
local providersByAnchor: { [string]: any } = {}
for _, provider in providers do
	assert(providersByAnchor[provider.anchorId] == nil, "Duplicate intake anchor")
	providersByAnchor[provider.anchorId] = provider
end

return table.freeze({
	Regions = index(read("regions")),
	Neighborhoods = neighborhoods,
	NeighborhoodIdsByPropertyName = table.freeze(neighborhoodIds),
	Anchors = index(anchors),
	AnchorsBySite = table.freeze(bySite),
	Npcs = index(read("npcs")),
	Providers = providers,
	ProvidersByAnchor = table.freeze(providersByAnchor),
	Items = index(requireCatalog(game:GetService("ReplicatedStorage").Shared.RegionalItems)),
	Enemies = index(read("enemies")),
	Bosses = index(read("bosses")),
	Quests = index(read("quests")),
	QuestEncounters = index(read("quest_encounters")),
	Events = index(read("events")),
	Secrets = index(read("secrets")),
	Historical = read("historical_migration"),
})
