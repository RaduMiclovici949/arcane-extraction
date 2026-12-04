--!strict
-- 0.46 WP11 estate stations (display + intent only; the server decides):
--   Decor        : themes (M8.6), furniture catalog with every source
--                  (FDL.R7.41: gold, MOCK Robux, crafting, loot, achievements),
--                  placed pieces (move / store) and Undo; Place / Move open
--                  the placement preview (Util/PlacementMode, FD42.56)
--   Businesses   : business desk with the purchase preview (income before /
--                  after and the neighborhood cap, FB.24) and collect-all
--   Jobs         : every crafting and research job with timers and claim
--                  states (FD42.58, Util/JobRules.overview)
--   Noticeboard  : Community Hall noticeboard, community activity, the
--                  estates showcased in this server (CAT.nb.1, WS.18)
--   PropertyRow  : showcase opt-in, visiting controls with the permission
--                  preview, the searchable property directory (CAT.nb.2/4,
--                  QOL.62, FD42.40.b)
--   DryingRack / GasketBench / ColdBinding / BrassBench : the Community Hall
--                  regional facility of this neighborhood (CAT.nb.5)
-- State comes from HomeSnapshot, CraftJobs, CommunitySnapshot, VisitPreview,
-- PropertyDirectory and PropertySnapshot.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Furniture = require(Shared.Config.Furniture)
local Text = require(Shared.Util.Text)
local HouseThemes = require(Shared.Config.HouseThemes)
local Businesses = require(Shared.Config.Businesses)
local Crafting = require(Shared.Config.Crafting)
local Achievements = require(Shared.Config.Achievements)
local Products = require(Shared.Config.Products)
local BusinessRules = require(Shared.Util.BusinessRules)
local JobRules = require(Shared.Util.JobRules)
local EstateRules = require(Shared.Util.EstateRules)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ItemUi = require(Util.ItemUi)
local Stations = require(Util.Stations)
local CraftingWindow = require(Util.CraftingWindow)
local PlacementMode = require(Util.PlacementMode)
local FurnitureView = require(Util.FurnitureView)

local LocalPlayer = Players.LocalPlayer

local EstateController = {}
local InventoryController: any

local home: any = nil -- last HomeSnapshot
local homeAt = 0
local crafts: any = { jobs = {}, tracked = {}, now = 0 }
local craftsAt = 0

local function serverNow(): number
	if home then
		return home.now + (os.clock() - homeAt)
	end
	return crafts.now + (os.clock() - craftsAt)
end

function EstateController:Init(registry)
	InventoryController = registry.InventoryController
end

local function note(list: Instance, order: number, text: string, color: Color3?)
	local label = Ui.label(list, text, UDim2.new(1, -8, 0, 22), nil, 13, color or Ui.Colors.Gold)
	label.LayoutOrder = order
	label.Font = Enum.Font.GothamBold
end

local function mockPrice(sku: string): string
	local product = Products.BySku[sku]
	return if product then `R$ {product.displayPrice} (mock)` else "R$ (mock)"
end

---------------------------------------------------------------------------
-- Decor desk (M8.6, M8.7, FD42.56, FDL.R7.41)
---------------------------------------------------------------------------

local function sourcesText(def: Furniture.FurnitureDef): string
	if def.row then -- 0.47 F housing: the curated piece's own source
		return FurnitureView.sourceText(def.row)
	end
	local parts: { string } = {}
	local s = def.sources
	if s.gold then
		table.insert(parts, `{s.gold} g`)
	end
	if s.sku then
		table.insert(parts, "Robux (mock)")
	end
	if s.recipe then
		local recipe = Crafting.Recipes[s.recipe]
		table.insert(parts, `craft at {if recipe then Crafting.FacilityNames[recipe.where] else "?"}`)
	end
	if s.achievement then
		local achievement = Achievements.ById[s.achievement]
		table.insert(parts, `achievement {if achievement then achievement.displayName else s.achievement}`)
	end
	if s.loot then
		table.insert(parts, "blueprint loot")
	end
	return table.concat(parts, ", ")
