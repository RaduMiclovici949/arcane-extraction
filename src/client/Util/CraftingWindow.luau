--!strict
-- A crafting station window (display + intent only, CraftingService
-- decides): your materials, the recipes made here (Config/Crafting `where`),
-- and optionally a salvage list of the valuables in your stash with what
-- each gives (Util/Salvage). Used by the Tavern workbench and the home
-- Wand Workshop / Cauldron Hut.
-- 0.46 WP11: advanced recipes show their job time (M8.22, Util/JobRules);
-- the facility's running job shows with its timer and a Claim button; every
-- recipe can be tracked (QOL.13, its ingredient status shows in the row and
-- on stash inspection). Community Hall regional facilities use it too.
-- 0.47 E OB-E-26: `attune` lists your boss Focuses / Wardcoats in the
-- salvage column with an Attune button (Witness attunement through
-- RequestGearProject("Attune", uid); GearProjectService decides), so the
-- Tavern workbench attunes like the home gear bench.
-- 0.47 F (founder FA-0.47-11): `restore` adds a Restoration button (flag
-- Professions047) that asks GardenService for the home Workshop's stash
-- restoration list (RequestGarden("Restore")); ServiceDeskController shows it.
-- 0.48 WP08 (Ui048, PX05-44 / PX06-27): a finished job offers "Claim +
-- start again" (one click, the same two requests the player would send with
-- two: RequestCraftClaim then RequestCraft; Shared/Util/UiRules.craftActions)
-- and every recipe row says why it can't start yet (busy facility, first
-- missing ingredient or gold). Recipes, costs, timers and station gates are
-- unchanged and the server still decides every request.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local BossGear = require(Shared.Config.BossGear047)
local BossGearRules = require(Shared.Util.BossGearRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Crafting = require(Shared.Config.Crafting)
local Research = require(Shared.Config.Research)
local Salvage = require(Shared.Util.Salvage)
local JobRules = require(Shared.Util.JobRules)
local RecipeIndex = require(Shared.Util.RecipeIndex)
local ReleaseGates = require(Shared.Util.ReleaseGates)
local UiRules = require(Shared.Util.UiRules)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Ui)
local ItemUi = require(script.Parent.ItemUi)
local ItemCardView = require(script.Parent.ItemCardView)
local CardGrid = require(script.Parent.CardGrid)
local HomeState = require(script.Parent.HomeState)
local Handbook = require(script.Parent.Handbook)
local RecipeCards = require(Shared.Util.RecipeCards)

local CraftingWindow = {}

export type Options = {
	stationType: string,
	title: string,
	where: { string }, -- recipe `where` values shown here
	salvage: boolean, -- show the salvage list
	salvageBonus: number?, -- preview bonus (Wand Workshop)
	attune: boolean?, -- 0.47 E: boss-piece Witness attunement rows (needs `salvage`)
	restore: boolean?, -- 0.47 F: the home Workshop's stash restoration (FA-0.47-11)
}

local function costText(recipe: Crafting.Recipe): string
	local parts: { string } = {}
	for material, count in recipe.materials do
		table.insert(parts, `{count} {material}`)
	end
	table.sort(parts)
	for templateId, count in (recipe.valuables or {}) :: { [string]: number } do
		local template = Items[templateId]
		table.insert(parts, `{count}x {if template then template.displayName else templateId}`)
	end
	if recipe.gold then
		table.insert(parts, `{recipe.gold}g`)
	end
	-- 0.47 F recipes: a first inscription costs more (Util/RecipeGates); a
	-- research recipe names the research that teaches it (the server checks)
	if recipe.inscription then
		table.insert(parts, Text.format("Ui.CraftingWindow.FirstLearning", { gold = recipe.inscription.firstGold }))
	end
	if recipe.research then
		local def = Research.ById[recipe.research]
		table.insert(
			parts,
			Text.format("Ui.CraftingWindow.Research", { name = if def then def.displayName else recipe.research })
		)
	end
	return table.concat(parts, " + ")
end

local buildCards: (stations: any, inventory: any, options: Options) -> ()

