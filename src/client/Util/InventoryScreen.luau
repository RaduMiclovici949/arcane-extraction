--!strict
-- 0.48 founder amendment, Inventory lane (docs/audits/0.48/INVENTORY.md):
-- Items › Inventory. One page that shows what the player owns and wears:
--   * a status card: where you are, and what is at risk right now
--   * the equipment doll: the four gear slots (Wand, Armor, Trinket, Bag)
--     around the avatar (Util/CharacterViewport, drag to turn), the hotbar
--     spell slots (filled / empty / locked with why), gear score and stats
--   * the inspector: the selected item or slot (rarity, condition, purpose,
--     restrictions, what death / arrest would do, comparison with what you
--     wear, the server's full comparison on request) and its actions
--   * grids by place: bag (carried or packed), Soulbound Pouch, stash,
--     Eternal Vault, recovery inbox; cells sized by item size
-- Display + intent only: every action is an existing request the server
-- re-checks (equip / unequip / pack / unpack / pouch / vault / use / drop /
-- study / recovery claim). Rules: Shared/Util/InventoryLayout.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local PlayerConfig = require(Shared.Config.Player)
local ItemRules = require(Shared.Util.ItemRules)
local ItemCard = require(Shared.Util.ItemCard)
local InventoryLayout = require(Shared.Util.InventoryLayout)
local DisplayNames = require(Shared.Util.DisplayNames)
local StatNames = require(Shared.Util.StatNames)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Identification = require(Shared.Util.Identification)
local MenuKit = require(script.Parent.MenuKit)
local Ui = require(script.Parent.Ui)
local ItemUi = require(script.Parent.ItemUi)
local ItemCardView = require(script.Parent.ItemCardView)
local InventoryGrid = require(script.Parent.InventoryGrid)
local CharacterViewport = require(script.Parent.CharacterViewport)
local Nav = require(script.Parent.Nav)

local LocalPlayer = Players.LocalPlayer

local InventoryScreen = {}

export type Selection = {
	uid: string?,
	slotKind: string?, -- an empty / locked slot: "Spell" | "Wand" | "Armor" | "Trinket" | "Bag"
	slotIndex: number?,
}
export type State = {
	inventory: any?,
	storage: any?,
	spellbook: any?,
	preview: any?, -- the last EquipPreview (the server's full comparison)
	selection: Selection?,
	filter: number, -- stash purpose filter (1 = all)
	confirm: string?, -- "<action>:<uid>" waiting for its second tap
	inventoryController: any,
	changed: () -> (),
}

export type Found = { item: any, location: string, index: number? }

---------------------------------------------------------------------------
-- Facts
---------------------------------------------------------------------------

local function isTouch(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function placeKind(): string
	return PlaceInfo.kind()
end

local function set(list: { any }?, field: string?): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, entry in (list or {}) :: { any } do
		local key = if field then (entry :: any)[field] else entry
		if type(key) == "string" then
			out[key] = true
		end
	end
	return out
end

-- Every place an item can be, in the order the page shows them.
function InventoryScreen.find(state: State, uid: string): Found?
	local inv = state.inventory
	if not inv then
		return nil
	end
	for index, item in (inv.equipped and inv.equipped.Spells) or {} do
		if type(item) == "table" and item.uid == uid then
			return { item = item, location = "Equipped", index = index }
		end
	end
	for _, kind in InventoryLayout.GearKinds do
		local item = inv.equipped and inv.equipped[kind]
		if type(item) == "table" and item.uid == uid then
			return { item = item, location = "Equipped" }
		end
	end
	local lists: { { any } } = { inv.carried or {}, inv.packed or {}, inv.stash or {}, inv.recovery or {} }
	local names: { string } = { "Carried", "Packed", "Stash", "Recovery" }
	if state.storage then
		table.insert(lists, state.storage.pouch or {})
		table.insert(names, "Pouch")
		table.insert(lists, state.storage.eternal or {})
		table.insert(names, "Eternal")
	end
	for at, list in lists do
		for _, item in list do
			if item.uid == uid then
				return { item = item, location = names[at] }
			end
		end
	end
	return nil
end

function InventoryScreen.fateCtx(state: State): InventoryLayout.FateCtx
	local inv = state.inventory or {}
	local runState = LocalPlayer:GetAttribute("RunState")
	return {
		inRun = inv.inRun == true,
		state = if type(runState) == "string" then runState else nil,
		brought = set(inv.brought),
		sigilArmed = LocalPlayer:GetAttribute("SigilArmed") == true,
	}
end

function InventoryScreen.actionCtx(state: State): InventoryLayout.ActionCtx
	local inv = state.inventory or {}
	local storage = state.storage
	local studyable = {}
	if state.spellbook then
		studyable = set(state.spellbook.studyable, "uid")
	end
	local kind = placeKind()
	return {
		inRun = inv.inRun == true,
		hub = kind ~= "Map",
		map = kind == "Map",
		storage = storage ~= nil,
		pouchFree = if storage then (storage.pouchSlots or 0) - #(storage.pouch or {}) else 0,
		eternalFree = if storage then (storage.eternalSlots or 0) - #(storage.eternal or {}) else 0,
		studyable = studyable,
	}
end

local function cardLocation(location: string): ItemCard.Location
	if location == "Pouch" or location == "Eternal" then
		return "Storage"
	end
	return location :: any
end

local function templateOf(item: any): any
	return Items[item.id]
end

local function itemName(item: any): string
	return ItemUi.name(item)
end

local function markOf(item: any): string?
	if Identification.isUnidentified(item) then
		return Text.get("Ui.Inventory.Mark.Unidentified")
	end
	local card = ItemCard.basic(item, {})
	if table.find(card.badges, "Loot.Card.Badge.Cursed") then
		return Text.get("Ui.Inventory.Mark.Cursed")
	end
	if (item.e or 0) > 0 then
		return Text.format("Ui.Inventory.Mark.Enhanced", { level = item.e })
	end
	if ItemCardView.isFavorite(item) then
		return Text.get("Ui.Inventory.Mark.Favorite")
	end
	return nil
end

---------------------------------------------------------------------------
-- Actions (intent only)
---------------------------------------------------------------------------

local function screenGui(from: Instance): Instance
	return from:FindFirstAncestorWhichIsA("ScreenGui") or from
end

local function act(state: State, action: string, found: Found, from: Instance, slotIndex: number?)
	local item = found.item
	local inventory = state.inventoryController
	local template = templateOf(item)
	if action == "Equip" and template then
		inventory:Equip(item.uid, template.kind, slotIndex or 1)
	elseif action == "Unequip" and template then
		inventory:Unequip(template.kind, found.index or 1)
	elseif action == "Pack" then
		inventory:Pack(item.uid)
	elseif action == "Unpack" then
		inventory:Unpack(item.uid)
	elseif action == "ToPouch" then
		Net.get("RequestPouch"):FireServer(item.uid, true)
	elseif action == "FromPouch" then
		Net.get("RequestPouch"):FireServer(item.uid, false)
	elseif action == "ToEternal" then
		Net.get("RequestEternal"):FireServer(item.uid, true)
	elseif action == "FromEternal" then
		Net.get("RequestEternal"):FireServer(item.uid, false)
	elseif action == "Use" then
		Net.get("RequestUseConsumable"):FireServer(item.uid)
	elseif action == "Claim" then
		Net.get("RequestRecoveryClaim"):FireServer(item.uid)
	elseif action == "Study" then
		local ctx = ItemCardView.ctx(state.inventory, cardLocation(found.location))
		ItemCardView.confirm(screenGui(from), item, "Study", ctx, function()
			Net.get("RequestStudyTome"):FireServer(item.uid)
		end)
	elseif action == "Drop" then
		-- a two-tap confirm, then the card's own warnings (valuable, favorite ...)
		local key = `Drop:{item.uid}`
		if state.confirm ~= key then
			state.confirm = key
			state.changed()
			return
		end
		state.confirm = nil
		local ctx = ItemCardView.ctx(state.inventory, "Carried")
		ItemCardView.confirm(screenGui(from), item, "Discard", ctx, function()
			Net.get("RequestDropItem"):FireServer(item.uid)
		end)
	end
end

---------------------------------------------------------------------------
-- Drawing helpers
---------------------------------------------------------------------------

local function vertical(parent: Instance, gap: number)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = parent
end

local function line(parent: Instance, text: string, order: number, size: number?, color: Color3?, bold: boolean?)
	local label = Ui.label(parent, text, UDim2.fromScale(1, 0), nil, size or 13, color)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.LayoutOrder = order
	if bold then
		label.Font = Enum.Font.GothamBold
	end
	return label
end

local function buttonGrid(parent: Instance, order: number, touch: boolean): Frame
	local frame = Instance.new("Frame")
	frame.Name = "Actions"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.LayoutOrder = order
	frame.Parent = parent
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(150, if touch then 36 else 30)
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = frame
	return frame
end

local function actionButton(parent: Instance, text: string, index: number, onClick: () -> (), color: Color3?)
	local button = Ui.button(parent, text, UDim2.new(), onClick)
	button.LayoutOrder = index
	button.TextWrapped = true
	button.BackgroundColor3 = Ui.Colors.Panel
	local outline = Instance.new("UIStroke")
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Color = color or Ui.Colors.Muted
	outline.Thickness = 1
	outline.Parent = button
	return button
end

local function slotLabel(kind: string): string
	return Text.get(`Ui.Inventory.Slot.{kind}`)
end

---------------------------------------------------------------------------
-- Status card
---------------------------------------------------------------------------

local function statusCard(kit: MenuKit.Kit, state: State)
	local inv = state.inventory or {}
	local runState = LocalPlayer:GetAttribute("RunState")
	local key = "Hub"
	if inv.inRun then
		key = if runState == "Red" then "Red" elseif runState == "Police" then "Police" else "Ghost"
	elseif placeKind() == "Map" then
		key = "Between"
	end
	local lines = { Text.get(`Ui.Inventory.Status.{key}Body`) }
	if LocalPlayer:GetAttribute("SigilArmed") == true then
		table.insert(lines, Text.get("Ui.Inventory.Status.SigilArmed"))
	elseif (tonumber(LocalPlayer:GetAttribute("SigilCredits")) or 0) > 0 and not inv.inRun then
		table.insert(lines, Text.get("Ui.Inventory.Status.SigilReady"))
	end
	kit.card({
		title = Text.get(`Ui.Inventory.Status.{key}`),
		lines = lines,
		accent = if key == "Red" then Ui.Colors.Bad elseif key == "Hub" then Ui.Colors.Good else Ui.Colors.Gold,
	})
end

---------------------------------------------------------------------------
-- Equipment doll
---------------------------------------------------------------------------

local function slotButton(
	parent: Instance,
	x: number,
	y: number,
	size: number,
	title: string,
	item: any?,
	locked: boolean,
	selected: boolean,
	onClick: () -> ()
): TextButton
	local caption = Ui.label(parent, title, UDim2.fromOffset(size, 16), UDim2.fromOffset(x, y), 11, Ui.Colors.Muted)
	caption.TextXAlignment = Enum.TextXAlignment.Center
	caption.TextTruncate = Enum.TextTruncate.AtEnd
	local text = if item
		then itemName(item)
		elseif locked then Text.get("Ui.Inventory.Slot.Locked")
		else Text.get("Ui.Inventory.Slot.Empty")
	local button = Ui.button(parent, text, UDim2.fromOffset(size, size), onClick)
	button.Position = UDim2.fromOffset(x, y + 18)
	button.Font = Enum.Font.GothamMedium
	-- shrink to fit whole words (never split a name mid-word), 9..12 px
	button.TextScaled = true
	button.TextWrapped = true
	local fit = Instance.new("UITextSizeConstraint")
	fit.MaxTextSize = 12
	fit.MinTextSize = 9
	fit.Parent = button
	button.TextColor3 = if item then Ui.Colors.Text else Ui.Colors.Muted
	button.BackgroundColor3 = if locked then Ui.Colors.Panel else Ui.Colors.PanelLight
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 4)
	pad.Parent = button
	local outline = Instance.new("Frame")
	outline.Name = "Rarity"
	outline.BackgroundTransparency = 1
	outline.Size = UDim2.new(1, 8, 1, 0)
	outline.Position = UDim2.fromOffset(-4, 0)
	outline.Parent = button
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = outline
	local stroke = Instance.new("UIStroke")
	stroke.Color = if selected
		then Ui.Colors.Gold
		elseif item then Ui.rarityColor(ItemRules.rarityOf(item))
		else Ui.Colors.Muted
	stroke.Thickness = if selected then 3 else (if item then 1.5 else 1)
	stroke.Transparency = if item or selected then 0 else 0.5
	stroke.Parent = outline
	return button
end

local function statsText(state: State): { string }
	local inv = state.inventory or {}
	local humanoid = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	local armor = inv.equipped and inv.equipped.Armor
	local armorTemplate = type(armor) == "table" and Items[armor.id] or nil
	local plates = if armorTemplate and armorTemplate.plates then armorTemplate.plates else 0
	local carry = InventoryLayout.carry(inv)
	local first = Text.format("Ui.Inventory.Stats.Line1", {
		score = inv.gearScore or 0,
		health = if humanoid then math.floor(humanoid.MaxHealth + 0.5) else 0,
		plates = plates,
		plateHealth = plates * PlayerConfig.PlateHealth,
		mana = tonumber(LocalPlayer:GetAttribute("MaxMana")) or 0,
	})
	local second = Text.format("Ui.Inventory.Stats.Line2", {
		used = carry.used,
		total = carry.total,
		base = carry.base,
		bag = carry.bag,
		open = inv.spellSlots or PlayerConfig.BaseSpellSlots,
		max = PlayerConfig.MaxSpellSlots,
	})
	return { first, second }
end

local function choose(state: State, selection: Selection?)
	state.selection = selection
	state.confirm = nil
	state.changed()
end

local function isSelected(state: State, item: any?, kind: string, index: number): boolean
	local selection = state.selection
	if not selection then
		return false
	end
	if item then
		return selection.uid == item.uid
	end
	return selection.slotKind == kind and (selection.slotIndex or 1) == index
end

local function equipment(parent: Frame, state: State, width: number, touch: boolean): number
	local inv = state.inventory or {}
	local size = if touch then 80 else 72
	local doll = Instance.new("Frame")
	doll.Name = "Doll"
	doll.BackgroundTransparency = 1
	doll.Parent = parent
	local gear = InventoryLayout.gearSlots(inv.equipped)
	local rowStep = size + 24
	local positions = {
		Wand = Vector2.new(0, 0),
		Armor = Vector2.new(0, rowStep),
		Trinket = Vector2.new(width - size, 0),
		Bag = Vector2.new(width - size, rowStep),
	}
	for _, slot in gear do
		local at = positions[slot.kind]
		local title = slotLabel(slot.kind)
		local chosen = isSelected(state, slot.item, slot.kind, 1)
		local button = slotButton(doll, at.X, at.Y, size, title, slot.item, false, chosen, function()
			if slot.item then
				choose(state, { uid = slot.item.uid })
			else
				choose(state, { slotKind = slot.kind, slotIndex = 1 })
			end
		end)
		button.Name = `Slot{slot.kind}`
	end
	local viewHeight = 2 * rowStep - 6
	CharacterViewport.draw(
		doll,
		UDim2.fromOffset(width - 2 * size - 20, viewHeight),
		UDim2.fromOffset(size + 10, 0),
		Text.get("Ui.Inventory.NoCharacter")
	)
	-- hotbar spell slots under the avatar
	local unlocked = inv.spellSlots or PlayerConfig.BaseSpellSlots
	local slots = InventoryLayout.spellSlots(inv.equipped, unlocked)
	local cell = math.min(size, math.floor((width - (#slots - 1) * 6) / #slots))
	local top = viewHeight + 12
	local header = Ui.label(
		doll,
		Text.format("Ui.Inventory.SpellSlots", { open = unlocked, max = #slots }),
		UDim2.new(1, 0, 0, 18),
		UDim2.fromOffset(0, top),
		12,
		Ui.Colors.Gold
	)
	header.Font = Enum.Font.GothamBold
	for index, slot in slots do
		local item = slot.item
		local title = Text.format("Ui.Inventory.SpellSlot", { index = index })
		local button = slotButton(
			doll,
			(index - 1) * (cell + 6),
			top + 20,
			cell,
			title,
			item,
			slot.state == "Locked",
			isSelected(state, item, "Spell", index),
			function()
				if item then
					choose(state, { uid = item.uid })
				else
					choose(state, { slotKind = "Spell", slotIndex = index })
				end
			end
		)
		button.Name = `SpellSlot{index}`
		if item then
			local template = Items[item.id]
			button.Text = DisplayNames.spell(template and template.spellId)
		end
	end
	local height = top + 20 + cell + 24
	doll.Size = UDim2.fromOffset(width, height)
	return height
end

-- The numbers card at the top of the side column: gear score, health, armor,
-- mana, bag and spell slots, readable at 13 px, with the full stat sheet.
local function statsCard(parent: Instance)
	local card = Instance.new("Frame")
	card.Name = "Stats"
	card.LayoutOrder = 1
	card.BackgroundColor3 = Ui.Colors.PanelLight
	card.BackgroundTransparency = 0.2
	card.BorderSizePixel = 0
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = card
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.Parent = card
	return card
end

---------------------------------------------------------------------------
-- Inspector
---------------------------------------------------------------------------

local function previewLines(preview: any): { string }
	local lines = {
		Text.format("Ui.Inventory.Preview.Score", { before = preview.gearScore[1], after = preview.gearScore[2] }),
		Text.format(
			"Ui.Inventory.Preview.Health",
			{ before = preview.before.maxHealth, after = preview.after.maxHealth }
		),
		Text.format("Ui.Inventory.Preview.Plates", { before = preview.plates[1], after = preview.plates[2] }),
		Text.format(
			"Ui.Inventory.Preview.Wand",
			{ before = preview.before.wandMultiplier, after = preview.after.wandMultiplier }
		),
	}
	if preview.curse then
		table.insert(lines, 1, Text.format("Ui.StashWindow.CursedPreview", { text = preview.curse }))
	end
	local keys: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, stats in { preview.before.stats or {}, preview.after.stats or {} } do
		for key in stats do
			if not seen[key] then
				seen[key] = true
				table.insert(keys, key)
			end
		end
	end
	table.sort(keys)
	for _, key in keys do
		local a, b = (preview.before.stats or {})[key], (preview.after.stats or {})[key]
		if a ~= b then
			table.insert(
				lines,
				Text.format(
					"Ui.Inventory.Preview.Stat",
					{ stat = StatNames.label(key), before = tostring(a or 0), after = tostring(b or 0) }
				)
			)
		end
	end
	return lines
end

local ACCENT_OF_LEVEL = InventoryGrid.LevelColors

local function itemInspector(panel: Frame, state: State, found: Found, touch: boolean)
	local item = found.item
	local inv = state.inventory or {}
	local template = templateOf(item)
	local location = found.location
	local card = ItemCard.basic(item, ItemCardView.ctx(inv, cardLocation(location)))
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	line(panel, card.name, nextOrder(), 15, Ui.rarityColor(card.rarity), true)
	local facts = {
		card.rarity,
		Text.get(`Loot.Purpose.{card.purpose}`),
	}
	if template and not card.unknown then
		table.insert(facts, Text.format("Ui.Inventory.Tier", { tier = template.tier }))
	end
	if item.c and template and template.kind == "Valuable" then
		table.insert(facts, ItemRules.conditionOf(item))
	end
	line(panel, table.concat(facts, " · "), nextOrder(), 12, Ui.Colors.Muted)
	local badges: { string } = {}
	for _, key in card.badges do
		table.insert(badges, Text.get(key))
	end
	if #badges > 0 then
		line(panel, table.concat(badges, " · "), nextOrder(), 12, Ui.Colors.Gold)
	end
	-- where it is and what death / arrest would do
	local fate = InventoryLayout.fate(location, item, InventoryScreen.fateCtx(state))
	line(panel, Text.get(`Ui.Inventory.Where.{location}`), nextOrder(), 13)
	line(
		panel,
		Text.format("Ui.Inventory.Fate", {
			death = Text.get(`Ui.Inventory.Death.{fate.death}`),
			arrest = Text.get(`Ui.Inventory.Arrest.{fate.arrest}`),
		}),
		nextOrder(),
		12,
		ACCENT_OF_LEVEL[fate.level]
	)
	local slots = ItemRules.slotsOf(item)
	if slots > 1 then
		line(panel, Text.format("Ui.Inventory.Size", { slots = slots }), nextOrder(), 12, Ui.Colors.Muted)
	end
	-- restrictions
	if item.bound then
		line(panel, Text.get("Ui.Inventory.Rule.Bound"), nextOrder(), 12, Ui.Colors.Muted)
	end
	if card.unknown then
		line(panel, Text.get("Ui.Inventory.Rule.Unidentified"), nextOrder(), 12, Ui.Colors.Muted)
	end
	if item.lk then
		line(panel, Text.get("Ui.Inventory.Rule.Locked"), nextOrder(), 12, Ui.Colors.Muted)
	end
	if template and template.hands then
		line(panel, Text.get("Ui.Inventory.Rule.Hands"), nextOrder(), 12, Ui.Colors.Muted)
	end
	if template and template.kind == "Spell" and template.spellId and state.spellbook then
		local learned = table.find(state.spellbook.learned or {}, template.spellId) ~= nil
		line(
			panel,
			Text.get(if learned then "Ui.Inventory.Rule.TomeKnown" else "Ui.Inventory.Rule.TomeNew"),
			nextOrder(),
			12,
			Ui.Colors.Muted
		)
	end
	-- the known details (stats, modifiers incl. curses, uses, collections)
	local details = ItemCardView.advancedText(item, ItemCardView.ctx(inv, cardLocation(location)))
	if details ~= "" then
		line(panel, details, nextOrder(), 12)
	end
	-- comparison with what you wear
	local unlocked = inv.spellSlots or PlayerConfig.BaseSpellSlots
	local equippable = template ~= nil and InventoryLayout.EquipKinds[template.kind] == true and not card.unknown
	if equippable and location ~= "Equipped" then
		local current = InventoryLayout.equippedFor(inv.equipped, item, unlocked)
		line(
			panel,
			if current
				then Text.format("Ui.Inventory.CompareWith", { name = itemName(current) })
				else Text.get("Ui.Inventory.CompareEmpty"),
			nextOrder(),
			13,
			Ui.Colors.Gold,
			true
		)
		for _, text in ItemCardView.compareLines(current, item) do
			line(panel, text, nextOrder(), 12)
		end
		local preview = state.preview
		if preview and preview.uid == item.uid then
			for _, text in previewLines(preview) do
				line(panel, text, nextOrder(), 12, Ui.Colors.Info)
			end
		end
	end
	-- actions
	local ctx = InventoryScreen.actionCtx(state)
	local actions = InventoryLayout.actions(location, item, ctx)
	local grid = buttonGrid(panel, nextOrder(), touch)
	local count = 0
	local function add(text: string, onClick: () -> (), color: Color3?)
		count += 1
		actionButton(grid, text, count, onClick, color)
	end
	for _, action in actions do
		if action == "Equip" and template and template.kind == "Spell" then
			for index = 1, unlocked do
				add(Text.format("Ui.Inventory.Action.EquipSlot", { index = index }), function()
					act(state, "Equip", found, panel, index)
				end, Ui.Colors.Good)
			end
		else
			local confirming = state.confirm == `{action}:{item.uid}`
			add(
				Text.get(if confirming then `Ui.Inventory.Action.{action}Confirm` else `Ui.Inventory.Action.{action}`),
				function()
					act(state, action, found, panel)
				end,
				if action == "Drop" then Ui.Colors.Bad elseif action == "Equip" then Ui.Colors.Good else nil
			)
		end
	end
	if equippable and location == "Stash" and not inv.inRun and placeKind() ~= "Map" then
		add(Text.get("Ui.Inventory.Action.Compare"), function()
			Net.get("RequestEquipPreview")
				:FireServer(item.uid, template.kind, InventoryLayout.firstFreeSpellSlot(inv.equipped, unlocked))
		end, Ui.Colors.Info)
	end
	if ItemCardView.enabled() and not card.unknown then
		local favorite = ItemCardView.isFavorite(item)
		add(Text.get(if favorite then "Ui.Inventory.Action.Unfavorite" else "Ui.Inventory.Action.Favorite"), function()
			ItemCardView.setFavorite(item, not favorite)
		end)
	end
	if count == 0 then
		grid:Destroy()
		local why = if location == "Stash" or location == "Eternal"
			then "Ui.Inventory.NoActions.Hub"
			elseif location == "Equipped" then "Ui.Inventory.NoActions.Run"
			else "Ui.Inventory.NoActions.Other"
		line(panel, Text.get(why), nextOrder(), 12, Ui.Colors.Muted)
	end
end

local function fits(item: any, kind: string): boolean
	local template = Items[item.id]
	return template ~= nil and template.kind == kind and not Identification.isUnidentified(item)
end

local function slotInspector(panel: Frame, state: State, kind: string, index: number, touch: boolean)
	local inv = state.inventory or {}
	local unlocked = inv.spellSlots or PlayerConfig.BaseSpellSlots
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	if kind == "Spell" and index > unlocked then
		line(panel, Text.format("Ui.Inventory.Locked.Title", { index = index }), nextOrder(), 15, Ui.Colors.Gold, true)
		local lock, research = InventoryLayout.lockReason(index)
		line(
			panel,
			if lock == "Research"
				then Text.format("Ui.Inventory.Locked.Research", { research = research or "" })
				else Text.get("Ui.Inventory.Locked.Entitlement"),
			nextOrder(),
			13
		)
		return
	end
	local title = if kind == "Spell"
		then Text.format("Ui.Inventory.EmptySpell", { index = index })
		else Text.format("Ui.Inventory.EmptySlot", { slot = slotLabel(kind) })
	line(panel, title, nextOrder(), 15, Ui.Colors.Gold, true)
	line(panel, Text.get(`Ui.Inventory.SlotHow.{kind}`), nextOrder(), 13)
	-- what you own that fits here and can be equipped now
	local source = if inv.inRun then inv.carried else inv.stash
	local reachable = inv.inRun or placeKind() ~= "Map"
	local grid: Frame? = nil
	local count = 0
	for _, item in source or {} do
		if count >= 8 then
			break
		end
		if fits(item, kind) and reachable then
			if not grid then
				line(panel, Text.get("Ui.Inventory.FitsHere"), nextOrder(), 12, Ui.Colors.Muted)
				grid = buttonGrid(panel, nextOrder(), touch)
			end
			count += 1
			actionButton(grid :: Frame, itemName(item), count, function()
				state.inventoryController:Equip(item.uid, kind, index)
			end, Ui.rarityColor(ItemRules.rarityOf(item)))
		end
	end
	if count == 0 then
		line(panel, Text.get("Ui.Inventory.NothingFits"), nextOrder(), 12, Ui.Colors.Muted)
	end
end

-- `inline` = drawn under the grid that holds the selected item; the one beside
-- the doll shows equipped items and slots only, so the inspector is always on
-- screen next to what was selected
local function inspector(
	parent: Frame,
	state: State,
	x: number,
	y: number,
	width: number,
	touch: boolean,
	inline: boolean?
)
	local panel = Instance.new("Frame")
	panel.Name = "Inspector"
	panel.BackgroundColor3 = Ui.Colors.PanelLight
	panel.BackgroundTransparency = 0.2
	panel.BorderSizePixel = 0
	panel.Position = UDim2.fromOffset(x, y)
	panel.Size = UDim2.fromOffset(width, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.Parent = panel
	vertical(panel, 4)
	local selection = state.selection
	local found = selection and selection.uid and InventoryScreen.find(state, selection.uid)
	if found and not inline and found.location ~= "Equipped" then
		found = nil
	end
	if found then
		itemInspector(panel, state, found, touch)
	elseif selection and selection.slotKind then
		slotInspector(panel, state, selection.slotKind, selection.slotIndex or 1, touch)
	else
		line(panel, Text.get("Ui.Inventory.Inspect"), 1, 15, Ui.Colors.Gold, true)
		line(panel, Text.get("Ui.Inventory.InspectHow"), 2, 13, Ui.Colors.Muted)
	end
end

---------------------------------------------------------------------------
-- Grids
---------------------------------------------------------------------------

local function gridSection(
	kit: MenuKit.Kit,
	state: State,
	title: string,
	note: string?,
	items: { any },
	capacity: number,
	sized: boolean,
	location: string,
	showEmpty: boolean,
	touch: boolean
)
	kit.heading(title)
	if note then
		kit.text(note, true)
	end
	if #items == 0 and not showEmpty then
		kit.empty(Text.get("Ui.Inventory.EmptyList"))
		return
	end
	-- [DEFAULT] (0.48 amendment) cells wide enough for a two-line name at 12 px
	local cell = if touch then 64 else 56
	local cellWidth = if touch then 112 else 100
	local gap = 6
	local columns = InventoryGrid.columns(kit.width() - 8, cellWidth, gap)
	-- big unsized stores (stash, vault) show one spare row, not every free cell:
	-- the heading already says how many slots are left
	local shown = if showEmpty then capacity else 0
	if not sized and shown > columns * 2 then
		shown = math.min(shown, math.max(columns, math.ceil((#items + 1) / columns) * columns))
	end
	local grid = InventoryLayout.pack(items, shown, columns, sized)
	local ctx = InventoryScreen.fateCtx(state)
	local canvas = kit.canvas(InventoryGrid.height(grid.rows, { cell = cell, gap = gap }))
	InventoryGrid.draw(canvas, grid, {
		cell = cell,
		cellWidth = cellWidth,
		gap = gap,
		name = `Grid{location}`,
		selectedUid = state.selection and state.selection.uid,
		levelOf = function(item: any): string?
			return InventoryLayout.fate(location, item, ctx).level
		end,
		markOf = markOf,
		onSelect = function(item: any)
			choose(state, { uid = item.uid })
		end,
	})
	-- the selected item's inspector opens right under its grid
	local selection = state.selection
	local found = selection and selection.uid and InventoryScreen.find(state, selection.uid)
	if found and found.location == location then
		inspector(kit.canvas(nil), state, 0, 0, kit.width() - 8, touch, true)
	end
end

local function legend(kit: MenuKit.Kit)
	local canvas = kit.canvas(nil)
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(200, 18)
	layout.CellPadding = UDim2.fromOffset(8, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = canvas
	for index, level in { "Safe", "Guarded", "Insured", "Free", "AtRisk", "Pending" } do
		local entry = Instance.new("Frame")
		entry.BackgroundTransparency = 1
		entry.LayoutOrder = index
		entry.Parent = canvas
		local swatch = Instance.new("Frame")
		swatch.BorderSizePixel = 0
		swatch.BackgroundColor3 = InventoryGrid.LevelColors[level]
		swatch.Size = UDim2.fromOffset(14, 6)
		swatch.Position = UDim2.fromOffset(0, 6)
		swatch.Parent = entry
		Ui.label(
			entry,
			Text.get(`Ui.Inventory.Level.{level}`),
			UDim2.new(1, -20, 1, 0),
			UDim2.fromOffset(20, 0),
			11,
			Ui.Colors.Muted
		)
	end
	kit.text(Text.get("Ui.Inventory.MarksLegend"), true)
end

local function stashFilter(state: State): ItemCard.Filter?
	local index = state.filter
	if index <= 1 then
		return nil
	end
	return { purpose = ItemCard.Purposes[index - 1] }
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

function InventoryScreen.draw(kit: MenuKit.Kit, state: State)
	local inv = state.inventory
	if not inv then
		kit.empty(Text.get("Ui.Inventory.Loading"))
		return
	end
	local touch = isTouch()
	local width = kit.width() - 8
	local narrow = width < 640
	statusCard(kit, state)

	-- equipment doll + inspector
	local canvas = kit.canvas(nil)
	canvas.Name = "Equipment"
	local dollWidth = if narrow then math.min(width, 440) else math.min(430, math.floor(width * 0.5))
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(dollWidth, 0)
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.Parent = canvas
	local dollHeight = equipment(holder, state, dollWidth, touch)
	holder.Size = UDim2.fromOffset(dollWidth, dollHeight)
	holder.AutomaticSize = Enum.AutomaticSize.None
	-- side column (below the doll on narrow screens): numbers, then the inspector
	local column = Instance.new("Frame")
	column.Name = "Side"
	column.BackgroundTransparency = 1
	column.Position = if narrow then UDim2.fromOffset(0, dollHeight + 10) else UDim2.fromOffset(dollWidth + 14, 0)
	column.Size = UDim2.fromOffset(if narrow then width else width - dollWidth - 14, 0)
	column.AutomaticSize = Enum.AutomaticSize.Y
	column.Parent = canvas
	vertical(column, 8)
	local card = statsCard(column)
	vertical(card, 3)
	line(card, Text.get("Ui.Inventory.StatsTitle"), 1, 15, Ui.Colors.Gold, true)
	-- one figure per line: a dot-joined line wraps mid-value in a narrow column
	local order = 1
	for _, text in statsText(state) do
		for _, figure in string.split(text, " · ") do
			order += 1
			line(card, figure, order, 13, Ui.Colors.Text)
		end
	end
	line(card, Text.get("Ui.Inventory.GearScoreHow"), 20, 12, Ui.Colors.Muted)
	local all = Ui.button(
		card,
		Text.get("Ui.Inventory.AllStats"),
		UDim2.fromOffset(150, if touch then 34 else 28),
		function()
			Net.get("RequestStatSheet"):FireServer() -- the stat sheet opens (StatSheetController)
		end
	)
	all.LayoutOrder = 30
	inspector(column, state, 0, 0, column.Size.X.Offset, touch)
	local panel = column:FindFirstChild("Inspector") :: GuiObject?
	if panel then
		panel.LayoutOrder = 2
	end

	-- the bag: carried on an expedition, packed for the next one in a hub
	local carry = InventoryLayout.carry(inv)
	if inv.inRun then
		gridSection(
			kit,
			state,
			Text.format("Ui.Inventory.Grid.Carried", { used = carry.used, total = carry.total }),
			Text.get("Ui.Inventory.Grid.CarriedNote"),
			inv.carried or {},
			carry.total,
			true,
			"Carried",
			true,
			touch
		)
	else
		gridSection(
			kit,
			state,
			Text.format("Ui.Inventory.Grid.Packed", { used = carry.used, total = carry.total }),
			Text.get("Ui.Inventory.Grid.PackedNote"),
			inv.packed or {},
			carry.total,
			true,
			"Packed",
			true,
			touch
		)
	end
	local storage = state.storage
	if storage then
		gridSection(
			kit,
			state,
			Text.format("Ui.Inventory.Grid.Pouch", { count = #(storage.pouch or {}), slots = storage.pouchSlots or 0 }),
			Text.get("Ui.Storage.PouchHow"),
			storage.pouch or {},
			storage.pouchSlots or 0,
			false,
			"Pouch",
			true,
			touch
		)
	end
	-- the stash: a grid in a hub; on an expedition it is shown as left at home
	local reachable = not inv.inRun and placeKind() ~= "Map"
	local filter = stashFilter(state)
	local stash: { any } = {}
	for _, item in inv.stash or {} do
		if not filter or ItemCard.matches(item, filter, {}) then
			table.insert(stash, item)
		end
	end
	kit.row(
		Text.format("Ui.Inventory.Filter", {
			filter = if filter then Text.get(`Loot.Purpose.{filter.purpose}`) else Text.get("Ui.Inventory.FilterAll"),
		}),
		Text.get("Ui.Inventory.FilterNext"),
		function()
			state.filter = state.filter % (#ItemCard.Purposes + 1) + 1
			state.changed()
		end
	)
	gridSection(
		kit,
		state,
		Text.format(
			if reachable then "Ui.Inventory.Grid.Stash" else "Ui.Inventory.Grid.StashAway",
			{ count = #(inv.stash or {}), slots = inv.stashSlots or 0 }
		),
		if reachable then Text.get("Ui.Inventory.Grid.StashNote") else Text.get("Ui.Inventory.Grid.AwayNote"),
		stash,
		inv.stashSlots or 0,
		false,
		"Stash",
		reachable and filter == nil,
		touch
	)
	if storage then
		gridSection(
			kit,
			state,
			Text.format(
				if reachable then "Ui.Inventory.Grid.Eternal" else "Ui.Inventory.Grid.EternalAway",
				{ count = #(storage.eternal or {}), slots = storage.eternalSlots or 0 }
			),
			Text.get("Ui.Storage.VaultHow"),
			storage.eternal or {},
			storage.eternalSlots or 0,
			false,
			"Eternal",
			reachable,
			touch
		)
	end
	if #(inv.recovery or {}) > 0 then
		gridSection(
			kit,
			state,
			Text.format("Ui.Inventory.Grid.Recovery", { count = #inv.recovery }),
			Text.get("Ui.Inventory.Grid.RecoveryNote"),
			inv.recovery,
			0,
			false,
			"Recovery",
			false,
			touch
		)
		if reachable then
			kit.row(Text.get("Ui.Inventory.ClaimAllHow"), Text.get("Ui.Inventory.ClaimAll"), function()
				Net.get("RequestRecoveryClaim"):FireServer("all")
			end)
		end
	end
	kit.heading(Text.get("Ui.Inventory.LegendTitle"))
	legend(kit)
	-- the secondary sections of Items
	kit.heading(Text.get("Ui.Inventory.More"))
	kit.go(Text.get("Ui.Inventory.GoStorage"), "Items", "Storage")
	kit.go(Text.get("Ui.Inventory.GoEnhance"), "Items", "Enhance")
	kit.go(Text.get("Ui.Inventory.GoTrade"), "Items", "Trade")
	kit.go(Text.get("Ui.Inventory.GoSpells"), "Spells", "Spellbook")
end

-- Clears a selection whose item went away (moved, sold, lost).
function InventoryScreen.prune(state: State)
	local selection = state.selection
	if selection and selection.uid and not InventoryScreen.find(state, selection.uid) then
		state.selection = nil
		state.confirm = nil
	end
end

-- Opens the page on an item (e.g. from the spell screen).
function InventoryScreen.focus(state: State, uid: string)
	state.selection = { uid = uid }
	Nav.open("Items", "Inventory")
end

return InventoryScreen
