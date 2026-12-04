--!strict
-- 0.47 D04 faction identities (Factions047 flag; needs ProgressExtras).
-- Owns no save data: standing lives in Extras.Reputation (owner
-- ProgressExtrasService:AddReputation), once-only credit in Receipts (owner
-- ReceiptService:Claim), titles in Unlocks (owner UnlockService:Grant).
-- Rules: Util/FactionCredit; numbers: Config/Factions (Gain047, Regional,
-- Rewards047).
--
--   Scholars / Explorers earn from facts the save already proves (research,
--   learned spells, public study, runes read, Grimoire milestones, Atlas
--   secrets and districts, trails). `reconcile` credits every fact not yet
--   credited, each under its own receipt (fac:<fact>), so nothing is ever
--   granted twice and facts earned while the flag was off count later.
--   Triggers: profile load, any committed source receipt (LedgerEvents),
--   AchievementService:OnDiscovered, FixtureService:OnUsed (RuneRead),
--   InventoryService:OnChanged (tome learned) and a slow sweep (research
--   finishes at home, also offline).
--   Run-scoped facts are credited where they settle: a deep expedition stage
--   receipt (LedgerEvents, fac:deep:...) and the "Factions" settlement step
--   (fac:run:<runId>: regional standing for the extraction's region, plus
--   Explorer standing for a conditional / secret route).
--   Regional standing is one Extras.Reputation key per region ("RegionH"...);
--   a fact only ever moves its own region.
--   Recognition = cosmetic titles at thresholds. Nothing is gated on
--   standing and nothing is ever taken away (rivalries are display only).
-- Seam: :CreditDistrictVisit(player, districtId) for the exploration lane
-- (records nothing itself; a district counts once it is in the Atlas).
-- Attribute: "Factions047" = true while the flag is on (the menu reads it).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Factions = require(Shared.Config.Factions)
local Regions = require(Shared.Config.Regions)
local Cosmetics = require(Shared.Config.Cosmetics)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local FactionCredit = require(Util.FactionCredit)
local LedgerEvents = require(Util.LedgerEvents)

local FactionService = {}
FactionService.OptionalDependencies = { "FixtureService", "AchievementService", "InventoryService" }

local DataService: any
local ReceiptService: any
local ProgressExtrasService: any
local UnlockService: any
local RaidService: any
local AchievementService: any
local FixtureService: any
local InventoryService: any
local Notify = Net.get("Notify")

local SWEEP_SECONDS = 60 -- [DEFAULT] (0.47 autonomous design)
local CLAIMS_PER_BREATH = 10 -- reconcile yields after this many claims
local DEBOUNCE = 1

local running: { [Player]: boolean } = {}
local again: { [Player]: boolean } = {}
local scheduled: { [Player]: boolean } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Factions047") and FeatureFlags.isEnabled("ProgressExtras")
end

