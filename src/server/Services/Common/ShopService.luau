--!strict
-- Owns buying gear with gold (DESIGN §7, Config/Shops). One module, two lists:
--   Tavern       : Shops.Tavern, everything, expensive
--   Neighborhood : Shops.Home, cheaper, offers gated by house tier and by
--                  finished research (Config/Research)
-- 0.46 M6.7: non-essential stock rotates every 4 h (Shared/Util/ShopRotation).
-- 0.47 H release: offers of content a flag holds back (Shared/Util/ReleaseGates)
-- are refused like unknown offers and left out of the preset quote.
-- 0.47 C04: with the EconomyVendors flag on, the 0.47 vendor offers
-- (Shops.Vendor047: sidegrades, material sinks) are on sale too; an offer
-- with `materials` takes those crafting materials in the same transaction.
--
-- RequestBuy(offerId): the client names an OFFER, never a price. The server
-- looks up the price, checks the gates and stash space BEFORE taking gold,
-- then spends the gold and creates the item straight into the stash.
-- 0.48 ED-0.48-02 (OB-H-104, both profiles: a pricing correctness fix, no
-- flag): a tome of a spell the player already knows, with no copy held, is a
-- replacement copy. Every shop charges the Spellbook's own replacement quote
-- for it (Util/Spellbook.quote, the same function RequestReplacementTome
-- charges), so the two can never differ. The first-learning price is
-- unchanged; a known spell whose copy is still held keeps the shop price
-- (the Spellbook offers no replacement then either).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Shops = require(Shared.Config.Shops)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Relocation = require(Shared.Util.Relocation)
local ShopRotation = require(Shared.Util.ShopRotation)
local PresetQuote = require(Shared.Util.PresetQuote)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ReleaseGates = require(Shared.Util.ReleaseGates)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local Spellbook = require(script.Parent.Parent.Parent.Util.Spellbook)

local ShopService = {}

local DataService
local InventoryService
local RaidService

local Notify = Net.get("Notify")
local canRequestBuy = RateLimit.new(0.3)

-- The offer list for this place (nil = no shop here).
local function offersHere(): { [string]: Shops.Offer }?
	local kind = PlaceInfo.kind()
	if kind == "Tavern" then
		return Shops.TavernById
	elseif kind == "Neighborhood" then
		return Shops.HomeById
	end
	return nil
end

-- 0.47 C04: an offer by id here: the base list, then the vendor offers
-- while the EconomyVendors flag is on. 0.47 H release: an offer whose item
-- a flag still holds back (a Chapter A spell tome, Shared/Util/ReleaseGates)
-- is no offer at all.
local function offerHere(offerId: string): Shops.Offer?
	local offers = offersHere()
	if not offers then
		return nil
	end
	if offers[offerId] then
		return if ReleaseGates.offerLive(offers[offerId]) then offers[offerId] else nil
	end
	if not FeatureFlags.isEnabled(Shops.VendorFlag) then
		return nil
	end
	local shop = if PlaceInfo.kind() == "Tavern" then "Tavern" else "Home"
	return Shops.Vendor047ById[shop][offerId]
end

-- 0.48 ED-0.48-02: what this player pays for this offer (the replacement
-- quote for a known spell with no copy held, else the offer price).
function ShopService.priceFor(data: any, templateId: string, price: number): number
	local spellId = Spellbook.spellOf(templateId)
	local replacement = if spellId and data then Spellbook.quote(data, spellId) else nil
	return if replacement then replacement.price else price
end

-- Why this player can't buy this offer right now (nil = allowed).
local function gateReason(data: any, offer: Shops.Offer): string?
	if offer.houseTier and Relocation.facilityTier(data) < offer.houseTier then
		return `Needs facility tier {offer.houseTier} (house or neighborhood).`
	end
	-- FA-0.47-01: a spell learned from a studied tome counts as researched
	-- (SpellLearning047 on; FA-0.47-16 off = the 0.46 rule: research only)
	if offer.research then
		local learned = if FeatureFlags.isEnabled("SpellLearning047")
			then Spellbook.isLearned(data, offer.research)
			else table.find(data.Research.Done, offer.research) ~= nil
		if not learned then
			return "Research it in your Arcane Library first."
		end
	end
	return nil
