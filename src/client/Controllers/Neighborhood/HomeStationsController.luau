--!strict
-- Windows for the house building stations (UPDATE_0.2 WP5), display +
-- intent only. Each needs that building; the server checks.
--   Workshop      : CraftingWindow (Workshop recipes + salvage, +25%)
--   Cauldron      : CraftingWindow (Cauldron recipes)
--   Enchanting    : reroll the trait of an armor / trinket in your stash
--                   (0.47 C02 GearProgression: secondaries only, runestone
--                   sockets, purification, masterwork projects)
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
local SocketRules = require(Shared.Util.SocketRules)
local CurseRules = require(Shared.Util.CurseRules)
local BossGearRules = require(Shared.Util.BossGearRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local GearProjects = require(Shared.Config.GearProjects)
local Prophecy = require(Shared.Util.Prophecy)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)
local Stations = require(Util.Stations)
local CraftingWindow = require(Util.CraftingWindow)
local WardrobeWindow = require(Util.WardrobeWindow)
local MapBoardWindow = require(Util.MapBoardWindow)
local CardGrid = require(Util.CardGrid)

local LocalPlayer = Players.LocalPlayer

local HomeStationsController = {}
local InventoryController: any

function HomeStationsController:Init(registry)
	InventoryController = registry.InventoryController
end

-- 0.47 C02 (GearProgression flag): the Enchanting Table becomes the gear
-- bench: reroll SECONDARY modifiers (the primary trait stays fixed), set or
-- remove a runestone (Config/Runestones), purify cursed gear, and the
-- masterwork projects (Config/GearProjects). Display + intent only.
local function gearRowText(item: any, template: any): string
	local trait = Traits[ItemRules.traitOf(item) or ""]
	local parts = { template.displayName, if trait then trait.description else Text.get("Ui.HomeStations.NoTrait") }
	local secondaries = {}
	for attribute, points in (item.s or {}) :: { [string]: number } do
		table.insert(secondaries, `{attribute} +{points}`)
	end
	if #secondaries > 0 then
		table.sort(secondaries)
		table.insert(parts, table.concat(secondaries, ", "))
	end
	local profile = SocketRules.profileOf(item)
	if profile then
		local key, values = SocketRules.describe(profile)
		table.insert(parts, Text.format("Ui.HomeStations.Socketed", { effect = Text.format(key, values) }))
	end
	local curse = CurseRules.equipmentText(item, Items)
	if curse then
		table.insert(parts, Text.format("Ui.HomeStations.Cursed", { text = curse }))
	end
	return table.concat(parts, "  ·  ")
end

-- The first stash runestone that fits `item` (nil = none).
local function fittingRune(snapshot: any, item: any): any?
	for _, candidate in snapshot.stash do
		if not SocketRules.canSocket(item, candidate) then
			return candidate
		end
	end
	return nil
end

