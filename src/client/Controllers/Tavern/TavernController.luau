--!strict
-- The Wizard's Tavern is a walkable lobby. Each station (tagged
-- "TavernStation", see Shared/Util/MapTags) gets a local ProximityPrompt that
-- opens its window:
--   Stash         : stash, equipped gear, bag for the next run
--   Quartermaster : free claims (starter kit, Frost Bolt)
--   MapBoard      : maps with gear score brackets
--   Shop          : buy gear with gold
-- Windows close when you walk away. Every button only sends a Request*; the
-- server decides. Display only.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Maps = require(Shared.Config.Maps)
local Shops = require(Shared.Config.Shops)
local Brooms = require(Shared.Config.Brooms)
local PlayerConfig = require(Shared.Config.Player)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local TavernController = {}
local InventoryController

local RequestJoinMap = Net.get("RequestJoinMap")
local RequestClaim = Net.get("RequestClaim")
local RequestBuy = Net.get("RequestBuy")
local RequestBuyBroom = Net.get("RequestBuyBroom")

local ROW_HEIGHT = 28
local PROMPT_DISTANCE = 14
local CLOSE_DISTANCE = 24

local STATION_TITLES = {
	Stash = "Stash",
	Quartermaster = "Free Gear",
	MapBoard = "Maps",
	Shop = "Shop",
}

type Window = { frame: Frame, body: Frame, station: BasePart? }

local windows: { [string]: Window } = {}
local openName: string? = nil
local latest: any = nil -- last inventory snapshot

function TavernController:Init(registry)
	InventoryController = registry.InventoryController
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function itemName(item: any): string
	local template = Items[item.id]
	local name = if template then template.displayName else item.id
	if item.bound then
		name ..= " (bound)"
	end
	return name
end

local function itemDetail(templateId: string): string
	local template = Items[templateId]
	if not template then
		return ""
	end
	if template.kind == "Armor" and template.plates then
		return `{template.plates} plate(s) · {template.plates * PlayerConfig.PlateHealth} HP`
	elseif template.kind == "Bag" and template.bagSlots then
		return `+{template.bagSlots} carry slots`
	elseif template.kind == "Consumable" and template.consumable then
		local c = template.consumable
		return if c.effect == "Heal" then `heals {c.amount} HP · {c.castTime}s cast` else `restores {c.amount} plate · {c.castTime}s cast`
	elseif template.kind == "Spell" then
		return "spell"
	end
	return ""
end

