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
-- 0.46 WP16 batch 6: authored quests that use the item (FD42.28.b,
-- QuestItemState), stash value + gear score totals and hover tooltips
-- (M7.19), a right-click / long-press context menu with every action plus
-- "Pack all copies" (FD42.35.c, stack operation), mouse drag-and-drop
-- between stash, equipped and the bag for the next run (FD42.35.a), and
-- "Expand vault" at the price shown (M7.13, RequestVaultExpand).
-- 0.48 WP06 (Loot048; Util/ItemCardView, Shared/Util/ItemCard): the strip
-- shows the layered card (identity / rarity / purpose / custody + risk first,
-- tap it for the full known details), a second filter (purpose, rarity,
-- tier, collection), favorites through FavoriteService (marks only), and
-- the compare popup adds the trade-offs beyond gear score. Flag off = 0.47.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CurseRules = require(Shared.Util.CurseRules)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local PlayerConfig = require(Shared.Config.Player)
local ItemRules = require(Shared.Util.ItemRules)
local Rarity = require(Shared.Config.Rarity)
local RecipeIndex = require(Shared.Util.RecipeIndex)
local Quests = require(Shared.Config.Quests)
local Net = require(Shared.Net)
local GrimoireDetails = require(Shared.Util.GrimoireDetails)
local GrimoireState = require(script.Parent.GrimoireState)
local QuestItemState = require(script.Parent.QuestItemState)
local Provenance = require(Shared.Util.Provenance)
local GearScore = require(Shared.Util.GearScore)
local SocketRules = require(Shared.Util.SocketRules)
local UserInputService = game:GetService("UserInputService")
local QolViews = require(script.Parent.Parent.QolViews)
local Ui = require(script.Parent.Ui)
local ItemUi = require(script.Parent.ItemUi)
local BulkController = require(script.Parent.Parent.Controllers.Common.BulkController)
local ItemCard = require(Shared.Util.ItemCard)
local StatNames = require(Shared.Util.StatNames)
local ItemCardView = require(script.Parent.ItemCardView)
local LootCeremony = require(script.Parent.LootCeremony)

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
	search.PlaceholderText = Text.get("Ui.StashWindow.SearchStash")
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
	local interact: (Frame, any, { ItemUi.Action }, string) -> ()
	local expandButton: TextButton
	local recoveryButton: TextButton
	local dropTargets: { [string]: GuiObject } = {}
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
	filterButton = Ui.button(body, Text.get("Ui.StashWindow.All"), UDim2.fromOffset(80, 28), function()
		filterIndex = filterIndex % #filters + 1
		filterButton.Text = filters[filterIndex].label
		if latest then
			renderStash(latest)
		end
	end)
	filterButton.Position = UDim2.fromOffset(250, 0)
	-- 0.48 WP06 (PX02-54): purpose / rarity / tier / collection filter
	local cardsOn = ItemCardView.enabled()
	local moreOptions = ItemCardView.filterOptions()
	local moreIndex = 1
	local moreButton: TextButton
	moreButton = Ui.button(body, moreOptions[1].label, UDim2.fromOffset(76, 28), function()
		moreIndex = moreIndex % #moreOptions + 1
		moreButton.Text = moreOptions[moreIndex].label
		if latest then
			renderStash(latest)
		end
	end)
	moreButton.Position = UDim2.fromOffset(126, 30)
	moreButton.Visible = cardsOn
	if cardsOn then
		search.Size = UDim2.fromOffset(120, 28)
	end
	local stashList = Ui.list(body, UDim2.new(0, 330, 1, -140), UDim2.fromOffset(0, 64))
	-- inspection strip under the stash list
	local selectedUid: string? = nil
	local detail = Instance.new("Frame")
	detail.BackgroundColor3 = Ui.Colors.PanelLight
	detail.BorderSizePixel = 0
	detail.Size = UDim2.fromOffset(330, 70)
	detail.Position = UDim2.new(0, 0, 1, -72)
	detail.Parent = body
	local detailLabel = Ui.label(
		detail,
		Text.get("Ui.StashWindow.SelectAnItemInfo"),
		UDim2.new(1, -96, 1, -4),
		UDim2.fromOffset(6, 2),
		11
	)
	detailLabel.TextWrapped = true
	detailLabel.TextXAlignment = Enum.TextXAlignment.Left
	detailLabel.TextYAlignment = Enum.TextYAlignment.Top
	local favButton = Ui.button(detail, Text.get("Ui.StashWindow.Favorite"), UDim2.fromOffset(84, 28), function() end)
	favButton.Position = UDim2.new(1, -88, 0, 4)
	local lockButton = Ui.button(detail, Text.get("Ui.StashWindow.Lock"), UDim2.fromOffset(84, 28), function() end)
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
		local authoredLine = QuestItemState.line(id) -- FD42.28.b
		if authoredLine then
			table.insert(parts, authoredLine)
		end
		return table.concat(parts, ". ")
	end
	-- 0.48 WP06: the full known details on demand (PX02-49)
	local detailItem: any = nil
	local advanced = Instance.new("Frame")
	advanced.BackgroundColor3 = Ui.Colors.Panel
	advanced.BorderSizePixel = 0
	advanced.Size = UDim2.fromOffset(330, 300)
	advanced.Position = UDim2.fromOffset(0, 40)
	advanced.Visible = false
	advanced.ZIndex = 8
	advanced.Parent = body
	local advancedText = Ui.label(advanced, "", UDim2.new(1, -12, 1, -46), UDim2.fromOffset(6, 4), 12)
	advancedText.TextYAlignment = Enum.TextYAlignment.Top
	advancedText.ZIndex = 9
	local closeAdvanced = Ui.button(advanced, Text.get("Ui.StashWindow.Close"), UDim2.fromOffset(100, 28), function()
		advanced.Visible = false
	end)
	closeAdvanced.Position = UDim2.new(1, -106, 1, -34)
	closeAdvanced.ZIndex = 9
	local replayButton = Ui.button(advanced, Text.get("Loot.Card.Replay"), UDim2.fromOffset(120, 28), function()
		if detailItem then
			LootCeremony.replay(detailItem) -- PX04-17: a labelled replay of a recorded find
		end
	end)
	replayButton.Position = UDim2.new(0, 6, 1, -34)
	replayButton.ZIndex = 9
	local openDetails = Instance.new("TextButton")
	openDetails.BackgroundTransparency = 1
	openDetails.Text = ""
	openDetails.Size = UDim2.new(1, -96, 1, 0)
	openDetails.Visible = false
	openDetails.Parent = detail
	openDetails.Activated:Connect(function()
		if detailItem and cardsOn then
			local ctx = ItemCardView.ctx(latest, "Stash")
			advancedText.Text = ItemCardView.basicText(detailItem, ctx)
				.. "\n\n"
				.. ItemCardView.advancedText(detailItem, ctx)
			replayButton.Visible = LootCeremony.canReplay(detailItem)
			advanced.Visible = true
		end
	end)
	local function showDetail(item: any?)
		favButton.Visible = item ~= nil
		lockButton.Visible = item ~= nil
		detailItem = item
		openDetails.Visible = cardsOn and item ~= nil
		if not item then
			detailLabel.Text = Text.get("Ui.StashWindow.SelectAnItemInfo")
			return
		end
		if cardsOn then
			-- 0.48 WP06 (PX02-48): the simple card first; tap for the rest
			detailLabel.Text = ItemCardView.basicText(item, ItemCardView.ctx(latest, "Stash"))
				.. "\n"
				.. Text.get("Loot.Card.TapForMore")
			favButton.Text = if ItemCardView.isFavorite(item)
				then Text.get("Ui.StashWindow.Unfavorite")
				else Text.get("Ui.StashWindow.Favorite")
			lockButton.Text = if item.lk then Text.get("Ui.StashWindow.Unlock") else Text.get("Ui.StashWindow.Lock")
			return
		end
		local template = Items[item.id]
		local marks = (if item.fav then "Favorite. " else "") .. (if item.lk then "Locked. " else "")
		-- GC.D.13 / 0.47 C02: no silent curses (valuables and equipment)
		local curse = CurseRules.text(item, Items) or CurseRules.equipmentText(item, Items)
		if curse then
			marks ..= `Cursed: {curse} `
		end
		local rune = SocketRules.profileOf(item) -- 0.47 C02 socket
		if rune then
			local key, values = SocketRules.describe(rune)
			marks ..= Text.format("Ui.StashWindow.Rune", { name = rune.displayName, effect = Text.format(key, values) })
		end
		detailLabel.Text = Text.format("Ui.StashWindow.TierSellsG", {
			name = ItemUi.name(item),
			value = template and template.kind or "?",
			value2 = item.tier or 1,
			rarityOf = ItemRules.rarityOf(item),
			value3 = ItemRules.sellPrice(item) or 0,
			marks = marks,
			usesOf = usesOf(item.id),
			itemLine = GrimoireDetails.itemLine(item.id, GrimoireState.entries()),
		})
		local certificate = Provenance.lines(item) -- M7.12
		if #certificate > 0 then
			detailLabel.Text ..= Provenance.block(certificate)
		end
		favButton.Text = if item.fav then Text.get("Ui.StashWindow.Unfavorite") else Text.get("Ui.StashWindow.Favorite")
		lockButton.Text = if item.lk then Text.get("Ui.StashWindow.Unlock") else Text.get("Ui.StashWindow.Lock")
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
		if item and cardsOn then
			ItemCardView.setFavorite(item, not ItemCardView.isFavorite(item)) -- FavoriteService (marks only)
		elseif item then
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
	dropTargets.stash = stashList
	dropTargets.equipped = equippedList
	dropTargets.packed = packedList

	-- FD42.35.c: context menu (right click; long press on touch) with every action
	local menu = Instance.new("Frame")
	menu.BackgroundColor3 = Ui.Colors.Panel
	menu.BorderSizePixel = 0
	menu.Visible = false
	menu.ZIndex = 20
	menu.Size = UDim2.fromOffset(150, 10)
	menu.Parent = body
	local function openMenu(actions: { ItemUi.Action }, at: Vector2)
		for _, child in menu:GetChildren() do
			child:Destroy()
		end
		for index, action in actions do
			local button = Ui.button(menu, action.text, UDim2.fromOffset(142, 26), function()
				menu.Visible = false
				action.onClick()
			end)
			button.Position = UDim2.fromOffset(4, 4 + (index - 1) * 30)
			button.ZIndex = 21
		end
		local close = Ui.button(menu, Text.get("Ui.StashWindow.Close"), UDim2.fromOffset(142, 26), function()
			menu.Visible = false
		end)
		close.Position = UDim2.fromOffset(4, 4 + #actions * 30)
		close.ZIndex = 21
		menu.Size = UDim2.fromOffset(150, 8 + (#actions + 1) * 30)
		local origin = body.AbsolutePosition
		menu.Position = UDim2.fromOffset(at.X - origin.X, at.Y - origin.Y)
		menu.Visible = true
	end

	-- FD42.35.a: drag a row (mouse) onto Equipped / Bag for next run / Stash
	local dragGhost = Ui.label(body, "", UDim2.fromOffset(180, 24), UDim2.new(), 13)
	dragGhost.BackgroundTransparency = 0.2
	dragGhost.BackgroundColor3 = Ui.Colors.PanelLight
	dragGhost.Visible = false
	dragGhost.ZIndex = 30
	local drag: { item: any, source: string, start: Vector2, moved: boolean }? = nil
	local function inside(gui: GuiObject, point: Vector2): boolean
		local a, size = gui.AbsolutePosition, gui.AbsoluteSize
		return point.X >= a.X and point.Y >= a.Y and point.X <= a.X + size.X and point.Y <= a.Y + size.Y
	end
	local function dropOn(item: any, source: string, point: Vector2)
		local template = Items[item.id]
		if source == "stash" and dropTargets.equipped and inside(dropTargets.equipped, point) then
			if template and template.kind == "Spell" then
				inventory:Equip(item.uid, "Spell", 1)
			elseif template and table.find({ "Armor", "Bag", "Wand", "Trinket" }, template.kind) then
				inventory:Equip(item.uid, template.kind, 1)
			end
		elseif source == "stash" and dropTargets.packed and inside(dropTargets.packed, point) then
			inventory:Pack(item.uid)
		elseif source == "packed" and dropTargets.stash and inside(dropTargets.stash, point) then
			inventory:Unpack(item.uid)
		end
	end
	UserInputService.InputChanged:Connect(function(input)
		local current = drag
		if current and input.UserInputType == Enum.UserInputType.MouseMovement then
			local point = Vector2.new(input.Position.X, input.Position.Y)
			if not current.moved and (point - current.start).Magnitude > 8 then
				current.moved = true
				dragGhost.Text = ItemUi.name(current.item)
				dragGhost.Visible = true
			end
			if current.moved then
				local origin = body.AbsolutePosition
				dragGhost.Position = UDim2.fromOffset(point.X - origin.X + 8, point.Y - origin.Y + 8)
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local current = drag
		if current and input.UserInputType == Enum.UserInputType.MouseButton1 then
			drag = nil
			dragGhost.Visible = false
			if current.moved then
				dropOn(current.item, current.source, Vector2.new(input.Position.X, input.Position.Y))
			end
		end
	end)

	-- Hover tooltip, context menu and drag start for one row (M7.19 tooltips).
	interact = function(row: Frame, item: any, actions: { ItemUi.Action }, source: string)
		row.Active = true
		row.MouseEnter:Connect(function()
			if source == "stash" then
				showDetail(item)
			end
		end)
		row.MouseLeave:Connect(function()
			if source == "stash" and latest then
				local selected = nil
				for _, it in latest.stash do
					if it.uid == selectedUid then
						selected = it
					end
				end
				showDetail(selected)
			end
		end)
		local pressedAt = 0
		row.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton2 then
				openMenu(actions, Vector2.new(input.Position.X, input.Position.Y))
			elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
				drag = {
					item = item,
					source = source,
					start = Vector2.new(input.Position.X, input.Position.Y),
					moved = false,
				}
			elseif input.UserInputType == Enum.UserInputType.Touch then
				pressedAt = os.clock()
			end
		end)
		row.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch and os.clock() - pressedAt >= 0.5 then
				openMenu(actions, Vector2.new(input.Position.X, input.Position.Y)) -- long press
			end
		end)
	end

	renderStash = function(snapshot: any)
		Ui.clearRows(stashList)
		-- M7.19: capacity, total sell value and current gear score
		local worth = 0
		for _, item in snapshot.stash do
			worth += ItemRules.sellPrice(item) or 0
		end
		stashHeader.Text = Text.format("Ui.StashWindow.StashGGS", {
			stashCount = #snapshot.stash,
			stashSlots = snapshot.stashSlots,
			worth = worth,
			value = snapshot.gearScore or GearScore.compute(snapshot.equipped),
		})
		-- FB.14: items owed to you that didn't fit wait in Recovery
		local owed = if type(snapshot.recovery) == "table" then #snapshot.recovery else 0
		recoveryButton.Visible = owed > 0 and not snapshot.inRun
		recoveryButton.Text = Text.format("Ui.StashWindow.ClaimRecovered", { owed = owed })
		expandButton.Visible = snapshot.vaultExpand ~= nil and not snapshot.inRun
		expandButton.Text = if snapshot.vaultExpand
			then Text.format("Ui.StashWindow.N10SlotsG", { vaultExpand = snapshot.vaultExpand })
			else ""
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
				favorite = item.fav == true or (cardsOn and ItemCardView.isFavorite(item)),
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
		local extra = if cardsOn then moreOptions[moreIndex].filter else nil
		if extra then
			local ctx = ItemCardView.ctx(snapshot, "Stash")
			local kept = {}
			for _, entry in visible do
				if ItemCard.matches(byUid[entry.uid], extra, ctx) then
					table.insert(kept, entry)
				end
			end
			visible = kept
		end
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
				.. (if item.fav or (cardsOn and ItemCardView.isFavorite(item)) then "* " else "")
				.. (if item.lk then "[L] " else "")
			if template and template.kind == "Consumable" then
				-- stack operation: pack every copy of this consumable that fits
				table.insert(actions, {
					text = "Pack all",
					onClick = function()
						for _, other in snapshot.stash do
							if other.id == item.id and not other.lk then
								inventory:Pack(other.uid)
							end
						end
					end,
				})
			end
			local shown: { ItemUi.Action } = {}
			for index, action in actions do
				if index <= 4 then
					table.insert(shown, action)
				end
			end
			local row = ItemUi.row(stashList, i, prefix .. entry.name, ItemUi.colorOf(item), shown)
			interact(row, item, actions, "stash")
		end
	end

	search:GetPropertyChangedSignal("Text"):Connect(function()
		if latest then
			renderStash(latest)
		end
	end)
	-- tools row: All storage (bulk / View All Storage) and Undo
	local storageButton = Ui.button(body, Text.get("Ui.StashWindow.AllStorage"), UDim2.fromOffset(110, 26), function()
		BulkController:Open("Storage")
	end)
	storageButton.Position = UDim2.new(0, 0, 1, -30)
	local undoButton = Ui.button(body, Text.get("Ui.StashWindow.UndoEquip"), UDim2.fromOffset(110, 26), function()
		Net.get("RequestUndoEquip"):FireServer()
	end)
	undoButton.Position = UDim2.new(0, 116, 1, -30)
	-- M7.13: +10 vault slots for gold; the price shown is sent back and checked
	expandButton = Ui.button(body, "", UDim2.fromOffset(100, 26), function()
		if latest and latest.vaultExpand then
			Net.get("RequestVaultExpand"):FireServer(latest.vaultExpand)
		end
	end)
	expandButton.Position = UDim2.new(0, 232, 1, -30)
	expandButton.Visible = false
	recoveryButton = Ui.button(body, "", UDim2.fromOffset(140, 26), function()
		Net.get("RequestRecoveryClaim"):FireServer("all")
	end)
	recoveryButton.Position = UDim2.new(0, 338, 1, -30)
	recoveryButton.Visible = false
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
	local equipButton = Ui.button(compare, Text.get("Ui.StashWindow.Equip"), UDim2.fromOffset(130, 30), function()
		if pending then
			inventory:Equip(pending.uid, pending.kind, pending.index or 1)
		end
		compare.Visible = false
	end, Ui.Colors.Good)
	equipButton.Position = UDim2.new(0, 8, 1, -38)
	equipButton.ZIndex = 6
	local keepButton = Ui.button(compare, Text.get("Ui.StashWindow.KeepCurrent"), UDim2.fromOffset(130, 30), function()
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
		if preview.curse then -- 0.47 C02: the curse is disclosed before equip
			table.insert(lines, 1, Text.format("Ui.StashWindow.CursedPreview", { text = preview.curse }))
		end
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
				table.insert(lines, `{StatNames.label(key)}: {tostring(a or 0)} -> {tostring(b or 0)}`)
			end
		end
		-- 0.48 WP06 (PX02-50): trade-offs beyond gear score
		if cardsOn and latest then
			local candidate = nil
			for _, it in latest.stash do
				if it.uid == preview.uid then
					candidate = it
				end
			end
			if candidate then
				local slot = latest.equipped[preview.kind]
				if preview.kind == "Spell" then
					slot = latest.equipped.Spells[preview.index or 1]
				end
				for _, text in ItemCardView.compareLines(if slot then slot else nil, candidate) do
					table.insert(lines, text)
				end
			end
		end
		compareText.Text = table.concat(lines, "\n")
		compare.Visible = true
	end)

	ItemCardView.onChanged(function()
		if latest then
			renderStash(latest)
		end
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
					Text.format("Ui.StashWindow.Empty", { label = label }),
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
		packedHeader.Text = Text.format(
			"Ui.StashWindow.BagForNextRun",
			{ slotsUsed = ItemRules.slotsUsed(snapshot.packed), bagSlots = snapshot.bagSlots }
		)
		if cardsOn then -- 0.48 WP06 (PX04-55): what goes in the bag is at risk next run
			packedHeader.Text ..= Text.get("Loot.Risk.PackedSuffix")
		end
		for i, item in snapshot.packed do
			local unpack: { ItemUi.Action } = {
				{
					text = "Unpack",
					onClick = function()
						inventory:Unpack(item.uid)
					end,
				},
			}
			interact(ItemUi.row(packedList, i, ItemUi.name(item), ItemUi.colorOf(item), unpack), item, unpack, "packed")
		end
		if #snapshot.packed == 0 then
			Ui.label(
				packedList,
				Text.get("Ui.StashWindow.PackScrollsToUse"),
				UDim2.new(1, -8, 0, 36),
				nil,
				12,
				Ui.Colors.Muted
			)
		end
	end)
end

return StashWindow
