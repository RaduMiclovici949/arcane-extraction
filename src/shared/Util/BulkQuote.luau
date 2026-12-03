--!strict
-- Bulk sell / salvage / transfer quotes (0.46 WP16: FD42.27.a-c, QOL.8-QOL.11,
-- QOL.4.c). Pure; the server builds the authoritative quote and the client
-- shows it. A quote never changes anything: cancelling = not committing.
--   build(action, source, uids, opts) -> Quote
--     lines      items that will be affected (in selection order)
--     protected  { uid, id, reason } skipped and why (locked, bound, quest item,
--                not sellable / salvageable, not allowed in the destination)
--     missing    selected uids no longer in the source (stale selection)
--     version    signature of the lines and results (extra): committing
--                with an older version is refused and a fresh quote is sent

export type Item = { uid: string, id: string, tier: number?, bound: boolean?, lk: boolean?, c: string? }
export type Line = { uid: string, id: string, value: number }
export type Skipped = { uid: string, id: string, reason: string }
export type Quote = {
	action: string,
	lines: { Line },
	protected: { Skipped },
	missing: number,
	total: number,
	version: string,
	blocked: string?,
	extra: { [string]: any },
}
export type Options = {
	-- the per-item value (gold for a sale, material count for salvage); nil =
	-- this action can't take the item, `reason` says why
	value: ((item: Item) -> number?)?,
	reason: string?,
	-- destination rule for transfers (true, or false + why)
	accepts: ((item: Item) -> (boolean, string?))?,
	questItems: { [string]: boolean }?,
	max: number?,
}

local BulkQuote = {}

BulkQuote.MaxItems = 200

-- Why an item is protected from every bulk action (nil = it isn't).
function BulkQuote.protectedReason(item: Item, questItems: { [string]: boolean }?): string?
	if item.lk then
		return "locked"
	elseif item.bound then
		return "bound"
	elseif questItems and questItems[item.id] then
		return "quest item"
	end
	return nil
end

-- A short, stable signature (djb2) of the parts the result depends on.
function BulkQuote.signature(parts: { string }): string
	local hash = 5381
	for _, part in parts do
		for i = 1, #part do
			hash = (hash * 33 + string.byte(part, i)) % 4294967296
		end
		hash = (hash * 33 + 124) % 4294967296 -- separator
	end
	return string.format("%08x", hash)
end

-- Builds the quote. `extra` holds action-specific results (sale total and set
-- names, materials, capacity projection) and is part of the version.
function BulkQuote.build(
	action: string,
	source: { Item },
	uids: { string },
	options: Options,
	extra: { [string]: any }?
): Quote
	local byUid: { [string]: Item } = {}
	for _, item in source do
		byUid[item.uid] = item
	end
	local lines: { Line } = {}
	local protected: { Skipped } = {}
	local missing = 0
	local seen: { [string]: boolean } = {}
	local total = 0
	for index, uid in uids do
		if index > (options.max or BulkQuote.MaxItems) then
			break
		end
		if not seen[uid] then
			seen[uid] = true
			local item = byUid[uid]
			if not item then
				missing += 1
			else
				local why = BulkQuote.protectedReason(item, options.questItems)
				local value: number? = 0
				if not why and options.accepts then
					local ok, reason = options.accepts(item)
					if not ok then
						why = reason or "not allowed there"
					end
				end
				if not why and options.value then
					value = options.value(item)
					if value == nil then
						why = options.reason or "not accepted"
					end
				end
				if why then
					table.insert(protected, { uid = uid, id = item.id, reason = why })
				else
					table.insert(lines, { uid = uid, id = item.id, value = value :: number })
					total += value :: number
				end
			end
		end
	end
	local info = extra or {}
	-- the version covers only what the commit changes (the lines and the
	-- results in `extra`), so confirming just the quoted lines matches it
	local parts = { action }
	for _, line in lines do
		table.insert(parts, `{line.uid}={line.value}`)
	end
	local keys: { string } = {}
	for key, _ in pairs(info) do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in keys do
		local value = info[key]
		if type(value) == "table" then
			local inner: { string } = {}
			for k, v in pairs(value :: { [any]: any }) do
				table.insert(inner, `{k}:{v}`)
			end
			table.sort(inner)
			value = table.concat(inner, ",")
		end
		table.insert(parts, `{key}={tostring(value)}`)
	end
	return {
		action = action,
		lines = lines,
		protected = protected,
		missing = missing,
		total = total,
		version = BulkQuote.signature(parts),
		blocked = if #lines == 0 then "nothing selected can be used" else nil,
		extra = info,
	}
end

-- QOL.4.c: counts after moving `moving` items; blocked when the destination
-- would go over its capacity.
function BulkQuote.projection(fromCount: number, toCount: number, toCapacity: number, moving: number): (any, string?)
	local after = { from = fromCount - moving, to = toCount + moving, capacity = toCapacity }
	if moving > 0 and after.to > toCapacity then
		return after, `not enough room ({toCount}/{toCapacity}, {moving} to move)`
	end
	return after, nil
end

return BulkQuote
