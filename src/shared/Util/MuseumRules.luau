--!strict
-- 0.48 WP06 Trophy Gallery presentation (PX04-31..40; Bible §19 / §26).
-- Pure and shared. The 0.47 custody rule stands (Util/FurnitureRules): a
-- display SHOWS one actual owned item uid that stays in the stash, so a
-- display is never a second item and taking it down destroys nothing
-- (PX04-37). Everything here only reads that fact:
--   plaque(item, def, mode)       verified name, rarity, certificate, origin
--                                 (PX04-33); "NameOnly" = the owner's privacy
--                                 choice (PX04-40); an unidentified item keeps
--                                 its teaser (never its identity)
--   organize(shows, items, by)    order by Region / Rarity / Boss / Name (PX04-34)
--   featured(shows, favorites)    displays whose item is a favorite (PX04-35)
--   capacity(count, capacity, open) what is placed, what is left and what
--                                 opens more (PX04-38)
--   firstDisplay(stash, decor)    the first owned display-eligible item when
--                                 the gallery is still empty (PX04-31)
--   destination(id)               where an item goes when placed (PX04-53)
-- Visitors get the plaque string only (a model attribute): never the stash,
-- the uid list or anything else of the owner's inventory (PX04-36).

local Shared = script.Parent.Parent
local Furniture = require(Shared.Config.Furniture)
local Collections = require(Shared.Config.Collections047)
local Rarity = require(Shared.Config.Rarity)
local ItemRules = require(script.Parent.ItemRules)
local Identification = require(script.Parent.Identification)
local Provenance = require(script.Parent.Provenance)
local Text = require(script.Parent.Text)

local MuseumRules = {}

MuseumRules.Orders = table.freeze({ "Region", "Rarity", "Boss", "Name" })
MuseumRules.PlaqueModes = table.freeze({ "Full", "NameOnly" })

export type Show = { index: number, uid: string }

local function rowOf(id: string): any
	local def = Furniture.Placeable[id]
	return def and (def :: any).row
end

-- The plaque text a display shows (owner and visitors alike).
function MuseumRules.plaque(item: any, mode: string?): string
	if type(item) ~= "table" then
		return ""
	end
	local name = Identification.name(item)
	local rarity = ItemRules.rarityOf(item)
	local lines = { Text.format("Loot.Plaque.Name", { name = name, rarity = rarity }) }
	if mode ~= "NameOnly" and not Identification.isUnidentified(item) then
		local row = rowOf(item.id)
		if row and Collections.RegionNames[row.region] then
			table.insert(lines, Text.format("Loot.Plaque.Region", { region = Collections.RegionNames[row.region] }))
		end
		local pv = item.pv
		if type(pv) == "table" then
			table.insert(
				lines,
				Text.format("Loot.Plaque.Certificate", {
					number = pv.n or Provenance.number(item.uid or ""),
					finder = pv.o or "?",
					date = os.date("!%d %b %Y", pv.at or 0),
				})
			)
		end
	end
	return table.concat(lines, "\n")
end

local function sortKey(item: any, by: string): string | number
	local row = rowOf(item.id)
	if by == "Rarity" then
		return -(table.find(Rarity.Order, ItemRules.rarityOf(item) :: any) or 1)
	elseif by == "Region" then
		return if row then `{row.region}` else "~"
	elseif by == "Boss" then
		return if row then `{row.sourceId}` else "~"
	end
	return Identification.name(item)
end

-- Displays in the chosen order (presentation only; placement is unchanged).
function MuseumRules.organize(shows: { Show }, items: { [string]: any }, by: string): { Show }
	local out: { Show } = {}
	for _, show in shows do
		if items[show.uid] then
			table.insert(out, show)
		end
	end
	table.sort(out, function(a, b)
		local ka, kb = sortKey(items[a.uid], by), sortKey(items[b.uid], by)
		if ka ~= kb then
			if type(ka) == type(kb) then
				return (ka :: any) < (kb :: any)
			end
			return type(ka) == "number"
		end
		return a.index < b.index
	end)
	return out
end

function MuseumRules.featured(shows: { Show }, favorites: { [string]: boolean }): { Show }
	local out: { Show } = {}
	for _, show in shows do
		if favorites[show.uid] then
			table.insert(out, show)
		end
	end
	return out
end

export type Capacity = { key: string, args: { [string]: any } }
function MuseumRules.capacity(count: number, capacity: number, open: boolean): Capacity
	if not open then
		return { key = "Loot.Museum.Closed", args = { capacity = capacity } }
	end
	if count >= capacity then
		return { key = "Loot.Museum.Full", args = { count = count, capacity = capacity } }
	end
	return { key = "Loot.Museum.Space", args = { count = count, capacity = capacity, left = capacity - count } }
end

-- The first owned item that could be displayed, when nothing is displayed yet.
function MuseumRules.firstDisplay(stash: { any }, displayedCount: number): string?
	if displayedCount > 0 then
		return nil
	end
	local best: string? = nil
	for _, item in stash do
		local def = type(item) == "table" and Furniture.Placeable[item.id]
		if def and (def :: any).display and not Identification.isUnidentified(item) then
			if best == nil or item.id < best then
				best = item.id
			end
		end
	end
	return best
end

-- Where a placed thing lives (PX04-53): a display shows a stash item (it
-- stays in the stash); other furniture is a permanent unlock.
function MuseumRules.destination(id: string): string
	local def = Furniture.Placeable[id]
	if def and (def :: any).display then
		return "Loot.Museum.DestDisplay"
	end
	return "Loot.Museum.DestUnlock"
end

return table.freeze(MuseumRules)
