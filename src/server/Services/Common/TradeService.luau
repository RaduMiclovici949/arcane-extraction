--!strict
-- Direct player-to-player trades (0.3 completion, WP6). OFF by default
-- (Market flag) until the founder-side gate passes: crash-at-every-step
-- runs on real DataStore profiles in the published test universe.
-- Protocol: Util/TradeLedger (one atomic trade record per trade; each
-- profile applies its own side once). Owner of the save's `Trades`.
--   RequestTradeOffer(buyerUserId, uid, price)  seller, Tavern, same server
--   RequestTradeAccept(tradeId)                 buyer
--   RequestTradeCancel(tradeId)                 seller, before acceptance
--   -> TradeOffer({ tradeId, from, item, price }) to the buyer
--   -> MarketHistory({ templateId?, sales, summary?, mine }) (0.45): recent
--      anonymous market sales + price range of the searched item, and the
--      player's own bought/sold trades (Util/TradeHistory).
-- Fee: Util/EconomyRules.marketCosts tax (a gold sink). Open trade ids are
-- kept in save.Trades.Open and synced on every load, so a participant who
-- was offline (or a crash) finishes the trade later; nothing is lost.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local Factions = require(Shared.Config.Factions)
local Util = script.Parent.Parent.Parent.Util
local TradeLedger = require(Util.TradeLedger)
local EconomyRules = require(Util.EconomyRules)
local MarketIndex = require(Util.MarketIndex)
local TradeHistory = require(Util.TradeHistory)
local ItemRules = require(Shared.Util.ItemRules)
local RateLimit = require(Util.RateLimit)
local TradeRules = require(Util.TradeRules)
local TextFilter = require(Util.TextFilter)
local Analytics = require(Util.Analytics)
local Shops = require(Shared.Config.Shops)

local TradeService = {}

local DataService: any
local InventoryService: any
local SocialService: any
local RaidService: any
local ProgressExtrasService: any
local Notify = Net.get("Notify")
local OfferRemote = Net.get("TradeOffer")
local canRequest = RateLimit.new(1)

local store: TradeLedger.Store
local index: any
local MarketResults = Net.get("MarketResults")
local MarketHistory = Net.get("MarketHistory")

-- 0.45: history rows for both sides once the buyer's accept committed.
local function recordHistory(tradeId: string)
	local record = store.update(`trade:{tradeId}`, function()
		return nil
	end)
	if record and record.state == "Accepted" then
		TradeHistory.recordSale(index, record, ItemRules.rarityOf(record.item), os.time())
	end
end

local function sendHistory(player: Player, templateId: string?, rarity: string?, listings: { any }?)
	local save = DataService:GetData(player)
	local payload: { [string]: any } = {
		mine = TradeHistory.mine(index, player.UserId),
		searches = save and save.Trades.Searches or {}, -- 0.46 QOL.40
	}
	if templateId then
		local view = TradeHistory.view(index, templateId, rarity, listings or {})
		payload.templateId = templateId
		payload.sales = view.sales
		payload.summary = view.summary
	end
	MarketHistory:FireClient(player, payload)
end

local function liveStore(): TradeLedger.Store
	local dataStore = DataStoreService:GetDataStore("Trades_v1")
	return {
		update = function(key, fn)
			local result
			local ok = pcall(function()
				result = dataStore:UpdateAsync(key, fn)
			end)
			return if ok then result else nil
		end,
	}
end

local function enabled(): boolean
	return FeatureFlags.isEnabled("Market")
end

local function track(save: any, tradeId: string, open: boolean)
	save.Trades.Open[tradeId] = if open then true else nil
end

