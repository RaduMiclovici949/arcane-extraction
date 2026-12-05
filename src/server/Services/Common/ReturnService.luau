--!strict
-- 0.48 WP11 Return and retention (PX07-41..59; Bible §27 / §28;
-- docs/audits/0.48/RETURN.md). Flag Return048 (Release off = inert: no
-- listener acts, the remote is refused, the saved record is never touched).
-- Owner of the save's `Experience.Return` (v34, C-OWN):
--   LastSeen = the last session end (os.time; also stamped at session start
--     as a crash-safe lower bound), RecapAt = when the last recap was shown,
--   Notes = { [noteId] = true } (optional, lazily created; SaveGuard.RECORDS):
--     Config/UpdateNotes048 entries already shown, so a note never repeats.
--
-- The recap is a read-only projection (C-PROJ) of the real owners' facts on
-- load, built by Shared/Util/ReturnRules: pending claims first (RaidService
-- settlement, InventoryService recovery inbox, ProgressExtrasService login
-- gift, TutorialService keepsake), then the restored goal (the Adventure
-- Guide's own read model), finished work (Crafting / Research / Garden /
-- Study / Business records via Util/GuideSources and the owners' pure
-- rules), status (Recovery's readiness rules, rested pool, contracts), the
-- relevant update notes, an optional controls refresher (the WP01 lesson
-- replay) and veteran ways to play. It grants nothing and re-grants nothing:
-- every claim button calls the OWNER's own remote, which still decides.
--
-- Shown only in the hubs, after at least Config/Return048.MinAbsence away,
-- adapted to the absence tier and the Settings pref ReturnRecap
-- (Full / Brief / Off). The client card is non-modal and hidden during the
-- prologue / tutorial; dismissing it costs nothing (PX07-50).
--
-- RequestRecap(action): types -> range (ReturnRules.request) -> RateLimit
-- -> flag -> loaded -> hub -> rules.
--   Open      re-send the recap (on demand, this session)
--   Dismiss   close it (RecapAt stamped)
--   Keepsake  ED-0.48-05 opt-in catch-up: TutorialService:ClaimKeepsake
--             (same receipt as the opening: one bell per profile, ever)
-- The keepsake is also offered among the Adventure Guide alternatives
-- (AdventureGuideService:RegisterSource "Return", row Return.Keepsake).
-- 0.48 WP12: :OnRecap(fn(player, event, info)) for the analytics lane:
-- "Shown" (a non-empty recap was sent), "Dismissed", "Claimed" (the owner
-- committed the keepsake claim); info = { tier } (absence tier only, no
-- dates). Fire-and-forget (task.spawn).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Return048)
local Maps = require(Shared.Config.Maps)
local Progression03 = require(Shared.Config.Progression03)
local Regions = require(Shared.Config.Regions)
local UpdateNotes = require(Shared.Config.UpdateNotes048)
local BusinessRules = require(Shared.Util.BusinessRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local HouseBonuses = require(Shared.Util.HouseBonuses)
local Net = require(Shared.Net)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local RecoveryRules = require(Shared.Util.RecoveryRules)
local Relocation = require(Shared.Util.Relocation)
local ReturnRules = require(Shared.Util.ReturnRules)
local Text = require(Shared.Util.Text)
local Util = script.Parent.Parent.Parent.Util
local Clock = require(Util.Clock)
local GuideSources = require(Util.GuideSources)
local ProgressRules = require(Util.ProgressRules)
local RateLimit = require(Util.RateLimit)
local Readiness = require(Util.Readiness048)

local ReturnService = {}

-- [DEFAULT] (0.48 autonomous design) seconds after load before the recap is
-- built, so the owners' own load hooks (rested pool, tutorial) have run.
ReturnService.LoadDelay = 2

-- The owners GuideSources reads (all Common), plus this service's own reads.
local OWNERS = {
	"RaidService",
	"TutorialService",
	"SpellbookService",
	"InventoryService",
	"ExpeditionService",
	"QueueService",
	"HubBountyService",
	"QuestService",
	"SchoolStudyService",
	"ProfessionService",
	"SquadService",
}

local owners: { [string]: any } = {}
local DataService: any
local SettingsService: any
local AdventureGuideService: any

local RequestRecap = Net.get("RequestRecap")
local Snapshot = Net.get("RecapSnapshot")
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(Config.RequestSeconds)

-- per session (never saved): the absence measured at load, whether the
-- profile played before, the guide primary saved before this session's
-- evaluation, and the update notes shown this session (so Open repeats them)
type Session = { absence: number?, priorPlay: boolean, prev: string, shown: { [string]: boolean } }
local sessions: { [Player]: Session } = {}
local recapCallbacks: { (Player, string, { [string]: any }) -> () } = {}

local function recapEvent(player: Player, event: string)
	local session = sessions[player]
	local tier = if session then ReturnRules.tier(session.absence, session.priorPlay) else nil
	for _, callback in recapCallbacks do
		task.spawn(callback, player, event, { tier = tier })
	end
end

local function enabled(): boolean
	return FeatureFlags.isEnabled("Return048")
end

local function isOn(flag: string): boolean
	return FeatureFlags.isEnabled(flag)
end

local function isHub(): boolean
	local kind = PlaceInfo.kind()
	return kind == "Tavern" or kind == "Neighborhood"
end

-- The saved record, created lazily (a pre-v34 shape never reaches here: v34).
local function recordOf(data: any): any
	if type(data.Experience) ~= "table" then
		data.Experience = {}
	end
	local record = data.Experience.Return
	if type(record) ~= "table" then
		record = { LastSeen = 0, RecapAt = 0 }
		data.Experience.Return = record
	end
	if type(record.LastSeen) ~= "number" or record.LastSeen ~= record.LastSeen then
		record.LastSeen = 0
	end
	if type(record.RecapAt) ~= "number" or record.RecapAt ~= record.RecapAt then
		record.RecapAt = 0
	end
	return record
end

local function markNotes(record: any, ids: { string })
	if #ids == 0 then
		return
	end
	if type(record.Notes) ~= "table" then
		record.Notes = {}
	end
	for _, id in ids do
		record.Notes[id] = true
	end
end

---------------------------------------------------------------------------
-- Facts (read from the owners; nothing copied, nothing written)
---------------------------------------------------------------------------

local function prefOf(player: Player): string
	if not SettingsService then
		return "Full"
	end
	local ok, prefs = pcall(SettingsService.Get, SettingsService, player)
	local value = ok and type(prefs) == "table" and prefs.ReturnRecap
	return if value == "Brief" or value == "Off" then value else "Full"
end

-- PX07-47: Recovery's readiness rules for the highest region the owner admits.
local function readinessOf(player: Player): { key: string, args: { [string]: any }? }?
	local queue, expedition, inventory = owners.QueueService, owners.ExpeditionService, owners.InventoryService
	if not queue or not expedition then
		return nil
	end
	local target: string? = nil
	for _, mapId in Maps.Order do
		local text = queue:Admission(player, mapId)
		if text == nil and Regions.ByMapId[mapId] then
			target = mapId
		end
	end
	if not target then
		return nil
	end
	local member = expedition:AdmissionMember(player)
	local model = Readiness.build({
		mapId = target,
		region = Regions.ByMapId[target],
		verdictText = nil,
		verdictKind = nil,
		equippedTiers = if member then member.equippedTiers else {},
		kitDue = RecoveryRules.kitDue(inventory and inventory:GetEquipped(player)),
		flags = {},
	})
	return ReturnRules.readiness(model)
end

-- Gold waiting in the business till (BusinessService's own pure rules).
local function businessOf(data: any): { gold: number, full: boolean }?
	local state = data.Businesses
	local house = data.House
	if type(state) ~= "table" or type(state.Owned) ~= "table" or type(house) ~= "table" then
		return nil
	end
	if type(house.Tier) ~= "number" or house.Tier <= 0 then
		return nil
	end
	local ok, gold, full = pcall(function()
		local tier = Relocation.current(data).tier
		local capHours = HouseBonuses.productionCapHours(house.Buildings)
		return BusinessRules.pending(state, Clock.now(), tier, capHours)
	end)
	if not ok or type(gold) ~= "number" then
		return nil
	end
	return { gold = gold, full = full == true }
end

local function loginOf(data: any): { day: number, gold: number }?
	if not isOn("ProgressExtras") then
		return nil
	end
	local extras = data.Extras
	local login = type(extras) == "table" and extras.Login
	if type(login) ~= "table" or type(login.LastDay) ~= "number" or type(login.Cycle) ~= "number" then
		return nil
	end
	local gold, _, index = ProgressRules.login(login.LastDay, login.Cycle, os.time())
	return if gold then { day = index, gold = gold } else nil
end

local function restedOf(data: any): number?
	if not isOn("ProgressExtras") then
		return nil
	end
	local extras = data.Extras
	local rested = type(extras) == "table" and extras.Rested
	local pool = type(rested) == "table" and rested.Pool
	if type(pool) ~= "number" or pool ~= pool or pool <= 0 then
		return nil
	end
	return math.ceil(pool / 60)
end

local function goalOf(player: Player, session: Session): ReturnRules.Entry?
	if not AdventureGuideService or not isOn("Guide048") then
		return nil
	end
	local ok, snapshot = pcall(AdventureGuideService.Snapshot, AdventureGuideService, player)
	if not ok or type(snapshot) ~= "table" then
		return nil
	end
	local ambitions = snapshot.ambitions
	local ambition = if type(ambitions) == "table" then ambitions[1] else nil
	return ReturnRules.goal(ambition, session.prev, snapshot)
end

local function keepsakeOf(player: Player): boolean
	local tutorial = owners.TutorialService
	return tutorial ~= nil and tutorial:KeepsakeEligible(player) == true
end

local function factsOf(player: Player, data: any, session: Session): ReturnRules.Facts
	local f = GuideSources.collect(player, data, owners)
	local crafts: { string } = {}
	for key, value in f do
		local facility = string.match(key, "^craftReady%.(.+)$")
		if facility and value == true then
			table.insert(crafts, facility)
		end
	end
	table.sort(crafts)
	local record = recordOf(data)
	local seen: { [string]: any } = {}
	for id in (if type(record.Notes) == "table" then record.Notes else {}) :: { [string]: any } do
		if not session.shown[id] then
			seen[id] = true
		end
	end
	local recovery = type(data.Experience) == "table" and data.Experience.Recovery
	return {
		absence = session.absence,
		priorPlay = session.priorPlay,
		pref = prefOf(player),
		settlementPending = f["status.Settlement"] == true,
		inbox = tonumber(f.recoveryInbox) or 0,
		login = loginOf(data),
		keepsake = keepsakeOf(player),
		goal = goalOf(player, session),
		crafts = crafts,
		research = f.researchReady == true,
		garden = tonumber(f.gardenReady) or 0,
		study = f.studyCollect == true,
		business = businessOf(data),
		contracts = tonumber(f.contractsActive) or 0,
		readiness = readinessOf(player),
		rested = restedOf(data),
		restedPct = math.floor(Progression03.RestedBonus * 100 + 0.5),
		notes = ReturnRules.notes(UpdateNotes.List, isOn, ReturnRules.noteFacts(data), seen, Config.MaxNotes),
		lessons = isOn("Prologue048") and PlaceInfo.kind() == "Tavern",
		motivations = ReturnRules.motivations(Config.Motivations, isOn, f),
		lastRecap = isOn("Recovery048") and type(recovery) == "table" and type(recovery.Last) == "table",
	}
end

---------------------------------------------------------------------------
-- Read model (resolved text only: no facts, scores or hidden data)
---------------------------------------------------------------------------

local function entryView(entry: ReturnRules.Entry): any
	return {
		id = entry.id,
		group = entry.group,
		text = if entry.args then Text.format(entry.key, entry.args) else Text.get(entry.key),
		action = if entry.action and Config.Actions[entry.action] then entry.action else nil,
	}
end

local function view(recap: ReturnRules.Recap): any
	local entries, more = {}, {}
	for _, entry in recap.entries do
		table.insert(entries, entryView(entry))
	end
	for _, entry in recap.more do
		table.insert(more, entryView(entry))
	end
	return {
		tier = recap.tier,
		title = Text.get("Return.Title"),
		sub = Text.get(`Return.Sub.{recap.tier}`),
		critical = if recap.critical then entryView(recap.critical) else nil,
		entries = entries,
		more = more,
		footer = Text.get("Return.Footer"),
	}
end

-- Builds and sends the recap. `onDemand` = the player asked (Open / after a
-- claim): an empty answer is sent instead of nothing. Returns true if sent.
local function deliver(player: Player, onDemand: boolean): boolean
	if not enabled() or player.Parent ~= Players or not isHub() then
		return false
	end
	local data = DataService:GetData(player)
	local session = sessions[player]
	if not data or not session then
		return false
	end
	local record = recordOf(data)
	local recap = ReturnRules.build(factsOf(player, data, session))
	if not recap then
		if not onDemand and ReturnRules.tier(session.absence, session.priorPlay) == nil and not session.priorPlay then
			-- a brand-new profile: what is live now is simply how the game is
			markNotes(record, ReturnRules.liveNotes(UpdateNotes.List, isOn))
		end
		if onDemand then
			Snapshot:FireClient(player, { title = Text.get("Return.Title"), empty = Text.get("Return.Empty") })
		end
		return false
	end
	for _, id in recap.notes do
		session.shown[id] = true
	end
	markNotes(record, recap.notes)
	record.RecapAt = os.time()
	Snapshot:FireClient(player, view(recap))
	recapEvent(player, "Shown")
	return true
end

-- WP12 hook (see the header). Fire-and-forget.
function ReturnService:OnRecap(callback: (Player, string, { [string]: any }) -> ())
	table.insert(recapCallbacks, callback)
end

-- The recap this session would show (tests / read-only callers).
function ReturnService:Recap(player: Player): ReturnRules.Recap?
	if not enabled() then
		return nil
	end
	local data = DataService:GetData(player)
	local session = sessions[player]
	if not data or not session then
		return nil
	end
	return ReturnRules.build(factsOf(player, data, session))
end

---------------------------------------------------------------------------
-- Remote
---------------------------------------------------------------------------

local function answer(player: Player, key: string)
	Notify:FireClient(player, Text.get(key), "info", { priority = "action", key = "return:answer" })
end

local function onRequest(player: Player, action: unknown, arg: unknown)
	local valid = ReturnRules.request(action, arg)
	if not valid then
		return
	end
	if not canRequest(player) then
		return
	end
	if not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if not data or not sessions[player] or not isHub() then
		return
	end
	if valid == "Dismiss" then
		recordOf(data).RecapAt = os.time()
		recapEvent(player, "Dismissed")
	elseif valid == "Open" then
		deliver(player, true)
	elseif valid == "Keepsake" then
		local tutorial = owners.TutorialService
		if not tutorial or not tutorial:KeepsakeEligible(player) then
			answer(player, "Return.Keepsake.NotNow")
			return
		end
		-- the owner's claim (same receipt; it sends its own notice on commit)
		if tutorial:ClaimKeepsake(player) == "committed" then
			recapEvent(player, "Claimed")
		end
		if AdventureGuideService then
			AdventureGuideService:Invalidate(player, "Keepsake")
		end
		deliver(player, true)
	end
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local function keepsakeRow(): any
	return {
		key = "Return.Keepsake",
		category = "Collection",
		tags = { "Collection" },
		source = "TutorialService:KeepsakeEligible / ClaimKeepsake (ED-0.48-05, receipt tutorial:FloodBell)",
		flags = { "Return048", "Prologue048" },
		places = { "Tavern" },
		when = { { fact = "keepsakeEligible", truthy = true } },
		at = { { place = "Tavern", kind = "Station", id = "Shop" } },
		duration = "Short",
		risk = "Safe",
		reward = "Items",
		requires = {},
		squad = "Solo",
		action = "Claim",
		base = 8, -- [DEFAULT] (0.48 autonomous design) a quiet alternative, never pushed
	}
end

function ReturnService:Init(registry)
	DataService = registry.DataService
	SettingsService = registry.SettingsService
	AdventureGuideService = registry.AdventureGuideService
	for _, name in OWNERS do
		owners[name] = registry[name]
	end
end

function ReturnService:Start()
	RequestRecap.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player: Player)
		sessions[player] = nil
	end)
	DataService:OnLoaded(function(player: Player, data: any)
		if not enabled() then
			return
		end
		local record = recordOf(data)
		local guide = type(data.Experience) == "table" and data.Experience.Guide
		local now = os.time()
		sessions[player] = {
			absence = if record.LastSeen > 0 then math.max(0, now - record.LastSeen) else nil,
			priorPlay = ReturnRules.priorPlay(data),
			prev = if type(guide) == "table" and type(guide.Primary) == "string" then guide.Primary else "",
			shown = {},
		}
		record.LastSeen = now -- crash-safe lower bound; the session end overwrites it
		if isHub() then
			task.delay(ReturnService.LoadDelay, deliver, player, false)
		end
	end)
	-- Studio only (benchmarks; mock saves never persist between Studio
	-- sessions): ServerStorage.DebugReturnAway:Fire(player, seconds?) sets
	-- this session's time away (nil = a returning profile of unknown absence)
	-- and sends the recap as on a fresh load.
	if game:GetService("RunService"):IsStudio() then
		local debugHook = Instance.new("BindableEvent")
		debugHook.Name = "DebugReturnAway"
		debugHook.Event:Connect(function(player: Player, seconds: number?)
			local session = sessions[player]
			if not session or not enabled() then
				return
			end
			session.absence = if type(seconds) == "number" and seconds == seconds then math.max(0, seconds) else nil
			session.priorPlay = true
			session.shown = {}
			deliver(player, true)
		end)
		debugHook.Parent = game:GetService("ServerStorage")
	end
	DataService:OnReleasing(function(_player: Player, data: any)
		if enabled() and type(data) == "table" then
			recordOf(data).LastSeen = os.time()
		end
	end)
	if enabled() and AdventureGuideService then
		AdventureGuideService:RegisterSource("Return", {
			facts = function(player: Player)
				return { keepsakeEligible = keepsakeOf(player) }
			end,
			rows = { keepsakeRow() },
		})
	end
end

return ReturnService
