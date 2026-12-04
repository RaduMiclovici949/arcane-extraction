--!strict
-- 0.47 D03 functional exploration (Exploration047 flag). Runs what
-- Util/ExploreWorld builds from Config/Exploration047:
--   secret steps  each ExploreStep marker gets a server-checked prompt
--                 (Util/Prompts). Steps are ordered (Shared/Util/ExploreRules);
--                 the third completes the secret ONCE PER ACCOUNT (FD46-03):
--                 ReceiptService:Claim("discovery:<id>", "Secret") grants the
--                 secret's own artifact and the relics bound to it (0.47 E
--                 special loot, FA-0.47-05: Util/SpecialLoot047.secretGrants)
--                 under the durable claim key Quests.ItemClaims["CLAIM.<id>"]
--                 and records the Atlas entry (AchievementService:Discover;
--                 Grimoire Atlas via Config/Secrets). The items are physical
--                 expedition loot (bible custody: extract to keep): into the
--                 bag, else an owner-reserved ground drop (QA46-01,
--                 ReservedDropService); with neither, nothing is committed and
--                 the last step can be tried again.
--                 0.47 E closure OB-E-21 (FA-0.47-05): a solved secret whose
--                 item was LOST (Util/SecretCustody, marks recorded by
--                 SecretCustodyService) can be walked again; its last step
--                 re-yields exactly the owed items the account does not hold
--                 (receipt reclaim:<id>:<runId>), with no Atlas credit.
--   rites         FixtureService:OnUsed on the "Rite:<id>:<n>" fixtures: Read
--                 Rune, Detect Resonance, Ground Conduit in order solve step 1 of
--                 the rite's secret (the spell route; mana only).
--   lineage       a Read Rune on a "Lineage:<id>" inscription by a reader of that
--                 lineage also unlocks "LineageLore_<lineage>" (journal entry,
--                 zero power; UnlockService, kept across Ascension).
-- Progress toward a secret or rite lives in memory for this server (a
-- trail is followed within one expedition); only the reward is saved.
-- Owns no save data. No crime: every marker and fixture is public.
-- Hook (0.47 G seams): OnSurveyPoint(fn(player, siteId)) per accepted step.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Exploration = require(Shared.Config.Exploration047)
local Identification = require(Shared.Util.Identification)
local ItemRules = require(Shared.Util.ItemRules)
local Runes = require(Shared.Config.Runes)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ExploreRules = require(Shared.Util.ExploreRules)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Prompts = require(Util.Prompts)
local RateLimit = require(Util.RateLimit)
local ExploreWorld = require(Util.ExploreWorld)
local SpecialLoot = require(Util.SpecialLoot047)
local SecretCustody = require(Util.SecretCustody)

local ExplorationService = {}
-- 0.47 D04 factions credit a recorded district visit (integration branch)
ExplorationService.OptionalDependencies = { "FactionService", "ReservedDropService" }

local DataService: any
local RaidService: any
local ReceiptService: any
local InventoryService: any
local AchievementService: any
local UnlockService: any
local FixtureService: any
local FactionService: any -- optional
local ReservedDropService: any -- optional (Map only)

local Notify = Net.get("Notify")
local canStep = RateLimit.new(0.5)

-- player -> secret id -> steps done; player -> rite id -> fixtures done
local secretProgress: { [Player]: { [string]: number } } = {}
local riteProgress: { [Player]: { [string]: number } } = {}

-- 0.47 G seams (OB-G-43): OnSurveyPoint(fn(player, siteId)) after an
-- accepted trail step (in a run, in order, not already known).
local surveyCallbacks: { (Player, string) -> () } = {}
function ExplorationService:OnSurveyPoint(callback: (Player, string) -> ())
	table.insert(surveyCallbacks, callback)
end

-- [DEFAULT] (0.47 autonomous design): prompt hold seconds per step kind
local HOLD: { [string]: number } = { examine = 1, rooftop = 1.5, compartment = 2 }

local function enabled(): boolean
	return FeatureFlags.isEnabled("Exploration047") and FeatureFlags.isEnabled("AuthoredWorld")
end

local function tell(player: Player, key: string, values: { [string]: any }?, tone: string?)
	Notify:FireClient(player, if values then Text.format(key, values) else Text.get(key), tone or "info")
end

local function progressOf(map: { [Player]: { [string]: number } }, player: Player): { [string]: number }
	local entry = map[player]
	if not entry then
		entry = {}
		map[player] = entry
	end
	return entry
end

local function siteName(siteId: string): string
	local site = Exploration.SiteById[siteId]
	return if site then site.name else siteId
end

