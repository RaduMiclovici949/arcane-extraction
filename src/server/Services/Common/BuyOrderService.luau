--!strict
-- Market buy orders (0.46 WP16, GC.F.5). Market flag; Tavern. Protocol and
-- crash safety: Util/OrderLedger (funds escrowed before an order exists;
-- the exact item reserved before it fills; only unspent funds refunded).
--   RequestBuyOrder(templateId, rarity?, price)  place (5 % tax kept on fill)
--   RequestCancelOrder(orderId)                  cancel an open order
--   RequestFillOrder(uid, minPrice)              sell a stash item to the
--       OLDEST open order for it whose price >= minPrice
--   RequestOrders(templateId?)                   -> OrderBook({ mine, open })
-- Orders are discoverable per item through the market index
-- ("order#<templateId>"); the order RECORD decides everything.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Items = require(Shared.Config.Items)
local ItemRules = require(Shared.Util.ItemRules)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local OrderLedger = require(Util.OrderLedger)
local TradeLedger = require(Util.TradeLedger)
local MarketIndex = require(Util.MarketIndex)
local EconomyRules = require(Util.EconomyRules)
local Analytics = require(Util.Analytics)
local RateLimit = require(Util.RateLimit)

local BuyOrderService = {}

local DataService: any
local InventoryService: any
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.5)
local store: OrderLedger.Store

local function enabled(): boolean
	return FeatureFlags.isEnabled("Market")
end

local function indexKey(templateId: string): string
	return `order#{templateId}`
end

local function read(id: string): OrderLedger.Record?
	return store.update(`order:{id}`, function()
		return nil
	end)
end

local function view(record: OrderLedger.Record): { [string]: any }
	return {
		id = record.id,
		templateId = record.templateId,
		rarity = record.rarity,
		price = record.price,
		state = record.state,
		expiresAt = record.expiresAt,
	}
end

local function sendBook(player: Player, templateId: string?)
	local save = DataService:GetData(player)
	if not save then
		return
	end
	local mine = {}
	for id in save.Trades.Orders do
		local record = read(id)
		if record and record.buyer == player.UserId then
			table.insert(mine, view(record))
		end
	end
	local open = {}
	if templateId then
		for _, entry in MarketIndex.search(store, indexKey(templateId), nil, os.time()) do
			local record = read(entry.tradeId)
			if record and record.state == "Open" then
				table.insert(open, view(record))
			end
		end
	end
	Net.get("OrderBook"):FireClient(player, { mine = mine, open = open, templateId = templateId })
end

local function syncAll(player: Player, save: any)
	for id: string in table.clone(save.Trades.Orders) :: any do
		local record = read(id)
		OrderLedger.sync(store, save, player.UserId, id, os.time())
		if record and record.state ~= "Open" then
			MarketIndex.remove(store, indexKey(record.templateId), id)
		end
	end
end

local function hub(player: Player): any?
	if not enabled() or PlaceInfo.kind() ~= "Tavern" then
		return nil
	end
	local save = DataService:GetData(player)
	if not save or save.Run or not EconomyRules.canTrade(save.Level or 1, true) then
		Notify:FireClient(
			player,
			Text.format("BuyOrder.TheMarketOpensAt", { MarketMinLevel = EconomyRules.MarketMinLevel }),
			"bad"
		)
		return nil
	end
	return save
end

