--!strict
-- 0.48 WP06 collection log presentation (PX04-21..30, PX02-52; Bible §19).
-- Pure and shared: CollectionView draws it from the server's
-- CollectionSnapshot (RegionalCollectionService, 0.47 G rules unchanged:
-- Shared/Util/CollectionRules decides what counts).
--   active(snapshot)        ACTIVE collections only (PX04-21 revised): not
--                           blocked (fishing, FA-0.47-09) and with at least one
--                           live entry. No empty teaser panels, no familiar or
--                           sanctuary collections (none exist).
--   entry(entryId, state, region)  discovery vs ownership (PX04-22) and the
--                           spoiler-safe unknown (PX04-25): an unrecorded
--                           entry shows its kind and a regional clue, never its
--                           name; a not-yet-live entry is not listed at all
--   clue(entryId, region)   legitimate, region-level hint only (PX04-26)
--   nextMilestone(...)      the next approved milestone (PX04-24)
--   guideRows()             one Adventure Guide row per collection, so a pin
--                           ("Activity:<key>") follows it (PX04-27); a row is
--                           only ever eligible while the player pinned it
-- Copy is neutral: no deadlines, no "you are missing out" (PX04-30 / 59).

local Shared = script.Parent.Parent
local Collections = require(Shared.Config.Collections047)
local CollectionRules = require(script.Parent.CollectionRules)

local CollectionLog = {}

export type View = {
	recorded: number?,
	live: number?,
	authored: number?,
	pct: number?,
	paid: { number }?,
	states: { number }?,
}

export type Active = { collection: Collections.Collection, view: View, index: number }

-- The collections to show: not blocked, at least one live entry.
function CollectionLog.active(snapshot: any): { Active }
	local out: { Active } = {}
	local views = if type(snapshot) == "table" and type(snapshot.collections) == "table"
		then snapshot.collections
		else {}
	for index, collection in Collections.Collections do
		local view = views[index] or {}
		if not collection.blocked and (view.live or 0) > 0 then
			table.insert(out, { collection = collection, view = view, index = index })
		end
	end
	return out
end

-- How many recorded entries the player also holds right now (state 3).
function CollectionLog.heldCount(view: View): number
	local n = 0
	local states: { number } = view.states or {}
	for _, state in states do
		if state == 3 then
			n += 1
		end
	end
	return n
end

local KIND_CLUE: { [string]: string } = {
	item = "Loot.Collections.ClueItem",
	furniture = "Loot.Collections.ClueFurniture",
	secret = "Loot.Collections.ClueSecret",
	bestiary = "Loot.Collections.ClueBestiary",
}

-- A region-level hint for an unrecorded entry (never a site or a name).
function CollectionLog.clue(entryId: string, region: string): { key: string, args: { [string]: any } }
	local kind = CollectionRules.kindOf(entryId)
	return {
		key = (if kind then KIND_CLUE[kind] else nil) or "Loot.Collections.ClueItem",
		args = { region = Collections.RegionNames[region] or region },
	}
end

export type EntryLine = { key: string, args: { [string]: any } }

-- One entry line, or nil when it must not be listed (not live yet).
--   state: 0 not live, 1 live + unrecorded, 2 recorded, 3 recorded + held now
function CollectionLog.entry(entryId: string, state: number, region: string): EntryLine?
	if state == 0 then
		return nil
	elseif state == 1 then
		return CollectionLog.clue(entryId, region) -- kind + region only, never the name
	elseif state == 3 then
		return { key = "Loot.Collections.Held", args = { name = CollectionRules.entryName(entryId) } }
	end
	return { key = "Loot.Collections.Recorded", args = { name = CollectionRules.entryName(entryId) } }
end

-- The next milestone not yet earned (nil = all earned).
function CollectionLog.nextMilestone(collection: Collections.Collection, view: View): Collections.Milestone?
	for _, milestone in collection.milestones do
		if not table.find(view.paid or {}, milestone.pct) then
			return milestone
		end
	end
	return nil
end

-- "GDE.Collection.H.Relics" -> "Collection048.H.Relics" (a guide row key).
function CollectionLog.guideKey(collectionId: string): string
	local suffix = string.match(collectionId, "^GDE%.Collection%.(.+)$") or collectionId
	return `Collection048.{suffix}`
end

-- The fact a guide row waits for (set only while pinned and incomplete).
function CollectionLog.pinFact(collectionId: string): string
	return `loot.pin.{CollectionLog.guideKey(collectionId)}`
end

-- One guide row per non-blocked collection (registered by CollectionGuideService).
function CollectionLog.guideRows(): { any }
	local rows = {}
	for _, collection in Collections.Collections do
		if not collection.blocked then
			table.insert(rows, {
				key = CollectionLog.guideKey(collection.id),
				category = "Collection",
				tags = { "Collection" },
				source = `Config/Collections047 {collection.id} + RegionalCollectionService`,
				flags = { "Collections047", "Loot048" },
				places = { "Tavern", "Neighborhood" },
				when = { { fact = CollectionLog.pinFact(collection.id), truthy = true } },
				at = { { place = "Any", kind = "Menu", id = "Grimoire" } },
				duration = nil,
				risk = "Guarded",
				reward = "Recognition",
				requires = {},
				squad = "Either",
				action = "Open",
				base = 0,
			})
		end
	end
	return rows
end

return table.freeze(CollectionLog)
