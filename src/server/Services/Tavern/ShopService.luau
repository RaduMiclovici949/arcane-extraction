--!strict
-- Owns buying from the Tavern shop (DESIGN §7, Config/Shops).
--
-- RequestBuy(offerId): the client names an OFFER, never a price. The server
-- looks up the price, checks stash space BEFORE taking gold, then spends the
-- gold and creates the item straight into the stash in the same step.
-- [The Neighborhood home shop will reuse this module with its own list.]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Shops = require(Shared.Config.Shops)
local Items = require(Shared.Config.Items)
local Net = require(Shared.Net)

local ShopService = {}

local DataService
local InventoryService
local RaidService
local lastRequest: { [Player]: number } = {}

local RequestBuy = Net.get("RequestBuy")
local Notify = Net.get("Notify")

local REQUEST_COOLDOWN = 0.3

local function onRequestBuy(player: Player, offerId: unknown)
	-- types -> range -> rate limit -> state -> rules
	if typeof(offerId) ~= "string" or #(offerId :: string) > 64 then
		return
	end
	local offer = Shops.TavernById[offerId :: string]
	local template = offer and Items[offer.templateId]
	if not offer or not template then
		return
	end
	local now = os.clock()
	if now - (lastRequest[player] or 0) < REQUEST_COOLDOWN then
		return
	end
	lastRequest[player] = now
	if not DataService:IsLoaded(player) or RaidService:IsInRun(player) then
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
	RequestBuy.OnServerEvent:Connect(onRequestBuy)
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return ShopService
