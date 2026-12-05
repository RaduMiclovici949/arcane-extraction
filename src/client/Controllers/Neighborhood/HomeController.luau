--!strict
-- The Neighborhood (DESIGN §8): your house, buildings, research and the home
-- shop. Registers what each station does (src/client/Util/Stations):
--   HouseOffice : buy / upgrade your house; move the plot to a higher neighborhood (FD46-01)
--   Builder     : build, upgrade, collect gold; 0.46 CAT.nb.3: building goes
--                 through a construction preview (cost, slots, effect, refund
--                 and a ghost on your lot) before the confirmed RequestBuild
--   Library     : research (unlocks home shop items); 0.46 M8.27: research
--                 queues (queue more while one runs)
--   HomeShop    : shared ShopWindow, gated by house tier + research
--   Stash       : shared StashWindow
--   TravelTavern: portal back to the Tavern
-- State comes from the server's HomeSnapshot. Display + intent only.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Houses = require(Shared.Config.Houses)
local Text = require(Shared.Util.Text)
local Buildings = require(Shared.Config.Buildings)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ReleaseGates = require(Shared.Util.ReleaseGates)
local EstateRules = require(Shared.Util.EstateRules)
local Research = require(Shared.Config.Research)
local ResearchKnowledge = require(Shared.Util.ResearchKnowledge)
local Items = require(Shared.Config.Items)
local Shops = require(Shared.Config.Shops)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)
local Stations = require(Util.Stations)
local StashWindow = require(Util.StashWindow)
local ShopWindow = require(Util.ShopWindow)
local PlacementMode = require(Util.PlacementMode)
local CardGrid = require(Util.CardGrid)
local HomeState = require(Util.HomeState)
local Handbook = require(Util.Handbook)
local RecipeCards = require(Shared.Util.RecipeCards)
local RecipeIndex = require(Shared.Util.RecipeIndex)

local LocalPlayer = Players.LocalPlayer

local HomeController = {}
local InventoryController

local home: any = nil -- last HomeSnapshot
local receivedAt = 0 -- os.clock() when it arrived (for live pending gold)

function HomeController:Init(registry)
	InventoryController = registry.InventoryController
end

local formatDuration = Ui.formatDuration

local STATE_TEXT = {
	current = "you live here",
	lower = "lower tier",
	level = "level",
	gold = "gold",
	open = "",
}

