--!strict
-- Windows for the house building stations (UPDATE_0.2 WP5), display +
-- intent only. Each needs that building; the server checks.
--   Workshop      : CraftingWindow (Workshop recipes + salvage, +25%)
--   Cauldron      : CraftingWindow (Cauldron recipes)
--   Enchanting    : reroll the trait of an armor / trinket in your stash
--   BroomShed     : WardrobeWindow (broom skin, trail)
--   Wardrobe      : WardrobeWindow (hat, dye, title, aura)
--   TeleportCircle: MapBoardWindow (join a map from home)
--   Observatory   : today's prophecy for each map (Util/Prophecy)
--   PracticeYard  : pick up to 4 spells you own; casting is free here
--   HouseOffice furniture lives here too (the "Furniture" station)
-- Kept apart from HomeController so neither grows into a god-object.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local Maps = require(Shared.Config.Maps)
local Spells = require(Shared.Config.Spells)
local Traits = require(Shared.Config.Traits)
local Crafting = require(Shared.Config.Crafting)
local Furniture = require(Shared.Config.Furniture)
local PlayerConfig = require(Shared.Config.Player)
local MapBuildings = require(Shared.Config.MapBuildings)
local ItemRules = require(Shared.Util.ItemRules)
local Prophecy = require(Shared.Util.Prophecy)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)
local Stations = require(Util.Stations)
local CraftingWindow = require(Util.CraftingWindow)
local WardrobeWindow = require(Util.WardrobeWindow)
local MapBoardWindow = require(Util.MapBoardWindow)

local LocalPlayer = Players.LocalPlayer

local HomeStationsController = {}
local InventoryController: any

function HomeStationsController:Init(registry)
	InventoryController = registry.InventoryController
end

local function buildEnchanting(stations: Stations.Manager)
	local body = stations:window("Enchanting", "Enchanting Table", Vector2.new(560, 380))
	local cost = Crafting.Enchant
	Ui.label(
		body,
		Text.format(
			"Ui.HomeStations.RerollAnArmorsOr",
			{ essence = cost.essence, gem = cost.gem, goldPerTier = cost.goldPerTier }
		),
		UDim2.new(1, 0, 0, 34),
		UDim2.new(),
		13,
		Ui.Colors.Muted
	)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -40), UDim2.fromOffset(0, 40))
	InventoryController:OnChanged(function(snapshot: any)
		Ui.clearRows(list)
		local order = 0
		for _, item in snapshot.stash do
			local template = Items[item.id]
			if template and (template.kind == "Armor" or template.kind == "Trinket") then
				order += 1
				local trait = Traits[ItemRules.traitOf(item) or ""]
				local text = `{template.displayName}  ·  {if trait then trait.description else "no trait"}`
				ItemUi.row(list, order, text, ItemUi.colorOf(item), {
					{
						text = "Reroll",
						onClick = function()
							Net.get("RequestEnchant"):FireServer(item.uid)
						end,
					},
				}, 64)
			end
		end
		if order == 0 then
			Ui.label(list, Text.get("Ui.HomeStations.PutAnArmorOr"), UDim2.new(1, -8, 0, 24), nil, 12, Ui.Colors.Muted)
		end
	end)
end

local function buildObservatory(stations: Stations.Manager)
	local body = stations:window("Observatory", "Observatory", Vector2.new(460, 220))
	local text = Ui.label(body, "", UDim2.fromScale(1, 1), UDim2.new(), 15)
	local function refresh()
		local day = Prophecy.dayNumber(os.time())
		local lines = { "Tonight's stars say (+1 loot roll in these buildings today):" }
		for _, mapId in Maps.Order do
			local buildingType = Prophecy.blessedBuilding(mapId, day)
			local def = MapBuildings[buildingType]
			table.insert(lines, `{Maps.ById[mapId].displayName}: {if def then def.displayName else buildingType}`)
		end
		text.Text = table.concat(lines, "\n")
	end
	refresh()
	task.spawn(function()
		while true do
			task.wait(60)
			refresh()
		end
	end)
end