end

local function buildDecor(stations: Stations.Manager, gui: ScreenGui): () -> ()
	local body = stations:window("Decor", "Decor & Themes", Vector2.new(640, 470))
	local status = Ui.label(body, "", UDim2.new(1, -130, 0, 30), UDim2.fromOffset(0, 0), 13, Ui.Colors.Muted)
	local undo = Ui.button(body, Text.get("Ui.Estate.UndoLast"), UDim2.fromOffset(120, 28), function()
		Net.get("RequestUndoDecor"):FireServer()
	end)
	undo.Position = UDim2.new(1, -120, 0, 0)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -36), UDim2.fromOffset(0, 36))

	local function startPlacing(id: string, moveIndex: number?, rotation: number?)
		if not home or not home.decor then
			return
		end
		stations:closeAll()
		local why = PlacementMode.start(gui, {
			id = id,
			moveIndex = moveIndex,
			tier = home.houseTier,
			pieces = home.decor.decor,
			rotation = rotation,
		})
		if why then
			status.Text = Text.format("Ui.Estate.CantPlace", { why = why })
		end
	end

	return function()
		Ui.clearRows(list)
		if not home or not home.decor then
			status.Text = Text.get("Ui.Estate.BuyAHouseAt")
			return
		end
		local decor = home.decor
		status.Text = Text.format(
			"Ui.Estate.PlacedPiecesThemesChange",
			{ decorCount = #decor.decor, maxPieces = decor.maxPieces }
		)
		local order = 0
		local function nextOrder(): number
			order += 1
			return order
		end
		note(list, nextOrder(), Text.get("Ui.Estate.Themes"))
		for _, theme in HouseThemes.List do
			local owned = table.find(decor.ownedThemes, theme.id) ~= nil
			local wearing = EstateRules.themeOf(decor.theme, theme.slot).id == theme.id
			local source = theme.source
			local how = if source.kind == "Gold"
				then `{source.price} g`
				elseif source.kind == "Level" then `level {source.level}`
				elseif source.kind == "Robux" then "Robux (mock)"
				else "free"
			local actions: { ItemUi.Action } = {}
			if owned and not wearing then
				table.insert(actions, {
					text = "Wear",
					onClick = function()
						Net.get("RequestSetTheme")
							:FireServer(theme.slot, if source.kind == "Free" then "" else theme.id)
					end,
				})
			elseif not owned and source.kind == "Gold" then
				table.insert(actions, {
					text = `{source.price} g`,
					onClick = function()
						Net.get("RequestBuyDecor"):FireServer("Theme", theme.id)
					end,
				})
			elseif not owned and source.kind == "Robux" and source.sku then
				local sku = source.sku :: string
				table.insert(actions, {
					text = mockPrice(sku),
					onClick = function()
						Net.get("RequestMockPurchase"):FireServer(sku)
					end,
				})
			end
			local state = if wearing then "  ·  wearing" elseif owned then "  ·  owned" else ""
			ItemUi.row(
				list,
				nextOrder(),
				`{theme.slot}: {theme.displayName}  ·  {how}{state}`,
				theme.color,
				actions,
				104
			)
		end

		note(list, nextOrder(), Text.get("Ui.Estate.Furniture"))
		-- 0.47 F: every 0.46 piece, plus the curated pieces you own (the
		-- showroom previews the whole catalogue)
		local ids: { string } = {}
		for id in Furniture.ById do
			table.insert(ids, id)
		end
		for _, id in home.ownedFurniture or {} do
			if Furniture.Catalog047[id] then
				table.insert(ids, id)
			end
		end
		table.sort(ids, function(a, b)
			return Furniture.Placeable[a].displayName < Furniture.Placeable[b].displayName
		end)
		for _, id in ids do
			local def = Furniture.Placeable[id]
			local owned = table.find(home.ownedFurniture or {}, id) ~= nil
			local actions: { ItemUi.Action } = {}
			if owned then
				table.insert(actions, {
					text = "Place",
					onClick = function()
						startPlacing(id)
					end,
				})
			else
				if def.sources.gold then
					table.insert(actions, {
						text = `{def.sources.gold} g`,
						onClick = function()
							Net.get("RequestBuyDecor"):FireServer("Furniture", id)
						end,
					})
				end
				if def.sources.sku then
					local sku = def.sources.sku :: string
					table.insert(actions, {
						text = mockPrice(sku),
						onClick = function()
							Net.get("RequestMockPurchase"):FireServer(sku)
						end,
					})
				end
			end
			ItemUi.row(
				list,
				nextOrder(),
				`{def.displayName}  ·  {table.concat(def.zones, "/")}  ·  {if owned then "owned" else sourcesText(def)}`,
				def.color,
				actions,
				104
			)
		end

		FurnitureView.roomRows(list, nextOrder, home)
		note(list, nextOrder(), Text.get("Ui.Estate.PlacedFurniture"))
		for index, piece in decor.decor do
			local def = Furniture.Placeable[piece.Id]
			ItemUi.row(
				list,
				nextOrder(),
				`{index}. {if def then def.displayName else piece.Id} ({piece.Zone}, {piece.R} deg)`,
				if def then def.color else Ui.Colors.Muted,
				{
					{
						text = "Store",
						onClick = function()
							Net.get("RequestRemoveDecor"):FireServer(index)
						end,
					},
					{
						text = "Move",
						onClick = function()
							startPlacing(piece.Id, index, piece.R)
						end,
					},
				},
				70
			)
		end
		if #decor.decor == 0 then
			note(list, nextOrder(), Text.get("Ui.Estate.NothingPlacedYetPick"), Ui.Colors.Muted)
		end
	end
end

---------------------------------------------------------------------------
-- Business desk (M8.28, FB.24, FB.25)
---------------------------------------------------------------------------

local function buildBusinesses(stations: Stations.Manager): (() -> (), () -> ())
	local body = stations:window("Businesses", "Business Desk", Vector2.new(640, 420))
	local till = Ui.label(body, "", UDim2.new(1, -150, 0, 44), UDim2.fromOffset(0, 0), 13, Ui.Colors.Gold)
	local collect = Ui.button(body, Text.get("Ui.Estate.CollectAll"), UDim2.fromOffset(140, 30), function()
		Net.get("RequestCollect"):FireServer()
	end, Color3.fromRGB(150, 120, 40))
	collect.Position = UDim2.new(1, -140, 0, 0)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -50), UDim2.fromOffset(0, 50))

	local function refresh()
		Ui.clearRows(list)
		local view = home and home.businesses
		if not view then
			return
		end
		local state = { Owned = view.owned, LastCollected = 0 }
		for i, def in Businesses.List do
			local preview = BusinessRules.preview(state, def.id, view.level, view.neighborhoodTier, view.hasHouse)
			if preview then
				local tier = view.owned[def.id] or 0
				local text = `{def.displayName} (L{def.level})  ·  tier {tier}/{Businesses.MaxTier}`
				local actions: { ItemUi.Action } = {}
				if preview.blocked then
					text ..= `  ·  {preview.blocked}`
				else
					text ..= `  ·  {preview.action} {preview.cost} g: {preview.rateBefore} -> {preview.rateAfter} g/h`
					if preview.rawAfter > preview.cap then
						text ..= ` (cap {preview.cap})`
					end
					table.insert(actions, {
						text = `{preview.action} {preview.cost}`,
						onClick = function()
							Net.get("RequestBusiness"):FireServer(def.id)
						end,
					})
				end
				ItemUi.row(list, i, text, if tier > 0 then Ui.Colors.Good else Ui.Colors.Text, actions, 104)
			end
		end
	end
	local function tick()
		local view = home and home.businesses
		if not view then
			till.Text = Text.get("Ui.Estate.BuyAHouseTo")
			return
		end
		local elapsed = os.clock() - homeAt
		local pending = if view.full
			then view.pending
			else math.min(
				view.pending + math.floor(view.rate * elapsed / 3600),
				math.floor(view.rate * view.capHours)
			)
		till.Text = Text.format("Ui.Estate.TillGoldEarningG", {
			pending = pending,
			value = if view.full then " (FULL)" else "",
			rate = view.rate,
			cap = view.cap,
			capHours = view.capHours,
		})
	end
	return refresh, tick
