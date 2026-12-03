--!strict
-- Owner of the save's `Businesses` (0.46 WP11: M8.28, FB.24, FB.25):
-- passive businesses that earn gold while you're away (Config/Businesses,
-- rules in Shared/Util/BusinessRules). Neighborhood only.
--   RequestBusiness(businessId)  buy tier 1 or upgrade to the next tier.
--     Level gate, house needed, gold; the shared till is emptied first so
--     the new rate counts from now. The neighborhood's income cap and the
--     rate before / after are shown before buying (business desk preview).
--   Collect(player)  empties the till (BuildingService's collect-all calls it).
-- FB.25: a v25 Alchemy Lab arrives here as the Potion Distillery (v26 migration).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Businesses = require(Shared.Config.Businesses)
local Text = require(Shared.Util.Text)
local BusinessRules = require(Shared.Util.BusinessRules)
local HouseBonuses = require(Shared.Util.HouseBonuses)
local Relocation = require(Shared.Util.Relocation)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Clock = require(Util.Clock)

local BusinessService = {}

local DataService: any
local HouseService: any
local EstateService: any

local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.4)

export type View = {
	owned: { [string]: number },
	pending: number,
	full: boolean,
	rate: number, -- capped gold/hour
	raw: number, -- uncapped gold/hour
	cap: number, -- neighborhood income cap
	capHours: number,
	neighborhoodTier: number,
	level: number,
	hasHouse: boolean,
}

local function context(data: any): (number, number)
	return Relocation.current(data).tier, HouseBonuses.productionCapHours(data.House.Buildings)
end

function BusinessService:Describe(player: Player): View?
	local data = DataService:GetData(player)
	if not data or not data.Businesses then
		return nil
	end
	local tier, capHours = context(data)
	local state = data.Businesses
	local pending, full = BusinessRules.pending(state, Clock.now(), tier, capHours)
	local rate, raw, cap = BusinessRules.rate(state.Owned, tier)
	return {
		owned = table.clone(state.Owned),
		pending = pending,
		full = full,
		rate = rate,
		raw = raw,
		cap = cap,
		capHours = capHours,
		neighborhoodTier = tier,
		level = data.Level or 1,
		hasHouse = data.House.Tier > 0,
	}
end

-- Empties the till into banked gold. Returns the gold collected.
function BusinessService:Collect(player: Player): number
	local data = DataService:GetData(player)
	if not data or not data.Businesses then
		return 0
	end
	local tier, capHours = context(data)
	local now = Clock.now()
	local gold = BusinessRules.pending(data.Businesses, now, tier, capHours)
	data.Businesses.LastCollected = now
	if gold > 0 then
		DataService:AddGold(player, gold)
	end
	return gold
end

local function onRequestBusiness(player: Player, businessId: unknown)
	if typeof(businessId) ~= "string" or #(businessId :: string) > 32 or not canRequest(player) then
		return
	end
	local def = Businesses.ById[businessId :: string]
	local data = DataService:GetData(player)
	if not def or not data or not data.Businesses or data.Run then
		return
	end
	local tier = context(data)
	local preview = BusinessRules.preview(data.Businesses, def.id, data.Level or 1, tier, data.House.Tier > 0)
	if not preview then
		return
	end
	if preview.blocked then
		Notify:FireClient(player, `{def.displayName}: {preview.blocked}.`, "bad")
		return
	end
	if DataService:GetGold(player) < preview.cost then
		Notify:FireClient(player, Text.format("Business.NotEnoughGoldNeeded", { cost = preview.cost }), "bad")
		return
	end
	-- Bank the till at the old rate first, so the new rate counts from now
	local hadAny = next(data.Businesses.Owned) ~= nil
	local collected = if hadAny then BusinessService:Collect(player) else 0
	if not DataService:TrySpendGold(player, preview.cost) then
		Notify:FireClient(player, Text.format("Business.NotEnoughGoldNeeded", { cost = preview.cost }), "bad")
		return
	end
	if not hadAny then
		data.Businesses.LastCollected = Clock.now()
	end
	data.Businesses.Owned[def.id] = preview.tier
	local capped = if preview.rawAfter > preview.cap then ` (capped at {preview.cap}/h here)` else ""
	Notify:FireClient(
		player,
		Text.format("Business.IncomeGoldHour", {
			displayName = def.displayName,
			value = if preview.action == "Buy" then "opened" else `upgraded to tier {preview.tier}`,
			rateAfter = preview.rateAfter,
			capped = capped,
			value2 = if collected > 0 then ` (+{collected} gold collected)` else "",
		}),
		"good"
	)
	if preview.action == "Buy" and EstateService then
		EstateService:Post("Business", { player.DisplayName, def.displayName })
	end
	HouseService:PushSnapshot(player)
end

function BusinessService:Init(registry)
	DataService = registry.DataService
	HouseService = registry.HouseService
	EstateService = registry.EstateService
end

function BusinessService:Start()
	Net.get("RequestBusiness").OnServerEvent:Connect(onRequestBusiness)
end

return BusinessService