local function onPlace(player: Player, templateId: unknown, rarity: unknown, price: unknown)
	if typeof(templateId) ~= "string" or typeof(price) ~= "number" or #templateId > 64 then
		return
	end
	if rarity ~= nil and (typeof(rarity) ~= "string" or #(rarity :: string) > 32) then
		return
	end
	if price ~= price or price <= 0 or price > 1e8 or price % 1 ~= 0 or not canRequest(player) then
		return
	end
	local template = Items[templateId :: string]
	if not template then
		return
	end
	local save = hub(player)
	if not save then
		return
	end
	-- only things that can be traded between players at all
	if ItemRules.tradeBlockReason({ id = templateId :: string, uid = "" }) then
		Notify:FireClient(player, Text.get("BuyOrder.ThatItemCantBe"), "bad")
		return
	end
	local _, tax = EconomyRules.marketCosts(price :: number)
	local id = HttpService:GenerateGUID(false)
	local now = os.time()
	local record, reason = OrderLedger.place(
		store,
		save,
		player.UserId,
		id,
		templateId :: string,
		rarity :: string?,
		price :: number,
		tax,
		now
	)
	if not record then
		Notify:FireClient(player, Text.format("BuyOrder.CantPlaceTheOrder", { reason = reason }), "bad")
		return
	end
	MarketIndex.add(store, {
		tradeId = id,
		templateId = indexKey(templateId :: string),
		price = price :: number,
		seller = player.UserId,
		rarity = rarity :: string?,
		expiresAt = record.expiresAt,
		createdAt = now,
	})
	DataService:SaveNow(player)
	Analytics.economy(player, "Sink", price :: number, "BuyOrderFunds", templateId :: string)
	Notify:FireClient(
		player,
		Text.format(
			"BuyOrder.OrderPlacedForGold",
			{ displayName = template.displayName, price = price, Hours = OrderLedger.Hours }
		),
		"good"
	)
	sendBook(player, templateId :: string)
end

local function onCancel(player: Player, id: unknown)
	if typeof(id) ~= "string" or #id > 64 or not canRequest(player) or not enabled() then
		return
	end
	local save = DataService:GetData(player)
	local record = read(id :: string)
	if not save or not record or record.buyer ~= player.UserId then
		return
	end
	if OrderLedger.cancel(store, save, player.UserId, id :: string, os.time()) then
		MarketIndex.remove(store, indexKey(record.templateId), id :: string)
		Notify:FireClient(player, Text.format("BuyOrder.OrderCancelledGoldIs", { price = record.price }), "info")
	else
		Notify:FireClient(player, Text.get("BuyOrder.ThatOrderAlreadyFilled"), "info")
	end
	sendBook(player, record.templateId)
end

local function onFill(player: Player, uid: unknown, minPrice: unknown)
	if typeof(uid) ~= "string" or #uid > 64 or typeof(minPrice) ~= "number" then
		return
	end
	if minPrice ~= minPrice or minPrice < 0 or minPrice > 1e8 or not canRequest(player) then
		return
	end
	local save = hub(player)
	if not save then
		return
	end
	local item
	for _, stashed in save.Stash do
		if stashed.uid == uid then
			item = stashed
		end
	end
	if not item then
		return
	end
	-- the oldest open order at an acceptable price
	local candidates = {}
	for _, entry in MarketIndex.search(store, indexKey(item.id), nil, os.time()) do
		if entry.price >= minPrice and entry.seller ~= player.UserId then
			table.insert(candidates, entry)
		end
	end
	table.sort(candidates, function(a, b)
		local ca, cb = a.createdAt or 0, b.createdAt or 0
		if ca ~= cb then
			return ca < cb
		end
		return a.tradeId < b.tradeId
	end)
	for _, entry in candidates do
		local ok = OrderLedger.fill(store, save, player.UserId, entry.tradeId, uid :: string, os.time(), function()
			return DataService:SaveAndWait(player, 10, function(saved: any)
				return saved.Trades.Applied[`order:{entry.tradeId}:escrow`] == true
			end)
		end)
		if ok then
			MarketIndex.remove(store, indexKey(item.id), entry.tradeId)
			local record = read(entry.tradeId) :: OrderLedger.Record
			DataService:SaveNow(player)
			InventoryService:Refresh(player)
			Analytics.economy(player, "Source", record.price - record.fee, "BuyOrderSale", item.id)
			Notify:FireClient(
				player,
				Text.format("BuyOrder.SoldToABuy", { price = record.price, fee = record.fee }),
				"good"
			)
			-- the buyer receives it now if they are here, else on their next load
			local buyer = Players:GetPlayerByUserId(record.buyer)
			local buyerSave = buyer and DataService:GetData(buyer)
			if buyer and buyerSave then
				syncAll(buyer, buyerSave)
				InventoryService:Refresh(buyer)
				Notify:FireClient(buyer, Text.get("BuyOrder.YourBuyOrderFilled"), "good")
			end
			return
		end
		if not table.find(save.Stash, item) then
			break -- the item moved (another order took it)
		end
	end
	Notify:FireClient(player, Text.get("BuyOrder.NoOpenOrderPays"), "info")
end

local function onOrders(player: Player, templateId: unknown)
	if templateId ~= nil and (typeof(templateId) ~= "string" or #(templateId :: string) > 64) then
		return
	end
	if canRequest(player) and enabled() then
		sendBook(player, templateId :: string?)
	end
end

function BuyOrderService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	store = if RunService:IsStudio()
		then TradeLedger.memoryStore() :: any
		else {
			update = function(key, fn)
				local result
				local ok = pcall(function()
					result = DataStoreService:GetDataStore("Trades_v1"):UpdateAsync(key, fn)
				end)
				return if ok then result else nil
			end,
		}
end

function BuyOrderService:Start()
	Net.get("RequestBuyOrder").OnServerEvent:Connect(onPlace)
	Net.get("RequestCancelOrder").OnServerEvent:Connect(onCancel)
	Net.get("RequestFillOrder").OnServerEvent:Connect(onFill)
	Net.get("RequestOrders").OnServerEvent:Connect(onOrders)
	DataService:OnLoaded(function(player: Player, save: any)
		if save.Trades and save.Trades.Orders then
			syncAll(player, save) -- refunds, deliveries and returns left by a crash / while offline
		end
	end)
end

return BuyOrderService