local function syncAll(player: Player, save: any)
	for tradeId: string in table.clone(save.Trades.Open) :: { [string]: boolean } do
		if string.find(tradeId, ":", 1, true) then
			continue -- 0.46: "swap:<id>" records belong to DirectTradeService
		end
		TradeLedger.sync(store, save, player.UserId, tradeId)
		local record = store.update(`trade:{tradeId}`, function()
			return nil
		end)
		local done = record
			and (
				record.state == "Cancelled"
				or (record.state == "Accepted" and save.Trades.Applied[`{tradeId}:proceeds`])
				or (
					record.state == "Accepted"
					and record.buyer == player.UserId
					and save.Trades.Applied[`{tradeId}:receive`]
				)
			)
		if done then
			track(save, tradeId, false)
		end
	end
end

local function onOffer(player: Player, buyerId: unknown, uid: unknown, price: unknown)
	if typeof(buyerId) ~= "number" or typeof(uid) ~= "string" or typeof(price) ~= "number" then
		return
	end
	if not canRequest(player) or not enabled() or PlaceInfo.kind() ~= "Tavern" then
		return
	end
	local buyer = Players:GetPlayerByUserId(buyerId :: number)
	local save = DataService:GetData(player)
	if not buyer or buyer == player or not save or save.Run then
		return
	end
	-- 0.46 FD42.55.b / QOL.59: the buyer's trade-request privacy and blocks
	if SocialService and not SocialService:Allows(player, buyer, "Trades") then
		Notify:FireClient(
			player,
			Text.format("Trade.IsntTakingTradeRequests", { DisplayName = buyer.DisplayName }),
			"bad"
		)
		return
	end
	local _, tax = EconomyRules.marketCosts(price :: number)
	local tradeId = HttpService:GenerateGUID(false)
	local record, reason = TradeLedger.list(store, save, player.UserId, tradeId, uid :: string, price :: number, tax)
	if not record then
		Notify:FireClient(player, Text.format("Trade.CantOffer", { reason = reason }), "bad")
		return
	end
	track(save, tradeId, true)
	DataService:SaveNow(player)
	OfferRemote:FireClient(
		buyer,
		{ tradeId = tradeId, from = player.DisplayName, item = record.item, price = record.price }
	)
	Notify:FireClient(player, Text.get("Trade.OfferSent"), "info")
end

local function onAccept(player: Player, tradeId: unknown)
	if typeof(tradeId) ~= "string" or #tradeId > 64 or not canRequest(player) or not enabled() then
		return
	end
	local save = DataService:GetData(player)
	if not save or save.Run then
		return
	end
	track(save, tradeId :: string, true)
	local ok, reason = TradeLedger.accept(store, save, player.UserId, tradeId :: string)
	if not ok then
		track(save, tradeId :: string, false)
		Notify:FireClient(player, Text.format("Trade.TradeFailed", { reason = reason }), "bad")
		return
	end
	DataService:SaveNow(player)
	-- history is auxiliary: a failure there must never stop delivery below
	local historyOk, historyError = pcall(function()
		recordHistory(tradeId :: string)
	end)
	if not historyOk then
		warn(`[TradeService] trade history not recorded for {tradeId}: {historyError}`)
	end
	-- the seller finishes now if here, else on their next load
	local record = store.update(`trade:{tradeId}`, function()
		return nil
	end)
	if record then
		Analytics.economy(player, "Sink", record.price, "Trade", record.item.id)
		Analytics.event(player, "TradeAccepted", record.price, { item = record.item.id })
	end
	for _, other in Players:GetPlayers() do
		local otherSave = other ~= player and DataService:GetData(other)
		if otherSave and otherSave.Trades.Open[tradeId] then
			if SocialService then
				SocialService:RecordMet(player, other, "Trade")
			end
			-- M9.9 / M9.10: a completed market trade for both sides
			for _, side in { player, other } do
				RaidService:CountStat(side, "Trades")
				if ProgressExtrasService then
					ProgressExtrasService:AddReputation(side, "Exchange", Factions.Gain.Trade)
				end
			end
			syncAll(other, otherSave)
			DataService:SaveNow(other)
			Notify:FireClient(other, Text.get("Trade.YourItemSold"), "good")
		end
	end
	syncAll(player, save)
	InventoryService:Refresh(player)
	Notify:FireClient(player, Text.get("Trade.TradeComplete"), "good")
