--!strict
-- 0.48 WP07 Recovery and pacing (docs/audits/0.48/RECOVERY.md; Bible §21 /
-- §22 / §28). Flag Recovery048 (Release off = exactly the 0.47 behaviour).
-- Owner of the optional `Experience.Recovery = { Last = Recap }` (lazily
-- created, SaveGuard.RECORDS entry, no version bump: contract C-SAVE).
-- Grants nothing and owns no item, gold or progress.
--
--   * Outcome recap (PX05-01..10, PX01-29): a required settlement step
--     ("Recovery", started after SigilService so a Restoration Sigil's
--     give-back is already done) projects the AUTHORITATIVE settlement record
--     (RaidService summaryOf(record)) into Experience.Recovery.Last: recorded
--     outcome + reason class, recorded cause only, actually lost (not owned
--     after every give-back), given back, kept, gold. It never fails the
--     settlement (pcall) and is written once per run id. The XP split is
--     attached by DebriefService before the trip home. The read model
--     (Shared/Util/RecoveryRules.view) adds the current retained facts and the
--     voluntary choices; it never names a store, offer or purchase.
--   * Readiness preview (PX05-12, 21..30): the owner's admission verdict
--     (QueueService:Admission) plus the real rules (Server/Util/Readiness048).
--   * Read-only timers (PX05-42/43/47): own jobs, research, study, garden,
--     claim and reentry cooldowns; in a map, this server's resting bosses.
--   * Recovery-kit claim with an acknowledgement (PX05-53): the existing
--     InventoryService:ClaimFree rules (bound kit, empty slots, cooldown);
--     this service adds no grant path, so recovery can't be farmed (PX05-18).
--   * Guide (wave 1 contract C-GUIDE): the "Recovery.Practice" row through
--     AdventureGuideService:RegisterSource after repeated losses (PX05-14).
--   * Friction hook (PX05-60): :OnFriction(fn(player, kind, category)) for
--     the WP12 analytics lane; this lane sends no analytics itself.
--
-- RequestRecovery(action, arg?, seq?): types -> range -> rate limit -> state
-- -> rules. Every path checks Recovery048 first.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Activities = require(Shared.Config.Activities)
local Config = require(Shared.Config.Recovery048)
local Maps = require(Shared.Config.Maps)
local Regions = require(Shared.Config.Regions)
local Spells = require(Shared.Config.Spells)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local RecoveryRules = require(Shared.Util.RecoveryRules)
local SchoolStudy = require(Shared.Util.SchoolStudy)
local GardenRules = require(Shared.Util.GardenRules)
local Util = script.Parent.Parent.Parent.Util
local Clock = require(Util.Clock)
local RateLimit = require(Util.RateLimit)
local Readiness = require(Util.Readiness048)

local RecoveryService = {}
-- Settlement steps run in Start order: after the Restoration Sigil step.
RecoveryService.StartAfter = { "SigilService" }
-- Map-only owners (nil elsewhere).
RecoveryService.OptionalDependencies = { "EncounterService", "StorageService" }

local DataService: any
local RaidService: any
local InventoryService: any
local ExpeditionService: any
local QueueService: any
local SchoolStudyService: any
local ProfessionService: any
local EncounterService: any
local AdventureGuideService: any
local StorageService: any

local RecoveryState = Net.get("RecoveryState")
local canRequest = RateLimit.new(Config.RequestSeconds)

-- uids of lost items that were bound free kit, per player, from
-- InventoryService:OnRunItemsLost in the same frame as the settlement.
local boundLost: { [Player]: { [string]: boolean } } = {}
local frictionCallbacks: { (Player, string, string) -> () } = {}

local ACTIONS = { View = true, Seen = true, Readiness = true, Status = true, Claim = true }

local function enabled(): boolean
	return FeatureFlags.isEnabled("Recovery048")
end

local function friction(player: Player, kind: string)
	local category = RecoveryRules.friction(kind)
	for _, callback in frictionCallbacks do
		task.spawn(callback, player, kind, category)
	end
end

local function recordOf(data: any): any?
	local experience = data and data.Experience
	if type(experience) ~= "table" then
		return nil
	end
	local record = experience.Recovery
	return if type(record) == "table" then record else nil
end

local function ctxOf(player: Player, data: any): RecoveryRules.Ctx
	local equipped = if InventoryService then InventoryService:GetEquipped(player) else nil
	local inbox = if type(data.Recovery) == "table" and type(data.Recovery.Inbox) == "table"
		then #data.Recovery.Inbox
		else 0
	local house = data.House
	return {
		place = PlaceInfo.kind(),
		pending = RaidService:HasPendingSettlement(player) == true,
		kitDue = not RaidService:IsInRun(player) and RecoveryRules.kitDue(equipped),
		inbox = inbox,
		lossStreak = if ExpeditionService then ExpeditionService:LossStreak(player, nil, os.time()) else 0,
		gold = if type(data.Gold) == "number" then data.Gold else nil,
		stash = if type(data.Stash) == "table" then #data.Stash else nil,
		level = if type(data.Level) == "number" then data.Level else nil,
		house = type(house) == "table" and type(house.Tier) == "number" and house.Tier > 0,
	}