local function buildHouseOffice(stations: Stations.Manager): () -> ()
	local body = stations:window("HouseOffice", "House Office", Vector2.new(460, 470))
	local status = Ui.label(body, "", UDim2.new(1, 0, 0, 44), UDim2.fromOffset(0, 0), 15)
	local button = Ui.button(body, "", UDim2.fromOffset(240, 36), function()
		Net.get("RequestHouseUpgrade"):FireServer()
	end, Color3.fromRGB(60, 110, 70))
	button.Position = UDim2.fromOffset(0, 48)

	-- FD46-01: the property clerk moves the whole plot to a higher neighborhood
	ItemUi.header(body, "Move your home (property clerk)", 0, 96, 420)
	local list = Ui.list(body, UDim2.new(1, 0, 0, 150), UDim2.fromOffset(0, 122))
	local previewLabel = Ui.label(body, "", UDim2.new(1, 0, 0, 92), UDim2.fromOffset(0, 278), 13)
	local confirm = Ui.button(body, "", UDim2.fromOffset(240, 36), function() end, Color3.fromRGB(70, 90, 150))
	confirm.Position = UDim2.fromOffset(0, 374)
	confirm.Visible = false
	local offer: any = nil
	local selected: string? = nil

	local function refreshMoves()
		Ui.clearRows(list)
		previewLabel.Text = ""
		confirm.Visible = false
		if not offer then
			return
		end
		for i, option in offer.options do
			local note = if option.state == "level"
				then `needs level {option.level}`
				elseif option.state == "gold" then `{option.price} g (not enough gold)`
				elseif option.state == "open" then `{option.price} g`
				else STATE_TEXT[option.state]
			local actions: { ItemUi.Action } = {}
			if option.state ~= "current" and option.state ~= "lower" then
				table.insert(actions, {
					text = "Preview",
					onClick = function()
						selected = option.id
						refreshMoves()
					end,
				})
			end
			ItemUi.row(list, i, `{option.id}  ·  tier {option.tier}  ·  {note}`, option.tier, actions, 70)
		end
		local preview = selected and offer.previews[selected]
		if not preview then
			previewLabel.Text = offer.blocked or Text.get("Ui.Home.PickANeighborhoodTo")
			return
		end
		previewLabel.Text = Text.format("Ui.Home.ForGoldMovesWith", {
			from = preview.from,
			to = preview.to,
			price = preview.price,
			property = preview.property,
			chests = preview.chests,
			storedItems = preview.storedItems,
			buildings = preview.buildings,
			before = preview.facilityTier.before,
			after = preview.facilityTier.after,
		})
		local option
		for _, o in offer.options do
			if o.id == selected then
				option = o
			end
		end
		confirm.Visible = option ~= nil and option.state == "open" and offer.blocked == nil
		confirm.Text = Text.format("Ui.Home.ConfirmMoveToG", { to = preview.to, price = preview.price })
	end

	confirm.MouseButton1Click:Connect(function()
		if selected then
			Net.get("RequestRelocate"):FireServer(selected)
			selected = nil
		end
	end)
	Net.get("RelocationOffer").OnClientEvent:Connect(function(data)
		offer = data
		refreshMoves()
	end)
	local frame = body.Parent :: Frame
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			selected = nil
			Net.get("RequestRelocationOffer"):FireServer()
		end
	end)

	return function()
		local tier = if home then home.houseTier else 0
		local current = Houses.Tiers[tier]
		local nextDef = Houses.Tiers[tier + 1]
		local where = if home and home.neighborhood
			then `{home.neighborhood} · facility tier {home.facilityTier or tier}`
			else ""
		status.Text = if current
			then Text.format(
				"Ui.Home.YourHouseTierBuilding",
				{ displayName = current.displayName, tier = tier, buildingSlots = current.buildingSlots, where = where }
			)
			else Text.format("Ui.Home.YouDontOwnA", { where = where })
		button.Visible = nextDef ~= nil
		if nextDef then
			button.Text = if tier == 0
				then Text.format("Ui.Home.BuyAG", { displayName = nextDef.displayName, price = nextDef.price })
				else Text.format(
					"Ui.Home.UpgradeToG",
					{ displayName = nextDef.displayName, price = nextDef.price }
				)
		end
	end
end