-- A row: colored item name on the left, action buttons on the right.
local function itemRow(list: Instance, order: number, text: string, tier: number, actions: { { text: string, onClick: () -> () } }, buttonWidth: number?)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, ROW_HEIGHT)
	row.BackgroundColor3 = Ui.Colors.PanelLight
	row.BorderSizePixel = 0
	row.LayoutOrder = order
	row.Parent = list
	Instance.new("UICorner").Parent = row

	local width = buttonWidth or 58
	local nameLabel = Ui.label(row, text, UDim2.new(1, -(#actions * (width + 4)) - 12, 1, 0), UDim2.fromOffset(8, 0), 13, Ui.TierColors[tier] or Ui.Colors.Text)
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.TextWrapped = false
	for i, action in actions do
		local button = Ui.button(row, action.text, UDim2.fromOffset(width, ROW_HEIGHT - 6), action.onClick)
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -4 - (i - 1) * (width + 4), 0.5, 0)
		button.TextSize = 11
	end
end

local function header(parent: Instance, text: string, x: number, y: number, width: number): TextLabel
	local label = Ui.label(parent, text, UDim2.fromOffset(width, 22), UDim2.fromOffset(x, y), 16)
	label.Font = Enum.Font.GothamBold
	return label
end

local function closeAll()
	for _, window in windows do
		window.frame.Visible = false
	end
	openName = nil
end

local function makeWindow(gui: ScreenGui, name: string, size: Vector2): Window
	local frame = Ui.panel(gui, UDim2.fromOffset(size.X, size.Y), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	frame.Visible = false
	local title = Ui.label(frame, STATION_TITLES[name] or name, UDim2.new(1, -60, 0, 30), UDim2.fromOffset(12, 8), 22)
	title.Font = Enum.Font.GothamBlack
	local close = Ui.button(frame, "X", UDim2.fromOffset(32, 32), closeAll)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 8)
	local body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(12, 44)
	body.Size = UDim2.new(1, -24, 1, -56)
	body.Parent = frame
	local window: Window = { frame = frame, body = body, station = nil }
	windows[name] = window
	return window
end

local function open(name: string, station: BasePart)
	closeAll()
	local window = windows[name]
	if not window then
		return
	end
	window.station = station
	window.frame.Visible = true
	openName = name
end

---------------------------------------------------------------------------
-- Windows
---------------------------------------------------------------------------

local function buildStash(gui: ScreenGui): (any) -> ()
	local window = makeWindow(gui, "Stash", Vector2.new(640, 420))
	local body = window.body
	local stashHeader = header(body, "Stash", 0, 0, 330)
	local stashList = Ui.list(body, UDim2.new(0, 330, 1, -28), UDim2.fromOffset(0, 28))
	header(body, "Equipped", 344, 0, 272)
	local equippedList = Ui.list(body, UDim2.fromOffset(272, 150), UDim2.fromOffset(344, 28))
	local packedHeader = header(body, "Bag for next run", 344, 186, 272)
	local packedList = Ui.list(body, UDim2.new(0, 272, 1, -214), UDim2.fromOffset(344, 214))

	return function(snapshot)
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
			itemRow(stashList, i, itemName(item), item.tier, actions)
		end

		Ui.clearRows(equippedList)
		local order = 0
		local function slotRow(label: string, item: any, kind: string, index: number)
			order += 1
			if item then
				itemRow(equippedList, order, itemName(item), item.tier, {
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

		Ui.clearRows(packedList)
		packedHeader.Text = `Bag for next run  {#snapshot.packed}/{snapshot.bagSlots}`
		for i, item in snapshot.packed do
			itemRow(packedList, i, itemName(item), item.tier, {
				{ text = "Unpack", onClick = function()
					InventoryController:Unpack(item.uid)
				end },
			})
		end
		if #snapshot.packed == 0 then
			Ui.label(packedList, "Pack scrolls to use in a map, or valuables to sell there.", UDim2.new(1, -8, 0, 36), nil, 12, Ui.Colors.Muted)
		end
	end
end

local function buildQuartermaster(gui: ScreenGui): () -> ()
	local window = makeWindow(gui, "Quartermaster", Vector2.new(420, 250))
	local body = window.body
	Ui.label(body, "Free gear is bound: it can't be sold and is lost if you die. Come back any time for a new starter kit.", UDim2.new(1, 0, 0, 40), UDim2.fromOffset(0, 0), 13, Ui.Colors.Muted)
	local buttons: { [string]: TextButton } = {}
	for i, claimId in PlayerConfig.ClaimOrder do
		local claim = PlayerConfig.FreeClaims[claimId]
		local names = {}
		for _, grant in claim.items do
			local template = Items[grant.templateId]
			table.insert(names, if template then template.displayName else grant.templateId)
		end
		local y = 48 + (i - 1) * 70
		Ui.label(body, table.concat(names, ", "), UDim2.new(1, -170, 0, 40), UDim2.fromOffset(0, y + 8), 13)
		local button = Ui.button(body, "", UDim2.fromOffset(160, 44), function()
			RequestClaim:FireServer(claimId)
		end)
		button.Position = UDim2.new(1, -160, 0, y)
		buttons[claimId] = button
	end
	-- Live cooldown text
	return function()
		local now = workspace:GetServerTimeNow()
		local readyAt = if latest then latest.claimsReadyAt or {} else {}
		for claimId, button in buttons do
			local claim = PlayerConfig.FreeClaims[claimId]
			local wait = (readyAt[claimId] or 0) - now
			if wait > 0 then
				local s = math.ceil(wait)
				button.Text = string.format("%s\n%d:%02d", claim.displayName, s // 60, s % 60)
				button.BackgroundColor3 = Ui.Colors.PanelLight
			else
				button.Text = `Claim {claim.displayName}`
				button.BackgroundColor3 = Color3.fromRGB(60, 90, 140)
			end
		end
	end
end

local function buildMapBoard(gui: ScreenGui): (any) -> ()
	local window = makeWindow(gui, "MapBoard", Vector2.new(420, 300))
	local body = window.body
	local scoreLabel = Ui.label(body, "", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 0), 14, Ui.Colors.Muted)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -28), UDim2.fromOffset(0, 28))
	return function(snapshot)
		Ui.clearRows(list)
		local gearScore = snapshot.gearScore
		scoreLabel.Text = `Your gear score: {gearScore}  (free bound gear counts 0)`
		for i, mapId in Maps.Order do
			local map = Maps.ById[mapId]
			local allowed = gearScore >= map.gearScore.min and gearScore <= map.gearScore.max
			local row = Ui.panel(list, UDim2.new(1, -8, 0, 64), UDim2.new())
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
end

local function buildShop(gui: ScreenGui)
	local window = makeWindow(gui, "Shop", Vector2.new(520, 420))
	local body = window.body
	Ui.label(body, "Bought gear goes to your stash. It counts toward gear score and is lost on death.", UDim2.new(1, 0, 0, 34), UDim2.fromOffset(0, 0), 13, Ui.Colors.Muted)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -40), UDim2.fromOffset(0, 40))
	for i, offer in Shops.Tavern do
		local template = Items[offer.templateId]
		if template then
			local detail = itemDetail(offer.templateId)
			local text = if detail ~= "" then `{template.displayName}  ·  {detail}` else template.displayName
			itemRow(list, i, text, template.tier, {
				{ text = `{offer.price} g`, onClick = function()
					RequestBuy:FireServer(offer.templateId)
				end },
			}, 72)
		end
	end

	-- Brooms: permanent, never lost. Rebuilt when OwnedBrooms changes.
	local broomHeader = Ui.label(list, "Brooms (permanent, never lost)", UDim2.new(1, -8, 0, 26), nil, 15)
	broomHeader.Font = Enum.Font.GothamBold
	broomHeader.LayoutOrder = 1000
	local broomRows: { Instance } = {}
	local function refreshBrooms()
		for _, row in broomRows do
			row:Destroy()
		end
		table.clear(broomRows)
		local owned = string.split((LocalPlayer:GetAttribute("OwnedBrooms") :: string?) or Brooms.Free, ",")
		for i, def in Brooms.List do
			local isOwned = table.find(owned, def.id) ~= nil
			local actions = {}
			if not isOwned then
				table.insert(actions, { text = `{def.price} g`, onClick = function()
					RequestBuyBroom:FireServer(def.id)
				end })
			end
			local text = `{def.displayName}  ·  speed {def.speed}` .. (if isOwned then "  ·  OWNED" else "")
			itemRow(list, 1000 + i, text, def.tier, actions, 72)
		end
		for _, child in list:GetChildren() do
			if child:IsA("Frame") and child.LayoutOrder > 1000 then
				table.insert(broomRows, child)
			end
		end
	end
	LocalPlayer:GetAttributeChangedSignal("OwnedBrooms"):Connect(refreshBrooms)
	refreshBrooms()
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local function addPrompt(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local stationType = instance:GetAttribute("Station")
	if typeof(stationType) ~= "string" or not STATION_TITLES[stationType] then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Open"
	prompt.ObjectText = STATION_TITLES[stationType]
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = instance
	prompt.Triggered:Connect(function()
		open(stationType, instance)
	end)
end

function TavernController:Start()
	local gui = Ui.screen("Tavern", 6)

	local goldPanel = Ui.panel(gui, UDim2.fromOffset(170, 36), UDim2.fromOffset(12, 60))
	local goldLabel = Ui.label(goldPanel, "", UDim2.new(1, -20, 1, 0), UDim2.fromOffset(10, 0), 18, Ui.Colors.Gold)

	local refreshStash = buildStash(gui)
	local refreshClaims = buildQuartermaster(gui)
	local refreshMaps = buildMapBoard(gui)
	buildShop(gui)

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	local function refreshGold()
		goldLabel.Text = `Gold: {LocalPlayer:GetAttribute("Gold") or 0}`
	end
	LocalPlayer:GetAttributeChangedSignal("Gold"):Connect(refreshGold)
	refreshGold()

	InventoryController:OnChanged(function(snapshot)
		latest = snapshot
		refreshStash(snapshot)
		refreshMaps(snapshot)
		refreshClaims()
	end)

	CollectionService:GetInstanceAddedSignal(MapTags.TavernStation):Connect(addPrompt)
	for _, instance in CollectionService:GetTagged(MapTags.TavernStation) do
		addPrompt(instance)
	end

	-- Live claim cooldowns + auto-close when walking away from the station
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.5 then
			return
		end
		elapsed = 0
		refreshClaims()
		local window = openName and windows[openName]
		local character = LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if window and window.station and root and (root.Position - window.station.Position).Magnitude > CLOSE_DISTANCE then
			closeAll()
		end
	end)
end

return TavernController