end

---------------------------------------------------------------------------
-- Jobs overview (FD42.58)
---------------------------------------------------------------------------

local function buildJobs(stations: Stations.Manager): () -> ()
	local body = stations:window("Jobs", "Crafting & Research", Vector2.new(600, 380))
	local header = Ui.label(body, "", UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, 0), 13, Ui.Colors.Muted)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -30), UDim2.fromOffset(0, 30))
	local shown = ""
	return function()
		local now = serverNow()
		local rows = JobRules.overview(crafts.jobs or {}, if home then home.research else nil, now)
		local lines: { string } = {}
		for _, row in rows do
			table.insert(lines, `{row.kind}:{row.id}:{row.state}:{math.ceil(row.endsAt - now)}`)
		end
		local key = table.concat(lines, "|")
		if key == shown then
			return
		end
		shown = key
		Ui.clearRows(list)
		local queues = if home and home.research then home.research.queues or 1 else 1
		header.Text = Text.format("Ui.Estate.JobSTimedCrafting", { rowsCount = #rows, queues = queues })
		for i, row in rows do
			local timeText = if row.state == "Ready"
				then (if row.kind == "Craft" then "ready to claim" else "finishing")
				else `{Ui.formatDuration(row.endsAt - now)} left`
			local actions: { ItemUi.Action } = {}
			if row.kind == "Craft" and row.state == "Ready" and row.facility then
				local facility = row.facility :: string
				table.insert(actions, {
					text = "Claim",
					onClick = function()
						Net.get("RequestCraftClaim"):FireServer(facility)
					end,
				})
			end
			local color = if row.state == "Ready"
				then Ui.Colors.Good
				elseif row.state == "Queued" then Ui.Colors.Muted
				else Ui.Colors.Info
			ItemUi.row(list, i, `{row.label}  ·  {row.place}  ·  {timeText}`, color, actions, 70)
		end
		if #rows == 0 then
			note(list, 1, Text.get("Ui.Estate.NothingCraftingOrResearching"), Ui.Colors.Muted)
		end
	end
end

---------------------------------------------------------------------------
-- Community Hall noticeboard (CAT.nb.1, WS.18, M8.14)
---------------------------------------------------------------------------

local function buildNoticeboard(stations: Stations.Manager): ((any) -> (), (any) -> ())
	local body = stations:window("Noticeboard", "Community Hall", Vector2.new(600, 480))
	local activityLabel = Ui.label(body, "", UDim2.new(1, -150, 0, 56), UDim2.fromOffset(0, 0), 13)
	local handIn = Ui.button(body, Text.get("Ui.Estate.HandIn"), UDim2.fromOffset(140, 30), function()
		Net.get("RequestCommunity"):FireServer("HandIn")
	end, Color3.fromRGB(60, 110, 70))
	handIn.Position = UDim2.new(1, -140, 0, 0)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -122), UDim2.fromOffset(0, 62))
	-- QOL.62: the permission preview of a showcased estate, before visiting
	local previewLabel = Ui.label(body, "", UDim2.new(1, -130, 0, 56), UDim2.new(0, 0, 1, -56), 12, Ui.Colors.Muted)
	previewLabel.TextYAlignment = Enum.TextYAlignment.Top
	local visitOwner: number? = nil
	local visit = Ui.button(body, Text.get("Ui.Estate.Visit"), UDim2.fromOffset(120, 30), function()
		if visitOwner then
			Net.get("RequestVisit"):FireServer(visitOwner)
		end
	end, Color3.fromRGB(70, 90, 150))
	visit.Position = UDim2.new(1, -120, 1, -56)
	visit.Visible = false
	local frame = body.Parent :: Frame
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			Net.get("RequestCommunity"):FireServer("Board")
		end
	end)
	local function showPreview(reply: any)
		previewLabel.Text =
			Text.format("Ui.Estate.SEstate", { name = reply.name, concat = table.concat(reply.preview.lines, " ") })
		visitOwner = reply.ownerUserId
		visit.Visible = reply.preview.canEnter == true
	end
	local function render(snapshot: any)
		Ui.clearRows(list)
		local act = snapshot.activity
		activityLabel.Text = if act
			then Text.format("Ui.Estate.HandInForGold", {
				displayName = act.displayName,
				description = act.description,
				per = act.per,
				material = act.material,
				gold = act.gold,
				handInsLeft = snapshot.handInsLeft,
				progress = math.min(snapshot.progress, snapshot.goal),
				goal = snapshot.goal,
			})
			else Text.get("Ui.Estate.NoCommunityActivityHere")
		handIn.Visible = act ~= nil
		local order = 0
		order += 1
		note(list, order, Text.get("Ui.Estate.Notices"))
		for _, text in snapshot.notices do
			order += 1
			local label = Ui.label(list, text, UDim2.new(1, -8, 0, 20), nil, 12)
			label.LayoutOrder = order
		end
		if #snapshot.notices == 0 then
			order += 1
			note(list, order, Text.get("Ui.Estate.NoNoticesYet"), Ui.Colors.Muted)
		end
		order += 1
		note(list, order, Text.get("Ui.Estate.ShowcasedEstatesInThis"))
		for _, row in snapshot.showcase do
			order += 1
			local ownerId = row.userId
			ItemUi.row(
				list,
				order,
				`{row.name}'s {row.house}  ·  {row.exterior} / {row.interior}  ·  {row.recommends} recommendations`,
				Ui.Colors.Info,
				{
					{
						text = "Recommend",
						onClick = function()
							Net.get("RequestRecommend"):FireServer(ownerId)
						end,
					},
					{
						text = "Visit info",
						onClick = function()
							Net.get("RequestVisitPreview"):FireServer(ownerId)
						end,
					},
				},
				84
			)
		end
	end
	return render, showPreview