local function buildPractice(stations: Stations.Manager)
	local body = stations:window("PracticeYard", "Practice Yard", Vector2.new(520, 400))
	Ui.label(
		body,
		Text.format("Ui.HomeStations.PickUpToSpells", { MaxSpellSlots = PlayerConfig.MaxSpellSlots }),
		UDim2.new(1, 0, 0, 34),
		UDim2.new(),
		13,
		Ui.Colors.Muted
	)
	local picked: { string } = {}
	local list = Ui.list(body, UDim2.new(1, 0, 1, -84), UDim2.fromOffset(0, 40))
	local load = Ui.button(body, Text.get("Ui.HomeStations.LoadPickedSpells"), UDim2.fromOffset(170, 32), function()
		Net.get("RequestPracticeLoadout"):FireServer(picked)
	end, Color3.fromRGB(60, 110, 70))
	load.Position = UDim2.new(0, 0, 1, -36)
	local back = Ui.button(body, Text.get("Ui.HomeStations.BackToMyGear"), UDim2.fromOffset(150, 32), function()
		table.clear(picked)
		Net.get("RequestPracticeLoadout"):FireServer(nil)
	end)
	back.Position = UDim2.new(0, 180, 1, -36)
	local lastSnapshot: any = nil
	local function refresh()
		local snapshot = lastSnapshot
		if not snapshot then
			return
		end
		Ui.clearRows(list)
		local owned: { [string]: boolean } = {}
		local function add(item: any)
			local template = item and Items[item.id]
			if template and template.spellId then
				owned[template.spellId] = true
			end
		end
		for _, item in snapshot.stash do
			add(item)
		end
		for _, item in snapshot.equipped.Spells do
			add(item)
		end
		local ids: { string } = {}
		for id in owned do
			table.insert(ids, id)
		end
		table.sort(ids)
		for i, id in ids do
			local isPicked = table.find(picked, id) ~= nil
			ItemUi.row(list, i, `{Spells[id].displayName}{if isPicked then "  (picked)" else ""}`, Spells[id].color, {
				{
					text = if isPicked then "Drop" else "Pick",
					onClick = function()
						local index = table.find(picked, id)
						if index then
							table.remove(picked, index)
						elseif #picked < PlayerConfig.MaxSpellSlots then
							table.insert(picked, id)
						end
						refresh()
					end,
				},
			}, 56)
		end
	end
	InventoryController:OnChanged(function(snapshot: any)
		lastSnapshot = snapshot
		refresh()
	end)
end

local function buildFurniture(stations: Stations.Manager)
	local body = stations:window("Furniture", "Furniture", Vector2.new(480, 380))
	local list = Ui.list(body, UDim2.fromScale(1, 1), UDim2.new())
	Net.get("HomeSnapshot").OnClientEvent:Connect(function(home: any)
		Ui.clearRows(list)
		local owned = home.ownedFurniture or {}
		local order = 0
		for _, spot in Furniture.Spots do
			order += 1
			local current = Furniture.ById[(home.furniture or {})[spot] or ""]
			ItemUi.row(list, order, `{spot}: {if current then current.displayName else "empty"}`, Ui.Colors.Gold, {
				{
					text = "Clear",
					onClick = function()
						Net.get("RequestPlaceFurniture"):FireServer(spot, "")
					end,
				},
			}, 56)
			for _, id in owned do
				local def = Furniture.ById[id]
				if def and def.spot == spot then
					order += 1
					ItemUi.row(list, order, `   {def.displayName}`, def.color, {
						{
							text = "Place",
							onClick = function()
								Net.get("RequestPlaceFurniture"):FireServer(spot, id)
							end,
						},
					}, 56)
				end
			end
		end
		if #owned == 0 then
			Ui.label(
				list,
				Text.get("Ui.HomeStations.FindFurnitureBlueprintsAs"),
				UDim2.new(1, -8, 0, 24),
				nil,
				12,
				Ui.Colors.Muted
			).LayoutOrder =
				999
		end
	end)
end

function HomeStationsController:Start()
	local gui = Ui.screen("HomeStations", 6)
	local stations = Stations.new(gui)
	CraftingWindow.build(stations, InventoryController, {
		stationType = "Workshop",
		title = "Wand Workshop",
		where = { "Workshop" },
		salvage = true,
		salvageBonus = Crafting.workshopBonus,
	})
	CraftingWindow.build(stations, InventoryController, {
		stationType = "Cauldron",
		title = "Cauldron Hut",
		where = { "Cauldron" },
		salvage = false,
	})
	buildEnchanting(stations)
	WardrobeWindow.build(stations, "BroomShed", "Broom Shed", { "BroomSkin", "Trail" })
	WardrobeWindow.build(stations, "Wardrobe", "Wardrobe", { "Hat", "Dye", "Title", "Aura" })
	local refreshMaps = MapBoardWindow.build(stations, "TeleportCircle", "Teleport Circle")
	InventoryController:OnChanged(refreshMaps)
	buildObservatory(stations)
	buildPractice(stations)
	buildFurniture(stations)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	stations:start()
end

return HomeStationsController
