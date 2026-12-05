--!strict
-- Owner of the save's `Identity`: lineage and Arcane Path (Update 0.3 WP2).
-- Everything here is inert while the Identities feature flag is off.
--
-- Starting lineage (J01-J12 + founder exception): one uniformly random
-- Common, rolled ONCE per profile on the server, SAVED before it is shown
-- (the player attribute is set only after the save is confirmed). No roll on
-- reconnect, death or Ascension; an unconfirmed roll is never revealed, so a
-- save failure can't be used to reroll something the player has seen.
-- Path: the tutorial recommends one from the lineage family; the first
-- choice (confirm or override) is free and happens once (RequestChoosePath).
-- Later switches are WP9 (paid, mock only).
--
-- Replicated: player attributes "Lineage", "Path", "PathRecommended",
-- "PathLevel". GearService reads :GetModifiers for the stat engine.
--
-- 0.46 WP16 (Config/Identity, Util/IdentityRules), all in the Tavern / at home:
--   RequestIdentity() -> IdentitySnapshot (lineage, Paths, archive, tickets,
--     shards, costs, random-unlock odds)
--   RequestUnlockPath(pathId)       a further Path for 1000 gold (M5.B1, FB.13)
--   RequestLineageRoll(paid)        spend an earned ticket (gameplay odds, A07)
--                                   or a mock paid roll (premium odds)
--   RequestRedeemLineage(lineageId) Aether Shards for a chosen lineage (A09)
--   RequestArchiveResolve(index)    a pending lineage replaces archive slot
--                                   `index`, or 0 = discard it (A19)
--   Switching lineage / Path is a mock Robux service (IdentitySwitch 19, free
--   if already active): PurchaseService calls :CanSwitch / :Switch.
-- A rolled lineage is saved before it is shown (same rule as the first roll).
--
-- 0.47 G01 (Identity047 flag, Config/Identity047; no second progression service):
--   RequestLineageEvolve(targetId)  confirm the previewed same-family evolution
--                                   (Util/LineageEvolution, founder A1; hub)
--   Path journeys (Util/PathJourneys, GDE-G06): optional, read verified facts,
--     the Grandmaster title paid once (receipt + permanent marker)
--   IdentitySnapshot gains `evolution` and `journeys`.
--
-- 0.47 G-dual (DualLineage047 flag, save v32 Identity.Secondary; Util/DualLineage):
--   RequestSetSecondary(archiveIndex)  a saved archive entry of another family
--                                      becomes the secondary (x0.5); nil / 0
--                                      clears it. Hub only, never in a run or
--                                      while travelling. Ascension V, or the
--                                      MOCK early-access entitlement (A3).
--   Whenever the identity changes (evolution, switch, archive resolve, load)
--   the secondary is re-checked; one that is no longer valid is cleared with
--   a notice, never replaced by another. GetModifiers adds the secondary's
--   x0.5 effects once (GearService caps them); GetPowerIdentity feeds
--   EffectivePower for the admission power. IdentitySnapshot gains `dual`.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Lineages = require(Shared.Config.Lineages)
local Text = require(Shared.Util.Text)
local Paths = require(Shared.Config.Paths)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local IdentityStats = require(Shared.Util.IdentityStats)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local ActionXp = require(Util.ActionXp)
local IdentityRules = require(Util.IdentityRules)
local IdentityConfig = require(Shared.Config.Identity)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Identity047 = require(Shared.Config.Identity047)
local Research047 = require(Shared.Config.Research047)
local Quests047 = require(Shared.Config.Quests047)
local Cosmetics = require(Shared.Config.Cosmetics)
local LineageEvolution = require(Util.LineageEvolution)
local StationReach = require(Util.StationReach)
local Rarity = require(Shared.Config.Rarity)
local PathJourneys = require(Util.PathJourneys)
local DualLineage = require(Shared.Util.DualLineage)
local EffectivePower = require(Shared.Util.EffectivePower)

local IdentityService = {}

local DataService: any
local RaidService: any
local ReceiptService: any
local InventoryService: any
local PurchaseService: any
local ContractService: any
local UnlockService: any
local ProgressionService: any
local TravelService: any
local Snapshot = Net.get("IdentitySnapshot")
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(1)
local changedCallbacks: { (Player) -> () } = {}
local revealed: { [Player]: boolean } = {}
local masteryLogs: { [Player]: ActionXp.Log } = {}

-- Tests can replace the RNG and the save timeout.
IdentityService.Random = Random.new()
IdentityService.SaveTimeout = 15

local function enabled(): boolean
	return FeatureFlags.isEnabled("Identities")
end

-- 0.47 G01: evolution and Path journeys also need Identity047
local function enabled047(): boolean
	return enabled() and FeatureFlags.isEnabled("Identity047")
end

-- 0.47 G-dual: the secondary lineage also needs DualLineage047
local function enabledDual(): boolean
	return enabled047() and FeatureFlags.isEnabled("DualLineage047")
end

local function rankOf(data: any): number
	return data.Ascension and data.Ascension.Rank or 0
end