-- Plan before committing: what fits the bag goes in, the rest is laid on
-- the ground for this player and run (QA46-01) when a drop can be made.
-- nil (and the player told) when neither is possible.
local function plan(player: Player, grants: { string }): ({ string }?, { string })
	local toBag: { string }, toGround: { string } = {}, {}
	local free = InventoryService:GetFreeBagSlots(player)
	for _, id in grants do
		local need = ItemRules.slotsOf({ id = id })
		if free >= need then
			free -= need
			table.insert(toBag, id)
		elseif ReservedDropService ~= nil and ReservedDropService:CanDrop(player) then
			table.insert(toGround, id)
		else
			tell(player, "Explore.BagFull", nil, "bad")
			return nil, {}
		end
	end
	return toBag, toGround
end

-- OB-E-21: the owed items of a solved secret this player may get again now
-- (owed after a loss and held nowhere, not even on the ground this run).
local function reclaimable(player: Player, data: any, secret: Exploration.Secret): { string }
	return SecretCustody.reclaimable(data, secret.id, function(itemId: string): boolean
		return InventoryService:HoldsTemplate(player, itemId)
			or (ReservedDropService ~= nil and ReservedDropService:Holds(player, itemId))
	end)
end

-- The last step of a solved secret walked again (OB-E-21): the owed items
-- back, once per secret per run, without any discovery credit.
local function reclaim(player: Player, data: any, secret: Exploration.Secret): boolean
	local owed = reclaimable(player, data, secret)
	if #owed == 0 then
		tell(player, "Explore.AlreadySolved", { name = secret.name })
		return true
	end
	local runId = data.Run and data.Run.Id
	if type(runId) ~= "string" then
		return false
	end
	local toBag, toGround = plan(player, owed)
	if not toBag then
		return false
	end
	local outcome = ReceiptService:Claim(
		player,
		SecretCustody.reclaimKey(secret.id, runId),
		SecretCustody.ReceiptKind,
		function(save: any)
			SecretCustody.settleOwed(save, owed)
			for _, id in toBag do
				assert(InventoryService:CreateIntoBag(player, id), "reclaimed item does not fit the bag")
			end
		end
	)
	if outcome == "rejected" then
		tell(player, "Explore.CouldNotSave", nil, "bad")
		return false
	elseif outcome == "duplicate" then
		tell(player, "Explore.ReclaimedThisRun", { name = secret.name })
		return true
	end
	for _, id in toGround do
		ReservedDropService:Drop(player, id, nil, nil, "Secret")
	end
	tell(player, "Explore.Reclaimed", { name = secret.name }, "good")
	for _, id in owed do
		tell(player, "Explore.RewardDelivered", { item = Identification.grantName(id) }, "good")
	end
	return true
end

-- The last step: the secret's artifact(s), once per account. Returns true
-- when recorded; false leaves the trail at its last step (try again).
local function complete(player: Player, secret: Exploration.Secret): boolean
	local receipt = ExploreRules.receiptKey(secret.id)
	local claim = ExploreRules.claimKey(secret.id)
	local grants = SpecialLoot.secretGrants(secret.id, secret.reward)
	local toBag, toGround = plan(player, grants)
	if not toBag then
		return false
	end
	local granted = false
	local outcome = ReceiptService:Claim(player, receipt, "Secret", function(data: any)
		data.Quests.ItemClaims = data.Quests.ItemClaims or {}
		if not data.Quests.ItemClaims[claim] then
			for _, id in toBag do
				assert(InventoryService:CreateIntoBag(player, id), "secret reward does not fit the bag")
			end
			data.Quests.ItemClaims[claim] = true
			granted = true
		end
		AchievementService:Discover(player, secret.id)
	end)
	if outcome == "rejected" then
		tell(player, "Explore.CouldNotSave", nil, "bad")
		return false
	end
	tell(player, "Explore.SecretSolved", { name = secret.name, reveal = secret.reveal }, "good")
	if granted then
		for _, id in toGround do
			ReservedDropService:Drop(player, id, nil, nil, "Secret")
		end
		for _, id in grants do
			tell(player, "Explore.RewardDelivered", { item = Identification.grantName(id) }, "good")
		end
	end
	return true
end

