--!strict
-- Provenance certificates (0.46 M7.12). Pure and shared: InventoryService
-- stamps them, the client shows them. Every Mythical / Divine instance
-- carries `pv` for good (it travels with the item through trades, gifts,
-- the market and ground pickups, because it is part of the instance):
--   pv = { n = certificate number, o = original owner (name), at = discovery
--          time, p = where it was found, cur = current holder,
--          h = { { n = holder, at = time } } (bounded: the last HistoryMax) }
-- Names are display text only; no user ids are stored.

local Items = require(script.Parent.Parent.Config.Items)
local ItemRules = require(script.Parent.ItemRules)
local Text = require(script.Parent.Text)

local Provenance = {}

Provenance.HistoryMax = 5 -- [DEFAULT] (0.46 autonomous design)
Provenance.Rarities = table.freeze({ Mythical = true, Divine = true })

-- Whether an instance needs a certificate.
function Provenance.applies(item: any): boolean
	if type(item) ~= "table" or not Items[item.id] then
		return false
	end
	return Provenance.Rarities[ItemRules.rarityOf(item)] == true
end

-- A short certificate number from the instance uid (stable, not secret).
function Provenance.number(uid: string): string
	local hash = 5381
	for i = 1, #uid do
		hash = (hash * 33 + string.byte(uid, i)) % 4294967296
	end
	return string.upper(string.format("%08x", hash))
end

-- First stamp when the item is found (or first seen without one, `place`
-- "Before certificates"). Never overwrites an existing certificate.
function Provenance.stamp(item: any, owner: string, now: number, place: string): boolean
	if not Provenance.applies(item) or type(item.pv) == "table" then
		return false
	end
	item.pv = { n = Provenance.number(item.uid), o = owner, at = now, p = place, cur = owner, h = {} }
	return true
end

-- Records a new holder when the item reached someone else. True if changed.
function Provenance.observe(item: any, holder: string, now: number): boolean
	local pv = item.pv
	if type(pv) ~= "table" or pv.cur == holder then
		return false
	end
	pv.cur = holder
	pv.h = if type(pv.h) == "table" then pv.h else {}
	table.insert(pv.h, { n = holder, at = now })
	while #pv.h > Provenance.HistoryMax do
		table.remove(pv.h, 1)
	end
	return true
end

-- Display lines for the inspection panel (text in Config/Strings).
function Provenance.lines(item: any): { string }
	local pv = type(item) == "table" and item.pv
	if type(pv) ~= "table" then
		return {}
	end
	local out = {
		Text.format("Provenance.Found", {
			number = pv.n or "?",
			finder = pv.o or "?",
			place = pv.p or "?",
			date = os.date("!%d %b %Y", pv.at or 0),
		}),
	}
	for _, entry in (if type(pv.h) == "table" then pv.h else {}) :: { any } do
		table.insert(
			out,
			Text.format("Provenance.Held", { holder = entry.n, date = os.date("!%d %b %Y", entry.at or 0) })
		)
	end
	return out
end

-- The lines as one block appended under the inspection text.
function Provenance.block(lines: { string }): string
	return "\n" .. table.concat(lines, "\n")
end

return Provenance