end

-- Sends the last recap (unless already seen, or `force`).
local function push(player: Player, force: boolean)
	if not enabled() or player.Parent ~= Players then
		return
	end
	local data = DataService:GetData(player)
	local record = recordOf(data)
	local last = record and record.Last
	if type(last) ~= "table" or (last.Seen and not force) then
		return
	end
	RecoveryState:FireClient(player, { kind = "Recap", recap = RecoveryRules.view(last, ctxOf(player, data)) })
end

-- Pouch items an arrest confiscated (StorageService:OnConfiscated), held
-- until this run's recap is written (step order is not guaranteed).
local confiscated: { [Player]: { runId: string, items: { any } } } = {}

-- The settlement step body. Never yields, never errors out of the step.
local function writeRecap(player: Player, data: any, summary: any)
	local experience = data.Experience
	if type(experience) ~= "table" then
		return
	end
	local record = experience.Recovery
	if type(record) ~= "table" then
		record = {}
		experience.Recovery = record
	end
	if type(record.Last) == "table" and record.Last.Id == tostring(summary.runId) then
		return -- once per run id
	end
	local recap = RecoveryRules.recap(summary, RecoveryRules.ownedUids(data), boundLost[player])
	boundLost[player] = nil
	local taken = confiscated[player]
	confiscated[player] = nil
	if taken and taken.runId == recap.Id then
		RecoveryRules.addConfiscated(recap, taken.items, {})
	end
	record.Last = recap
	local why = recap.Why
	if RecoveryRules.isTechnical(why) or why == "Defeated" or why == "Arrested" or why == "LeftWhileRed" then
		friction(player, why)
	end
	task.defer(function()
		if RaidService:HasPendingSettlement(player) then
			friction(player, "SettlementPending")
		end
		push(player, false)
		if AdventureGuideService then
			AdventureGuideService:Invalidate(player, "Recovery")
		end
	end)
end

-- DebriefService: the run's XP split, attached to the saved recap (numbers
-- only) before the trip home. Ignored for another run id or with the flag off.
function RecoveryService:AttachDebrief(player: Player, runId: string?, xp: any)
	if not enabled() or type(xp) ~= "table" then
		return
	end
	local record = recordOf(DataService:GetData(player))
	local last = record and record.Last
	if type(last) ~= "table" or last.Id ~= tostring(runId) then
		return
	end
	local split: { [string]: number } = {}
	for _, key in { "action", "extraction", "discoveries", "discoveryXp" } do
		local value = xp[key]
		if type(value) == "number" and value == value then
			split[key] = value
		end
	end
	last.Xp = split
	push(player, false)
end

-- WP12 hook: fn(player, kind, category) for technical / rule / gameplay /
-- experience friction (Config/Recovery048.Friction). Fire-and-forget.
function RecoveryService:OnFriction(callback: (Player, string, string) -> ())
	table.insert(frictionCallbacks, callback)
end

local function readiness(player: Player, mapId: string): any?
	local map = Maps.ById[mapId]
	local data = DataService:GetData(player)
	if not map or not data or not QueueService then
		return nil
	end
	local text, kind = QueueService:Admission(player, mapId)
	local tiers: { number } = {}
	local member = if ExpeditionService then ExpeditionService:AdmissionMember(player) else nil
	if member then
		tiers = member.equippedTiers
	end
	local region = Regions.ByMapId[mapId]
	if text then
		friction(player, "AdmissionRefused")
	end
	return Readiness.build({
		mapId = mapId,
		region = region,
		verdictText = text,
		verdictKind = kind,
		equippedTiers = tiers,
		kitDue = RecoveryRules.kitDue(InventoryService and InventoryService:GetEquipped(player)),
		flags = {
			ExtractionRoutes = FeatureFlags.isEnabled("ExtractionRoutes"),
			Encounters = FeatureFlags.isEnabled("Encounters"),
		},
	})
end

local function status(player: Player, data: any): any
	local extra: { [string]: any } = {}
	local view = if SchoolStudyService then SchoolStudyService:View(player) else nil
	if view and view.active then
		local spell = (Spells :: any)[view.active.id]
		extra.study =
			{ remaining = SchoolStudy.remaining(view), name = if spell then spell.displayName else view.active.id }
	end
	if ProfessionService and FeatureFlags.isEnabled("Professions047") then
		local now = Clock.now()
		local planted, ready, soonest = 0, 0, nil :: number?
		for _, planting in ProfessionService:Garden(player) do
			planted += 1
			local left = GardenRules.remaining(planting, now)
			if left <= 0 then
				ready += 1
			elseif soonest == nil or left < soonest then
				soonest = left
			end
		end
		extra.garden = { planted = planted, ready = ready, soonest = soonest or 0 }
	end
	local inRun = RaidService:IsInRun(player)
	local wanted = player:GetAttribute("Wanted")
	return {
		waits = RecoveryRules.waits(data, os.time(), Clock.now(), extra),
		session = RecoveryRules.session(
			inRun,
			player:GetAttribute("RunState") :: string?,
			if type(wanted) == "number" then wanted else nil
		),
		bosses = if EncounterService and inRun then EncounterService:Availability() else nil,
		pending = RaidService:HasPendingSettlement(player) == true,
	}
