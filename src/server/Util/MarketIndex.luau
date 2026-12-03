--!strict
-- Market listing index (0.3 completion, WP6). Pure over an atomic store
-- (same update(key, fn) interface as TradeLedger). One key per template id
-- ("market:<templateId>") holds a bounded list of open listings; the trade
-- RECORD stays the source of truth (a stale index entry can't be bought:
-- TradeLedger.accept checks the record).

export type Entry = {
	tradeId: string,
	templateId: string,
	price: number,
	seller: number,
	rarity: string?,
	expiresAt: number,
	createdAt: number?, -- 0.46 buy orders (index key "order#<templateId>")
}

local MarketIndex = {}

MarketIndex.MaxPerTemplate = 200

function MarketIndex.add(store: any, entry: Entry): boolean
	local ok = false
	store.update(`market:{entry.templateId}`, function(current: any)
		local list = current or {}
		local now = os.time()
		for i = #list, 1, -1 do
			if list[i].expiresAt <= now then
				table.remove(list, i)
			end
		end
		if #list >= MarketIndex.MaxPerTemplate then
			return nil
		end
		table.insert(list, entry)
		ok = true
		return list
	end)
	return ok
end

function MarketIndex.remove(store: any, templateId: string, tradeId: string)
	store.update(`market:{templateId}`, function(current: any)
		if not current then
			return nil
		end
		for i = #current, 1, -1 do
			if current[i].tradeId == tradeId then
				table.remove(current, i)
			end
		end
		return current
	end)
end

-- Open listings of a template, cheapest first (optional rarity filter).
function MarketIndex.search(store: any, templateId: string, rarity: string?, now: number): { Entry }
	local list = store.update(`market:{templateId}`, function()
		return nil
	end) or {}
	local out = {}
	for _, entry in list do
		if entry.expiresAt > now and (rarity == nil or entry.rarity == rarity) then
			table.insert(out, entry)
		end
	end
	table.sort(out, function(a, b)
		if a.price ~= b.price then
			return a.price < b.price
		end
		return a.tradeId < b.tradeId
	end)
	return out
end

return MarketIndex