end

local function onCancel(player: Player, tradeId: unknown)
	if typeof(tradeId) ~= "string" or #tradeId > 64 or not canRequest(player) or not enabled() then
		return
	end
	local save = DataService:GetData(player)
	if save and TradeLedger.cancel(store, save, player.UserId, tradeId :: string) then
		track(save, tradeId :: string, false)
		Notify:FireClient(player, Text.get("Trade.OfferCancelledTheItem"), "info")
	end
end

-- Cross-server market (same records; any buyer, any server). Level 5,
-- 3 free listings, 1 % listing fee (sink) + 5 % sale tax, 24 h listings.
local function onMarketList(player: Player, uid: unknown, price: unknown)
	if typeof(uid) ~= "string" or typeof(price) ~= "number" or not canRequest(player) or not enabled() then
		return
	end
	if PlaceInfo.kind() ~= "Tavern" then
		return
	end
	local save = DataService:GetData(player)
	if not save or save.Run or not EconomyRules.canTrade(save.Level or 1, true) then
		Notify:FireClient(
			player,
			Text.format("Trade.TheMarketOpensAt", { MarketMinLevel = EconomyRules.MarketMinLevel }),
			"bad"
		)
		return
	end
	local open = 0
	for tradeId in save.Trades.Open do
		if not string.find(tradeId, ":", 1, true) then
			open += 1
		end
	end
	-- 0.46 M6.G2: 3 free + levels 20/40/60/80 + paid Market slots, max 10
	local paid = save.Entitlements and save.Entitlements.Owned.MarketSlot or 0
	local slots = TradeRules.listingSlots(save.Level or 1, paid)
	if open >= slots then
		Notify:FireClient(player, Text.format("Trade.AtMostListingsAt", { slots = slots }), "bad")
		return
	end
	local fee, tax = EconomyRules.marketCosts(price :: number)
	if not DataService:TrySpendGold(player, fee) then
		Notify:FireClient(player, Text.format("Trade.ListingCostsGold", { fee = fee }), "bad")
		return
	end
	local tradeId = HttpService:GenerateGUID(false)
	local expiresAt = os.time() + EconomyRules.ListingHours * 3600
	TradeLedger.expiresAt = expiresAt
	local record, reason = TradeLedger.list(store, save, player.UserId, tradeId, uid :: string, price :: number, tax)
	TradeLedger.expiresAt = nil
	if not record then
		DataService:AddGold(player, fee) -- give the fee back: nothing was listed
		Notify:FireClient(player, Text.format("Trade.CantList", { reason = reason }), "bad")
		return
	end
	track(save, tradeId, true)
	MarketIndex.add(index, {
		tradeId = tradeId,
		templateId = record.item.id,
		price = record.price,
		seller = player.UserId,
		rarity = ItemRules.rarityOf(record.item),
		expiresAt = expiresAt,
	})
	DataService:SaveNow(player)
	InventoryService:Refresh(player)
	Notify:FireClient(player, Text.get("Trade.ListedOnTheMarket"), "good")
end

local function onMarketSearch(player: Player, templateId: unknown, rarity: unknown)
	if typeof(templateId) ~= "string" or #templateId > 64 or not canRequest(player) or not enabled() then
		return
	end
	local filter = if typeof(rarity) == "string" and #(rarity :: string) <= 32 then rarity :: string else nil
	local listings = MarketIndex.search(index, templateId :: string, filter, os.time())
	MarketResults:FireClient(player, listings)
	sendHistory(player, templateId :: string, filter, listings)
end

local function onMarketBuy(player: Player, tradeId: unknown, templateId: unknown)
	if typeof(tradeId) ~= "string" or typeof(templateId) ~= "string" then
		return
	end
	onAccept(player, tradeId)
	local save = DataService:GetData(player)
	if save and save.Trades.Applied[`{tradeId}:receive`] then
		MarketIndex.remove(index, templateId :: string, tradeId :: string)
	end
end