function CraftingWindow.build(stations: any, inventory: any, options: Options)
	if FeatureFlags.isEnabled("Ui048") then
		buildCards(stations, inventory, options) -- 0.48 founder amendment: recipe cards
		return
	end
	local body = stations:window(options.stationType, options.title, Vector2.new(620, 440))
	local restore = options.restore == true and FeatureFlags.isEnabled("Professions047")
	local materialsLabel =
		Ui.label(body, "", UDim2.new(1, if restore then -100 else 0, 0, 34), UDim2.fromOffset(0, 0), 13, Ui.Colors.Gold)
	if restore then
		local button = Ui.button(body, Text.get("Ui.CraftingWindow.Restore"), UDim2.fromOffset(92, 26), function()
			Net.get("RequestGarden"):FireServer("Restore")
		end)
		button.Position = UDim2.new(1, -92, 0, 4)
	end
	local jobLabel = Ui.label(body, "", UDim2.new(1, -100, 0, 26), UDim2.fromOffset(0, 36), 13, Ui.Colors.Info)
	local claim = Ui.button(
		body,
		Text.get("Ui.CraftingWindow.Claim"),
		UDim2.fromOffset(92, 26),
		function() end,
		Color3.fromRGB(60, 120, 70)
	)
	claim.Position = UDim2.new(1, -92, 0, 36)
	claim.Visible = false
	local ui048 = FeatureFlags.isEnabled("Ui048")
	local againCalls: { UiRules.Call } = {}
	local again = Ui.button(body, Text.get("Ui.Craft048.ClaimAgain"), UDim2.fromOffset(150, 26), function()
		for _, call in againCalls do
			Net.get(call.remote):FireServer(table.unpack(call.args))
		end
	end, Color3.fromRGB(60, 120, 70))
	again.Position = UDim2.new(1, -248, 0, 36)
	again.Visible = false
	if ui048 then
		jobLabel.Size = UDim2.new(1, -252, 0, 26)
	end
	local recipeList =
		Ui.list(body, UDim2.new(if options.salvage then 0.55 else 1, -6, 1, -68), UDim2.fromOffset(0, 68))
	local salvageList: ScrollingFrame? = nil
	if options.salvage then
		ItemUi.header(body, "Salvage (from your stash)", 350, 68, 250)
		salvageList = Ui.list(body, UDim2.new(0.45, 0, 1, -94), UDim2.new(0.55, 0, 0, 94))
	end
	local jobs: any = { jobs = {}, tracked = {}, now = 0 }
	local jobsAt = 0
	local latestInventory: any = nil
	local claimFacility: string? = nil
	claim.Activated:Connect(function()
		if claimFacility then
			Net.get("RequestCraftClaim"):FireServer(claimFacility)
		end
	end)

	-- Recipes don't change; list them once, sorted by output name (0.47 H
	-- release: without the recipes a flag holds back, Shared/Util/ReleaseGates)
	local ids: { string } = {}
	for id, recipe in Crafting.Recipes do
		if table.find(options.where, recipe.where) and ReleaseGates.recipeLive(id, recipe) then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a, b)
		return Items[Crafting.Recipes[a].output].displayName < Items[Crafting.Recipes[b].output].displayName
	end)
	local function renderRecipes()
		Ui.clearRows(recipeList)
		local tracked = jobs.tracked or {}
		local counts = if latestInventory then RecipeIndex.counts(latestInventory.stash) else {}
		local materials = if latestInventory then latestInventory.materials or {} else {}
		local gold = Players.LocalPlayer:GetAttribute("Gold") or 0
		for i, id in ids do
			local recipe = Crafting.Recipes[id]
			local output = Items[recipe.output]
			local level = if recipe.workshopLevel then `  ·  needs L{recipe.workshopLevel}` else ""
			local seconds = JobRules.craftSeconds(recipe)
			local timed = if seconds > 0 then `  ·  {Ui.formatDuration(seconds)} job` else ""
			local isTracked = table.find(tracked, id) ~= nil
			local status = if isTracked then RecipeIndex.status(id, materials, counts, gold :: number) else nil
			local trackText = if status then (if status.ready then "  ·  TRACKED: ready" else "  ·  TRACKED") else ""
			local text = `{if recipe.count > 1 then `{recipe.count}x ` else ""}{output.displayName}  ·  {costText(
				recipe
			)}{level}{timed}{trackText}`
			if ui048 then
				-- PX06-27: why it can't start yet (the server still decides)
				local busy = seconds > 0 and (jobs.jobs or {})[recipe.where] ~= nil
				local reason =
					UiRules.craftReason(status or RecipeIndex.status(id, materials, counts, gold :: number), busy)
				if reason then
					text ..= `  ·  {Text.format(reason.key, reason.args)}`
				end
			end
			ItemUi.row(recipeList, i, text, ItemUi.colorOf(output), {
				{
					text = if seconds > 0 then "Start" else "Craft",
					onClick = function()
						Net.get("RequestCraft"):FireServer(id)
					end,
				},
				{
					text = if isTracked then "Untrack" else "Track",
					onClick = function()
						Net.get("RequestTrackRecipe"):FireServer(id, not isTracked)
					end,
				},
			}, 60)
		end
	end
	renderRecipes()

	-- The facility's timed job (M8.22): timer, then Claim
	local function tickJob()
		local now = jobs.now + (os.clock() - jobsAt)
		claimFacility = nil
		for _, where in options.where do
			local job = (jobs.jobs or {})[where]
			if job then
				claimFacility = where
				local ready = now >= job.endsAt
				jobLabel.Text = `{Crafting.FacilityNames[where] or where}: {JobRules.recipeLabel(job.recipe)} `
					.. (if ready then "is ready to claim." else `ready in {Ui.formatDuration(job.endsAt - now)}.`)
				claim.Visible = ready
				if ui048 then
					local actions = UiRules.craftActions(where, job, now, ids)
					againCalls = {}
					for _, action in actions do
						if action.id == "ClaimAgain" then
							againCalls = action.calls
						end
					end
					again.Visible = #againCalls > 0
				end
				return
			end
		end
		claim.Visible = false
		again.Visible = false
		jobLabel.Text = Text.get("Ui.CraftingWindow.AdvancedRecipesTier2")
	end
	Net.get("CraftJobs").OnClientEvent:Connect(function(snapshot: any)
		jobs = snapshot
		jobsAt = os.clock()
		HomeState.setJobs(snapshot)
		tickJob()
		renderRecipes()
	end)
	task.spawn(function()
		while body.Parent do
			task.wait(0.5)
			if (body.Parent :: Frame).Visible then
				tickJob()
			end
		end
	end)

	inventory:OnChanged(function(snapshot: any)
		latestInventory = snapshot
		renderRecipes()
		local parts: { string } = {}
		for _, material in Crafting.Materials do
			table.insert(parts, `{material} {(snapshot.materials or {})[material] or 0}`)
		end
		materialsLabel.Text = Text.format("Ui.CraftingWindow.Materials", { concat = table.concat(parts, "   ") })
		local list = salvageList
		if list then
			Ui.clearRows(list)
			local order = 0
			for _, item in snapshot.stash do
				local yield = Salvage.yield(item, options.salvageBonus)
				if yield then
					order += 1
					local parts2: { string } = {}
					for material, count in yield do
						table.insert(parts2, `{count} {material}`)
					end
					table.sort(parts2)
					ItemUi.row(
						list,
						order,
						`{ItemUi.name(item)} → {table.concat(parts2, ", ")}`,
						ItemUi.colorOf(item),
						{
							{
								text = "Salvage",
								onClick = function()
									-- 0.48 WP06 (PX02-53, Loot048): favorite / valuable / irreplaceable
									-- items ask first; others salvage at once (flag off: always at once)
									ItemCardView.confirm(
										list.Parent or list,
										item,
										"Salvage",
										ItemCardView.ctx(snapshot, "Stash"),
										function()
											Net.get("RequestSalvage"):FireServer(item.uid)
										end
									)
								end,
							},
						},
						64
					)
				end
			end
			if options.attune and FeatureFlags.isEnabled("Bosses047") then
				local gold = (Players.LocalPlayer:GetAttribute("Gold") :: number?) or 0
				local attuneOrder = -100
				for _, item in snapshot.stash do
					local def = BossGearRules.traitOf(item)
					if def and not def.witnessed and not item.bound then
						attuneOrder += 1
						local blocked = BossGearRules.attuneBlocked(item, snapshot.stash, gold)
						local seal = Items[BossGear.Seals[def.boss]]
						ItemUi.row(
							list,
							attuneOrder,
							Text.format("Ui.CraftingWindow.AttuneRow", {
								item = ItemUi.name(item),
								trait = def.displayName,
								seal = if seal then seal.displayName else "",
								gold = BossGear.AttuneGold[def.tier],
								status = Text.get(blocked or "Ui.CraftingWindow.AttuneReady"),
							}),
							ItemUi.colorOf(item),
							{
								{
									text = Text.get("Ui.CraftingWindow.Attune"),
									onClick = function()
										Net.get("RequestGearProject"):FireServer("Attune", item.uid)
									end,
								},
							},
							64
						)
					end
				end
			end
		end
	end)
