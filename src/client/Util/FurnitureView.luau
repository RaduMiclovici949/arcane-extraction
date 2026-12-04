--!strict
-- 0.47 F housing: shared display text for the curated pieces (decor desk,
-- furnishing showroom) and the property rooms / Trophy Gallery rows. Display
-- only: what a piece is, where it comes from, what the rooms do.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Furniture = require(Shared.Config.Furniture)
local Furniture047 = require(Shared.Config.Furniture047)
local Quests047 = require(Shared.Config.Quests047)
local Text = require(Shared.Util.Text)
local FurnitureRules = require(Shared.Util.FurnitureRules)
local Ui = require(script.Parent.Ui)
local ItemUi = require(script.Parent.ItemUi)

local FurnitureView = {}

local function questTitle(id: string): string
	local quest = Quests047.ById[id]
	return if quest then quest.title else id
end

-- Where a curated piece comes from (one line).
function FurnitureView.sourceText(row: Furniture047.Row): string
	if row.source == "loot" then
		return Text.format("Ui.Housing.SourceLoot", { pool = row.sourceId })
	elseif row.source == "quest" then
		return Text.format("Ui.Housing.SourceQuest", { quest = questTitle(row.sourceId) })
	elseif row.source == "chronicle" then
		return Text.format("Ui.Housing.SourceChronicle", { quest = questTitle(row.sourceId) })
	elseif row.source == "craft" then
		return Text.format("Ui.Housing.SourceCraft", { recipe = row.sourceId })
	elseif row.source == "display" then
		return Text.get("Ui.Housing.SourceDisplay")
	end
	local quest = FurnitureRules.questOf(row.id)
	if quest then
		return Text.format("Ui.Housing.SourceCommission", { quest = questTitle(quest) })
	end
	return Text.format("Ui.Housing.SourceSpecial", { source = row.sourceId })
end

-- One-line description of a curated piece (showroom).
function FurnitureView.describe(id: string): string
	local def = Furniture.Placeable[id]
	local row = def and def.row
	if not def or not row then
		return id
	end
	return Text.format("Ui.Housing.PieceLine", {
		name = def.displayName,
		kind = row.kind,
		w = row.cells[1],
		d = row.cells[2],
		source = FurnitureView.sourceText(row),
	})
end

local function note(list: Instance, order: number, text: string, color: Color3?)
	local label = Ui.label(list, text, UDim2.new(1, -8, 0, 22), nil, 13, color or Ui.Colors.Gold)
	label.LayoutOrder = order
end

-- The property rooms and the Trophy Gallery (decor desk section).
function FurnitureView.roomRows(list: Instance, nextOrder: () -> number, home: any)
	-- 0.47 H release: no rooms in the snapshot (Housing047 off) = no rooms / gallery panel
	if #((home.rooms or {}) :: { any }) == 0 then
		return
	end
	note(list, nextOrder(), Text.get("Ui.Housing.Rooms"))
	for _, room in (home.rooms or {}) :: { any } do
		local state = if room.open
			then Text.format("Ui.Housing.RoomOpen", { capacity = room.capacity, max = room.maxCapacity })
			else Text.format("Ui.Housing.RoomClosed", { tier = room.minHouseTier })
		ItemUi.row(
			list,
			nextOrder(),
			Text.format("Ui.Housing.RoomLine", { name = room.name, state = state, rule = room.rule }),
			if room.open then Ui.Colors.Gold else Ui.Colors.Muted,
			{},
			0
		)
	end
	local gallery = home.decor and home.decor.gallery
	if gallery then
		note(
			list,
			nextOrder(),
			Text.format("Ui.Housing.Gallery", { count = gallery.count, capacity = gallery.capacity }),
			Ui.Colors.Info
		)
		for _, show in (gallery.shows or {}) :: { any } do
			local piece = home.decor.decor[show.index]
			local def = piece and Furniture.Placeable[piece.Id]
			if def then
				note(
					list,
					nextOrder(),
					Text.format("Ui.Housing.GalleryLine", { name = def.displayName, uid = string.sub(show.uid, 1, 8) }),
					Ui.Colors.Muted
				)
			end
		end
	end
end

return FurnitureView