-- founder A3 (MOCK): the early-access entitlement removes the rank V gate only
local function earlyAccess(data: any): boolean
	local owned = data.Entitlements and data.Entitlements.Owned
	return type(owned) == "table" and (owned[Identity047.Dual.EarlyAccessEntitlement] or 0) > 0
end

-- The secondary that applies now (nil when the flag is off, none is chosen or
-- the saved one is no longer valid: fail closed).
local function activeSecondary(data: any): string?
	if not enabledDual() or not data or not data.Identity then
		return nil
	end
	return DualLineage.active(data.Identity, rankOf(data), earlyAccess(data))
end

local SECONDARY_WHY: { [string]: string } = {
	unknown = "Identity047.SecondaryWhyUnknown",
	unowned = "Identity047.SecondaryWhyUnowned",
	same = "Identity047.SecondaryWhySame",
	family = "Identity047.SecondaryWhyFamily",
	rank = "Identity047.SecondaryWhyRank",
	pending = "Identity047.SecondaryWhyPending",
}

-- Re-checks the saved secondary after an identity change. One that is no
-- longer valid is cleared with a notice; another one is never picked.
-- Returns true when it cleared something. Inert while the flag is off.
local function checkSecondary(player: Player, data: any): boolean
	local identity = data and data.Identity
	if not enabledDual() or not identity or type(identity.Secondary) ~= "string" or identity.Secondary == "" then
		return false
	end
	local why = DualLineage.problem(identity, identity.Secondary, rankOf(data), earlyAccess(data))
	if not why then
		return false
	end
	local lineage = Lineages.ById[identity.Secondary]
	identity.Secondary = ""
	Notify:FireClient(
		player,
		Text.format("Identity047.SecondaryCleared", {
			name = if lineage then lineage.displayName else "?",
			why = Text.format(SECONDARY_WHY[why], { rank = Identity047.Dual.UnlockRank }),
		}),
		"info"
	)
	return true
end

-- Path journeys are re-checked after the facts they read change.
local function evaluateSoon(player: Player)
	task.defer(function()
		if player.Parent == Players then
			IdentityService:EvaluateJourneys(player)
		end
	end)
end

-- Path level from mastery XP (M5.B4: next level = 100 + 20 x level, max 50).
function IdentityService.levelOf(pathXP: number): number
	return ActionXp.pathLevel(pathXP)
end

local function fireChanged(player: Player)
	for _, callback in changedCallbacks do
		task.spawn(callback, player)
	end
end

local function replicate(player: Player, identity: any)
	player:SetAttribute("Lineage", if identity.Lineage ~= "" then identity.Lineage else nil)
	player:SetAttribute("Path", if identity.Path ~= "" then identity.Path else nil)
	player:SetAttribute("PathChosen", identity.PathChosen)
	player:SetAttribute("PathLevel", IdentityService.levelOf(identity.PathXP))
	player:SetAttribute("PathRecommended", IdentityStats.recommendedPath(identity.Lineage))
end

