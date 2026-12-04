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

function HomeController:Start()
	local gui = Ui.screen("Neighborhood", 6)
	Ui.goldPanel(gui, LocalPlayer)

	local stations = Stations.new(gui)
	local refreshOffice = buildHouseOffice(stations)
	local refreshBuilder, tickBuilder = buildBuilder(stations)
	local refreshLibrary, tickLibrary = buildLibrary(stations)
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
