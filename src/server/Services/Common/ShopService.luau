--!strict
-- Owns buying gear with gold (DESIGN §7, Config/Shops). One module, two lists:
--   Tavern       : Shops.Tavern, everything, expensive
--   Neighborhood : Shops.Home, cheaper, offers gated by house tier and by
--                  finished research (Config/Research)
--
-- RequestBuy(offerId): the client names an OFFER, never a price. The server
-- looks up the price, checks the gates and stash space BEFORE taking gold,
-- then spends the gold and creates the item straight into the stash.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Shops = require(Shared.Config.Shops)
local Items = require(Shared.Config.Items)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Relocation = require(Shared.Util.Relocation)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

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

-- Why this player can't buy this offer right now (nil = allowed).
local function gateReason(data: any, offer: Shops.Offer): string?
	if offer.houseTier and Relocation.facilityTier(data) < offer.houseTier then
		return `Needs facility tier {offer.houseTier} (house or neighborhood).`
	end
	if offer.research and not table.find(data.Research.Done, offer.research) then
		return "Research it in your Arcane Library first."
	end
	return nil
end

local function onRequestBuy(player: Player, offerId: unknown)
	-- types -> range -> rate limit -> state -> rules
	if typeof(offerId) ~= "string" or #(offerId :: string) > 64 then
		return
	end
	local offers = offersHere()
	local offer = offers and offers[offerId :: string]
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

	local reason = gateReason(data, offer)
	if reason then
		Notify:FireClient(player, reason, "bad")
		return
	end
	-- Pay + grant in one all-or-nothing step (InventoryService:Transact, 0.25 WP3)
	local ok, failure = InventoryService:Transact(player, {
		reason = `Shop:{offer.templateId}`,
		spendGold = offer.price,
		grantToStash = { { templateId = offer.templateId } },
	})
	if not ok then
		Notify:FireClient(
			player,
			if failure == "stash full"
				then "Your stash is full."
				elseif failure == "not enough gold" then `Not enough gold ({offer.price} needed).`
				else "Purchase failed. Nothing was charged.",
			"bad"
		)
		return
	end
	Notify:FireClient(player, `Bought {template.displayName} for {offer.price} gold. It's in your stash.`, "good")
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
