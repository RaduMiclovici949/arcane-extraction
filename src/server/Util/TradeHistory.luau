--!strict
-- Buyer-visible trade history (Update 0.45; 0.3 R01-R18 "trading education /
-- history", MASTER_DESIGN §6 Grand Exchange "recent sales / ranges /
-- listings"). Pure over the same atomic store as TradeLedger / MarketIndex
-- (update(key, fn)), so live servers keep it in the trade DataStore and no
-- save field changes.
--
--   sales:<templateId>   last SalesKept MARKET sales of a template, newest
--                        first: { tradeId, price, rarity?, at }. Anonymous:
--                        no buyer or seller ids ever leave the server.
--                        Direct (friend) trades are excluded so a gift at
--                        1 gold can't fake a market price.
--   history:<userId>     a player's own last HistoryKept trades, newest
--                        first: { tradeId, side = "Bought"|"Sold", templateId,
--                        rarity?, price, net, market, at }. Written for BOTH
--                        sides when the buyer's accept commits, so a seller
--                        who is offline still sees the sale later.
--
-- Every write is keyed by tradeId (a retry never adds a second row). History
-- is a display aid; the trade record stays the source of truth for items and
-- gold (TradeLedger).

local TradeHistory = {}

TradeHistory.SalesKept = 30
TradeHistory.HistoryKept = 50

export type Sale = { tradeId: string, price: number, rarity: string?, at: number }
export type Row = {
	tradeId: string,
	side: string,
	templateId: string,
	rarity: string?,
	price: number,
	net: number,
	market: boolean,
	at: number,
}
export type Summary = {
	sales: number,
	low: number?,
	median: number?,
	high: number?,
	listings: number,
	cheapest: number?,
}

local function push(store: any, key: string, row: any, keep: number)
	store.update(key, function(current: any)
		local list = current or {}
		for _, existing in list do
			if existing.tradeId == row.tradeId then
				return nil -- already recorded (retry): no change
			end
		end
		table.insert(list, 1, row)
		while #list > keep do
			table.remove(list)
		end
		return list
	end)
end

local function read(store: any, key: string): { any }
	return store.update(key, function()
		return nil
	end) or {}
end

-- Called once the buyer's accept committed. `record` = the TradeLedger record
-- (seller, buyer, item, price, fee, expiresAt). `rarity` from ItemRules.
function TradeHistory.recordSale(store: any, record: any, rarity: string?, at: number)
	if type(record) ~= "table" or type(record.buyer) ~= "number" or type(record.item) ~= "table" then
		return
	end
	local templateId = record.item.id
	local market = record.expiresAt ~= nil
	if market then
		push(
			store,
			`sales:{templateId}`,
			{ tradeId = record.id, price = record.price, rarity = rarity, at = at },
			TradeHistory.SalesKept
		)
	end
	local base = {
		tradeId = record.id,
		templateId = templateId,
		rarity = rarity,
		price = record.price,
		market = market,
		at = at,
	}
	local bought = table.clone(base)
	bought.side = "Bought"
	bought.net = -record.price
	push(store, `history:{record.buyer}`, bought, TradeHistory.HistoryKept)
	local sold = table.clone(base)
	sold.side = "Sold"
	sold.net = record.price - (record.fee or 0)
	push(store, `history:{record.seller}`, sold, TradeHistory.HistoryKept)
end

-- Price range of recent sales + what is listed now (listings from MarketIndex.search).
function TradeHistory.summarize(sales: { Sale }, listings: { any }): Summary
	local prices: { number } = {}
	for _, sale in sales do
		table.insert(prices, sale.price)
	end
	table.sort(prices)
	local n = #prices
	local median: number? = nil
	if n > 0 then
		median = if n % 2 == 1 then prices[(n + 1) // 2] else math.floor((prices[n // 2] + prices[n // 2 + 1]) / 2)
	end
	local cheapest: number? = nil
	for _, entry in listings do
		if cheapest == nil or entry.price < cheapest then
			cheapest = entry.price
		end
	end
	return {
		sales = n,
		low = prices[1],
		median = median,
		high = prices[n],
		listings = #listings,
		cheapest = cheapest,
	}
end

-- What a buyer sees for one template: anonymous recent sales (no trade ids)
-- and the summary, optionally filtered by rarity.
function TradeHistory.view(store: any, templateId: string, rarity: string?, listings: { any }): any
	local sales: { Sale } = {}
	for _, sale in read(store, `sales:{templateId}`) do
		if rarity == nil or sale.rarity == rarity then
			table.insert(sales, sale)
		end
	end
	local shown = {}
	for _, sale in sales do
		table.insert(shown, { price = sale.price, rarity = sale.rarity, at = sale.at })
	end
	return { templateId = templateId, sales = shown, summary = TradeHistory.summarize(sales, listings) }
end

-- A player's own trades (both sides), newest first.
function TradeHistory.mine(store: any, userId: number): { Row }
	local rows = {}
	for _, row in read(store, `history:{userId}`) do
		table.insert(rows, {
			side = row.side,
			templateId = row.templateId,
			rarity = row.rarity,
			price = row.price,
			net = row.net,
			market = row.market,
			at = row.at,
		})
	end
	return rows :: any
end

return TradeHistory