-- 0.46 FD42.28.d / QOL.14: price context for an item (shop price, merchant
-- price, and recent market sales when the market is on).
local function onPriceContext(player: Player, templateId: unknown, rarity: unknown)
	if typeof(templateId) ~= "string" or #templateId > 64 or not canRequest(player) then
		return
	end
	local filter = if typeof(rarity) == "string" and #(rarity :: string) <= 32 then rarity :: string else nil
	local offer = Shops.TavernById[templateId :: string]
	local context: { [string]: any } = {
		templateId = templateId,
		shop = offer and offer.price or nil,
		merchant = ItemRules.sellPrice({ id = templateId :: string, uid = "" }),
	}
	if enabled() then
		local listings = MarketIndex.search(index, templateId :: string, filter, os.time())
		local view = TradeHistory.view(index, templateId :: string, filter, listings)
		context.market = view.summary
		context.listed = #listings
		context.cheapest = listings[1] and listings[1].price or nil
	end
	Net.get("PriceContext"):FireClient(player, context)
end

-- 0.46 QOL.40: saved market searches (at most 10)
local function onSaveSearch(player: Player, query: unknown, rarity: unknown, remove: unknown)
	if typeof(query) ~= "string" or #query < 1 or #query > 64 or not canRequest(player) or not enabled() then
		return
	end
	if rarity ~= nil and (typeof(rarity) ~= "string" or #(rarity :: string) > 32) then
		return
	end
	local save = DataService:GetData(player)
	if not save then
		return
	end
	-- 0.48 WP10 PX07-37: a saved search name is player text shown back later,
	-- so it is stored filtered by Roblox for its writer; refused if Roblox can't
	-- filter it (fail closed). Removal matches the stored, filtered name.
	if remove ~= true and FeatureFlags.isEnabled("Social048") then
		local clean = TextFilter.forUser(query :: string, player.UserId)
		if not clean then
			Net.get("Notify"):FireClient(player, Text.get("Social.Filter.Refused"), "info")
			return
		end
		query = clean
	end
	local searches = save.Trades.Searches
	for i = #searches, 1, -1 do
		if searches[i].Query == query and searches[i].Rarity == rarity then
			table.remove(searches, i)
		end
	end
	if remove ~= true then
		if #searches >= 10 then
			table.remove(searches, 1)
		end
		table.insert(searches, { Query = query :: string, Rarity = rarity :: string? })
	end
	sendHistory(player, nil, nil, nil)
end

function TradeService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	SocialService = registry.SocialService
	RaidService = registry.RaidService
	ProgressExtrasService = registry.ProgressExtrasService
	-- Studio has no DataStore access: an in-memory record store (tests too)
	store = if RunService:IsStudio() then TradeLedger.memoryStore() else liveStore()
	index = if RunService:IsStudio() then TradeLedger.memoryStore() else liveStore()
end

function TradeService:Start()
	Net.get("RequestTradeOffer").OnServerEvent:Connect(onOffer)
	Net.get("RequestTradeAccept").OnServerEvent:Connect(onAccept)
	Net.get("RequestTradeCancel").OnServerEvent:Connect(onCancel)
	Net.get("RequestMarketList").OnServerEvent:Connect(onMarketList)
	Net.get("RequestMarketSearch").OnServerEvent:Connect(onMarketSearch)
	Net.get("RequestMarketBuy").OnServerEvent:Connect(onMarketBuy)
	Net.get("RequestPriceContext").OnServerEvent:Connect(onPriceContext)
	Net.get("RequestSaveSearch").OnServerEvent:Connect(onSaveSearch)
	DataService:OnLoaded(function(player: Player, save: any)
		if enabled() then
			player:SetAttribute("MarketEnabled", true)
			player:SetAttribute("MarketListingLevel", EconomyRules.MarketMinLevel)
		end
		if save.Trades then
			syncAll(player, save) -- finish anything left by a crash / while offline
		end
		if enabled() then
			sendHistory(player, nil, nil, nil)
		end
	end)
end

return TradeService