local function buildBuilder(stations: Stations.Manager): (() -> (), () -> ())
	local body = stations:window("Builder", "Builder", Vector2.new(580, 480))
	local slotsLabel = ItemUi.header(body, "", 0, 0, 380)
	local collect = Ui.button(body, Text.get("Ui.Home.Collect"), UDim2.fromOffset(150, 30), function()
		Net.get("RequestCollect"):FireServer()
	end, Color3.fromRGB(150, 120, 40))
	collect.Position = UDim2.new(1, -150, 0, 0)
	local list = Ui.list(body, UDim2.new(1, 0, 0, 170), UDim2.fromOffset(0, 36))
	ItemUi.header(body, "Build (preview first)", 0, 214, 300)
	local buildList = Ui.list(body, UDim2.new(1, 0, 0, 128), UDim2.fromOffset(0, 242))
	-- CAT.nb.3 construction preview: facts + a ghost on your lot, then confirm
	local previewLabel = Ui.label(body, "", UDim2.new(1, -190, 0, 56), UDim2.fromOffset(0, 374), 12)
	previewLabel.TextYAlignment = Enum.TextYAlignment.Top
	local confirm = Ui.button(body, "", UDim2.fromOffset(180, 34), function() end, Color3.fromRGB(60, 110, 70))
	confirm.Position = UDim2.new(1, -180, 0, 380)
	confirm.Visible = false
	local previewId: string? = nil
	local ghost: BasePart? = nil
	local function clearGhost()
		if ghost then
			ghost:Destroy()
			ghost = nil
		end
	end
	local function clearPreview()
		previewId = nil
		confirm.Visible = false
		previewLabel.Text = ""
		clearGhost()
	end
	local function showGhost(slotIndex: number)
		clearGhost()
		local plot = PlacementMode.ownPlot()
		if not plot then
			return
		end
		local part = Instance.new("Part")
		part.Name = "ConstructionPreview"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Material = Enum.Material.ForceField
		part.Color = Color3.fromRGB(120, 200, 255)
		part.Size = Vector3.new(5, 4.5, 5)
		part.CFrame = plot.CFrame
			* CFrame.new(-plot.Size.X / 2 + 4 + (slotIndex - 1) * 7, plot.Size.Y / 2 + 2.25, plot.Size.Z / 2 - 7)
		part.Parent = workspace
		ghost = part
	end
	confirm.Activated:Connect(function()
		if previewId then
			Net.get("RequestBuild"):FireServer(previewId)
		end
		clearPreview()
	end)
	local frame = body.Parent :: Frame
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if not frame.Visible then
			clearPreview()
		end
	end)
	local function showPreview(id: string)
		if not home then
			return
		end
		local built: { string } = {}
		for _, view in home.buildings do
			table.insert(built, view.type)
		end
		local def = Buildings.ById[id]
		local preview = EstateRules.constructionPreview(
			id,
			home.houseTier,
			home.facilityTier or home.houseTier,
			built,
			home.buildingSlots,
			(LocalPlayer:GetAttribute("Gold") or 0) :: number,
			def ~= nil and FeatureFlags.retired(def)
		)
		if not preview then
			return
		end
		previewId = if preview.blocked then nil else id
		previewLabel.Text = Text.format("Ui.Home.CostGUsesSlot", {
			displayName = preview.displayName,
			effect = preview.effect,
			cost = preview.cost,
			slotsUsed = preview.slotsUsed,
			slots = preview.slots,
			refund = preview.refund,
			value = if preview.blocked then ` · can't build: {preview.blocked}` else "",
		})
		confirm.Visible = preview.blocked == nil
		confirm.Text = Text.format("Ui.Home.ConfirmBuildG", { cost = preview.cost })
		showGhost(#built + 1)
	end

	local pendingLabels: { { label: TextLabel, view: any } } = {}

	local function refresh()
		Ui.clearRows(list)
		Ui.clearRows(buildList)
		table.clear(pendingLabels)
		if not home then
			return
		end
		slotsLabel.Text = Text.format(
			"Ui.Home.YourBuildingsSlots",
			{ buildingsCount = #home.buildings, buildingSlots = home.buildingSlots }
		)
		for i, view in home.buildings do
			local actions: { ItemUi.Action } = {
				{
					text = `Demolish +{view.refund}`,
					onClick = function()
						Net.get("RequestDemolish"):FireServer(view.slot)
					end,
				},
			}
			if view.upgradeCost then
				table.insert(actions, {
					text = `Up {view.upgradeCost} g`,
					onClick = function()
						Net.get("RequestUpgradeBuilding"):FireServer(view.slot)
					end,
				})
			end
			local row = ItemUi.row(list, i, "", view.level, actions, 104)
			local label = row:FindFirstChildOfClass("TextLabel") :: TextLabel
			table.insert(pendingLabels, { label = label, view = view })
		end
		if #home.buildings == 0 then
			Ui.label(
				list,
				if home.houseTier == 0 then Text.get("Ui.Home.BuyAHouseAt") else Text.get("Ui.Home.NoBuildingsYet"),
				UDim2.new(1, -8, 0, 24),
				nil,
				13,
				Ui.Colors.Muted
			)
		end
		for i, def in Buildings.List do
			local level1 = def.levels[1]
			local locked = if def.disabled
				then "coming later"
				elseif FeatureFlags.retired(def) then "no longer available"
				elseif
					(home.facilityTier or home.houseTier) < def.minHouseTier
				then `needs facility tier {def.minHouseTier}`
				else nil
			local actions: { ItemUi.Action } = {}
			if not locked then
				table.insert(actions, {
					text = `Preview {level1.cost}`,
					onClick = function()
						showPreview(def.id)
					end,
				})
			end
			local text = `{def.displayName}  ·  {def.description}` .. (if locked then `  ·  {locked}` else "")
			ItemUi.row(buildList, i, text, if locked then Ui.Colors.Muted else 1, actions, 104)
		end
	end

	-- Live estimate of pending gold between snapshots
	local function tick()
		local elapsed = os.clock() - receivedAt
		for _, entry in pendingLabels do
			local view = entry.view
			local text = `{view.displayName} (Lv {view.level}/{view.maxLevel})`
			if view.kind == "Production" then
				local pending = if view.capped
					then view.pending
					else view.pending + math.floor(view.goldPerHour * elapsed / 3600)
				text ..= `  ·  {view.goldPerHour}/h  ·  ready: {pending}` .. (if view.capped then " (FULL)" else "")
			elseif view.kind == "Garden" then
				local parts: { string } = {}
				for templateId, count in view.pendingItems or {} do
					table.insert(parts, `{count}x {Items[templateId].displayName}`)
				end
				text ..= `  ·  ready: {if #parts > 0 then table.concat(parts, ", ") else "growing..."}`
			else
				text ..= `  ·  {view.description}`
			end
			entry.label.Text = text
		end
	end
	return refresh, tick
end

local function buildLibrary(stations: Stations.Manager): (() -> (), () -> ())
	local body = stations:window("Library", "Arcane Library", Vector2.new(560, 320))
	local status = Ui.label(body, "", UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, 0), 14, Ui.Colors.Info)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -32), UDim2.fromOffset(0, 32))

	local function refresh()
		Ui.clearRows(list)
		local done = if home then home.research.done else {}
		local active = if home then home.research.active else nil
		local queued: { string } = {}
		for _, q in (if home then home.research.queue else nil) or {} do
			table.insert(queued, q.id)
		end
		for i, def in Research.List do
			if not ReleaseGates.researchLive(def) then
				continue -- 0.47 H release: a project a flag holds back is not listed
			end
			local costs = { `{def.gold} g` }
			for _, req in def.valuables do
				local template = Items[req.templateId]
				table.insert(costs, `{req.count}x {if template then template.displayName else req.templateId}`)
			end
			local text = `{def.displayName}  ·  {table.concat(costs, " + ")}  ·  {formatDuration(def.seconds)}`
			-- 0.47 F research: what the knowledge project records, and why it waits
			local waiting = home and home.research.waiting and home.research.waiting[def.id]
			if ResearchKnowledge.isKnowledge(def) then
				text ..= `  ·  {Text.get(ResearchKnowledge.kindLabel(def))}`
			end
			local actions: { ItemUi.Action } = {}
			if table.find(done, def.id) then
				text ..= "  ·  DONE"
				local lore = ResearchKnowledge.loreOf(def)
				if lore then
					text ..= `  ·  {Text.format("Ui.Research.LoreDone", { title = lore.title })}`
				end
			elseif active and active.id == def.id then
				text ..= "  ·  in progress"
			elseif table.find(queued, def.id) then
				text ..= "  ·  queued"
			elseif home and (home.facilityTier or home.houseTier) < def.minHouseTier then
				text ..= `  ·  needs facility tier {def.minHouseTier}`
			elseif waiting then
				text ..= `  ·  {waiting}`
			else
				table.insert(actions, {
					text = if active then "Queue" else "Research",
					onClick = function()
						Net.get("RequestStartResearch"):FireServer(def.id)
					end,
				})
			end
			ItemUi.row(list, i, text, 1, actions, 84)
		end
	end
	local function tick()
		local active = if home then home.research.active else nil
		if active then
			local def = Research.ById[active.id]
			local remaining = active.endsAt - (home.now + (os.clock() - receivedAt))
			local research = home.research
			status.Text = Text.format("Ui.Home.ResearchingLeftQueues", {
				displayName = if def then def.displayName else active.id,
				formatDuration = formatDuration(remaining),
				value = 1 + #(research.queue or {}),
				value2 = research.queues or 1,
			})
		else
			status.Text = Text.get("Ui.Home.NothingBeingResearchedResearch")
		end
	end
	return refresh, tick
