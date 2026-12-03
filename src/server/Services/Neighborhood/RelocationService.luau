--!strict
-- Neighborhood relocation at the property clerk (founder FD46-01, 0.46).
-- Behind the Property flag (off by default, like the rest of Property).
-- Rules: Shared/Util/Relocation (pure). Owns the change of
-- `Property.Neighborhood` (PropertyService owns the rest of Property).
--   RequestRelocationOffer()            -> RelocationOffer({ current, options, previews, blocked? })
--   RequestRelocate(neighborhoodId)     confirmed move up; once per target per Ascension lineage
--
-- The move is one receipt (`relocate:L<lineage>:<target>`, ReceiptService):
-- gold is spent, then the receipt sets the new neighborhood; if the receipt
-- is refused the gold is credited back in the same frame, so the player
-- ends with both or neither. Nothing else in the save changes: chests and
-- their contents, buildings, furniture, the property itself and its visit
-- setting all move with the plot. The next trip home (TravelService
-- routes by Property.Neighborhood) lands in the new neighborhood.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Relocation = require(Shared.Util.Relocation)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)

local RelocationService = {}

local DataService: any
local ReceiptService: any
local HouseService: any
local Notify = Net.get("Notify")
local Offer = Net.get("RelocationOffer")
local canRequest = RateLimit.new(0.5)

local function receiptKey(data: any, targetId: string): string
	local lineage = data.Ascension and data.Ascension.Lineage or 0
	return `relocate:L{lineage}:{targetId}`
end

local function sendOffer(player: Player)
	local data = DataService:GetData(player)
	if not data or not data.Property then
		return
	end
	local previews = {}
	for _, option in Relocation.options(data) do
		if option.state ~= "current" and option.state ~= "lower" then
			previews[option.id] = Relocation.preview(data, option.id)
		end
	end
	Offer:FireClient(player, {
		current = Relocation.current(data).id,
		options = Relocation.options(data),
		previews = previews,
		blocked = if data.Run
			then "Finish your expedition first."
			elseif data.Settlements and #data.Settlements > 0 then "A previous expedition is still settling."
			else nil,
	})
end

local function onOffer(player: Player)
	if canRequest(player) then
		sendOffer(player)
	end
end

-- Server-side move (also the test entry point). Returns the outcome text.
function RelocationService:Relocate(player: Player, targetId: string): (boolean, string)
	if not FeatureFlags.isEnabled("Property") then
		return false, "The property clerk isn't arranging moves yet."
	end
	local data = DataService:GetData(player)
	if not data or not data.Property then
		return false, "Your property records aren't loaded yet."
	end
	local problem, price = Relocation.check(data, targetId)
	if problem then
		return false, problem
	end
	local key = receiptKey(data, targetId)
	if ReceiptService:Has(player, key) then
		return false, "That move is already on record."
	end
	if price > 0 and not DataService:TrySpendGold(player, price) then
		return false, `Moving to {targetId} costs {price} gold.`
	end
	local from = Relocation.current(data).id
	local outcome, reason = ReceiptService:Claim(player, key, "Property", function(save: any)
		Relocation.apply(save, targetId)
	end)
	if outcome ~= "committed" then
		if price > 0 then
			DataService:AddGold(player, price)
		end
		return false, `The move could not be recorded ({reason or outcome}). Nothing was charged.`
	end
	return true, `Your home moved from {from} to {targetId}. Everything you own moved with it.`
end

local function onRelocate(player: Player, targetId: unknown)
	if typeof(targetId) ~= "string" or #(targetId :: string) > 32 or not canRequest(player) then
		return
	end
	local ok, text = RelocationService:Relocate(player, targetId :: string)
	Notify:FireClient(player, text, if ok then "good" else "bad")
	if ok then
		HouseService:PushSnapshot(player)
	end
	sendOffer(player)
end

function RelocationService:Init(registry)
	DataService = registry.DataService
	ReceiptService = registry.ReceiptService
	HouseService = registry.HouseService
end

function RelocationService:Start()
	Net.get("RequestRelocationOffer").OnServerEvent:Connect(onOffer)
	Net.get("RequestRelocate").OnServerEvent:Connect(onRelocate)
end

return RelocationService
