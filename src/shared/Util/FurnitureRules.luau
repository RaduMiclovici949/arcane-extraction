--!strict
-- 0.47 F housing: furniture ownership, Trophy Gallery displays and the
-- distinct greybox of every placeable piece. Pure: DecorService decides with
-- it, the decor desk / showroom show it, Lune tests pin it.
--
-- Owning a piece (what Util/Placement's `owned` means):
--   * 0.46 pieces and curated furniture from loot / special sources /
--     recipes: the permanent unlock "Furniture_<id>" (UnlockService; the
--     bag item becomes it at home)
--   * district-finale quest rewards: the quest is in Quests.Done (the reward
--     is the right to place it; no bag item, nothing to duplicate)
--   * architectural finishes: the regional chronicle quest is in Quests.Done
--   * the 6 special commission pieces (AcquisitionSources family Commission,
--     trigger = a district finale quest): that quest is in Quests.Done (the
--     bible commission is earned by the quest; the right to place it is the
--     reward, like the finale furniture)
--   * boss displays (Trophy Gallery): an instance of that item in your stash.
--     A placed display shows one ACTUAL owned UID; the item stays in the
--     stash (one item, never copied), so trading, selling or packing it takes
--     the display down (`assignDisplays` leaves it without a UID).

local Furniture = require(script.Parent.Parent.Config.Furniture)
local Sources = require(script.Parent.Parent.Config.AcquisitionSources)

local FurnitureRules = {}

export type StashItem = { uid: string, id: string }
export type Piece = { Id: string, Zone: string, X: number, Z: number, R: number }

local function questDone(data: any, questId: string): boolean
	local quests = data and data.Quests
	return quests ~= nil and quests.Done ~= nil and quests.Done[questId] ~= nil
end

-- The quest that earns this curated piece (nil = it is not quest-earned).
function FurnitureRules.questOf(id: string): string?
	local def = Furniture.Placeable[id]
	local row = def and def.row
	if not row then
		return nil
	end
	if row.source == "quest" or row.source == "chronicle" then
		return row.sourceId
	end
	if row.source == "special" then
		local source = Sources.ById[row.sourceId]
		if source and source.family == "Commission" and string.sub(source.trigger, 1, 10) == "GDE.Quest." then
			return source.trigger
		end
	end
	return nil
end

-- How many copies of `id` this player may place (0 = not owned). Unlock
-- based pieces allow Placement.MaxCopies; a display allows one per owned item.
function FurnitureRules.allowance(id: string, data: any, stash: { StashItem }?): number
	local def = Furniture.Placeable[id]
	if not def or not data then
		return 0
	end
	local row = def.row
	if def.display then
		local count = 0
		for _, item in (stash or {}) :: { StashItem } do
			if item.id == id then
				count += 1
			end
		end
		return math.min(count, Furniture.Placement.MaxCopies)
	end
	local unlocked = data.Unlocks ~= nil and data.Unlocks[`Furniture_{id}`] == true
	local quest = if row then FurnitureRules.questOf(id) else nil
	if not unlocked and quest and questDone(data, quest) then
		unlocked = true
	end
	return if unlocked then Furniture.Placement.MaxCopies else 0
end

function FurnitureRules.owned(id: string, data: any, stash: { StashItem }?): boolean
	return FurnitureRules.allowance(id, data, stash) > 0
end

-- Every placeable id this player owns, sorted (the snapshot's ownedFurniture).
function FurnitureRules.ownedList(data: any, stash: { StashItem }?): { string }
	local out: { string } = {}
	for id in Furniture.Placeable do
		if FurnitureRules.owned(id, data, stash) then
			table.insert(out, id)
		end
	end
	table.sort(out)
	return out
end

-- Placed displays -> the stash UID each one shows (index -> uid), and the
-- indices of displays with no owned item left (highest index first).
function FurnitureRules.assignDisplays(pieces: { Piece }, stash: { StashItem }): ({ [number]: string }, { number })
	local free: { [string]: { string } } = {}
	for _, item in stash do
		local def = Furniture.Placeable[item.id]
		if def and def.display then
			free[item.id] = free[item.id] or {}
			table.insert(free[item.id], item.uid)
		end
	end
	for _, list in free do
		table.sort(list)
	end
	local shown: { [number]: string } = {}
	local orphans: { number } = {}
	for index, piece in pieces do
		local def = Furniture.Placeable[piece.Id]
		if def and def.display then
			local list = free[piece.Id]
			local uid = list and table.remove(list, 1)
			if uid then
				shown[index] = uid
			else
				table.insert(orphans, 1, index)
			end
		end
	end
	return shown, orphans
end

-- Displays placed now (the Trophy Gallery count), optionally ignoring one index.
function FurnitureRules.galleryCount(pieces: { Piece }, ignore: number?): number
	local count = 0
	for index, piece in pieces do
		local def = Furniture.Placeable[piece.Id]
		if index ~= ignore and def and def.display then
			count += 1
		end
	end
	return count
end

---------------------------------------------------------------------------
-- Greybox (FA-0.47-08): a lean but distinct look per piece
---------------------------------------------------------------------------

export type Part = {
	name: string,
	shape: string, -- "Block" | "Cylinder" | "Ball" | "Wedge"
	size: Vector3,
	offset: Vector3, -- center, from the footprint center on the floor
	color: Color3,
	material: string, -- Enum.Material name
}

local function part(name: string, shape: string, size: Vector3, y: number, color: Color3, material: string): Part
	return { name = name, shape = shape, size = size, offset = Vector3.new(0, y, 0), color = color, material = material }
end

-- The parts of `id` (nil = unknown). 0.46 pieces keep their single block.
function FurnitureRules.greybox(id: string): { Part }?
	local def = Furniture.Placeable[id]
	if not def then
		return nil
	end
	local row = def.row
	local s = def.size
	if not row then
		return { part("Body", "Block", s, s.Y / 2, def.color, "Fabric") }
	end
	local c, a = row.color, row.accent
	local w, d, hgt = s.X, s.Z, s.Y
	local kind = row.kind
	if kind == "floor" then
		return {
			part("Body", "Block", s, hgt / 2, c, "Fabric"),
			part(
				"Inlay",
				"Block",
				Vector3.new(math.max(w - 1, 0.5), 0.05, math.max(d - 1, 0.5)),
				hgt + 0.025,
				a,
				"Fabric"
			),
		}
	elseif kind == "wall" then
		local panel = { part("Body", "Block", Vector3.new(w, hgt, 0.6), hgt / 2, c, "Wood") }
		panel[1].offset = Vector3.new(0, hgt / 2, -d / 2 + 0.3)
		local trim = part("Trim", "Block", Vector3.new(w, 0.4, 0.7), hgt - 0.2, a, "Metal")
		trim.offset = Vector3.new(0, hgt - 0.2, -d / 2 + 0.35)
		table.insert(panel, trim)
		return panel
	elseif kind == "lighting" then
		return {
			part("Body", "Cylinder", Vector3.new(hgt - 1.2, 0.5, 0.5), (hgt - 1.2) / 2, c, "Metal"),
			part("Glow", "Ball", Vector3.new(1.2, 1.2, 1.2), hgt - 0.6, a, "Neon"),
		}
	elseif kind == "display" then
		local top = math.min(w, d) * 0.6
		return {
			part("Body", "Block", Vector3.new(w, hgt - top, d), (hgt - top) / 2, c, "Marble"),
			part("Exhibit", "Ball", Vector3.new(top, top, top), hgt - top / 2, a, "Glass"),
		}
	elseif kind == "work" then
		return {
			part("Body", "Block", Vector3.new(w, 0.5, d), hgt - 0.25, c, "Wood"),
			part("Base", "Block", Vector3.new(w * 0.7, hgt - 0.5, d * 0.6), (hgt - 0.5) / 2, a, "Wood"),
		}
	elseif kind == "reading" then
		return {
			part("Body", "Block", Vector3.new(w, hgt, d * 0.7), hgt / 2, c, "Wood"),
			part("Books", "Block", Vector3.new(w * 0.8, hgt * 0.15, d * 0.75), hgt * 0.6, a, "Fabric"),
		}
	elseif kind == "seating" then
		local seat = part("Body", "Block", Vector3.new(w, 1.6, d), 0.8, c, "Fabric")
		local back =
			part("Back", "Wedge", Vector3.new(w, hgt - 1.6, math.min(d, 1)), 1.6 + (hgt - 1.6) / 2, a, "Fabric")
		back.offset = Vector3.new(0, back.offset.Y, -d / 2 + math.min(d, 1) / 2)
		return { seat, back }
	elseif kind == "garden" then
		return {
			part("Body", "Block", Vector3.new(w, 1.2, d), 0.6, c, "Slate"),
			part(
				"Foliage",
				"Ball",
				Vector3.new(math.min(w, d), hgt - 1.2, math.min(w, d)),
				1.2 + (hgt - 1.2) / 2,
				a,
				"Grass"
			),
		}
	elseif kind == "diorama" then
		return {
			part("Body", "Block", Vector3.new(w, 1.5, d), 0.75, c, "Marble"),
			part("Arena", "Cylinder", Vector3.new(0.4, w * 0.8, d * 0.8), 1.7, a, "Slate"),
			part("Glass", "Block", Vector3.new(w * 0.9, hgt - 1.5, d * 0.9), 1.5 + (hgt - 1.5) / 2, a, "Glass"),
		}
	elseif kind == "trophy" then
		return {
			part("Body", "Block", Vector3.new(w, 1.6, d), 0.8, c, "Marble"),
			part("Cup", "Cylinder", Vector3.new(hgt - 1.6, 0.9, 0.9), 1.6 + (hgt - 1.6) / 2, a, "Metal"),
		}
	end
	return { part("Body", "Block", s, hgt / 2, c, "SmoothPlastic") }
end

return FurnitureRules
