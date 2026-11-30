--!strict
-- Resolve journal labels server-side. Clients receive only discovered titles.
local Catalog = require(script.Parent.AuthoredCatalog)
local items: { [string]: string } = {}
local secrets: { [string]: string } = {}
local sites: { [string]: string } = {}

for id, item in Catalog.Items do
	items[id] = item.name
end
for id, secret in Catalog.Secrets do
	secrets[id] = secret.name
end
for _, region in Catalog.Regions do
	for _, district in region.districts do
		sites[district.id] = district.name
	end
end
for id, hub in Catalog.Neighborhoods do
	sites[id] = hub.name
end

return table.freeze({
	Items = table.freeze(items),
	Secrets = table.freeze(secrets),
	Sites = table.freeze(sites),
})
