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
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local TradeLedger = require(Util.TradeLedger)
local EconomyRules = require(Util.EconomyRules)
local MarketIndex = require(Util.MarketIndex)
local TradeHistory = require(Util.TradeHistory)
local ItemRules = require(Shared.Util.ItemRules)
local RateLimit = require(Util.RateLimit)

local TradeService = {}

local DataService: any
local InventoryService: any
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
	local payload: { [string]: any } = { mine = TradeHistory.mine(index, player.UserId) }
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
	local _, tax = EconomyRules.marketCosts(price :: number)
	local tradeId = HttpService:GenerateGUID(false)
	local record, reason = TradeLedger.list(store, save, player.UserId, tradeId, uid :: string, price :: number, tax)
	if not record then
		Notify:FireClient(player, `Can't offer: {reason}.`, "bad")
		return
	end
	track(save, tradeId, true)
	DataService:SaveNow(player)
	OfferRemote:FireClient(
		buyer,
		{ tradeId = tradeId, from = player.DisplayName, item = record.item, price = record.price }
	)
	Notify:FireClient(player, "Offer sent.", "info")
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
		Notify:FireClient(player, `Trade failed: {reason}.`, "bad")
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
	for _, other in Players:GetPlayers() do
		local otherSave = other ~= player and DataService:GetData(other)
		if otherSave and otherSave.Trades.Open[tradeId] then
			syncAll(other, otherSave)
			DataService:SaveNow(other)
			Notify:FireClient(other, "Your item sold.", "good")
		end
	end
	syncAll(player, save)
	InventoryService:Refresh(player)
	Notify:FireClient(player, "Trade complete.", "good")
end

local function onCancel(player: Player, tradeId: unknown)
	if typeof(tradeId) ~= "string" or #tradeId > 64 or not canRequest(player) or not enabled() then
		return
	end
	local save = DataService:GetData(player)
	if save and TradeLedger.cancel(store, save, player.UserId, tradeId :: string) then
		track(save, tradeId :: string, false)
		Notify:FireClient(player, "Offer cancelled; the item is back in your stash.", "info")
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
		Notify:FireClient(player, `The market opens at wizard level {EconomyRules.MarketMinLevel}.`, "bad")
		return
	end
	local open = 0
	for _ in save.Trades.Open do
		open += 1
	end
	if not EconomyRules.canList(open) then
		Notify:FireClient(player, `At most {EconomyRules.FreeListings} listings at once.`, "bad")
		return
	end
	local fee, tax = EconomyRules.marketCosts(price :: number)
	if not DataService:TrySpendGold(player, fee) then
		Notify:FireClient(player, `Listing costs {fee} gold.`, "bad")
		return
	end
	local tradeId = HttpService:GenerateGUID(false)
	local expiresAt = os.time() + EconomyRules.ListingHours * 3600
	TradeLedger.expiresAt = expiresAt
	local record, reason = TradeLedger.list(store, save, player.UserId, tradeId, uid :: string, price :: number, tax)
	TradeLedger.expiresAt = nil
	if not record then
		DataService:AddGold(player, fee) -- give the fee back: nothing was listed
		Notify:FireClient(player, `Can't list: {reason}.`, "bad")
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
	Notify:FireClient(player, "Listed on the market for 24 hours.", "good")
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

function TradeService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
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