end

-- 0.48 founder amendment (Home lane, Ui048): the Arcane Library as research
-- cards: what each project costs with have / need, its facility tier, how
-- long it takes, what it opens (shop items, spell slots, recipes, knowledge)
-- and why it waits; the running project with its time bar and the queue.
-- Filters by state, a page at a time. Same RequestStartResearch as before.
local RESEARCH_FILTERS = { "All", "Ready", "Missing", "Running", "Waiting", "Locked", "Done" }

local function buildLibraryCards(stations: Stations.Manager): (() -> (), () -> ())
	local body = stations:window("Library", "Arcane Library", Vector2.new(880, 580))
	local status = Ui.label(body, "", UDim2.new(1, -40, 0, 40), UDim2.fromOffset(0, 0), 14, Ui.Colors.Info)
	status.TextYAlignment = Enum.TextYAlignment.Top
	Handbook.button(body, "Currencies", 28).Position = UDim2.new(1, -28, 0, 0)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -46), UDim2.fromOffset(0, 46))
	local filter = "All"
	local page = 1
	local latest: any = nil

	local function stateColor(state: string): Color3
		return if state == "Ready" or state == "Done"
			then Ui.Colors.Good
			elseif state == "Active" or state == "Queued" then Ui.Colors.Info
			elseif state == "Missing" or state == "Waiting" then Ui.Colors.Gold
			else Ui.Colors.Muted
	end

	local refresh: () -> ()
	refresh = function()
		Ui.clearRows(list)
		if not home then
			return
		end
		local hasLibrary = false
		for _, view in home.buildings or {} do
			if view.kind == "Research" then
				hasLibrary = true
			end
		end
		local facts: RecipeCards.ResearchFacts = {
			facilityTier = home.facilityTier or home.houseTier,
			hasLibrary = hasLibrary,
			gold = (LocalPlayer:GetAttribute("Gold") or 0) :: number,
			counts = if latest then RecipeIndex.counts(latest.stash) else {},
			now = HomeState.homeNow(),
		}
		local offers = Shops.listFor("Home", FeatureFlags.isEnabled(Shops.VendorFlag))
		local cards: { RecipeCards.ResearchCard } = {}
		for _, def in Research.List do
			if ReleaseGates.researchLive(def) then
				table.insert(cards, RecipeCards.research(def, home.research, facts, offers))
			end
		end
		RecipeCards.sortResearch(cards)
		local counts: { [string]: number } = { All = #cards, Running = 0 }
		for _, card in cards do
			local key = if card.state == "Active" or card.state == "Queued" then "Running" else card.state
			counts[key] = (counts[key] or 0) + 1
		end
		local options: { { id: string, text: string } } = {}
		for _, id in RESEARCH_FILTERS do
			if id == "All" or (counts[id] or 0) > 0 then
				table.insert(options, {
					id = id :: string,
					text = Text.format(
						"Ui.Home.Filter.Count",
						{ name = Text.get(`Ui.Home.Filter.{id}`), n = counts[id] or 0 }
					),
				})
			end
		end
		CardGrid.tabs(list, options, filter, function(id: string)
			filter = id
			page = 1
			refresh()
		end, 1)
		local shown: { RecipeCards.ResearchCard } = {}
		for _, card in cards do
			local key = if card.state == "Active" or card.state == "Queued" then "Running" else card.state
			if filter == "All" or key == filter then
				table.insert(shown, card)
			end
		end
		local pageCards, index, pages = RecipeCards.page(shown, page, 12)
		page = index
		local specs: { CardGrid.Card } = {}
		for _, card in pageCards do
			local chips: { CardGrid.Chip } = {}
			for _, need in card.needs do
				table.insert(chips, {
					text = if need.gold
						then Text.format("Ui.Home.Chip.GoldNeed", { need = need.need })
						else Text.format(
							"Ui.Home.Chip.Need",
							{ name = need.name, have = need.have, need = need.need }
						),
					good = if card.state == "Done" then nil else need.met,
				})
			end
			if card.tier > 1 then
				table.insert(chips, {
					text = Text.format("Ui.Home.Gate.FacilityTier", { tier = card.tier }),
					good = facts.facilityTier >= card.tier,
				})
			end
			local lines: { string } = {}
			for _, unlock in card.unlocks do
				table.insert(
					lines,
					Text.format("Ui.Home.Research.Opens", { text = Text.format(unlock.key, unlock.args) })
				)
			end
			if card.waiting then
				table.insert(lines, Text.format("Ui.Home.Craft.Why", { reason = card.waiting }))
			elseif card.reason then
				table.insert(
					lines,
					Text.format("Ui.Home.Craft.Why", { reason = Text.format(card.reason.key, card.reason.args) })
				)
			end
			local actions: { CardGrid.Action }? = nil
			if card.state == "Ready" or card.state == "Missing" then
				local id = card.id
				actions = {
					{
						text = Text.get(
							if home.research.active then "Ui.Home.Research.Queue" else "Ui.Home.Research.Start"
						),
						primary = card.state == "Ready",
						onClick = function()
							Net.get("RequestStartResearch"):FireServer(id)
						end,
					},
				}
			end
			table.insert(specs, {
				title = card.title,
				subtitle = Text.format("Ui.Home.Research.Meta", {
					kind = Text.get(card.kind or "Ui.Home.Research.Kind"),
					time = formatDuration(card.seconds),
				}),
				badge = Text.get(`Ui.Home.State.{card.state}`),
				accent = stateColor(card.state),
				muted = card.state == "Done" or card.state == "Locked",
				chips = chips,
				lines = lines,
				bar = if card.remaining
					then {
						share = 1 - card.remaining / math.max(card.seconds, 1),
						text = Text.format("Ui.Home.Run.Left", { time = formatDuration(card.remaining) }),
					}
					else nil,
				actions = actions,
			})
		end
		CardGrid.render(list, specs, { minWidth = 260, order = 2 })
		if pages > 1 then
			CardGrid.tabs(
				list,
				{
					{ id = "Prev", text = Text.get("Ui.Home.Page.Previous") },
					{ id = "Page", text = Text.format("Ui.Home.Page.PageOf", { page = index, pages = pages }) },
					{ id = "Next", text = Text.get("Ui.Home.Page.Next") },
				},
				"Page",
				function(id: string)
					if id == "Prev" then
						page = math.max(1, page - 1)
					elseif id == "Next" then
						page = math.min(pages, page + 1)
					end
					refresh()
				end,
				3
			)
		end
	end
	if InventoryController then
		InventoryController:OnChanged(function(snapshot: any)
			latest = snapshot
			if (body.Parent :: GuiObject).Visible then
				refresh()
			end
		end)
	end
	(body.Parent :: GuiObject):GetPropertyChangedSignal("Visible"):Connect(function()
		if (body.Parent :: GuiObject).Visible then
			refresh()
		end
	end)
	local function tick()
		local research = home and home.research
		local active = research and research.active
		if active then
			local def = Research.ById[active.id]
			status.Text = Text.format("Ui.Home.Research.Status", {
				name = if def then def.displayName else Text.get("Ui.Home.Run.Research"),
				time = formatDuration(active.endsAt - HomeState.homeNow()),
				n = 1 + #(research.queue or {}),
				queues = research.queues or 1,
			})
		else
			status.Text =
				Text.format("Ui.Home.Research.Idle", { queues = if research then research.queues or 1 else 1 })
		end
	end
	return refresh, tick
end

function HomeController:Start()
	local gui = Ui.screen("Neighborhood", 6)
	Ui.goldPanel(gui, LocalPlayer)
	if FeatureFlags.isEnabled("Ui048") then
		-- 0.48 Home lane: what gold is for, from the gold display itself
		Handbook.button(gui, "Currencies", 28).Position = UDim2.fromOffset(188, 64)
	end

	local stations = Stations.new(gui)
	local refreshOffice = buildHouseOffice(stations)
	local refreshBuilder, tickBuilder = buildBuilder(stations)
	local refreshLibrary, tickLibrary
	if FeatureFlags.isEnabled("Ui048") then
		refreshLibrary, tickLibrary = buildLibraryCards(stations)
	else
		refreshLibrary, tickLibrary = buildLibrary(stations)
	end
	local _, refreshShop = ShopWindow.build(stations, {
		stationType = "HomeShop",
		title = "Home Shop",
		note = "Cheaper than the Tavern. A bigger house and finished research unlock more.",
		-- 0.47 C04 vendor offers; 0.47 H release: without offers a flag holds back
		offers = ReleaseGates.liveOffers(Shops.listFor("Home", FeatureFlags.isEnabled(Shops.VendorFlag))),
		lockedReason = function(offer)
			if not home or (home.facilityTier or home.houseTier) < (offer.houseTier or 0) then
				return `needs facility tier {offer.houseTier}`
			end
			if offer.research and not table.find(home.research.done, offer.research) then
				return "needs research"
			end
			return nil
		end,
	})
	StashWindow.build(stations, InventoryController)
	stations:action("TravelTavern", "Travel", "The Tavern", function()
		Net.get("RequestTravel"):FireServer("Tavern")
	end)

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	stations:start()

	Net.get("HomeSnapshot").OnClientEvent:Connect(function(snapshot)
		home = snapshot
		receivedAt = os.clock()
		HomeState.setHome(snapshot) -- 0.48: the book's World › Home page reads it
		refreshOffice()
		refreshBuilder()
		refreshLibrary()
		refreshShop()
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.5 then
			elapsed = 0
			tickBuilder()
			tickLibrary()
		end
	end)
end

return HomeController