end

-- 0.48 founder amendment (Home lane, Ui048): the same station as recipe
-- cards. Materials as chips on top; the facility's job with its time and
-- Claim / Claim + start again; filters by state (Ready / Busy / Missing /
-- Locked / Tracked) and by kind; each recipe a card with what it makes, every
-- ingredient as have / need, its gates (facility tier, station level,
-- research: met or not; boss, quest, extraction proof, inscription: checked
-- by the server when you craft), its time and why it can't start yet, with
-- Craft / Start and Track on the card. Salvage and attunement are cards in
-- the side column. The requests are exactly the inherited ones.
local PER_PAGE = 12

buildCards = function(stations: any, inventory: any, options: Options)
	local body = stations:window(options.stationType, options.title, Vector2.new(880, 580))
	local restore = options.restore == true and FeatureFlags.isEnabled("Professions047")
	local side = options.salvage
	-- header: materials (chips) + Restoration + help
	local header = Instance.new("Frame")
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, -(if restore then 160 else 40), 0, 56)
	header.Parent = body
	local helpButton = Handbook.button(body, "Currencies", 28)
	helpButton.Position = UDim2.new(1, -28, 0, 0)
	if restore then
		local button = Ui.button(body, Text.get("Ui.CraftingWindow.Restore"), UDim2.fromOffset(112, 28), function()
			Net.get("RequestGarden"):FireServer("Restore")
		end)
		button.Position = UDim2.new(1, -150, 0, 0)
	end
	-- the facility's job
	local jobLabel = Ui.label(body, "", UDim2.new(1, -330, 0, 28), UDim2.fromOffset(0, 60), 14, Ui.Colors.Info)
	local claim = Ui.button(
		body,
		Text.get("Ui.CraftingWindow.Claim"),
		UDim2.fromOffset(110, 28),
		function() end,
		Color3.fromRGB(60, 120, 70)
	)
	claim.Position = UDim2.new(1, -110, 0, 60)
	claim.Visible = false
	local againCalls: { UiRules.Call } = {}
	local again = Ui.button(body, Text.get("Ui.Craft048.ClaimAgain"), UDim2.fromOffset(190, 28), function()
		for _, call in againCalls do
			Net.get(call.remote):FireServer(table.unpack(call.args))
		end
	end, Color3.fromRGB(60, 120, 70))
	again.Position = UDim2.new(1, -306, 0, 60)
	again.Visible = false
	local top = 96
	local recipeList = Ui.list(body, UDim2.new(if side then 0.66 else 1, -6, 1, -top), UDim2.fromOffset(0, top))
	local sideList: ScrollingFrame? = nil
	if side then
		local title = Ui.label(
			body,
			Text.get("Ui.Home.Craft.SalvageTitle"),
			UDim2.new(0.34, 0, 0, 22),
			UDim2.new(0.66, 0, 0, top),
			14,
			Ui.Colors.Gold
		)
		title.Font = Enum.Font.GothamBold
		sideList = Ui.list(body, UDim2.new(0.34, 0, 1, -top - 26), UDim2.new(0.66, 0, 0, top + 26))
	end

	local jobs: any = { jobs = {}, tracked = {}, now = 0 }
	local jobsAt = 0
	local latest: any = nil
	local claimFacility: string? = nil
	local filter = "All"
	local category = "All"
	local page = 1
	claim.Activated:Connect(function()
		if claimFacility then
			Net.get("RequestCraftClaim"):FireServer(claimFacility)
		end
	end)

	local ids: { string } = {}
	for id, recipe in Crafting.Recipes do
		if table.find(options.where, recipe.where) and ReleaseGates.recipeLive(id, recipe) then
			table.insert(ids, id)
		end
	end

	local function facts(): RecipeCards.Facts
		local home = HomeState.home()
		local done: { [string]: boolean }? = nil
		local level: number? = nil
		local tier: number? = nil
		if home then
			done = {}
			for _, id in (home.research and home.research.done) or {} do
				(done :: { [string]: boolean })[id] = true
			end
			tier = home.facilityTier or home.houseTier
			local building = Crafting.Stations[options.where[1]]
			if building then
				level = 0
				for _, view in home.buildings or {} do
					if view.type == building then
						level = view.level
					end
				end
			end
		end
		local busy = false
		for _, where in options.where do
			if (jobs.jobs or {})[where] ~= nil then
				busy = true
			end
		end
		return {
			materials = if latest then latest.materials or {} else {},
			counts = if latest then RecipeIndex.counts(latest.stash) else {},
			gold = (Players.LocalPlayer:GetAttribute("Gold") :: number?) or 0,
			facilityTier = tier,
			stationLevel = level,
			researchDone = done,
			busy = busy,
			tracked = jobs.tracked or {},
		}
	end

	local function stateText(state: string): string
		return Text.get(`Ui.Home.State.{state}`)
	end

	local function stateColor(state: string): Color3
		return if state == "Ready"
			then Ui.Colors.Good
			elseif state == "Busy" then Ui.Colors.Info
			elseif state == "Missing" then Ui.Colors.Gold
			else Ui.Colors.Muted
	end

	local function toCard(card: RecipeCards.Card): CardGrid.Card
		local chips: { CardGrid.Chip } = {}
		for _, need in card.needs do
			table.insert(chips, {
				text = if need.gold
					then Text.format("Ui.Home.Chip.GoldNeed", { need = need.need })
					else Text.format("Ui.Home.Chip.Need", { name = need.name, have = need.have, need = need.need }),
				good = need.met,
			})
		end
		for _, gate in card.gates do
			table.insert(chips, { text = Text.format(gate.key, gate.args), good = gate.met })
		end
		local lines: { string } = {}
		if card.reason then
			table.insert(
				lines,
				Text.format("Ui.Home.Craft.Why", { reason = Text.format(card.reason.key, card.reason.args) })
			)
		end
		local actions: { CardGrid.Action } = {
			{
				text = Text.get(if card.seconds > 0 then "Ui.Home.Craft.Start" else "Ui.Home.Craft.Make"),
				primary = card.state == "Ready",
				onClick = function()
					Net.get("RequestCraft"):FireServer(card.id)
				end,
			},
			{
				text = Text.get(if card.tracked then "Ui.Home.Craft.Untrack" else "Ui.Home.Craft.Track"),
				onClick = function()
					Net.get("RequestTrackRecipe"):FireServer(card.id, not card.tracked)
				end,
			},
		}
		return {
			title = if card.count > 1
				then Text.format("Ui.Home.Craft.Count", { n = card.count, name = card.title })
				else card.title,
			subtitle = Text.format("Ui.Home.Craft.Meta", {
				kind = Text.get(`Ui.Home.Category.{card.category}`),
				tier = card.tier,
				time = if card.seconds > 0
					then Text.format("Ui.Home.Craft.Timed", { time = Ui.formatDuration(card.seconds) })
					else Text.get("Ui.Home.Craft.Instant"),
			}),
			badge = stateText(card.state),
			accent = stateColor(card.state),
			muted = card.state == "Locked",
			chips = chips,
			lines = lines,
			actions = actions,
		}
	end

	local render: () -> ()
	render = function()
		Ui.clearRows(recipeList)
		local f = facts()
		local cards: { RecipeCards.Card } = {}
		for _, id in ids do
			local card = RecipeCards.recipe(id, f)
			if card then
				table.insert(cards, card)
			end
		end
		RecipeCards.sort(cards)
		local tally = RecipeCards.tally(cards)
		local options1: { { id: string, text: string } } = {}
		local stateIds: { string } = { "All", "Ready", "Busy", "Missing", "Locked", "Tracked" }
		for _, id in stateIds do
			if id == "All" or (tally[id] or 0) > 0 then
				table.insert(options1, {
					id = id :: string,
					text = Text.format(
						"Ui.Home.Filter.Count",
						{ name = Text.get(`Ui.Home.Filter.{id}`), n = tally[id] }
					),
				})
			end
		end
		CardGrid.tabs(recipeList, options1, filter, function(id: string)
			filter = id
			page = 1
			render()
		end, 1)
		local present: { [string]: boolean } = {}
		for _, card in cards do
			present[card.category] = true
		end
		local options2: { { id: string, text: string } } =
			{ { id = "All", text = Text.get("Ui.Home.Filter.AllKinds") } }
		for _, name in RecipeCards.Categories do
			if present[name] then
				table.insert(options2, { id = name, text = Text.get(`Ui.Home.Category.{name}`) })
			end
		end
		if #options2 > 2 then
			CardGrid.tabs(recipeList, options2, category, function(id: string)
				category = id
				page = 1
				render()
			end, 2)
		end
		local shown = RecipeCards.filter(cards, filter)
		if category ~= "All" then
			shown = RecipeCards.filter(shown, `Cat:{category}`)
		end
		if #shown == 0 then
			local empty = Ui.label(recipeList, Text.get("Ui.Home.Craft.None"), UDim2.new(1, -8, 0, 28), nil, 13)
			empty.TextColor3 = Ui.Colors.Muted
			empty.LayoutOrder = 3
		end
		local pageCards, index, pages = RecipeCards.page(shown, page, PER_PAGE)
		page = index
		local specs: { CardGrid.Card } = {}
		for _, card in pageCards do
			table.insert(specs, toCard(card))
		end
		CardGrid.render(recipeList, specs, { minWidth = 260, order = 4 })
		if pages > 1 then
			CardGrid.tabs(
				recipeList,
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
					render()
				end,
				5
			)
		end
	end

	local function renderHeader()
		Ui.clearRows(header)
		for _, child in header:GetChildren() do
			child:Destroy()
		end
		local materials = if latest then latest.materials or {} else {}
		local chips: { CardGrid.Chip } = {}
		for _, material in Crafting.Materials do
			table.insert(
				chips,
				{ text = Text.format("Ui.Home.Chip.Material", { name = material, n = materials[material] or 0 }) }
			)
		end
		local title = Ui.label(header, Text.get("Ui.Home.Craft.MaterialsTitle"), UDim2.new(1, 0, 0, 18), nil, 12)
		title.TextColor3 = Ui.Colors.Muted
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Position = UDim2.fromOffset(0, 20)
		holder.Size = UDim2.new(1, 0, 0, 34)
		holder.Parent = header
		local flowLayout = Instance.new("UIListLayout")
		flowLayout.FillDirection = Enum.FillDirection.Horizontal
		flowLayout.Wraps = true
		flowLayout.Padding = UDim.new(0, 4)
		flowLayout.SortOrder = Enum.SortOrder.LayoutOrder
		flowLayout.Parent = holder
		for index, chip in chips do
			local label = Ui.label(holder, chip.text, UDim2.new(), nil, 13)
			label.AutomaticSize = Enum.AutomaticSize.XY
			label.TextWrapped = false
			label.BackgroundTransparency = 0
			label.BackgroundColor3 = Ui.Colors.PanelLight
			label.LayoutOrder = index
			local pad = Instance.new("UIPadding")
			pad.PaddingLeft = UDim.new(0, 6)
			pad.PaddingRight = UDim.new(0, 6)
			pad.PaddingTop = UDim.new(0, 2)
			pad.PaddingBottom = UDim.new(0, 2)
			pad.Parent = label
		end
	end

	local function renderSide()
		local list = sideList
		if not list or not latest then
			return
		end
		Ui.clearRows(list)
		local specs: { CardGrid.Card } = {}
		local snapshot = latest
		for _, item in snapshot.stash do
			local yield = Salvage.yield(item, options.salvageBonus)
			if yield then
				local chips: { CardGrid.Chip } = {}
				for material, count in yield do
					table.insert(
						chips,
						{ text = Text.format("Ui.Home.Chip.Material", { name = material, n = count }), good = true }
					)
				end
				table.sort(chips, function(a, b)
					return a.text < b.text
				end)
				table.insert(specs, {
					title = ItemUi.name(item),
					accent = ItemUi.colorOf(item),
					chips = chips,
					actions = {
						{
							text = Text.get("Ui.Home.Craft.Salvage"),
							onClick = function()
								ItemCardView.confirm(
									list.Parent or list,
									item,
									"Salvage",
									ItemCardView.ctx(snapshot, "Stash"),
									function()
										Net.get("RequestSalvage"):FireServer(item.uid)
									end
								)
							end,
						},
					},
				})
			end
		end
		if options.attune and FeatureFlags.isEnabled("Bosses047") then
			local gold = (Players.LocalPlayer:GetAttribute("Gold") :: number?) or 0
			for _, item in snapshot.stash do
				local def = BossGearRules.traitOf(item)
				if def and not def.witnessed and not item.bound then
					local blocked = BossGearRules.attuneBlocked(item, snapshot.stash, gold)
					local seal = Items[BossGear.Seals[def.boss]]
					table.insert(specs, 1, {
						title = ItemUi.name(item),
						subtitle = def.displayName,
						badge = Text.get("Ui.CraftingWindow.Attune"),
						accent = ItemUi.colorOf(item),
						chips = {
							{ text = if seal then seal.displayName else "" },
							{ text = Text.format("Ui.Home.Chip.Gold", { gold = BossGear.AttuneGold[def.tier] }) },
						},
						lines = { Text.get(blocked or "Ui.CraftingWindow.AttuneReady") },
						actions = {
							{
								text = Text.get("Ui.CraftingWindow.Attune"),
								onClick = function()
									Net.get("RequestGearProject"):FireServer("Attune", item.uid)
								end,
							},
						},
					})
				end
			end
		end
		if #specs == 0 then
			local empty = Ui.label(list, Text.get("Ui.Home.Craft.NoSalvage"), UDim2.new(1, -8, 0, 40), nil, 13)
			empty.TextColor3 = Ui.Colors.Muted
			return
		end
		CardGrid.render(list, specs, { minWidth = 400 })
	end

	local function tickJob()
		local now = jobs.now + (os.clock() - jobsAt)
		claimFacility = nil
		for _, where in options.where do
			local job = (jobs.jobs or {})[where]
			if job then
				claimFacility = where
				local ready = now >= job.endsAt
				jobLabel.Text = if ready
					then Text.format("Ui.Home.Craft.JobReady", { name = JobRules.recipeLabel(job.recipe) })
					else Text.format(
						"Ui.Home.Craft.JobRunning",
						{ name = JobRules.recipeLabel(job.recipe), time = Ui.formatDuration(job.endsAt - now) }
					)
				claim.Visible = ready
				againCalls = {}
				for _, action in UiRules.craftActions(where, job, now, ids) do
					if action.id == "ClaimAgain" then
						againCalls = action.calls
					end
				end
				again.Visible = #againCalls > 0
				return
			end
		end
		claim.Visible = false
		again.Visible = false
		jobLabel.Text = Text.get("Ui.Home.Craft.JobIdle")
	end

	Net.get("CraftJobs").OnClientEvent:Connect(function(snapshot: any)
		jobs = snapshot
		jobsAt = os.clock()
		HomeState.setJobs(snapshot)
		tickJob()
		render()
	end)
	local frame = body.Parent :: GuiObject
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			render() -- facility tier / research may have changed at home
		end
	end)
	task.spawn(function()
		while body.Parent do
			task.wait(0.5)
			if frame.Visible then
				tickJob()
			end
		end
	end)
	inventory:OnChanged(function(snapshot: any)
		latest = snapshot
		renderHeader()
		render()
		renderSide()
	end)
	renderHeader()
	render()
	tickJob()
end

return CraftingWindow
