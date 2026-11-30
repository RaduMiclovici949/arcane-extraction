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
	kind: string, -- namespace: "map" | "quest" | "building" | "itemTheme"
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
}

local index: { [string]: { [string]: Entry } } = {}
for _, entry in entries do
	index[entry.kind] = index[entry.kind] or {}
	assert(not index[entry.kind][entry.legacy], `Duplicate crosswalk entry {entry.kind}:{entry.legacy}`)
	assert((entry.status == "bound") == (entry.target ~= nil), `{entry.kind}:{entry.legacy}: only bound has a target`)
	index[entry.kind][entry.legacy] = table.freeze(entry)
end

return table.freeze({
	Version = 2,
	Entries = table.freeze(entries),
	Index = index,
})
