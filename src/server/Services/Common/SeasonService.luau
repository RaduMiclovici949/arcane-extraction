--!strict
-- Arcane Chronicle season (0.46 A22 / MON.8). Monetization flag (the
-- premium track is a mock pass). Config/Season holds the season.
--   Season XP: daily contract +50, weekly +200, grand +100, a settled
--   expedition with >= 5 active minutes +10 (at most 60 a day).
--   RequestSeason() -> SeasonSnapshot; RequestSeasonClaim(level, track):
--   free track for everyone, premium with the ArcaneChronicle pass; each
--   (season, level, track) is claimed once (ReceiptService), until 7 days
--   after the season ends. No paid level skip exists.
-- Counters live in Entitlements.Balances through PurchaseService (owner).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Season = require(Shared.Config.Season)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)

local SeasonService = {}

local DataService: any
local PurchaseService: any
local ReceiptService: any
local InventoryService: any
local UnlockService: any
local RaidService: any
local ContractService: any
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.5)

local XP_KEY = `SeasonXP:{Season.Id}`
local DAY_KEY = `SeasonDay:{Season.Id}`
local DAY_XP_KEY = `SeasonDayXP:{Season.Id}`

local function enabled(): boolean
	return FeatureFlags.isEnabled("Monetization")
end

local function claimKey(level: number, track: string): string
	return `season:{Season.Id}:{level}:{track}`
end

local function snapshot(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local xp = PurchaseService:GetBalance(player, XP_KEY)
	local claimed = {}
	for level = 1, Season.Levels do
		for _, track in { "Free", "Premium" } do
			if data.Receipts[claimKey(level, track)] then
				table.insert(claimed, `{level}:{track}`)
			end
		end
	end
	Net.get("SeasonSnapshot"):FireClient(player, {
		id = Season.Id,
		startsAt = Season.StartsAt,
		endsAt = Season.endsAt(),
		graceUntil = Season.endsAt() + Season.GraceDays * 86400,
		xp = xp,
		level = Season.level(xp),
		perLevel = Season.XpPerLevel,
		premium = PurchaseService:PassActive(player, "ArcaneChronicle"),
		claimed = claimed,
		free = Season.Free,
		premiumRewards = Season.Premium,
	})
end

-- Adds season XP from a source (Config/Season.Xp). Returns XP added.
function SeasonService:AddSeasonXP(player: Player, source: string): number
	local amount = Season.Xp[source]
	if not enabled() or not amount or not Season.active(os.time()) then
		return 0
	end
	if source == "Expedition" then
		local today = math.floor(os.time() / 86400)
		if PurchaseService:GetBalance(player, DAY_KEY) ~= today then
			PurchaseService:SetBalance(player, DAY_KEY, today)
			PurchaseService:SetBalance(player, DAY_XP_KEY, 0)
		end
		local used = PurchaseService:GetBalance(player, DAY_XP_KEY)
		amount = math.min(amount, Season.ExpeditionDailyCap - used)
		if amount <= 0 then
			return 0
		end
		PurchaseService:SetBalance(player, DAY_XP_KEY, used + amount)
	end
	PurchaseService:SetBalance(player, XP_KEY, PurchaseService:GetBalance(player, XP_KEY) + amount)
	return amount
end

local function grant(player: Player, reward: any)
	if reward.gold and not DataService:AddGold(player, reward.gold) then
		error("gold refused")
	end
	if reward.essence then
		InventoryService:AddMaterials(player, { Essence = reward.essence })
	end
	for _, templateId in reward.items or {} do
		local item = InventoryService:CreateItem(templateId)
		if not item or not Items[templateId] then
			error(`season item {templateId} missing`)
		end
		InventoryService:Deliver(player, item, "Season reward") -- FB.14
	end
	if reward.cosmetic then
		UnlockService:Grant(player, `Cosmetic_{reward.cosmetic}`, nil)
	end
end

local function onClaim(player: Player, level: unknown, track: unknown)
	if typeof(level) ~= "number" or level ~= level or level % 1 ~= 0 or (track ~= "Free" and track ~= "Premium") then
		return
	end
	if level < 1 or level > Season.Levels or not canRequest(player) or not enabled() then
		return
	end
	if not Season.claimable(os.time()) then
		Notify:FireClient(player, Text.get("Season.ThisSeasonsRewardsCan"), "bad")
		return
	end
	local xp = PurchaseService:GetBalance(player, XP_KEY)
	if Season.level(xp) < level then
		Notify:FireClient(player, Text.format("Season.ReachSeasonLevelFirst", { level = level }), "bad")
		return
	end
	if track == "Premium" and not PurchaseService:PassActive(player, "ArcaneChronicle") then
		Notify:FireClient(player, Text.get("Season.ThePremiumTrackNeeds"), "bad")
		return
	end
	local reward = (if track == "Free" then Season.Free else Season.Premium)[level :: number]
	if not reward then
		return
	end
	local outcome = ReceiptService:Claim(player, claimKey(level :: number, track :: string), "Season", function()
		grant(player, reward)
	end)
	if outcome == "committed" then
		Notify:FireClient(
			player,
			Text.format("Season.SeasonRewardClaimedLevel", { level = level, track = track }),
			"good"
		)
	end
	snapshot(player)
end

function SeasonService:Init(registry)
	DataService = registry.DataService
	PurchaseService = registry.PurchaseService
	ReceiptService = registry.ReceiptService
	InventoryService = registry.InventoryService
	UnlockService = registry.UnlockService
	RaidService = registry.RaidService
	ContractService = registry.ContractService
end

function SeasonService:Start()
	Net.get("RequestSeason").OnServerEvent:Connect(function(player: Player)
		if canRequest(player) and enabled() then
			snapshot(player)
		end
	end)
	Net.get("RequestSeasonClaim").OnServerEvent:Connect(onClaim)
	RaidService:OnSettle("Season", function(player: Player, _data: any, summary: any)
		local started = summary.startedAt
		if typeof(started) == "number" and os.time() - started >= Season.ExpeditionMinSeconds then
			SeasonService:AddSeasonXP(player, "Expedition")
		end
	end)
	ContractService:OnCompleted(function(player: Player, category: string)
		SeasonService:AddSeasonXP(player, `{category}Contract`)
	end)
end

return SeasonService
