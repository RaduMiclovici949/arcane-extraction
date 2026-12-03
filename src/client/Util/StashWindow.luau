--!strict
-- The stash window (stash, equipped gear, bag for the next run), shared by
-- every lobby that has a "Stash" station. Display + intent only.
-- 0.46: filter by kind / favorites (FD42.26.c), favorite and lock marks
-- (RequestItemMark; a locked item can't be sold, salvaged or traded,
-- FD42.26.d/e) and an inspection strip: recipes that use the item, quests
-- that ask for it (FD42.28.a/b), marks and sell value, and its Grimoire
-- chapter + discovery status (FD42.28.c, Util/GrimoireState).
-- 0.46 WP16 inventory: sort by type / newest too (QOL.1, stable ties),
-- items new this session marked "NEW" (QOL.3), "All storage" (bulk move /
-- salvage, View All Storage: BulkController), "Undo" for the last
-- equipment change (QOL.18) and "Compare" = the server's stats after
-- equipping, confirmed before replacing (M5.E4, FD42.29, QOL.15).
-- 0.46 WP11 QOL.13: inspection shows the recipes that make and use the item
-- and, for tracked recipes that need it, how many of each ingredient you
-- have (Shared/Util/RecipeIndex; tracked list from CraftJobs).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CurseRules = require(Shared.Util.CurseRules)
local Items = require(Shared.Config.Items)
local PlayerConfig = require(Shared.Config.Player)
local ItemRules = require(Shared.Util.ItemRules)
local Rarity = require(Shared.Config.Rarity)
local RecipeIndex = require(Shared.Util.RecipeIndex)
local Quests = require(Shared.Config.Quests)
local Net = require(Shared.Net)
local GrimoireDetails = require(Shared.Util.GrimoireDetails)
local GrimoireState = require(script.Parent.GrimoireState)
local QolViews = require(script.Parent.Parent.QolViews)
local Ui = require(script.Parent.Ui)
local ItemUi = require(script.Parent.ItemUi)
local BulkController = require(script.Parent.Parent.Controllers.Common.BulkController)

local StashWindow = {}

