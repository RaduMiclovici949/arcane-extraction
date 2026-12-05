--!strict
-- 0.48 founder amendment (Home lane): two book pages as cards instead of
-- the inherited text lists (Ui048 only; off = MenuController's own pages).
--   World › Home            what a home is for (FA-0.47-11: house ownership
--       unlocks crafting, gardening, research and restoration), your house,
--       the next step with where to do it, every facility (built / level /
--       what it unlocks / why not yet), what is running now (research,
--       crafting, crops) with time bars, rooms, storage chests and visits.
--       Away from home it explains how to get there and what waits there.
--   Character › Progress › Professions   the seven tracks as cards (rank bar,
--       how to earn, where, what you have, what is next), the rank 3 services
--       and rank 4 commissions with their state, the salvage commission and
--       the greenhouse.
-- Display + intent only: the chest, visit and profession-order buttons send
-- the same requests as the inherited pages (RequestBuyChest, RequestChest,
-- RequestVisitPrivacy, RequestVisit, RequestProfessionOrder,
-- RequestProfessionSnapshot); the servers decide. Home facts come from
-- Util/HomeState (HomeController / CraftingWindow already receive them).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Houses = require(Shared.Config.Houses)
local Housing = require(Shared.Config.Housing)
local Crafting = require(Shared.Config.Crafting)
local Research = require(Shared.Config.Research)
local Gardening = require(Shared.Config.Gardening047) :: any
local Professions = require(Shared.Config.Professions047)
local ProfessionOrders = require(Shared.Config.ProfessionOrders047) :: any
local Items = require(Shared.Config.Items) :: any
local Buildings = require(Shared.Config.Buildings) :: any
local EstateRules = require(Shared.Util.EstateRules)
local JobRules = require(Shared.Util.JobRules)
local HomeOverview = require(Shared.Util.HomeOverview)
local RecipeCards = require(Shared.Util.RecipeCards)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)
local MenuKit = require(Util.MenuKit)
local MenuPages = require(Util.MenuPages)
local CardGrid = require(Util.CardGrid)
local HomeState = require(Util.HomeState)
local Handbook = require(Util.Handbook)

local LocalPlayer = Players.LocalPlayer

local HomePagesController = {}
HomePagesController.OptionalDependencies = { "InventoryController" }

local InventoryController: any = nil
local property: any = nil -- PropertySnapshot
local professions: any = nil -- ProfessionSnapshot
local professionsAt = 0
local selectedChest = 1
local chestPage = 1
local stashPage = 1

local PER_PAGE = 12

function HomePagesController:Init(registry)
	InventoryController = registry.InventoryController
end

local function grid(kit: MenuKit.Kit, cards: { CardGrid.Card }, minWidth: number?)
	if #cards > 0 then
		CardGrid.render(kit.canvas(), cards, { minWidth = minWidth or 250 })
	end
end

local function fmt(line: { key: string, args: { [string]: any } }): string
	return Text.format(line.key, line.args)
end

-- "Page 2 of 5" with Previous / Next (nothing when it fits on one page).
local function pager(kit: MenuKit.Kit, page: number, pages: number, set: (number) -> ())
	if pages <= 1 then
		return
	end
	CardGrid.tabs(
		kit.canvas(),
		{
			{ id = "Prev", text = Text.get("Ui.Home.Page.Previous") },
			{ id = "Page", text = Text.format("Ui.Home.Page.PageOf", { page = page, pages = pages }) },
			{ id = "Next", text = Text.get("Ui.Home.Page.Next") },
		},
		"Page",
		function(id: string)
			if id == "Prev" then
				set(math.max(1, page - 1))
			elseif id == "Next" then
				set(math.min(pages, page + 1))
			end
		end
	)
end

---------------------------------------------------------------------------
-- World › Home
---------------------------------------------------------------------------

