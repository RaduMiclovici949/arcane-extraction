--!strict
-- Tavern screen (display + intent only): stash, equipped gear, the bag you
-- pack for the next run, and the map list with gear score brackets.
-- Every button just sends a Request*; the server decides.
-- Toggle with the "Tavern" button or the B key.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Maps = require(Shared.Config.Maps)
local PlayerConfig = require(Shared.Config.Player)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local TavernController = {}
local InventoryController

local RequestJoinMap = Net.get("RequestJoinMap")
local RequestClaim = Net.get("RequestClaim")

local ROW_HEIGHT = 28

function TavernController:Init(registry)
	InventoryController = registry.InventoryController
end

local function itemName(item: any): string
	local template = Items[item.id]
	local name = if template then template.displayName else item.id
	if item.bound then
		name ..= " (bound)"
	end
	return name
end

-- A row: colored item name on the left, action buttons on the right.
local function itemRow(list: Instance, order: number, item: any, actions: { { text: string, onClick: () -> () } })
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, ROW_HEIGHT)
	row.BackgroundColor3 = Ui.Colors.PanelLight
	row.BorderSizePixel = 0
	row.LayoutOrder = order
	row.Parent = list
	Instance.new("UICorner").Parent = row

	local buttonWidth = 58
	local nameLabel = Ui.label(row, itemName(item), UDim2.new(1, -(#actions * (buttonWidth + 4)) - 12, 1, 0), UDim2.fromOffset(8, 0), 13, Ui.TierColors[item.tier] or Ui.Colors.Text)
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.TextWrapped = false
	for i, action in actions do
		local button = Ui.button(row, action.text, UDim2.fromOffset(buttonWidth, ROW_HEIGHT - 6), action.onClick)
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -4 - (i - 1) * (buttonWidth + 4), 0.5, 0)
		button.TextSize = 11
	end
end

local function column(parent: Instance, title: string, x: number, width: number): (ScrollingFrame, TextLabel)
	local header = Ui.label(parent, title, UDim2.fromOffset(width, 22), UDim2.fromOffset(x, 44), 16)
	header.Font = Enum.Font.GothamBold
	local list = Ui.list(parent, UDim2.new(0, width, 1, -80), UDim2.fromOffset(x, 70))
	return list, header
end

function TavernController:Start()
	local gui = Ui.screen("Tavern", 6)

	local window = Ui.panel(gui, UDim2.fromOffset(900, 440), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	window.Visible = true
	local title = Ui.label(window, "Wizard's Tavern", UDim2.new(1, -20, 0, 30), UDim2.fromOffset(12, 8), 22)
	title.Font = Enum.Font.GothamBlack
	local goldLabel = Ui.label(window, "", UDim2.fromOffset(120, 30), UDim2.new(1, -132, 0, 8), 18, Ui.Colors.Gold)
	goldLabel.TextXAlignment = Enum.TextXAlignment.Right

	-- Free claims (bound gear), top bar. Text shows a live cooldown.
	local claimButtons: { [string]: TextButton } = {}
	local claimsReadyAt: { [string]: number } = {}
	for i, claimId in PlayerConfig.ClaimOrder do
		local button = Ui.button(window, "", UDim2.fromOffset(190, 30), function()
			RequestClaim:FireServer(claimId)
		end, Color3.fromRGB(60, 90, 140))
		button.Position = UDim2.fromOffset(220 + (i - 1) * 198, 8)
		claimButtons[claimId] = button
	end
	local function refreshClaimButtons()
		local now = workspace:GetServerTimeNow()
		for claimId, button in claimButtons do
			local claim = PlayerConfig.FreeClaims[claimId]
			local wait = (claimsReadyAt[claimId] or 0) - now
			if wait > 0 then
				local s = math.ceil(wait)
				button.Text = string.format("%s  %d:%02d", claim.displayName, s // 60, s % 60)
				button.BackgroundColor3 = Ui.Colors.PanelLight
			else
				button.Text = `Claim {claim.displayName} (free)`
				button.BackgroundColor3 = Color3.fromRGB(60, 90, 140)
			end
		end
	end
	task.spawn(function()
		while true do
			refreshClaimButtons()
			task.wait(1)
		end
	end)

	local stashList, stashHeader = column(window, "Stash", 12, 300)
	local equippedList = column(window, "Equipped", 324, 270)
	local packedList, packedHeader = column(window, "Bag for next run", 324, 270)
	local mapsList, mapsHeader = column(window, "Maps", 606, 282)

	-- Equipped (top half) and packed bag (bottom half) share the middle column
	equippedList.Size = UDim2.new(0, 270, 0, 140)
	packedHeader.Position = UDim2.fromOffset(324, 220)
	packedList.Position = UDim2.fromOffset(324, 246)
	packedList.Size = UDim2.new(0, 270, 1, -256)

	local toggle = Ui.button(gui, "Tavern (B)", UDim2.fromOffset(110, 34), function()
		window.Visible = not window.Visible
	end)
	toggle.Position = UDim2.fromOffset(12, 60)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.B then
			window.Visible = not window.Visible
		end
	end)

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	local function refreshGold()
		goldLabel.Text = `Gold: {LocalPlayer:GetAttribute("Gold") or 0}`
	end
	LocalPlayer:GetAttributeChangedSignal("Gold"):Connect(refreshGold)
	refreshGold()

	local function refreshMaps(gearScore: number)
		Ui.clearRows(mapsList)
		mapsHeader.Text = `Maps  (your gear score: {gearScore})`
		for i, mapId in Maps.Order do
			local map = Maps.ById[mapId]
			local allowed = gearScore >= map.gearScore.min and gearScore <= map.gearScore.max
			local row = Ui.panel(mapsList, UDim2.new(1, -8, 0, 64), UDim2.new())
			row.BackgroundColor3 = Ui.Colors.PanelLight
			row.LayoutOrder = i
			Ui.label(row, map.displayName, UDim2.new(1, -110, 0, 24), UDim2.fromOffset(10, 6), 15).Font = Enum.Font.GothamBold
			Ui.label(row, `Gear score {map.gearScore.min}-{map.gearScore.max}  ·  up to {map.maxPlayers} players`, UDim2.new(1, -110, 0, 30), UDim2.fromOffset(10, 30), 12, Ui.Colors.Muted)
			local join = Ui.button(row, if allowed then "Join" else "Locked", UDim2.fromOffset(86, 40), function()
				RequestJoinMap:FireServer(mapId)
			end, if allowed then Color3.fromRGB(40, 120, 60) else nil)
			join.AnchorPoint = Vector2.new(1, 0.5)
			join.Position = UDim2.new(1, -10, 0.5, 0)
		end
	end

	InventoryController:OnChanged(function(snapshot)
		-- Stash: equip spells to a slot, equip armor/bag, pack anything
		Ui.clearRows(stashList)
		stashHeader.Text = `Stash  {#snapshot.stash}/{snapshot.stashSlots}`
		for i, item in snapshot.stash do
			local template = Items[item.id]
			local actions = {}
			if template and template.kind == "Spell" then
				for slot = PlayerConfig.SpellSlots, 1, -1 do
					table.insert(actions, { text = `Slot {slot}`, onClick = function()
						InventoryController:Equip(item.uid, "Spell", slot)
					end })
				end
			elseif template and (template.kind == "Armor" or template.kind == "Bag") then
				table.insert(actions, { text = "Equip", onClick = function()
					InventoryController:Equip(item.uid, template.kind, 1)
				end })
			end
			table.insert(actions, 1, { text = "Pack", onClick = function()
				InventoryController:Pack(item.uid)
			end })
			itemRow(stashList, i, item, actions)
		end

		claimsReadyAt = snapshot.claimsReadyAt or {}
		refreshClaimButtons()

		-- Equipped: each slot, "empty" when nothing is equipped
		Ui.clearRows(equippedList)
		local order = 0
		local function slotRow(label: string, item: any, kind: string, index: number)
			order += 1
			if item then
				itemRow(equippedList, order, { id = item.id, tier = item.tier, bound = item.bound }, {
					{ text = "Remove", onClick = function()
						InventoryController:Unequip(kind, index)
					end },
				})
			else
				local empty = Ui.label(equippedList, `{label}: empty`, UDim2.new(1, -8, 0, ROW_HEIGHT), nil, 13, Ui.Colors.Muted)
				empty.LayoutOrder = order
			end
		end
		for slot = 1, PlayerConfig.SpellSlots do
			slotRow(`Spell {slot}`, snapshot.equipped.Spells[slot], "Spell", slot)
		end
		slotRow("Armor", snapshot.equipped.Armor, "Armor", 1)
		slotRow("Bag", snapshot.equipped.Bag, "Bag", 1)

		-- Packed bag for the next run
		Ui.clearRows(packedList)
		packedHeader.Text = `Bag for next run  {#snapshot.packed}/{snapshot.bagSlots}`
		for i, item in snapshot.packed do
			itemRow(packedList, i, item, {
				{ text = "Unpack", onClick = function()
					InventoryController:Unpack(item.uid)
				end },
			})
		end
		if #snapshot.packed == 0 then
			Ui.label(packedList, "Pack valuables here to sell them in a map.", UDim2.new(1, -8, 0, 36), nil, 12, Ui.Colors.Muted)
		end

		refreshMaps(snapshot.gearScore)
	end)
end

return TavernController