-- Builds the window on `stations` and keeps it in sync with the inventory.
function StashWindow.build(stations: any, inventory: any)
	local body = stations:window("Stash", "Stash", Vector2.new(640, 420))
	local stashHeader = ItemUi.header(body, "Stash", 0, 0, 330)
	local search = Instance.new("TextBox")
	search.Size = UDim2.fromOffset(200, 28)
	search.Position = UDim2.fromOffset(0, 30)
	search.BackgroundColor3 = Ui.Colors.PanelLight
	search.TextColor3 = Ui.Colors.Text
	search.PlaceholderText = "Search stash"
	search.Text = ""
	search.TextSize = 14
	search.ClearTextOnFocus = false
	search.Parent = body
	local sortModes: { string } = { "name", "tier", "rarityRank", "value", "kind", "acquiredAt" }
	local sortLabels = { "Name", "Tier", "Rarity", "Sell value", "Type", "Newest" }
	local ascending = { name = true, kind = true }
	-- QOL.3: uids seen in the first snapshot of this session are "old"
	local known: { [string]: boolean }? = nil
	local sortIndex = 1
	local latest: any = nil
	local renderStash: (any) -> ()
	local sortButton: TextButton
	sortButton = Ui.button(body, sortLabels[1], UDim2.fromOffset(114, 28), function()
		sortIndex = sortIndex % #sortModes + 1
		sortButton.Text = sortLabels[sortIndex]
		if latest then
			renderStash(latest)
		end
	end)
	sortButton.Position = UDim2.fromOffset(208, 30)
	local filters: { { label: string, kind: string?, favorites: boolean? } } = {
		{ label = "All" },
		{ label = "Favorites", favorites = true },
		{ label = "Wands", kind = "Wand" },
		{ label = "Armor", kind = "Armor" },
		{ label = "Trinkets", kind = "Trinket" },
		{ label = "Bags", kind = "Bag" },
		{ label = "Tomes", kind = "Spell" },
		{ label = "Valuables", kind = "Valuable" },
		{ label = "Consumables", kind = "Consumable" },
	}
	local filterIndex = 1
	local filterButton: TextButton
	filterButton = Ui.button(body, "All", UDim2.fromOffset(80, 28), function()
		filterIndex = filterIndex % #filters + 1
		filterButton.Text = filters[filterIndex].label
		if latest then
			renderStash(latest)
		end
	end)
	filterButton.Position = UDim2.fromOffset(250, 0)
	local stashList = Ui.list(body, UDim2.new(0, 330, 1, -140), UDim2.fromOffset(0, 64))
	-- inspection strip under the stash list
	local selectedUid: string? = nil
	local detail = Instance.new("Frame")
	detail.BackgroundColor3 = Ui.Colors.PanelLight
	detail.BorderSizePixel = 0
	detail.Size = UDim2.fromOffset(330, 70)
	detail.Position = UDim2.new(0, 0, 1, -72)
	detail.Parent = body
	local detailLabel =
		Ui.label(detail, "Select an item (Info) to inspect it.", UDim2.new(1, -96, 1, -4), UDim2.fromOffset(6, 2), 11)
	detailLabel.TextWrapped = true
	detailLabel.TextXAlignment = Enum.TextXAlignment.Left
	detailLabel.TextYAlignment = Enum.TextYAlignment.Top
	local favButton = Ui.button(detail, "Favorite", UDim2.fromOffset(84, 28), function() end)
	favButton.Position = UDim2.new(1, -88, 0, 4)
	local lockButton = Ui.button(detail, "Lock", UDim2.fromOffset(84, 28), function() end)
	lockButton.Position = UDim2.new(1, -88, 0, 38)
	local tracked: { string } = {}
	Net.get("CraftJobs").OnClientEvent:Connect(function(snapshot: any)
		tracked = snapshot.tracked or {}
	end)
	local function usesOf(id: string): string
		local snapshot = latest
		local recipesText = RecipeIndex.inspect(
			id,
			tracked,
			if snapshot then snapshot.materials or {} else {},
			if snapshot then RecipeIndex.counts(snapshot.stash) else {},
			(game:GetService("Players").LocalPlayer:GetAttribute("Gold") or 0) :: number
		)
		local quests: { string } = {}
		for _, quest in Quests.List do
			if quest.task.item == id then
				table.insert(quests, quest.displayName)
			end
		end
		local parts: { string } = { recipesText }
		if #quests > 0 then
			table.insert(parts, "Quests: " .. table.concat(quests, ", "))
		end
		return table.concat(parts, ". ")
	end
	local function showDetail(item: any?)
		favButton.Visible = item ~= nil
		lockButton.Visible = item ~= nil
		if not item then
			detailLabel.Text = "Select an item (Info) to inspect it."
			return
		end
		local template = Items[item.id]
		local marks = (if item.fav then "Favorite. " else "") .. (if item.lk then "Locked. " else "")
		local curse = CurseRules.text(item, Items) -- GC.D.13: no silent curses
		if curse then
			marks ..= `Cursed: {curse} `
		end
		detailLabel.Text =
			`{ItemUi.name(item)} · {template and template.kind or "?"} · tier {item.tier or 1} · {ItemRules.rarityOf(
				item
			)} · sells {ItemRules.sellPrice(item) or 0}g. {marks}{usesOf(item.id)} {GrimoireDetails.itemLine(
				item.id,
				GrimoireState.entries()
			)}`
		favButton.Text = if item.fav then "Unfavorite" else "Favorite"
		lockButton.Text = if item.lk then "Unlock" else "Lock"
	end
	favButton.Activated:Connect(function()
		local item = latest
			and selectedUid
			and (function()
				for _, it in latest.stash do
					if it.uid == selectedUid then
						return it
					end
				end
				return nil
			end)()
		if item then
			Net.get("RequestItemMark"):FireServer(item.uid, "fav", not item.fav)
		end
	end)
	lockButton.Activated:Connect(function()
		local item = latest
			and selectedUid
			and (function()
				for _, it in latest.stash do
					if it.uid == selectedUid then
						return it
					end
				end
				return nil
			end)()
		if item then
			Net.get("RequestItemMark"):FireServer(item.uid, "lk", not item.lk)
		end
	end)
	showDetail(nil)
	ItemUi.header(body, "Equipped", 344, 0, 272)
	local equippedList = Ui.list(body, UDim2.fromOffset(272, 150), UDim2.fromOffset(344, 28))
	local packedHeader = ItemUi.header(body, "Bag for next run", 344, 186, 272)
	local packedList = Ui.list(body, UDim2.new(0, 272, 1, -214), UDim2.fromOffset(344, 214))

	renderStash = function(snapshot: any)
		Ui.clearRows(stashList)
		stashHeader.Text = `Stash  {#snapshot.stash}/{snapshot.stashSlots}`
		local rows: { QolViews.Item } = {}
		local byUid: { [string]: any } = {}
		for _, item in snapshot.stash do
			local template = Items[item.id]
			byUid[item.uid] = item
			local view: QolViews.Item = {
				uid = item.uid,
				name = ItemUi.name(item),
				kind = if template then template.kind else "",
				rarityRank = table.find(Rarity.Order, ItemRules.rarityOf(item) :: Rarity.RarityId) or 0,
				tier = item.tier,
				value = ItemRules.sellPrice(item) or 0,
				favorite = item.fav == true,
				locked = item.lk == true,
				acquiredAt = #rows + 1, -- stash order: newest items are appended
			}
			table.insert(rows, view)
		end
		local filter = filters[filterIndex]
		local visible = QolViews.inventory(rows, {
			query = search.Text,
			sort = sortModes[sortIndex] :: any,
			descending = not ascending[sortModes[sortIndex]],
			kind = filter.kind,
			favoritesOnly = filter.favorites,
		})
		showDetail(if selectedUid then byUid[selectedUid] else nil)
		for i, entry in visible do
			local item = byUid[entry.uid]
			local template = Items[item.id]
			local actions: { ItemUi.Action } = {}
			if template and template.kind == "Spell" then
				for slot = snapshot.spellSlots or PlayerConfig.BaseSpellSlots, 1, -1 do
					table.insert(actions, {
						text = `Slot {slot}`,
						onClick = function()
							inventory:Equip(item.uid, "Spell", slot)
						end,
					})
				end
			elseif template and table.find({ "Armor", "Bag", "Wand", "Trinket" }, template.kind) then
				table.insert(actions, {
					text = "Equip",
					onClick = function()
						inventory:Equip(item.uid, template.kind, 1)
					end,
				})
			end
			table.insert(actions, 1, {
				text = "Pack",
				onClick = function()
					inventory:Pack(item.uid)
				end,
			})
			table.insert(actions, 1, {
				text = "Info",
				onClick = function()
					selectedUid = item.uid
					if known then
						known[item.uid] = true -- seen: no longer NEW
					end
					showDetail(item)
				end,
			})
			if template and table.find({ "Armor", "Wand", "Trinket", "Bag" }, template.kind) then
				table.insert(actions, 2, {
					text = "Compare",
					onClick = function()
						Net.get("RequestEquipPreview"):FireServer(item.uid, template.kind, 1)
					end,
				})
			end
			local isNew = known ~= nil and not known[item.uid]
			local prefix = (if isNew then "NEW " else "")
				.. (if item.fav then "* " else "")
				.. (if item.lk then "[L] " else "")
			ItemUi.row(stashList, i, prefix .. entry.name, ItemUi.colorOf(item), actions)
		end
	end

	search:GetPropertyChangedSignal("Text"):Connect(function()
		if latest then
			renderStash(latest)
		end
	end)
	-- tools row: All storage (bulk / View All Storage) and Undo
	local storageButton = Ui.button(body, "All storage", UDim2.fromOffset(110, 26), function()
		BulkController:Open("Storage")
	end)
	storageButton.Position = UDim2.new(0, 0, 1, -30)
	local undoButton = Ui.button(body, "Undo equip", UDim2.fromOffset(110, 26), function()
		Net.get("RequestUndoEquip"):FireServer()
	end)
	undoButton.Position = UDim2.new(0, 116, 1, -30)
	-- M5.E4: compare popup, confirm before replacing
	local compare = Instance.new("Frame")
	compare.BackgroundColor3 = Ui.Colors.Panel
	compare.BorderSizePixel = 0
	compare.Size = UDim2.fromOffset(300, 260)
	compare.Position = UDim2.fromOffset(330, 80)
	compare.Visible = false
	compare.ZIndex = 5
	compare.Parent = body
	local compareText = Ui.label(compare, "", UDim2.new(1, -16, 1, -50), UDim2.fromOffset(8, 6), 13)
	compareText.TextWrapped = true
	compareText.TextXAlignment = Enum.TextXAlignment.Left
	compareText.TextYAlignment = Enum.TextYAlignment.Top
	compareText.ZIndex = 6
	local pending: any = nil
	local equipButton = Ui.button(compare, "Equip", UDim2.fromOffset(130, 30), function()
		if pending then
			inventory:Equip(pending.uid, pending.kind, pending.index or 1)
		end
		compare.Visible = false
	end, Ui.Colors.Good)
	equipButton.Position = UDim2.new(0, 8, 1, -38)
	equipButton.ZIndex = 6
	local keepButton = Ui.button(compare, "Keep current", UDim2.fromOffset(130, 30), function()
		compare.Visible = false
	end)
	keepButton.Position = UDim2.new(1, -138, 1, -38)
	keepButton.ZIndex = 6
	Net.get("EquipPreview").OnClientEvent:Connect(function(preview: any)
		pending = preview
		local lines = {
			`Gear score {preview.gearScore[1]} -> {preview.gearScore[2]}`,
			`Max health {preview.before.maxHealth} -> {preview.after.maxHealth}`,
			`Armor plates {preview.plates[1]} -> {preview.plates[2]}`,
			`Wand power x{preview.before.wandMultiplier} -> x{preview.after.wandMultiplier}`,
		}
		local keys: { string } = {}
		local seen: { [string]: boolean } = {}
		for key in preview.before.stats do
			seen[key] = true
			table.insert(keys, key)
		end
		for key in preview.after.stats do
			if not seen[key] then
				table.insert(keys, key)
			end
		end
		table.sort(keys)
		for _, key in keys do
			local a, b = preview.before.stats[key], preview.after.stats[key]
			if a ~= b then
				table.insert(lines, `{key}: {tostring(a or 0)} -> {tostring(b or 0)}`)
			end
		end
		compareText.Text = table.concat(lines, "\n")
		compare.Visible = true
	end)

	inventory:OnChanged(function(snapshot: any)
		if known == nil then
			known = {}
			for _, item in snapshot.stash do
				(known :: any)[item.uid] = true
			end
		end
		latest = snapshot
		renderStash(snapshot)
		Ui.clearRows(equippedList)
		local order = 0
		local function slotRow(label: string, item: any, kind: string, index: number)
			order += 1
			if item then
				ItemUi.row(equippedList, order, ItemUi.name(item), ItemUi.colorOf(item), {
					{
						text = "Remove",
						onClick = function()
							inventory:Unequip(kind, index)
						end,
					},
				})
			else
				local empty = Ui.label(
					equippedList,
					`{label}: empty`,
					UDim2.new(1, -8, 0, ItemUi.ROW_HEIGHT),
					nil,
					13,
					Ui.Colors.Muted
				)
				empty.LayoutOrder = order
			end
		end
		for slot = 1, snapshot.spellSlots or PlayerConfig.BaseSpellSlots do
			slotRow(`Spell {slot}`, snapshot.equipped.Spells[slot], "Spell", slot)
		end
		slotRow("Armor", snapshot.equipped.Armor, "Armor", 1)
		slotRow("Bag", snapshot.equipped.Bag, "Bag", 1)
		slotRow("Wand", snapshot.equipped.Wand, "Wand", 1)
		slotRow("Trinket", snapshot.equipped.Trinket, "Trinket", 1)

		Ui.clearRows(packedList)
		packedHeader.Text = `Bag for next run  {ItemRules.slotsUsed(snapshot.packed)}/{snapshot.bagSlots}`
		for i, item in snapshot.packed do
			ItemUi.row(packedList, i, ItemUi.name(item), ItemUi.colorOf(item), {
				{
					text = "Unpack",
					onClick = function()
						inventory:Unpack(item.uid)
					end,
				},
			})
		end
		if #snapshot.packed == 0 then
			Ui.label(
				packedList,
				"Pack scrolls to use in a map, or valuables to sell there.",
				UDim2.new(1, -8, 0, 36),
				nil,
				12,
				Ui.Colors.Muted
			)
		end
	end)
end

return StashWindow