local function nameOf(key: string): string
	local prefix = Factions.Regional.KeyPrefix
	if string.sub(key, 1, #prefix) == prefix then
		local region = Regions.ById[string.sub(key, #prefix + 1)]
		return if region then region.displayName else key
	end
	for _, faction in Factions.List047 do
		if faction.key == key then
			return faction.displayName
		end
	end
	return key
end

local function standingOf(key: string, points: number): (number, string)
	if Factions.LazyKeys[key] and string.sub(key, 1, #Factions.Regional.KeyPrefix) == Factions.Regional.KeyPrefix then
		return Factions.regionalStanding(points)
	end
	return Factions.standing(points)
end

local function grantRewards(player: Player, data: any)
	local rep = data.Extras and data.Extras.Reputation
	if not rep or type(data.Unlocks) ~= "table" then
		return
	end
	for _, unlockId in FactionCredit.rewardsDue(rep, data.Unlocks) do
		local cosmetic = Cosmetics[(string.gsub(unlockId, "^Cosmetic_", ""))]
		local title = if cosmetic then cosmetic.displayName else unlockId
		UnlockService:Grant(player, unlockId, Text.format("FactionService.TitleUnlocked", { title = title }))
	end
end

-- Claims one credit (once ever per key). True when it was committed now.
function FactionService:Credit(player: Player, item: FactionCredit.Credit): boolean
	if not enabled() then
		return false
	end
	local data = DataService:GetData(player)
	local rep = data and data.Extras and data.Extras.Reputation
	if not rep then
		return false
	end
	local before: { [string]: number } = {}
	for _, key in { item.identity, if item.region then FactionCredit.regionKey(item.region) else nil } do
		if key then
			before[key] = rep[key] or 0
		end
	end
	local outcome = ReceiptService:Claim(player, item.key, item.kind, function()
		if item.identity and item.points > 0 then
			if not ProgressExtrasService:AddReputation(player, item.identity, item.points) then
				error("reputation refused")
			end
		end
		if item.region and item.regionPoints > 0 then
			if
				not ProgressExtrasService:AddReputation(player, FactionCredit.regionKey(item.region), item.regionPoints)
			then
				error("regional standing refused")
			end
		end
	end)
	if outcome ~= "committed" then
		return false
	end
	local now = data.Extras.Reputation
	for key, old in before do
		local was = standingOf(key, old)
		local index, standing = standingOf(key, now[key] or 0)
		if index > was then
			Notify:FireClient(
				player,
				Text.format("FactionService.StandingUp", { name = nameOf(key), standing = standing }),
				"good"
			)
		end
	end
	return true
end

-- Credits every permanent fact in the save that has no faction receipt yet.
-- Returns how many credits were committed.
function FactionService:Reconcile(player: Player): number
	if not enabled() then
		return 0
	end
	if running[player] then
		again[player] = true
		return 0
	end
	running[player] = true
	local committed = 0
	local ok, problem = pcall(function()
		repeat
			again[player] = false
			local data = DataService:GetData(player)
			if not data or type(data.Receipts) ~= "table" then
				break
			end
			local claims = 0
			for _, item in FactionCredit.facts(data) do
				if DataService:GetData(player) ~= data then
					break -- left / reloaded meanwhile
				end
				if data.Receipts[item.key] == nil then
					if FactionService:Credit(player, item) then
						committed += 1
					end
					claims += 1
					if claims % CLAIMS_PER_BREATH == 0 then
						task.wait()
					end
				end
			end
			if DataService:GetData(player) == data then
				grantRewards(player, data)
			end
		until not again[player]
	end)
	running[player] = nil
	again[player] = nil
	if not ok then
		warn(`[FactionService] reconcile failed: {problem}`)
	end
	return committed
end

local function schedule(player: Player)
	if scheduled[player] or not enabled() then
		return
	end
	scheduled[player] = true
	task.delay(DEBOUNCE, function()
		scheduled[player] = nil
		if player.Parent then
			FactionService:Reconcile(player)
		end
	end)
end
FactionService.Schedule = schedule

-- Settlement step (exposed for tests): regional standing + route credit.
function FactionService:Settle(player: Player, _data: any, summary: any)
	if not enabled() then
		return
	end
	local item = FactionCredit.forRun(summary)
	if item then
		FactionService:Credit(player, item)
	end
end

-- Seam for the exploration lane (0.47 D): a district counts once it is in
-- the Atlas (AchievementService:Discover with a catalog district id), so
-- calling this only re-checks the save.
function FactionService:CreditDistrictVisit(player: Player, _districtId: string)
	schedule(player)
end

local function onReceipt(player: Player?, event: any)
	if not player or event.kind ~= "ReceiptCommitted" or not enabled() then
		return
	end
	local kind = event.receiptKind
	if kind == FactionCredit.Kind or kind == FactionCredit.RunKind then
		return
	end
	local item = FactionCredit.forReceipt(event.key, kind)
	if item then
		FactionService:Credit(player, item)
		local data = DataService:GetData(player)
		if data then
			grantRewards(player, data)
		end
	else
		schedule(player)
	end
end
FactionService._onReceipt = onReceipt -- tests

function FactionService:Init(registry)
	DataService = registry.DataService
	ReceiptService = registry.ReceiptService
	ProgressExtrasService = registry.ProgressExtrasService
	UnlockService = registry.UnlockService
	RaidService = registry.RaidService
	AchievementService = registry.AchievementService
	FixtureService = registry.FixtureService
	InventoryService = registry.InventoryService
end

function FactionService:Start()
	LedgerEvents.subscribe(onReceipt)
	RaidService:OnSettle("Factions", function(player: Player, data: any, summary: any)
		FactionService:Settle(player, data, summary)
	end)
	if AchievementService then
		AchievementService:OnDiscovered(function(player: Player)
			schedule(player)
		end)
	end
	if FixtureService then
		FixtureService:OnUsed(function(player: Player, kind: string)
			if kind == "RuneRead" then
				schedule(player)
			end
		end)
	end
	if InventoryService then
		InventoryService:OnChanged(function(player: Player)
			schedule(player)
		end)
	end
	DataService:OnLoaded(function(player: Player)
		if enabled() then
			player:SetAttribute("Factions047", true)
			schedule(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		scheduled[player] = nil
		again[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(SWEEP_SECONDS)
			if enabled() then
				for _, player in Players:GetPlayers() do
					schedule(player)
				end
			end
		end
	end)
end

return FactionService