-- Rolls the starting lineage if this profile has none. Returns the id.
function IdentityService:EnsureLineage(player: Player): string?
	local data = DataService:GetData(player)
	if not data or not data.Identity then
		return nil
	end
	local identity = data.Identity
	if identity.Lineage == "" then
		local pool = Lineages.Commons
		identity.Lineage = pool[IdentityService.Random:NextInteger(1, #pool)]
	end
	return identity.Lineage
end

-- Load: roll if needed, save, and only then reveal.
local function onLoaded(player: Player, data: any)
	if not enabled() or not data.Identity then
		return
	end
	local identity = data.Identity
	local needsSave = identity.Lineage == ""
	IdentityService:EnsureLineage(player)
	if needsSave then
		local rolled = identity.Lineage
		local saved = DataService:SaveAndWait(player, IdentityService.SaveTimeout, function(savedData)
			return savedData.Identity ~= nil and savedData.Identity.Lineage == rolled
		end)
		-- Studio uses ProfileStore's mock store, which has no real writes to confirm
		if not saved and not RunService:IsStudio() then
			warn(`[IdentityService] lineage roll for {player.UserId} not confirmed saved; not revealed`)
			return
		end
	end
	if player.Parent ~= Players then
		return
	end
	revealed[player] = true
	checkSecondary(player, data) -- 0.47 G-dual: an unknown / invalid saved id is cleared
	replicate(player, identity)
	fireChanged(player)
end

-- Validation order: types -> rate limit -> loaded/flag -> game rules
local function onChoosePath(player: Player, pathId: unknown)
	if typeof(pathId) ~= "string" or not canRequest(player) then
		return
	end
	if not enabled() or not revealed[player] then
		return
	end
	local data = DataService:GetData(player)
	local path = Paths.ById[pathId]
	if not data or not path then
		return
	end
	local identity = data.Identity
	if identity.PathChosen then
		Notify:FireClient(player, Text.get("Identity.YourPathIsAlready"), "bad")
		return
	end
	identity.Path = path.id
	identity.PathChosen = true
	replicate(player, identity)
	fireChanged(player)
	Notify:FireClient(player, Text.format("Identity.YouWalkThePath", { id = path.id }), "good")
end

-- Persistent stat modifiers of this player's identity ({} when off / none).
function IdentityService:GetModifiers(player: Player): { IdentityStats.Modifier }
	if not enabled() or not revealed[player] then
		return {}
	end
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not identity then
		return {}
	end
	-- 0.47 G-dual: a valid secondary adds its x0.5 effects once (source
	-- "race2:<id>"); without one this is exactly IdentityStats.modifiers
	return DualLineage.modifiers(
		if identity.Lineage ~= "" then identity.Lineage else nil,
		activeSecondary(data),
		if identity.Path ~= "" then identity.Path else nil,
		IdentityService.levelOf(identity.PathXP)
	)
end

-- 0.47 G-dual (OB-G-65): the identity EffectivePower scores, secondary
-- included (nil when identities are off or not revealed yet).
function IdentityService:GetPowerIdentity(player: Player): EffectivePower.Identity?
	if not enabled() or not revealed[player] then
		return nil
	end
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not identity then
		return nil
	end
	return {
		lineage = if identity.Lineage ~= "" then identity.Lineage else nil,
		path = if identity.Path ~= "" then identity.Path else nil,
		pathLevel = IdentityService.levelOf(identity.PathXP),
		secondary = activeSecondary(data),
	}
end

function IdentityService:Get(player: Player): any?
	local data = DataService:GetData(player)
	return if data and revealed[player] then table.clone(data.Identity) else nil
end

function IdentityService:OnChanged(callback: (Player) -> ())
	table.insert(changedCallbacks, callback)
end

function IdentityService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
	InventoryService = registry.InventoryService
	PurchaseService = registry.PurchaseService
	ContractService = registry.ContractService
	UnlockService = registry.UnlockService
	ProgressionService = registry.ProgressionService
	TravelService = registry.TravelService
end

---------------------------------------------------------------------------
-- 0.46 WP16: Paths, Essence Archive, tickets, shards
---------------------------------------------------------------------------

local function inHub(player: Player): boolean
	local kind = PlaceInfo.kind()
	return (kind == "Tavern" or kind == "Neighborhood") and not RaidService:IsInRun(player)
end

local function capacityOf(data: any): number
	local owned = data.Entitlements and data.Entitlements.Owned or {}
	local rank = data.Ascension and data.Ascension.Rank or 0
	return IdentityRules.archiveCapacity(owned.ArchiveSlot or 0, rank)
end

local function ownedPathsAttribute(player: Player, identity: any)
	local owned = {}
	for pathId in identity.Paths do
		table.insert(owned, pathId)
	end
	if identity.Path ~= "" then
		table.insert(owned, identity.Path)
	end
	table.sort(owned)
	player:SetAttribute("OwnedPaths", table.concat(owned, ","))
end

function IdentityService:SendSnapshot(player: Player)
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not identity or not enabled() then
		return
	end
	local paths = {}
	for pathId, xp in identity.Paths do
		paths[pathId] = IdentityService.levelOf(xp)
	end
	local archive = {}
	for _, entry in identity.Archive do
		table.insert(archive, { lineage = entry.Lineage, pending = entry.Pending == true })
	end
	local balances = data.Entitlements and data.Entitlements.Balances or {}
	ownedPathsAttribute(player, identity)
	Snapshot:FireClient(player, {
		lineage = identity.Lineage,
		path = identity.Path,
		pathChosen = identity.PathChosen,
		pathLevel = IdentityService.levelOf(identity.PathXP),
		paths = paths,
		unowned = IdentityRules.unownedPaths(identity),
		archive = archive,
		capacity = capacityOf(data),
		tickets = identity.Tickets,
		paidRolls = balances.LineageRolls or 0,
		shards = balances.AetherShards or 0,
		pathCost = IdentityConfig.PathGoldCost,
		switchCost = IdentityConfig.SwitchGoldCost,
		shardCost = IdentityConfig.ShardCost,
		hub = inHub(player),
		evolution = IdentityService.EvolutionView(player, data),
		journeys = IdentityService.JourneyView(data),
		dual = IdentityService.DualView(player, data),
	})
end

local function refresh(player: Player, identity: any)
	checkSecondary(player, DataService:GetData(player)) -- 0.47 G-dual: the primary may have changed
	replicate(player, identity)
	fireChanged(player)
	IdentityService:SendSnapshot(player)
end

-- Adds an obtained lineage to the archive (or as the pending claim). The
-- result is saved before it is announced. Returns the IdentityRules result.
local function obtain(player: Player, data: any, lineageId: string, how: string): string
	local result = IdentityRules.addLineage(data.Identity, lineageId, capacityOf(data))
	if result == "archived" or result == "pending" then
		local saved = DataService:SaveAndWait(player, IdentityService.SaveTimeout, function(savedData)
			return savedData.Identity ~= nil and IdentityRules.ownsLineage(savedData.Identity, lineageId)
		end)
		if not saved and not RunService:IsStudio() then
			warn(`[IdentityService] {how} for {player.UserId} not confirmed saved; shown after the next save`)
		end
		local name = Lineages.ById[lineageId].displayName
		Notify:FireClient(
			player,
			if result == "archived"
				then Text.format("Identity.JoinsYourEssenceArchive", { how = how, name = name })
				else Text.format("Identity.IsWaitingYourArchive", { how = how, name = name }),
			"good"
		)
	end
	return result
end

-- A08 guaranteed lineage (mock product): why this chosen lineage can't be
-- bought now, or nil.
function IdentityService:CanGrantLineage(player: Player, lineageId: string, rarity: string?): string?
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	local lineage = Lineages.ById[lineageId]
	if not enabled() or not identity or not revealed[player] then
		return Text.get("Identity.LineageNotReady")
	end
	if not lineage or lineage.rarity ~= rarity then
		return Text.get("Identity.LineageWrongRarity")
	end
	if not inHub(player) then
		return Text.get("Identity.LineageHubOnly")
	end
	if IdentityRules.ownsLineage(identity, lineageId) then
		return Text.get("Identity.YouAlreadyHaveThat")
	end
	if IdentityRules.pending(identity) then
		return Text.get("Identity.ChooseWhatYourPending")
	end
	return nil
end

-- Inside the purchase claim (does not yield): adds the chosen lineage to the
-- Essence Archive (a pending claim when full). The claim's commit saves it.
function IdentityService:GrantLineage(player: Player, lineageId: string, rarity: string?): boolean
	if IdentityService:CanGrantLineage(player, lineageId, rarity) then
		return false
	end
	local data = DataService:GetData(player)
	local result = IdentityRules.addLineage(data.Identity, lineageId, capacityOf(data))
	if result ~= "archived" and result ~= "pending" then
		return false
	end
	local name = Lineages.ById[lineageId].displayName
	task.defer(function()
		Notify:FireClient(
			player,
			if result == "archived"
				then Text.format(
					"Identity.JoinsYourEssenceArchive",
					{ how = Text.get("Identity.HowPurchase"), name = name }
				)
				else Text.format(
					"Identity.IsWaitingYourArchive",
					{ how = Text.get("Identity.HowPurchase"), name = name }
				),
			"good"
		)
	end)
	return true
end

-- Earned lineage tickets (A07): once per key (receipt "ticket:<key>").
function IdentityService:GrantTicket(player: Player, key: string, why: string): boolean
	local outcome = ReceiptService:Claim(player, `ticket:{key}`, "Reward", function(d: any)
		d.Identity.Tickets += 1
	end)
	if outcome == "committed" then
		Notify:FireClient(player, Text.format("Identity.N1LineageTicket", { why = why }), "good")
		IdentityService:SendSnapshot(player)
		return true
	end
	return false
end

-- Weekly contracts give at most IdentityConfig.TicketsPerWeek tickets a week.
function IdentityService:GrantWeeklyTicket(player: Player): boolean
	local week = math.floor(os.time() / (7 * 86400))
	local data = DataService:GetData(player)
	for n = 1, IdentityConfig.TicketsPerWeek do
		local key = `w{week}:{n}`
		if data and not data.Receipts[`ticket:{key}`] then
			return IdentityService:GrantTicket(player, key, "weekly contract")
		end
	end
	return false
end

local function onUnlockPath(player: Player, pathId: unknown)
	if typeof(pathId) ~= "string" or not canRequest(player) or not enabled() or not inHub(player) then
		return
	end
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not identity or not Paths.ById[pathId :: string] then
		return
	end
	if not identity.PathChosen then
		Notify:FireClient(player, Text.get("Identity.ChooseYourFirstPath"), "bad")
		return
	end
	if IdentityRules.ownsPath(identity, pathId :: string) then
		Notify:FireClient(player, Text.get("Identity.YouAlreadyKnowThat"), "bad")
		return
	end
	local ok, failure = InventoryService:Transact(player, {
		reason = `PathUnlock:{pathId}`,
		spendGold = IdentityConfig.PathGoldCost,
	})
	if not ok then
		Notify:FireClient(
			player,
			if failure == "not enough gold"
				then Text.format("Identity.NotEnoughGold", { PathGoldCost = IdentityConfig.PathGoldCost })
				else Text.get("Identity.UnlockFailed"),
			"bad"
		)
		return
	end
	IdentityRules.unlockPath(identity, pathId :: string)
	Notify:FireClient(player, Text.format("Identity.PathOfTheUnlocked", { pathId = pathId }), "good")
	refresh(player, identity)
end

local function onRoll(player: Player, paid: unknown)
	if typeof(paid) ~= "boolean" or not canRequest(player) or not enabled() or not inHub(player) then
		return
	end
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not identity or not revealed[player] then
		return
	end
	if IdentityRules.pending(identity) then
		Notify:FireClient(player, Text.get("Identity.ChooseWhatYourPending"), "bad")
		return
	end
	local balances = data.Entitlements.Balances
	if paid then
		if (balances.LineageRolls or 0) <= 0 then
			Notify:FireClient(player, Text.get("Identity.NoPaidLineageRolls"), "bad")
			return
		end
	elseif identity.Tickets <= 0 then
		Notify:FireClient(player, Text.get("Identity.NoLineageTicketsWeekly"), "bad")
		return
	end
	-- the roll and the spent ticket are one change, saved before it's shown
	local lineageId = IdentityRules.rollLineage(IdentityService.Random, paid :: boolean)
	if IdentityRules.ownsLineage(identity, lineageId) then
		-- a duplicate costs nothing (the ticket is kept)
		Notify:FireClient(
			player,
			Text.format("Identity.YouRolledWhichYou", { value = Lineages.ById[lineageId].displayName }),
			"info"
		)
		return
	end
	if paid then
		balances.LineageRolls -= 1
	else
		identity.Tickets -= 1
	end
	obtain(player, data, lineageId, if paid then "Lineage roll" else "Ticket roll")
	IdentityService:SendSnapshot(player)
end

local function onRedeem(player: Player, lineageId: unknown)
	if typeof(lineageId) ~= "string" or not canRequest(player) or not enabled() or not inHub(player) then
		return
	end
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	local cost = IdentityRules.shardCost(lineageId :: string)
	if not identity or not cost or not revealed[player] then
		return
	end
	if IdentityRules.ownsLineage(identity, lineageId :: string) then
		Notify:FireClient(player, Text.get("Identity.YouAlreadyHaveThat"), "bad")
		return
	end
	if IdentityRules.pending(identity) then
		Notify:FireClient(player, Text.get("Identity.ChooseWhatYourPending"), "bad")
		return
	end
	if not PurchaseService:SpendShards(player, cost) then
		Notify:FireClient(player, Text.format("Identity.NotEnoughAetherShards", { cost = cost }), "bad")
		return
	end
	obtain(player, data, lineageId :: string, "Shard redemption")
	IdentityService:SendSnapshot(player)
end

local function onResolve(player: Player, index: unknown)
	if typeof(index) ~= "number" or index ~= index or index % 1 ~= 0 or not canRequest(player) then
		return
	end
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not identity or not enabled() or not inHub(player) then
		return
	end
	if IdentityRules.resolvePending(identity, index :: number) then
		if checkSecondary(player, data) then -- 0.47 G-dual: the replaced slot held it
			fireChanged(player)
		end
		Notify:FireClient(
			player,
			if index == 0 then Text.get("Identity.PendingLineageDiscarded") else Text.get("Identity.ArchiveUpdated"),
			"info"
		)
		IdentityService:SendSnapshot(player)
	end
end

-- M5.B2: why this switch can't happen (nil = it can). `args` = { lineage =
-- archive index } or { path = pathId }. Used by PurchaseService before the mock fee.
function IdentityService:CanSwitch(player: Player, args: any): string?
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not identity or not enabled() or not revealed[player] then
		return "identities are off"
	end
	if not inHub(player) then
		return "switch in the Tavern or at home"
	end
	if type(args) ~= "table" then
		return "choose a lineage or Path"
	end
	if type(args.lineage) == "number" then
		local entry = identity.Archive[args.lineage]
		if not entry or entry.Pending then
			return "that archive slot is empty"
		end
		return nil
	elseif type(args.path) == "string" then
		if identity.Path == args.path then
			return "that Path is already active"
		end
		if identity.Paths[args.path] == nil then
			return "unlock that Path first"
		end
		return nil
	end
	return "choose a lineage or Path"
end

function IdentityService:Switch(player: Player, args: any): boolean
	if IdentityService:CanSwitch(player, args) then
		return false
	end
	local identity = DataService:GetData(player).Identity
	local ok = if type(args.lineage) == "number"
		then IdentityRules.switchLineage(identity, args.lineage)
		else IdentityRules.switchPath(identity, args.path)
	if ok then
		refresh(player, identity)
	end
	return ok
end

-- M5.B2 for gold: the same checks, SwitchGoldCost spent in one transaction.
local function onSwitch(player: Player, args: unknown)
	if typeof(args) ~= "table" or not canRequest(player) then
		return
	end
	local raw = args :: any
	local clean: any = nil
	if typeof(raw.path) == "string" and #raw.path <= 40 then
		clean = { path = raw.path }
	elseif typeof(raw.lineage) == "number" and raw.lineage == raw.lineage and raw.lineage % 1 == 0 then
		clean = { lineage = raw.lineage }
	end
	local why = if clean then IdentityService:CanSwitch(player, clean) else "choose a lineage or Path"
	if why then
		Notify:FireClient(player, Text.format("Identity.CantSwitch", { why = why }), "bad")
		return
	end
	local ok, failure = InventoryService:Transact(player, {
		reason = "IdentitySwitch",
		spendGold = IdentityConfig.SwitchGoldCost,
	})
	if not ok then
		Notify:FireClient(
			player,
			if failure == "not enough gold"
				then Text.format("Identity.NotEnoughGold2", { SwitchGoldCost = IdentityConfig.SwitchGoldCost })
				else Text.get("Identity.SwitchFailed"),
			"bad"
		)
		return
	end
	IdentityService:Switch(player, clean)
	Notify:FireClient(player, Text.get("Identity.IdentitySwitched"), "good")
end

-- MON.4 / M5.B1 mock Robux Path unlocks: a chosen one, or uniform over the
-- Paths not owned (odds 1/#unowned are shown before buying).
function IdentityService:CanUnlockPaid(player: Player, pathId: string?): string?
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not identity or not enabled() or not identity.PathChosen then
		return "choose your first Path first"
	end
	if pathId then
		if not Paths.ById[pathId] then
			return "unknown Path"
		end
		if IdentityRules.ownsPath(identity, pathId) then
			return "you already know that Path"
		end
	elseif #IdentityRules.unownedPaths(identity) == 0 then
		return "you know every Path"
	end
	return nil
end

function IdentityService:GrantPath(player: Player, pathId: string?): string?
	if IdentityService:CanUnlockPaid(player, pathId) then
		return nil
	end
	local identity = DataService:GetData(player).Identity
	local chosen = pathId
	if not chosen then
		local pool = IdentityRules.unownedPaths(identity)
		chosen = pool[IdentityService.Random:NextInteger(1, #pool)]
	end
	IdentityRules.unlockPath(identity, chosen :: string)
	Notify:FireClient(player, Text.format("Identity.PathOfTheUnlocked2", { chosen = chosen }), "good")
	refresh(player, identity)
	return chosen
end

-- M5.B4: Path mastery from matching-school action XP (Util/ActionXp.pathMatches),
-- capped at 2000 per rolling hour. Police runs and unchosen Paths gain nothing.
function IdentityService:AddPathXP(player: Player, amount: number, event: string, cast: any, now: number): number
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not enabled() or not identity or not identity.PathChosen or RaidService:IsPolice(player) then
		return 0
	end
	local path = Paths.ById[identity.Path]
	if not path or not ActionXp.pathMatches(path, event, cast, now) then
		return 0
	end
	local log = masteryLogs[player] or {}
	masteryLogs[player] = log
	local granted = ActionXp.take(log, now, amount, ActionXp.PathHourCap, 3600)
	if granted <= 0 then
		return 0
	end
	local before = IdentityService.levelOf(identity.PathXP)
	identity.PathXP += granted
	local after = IdentityService.levelOf(identity.PathXP)
	if after ~= before and revealed[player] then
		replicate(player, identity)
		fireChanged(player)
		if enabled047() then
			evaluateSoon(player) -- a journey's mastery step
		end
		if ActionXp.PathMilestones[after] then
			Notify:FireClient(
				player,
				Text.format("Identity.MasteryMilestoneReached", { Path = identity.Path, after = after }),
				"good"
			)
		end
	end
	return granted
end

---------------------------------------------------------------------------
-- 0.47 G01: lineage evolution and Path journeys (Identity047 flag)
---------------------------------------------------------------------------

-- The evolution preview the client shows (nil when off / nothing to show).
function IdentityService.EvolutionView(player: Player, data: any): any?
	if not enabled047() or not revealed[player] then
		return nil
	end
	return LineageEvolution.preview(data.Identity, rankOf(data), data.Receipts)
end

local function stepName(step: PathJourneys.Step): string?
	if step.kind == "research" and step.target then
		local research = (Research047 :: any).ById[step.target]
		return research and research.displayName
	elseif step.kind == "quest" and step.target then
		local quest = (Quests047 :: any).ById[step.target]
		return quest and quest.title
	end
	return nil
end

-- Every Path journey with its steps (done or not) and whether it's paid.
function IdentityService.JourneyView(data: any): { any }?
	if not enabled047() then
		return nil
	end
	local list = {}
	for _, journey in PathJourneys.List do
		local steps = {}
		for _, step in journey.steps do
			table.insert(steps, {
				kind = step.kind,
				level = step.level,
				name = stepName(step),
				done = PathJourneys.stepDone(data, journey, step),
			})
		end
		table.insert(list, {
			path = journey.path,
			title = journey.title,
			steps = steps,
			paid = PathJourneys.paid(data, journey),
		})
	end
	return list
end

-- Pays every completed Path journey's title once (exposed for tests).
-- Returns how many payments committed now.
function IdentityService:EvaluateJourneys(player: Player): number
	local data = DataService:GetData(player)
	if not enabled047() or not UnlockService or not data or not data.Identity or type(data.Unlocks) ~= "table" then
		return 0
	end
	local paid = 0
	for _, journey in PathJourneys.due(data) do
		local outcome = ReceiptService:Claim(
			player,
			PathJourneys.receipt(journey),
			Identity047.Journeys.ReceiptKind,
			function()
				UnlockService:Grant(player, `Cosmetic_{journey.title}`)
				UnlockService:Grant(player, PathJourneys.marker(journey))
			end
		)
		if outcome == "committed" then
			paid += 1
			local def = Cosmetics[journey.title]
			Notify:FireClient(
				player,
				Text.format("Identity047.JourneyDone", {
					path = journey.path,
					title = if def then def.displayName else journey.title,
				}),
				"good"
			)
		end
	end
	return paid
end

local EVOLVE_REFUSALS: { [string]: string } = {
	top = "Identity047.EvolveTop",
	stale = "Identity047.EvolveStale",
	rank = "Identity047.EvolveRank",
	pending = "Identity047.EvolvePending",
	used = "Identity047.EvolveUsed",
}

-- RequestLineageEvolve(targetId): types -> rate limit -> flag/hub/loaded ->
-- ceremony site (0.47 H OB-G-63: at the Tavern School Archive) -> rules.
local function onEvolve(player: Player, targetId: unknown)
	if typeof(targetId) ~= "string" or #(targetId :: string) > 40 or not canRequest(player) then
		return
	end
	if not enabled047() or not inHub(player) or not revealed[player] then
		return
	end
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not identity then
		return
	end
	local ceremony = Identity047.Evolution.Ceremony
	local site: BasePart? = nil
	if
		not LineageEvolution.atCeremony(PlaceInfo.kind(), function(stationType: string): boolean
			site = StationReach.nearest(player, stationType, ceremony.Reach)
			return site ~= nil
		end)
	then
		Notify:FireClient(player, Text.get("Identity047.EvolveCeremony"), "info")
		IdentityService:SendSnapshot(player)
		return
	end
	local preview = LineageEvolution.preview(identity, rankOf(data), data.Receipts)
	local why = LineageEvolution.blocked(preview, targetId :: string)
	if why or not preview or not preview.target then
		local target = preview and preview.target
		Notify:FireClient(
			player,
			Text.format(EVOLVE_REFUSALS[why or "top"], {
				name = if target then Lineages.ById[target].displayName else "",
				rank = preview and preview.needRank or 0,
			}),
			"bad"
		)
		IdentityService:SendSnapshot(player)
		return
	end
	local target = preview.target :: string
	local from = identity.Lineage
	local result = "invalid"
	-- the free activation / the evolution and its receipt are one change; a
	-- pending claim (full archive) or the re-grant of a discarded form takes no
	-- receipt, so the free activation stays available for later
	local key = LineageEvolution.receipt(target)
	local outcome = "duplicate"
	if not data.Receipts[key] then
		outcome = ReceiptService:Claim(player, key, Identity047.Evolution.ReceiptKind, function(d: any)
			result = LineageEvolution.apply(d.Identity, target, capacityOf(d))
			if result ~= "activated" and result ~= "evolved" then
				error(result)
			end
		end)
	end
	-- a rolled-back claim restores the save from its snapshot: use the live table
	identity = data.Identity
	if outcome ~= "committed" then
		result = LineageEvolution.apply(identity, target, capacityOf(data))
	end
	if result == "invalid" or result == "blocked" then
		Notify:FireClient(
			player,
			if result == "blocked"
				then Text.get("Identity.ChooseWhatYourPending")
				else Text.get("Identity047.EvolveFailed"),
			"bad"
		)
		return
	end
	-- saved before it is announced (the same rule as every obtained lineage)
	local saved = DataService:SaveAndWait(player, IdentityService.SaveTimeout, function(savedData)
		return savedData.Identity ~= nil and IdentityRules.ownsLineage(savedData.Identity, target)
	end)
	if not saved and not RunService:IsStudio() then
		warn(`[IdentityService] evolution for {player.UserId} not confirmed saved; shown after the next save`)
	end
	local lineage = Lineages.ById[target]
	-- 0.47 H (OB-G-63): the ceremony cue at the School Archive, seen by everyone
	-- in the hub (greybox ring in the new form's rarity colour, FA-0.47-08)
	if result ~= "pending" and site then
		Net.get("EvolutionCeremony"):FireAllClients({
			userId = player.UserId,
			lineage = target,
			rarity = lineage.rarity,
			color = (Rarity.Colors :: any)[lineage.rarity],
			at = (site :: BasePart).Position,
			seconds = ceremony.CueSeconds,
		})
	end
	Notify:FireClient(
		player,
		Text.format(
			if result == "pending"
				then "Identity047.EvolvedPending"
				elseif result == "activated" then "Identity047.Activated"
				else "Identity047.Evolved",
			{ name = lineage.displayName, rarity = lineage.rarity, from = Lineages.ById[from].displayName }
		),
		if result == "pending" then "info" else "good"
	)
	refresh(player, identity)
end

---------------------------------------------------------------------------
-- 0.47 G-dual: the dual-identity secondary (DualLineage047 flag)
---------------------------------------------------------------------------

-- The picker, the combination preview and the power effect (nil when off).
function IdentityService.DualView(player: Player, data: any): any?
	if not enabledDual() or not revealed[player] then
		return nil
	end
	local identity = data.Identity
	local rank = rankOf(data)
	local early = earlyAccess(data)
	local primary = if identity.Lineage ~= "" then identity.Lineage else nil
	local path = if identity.Path ~= "" then identity.Path else nil
	local level = IdentityService.levelOf(identity.PathXP)
	local secondary = activeSecondary(data)
	return {
		secondary = secondary,
		rank = rank,
		needRank = Identity047.Dual.UnlockRank,
		earlyAccess = early,
		eligible = DualLineage.eligible(rank, early),
		coefficient = Identity047.Dual.Coefficient,
		candidates = DualLineage.candidates(identity, rank, early),
		preview = if secondary then DualLineage.preview(primary, secondary, path, level) else nil,
		-- OB-G-65: the factor the secondary multiplies the identity score by
		powerFactor = EffectivePower.dualFactor(primary, secondary),
	}
end

-- founder A3 (MOCK): why the early-access entitlement can't be bought now
-- (nil = it can). PurchaseService asks before the mock fee.
function IdentityService:CanBuyEarlyAccess(player: Player): string?
	local data = DataService:GetData(player)
	if not data or not data.Identity or not enabledDual() then
		return Text.get("Identity047.EarlyAccessOff")
	end
	if earlyAccess(data) then
		return Text.get("Identity047.EarlyAccessOwned")
	end
	if DualLineage.unlocked(rankOf(data)) then
		return Text.format("Identity047.EarlyAccessFree", { rank = Identity047.Dual.UnlockRank })
	end
	return nil
end

local SET_REFUSALS: { [string]: string } = {
	unknown = "Identity047.SecondaryUnowned",
	unowned = "Identity047.SecondaryUnowned",
	pending = "Identity047.SecondaryPending",
	same = "Identity047.SecondarySame",
	family = "Identity047.SecondaryFamily",
	rank = "Identity047.SecondaryRank",
}

-- RequestSetSecondary(archiveIndex): types -> range -> rate limit -> state -> rules.
-- nil or 0 clears the secondary.
local function onSetSecondary(player: Player, index: unknown)
	if index ~= nil and (typeof(index) ~= "number" or index ~= index or (index :: number) % 1 ~= 0) then
		return
	end
	local slot = if index == nil then 0 else index :: number
	if slot < 0 or slot > 64 or not canRequest(player) then
		return
	end
	if not enabledDual() or not revealed[player] then
		return
	end
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not identity then
		return
	end
	-- deployment lock: the hub only, never in a run or while travelling
	if not inHub(player) or (TravelService and TravelService:IsTraveling(player)) then
		Notify:FireClient(player, Text.get("Identity047.SecondaryHub"), "bad")
		return
	end
	if slot == 0 then
		if type(identity.Secondary) == "string" and identity.Secondary ~= "" then
			local lineage = Lineages.ById[identity.Secondary]
			identity.Secondary = ""
			Notify:FireClient(
				player,
				Text.format("Identity047.SecondaryRemoved", { name = if lineage then lineage.displayName else "?" }),
				"info"
			)
			refresh(player, identity)
		end
		return
	end
	local entry = identity.Archive[slot]
	local why: string? = if not entry
		then "unowned"
		elseif entry.Pending then "pending"
		else DualLineage.problem(identity, entry.Lineage, rankOf(data), earlyAccess(data))
	if why or not entry then
		Notify:FireClient(
			player,
			Text.format(SET_REFUSALS[why or "unowned"], {
				name = if entry and Lineages.ById[entry.Lineage] then Lineages.ById[entry.Lineage].displayName else "?",
				rank = Identity047.Dual.UnlockRank,
			}),
			"bad"
		)
		IdentityService:SendSnapshot(player)
		return
	end
	if identity.Secondary == entry.Lineage then
		IdentityService:SendSnapshot(player)
		return
	end
	identity.Secondary = entry.Lineage
	local lineage = Lineages.ById[entry.Lineage]
	Notify:FireClient(
		player,
		Text.format("Identity047.SecondarySet", {
			name = lineage.displayName,
			pct = math.floor(Identity047.Dual.Coefficient * 100 + 0.5),
		}),
		"good"
	)
	refresh(player, identity)
end

function IdentityService:Start()
	Net.get("RequestChoosePath").OnServerEvent:Connect(onChoosePath)
	Net.get("RequestIdentity").OnServerEvent:Connect(function(player: Player)
		if canRequest(player) then
			if enabled047() then
				IdentityService:EvaluateJourneys(player)
			end
			IdentityService:SendSnapshot(player)
		end
	end)
	Net.get("RequestUnlockPath").OnServerEvent:Connect(onUnlockPath)
	Net.get("RequestLineageRoll").OnServerEvent:Connect(onRoll)
	Net.get("RequestRedeemLineage").OnServerEvent:Connect(onRedeem)
	Net.get("RequestArchiveResolve").OnServerEvent:Connect(onResolve)
	Net.get("RequestIdentitySwitch").OnServerEvent:Connect(onSwitch)
	-- 0.47 G01: evolution and Path journeys (flag read at boot like other 0.47 lanes)
	if enabled047() then
		Net.get("RequestLineageEvolve").OnServerEvent:Connect(onEvolve)
		DataService:OnLoaded(function(player: Player)
			evaluateSoon(player)
		end)
		if ProgressionService then
			ProgressionService:OnGrimoireChanged(evaluateSoon) -- Field Notes, Oath catalogued
		end
		RaidService:OnRunEnded(function(player: Player)
			evaluateSoon(player) -- quest steps committed by the run's settlement
		end)
	end
	-- 0.47 G-dual: the secondary lineage (flag read at boot like the 0.47 lanes)
	if enabledDual() then
		Net.get("RequestSetSecondary").OnServerEvent:Connect(onSetSecondary)
	end
	-- A07: weekly contracts earn at most two lineage tickets a week
	if ContractService then
		ContractService:OnCompleted(function(player: Player, category: string)
			if category == "Weekly" and enabled() then
				IdentityService:GrantWeeklyTicket(player)
			end
		end)
	end
	DataService:OnLoaded(onLoaded)
	Players.PlayerRemoving:Connect(function(player)
		revealed[player] = nil
		masteryLogs[player] = nil
	end)
end

return IdentityService
