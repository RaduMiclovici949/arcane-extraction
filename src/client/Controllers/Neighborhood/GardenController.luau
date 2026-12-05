--!strict
-- 0.47 F professions: the home Greenhouse (station Greenhouse; founder
-- FA-0.47-11: gardening is the home Greenhouse only). Display + intent only:
-- plantings come from ProfessionSnapshot; Plant / Harvest send
-- RequestGarden(action, slot, profileId?) and GardenService decides (reach,
-- slot, tier, seed in the stash, ripeness).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gardening = require(Shared.Config.Gardening047)
local Items = require(Shared.Config.Items)
local GardenRules = require(Shared.Util.GardenRules)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)
local Stations = require(Util.Stations)
local CardGrid = require(Util.CardGrid)
local Handbook = require(Util.Handbook)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local RecipeIndex = require(Shared.Util.RecipeIndex)

local GardenController = {}
GardenController.OptionalDependencies = { "InventoryController" }

local snapshot: any = nil
local receivedAt = 0
local InventoryController: any = nil

function GardenController:Init(registry)
	InventoryController = registry.InventoryController
end

local function tierOf(itemId: string): number
	local template = (Items :: any)[itemId]
	return if template then template.tier else 99
end

local function itemName(itemId: string): string
	local template = (Items :: any)[itemId]
	return if template then template.displayName else itemId
end

local function plantingOf(slot: string): any?
	for _, entry in (snapshot and snapshot.garden) or {} do
		if entry.slot == slot then
			return entry
		end
	end
	return nil
end

local function fill(list: Instance)
	Ui.clearRows(list)
	local slots: { string } = {}
	for index = 1, (snapshot and snapshot.greenhouse) or 0 do
		table.insert(slots, GardenRules.homeSlot(index))
	end
	-- a crop in a slot beyond today's capacity can still be harvested
	for _, entry in (snapshot and snapshot.garden) or {} do
		if GardenRules.isSlot(entry.slot) and not table.find(slots, entry.slot) then
			table.insert(slots, entry.slot)
		end
	end
	if #slots == 0 then
		ItemUi.row(list, 1, Text.get("Ui.Garden.NeedsGreenhouse"), 1, {}, 0)
		return
	end
	local index = 0
	local elapsed = os.clock() - receivedAt
	for _, slot in slots do
		index += 1
		local planting = plantingOf(slot)
		if planting then
			local left = math.max(0, (planting.left or 0) - elapsed)
			local actions: { ItemUi.Action } = {}
			if left <= 0 then
				table.insert(actions, {
					text = Text.get("Ui.Garden.Harvest"),
					onClick = function()
						Net.get("RequestGarden"):FireServer("Harvest", slot)
					end,
				})
			end
			ItemUi.row(
				list,
				index,
				Text.format("Ui.Garden.Growing", {
					slot = slot,
					name = planting.name,
					time = if left > 0 then Ui.formatDuration(left) else Text.get("Ui.Garden.Ripe"),
				}),
				1,
				actions,
				90
			)
		else
			for _, profileId in GardenRules.offered() do
				local profile = Gardening.ById[profileId]
				index += 1
				ItemUi.row(
					list,
					index,
					Text.format("Ui.Garden.Offer", {
						slot = slot,
						name = profile.name,
						seed = itemName(profile.seed),
						n = profile.seedQty,
						time = Ui.formatDuration(profile.growth),
						yield = GardenRules.yield(profile.id),
						tier = tierOf(profile.seed),
					}),
					tierOf(profile.seed),
					{
						{
							text = Text.get("Ui.Garden.Plant"),
							onClick = function()
								Net.get("RequestGarden"):FireServer("Plant", slot, profile.id)
							end,
						},
					},
					90
				)
			end
		end
	end
end

-- 0.48 founder amendment (Home lane, Ui048): the Greenhouse as cards. Each
-- bed is a card (growing with its time bar and Harvest when ripe, or empty);
-- below, every crop is a card with its seeds have / need, the facility tier
-- it needs, growth time and yield, and one "Plant in bed N" button for the
-- first empty bed (instead of a Plant button per crop per bed). Same
-- RequestGarden("Plant" / "Harvest") as before; GardenService decides.
local function bedName(slot: string): string
	return Text.format("Ui.Home.Garden.Bed", { n = string.match(slot, "(%d+)$") or "" })
end