end

local function onRequestBuy(player: Player, offerId: unknown)
	-- types -> range -> rate limit -> state -> rules
	if typeof(offerId) ~= "string" or #(offerId :: string) > 64 then
		return
	end
	local offer = offerHere(offerId :: string)
	local template = offer and Items[offer.templateId]
	if not offer or not template then
		return
	end
	if not canRequestBuy(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data or RaidService:IsInRun(player) then
		return
	end

	-- 0.46 M6.7: rotating stock (essentials always in stock)
	if not ShopRotation.available(offer.templateId, template.tier, os.time()) then
		Notify:FireClient(player, Text.get("Shop.ThatsOutOfStock"), "bad")
		return
	end
	local reason = gateReason(data, offer)
	if reason then
		Notify:FireClient(player, reason, "bad")
		return
	end
	-- Pay + grant in one all-or-nothing step (InventoryService:Transact, 0.25 WP3)
	local price = ShopService.priceFor(data, offer.templateId, offer.price)
	local ok, failure = InventoryService:Transact(player, {
		reason = `Shop:{offer.templateId}`,
		spendGold = price,
		takeMaterials = offer.materials,
		grantToStash = { { templateId = offer.templateId } },
	})
	if not ok then
		Notify:FireClient(
			player,
			if failure == "stash full"
				then Text.get("Shop.YourStashIsFull")
				elseif
					failure
					and string.sub(failure, 1, 11) == "not enough "
					and failure ~= "not enough gold"
				then Text.format("Shop.NotEnoughMaterials", { material = string.sub(failure, 12) })
				elseif failure == "not enough gold" then Text.format("Shop.NotEnoughGoldNeeded", { price = price })
				else Text.get("Shop.PurchaseFailedNothingWas"),
			"bad"
		)
		return
	end
	Notify:FireClient(
		player,
		Text.format("Shop.BoughtForGoldIts", { displayName = template.displayName, price = price }),
		"good"
	)
end

local function tierOf(templateId: string): number?
	local template = Items[templateId]
	return template and template.tier
end

-- 0.46 FD42.30.b: price the missing pieces of a preset (Tavern list, in
-- stock now). Pure read; nil outside the Tavern. 0.48 ED-0.48-02: with the
-- player, a known spell's tome is priced at its replacement quote.
function ShopService:QuoteMissing(missing: { string }, player: Player?): PresetQuote.Quote?
	if PlaceInfo.kind() ~= "Tavern" then
		return nil
	end
	local data = if player then DataService:GetData(player) else nil
	local reprice = if data
		then function(templateId: string, price: number): number
			return ShopService.priceFor(data, templateId, price)
		end
		else nil
	return PresetQuote.quote(missing, ReleaseGates.liveOffersById(Shops.TavernById), tierOf, os.time(), reprice)
end

-- Buys exactly the quote the player saw (same version) in one
-- all-or-nothing transaction. Returns ok, problem.
function ShopService:BuyMissing(player: Player, missing: { string }, version: string): (boolean, string?)
	local quote = ShopService:QuoteMissing(missing, player)
	if not quote or #quote.lines == 0 then
		return false, "Nothing to buy here."
	end
	if quote.version ~= version then
		return false, "Prices or stock changed. Check the new quote."
	end
	local grants = {}
	for _, line in quote.lines do
		table.insert(grants, { templateId = line.templateId })
	end
	local ok, failure = InventoryService:Transact(player, {
		reason = "Shop:PresetMissing",
		spendGold = quote.total,
		grantToStash = grants,
	})
	if not ok then
		return false,
			if failure == "stash full"
				then "Your stash is full."
				elseif failure == "not enough gold" then `Not enough gold ({quote.total} needed).`
				else "Purchase failed. Nothing was charged."
	end
	return true, nil
end

function ShopService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
end

function ShopService:Start()
	if offersHere() then
		Net.get("RequestBuy").OnServerEvent:Connect(onRequestBuy)
	end
end

return ShopService
