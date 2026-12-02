--!strict
-- Stable-ID crosswalk (Update 0.3 WP1, shared contract v1 "binding").
-- Maps a legacy runtime id to its 0.3 identity. Read it through
-- Shared/Util/StableIds. Ids are case-sensitive and never derived from
-- display names; nothing is inferred from name similarity.
--
-- status:
--   "bound"      target verified against this source (proof says how)
--   "pending"    no verified target yet; anything needing it fails closed
--   "retired"    the feature is gone; the id stays valid in saves/history
--   "legacyOnly" items that still exist and sell, but are no longer obtainable
--
-- Every id not listed here is an unchanged 0.25 id (identity binding).
-- Bump Version on every change; add entries, never edit a bound one.

export type Status = "bound" | "pending" | "retired" | "legacyOnly"
export type Entry = {
	kind: string, -- namespace: "map" | "quest" | "building" | "itemTheme" | "socket"
	legacy: string,
	status: Status,
	target: string?, -- "bound" only
	proof: string, -- why (source + evidence), or why not yet
}

local entries: { Entry } = {
	{
		kind = "map",
		legacy = "Map1",
		status = "bound",
		target = "H",
		proof = "Config/Maps Map1 = Hollowmere Village (layout Hollowmere); MASTER_DESIGN tier-1 region Hollowmere",
	},
	{
		kind = "map",
		legacy = "Map2",
		status = "pending",
		proof = "Duskward Town: 0.2 placeholder, no place, layout or content; not Silverport by name",
	},
	{
		kind = "map",
		legacy = "Map3",
		status = "pending",
		proof = "The Gilded Spires: 0.2 placeholder, no place, layout or content; no region match",
	},
	{
		kind = "map",
		legacy = "Silverport",
		status = "bound",
		target = "S",
		proof = "Authored runtime map with a separate stable ID",
	},
	{
		kind = "map",
		legacy = "Moonspire",
		status = "bound",
		target = "M",
		proof = "Authored runtime map with a separate stable ID",
	},
	{
		kind = "map",
		legacy = "AstralDominion",
		status = "bound",
		target = "A",
		proof = "Authored runtime map with a separate stable ID",
	},
	{
		kind = "quest",
		legacy = "FishingForDinner",
		status = "retired",
		proof = "FINAL_DECISIONS: fishing removed; flag RetireFishing",
	},
	{
		kind = "building",
		legacy = "FishingPond",
		status = "retired",
		proof = "FINAL_DECISIONS: fishing removed; built ponds stay in saves",
	},
	{
		kind = "itemTheme",
		legacy = "Fish",
		status = "legacyOnly",
		proof = "Fish items keep their value and sell; no longer caught (RetireFishing)",
	},
	-- Hollowmere reserved catalog sockets (0.4.2 regions.json `reuseBaseline`),
	-- bound to the retained legacy containers. Founder authorization 2026-12-02
	-- (UPDATE_0.45 "Hollowmere aliases"): new canonical mapping, historical
	-- equivalence not required. Rule: district theme group, then catalog access
	-- order (public < permit < guarded < restricted) paired with container
	-- sensitivity. The legacy container keeps its id, loot table, building
	-- permissions and position; the alias is an extra identity only.
	{
		kind = "socket",
		legacy = "H.LegacySocket.059",
		status = "bound",
		target = "H.C1.1",
		proof = "0.45 canonical alias: Market Street (public) -> Bakery MarketCounter",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.060",
		status = "bound",
		target = "H.C1.2",
		proof = "0.45 canonical alias: Market Street (public) -> Bakery Cupboard",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.061",
		status = "bound",
		target = "H.C1.3",
		proof = "0.45 canonical alias: Market Street (public) -> Bakery GrainSack",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.069",
		status = "bound",
		target = "H.C1.4",
		proof = "0.45 canonical alias: Market Street (permit or public commission) -> Apothecary ApothecaryShelf",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.070",
		status = "bound",
		target = "H.C1.5",
		proof = "0.45 canonical alias: Market Street (permit or public commission) -> Apothecary ApothecaryShelf",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.071",
		status = "bound",
		target = "H.C1.6",
		proof = "0.45 canonical alias: Market Street (permit or public commission) -> Apothecary ApothecaryShelf",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.073",
		status = "bound",
		target = "H.C1.7",
		proof = "0.45 canonical alias: Market Street (permit or public commission) -> Blacksmith BlacksmithRack",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.074",
		status = "bound",
		target = "H.C1.8",
		proof = "0.45 canonical alias: Market Street (permit or public commission) -> Blacksmith BlacksmithRack",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.075",
		status = "bound",
		target = "H.C1.9",
		proof = "0.45 canonical alias: Market Street (guarded) -> Blacksmith BlacksmithRack",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.065",
		status = "bound",
		target = "H.C1.10",
		proof = "0.45 canonical alias: Market Street (guarded) -> Jeweler Lockbox",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.066",
		status = "bound",
		target = "H.C1.11",
		proof = "0.45 canonical alias: Market Street (guarded) -> Jeweler Lockbox",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.067",
		status = "bound",
		target = "H.C1.12",
		proof = "0.45 canonical alias: Market Street (guarded) -> Jeweler Lockbox",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.036",
		status = "bound",
		target = "H.C2.1",
		proof = "0.45 canonical alias: Town Hall (public) -> Mayor's House Wardrobe",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.037",
		status = "bound",
		target = "H.C2.2",
		proof = "0.45 canonical alias: Town Hall (public) -> Mayor's House HouseChest",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.038",
		status = "bound",
		target = "H.C2.3",
		proof = "0.45 canonical alias: Town Hall (public) -> Mayor's House HouseChest",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.039",
		status = "bound",
		target = "H.C2.4",
		proof = "0.45 canonical alias: Town Hall (permit or public commission) -> Mayor's House MayorsDesk",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.013",
		status = "bound",
		target = "H.C3.1",
		proof = "0.45 canonical alias: Barley Fields (public) -> Farmhouse 1 Cupboard",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.014",
		status = "bound",
		target = "H.C3.2",
		proof = "0.45 canonical alias: Barley Fields (public) -> Farmhouse 1 Wardrobe",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.015",
		status = "bound",
		target = "H.C3.3",
		proof = "0.45 canonical alias: Barley Fields (public) -> Farmhouse 1 HouseChest",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.016",
		status = "bound",
		target = "H.C3.4",
		proof = "0.45 canonical alias: Barley Fields (permit or public commission) -> Barn 1 SupplyCrate",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.017",
		status = "bound",
		target = "H.C3.5",
		proof = "0.45 canonical alias: Barley Fields (permit or public commission) -> Barn 1 SupplyCrate",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.018",
		status = "bound",
		target = "H.C3.6",
		proof = "0.45 canonical alias: Barley Fields (permit or public commission) -> Farmhouse 2 Cupboard",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.019",
		status = "bound",
		target = "H.C3.7",
		proof = "0.45 canonical alias: Barley Fields (permit or public commission) -> Farmhouse 2 Wardrobe",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.020",
		status = "bound",
		target = "H.C3.8",
		proof = "0.45 canonical alias: Barley Fields (permit or public commission) -> Farmhouse 2 HouseChest",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.021",
		status = "bound",
		target = "H.C3.9",
		proof = "0.45 canonical alias: Barley Fields (guarded) -> Barn 2 SupplyCrate",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.022",
		status = "bound",
		target = "H.C3.10",
		proof = "0.45 canonical alias: Barley Fields (guarded) -> Barn 2 SupplyCrate",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.023",
		status = "bound",
		target = "H.C3.11",
		proof = "0.45 canonical alias: Barley Fields (guarded) -> Farmhouse 3 Cupboard",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.024",
		status = "bound",
		target = "H.C3.12",
		proof = "0.45 canonical alias: Barley Fields (guarded) -> Farmhouse 3 Wardrobe",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.025",
		status = "bound",
		target = "H.C3.13",
		proof = "0.45 canonical alias: Barley Fields (guarded) -> Farmhouse 3 HouseChest",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.026",
		status = "bound",
		target = "H.C3.14",
		proof = "0.45 canonical alias: Barley Fields (guarded) -> Barn 3 SupplyCrate",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.056",
		status = "bound",
		target = "H.C4.1",
		proof = "0.45 canonical alias: Reed Windmill (public) -> Old Mill GrainSack",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.057",
		status = "bound",
		target = "H.C4.2",
		proof = "0.45 canonical alias: Reed Windmill (public) -> Old Mill GrainSack",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.058",
		status = "bound",
		target = "H.C4.3",
		proof = "0.45 canonical alias: Reed Windmill (public) -> Mill Basement SmugglersLockbox",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.028",
		status = "bound",
		target = "H.C6.1",
		proof = "0.45 canonical alias: Lantern Inn (public) -> Inn Room 1 Wardrobe",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.029",
		status = "bound",
		target = "H.C6.2",
		proof = "0.45 canonical alias: Lantern Inn (public) -> Inn Room 1 HouseChest",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.030",
		status = "bound",
		target = "H.C6.3",
		proof = "0.45 canonical alias: Lantern Inn (public) -> Inn Room 2 Wardrobe",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.031",
		status = "bound",
		target = "H.C6.4",
		proof = "0.45 canonical alias: Lantern Inn (permit or public commission) -> Inn Room 2 HouseChest",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.032",
		status = "bound",
		target = "H.C6.5",
		proof = "0.45 canonical alias: Lantern Inn (permit or public commission) -> Inn Room 3 Wardrobe",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.033",
		status = "bound",
		target = "H.C6.6",
		proof = "0.45 canonical alias: Lantern Inn (permit or public commission) -> Inn Room 3 HouseChest",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.034",
		status = "bound",
		target = "H.C6.7",
		proof = "0.45 canonical alias: Lantern Inn (permit or public commission) -> Inn Room 4 Wardrobe",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.035",
		status = "bound",
		target = "H.C6.8",
		proof = "0.45 canonical alias: Lantern Inn (permit or public commission) -> Inn Room 4 HouseChest",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.047",
		status = "bound",
		target = "H.C7.1",
		proof = "0.45 canonical alias: Oswin Chapel (public) -> Chapel OfferingBox",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.048",
		status = "bound",
		target = "H.C7.2",
		proof = "0.45 canonical alias: Oswin Chapel (public) -> Chapel OfferingBox",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.049",
		status = "bound",
		target = "H.C7.3",
		proof = "0.45 canonical alias: Oswin Chapel (public) -> Chapel ChapelReliquary",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.050",
		status = "bound",
		target = "H.C7.4",
		proof = "0.45 canonical alias: Oswin Chapel (permit or public commission) -> The Crypt Sarcophagus",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.051",
		status = "bound",
		target = "H.C7.5",
		proof = "0.45 canonical alias: Oswin Chapel (permit or public commission) -> The Crypt Sarcophagus",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.107",
		status = "bound",
		target = "H.C9.1",
		proof = "0.45 canonical alias: Bramblewood (public) -> Witch's Hut WitchShelf",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.095",
		status = "bound",
		target = "H.C10.1",
		proof = "0.45 canonical alias: Blackstone Manor (public) -> Lord's Manor Wardrobe",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.096",
		status = "bound",
		target = "H.C10.2",
		proof = "0.45 canonical alias: Blackstone Manor (public) -> Lord's Manor Wardrobe",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.097",
		status = "bound",
		target = "H.C10.3",
		proof = "0.45 canonical alias: Blackstone Manor (public) -> Lord's Manor HouseChest",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.099",
		status = "bound",
		target = "H.C10.4",
		proof = "0.45 canonical alias: Blackstone Manor (permit or public commission) -> Lord's Manor ManorGallery",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.100",
		status = "bound",
		target = "H.C10.5",
		proof = "0.45 canonical alias: Blackstone Manor (permit or public commission) -> Lord's Manor ManorGallery",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.101",
		status = "bound",
		target = "H.C10.6",
		proof = "0.45 canonical alias: Blackstone Manor (permit or public commission) -> Lord's Manor ManorGallery",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.098",
		status = "bound",
		target = "H.C10.7",
		proof = "0.45 canonical alias: Blackstone Manor (permit or public commission) -> Lord's Manor HouseChest",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.102",
		status = "bound",
		target = "H.C10.8",
		proof = "0.45 canonical alias: Blackstone Manor (permit or public commission) -> Lord's Manor Bookshelf",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.093",
		status = "bound",
		target = "H.C10.9",
		proof = "0.45 canonical alias: Blackstone Manor (restricted) -> Lord's Manor ManorStudy",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.094",
		status = "bound",
		target = "H.C10.10",
		proof = "0.45 canonical alias: Blackstone Manor (restricted) -> Lord's Manor ManorStudy",
	},
	{
		kind = "socket",
		legacy = "H.LegacySocket.103",
		status = "bound",
		target = "H.C10.11",
		proof = "0.45 canonical alias: Blackstone Manor (restricted) -> Lord's Manor Bookshelf",
	},
}

local index: { [string]: { [string]: Entry } } = {}
for _, entry in entries do
	index[entry.kind] = index[entry.kind] or {}
	assert(not index[entry.kind][entry.legacy], `Duplicate crosswalk entry {entry.kind}:{entry.legacy}`)
	assert((entry.status == "bound") == (entry.target ~= nil), `{entry.kind}:{entry.legacy}: only bound has a target`)
	index[entry.kind][entry.legacy] = table.freeze(entry)
end

-- Reverse index for bound sockets: catalog alias -> legacy socket id (one-to-one).
local socketByAlias: { [string]: string } = {}
for _, entry in entries do
	if entry.kind == "socket" and entry.status == "bound" then
		local target = entry.target :: string
		assert(not socketByAlias[target], `Socket alias {target} is bound twice`)
		socketByAlias[target] = entry.legacy
	end
end

return table.freeze({
	Version = 3,
	Entries = table.freeze(entries),
	Index = index,
	SocketByAlias = table.freeze(socketByAlias),
})