end

---------------------------------------------------------------------------
-- Property Row: showcase, visiting controls, directory (CAT.nb.2/4, QOL.62, FD42.40.b)
---------------------------------------------------------------------------

type RowUi = {
	refresh: () -> (),
	onPreview: (any) -> (),
	onDirectory: (any) -> (),
	onProperty: (any) -> (),
}

local function buildPropertyRow(stations: Stations.Manager): RowUi
	local body = stations:window("PropertyRow", "Property Row", Vector2.new(660, 500))
	local estateLabel = Ui.label(body, "", UDim2.new(1, -170, 0, 26), UDim2.fromOffset(0, 0), 13)
	local showcase = Ui.button(body, "", UDim2.fromOffset(160, 26), function() end)
	showcase.Position = UDim2.new(1, -160, 0, 0)
	local visitsLabel = Ui.label(body, "", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 30), 13, Ui.Colors.Info)
	local modeButtons: { [string]: TextButton } = {}
	for i, mode in EstateRules.VisitModes do
		local button = Ui.button(body, mode, UDim2.fromOffset(96, 26), function()
			Net.get("RequestVisitPrivacy"):FireServer(mode)
			task.delay(0.3, function()
				Net.get("RequestVisitPreview"):FireServer(LocalPlayer.UserId)
			end)
		end)
		button.Position = UDim2.fromOffset((i - 1) * 100, 54)
		modeButtons[mode] = button
	end
	local eject = Ui.button(body, Text.get("Ui.Estate.SendVisitorsAway"), UDim2.fromOffset(160, 26), function()
		Net.get("RequestVisitorControl"):FireServer("Eject")
	end, Color3.fromRGB(120, 60, 60))
	eject.Position = UDim2.fromOffset(310, 54)
	local grantLabel = Ui.label(body, "", UDim2.new(1, 0, 0, 34), UDim2.fromOffset(0, 84), 12, Ui.Colors.Muted)

	local search = Instance.new("TextBox")
	search.Size = UDim2.new(1, -110, 0, 28)
	search.Position = UDim2.fromOffset(0, 122)
	search.BackgroundColor3 = Ui.Colors.PanelLight
	search.TextColor3 = Ui.Colors.Text
	search.PlaceholderText = Text.get("Ui.Estate.SearchEstatesOwnerNeighborhood")
	search.Text = ""
	search.TextSize = 14
	search.ClearTextOnFocus = false
	search.Parent = body
	local refreshButton = Ui.button(body, Text.get("Ui.Estate.Search"), UDim2.fromOffset(100, 28), function()
		Net.get("RequestPropertyDirectory"):FireServer()
	end)
	refreshButton.Position = UDim2.new(1, -100, 0, 122)
	local list = Ui.list(body, UDim2.new(1, 0, 1, -230), UDim2.fromOffset(0, 156))
	local previewLabel = Ui.label(body, "", UDim2.new(1, -130, 0, 64), UDim2.new(0, 0, 1, -66), 12)
	previewLabel.TextYAlignment = Enum.TextYAlignment.Top
	local visit = Ui.button(
		body,
		Text.get("Ui.Estate.Visit"),
		UDim2.fromOffset(120, 30),
		function() end,
		Color3.fromRGB(70, 90, 150)
	)
	visit.Position = UDim2.new(1, -120, 1, -64)
	visit.Visible = false

	local directory: any = { rows = {}, here = "" }
	local visitsMode: string? = nil
	local lastPreview: any = nil

	local function refresh()
		local estate = home and home.estate
		estateLabel.Text = if estate
			then Text.format("Ui.Estate.YourEstateRecommendations", {
				value = if estate.showcase then "in the showcase" else "not showcased",
				recommends = estate.recommends,
			})
			else Text.get("Ui.Estate.BuyAHouseTo2")
		showcase.Text = if estate and estate.showcase
			then Text.get("Ui.Estate.LeaveShowcase")
			else Text.get("Ui.Estate.JoinShowcase")
		visitsLabel.Text = if visitsMode
			then Text.format("Ui.Estate.VisitingControlsVisits", { visitsMode = visitsMode })
			else Text.get("Ui.Estate.VisitingControlsHouseVisits")
		for mode, button in modeButtons do
			button.BackgroundColor3 = if mode == visitsMode then Ui.Colors.Good else Ui.Colors.PanelLight
		end
		Ui.clearRows(list)
		local rows = EstateRules.filterDirectory(directory.rows, search.Text)
		for i, row in rows do
			local here = row.server == directory.here
			local ownerId = row.userId
			ItemUi.row(
				list,
				i,
				`{row.name}  ·  {row.neighborhood} {row.house}  ·  {row.exterior}/{row.interior}  ·  `
					.. `{row.recommends} rec.  ·  {row.pieces} decor  ·  {row.businesses} businesses  ·  `
					.. `visits {row.visits}{if here then "  ·  in this server" else ""}`,
				if here then Ui.Colors.Info else Ui.Colors.Text,
				{
					{
						text = "Preview",
						onClick = function()
							Net.get("RequestVisitPreview"):FireServer(ownerId)
						end,
					},
				},
				70
			)
		end
		if #rows == 0 then
			note(list, 1, Text.get("Ui.Estate.NoShowcasedEstatesMatch"), Ui.Colors.Muted)
		end
	end
	search.FocusLost:Connect(refresh)
	showcase.Activated:Connect(function()
		local estate = home and home.estate
		Net.get("RequestShowcase"):FireServer(not (estate and estate.showcase))
	end)
	visit.Activated:Connect(function()
		if lastPreview then
			Net.get("RequestVisit"):FireServer(lastPreview.ownerUserId)
		end
	end)
	local frame = body.Parent :: Frame
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			Net.get("RequestPropertyDirectory"):FireServer()
			Net.get("RequestVisitPreview"):FireServer(LocalPlayer.UserId)
		end
	end)

	return {
		refresh = refresh,
		onPreview = function(reply: any)
			local preview = reply.preview
			if reply.ownerUserId == LocalPlayer.UserId and reply.modes then
				local parts: { string } = {}
				for _, mode in EstateRules.VisitModes do
					local m = reply.modes[mode]
					table.insert(
						parts,
						`{mode}: friends {if m.friend then "may enter" else "can't"}, others {if m.other
							then "may enter"
							else "can't"}`
					)
				end
				local visitors = if #reply.visitors > 0 then table.concat(reply.visitors, ", ") else "nobody"
				grantLabel.Text = Text.format(
					"Ui.Estate.VisitorsNeverStoreTake",
					{ concat = table.concat(parts, "  ·  "), visitors = visitors }
				)
				return
			end
			lastPreview = reply
			previewLabel.Text =
				Text.format("Ui.Estate.SEstate2", { name = reply.name, concat = table.concat(preview.lines, "\n") })
			local row
			for _, r in directory.rows do
				if r.userId == reply.ownerUserId then
					row = r
				end
			end
			visit.Visible = preview.canEnter and (row == nil or row.server == directory.here)
		end,
		onDirectory = function(snapshot: any)
			directory = snapshot
			refresh()
		end,
		onProperty = function(snapshot: any)
			visitsMode = snapshot.visits
			refresh()
		end,
	}