local function buildEnchanting(stations: Stations.Manager)
	local gearOn = FeatureFlags.isEnabled("GearProgression")
	local body = stations:window("Enchanting", "Enchanting Table", Vector2.new(640, if gearOn then 520 else 380))
	local cost = Crafting.Enchant
	Ui.label(
		body,
		Text.format(
			if gearOn then "Ui.HomeStations.GearBench" else "Ui.HomeStations.RerollAnArmorsOr",
			{ essence = cost.essence, gem = cost.gem, goldPerTier = cost.goldPerTier }
		),
		UDim2.new(1, 0, 0, 34),
		UDim2.new(),
		13,
		Ui.Colors.Muted
	)
	local listHeight = if gearOn then UDim2.new(1, 0, 0.55, -40) else UDim2.new(1, 0, 1, -40)
	local list = Ui.list(body, listHeight, UDim2.fromOffset(0, 40))
	InventoryController:OnChanged(function(snapshot: any)
		Ui.clearRows(list)
		local order = 0
		for _, item in snapshot.stash do
			local template = Items[item.id]
			-- 0.47 E closure (FA-0.47-06): boss pieces can be Witness-attuned here
			local bossPiece = FeatureFlags.isEnabled("Bosses047") and BossGearRules.traitOf(item) ~= nil
			local fits = template
				and (
					template.kind == "Armor"
					or template.kind == "Trinket"
					or (gearOn and template.kind == "Wand")
					or bossPiece
				)
			if fits then
				order += 1
				local actions = {
					{
						text = Text.get("Ui.HomeStations.Reroll"),
						onClick = function()
							Net.get("RequestEnchant"):FireServer(item.uid)
						end,
					},
				}
				if gearOn then
					local rune = fittingRune(snapshot, item)
					if item.rs then
						table.insert(actions, {
							text = Text.get("Ui.HomeStations.RemoveRune"),
							onClick = function()
								Net.get("RequestUnsocket"):FireServer(item.uid)
							end,
						})
					elseif rune then
						table.insert(actions, {
							text = Text.get("Ui.HomeStations.SetRune"),
							onClick = function()
								Net.get("RequestSocket"):FireServer(item.uid, rune.uid)
							end,
						})
					end
					if CurseRules.equipmentEntry(item, Items) then
						table.insert(actions, {
							text = Text.get("Ui.HomeStations.Purify"),
							onClick = function()
								Net.get("RequestPurify"):FireServer(item.uid)
							end,
						})
					end
				end
				if bossPiece and not BossGearRules.isWitnessed(item) then
					table.insert(actions, {
						text = Text.get("Ui.HomeStations.Attune"),
						onClick = function()
							Net.get("RequestGearProject"):FireServer("Attune", item.uid)
						end,
					})
				end
				ItemUi.row(list, order, gearRowText(item, template), ItemUi.colorOf(item), actions, 64)
			end
		end
		if order == 0 then
			Ui.label(list, Text.get("Ui.HomeStations.PutAnArmorOr"), UDim2.new(1, -8, 0, 24), nil, 12, Ui.Colors.Muted)
		end
	end)
	if not gearOn then
		return
	end
	-- Masterwork projects (GearProjectSnapshot)
	ItemUi.header(body, Text.get("Ui.HomeStations.Masterwork"), 0, 0, 300).Position = UDim2.new(0, 0, 0.55, -32)
	local projects = Ui.list(body, UDim2.new(1, 0, 0.45, -4), UDim2.new(0, 0, 0.55, 4))
	Net.get("GearProjectSnapshot").OnClientEvent:Connect(function(snapshot: any)
		Ui.clearRows(projects)
		for order, status in snapshot.projects or {} do
			local project = GearProjects.ById[status.id]
			local output = project and Items[project.output]
			local base = project and Items[project.base]
			if project and output and base then
				local marks = {}
				for _, step in status.steps do
					if step.kind ~= "Craft" then
						table.insert(
							marks,
							Text.format(`Ui.HomeStations.Step{step.kind}`, {
								done = Text.get(
									if step.done then "Ui.HomeStations.StepDone" else "Ui.HomeStations.StepTodo"
								),
								have = step.have or 0,
								need = step.need or 0,
							})
						)
					end
				end
				local text = Text.format("Ui.HomeStations.ProjectRow", {
					item = output.displayName,
					base = base.displayName,
					steps = table.concat(marks, " "),
					state = Text.get(status.blocked or "Ui.HomeStations.ProjectReady"),
				})
				ItemUi.row(projects, order, text, ItemUi.colorOf({ id = project.output }), {
					{
						text = Text.get("Ui.HomeStations.Craft"),
						onClick = function()
							Net.get("RequestGearProject"):FireServer("Craft", project.id, status.base)
						end,
					},
				}, 64)
			end
		end
	end)
	local function refresh()
		if (body.Parent :: GuiObject).Visible then
			Net.get("RequestGearProject"):FireServer("Status")
		end
	end
	(body.Parent :: GuiObject):GetPropertyChangedSignal("Visible"):Connect(refresh)
	InventoryController:OnChanged(refresh)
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

-- 0.48 founder amendment (Home lane, Ui048): one card per furniture spot:
-- what stands there now, every owned piece that fits it as a Place button on
-- the card, Clear, and where pieces come from when you own none for it.
-- Same RequestPlaceFurniture as before.
local function buildFurnitureCards(stations: Stations.Manager)
	local body = stations:window("Furniture", "Furniture", Vector2.new(760, 520))
	local intro = Ui.label(body, Text.get("Ui.Home.Furniture.Intro"), UDim2.new(1, 0, 0, 36), UDim2.new(), 13)
	intro.TextColor3 = Ui.Colors.Muted
	local list = Ui.list(body, UDim2.new(1, 0, 1, -42), UDim2.fromOffset(0, 42))
	Net.get("HomeSnapshot").OnClientEvent:Connect(function(home: any)
		Ui.clearRows(list)
		local owned = home.ownedFurniture or {}
		local cards: { CardGrid.Card } = {}
		for _, spot in Furniture.Spots do
			local current = Furniture.ById[(home.furniture or {})[spot] or ""]
			local actions: { CardGrid.Action } = {}
			local chips: { CardGrid.Chip } = {}
			for _, id in owned do
				local def = Furniture.ById[id]
				if def and def.spot == spot and def ~= current then
					table.insert(actions, {
						text = Text.format("Ui.Home.Furniture.Place", { name = def.displayName }),
						onClick = function()
							Net.get("RequestPlaceFurniture"):FireServer(spot, id)
						end,
					})
				elseif def and def.spot == spot then
					table.insert(chips, { text = def.displayName, good = true })
				end
			end
			if current then
				table.insert(actions, {
					text = Text.get("Ui.Home.Furniture.Clear"),
					onClick = function()
						Net.get("RequestPlaceFurniture"):FireServer(spot, "")
					end,
				})
			end
			table.insert(cards, {
				title = Text.get(`Ui.Home.Spot.{spot}`),
				badge = if current then current.displayName else Text.get("Ui.Home.Furniture.Empty"),
				accent = if current then current.color else Ui.Colors.Muted,
				muted = current == nil and #actions == 0,
				chips = chips,
				lines = if #actions == 0 then { Text.get("Ui.HomeStations.FindFurnitureBlueprintsAs") } else nil,
				actions = actions,
			})
		end
		CardGrid.render(list, cards, { minWidth = 320 })
	end)
end

local function buildFurniture(stations: Stations.Manager)
	if FeatureFlags.isEnabled("Ui048") then
		buildFurnitureCards(stations)
		return
	end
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
		restore = true, -- 0.47 F: stash restoration at the home Workshop (FA-0.47-11)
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
