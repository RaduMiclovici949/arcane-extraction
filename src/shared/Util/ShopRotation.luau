--!strict
-- Shop stock rotation (0.46 M6.7, Claude autonomous design). Pure; the
-- server (ShopService) and the shop window compute the same stock from the
-- same clock, so a listed offer is exactly an offer you can buy.
--
-- Essentials never rotate out: the cheapest robe, pouch and satchel, burglary
-- tools, mana draughts, minor healing / plate scrolls and every tier-1 spell
-- tome. Learned-tome replacements are always available from the Spellbook
-- (A10, SpellbookService), so they never depend on the rotation. Everything
-- else is in stock in about 60 % of the 4-hour windows, chosen by a stable
-- hash of (offer, window): the same in every server, and different each window.

local ShopRotation = {}

ShopRotation.WindowSeconds = 4 * 3600 -- [DEFAULT]
ShopRotation.Share = 0.6 -- [DEFAULT]
-- a buy sent just after the stock changed still counts for the old window
ShopRotation.GraceSeconds = 30

ShopRotation.Essentials = table.freeze({
	Armor_ApprenticeRobe = true,
	Bag_Pouch = true,
	Bag_Satchel = true,
	Tool_Lockpick = true,
	Tool_BreachCharge = true,
	Draught_Mana = true,
	Scroll_MinorHeal = true,
	Scroll_MendPlate = true,
} :: { [string]: boolean })

local function hash(text: string): number
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + string.byte(text, i)) % 2147483647
	end
	return h
end

function ShopRotation.window(now: number): (number, number)
	local window = math.floor(now / ShopRotation.WindowSeconds)
	return window, (window + 1) * ShopRotation.WindowSeconds
end

-- tier: the offer's item tier (tier-1 tomes are essentials)
function ShopRotation.essential(templateId: string, tier: number?): boolean
	if ShopRotation.Essentials[templateId] then
		return true
	end
	return string.sub(templateId, 1, 6) == "Spell_" and (tier or 1) <= 1
end

function ShopRotation.inWindow(templateId: string, tier: number?, window: number): boolean
	if ShopRotation.essential(templateId, tier) then
		return true
	end
	return hash(`{templateId}#{window}`) % 1000 < ShopRotation.Share * 1000
end

-- In stock now (or in the previous window during the grace period).
function ShopRotation.available(templateId: string, tier: number?, now: number): boolean
	local window = ShopRotation.window(now)
	if ShopRotation.inWindow(templateId, tier, window) then
		return true
	end
	local since = now - window * ShopRotation.WindowSeconds
	return since < ShopRotation.GraceSeconds and ShopRotation.inWindow(templateId, tier, window - 1)
end

-- The offers in stock in this window, in list order.
function ShopRotation.list<T>(offers: { T }, tierOf: (T) -> (string, number?), now: number): { T }
	local window = ShopRotation.window(now)
	local out = {}
	for _, offer in offers do
		local id, tier = tierOf(offer)
		if ShopRotation.inWindow(id, tier, window) then
			table.insert(out, offer)
		end
	end
	return out
end

return ShopRotation