local function fillCards(list: ScrollingFrame)
	Ui.clearRows(list)
	local slots: { string } = {}
	for index = 1, (snapshot and snapshot.greenhouse) or 0 do
		table.insert(slots, GardenRules.homeSlot(index))
	end
	for _, entry in (snapshot and snapshot.garden) or {} do
		if GardenRules.isSlot(entry.slot) and not table.find(slots, entry.slot) then
			table.insert(slots, entry.slot)
		end
	end
	if #slots == 0 then
		local label = Ui.label(list, Text.get("Ui.Home.Garden.NoBeds"), UDim2.new(1, -8, 0, 60), nil, 14)
		label.TextYAlignment = Enum.TextYAlignment.Top
		return
	end
	local elapsed = os.clock() - receivedAt
	local beds: { CardGrid.Card } = {}
	local free: string? = nil
	for _, slot in slots do
		local planting = plantingOf(slot)
		if planting then
			local profile = Gardening.ById[planting.profile]
			local left = math.max(0, (planting.left or 0) - elapsed)
			local total = if profile then profile.growth else math.max(left, 1)
			table.insert(beds, {
				title = planting.name,
				subtitle = bedName(slot),
				badge = Text.get(if left > 0 then "Ui.Home.Garden.Growing" else "Ui.Home.Garden.Ripe"),
				accent = if left > 0 then Ui.Colors.Info else Ui.Colors.Good,
				bar = {
					share = 1 - left / math.max(total, 1),
					text = if left > 0
						then Text.format("Ui.Home.Run.Left", { time = Ui.formatDuration(left) })
						else Text.get("Ui.Home.Run.Ripe"),
				},
				actions = if left <= 0
					then {
						{
							text = Text.get("Ui.Garden.Harvest"),
							primary = true,
							onClick = function()
								Net.get("RequestGarden"):FireServer("Harvest", slot)
							end,
						},
					}
					else nil,
			})
		else
			free = free or slot
			table.insert(beds, {
				title = bedName(slot),
				badge = Text.get("Ui.Home.Garden.Empty"),
				accent = Ui.Colors.Muted,
				muted = true,
				lines = { Text.get("Ui.Home.Garden.EmptyLine") },
			})
		end
	end
	local header =
		Ui.label(list, Text.get("Ui.Home.Garden.BedsHeading"), UDim2.new(1, -8, 0, 22), nil, 15, Ui.Colors.Gold)
	header.Font = Enum.Font.GothamBold
	header.LayoutOrder = 1
	CardGrid.render(list, beds, { minWidth = 200, order = 2 })
	local cropHeader =
		Ui.label(list, Text.get("Ui.Home.Garden.CropsHeading"), UDim2.new(1, -8, 0, 22), nil, 15, Ui.Colors.Gold)
	cropHeader.Font = Enum.Font.GothamBold
	cropHeader.LayoutOrder = 3
	local inventory = InventoryController and InventoryController:Get()
	local counts = if inventory then RecipeIndex.counts(inventory.stash or {}) else {}
	local tier = (snapshot and snapshot.facilityTier) or 0
	local crops: { CardGrid.Card } = {}
	for _, profileId in GardenRules.offered() do
		local profile = Gardening.ById[profileId]
		local seedTier = tierOf(profile.seed)
		local seeds = counts[profile.seed] or 0
		local canPlant = free ~= nil and seeds >= profile.seedQty and tier >= seedTier
		local lines: { string } = {}
		if not free then
			table.insert(lines, Text.get("Ui.Home.Garden.NoFreeBed"))
		end
		local target = free
		table.insert(crops, {
			title = profile.name,
			subtitle = Text.format(
				"Ui.Home.Garden.Gives",
				{ n = GardenRules.yield(profile.id), item = itemName(profile.item) }
			),
			accent = if canPlant then Ui.Colors.Good else Ui.Colors.Muted,
			muted = not canPlant,
			chips = {
				{
					text = Text.format(
						"Ui.Home.Chip.Need",
						{ name = itemName(profile.seed), have = seeds, need = profile.seedQty }
					),
					good = seeds >= profile.seedQty,
				},
				{
					text = Text.format("Ui.Home.Gate.FacilityTier", { tier = seedTier }),
					good = tier >= seedTier,
				},
				{ text = Text.format("Ui.Home.Garden.Time", { time = Ui.formatDuration(profile.growth) }) },
			} :: { CardGrid.Chip },
			lines = lines,
			actions = if target
				then {
					{
						text = Text.format("Ui.Home.Garden.PlantIn", { bed = bedName(target) }),
						primary = canPlant,
						onClick = function()
							Net.get("RequestGarden"):FireServer("Plant", target, profile.id)
						end,
					},
				}
				else nil,
		})
	end
	CardGrid.render(list, crops, { minWidth = 260, order = 4 })
end

function GardenController:Start()
	local draw: (list: ScrollingFrame) -> () = if FeatureFlags.isEnabled("Ui048") then fillCards else fill
	local gui = Ui.screen("Garden047", 6)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local stations = Stations.new(gui)

	local ui048 = FeatureFlags.isEnabled("Ui048")
	local size = if ui048 then Vector2.new(820, 560) else Vector2.new(640, 420)
	local homeBody = stations:window("Greenhouse", Text.get("Ui.Garden.HomeTitle"), size)
	if ui048 then
		Handbook.button(homeBody, "Currencies", 28).Position = UDim2.new(1, -28, 0, 0)
	end
	local homeNote = Ui.label(
		homeBody,
		Text.get(if ui048 then "Ui.Home.Garden.Intro" else "Ui.Garden.HomeNote"),
		UDim2.new(1, if ui048 then -36 else 0, 0, 34),
		UDim2.new(),
		if ui048 then 13 else 12
	)
	homeNote.TextColor3 = Ui.Colors.Muted
	local homeList = Ui.list(homeBody, UDim2.new(1, 0, 1, -40), UDim2.fromOffset(0, 40))

	local function refresh()
		if stations:isOpen("Greenhouse") then
			draw(homeList)
		end
	end

	stations:start()
	Net.get("ProfessionSnapshot").OnClientEvent:Connect(function(s)
		snapshot = s
		receivedAt = os.clock()
		draw(homeList)
	end)
	Net.get("RequestProfessionSnapshot"):FireServer()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 1 then
			elapsed = 0
			refresh()
		end
	end)
end

return GardenController
