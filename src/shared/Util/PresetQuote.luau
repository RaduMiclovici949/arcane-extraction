--!strict
-- Buy-missing for loadout presets (0.46 FD42.30.b, D.R04, QOL.9). Pure.
-- quote(missing, offersById, tierOf, now) prices every missing piece from the
-- Tavern list (in stock this rotation window only) and gives the quote a
-- version: the server recomputes it on Buy and refuses if anything changed
-- (price, stock, which pieces are missing), so a player only ever pays the
-- quote they saw.

local ShopRotation = require(script.Parent.ShopRotation)

local PresetQuote = {}

export type Line = { templateId: string, offerId: string, price: number }
export type Quote = { lines: { Line }, unavailable: { string }, total: number, version: string }

function PresetQuote.quote(
	missing: { string },
	offersById: { [string]: any },
	tierOf: (string) -> number?,
	now: number,
	-- 0.48 ED-0.48-02: the price this player pays for a template at that
	-- offer price (a known spell's replacement quote); nil = the offer price
	reprice: ((templateId: string, price: number) -> number)?
): Quote
	local cheapest: { [string]: any } = {}
	for offerId, offer in offersById do
		local best = cheapest[offer.templateId]
		if not offer.houseTier and not offer.research and (not best or offer.price < best.price) then
			cheapest[offer.templateId] = { id = offerId, price = offer.price }
		end
	end
	local lines: { Line } = {}
	local unavailable: { string } = {}
	local total = 0
	for _, templateId in missing do
		local offer = cheapest[templateId]
		if offer and ShopRotation.available(templateId, tierOf(templateId), now) then
			local price = if reprice then reprice(templateId, offer.price) else offer.price
			table.insert(lines, { templateId = templateId, offerId = offer.id, price = price })
			total += price
		else
			table.insert(unavailable, templateId)
		end
	end
	local parts = {}
	for _, line in lines do
		table.insert(parts, `{line.offerId}={line.price}`)
	end
	table.insert(parts, `w{(ShopRotation.window(now))}`)
	return { lines = lines, unavailable = unavailable, total = total, version = table.concat(parts, ";") }
end

return PresetQuote