end

function EstateController:Start()
	local gui = Ui.screen("Estate", 6)
	local stations = Stations.new(gui)
	local refreshDecor = buildDecor(stations, gui)
	local refreshBusinesses, tickBusinesses = buildBusinesses(stations)
	local refreshJobs = buildJobs(stations)
	local renderBoard, boardPreview = buildNoticeboard(stations)
	local row = buildPropertyRow(stations)
	-- CAT.nb.5: regional facilities (only this neighborhood's is built)
	for facility in Crafting.RegionalFacilities do
		CraftingWindow.build(stations, InventoryController, {
			stationType = facility,
			title = Crafting.FacilityNames[facility],
			where = { facility },
			salvage = false,
		})
	end
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	stations:start()

	Net.get("HomeSnapshot").OnClientEvent:Connect(function(snapshot)
		home = snapshot
		homeAt = os.clock()
		refreshDecor()
		refreshBusinesses()
		row.refresh()
	end)
	Net.get("CraftJobs").OnClientEvent:Connect(function(snapshot)
		crafts = snapshot
		craftsAt = os.clock()
	end)
	Net.get("CommunitySnapshot").OnClientEvent:Connect(renderBoard)
	Net.get("VisitPreview").OnClientEvent:Connect(function(reply)
		row.onPreview(reply)
		if reply.ownerUserId ~= LocalPlayer.UserId then
			boardPreview(reply)
		end
	end)
	Net.get("PropertyDirectory").OnClientEvent:Connect(row.onDirectory)
	Net.get("PropertySnapshot").OnClientEvent:Connect(row.onProperty)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.5 then
			elapsed = 0
			tickBusinesses()
			refreshJobs()
		end
	end)
end

return EstateController