local function statusCards(home: any): { CardGrid.Card }
	local cards: { CardGrid.Card } = {}
	if home then
		local tier = home.houseTier or 0
		local current = Houses.Tiers[tier]
		local chips: { CardGrid.Chip } = {
			{ text = Text.format("Ui.Home.Chip.FacilityTier", { tier = home.facilityTier or tier }) },
			{
				text = Text.format(
					"Ui.Home.Chip.Neighborhood",
					{ name = home.neighborhood or Housing.Neighborhoods[1].id }
				),
			},
		}
		if current then
			table.insert(chips, {
				text = Text.format(
					"Ui.Home.Chip.Slots",
					{ used = #(home.buildings or {}), slots = home.buildingSlots or current.buildingSlots }
				),
			})
		end
		local lines = { Text.get("Ui.Home.Page.Why"), Text.get("Ui.Home.Page.TierRule") }
		local nextHouse = HomeOverview.nextHouse(home)
		if nextHouse and current then
			table.insert(
				lines,
				Text.format(
					"Ui.Home.Page.NextHouse",
					{ name = nextHouse.displayName, price = nextHouse.price, slots = nextHouse.buildingSlots }
				)
			)
		end
		table.insert(cards, {
			title = if current
				then Text.format("Ui.Home.Page.HouseTitle", { name = current.displayName })
				else Text.get("Ui.Home.Page.NoHouseTitle"),
			badge = if current then Text.format("Ui.Home.Page.TierBadge", { tier = tier }) else nil,
			accent = Ui.Colors.Gold,
			chips = chips,
			lines = lines,
		})
	else
		table.insert(cards, {
			title = Text.get("Ui.Home.Page.AwayTitle"),
			accent = Ui.Colors.Gold,
			lines = { Text.get("Ui.Home.Page.Why"), Text.get("Ui.Home.Page.HowToReach") },
		})
	end
	local steps = HomeOverview.steps(home)
	local done = 0
	for _, step in steps do
		if step.done then
			done += 1
		end
	end
	local nextStep = HomeOverview.next(home)
	local stepLines: { string } = {}
	if nextStep then
		table.insert(stepLines, Text.format(nextStep.key, nextStep.args))
		table.insert(stepLines, Text.get(`Ui.Home.Step.Where.{nextStep.id}`))
	else
		table.insert(stepLines, Text.get("Ui.Home.Step.AllDone"))
	end
	if not home then
		table.insert(stepLines, Text.get("Ui.Home.Page.StepsAway"))
	end
	table.insert(cards, {
		title = Text.get("Ui.Home.Page.NextTitle"),
		accent = Ui.Colors.Info,
		lines = stepLines,
		bar = if home
			then { share = done / #steps, text = Text.format("Ui.Home.Page.StepsDone", { done = done, total = #steps }) }
			else nil,
		actions = {
			{
				text = Text.get("Ui.Home.Page.CurrencyHelp"),
				onClick = function()
					Handbook.show("Currencies")
				end,
			},
		},
	})
	return cards
end

local function facilityCards(home: any): { CardGrid.Card }
	local cards: { CardGrid.Card } = {}
	for _, facility in HomeOverview.facilities(home) do
		local chips: { CardGrid.Chip } = {}
		if facility.minTier > 1 then
			table.insert(chips, {
				text = Text.format("Ui.Home.Chip.NeedsTier", { tier = facility.minTier }),
				good = if home then (home.facilityTier or 0) >= facility.minTier else nil,
			})
		end
		if facility.cost > 0 then
			table.insert(chips, {
				text = Text.format(
					if facility.built then "Ui.Home.Chip.UpgradeCost" else "Ui.Home.Chip.BuildCost",
					{ gold = facility.cost }
				),
			})
		end
		local badge = if facility.built
			then Text.format("Ui.Home.Badge.Level", { level = facility.level, max = facility.maxLevel })
			elseif home and facility.blocked then Text.get("Ui.Home.Badge.Locked")
			else Text.get("Ui.Home.Badge.NotBuilt")
		local lines = { Text.get(facility.what) }
		if facility.built then
			table.insert(lines, Text.get(facility.station))
		elseif home and facility.blocked then
			table.insert(lines, Text.format("Ui.Home.Page.WhyNot", { reason = fmt(facility.blocked) }))
		elseif home then
			table.insert(lines, Text.get("Ui.Home.Page.BuildAtBuilder"))
		end
		table.insert(cards, {
			title = facility.name,
			badge = badge,
			accent = if facility.built then Ui.Colors.Good else Ui.Colors.Muted,
			muted = not facility.built,
			chips = chips,
			lines = lines,
		})
	end
	return cards
end

local cropCards: () -> { CardGrid.Card }

local function runningCards(home: any): { CardGrid.Card }
	local cards: { CardGrid.Card } = {}
	local research = home and home.research
	local active = research and research.active
	if active then
		local def = Research.ById[active.id]
		local left = math.max(0, active.endsAt - HomeState.homeNow())
		local total = if def then def.seconds else math.max(left, 1)
		table.insert(cards, {
			title = if def then def.displayName else Text.get("Ui.Home.Run.Research"),
			subtitle = Text.get("Ui.Home.Run.Research"),
			badge = Text.get("Ui.Home.Run.LibraryBadge"),
			accent = Ui.Colors.Info,
			bar = {
				share = 1 - left / math.max(total, 1),
				text = if left > 0
					then Text.format("Ui.Home.Run.Left", { time = Ui.formatDuration(left) })
					else Text.get("Ui.Home.Run.Done"),
			},
			lines = {
				Text.format("Ui.Home.Run.Queued", { n = #(research.queue or {}), queues = research.queues or 1 }),
			},
		})
	end
	local jobs = HomeState.jobs()
	for facility, job in (jobs and jobs.jobs) or {} do
		local recipe = Crafting.Recipes[job.recipe]
		local left = math.max(0, job.endsAt - HomeState.jobsNow())
		local total = if recipe then JobRules.craftSeconds(recipe) else math.max(left, 1)
		table.insert(cards, {
			title = JobRules.recipeLabel(job.recipe),
			subtitle = Text.get("Ui.Home.Run.Craft"),
			badge = Crafting.FacilityNames[facility] or Text.get("Ui.Home.Run.Craft"),
			accent = Ui.Colors.Gold,
			bar = {
				share = 1 - left / math.max(total, 1),
				text = if left > 0
					then Text.format("Ui.Home.Run.Left", { time = Ui.formatDuration(left) })
					else Text.get("Ui.Home.Run.Claim"),
			},
		})
	end
	for _, card in cropCards() do
		table.insert(cards, card)
	end
	return cards
end

-- Greenhouse plantings (ProfessionSnapshot) with their growth bars.
cropCards = function(): { CardGrid.Card }
	local cards: { CardGrid.Card } = {}
	local elapsed = os.clock() - professionsAt
	for _, planting in (professions and professions.garden) or {} do
		local profile = Gardening.ById[planting.profile]
		local left = math.max(0, (planting.left or 0) - elapsed)
		local total = if profile then profile.growth else math.max(left, 1)
		table.insert(cards, {
			title = planting.name,
			subtitle = Text.get("Ui.Home.Run.Crop"),
			badge = Text.get("Ui.Home.Run.GreenhouseBadge"),
			accent = Ui.Colors.Good,
			bar = {
				share = 1 - left / math.max(total, 1),
				text = if left > 0
					then Text.format("Ui.Home.Run.Left", { time = Ui.formatDuration(left) })
					else Text.get("Ui.Home.Run.Ripe"),
			},
		})
	end
	return cards
end

local function roomKey(id: string): string
	return string.match(id, "([%w]+)$") or "Room"
end

local function roomCards(home: any): { CardGrid.Card }
	local cards: { CardGrid.Card } = {}
	for _, room in (home and home.rooms) or {} do
		local key = roomKey(room.id)
		local chips: { CardGrid.Chip } = {}
		if room.open then
			table.insert(chips, {
				text = Text.format("Ui.Home.Chip.Capacity", { n = room.capacity, max = room.maxCapacity }),
				good = true,
			})
		else
			if room.minHouseTier > 1 then
				table.insert(chips, {
					text = Text.format("Ui.Home.Chip.NeedsTier", { tier = room.minHouseTier }),
					good = (home.houseTier or 0) >= room.minHouseTier,
				})
			end
			if room.building then
				local built = false
				for _, view in home.buildings or {} do
					if view.type == room.building then
						built = true
					end
				end
				local def = Buildings.ById[room.building]
				table.insert(chips, {
					text = Text.format("Ui.Home.Chip.NeedsBuilding", { name = if def then def.displayName else "" }),
					good = built,
				})
			end
		end
		table.insert(cards, {
			title = room.name,
			badge = Text.get(if room.open then "Ui.Home.Badge.Open" else "Ui.Home.Badge.Closed"),
			accent = if room.open then Ui.Colors.Good else Ui.Colors.Muted,
			muted = not room.open,
			chips = chips,
			lines = { Text.get(`Ui.Home.Room.{key}`) },
		})
	end
	return cards
end

local function chestSection(kit: MenuKit.Kit)
	local s = property
	if not s then
		return
	end
	kit.heading(Text.get("Ui.Home.Page.ChestsHeading"))
	kit.text(Text.format("Ui.Home.Page.ChestsIntro", { n = #s.chests, spots = s.spots }), true)
	if not s.chests[selectedChest] then
		selectedChest = 1
	end
	local cards: { CardGrid.Card } = {}
	for index, chest in s.chests do
		local isOpen = index == selectedChest
		table.insert(cards, {
			title = Text.format("Ui.Home.Page.ChestTitle", { n = index }),
			badge = if isOpen then Text.get("Ui.Home.Badge.Showing") else nil,
			accent = if isOpen then Ui.Colors.Info else Ui.Colors.Gold,
			bar = {
				share = #chest.Items / math.max(chest.Size, 1),
				text = Text.format("Ui.Home.Page.ChestFill", { n = #chest.Items, size = chest.Size }),
			},
			actions = if isOpen
				then nil
				else {
					{
						text = Text.get("Ui.Home.Page.ShowChest"),
						onClick = function()
							selectedChest = index
							chestPage = 1
							MenuPages.changed("Home")
						end,
					},
				},
		})
	end
	if #s.chests < s.spots then
		local gold = (LocalPlayer:GetAttribute("Gold") :: number?) or 0
		for index, size in Housing.ChestSizes do
			local price = Housing.ChestPrices[index]
			table.insert(cards, {
				title = Text.format("Ui.Home.Page.NewChest", { size = size }),
				badge = Text.get("Ui.Home.Badge.ForSale"),
				muted = true,
				chips = { { text = Text.format("Ui.Home.Chip.Gold", { gold = price }), good = gold >= price } },
				actions = {
					{
						text = Text.get("Ui.Home.Page.BuyChest"),
						onClick = function()
							Net.get("RequestBuyChest"):FireServer(index)
						end,
					},
				},
			})
		end
	end
	grid(kit, cards, 200)
	local chest = s.chests[selectedChest]
	if not chest then
		return
	end
	local chestIndex = selectedChest
	kit.heading(Text.format("Ui.Home.Page.InChest", { n = chestIndex }))
	if #chest.Items == 0 then
		kit.empty(Text.get("Ui.Home.Page.ChestEmpty"))
	end
	local shown, page, pages = RecipeCards.page(chest.Items, chestPage, PER_PAGE)
	chestPage = page
	local itemCards: { CardGrid.Card } = {}
	for _, item in shown do
		table.insert(itemCards, {
			title = ItemUi.name(item),
			accent = ItemUi.colorOf(item),
			actions = {
				{
					text = Text.get("Ui.Home.Page.ToStash"),
					onClick = function()
						Net.get("RequestChest"):FireServer(chestIndex, item.uid, false)
					end,
				},
			},
		})
	end
	grid(kit, itemCards, 180)
	pager(kit, page, pages, function(n: number)
		chestPage = n
		MenuPages.changed("Home")
	end)
	local inventory = InventoryController and InventoryController:Get()
	if inventory and #chest.Items < chest.Size then
		kit.heading(Text.get("Ui.Home.Page.FromStash"))
		local stashShown, stashIndex, stashPages = RecipeCards.page(inventory.stash or {}, stashPage, PER_PAGE)
		stashPage = stashIndex
		local stashCards: { CardGrid.Card } = {}
		for _, item in stashShown do
			table.insert(stashCards, {
				title = ItemUi.name(item),
				accent = ItemUi.colorOf(item),
				actions = {
					{
						text = Text.get("Ui.Home.Page.ToChest"),
						onClick = function()
							Net.get("RequestChest"):FireServer(chestIndex, item.uid, true)
						end,
					},
				},
			})
		end
		grid(kit, stashCards, 180)
		pager(kit, stashIndex, stashPages, function(n: number)
			stashPage = n
			MenuPages.changed("Home")
		end)
	end
end

local function visitSection(kit: MenuKit.Kit)
	local s = property
	if not s then
		return
	end
	kit.heading(Text.get("Ui.Home.Page.VisitsHeading"))
	local actions: { CardGrid.Action } = {}
	for _, mode in EstateRules.VisitModes do
		if mode ~= s.visits then
			table.insert(actions, {
				text = Text.get(`Ui.Home.Visit.Set{mode}`),
				onClick = function()
					Net.get("RequestVisitPrivacy"):FireServer(mode)
				end,
			})
		end
	end
	local cards: { CardGrid.Card } = {
		{
			title = Text.get("Ui.Home.Page.PrivacyTitle"),
			badge = Text.get(`Ui.Home.Visit.{s.visits}`),
			accent = Ui.Colors.Info,
			lines = { Text.get(`Ui.Home.Visit.{s.visits}Line`), Text.get("Ui.Home.Visit.Rule") },
			actions = actions,
		},
	}
	for _, other in Players:GetPlayers() do
		if other ~= LocalPlayer then
			table.insert(cards, {
				title = other.DisplayName,
				subtitle = Text.get("Ui.Home.Visit.OtherLine"),
				actions = {
					{
						text = Text.get("Ui.Home.Visit.Go"),
						onClick = function()
							Net.get("RequestVisit"):FireServer(other.UserId)
						end,
					},
				},
			})
		end
	end
	grid(kit, cards, 220)
end

local function drawHome(kit: MenuKit.Kit)
	local home = HomeState.home()
	grid(kit, statusCards(home), 280)
	if home then
		local running = runningCards(home)
		kit.heading(Text.get("Ui.Home.Page.RunningHeading"))
		if #running == 0 then
			kit.empty(Text.get("Ui.Home.Page.NothingRunning"))
		end
		grid(kit, running, 220)
	end
	kit.heading(Text.get("Ui.Home.Page.FacilitiesHeading"))
	kit.text(Text.get("Ui.Home.Page.FacilitiesIntro"), true)
	grid(kit, facilityCards(home), 220)
	local rooms = roomCards(home)
	if #rooms > 0 then
		kit.heading(Text.get("Ui.Home.Page.RoomsHeading"))
		grid(kit, rooms, 220)
	end
	chestSection(kit)
	visitSection(kit)
end

---------------------------------------------------------------------------
-- Character › Progress › Professions
---------------------------------------------------------------------------

local function orderState(track: any, order: any, done: { [string]: boolean }): (string, boolean)
	if (track.rank or 1) < order.rank then
		return Text.format("Ui.Home.Prof.ReachRank", { rank = order.rank }), false
	elseif done[order.id] then
		return Text.get(
			if order.kind == "service" then "Ui.Professions.OrderDoneToday" else "Ui.Professions.OrderDoneWeek"
		),
			false
	end
	return Text.get("Ui.Home.Prof.Available"), true
end

local function trackCard(track: any): CardGrid.Card
	local def = Professions.ByKey[track.key]
	local floor = if def then def.thresholds[track.rank] or 0 else 0
	local nextAt = track.nextAt
	local lines = {
		Text.format("Ui.Home.Prof.How", { text = Text.get(`Ui.Home.Prof.{track.key}.How`) }),
		Text.format("Ui.Home.Prof.Where", { text = Text.get(`Ui.Home.Prof.{track.key}.Where`) }),
	}
	local current = track.rewards[#track.rewards]
	if current then
		table.insert(lines, Text.format("Ui.Home.Prof.Have", { reward = current }))
	end
	if track.nextReward then
		table.insert(lines, Text.format("Ui.Home.Prof.Next", { rank = track.rank + 1, reward = track.nextReward }))
	end
	return {
		title = track.name,
		badge = Text.format("Ui.Home.Prof.Rank", { rank = track.rank, max = track.maxRank }),
		accent = if track.rank >= track.maxRank then Ui.Colors.Good else Ui.Colors.Gold,
		bar = if nextAt
			then {
				share = (track.xp - floor) / math.max(1, nextAt - floor),
				text = Text.format("Ui.Home.Prof.Xp", { xp = track.xp, next = nextAt }),
			}
			else { share = 1, text = Text.format("Ui.Home.Prof.Max", { xp = track.xp }) },
		lines = lines,
	}
end

local function orderCards(s: any): { CardGrid.Card }
	local cards: { CardGrid.Card } = {}
	local inMap = PlaceInfo.kind() == "Map"
	local done = s.orders or {}
	for _, track in s.tracks do
		local orders = ProfessionOrders.ByTrack[track.key]
		for _, kind in { "service", "commission" } do
			local order = orders and orders[kind]
			if order then
				local state, open = orderState(track, order, done)
				local chips: { CardGrid.Chip } = { { text = Text.format("Ui.Home.Chip.Gold", { gold = order.gold }) } }
				if order.reputation > 0 then
					table.insert(chips, { text = Text.format("Ui.Home.Chip.Standing", { n = order.reputation }) })
				end
				if order.xp > 0 then
					table.insert(chips, { text = Text.format("Ui.Home.Chip.Xp", { n = order.xp }) })
				end
				table.insert(cards, {
					title = Text.get(`ProfessionOrder.{order.id}`),
					subtitle = Text.format(
						if kind == "service" then "Ui.Home.Prof.ServiceOf" else "Ui.Home.Prof.CommissionOf",
						{ track = track.name, rank = order.rank }
					),
					badge = state,
					accent = if open then Ui.Colors.Good else Ui.Colors.Muted,
					muted = not open,
					chips = chips,
					lines = {
						Text.format("Ui.Home.Prof.Needs", { text = Text.get(`ProfessionOrder.{order.id}.Need`) }),
					},
					actions = if open and inMap
						then {
							{
								text = Text.get("Ui.Professions.OrderButton"),
								primary = true,
								onClick = function()
									Net.get("RequestProfessionOrder"):FireServer(order.id)
								end,
							},
						}
						else nil,
				})
			end
		end
	end
	for _, entry in ProfessionOrders.Salvage do
		local paid = (s.salvage or {})[entry.id] or 0
		local template = Items[entry.item]
		local open = paid < entry.perWeek
		table.insert(cards, {
			title = Text.get(`ProfessionOrder.{entry.id}`),
			subtitle = Text.get("Ui.Home.Prof.SalvageOf"),
			badge = Text.format("Ui.Home.Prof.ThisWeek", { paid = paid, n = entry.perWeek }),
			accent = if open then Ui.Colors.Good else Ui.Colors.Muted,
			muted = not open,
			lines = {
				Text.format("Ui.Home.Prof.SalvageLine", { item = if template then template.displayName else "" }),
			},
			actions = if open and inMap
				then {
					{
						text = Text.get("Ui.Professions.OrderButton"),
						primary = true,
						onClick = function()
							Net.get("RequestProfessionOrder"):FireServer(entry.id)
						end,
					},
				}
				else nil,
		})
	end
	return cards
end

local function drawProfessions(kit: MenuKit.Kit)
	local s = professions
	if not s or type(s.tracks) ~= "table" then
		kit.empty(Text.get("Ui.Professions.Loading"))
		return
	end
	kit.text(Text.format("Ui.Home.Prof.Intro", { xp = Professions.Xp, cap = Professions.DailyCap }), false)
	local tracks: { CardGrid.Card } = {}
	for _, track in s.tracks do
		table.insert(tracks, trackCard(track))
	end
	grid(kit, tracks, 260)
	kit.heading(Text.get("Ui.Home.Prof.OrdersHeading"))
	kit.text(
		Text.get(if PlaceInfo.kind() == "Map" then "Ui.Home.Prof.OrdersHere" else "Ui.Professions.OrderWhere"),
		true
	)
	grid(kit, orderCards(s), 240)
	kit.heading(Text.get("Ui.Home.Prof.GardenHeading"))
	local slots = s.greenhouse or 0
	kit.text(
		if slots > 0
			then Text.format("Ui.Home.Prof.GardenSlots", { n = slots, tier = s.facilityTier or 0 })
			else Text.get("Ui.Home.Prof.GardenNone"),
		true
	)
	grid(kit, cropCards(), 220)
	kit.row(Text.get("Ui.Professions.Refresh"), Text.get("Ui.Professions.RefreshButton"), function()
		Net.get("RequestProfessionSnapshot"):FireServer()
	end)
end

function HomePagesController:Start()
	if not FeatureFlags.isEnabled("Ui048") then
		return
	end
	MenuPages.register("Home", { draw = drawHome })
	MenuPages.register("Professions", {
		draw = drawProfessions,
		ready = function()
			return professions ~= nil
		end,
	})
	HomeState.onChanged(function()
		MenuPages.changed("Home")
	end)
	Net.get("PropertySnapshot").OnClientEvent:Connect(function(snapshot: any)
		property = snapshot
		MenuPages.changed("Home")
	end)
	Net.get("ProfessionSnapshot").OnClientEvent:Connect(function(snapshot: any)
		professions = snapshot
		professionsAt = os.clock()
		MenuPages.changed("Professions")
		MenuPages.changed("Home")
	end)
	Net.get("RequestProfessionSnapshot"):FireServer()
	if InventoryController then
		InventoryController:OnChanged(function()
			if property then
				MenuPages.changed("Home")
			end
		end)
	end
end

return HomePagesController
