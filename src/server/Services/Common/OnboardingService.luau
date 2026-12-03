--!strict
-- Owner of the save's `Onboarding` (Update 0.3 WP8). Inert while the
-- Onboarding flag is off. Rules: Shared/Util/Onboarding. Each step is
-- completed by a real server fact:
--   Identity / ChoosePath : IdentityService (lineage revealed / Path chosen)
--   ClaimKit              : the existing free claim was used (InventoryService)
--   JoinMap               : a run started
--   FirstLoot / Extract   : settlement step "Onboarding" (items kept / extracted)
-- Replicates the Player attribute "NextGoal" (a Config/Strings key suffix);
-- RequestSkipTutorial skips for good (also the 0.46 staged tutorial:
-- TutorialService listens through :OnSkipped). Nothing here grants items or gold.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Onboarding = require(Shared.Util.Onboarding)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local OnboardingService = {}

local DataService: any
local RaidService: any
local IdentityService: any
local InventoryService: any
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(1)
local skippedCallbacks: { (Player) -> () } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Onboarding")
end

local function refresh(player: Player, state: any)
	player:SetAttribute("NextGoal", Onboarding.next(state, FeatureFlags.isEnabled("Identities")))
end

local function mark(player: Player, step: string)
	if not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if data and data.Onboarding and Onboarding.complete(data.Onboarding, step) then
		refresh(player, data.Onboarding)
	end
end

local function checkClaimed(player: Player)
	local data = DataService:GetData(player)
	if data and (data.NewPlayerItemsGiven or next(data.ClaimTimes or {}) ~= nil) then
		mark(player, "ClaimKit")
	end
end

-- Required settlement step (exposed for tests).
function OnboardingService:Settle(player: Player, data: any, summary: any)
	if not enabled() or not data.Onboarding then
		return
	end
	local changed = false
	if (summary.outcome == "Extracted" or summary.outcome == "Returned") and #(summary.items or {}) > 0 then
		changed = Onboarding.complete(data.Onboarding, "FirstLoot") or changed
	end
	if summary.outcome == "Extracted" then
		changed = Onboarding.complete(data.Onboarding, "Extract") or changed
	end
	if changed then
		refresh(player, data.Onboarding)
	end
end

-- Skips the goals (and the staged tutorial, TutorialService) for good.
function OnboardingService:Skip(player: Player): boolean
	if not enabled() then
		return false
	end
	local data = DataService:GetData(player)
	if data and data.Onboarding and not data.Onboarding.Skipped then
		Onboarding.skip(data.Onboarding)
		refresh(player, data.Onboarding)
		Notify:FireClient(player, Text.get("Onboarding.Skipped"), "info")
		for _, callback in skippedCallbacks do
			task.spawn(callback, player)
		end
		return true
	end
	return false
end

-- 0.46 WP16: callback(player) after a skip (TutorialService records it).
function OnboardingService:OnSkipped(callback: (Player) -> ())
	table.insert(skippedCallbacks, callback)
end

local function onSkip(player: Player)
	if not canRequest(player) then
		return
	end
	OnboardingService:Skip(player)
end

function OnboardingService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	IdentityService = registry.IdentityService
	InventoryService = registry.InventoryService
end

function OnboardingService:Start()
	Net.get("RequestSkipTutorial").OnServerEvent:Connect(onSkip)
	RaidService:OnSettle("Onboarding", function(player: Player, data: any, summary: any)
		OnboardingService:Settle(player, data, summary)
	end)
	RaidService:OnRunStarted(function(player: Player)
		mark(player, "JoinMap")
	end)
	IdentityService:OnChanged(function(player: Player)
		local identity = IdentityService:Get(player)
		if identity and identity.Lineage ~= "" then
			mark(player, "Identity")
		end
		if identity and identity.PathChosen then
			mark(player, "ChoosePath")
		end
	end)
	InventoryService:OnChanged(checkClaimed)
	DataService:OnLoaded(function(player: Player, data: any)
		if enabled() and data.Onboarding then
			checkClaimed(player)
			refresh(player, data.Onboarding)
		end
	end)
end

return OnboardingService
