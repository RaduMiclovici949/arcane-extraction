--!strict
-- 0.47 F housing: shared display text for the curated pieces (decor desk,
-- furnishing showroom) and the property rooms / Trophy Gallery rows. Display
-- only: what a piece is, where it comes from, what the rooms do.
-- 0.48 WP06 (Loot048; Shared/Util/MuseumRules): the gallery section also
-- says how much room is left (PX04-38), suggests the first display (PX04-31),
-- lists each display with its verified plaque, favorites first, by region
-- (PX04-33..35) and says where a display's item lives (PX04-53).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Furniture = require(Shared.Config.Furniture)
local Furniture047 = require(Shared.Config.Furniture047)
local Recipes047F = require(Shared.Config.Recipes047F)
local DisplayNames = require(Shared.Util.DisplayNames)
local Text = require(Shared.Util.Text)
local FurnitureRules = require(Shared.Util.FurnitureRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MuseumRules = require(Shared.Util.MuseumRules)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Ui)
local ItemUi = require(script.Parent.ItemUi)

local FurnitureView = {}

local stash: { any } = {}
Net.get("InventorySnapshot").OnClientEvent:Connect(function(snapshot: any)
	if type(snapshot) == "table" and type(snapshot.stash) == "table" then
		stash = snapshot.stash
	end
end)
local favorites: { [string]: boolean } = {}
Net.get("FavoriteSnapshot").OnClientEvent:Connect(function(snapshot: any)
	if type(snapshot) == "table" and type(snapshot.keys) == "table" then
		table.clear(favorites)
		for _, key in snapshot.keys do
			if type(key) == "string" then
				favorites[key] = true
			end
		end
	end
end)

-- 0.48 WP06 museum rows (owner's decor desk).
local function museumRows(list: Instance, nextOrder: () -> number, home: any, gallery: any)
	local note048 = function(text: string, color: Color3?)
		local label = Ui.label(list, text, UDim2.new(1, -8, 0, 22), nil, 13, color or Ui.Colors.Muted)
		label.LayoutOrder = nextOrder()
	end
	local open = false
	for _, room in (home.rooms or {}) :: { any } do
		if room.id == "GDE.Room.TrophyGallery" then
			open = room.open == true
		end
	end
	local cap = MuseumRules.capacity(gallery.count or 0, gallery.capacity or 0, open)
	note048(Text.format(cap.key, cap.args), Ui.Colors.Info)
	local first = MuseumRules.firstDisplay(stash, gallery.count or 0)
	if first and open then
		local def = Furniture.Placeable[first]
		note048(
			Text.format("Loot.Museum.FirstDisplay", { name = if def then def.displayName else first }),
			Ui.Colors.Gold
		)
	end
	local byUid: { [string]: any } = {}
	for _, item in stash do
		byUid[item.uid] = item
	end
	local ordered = MuseumRules.organize(gallery.shows or {}, byUid, "Region")
	local featured = MuseumRules.featured(ordered, favorites)
	local isFeatured: { [string]: boolean } = {}
	for _, show in featured do
		isFeatured[show.uid] = true
		note048(
			Text.format("Loot.Museum.Featured", { plaque = MuseumRules.plaque(byUid[show.uid], "Full") }),
			Ui.Colors.Gold
		)
	end
	for _, show in ordered do
		if not isFeatured[show.uid] then
			note048(MuseumRules.plaque(byUid[show.uid], "Full"))
		end
	end
	note048(Text.get(MuseumRules.destination(first or "")), Ui.Colors.Muted)
end

local function questTitle(id: string): string
	return DisplayNames.quest(id)
end

-- The home station a furniture recipe is made at (Config/Recipes047F).
local recipeStation: { [string]: string } = {}
for _, recipe in Recipes047F.List :: { any } do
	recipeStation[recipe.id] = recipe.where
end

-- Where a curated piece comes from (one line).
function FurnitureView.sourceText(row: Furniture047.Row): string
	if row.source == "loot" then
		local district = string.match(row.sourceId, "%.(%u%.D%d+)")
		return if district
			then Text.format("Language.Housing.SourceLoot", { district = DisplayNames.district(district) })
			else Text.get("Language.Housing.SourceLootAny")
	elseif row.source == "quest" then
		return Text.format("Ui.Housing.SourceQuest", { quest = questTitle(row.sourceId) })
	elseif row.source == "chronicle" then
		return Text.format("Ui.Housing.SourceChronicle", { quest = questTitle(row.sourceId) })
	elseif row.source == "craft" then
		local station = recipeStation[row.sourceId]
		return if station
			then Text.format("Language.Housing.SourceCraft", { station = station })
			else Text.get("Language.Housing.SourceCraftAny")
	elseif row.source == "display" then
		return Text.get("Ui.Housing.SourceDisplay")
	end
	local quest = FurnitureRules.questOf(row.id)
	if quest then
		return Text.format("Ui.Housing.SourceCommission", { quest = questTitle(quest) })
	end
	return Text.get("Language.Housing.SourceSpecial")
end

-- One-line description of a curated piece (showroom).
function FurnitureView.describe(id: string): string
	local def = Furniture.Placeable[id]
	local row = def and def.row
	if not def or not row then
		return DisplayNames.safe(id, "Thing")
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
	if gallery and FeatureFlags.isEnabled("Loot048") then
		note(
			list,
			nextOrder(),
			Text.format("Ui.Housing.Gallery", { count = gallery.count, capacity = gallery.capacity }),
			Ui.Colors.Info
		)
		museumRows(list, nextOrder, home, gallery)
	elseif gallery then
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
