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
	if offer.houseTier and data.House.Tier < offer.houseTier then
		return `Needs a tier {offer.houseTier} house.`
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
	if not InventoryService:HasStashSpace(player) then
		Notify:FireClient(player, "Your stash is full.", "bad")
		return
	end
	if not DataService:TrySpendGold(player, offer.price) then
		Notify:FireClient(player, `Not enough gold ({offer.price} needed).`, "bad")
		return
	end
	local item = InventoryService:CreateItem(offer.templateId)
	if not item or not InventoryService:AddToStash(player, item) then
		-- Can't happen after the space check, but never take gold for nothing
		DataService:AddGold(player, offer.price)
		Notify:FireClient(player, "Purchase failed; your gold was refunded.", "bad")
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