end

local function onRequest(player: Player, action: unknown, arg: unknown, seq: unknown)
	if not enabled() then
		return
	end
	-- types -> range -> rate limit -> state -> rules (CLAUDE.md rule 5)
	if typeof(action) ~= "string" or not ACTIONS[action :: string] then
		return
	end
	if arg ~= nil and (typeof(arg) ~= "string" or #(arg :: string) > 32) then
		return
	end
	if seq ~= nil and (typeof(seq) ~= "number" or seq ~= seq or seq < 0 or seq > 1e9 or (seq :: number) % 1 ~= 0) then
		return
	end
	if not canRequest(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	if action == "View" then
		push(player, true)
	elseif action == "Seen" then
		local record = recordOf(data)
		if record and type(record.Last) == "table" then
			record.Last.Seen = true
		end
	elseif action == "Readiness" then
		local kind = PlaceInfo.kind()
		if (kind ~= "Tavern" and kind ~= "Neighborhood") or typeof(arg) ~= "string" then
			return
		end
		local model = readiness(player, arg :: string)
		if model then
			RecoveryState:FireClient(player, { kind = "Readiness", readiness = model })
		end
	elseif action == "Status" then
		RecoveryState:FireClient(player, { kind = "Status", status = status(player, data) })
	elseif action == "Claim" then
		-- only the recovery kit, only through the owner's own claim rules
		if arg ~= "StarterKit" or typeof(seq) ~= "number" then
			return
		end
		local ok, key = false, nil
		if InventoryService then
			ok, key = InventoryService:ClaimFree(player, "StarterKit")
		end
		if not ok then
			friction(player, "ClaimRejected")
		end
		RecoveryState:FireClient(player, { kind = "Ack", seq = seq, ok = ok, key = key or "Recovery.Ack.NotHere" })
		if ok then
			push(player, true)
		end
	end
end

local function practiceRow(): any
	return {
		key = "Recovery.Practice",
		category = "Recovery",
		tags = { "Combat" },
		source = "Tavern training corner (Util/TrainingDummy) + ExpeditionService:LossStreak",
		flags = { "Recovery048" },
		places = { "Tavern" },
		when = { { fact = "recoveryPractice", truthy = true } },
		at = { { place = "Tavern", kind = "Here", id = "TrainingCorner" } },
		duration = "Short",
		risk = "Safe",
		requires = { "Guide.Req.Free" },
		squad = "Solo",
		action = "Go",
		recovery = true,
		base = 12, -- [DEFAULT] (0.48 autonomous design) below the free kit (20)
	}
end

function RecoveryService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	InventoryService = registry.InventoryService
	ExpeditionService = registry.ExpeditionService
	QueueService = registry.QueueService
	SchoolStudyService = registry.SchoolStudyService
	ProfessionService = registry.ProfessionService
	EncounterService = registry.EncounterService
	AdventureGuideService = registry.AdventureGuideService
	StorageService = registry.StorageService
end

function RecoveryService:Start()
	Net.get("RequestRecovery").OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player)
		boundLost[player] = nil
		confiscated[player] = nil
	end)
	if not enabled() then
		return -- Release: no settlement step, no capture, no guide row
	end
	InventoryService:OnRunItemsLost(function(player: Player, lost: { any })
		local bound: { [string]: boolean } = {}
		for _, item in lost do
			if type(item) == "table" and item.bound and type(item.uid) == "string" then
				bound[item.uid] = true
			end
		end
		boundLost[player] = bound
	end)
	if StorageService then
		StorageService:OnConfiscated(function(player: Player, runId: string, items: { any })
			local data = DataService:GetData(player)
			local record = data and type(data.Experience) == "table" and data.Experience.Recovery
			local last = type(record) == "table" and record.Last
			if type(last) == "table" and last.Id == runId then
				RecoveryRules.addConfiscated(last, items, {})
				push(player, true)
			else
				confiscated[player] = { runId = runId, items = items }
			end
		end)
	end
	RaidService:OnSettle("Recovery", function(player: Player, data: any, summary: any)
		local ok, problem: any = pcall(writeRecap, player, data, summary)
		if not ok then
			warn(`[RecoveryService] recap for run {summary.runId} skipped: {problem}`)
		end
	end)
	DataService:OnLoaded(function(player: Player)
		local kind = PlaceInfo.kind()
		if kind == "Tavern" or kind == "Neighborhood" then
			task.defer(push, player, false) -- arrived home: the unseen recap
		end
	end)
	if AdventureGuideService then
		AdventureGuideService:RegisterSource("Recovery", {
			facts = function(player: Player)
				local streak = if ExpeditionService then ExpeditionService:LossStreak(player, nil, os.time()) else 0
				return { recoveryPractice = streak >= Activities.LossStreakRecovery and PlaceInfo.kind() == "Tavern" }
			end,
			rows = { practiceRow() },
		})
	end
end

return RecoveryService