local function onStep(player: Player, secret: Exploration.Secret, step: number)
	if not canStep(player) or not enabled() then
		return
	end
	if not RaidService:IsInRun(player) then
		tell(player, "Explore.NotInRun")
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	-- OB-E-21: a solved secret is walked again only to recover a lost item
	local again = ExploreRules.solved(data, secret.id)
	if again and #reclaimable(player, data, secret) == 0 then
		tell(player, "Explore.AlreadySolved", { name = secret.name })
		return
	end
	local progress = progressOf(secretProgress, player)
	local outcome, done = ExploreRules.step(progress[secret.id] or 0, step)
	if outcome == "known" then
		tell(player, "Explore.StepKnown")
		return
	elseif outcome == "reset" then
		progress[secret.id] = 0
		local first = secret.steps[1]
		tell(player, "Explore.WrongOrder", { site = siteName(first.site) }, "bad")
		return
	end
	progress[secret.id] = done
	-- 0.47 G seams (OB-G-43): an accepted step is a recorded authored survey
	-- point (its site) of this run
	local site = secret.steps[done] and secret.steps[done].site
	if type(site) == "string" then
		for _, callback in surveyCallbacks do
			task.spawn(callback, player, site)
		end
	end
	if done < ExploreRules.StepCount then
		local nextStep = secret.steps[done + 1]
		if done == 1 then
			tell(player, "Explore.Clue", { clue = secret.clue })
			if again then
				tell(player, "Explore.ReclaimTrail", { name = secret.name })
			end
		end
		tell(player, "Explore.StepFound", {
			done = done,
			action = secret.steps[done].action,
			nextAction = nextStep.action,
			site = siteName(nextStep.site),
		}, "good")
		return
	end
	if not (if again then reclaim(player, data, secret) else complete(player, secret)) then
		progress[secret.id] = ExploreRules.StepCount - 1 -- retry the last step
	else
		progress[secret.id] = nil -- OB-E-21: a later loss can walk the trail again
	end
end

local function registerStep(instance: Instance)
	if not instance:IsA("BasePart") or instance:FindFirstChildOfClass("ProximityPrompt") then
		return
	end
	local secret = Exploration.SecretById[instance:GetAttribute("SecretId") :: any]
	local step = instance:GetAttribute("Step")
	local kind = instance:GetAttribute("StepKind")
	if not secret or type(step) ~= "number" or type(kind) ~= "string" or not HOLD[kind] then
		return
	end
	local prompt = Prompts.create(instance, {
		actionText = Text.get(`Explore.Prompt.{kind}`),
		objectText = Text.get(`Explore.Object.{kind}`),
		maxDistance = 7,
		holdDuration = HOLD[kind],
	})
	Prompts.onTriggered(prompt, function(player)
		onStep(player, secret, step)
	end)
end

local function onRite(player: Player, kind: string, part: BasePart)
	local riteId, index = ExploreRules.parseRite(part.Name)
	local rite = riteId and Exploration.RiteById[riteId]
	if not rite or not index or not RaidService:IsInRun(player) then
		return
	end
	local progress = progressOf(riteProgress, player)
	local outcome, done = ExploreRules.rite(progress[rite.id] or 0, index, kind)
	if outcome == "known" then
		return
	elseif outcome == "reset" then
		progress[rite.id] = 0
		tell(player, "Explore.RiteReset", { name = rite.name }, "bad")
		return
	end
	progress[rite.id] = done
	if done < #ExploreRules.RiteKinds then
		tell(player, "Explore.RiteStep", { name = rite.name, done = done })
		return
	end
	progress[rite.id] = 0
	local secret = Exploration.SecretById[rite.secret]
	tell(player, "Explore.RiteDone", { name = rite.name, release = rite.release }, "good")
	if secret then
		-- the rite is the first step of its secret (spell route)
		onStep(player, secret, 1)
	end
end

local function onLineage(player: Player, part: BasePart)
	local rune = Runes.ById[part:GetAttribute("Rune") :: any]
	local lineage = rune and rune.lineage
	if lineage and player:GetAttribute("Lineage") == lineage then
		UnlockService:Grant(player, Exploration.LineageUnlockPrefix .. lineage, Text.get(`Explore.Lineage.{lineage}`))
	end
end

function ExplorationService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
	InventoryService = registry.InventoryService
	AchievementService = registry.AchievementService
	UnlockService = registry.UnlockService
	FixtureService = registry.FixtureService
	FactionService = registry.FactionService
	ReservedDropService = registry.ReservedDropService
end

function ExplorationService:Start()
	Players.PlayerRemoving:Connect(function(player)
		secretProgress[player] = nil
		riteProgress[player] = nil
	end)
	if not enabled() then
		return
	end
	CollectionService:GetInstanceAddedSignal(ExploreWorld.StepTag):Connect(registerStep)
	for _, marker in CollectionService:GetTagged(ExploreWorld.StepTag) do
		registerStep(marker)
	end
	-- a district recorded in the Atlas (district record stones) is a faction visit
	AchievementService:OnDiscovered(function(player: Player, id: string)
		if FactionService and string.match(id, "^%u%.D%d%d$") then
			FactionService:CreditDistrictVisit(player, id)
		end
	end)
	FixtureService:OnUsed(function(player: Player, kind: string, part: BasePart)
		if string.sub(part.Name, 1, 5) == "Rite:" then
			onRite(player, kind, part)
		elseif kind == "RuneRead" and string.sub(part.Name, 1, 8) == "Lineage:" then
			onLineage(player, part)
		end
	end)
end

return ExplorationService
