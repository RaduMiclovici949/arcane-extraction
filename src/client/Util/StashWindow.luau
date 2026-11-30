--!strict
-- The stash window (stash, equipped gear, bag for the next run), shared by
-- every lobby that has a "Stash" station. Display + intent only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local PlayerConfig = require(Shared.Config.Player)
local ItemRules = require(Shared.Util.ItemRules)
local Rarity = require(Shared.Config.Rarity)
local QolViews = require(script.Parent.Parent.QolViews)
local Ui = require(script.Parent.Ui)
local ItemUi = require(script.Parent.ItemUi)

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
	local sortModes: { "name" | "tier" | "rarityRank" | "value" } = { "name", "tier", "rarityRank", "value" }
	local sortLabels = { "Name", "Tier", "Rarity", "Sell value" }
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
	local stashList = Ui.list(body, UDim2.new(0, 330, 1, -64), UDim2.fromOffset(0, 64))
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
			}
			table.insert(rows, view)
		end
		local visible = QolViews.inventory(rows, {
			query = search.Text,
			sort = sortModes[sortIndex],
			descending = sortIndex > 1,
		})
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
			ItemUi.row(stashList, i, entry.name, ItemUi.colorOf(item), actions)
		end
	end

	search:GetPropertyChangedSignal("Text"):Connect(function()
		if latest then
			renderStash(latest)
		end
	end)
	inventory:OnChanged(function(snapshot: any)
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
