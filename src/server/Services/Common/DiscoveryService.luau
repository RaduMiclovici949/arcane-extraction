--!strict
-- 0.48 WP03 discovery state (Bible §12, contract C-DISC; PX02-01..08,
-- PX02-39..46, PX01-25 / 26). Owner of Experience.Discovery[featureId]
-- (1 encountered / 2 explained / 3 dismissed / 4 used) and
-- Experience.DiscoveryMode (Full / Brief / Off). Flag Discovery048: with it
-- off nothing here runs and the saved record is never touched.
--
-- Never grants, unlocks or gates anything: a state only decides whether a
-- first-use hint is offered (PX02-02). Features: Config/Discovery. Rules:
-- Shared/Util/DiscoveryRules.
--
-- Marks come from REAL owner facts (hooks below; no copied data):
--   SpellService:OnCastAccepted       Combat.Cast used
--   AIService:OnObserved              Combat.Telegraph / Boss.Nearby encountered
--   LootService:OnFound               Loot.First, Item.Unidentified / Cursed /
--                                     Runestone / Provenance, Knowledge.Tome encountered
--   InventoryService:OnEquipPreviewed Gear.Upgrade encountered (OnEquippedChanged: used)
--   RaidService:OnRunStarted          Extraction.Waygate encountered; Event.Nearby
--   RaidService:OnRunEnded            Extracted: Extraction.Waygate + Loot.First used;
--                                     a fall / arrest counts as a struggle (PX02-06)
--   RaidService:OnStatChanged         Crafts / Bosses / Burglaries / TreasureMaps used
--   StateService:OnTurnedRed          Law.Crime used
--   IdentityService:OnChanged         Identity.Path encountered
--   ExplorationService:OnSurveyPoint  Site.Explore encountered
--   FixtureService:OnUsed             Utility.Magic used
--   SpellbookService:OnSchoolChosen   School.Starter used
--   QuestService:OnChanged            Quest.Tracker encountered (an active quest)
--   ProgressionService:OnGrimoireChanged  Collection.Log encountered
--   AppraisalService:OnAppraised / CursedGearService:OnPurified /
--   RunestoneService:OnSocketed       Item.* used (0.48 hooks on those owners)
-- Other services may call :Mark(player, featureId, event) for their own facts.
-- 0.48 WP12: :OnMarked(fn(player, featureId, event)) for the analytics lane:
-- "encounter" / "use" when a server mark changed the state, "hint" when a
-- first-use hint was pushed, "help" when help was offered after struggle.
-- Client Seen / Dismiss are not forwarded. Fire-and-forget (task.spawn).
--
-- Remote RequestDiscovery(action, arg) (validated, rate limited, flag-checked):
--   Seen(featureId)    a hint the client actually showed -> explained
--   Dismiss(featureId) "Don't show again" -> dismissed
--   Mode(mode)         Full / Brief / Off: applies at once (PX02-05)
--   Reset()            every hint comes back
--   View()             re-send the snapshot
-- DiscoverySnapshot({ rev, mode, states, live, hint?, help? }): states of live
-- features only; `live` = the features whose flags are on (the client never
-- reads a flag); `hint` = a feature to explain now (an owner fact just
-- encountered it); `help` = a feature to offer help with after repeated
-- struggle.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Discovery = require(Shared.Config.Discovery)
local Items = require(Shared.Config.Items)
local CursedEquipment = require(Shared.Config.CursedEquipment)
local Bestiary047 = require(Shared.Config.Bestiary047)
local Regions = require(Shared.Config.Regions)
local DiscoveryRules = require(Shared.Util.DiscoveryRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local StableIds = require(Shared.Util.StableIds)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local NpcDirectory = require(Util.NpcDirectory)

local DiscoveryService = {}
DiscoveryService.OptionalDependencies = {
	"SpellService",
	"AIService",
	"LootService",
	"InventoryService",
	"RaidService",
	"StateService",
	"IdentityService",
	"ExplorationService",
	"FixtureService",
	"SpellbookService",
	"QuestService",
	"ProgressionService",
	"AppraisalService",
	"CursedGearService",
	"RunestoneService",
	"TutorialService",
}

local FLAG = "Discovery048"

local DataService: any
local registryRef: any = nil
local Snapshot = Net.get("DiscoverySnapshot")
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(Discovery.RequestRate)
local canRequestDirectory = RateLimit.new(2)
local directoryRows: { any }? = nil

type Session = {
	rev: number,
	hinted: { [string]: boolean }, -- hints already sent this session
	failures: { [string]: number },
	helped: { [string]: boolean },
	lastHint: number,
}
local sessions: { [Player]: Session } = {}
local markedCallbacks: { (Player, string, string) -> () } = {}

local function marked(player: Player, featureId: string, event: string)
	for _, callback in markedCallbacks do
		task.spawn(callback, player, featureId, event)
	end
end

-- WP12 hook (see the header). Fire-and-forget.
function DiscoveryService:OnMarked(callback: (Player, string, string) -> ())
	table.insert(markedCallbacks, callback)
end

local function enabled(): boolean
	return FeatureFlags.isEnabled(FLAG)
end

local function session(player: Player): Session
	local s = sessions[player]
	if not s then
		s = { rev = 0, hinted = {}, failures = {}, helped = {}, lastHint = -math.huge }
		sessions[player] = s
	end
	return s
end

-- The saved record (Experience block of save v34); nil before load.
local function record(player: Player): any?
	local data = DataService:GetData(player)
	local experience = data and data.Experience
	if type(experience) ~= "table" then
		return nil
	end
	if type(experience.Discovery) ~= "table" then
		experience.Discovery = {}
	end
	if not DiscoveryRules.validMode(experience.DiscoveryMode) then
		experience.DiscoveryMode = "Full"
	end
	return experience
end

local function isOn(flag: string): boolean
	return FeatureFlags.isEnabled(flag)
end

local function liveSet(): { [string]: boolean }
	local live: { [string]: boolean } = {}
	for _, feature in Discovery.List do
		if DiscoveryRules.live(feature.id, isOn) then
			live[feature.id] = true
		end
	end
	return live
end

local function inTutorial(player: Player): boolean
	local tutorial = registryRef and registryRef.TutorialService
	if not tutorial then
		return false
	end
	local ok, result = pcall(function()
		return tutorial:InTutorial(player)
	end)
	return ok and result == true
end

local function snapshotOf(player: Player, extra: { hint: string?, help: string? }?): any?
	local experience = record(player)
	if not experience then
		return nil
	end
	local s = session(player)
	s.rev += 1
	local live = liveSet()
	local states: { [string]: number } = {}
	for id, value in experience.Discovery :: { [string]: any } do
		if live[id] and DiscoveryRules.state(experience.Discovery, id) > 0 then
			states[id] = value
		end
	end
	return {
		rev = s.rev,
		mode = experience.DiscoveryMode,
		states = states,
		live = live,
		hint = extra and extra.hint,
		help = extra and extra.help,
	}
end

local function send(player: Player, extra: { hint: string?, help: string? }?)
	local snapshot = snapshotOf(player, extra)
	if snapshot then
		Snapshot:FireClient(player, snapshot)
	end
end

-- Server-side mark for a real owner fact. Returns true when the state changed.
-- `encounter` may push a first-use hint (mode, safety, pacing and the
-- tutorial decide); `use` marks the feature learned by doing, without a hint.
function DiscoveryService:Mark(player: Player, featureId: string, event: DiscoveryRules.Event): boolean
	if not enabled() or not Discovery.ById[featureId] or not DiscoveryRules.live(featureId, isOn) then
		return false
	end
	local experience = record(player)
	if not experience then
		return false
	end
	local changed = DiscoveryRules.apply(experience.Discovery, featureId, event)
	if not changed then
		return false
	end
	local hint: string? = nil
	if event == "encounter" then
		local s = session(player)
		local feature = Discovery.ById[featureId]
		local state = DiscoveryRules.state(experience.Discovery, featureId)
		local how = DiscoveryRules.presentation(featureId, state, experience.DiscoveryMode)
		local now = os.clock()
		local paced = feature.safety or now - s.lastHint >= Discovery.HintCooldown
		-- no ordinary hint during the protected tutorial (PX01-17: no bombardment)
		if how and not s.hinted[featureId] and paced and (feature.safety or not inTutorial(player)) then
			s.hinted[featureId] = true
			s.lastHint = now
			hint = featureId
		end
	end
	send(player, if hint then { hint = hint } else nil)
	if event == "encounter" or event == "use" then
		marked(player, featureId, event)
	end
	if hint then
		marked(player, featureId, "hint")
	end
	return true
end

-- PX02-06: a failure of the kind this feature explains. After
-- Config/Discovery.StruggleAfter in one session, help is offered once.
function DiscoveryService:Struggle(player: Player, featureId: string): boolean
	if not enabled() or not Discovery.ById[featureId] or not DiscoveryRules.live(featureId, isOn) then
		return false
	end
	local experience = record(player)
	if not experience then
		return false
	end
	local s = session(player)
	s.failures[featureId] = (s.failures[featureId] or 0) + 1
	local state = DiscoveryRules.state(experience.Discovery, featureId)
	if
		s.helped[featureId]
		or not DiscoveryRules.offerHelp(featureId, state, experience.DiscoveryMode, s.failures[featureId])
	then
		return false
	end
	s.helped[featureId] = true
	send(player, { help = featureId })
	marked(player, featureId, "help")
	Notify:FireClient(
		player,
		Text.format("Discovery.HelpOffer", { title = Text.get(`Discovery.Title.{featureId}`) }),
		"info",
		{ priority = "info", key = `discovery:help:{featureId}`, ttl = 20 }
	)
	return true
end

function DiscoveryService:State(player: Player, featureId: string): number
	local data = DataService:GetData(player)
	local experience = data and data.Experience
	return DiscoveryRules.state(experience and experience.Discovery, featureId)
end

-- Read model for tests and other owners (nil with the flag off / not loaded).
function DiscoveryService:Snapshot(player: Player): any?
	if not enabled() then
		return nil
	end
	return snapshotOf(player)
end

local function onRequest(player: Player, action: unknown, arg: unknown)
	-- flag -> types / ranges -> rate limit -> state -> rules (CLAUDE.md rule 5)
	if not enabled() then
		return
	end
	local request = DiscoveryRules.request(action, arg)
	if not request or not canRequest(player) then
		return
	end
	local experience = record(player)
	if not experience then
		return
	end
	if request.action == "Seen" then
		-- only a live feature: a gated one is never shown, so never "seen"
		if DiscoveryRules.live(request.arg :: string, isOn) then
			DiscoveryRules.apply(experience.Discovery, request.arg :: string, "explain")
		end
	elseif request.action == "Dismiss" then
		if DiscoveryRules.live(request.arg :: string, isOn) then
			DiscoveryRules.apply(experience.Discovery, request.arg :: string, "dismiss")
		end
	elseif request.action == "Mode" then
		experience.DiscoveryMode = request.arg
		Notify:FireClient(
			player,
			Text.format("Discovery.ModeSet", { mode = Text.get(`Discovery.Mode.{request.arg}`) }),
			"info",
			{ priority = "action", key = "discovery:mode" }
		)
	elseif request.action == "Reset" then
		table.clear(experience.Discovery)
		table.clear(session(player).hinted)
		Notify:FireClient(
			player,
			Text.get("Discovery.ResetDone"),
			"info",
			{ priority = "action", key = "discovery:mode" }
		)
	end
	send(player)
end

-- PX02-61 / 62: the map's service directory in an expedition: the public
-- service providers of this region (name, role, workplace, known work hours
-- from their schedule, services). Public facts only, the same rows the hub
-- directory shows (Util/NpcDirectory); no secret giver is ever listed.
function DiscoveryService:MapDirectory(): { any }
	local mapId = PlaceInfo.mapId() or ""
	local byMap = Regions.ByMapId[mapId]
	local region = if byMap then byMap.id else StableIds.region(mapId)
	if not region then
		return {}
	end
	directoryRows = directoryRows or NpcDirectory.rows()
	local out: { any } = {}
	for _, row in directoryRows :: { any } do
		if string.sub(row.id, 1, 1) == region and #row.services > 0 then
			table.insert(out, row)
		end
	end
	return out
end

local function onRequestDirectory(player: Player)
	-- flag -> rate limit -> place (no arguments)
	if not enabled() or not canRequestDirectory(player) then
		return
	end
	if PlaceInfo.kind() ~= "Map" or not FeatureFlags.isEnabled("AuthoredWorld") then
		return
	end
	Net.get("MapDirectory"):FireClient(player, { rows = DiscoveryService:MapDirectory() })
end

local function boss(model: Model): boolean
	if model:GetAttribute("EncounterId") ~= nil or model:GetAttribute("BossBody") ~= nil then
		return true
	end
	for _, attribute in { "AuthoredEnemyId", "EnemyType" } do
		local id = model:GetAttribute(attribute)
		if type(id) == "string" then
			for _, entry in Bestiary047.List do
				if entry.subject == id then
					return entry.kind == "boss"
				end
			end
		end
	end
	return false
end

-- Which features one found item encounters (C-PROJ: an unidentified find is
-- never inspected further than "unidentified").
local function itemFeatures(entry: any): { string }
	local out: { string } = {}
	if type(entry) ~= "table" or type(entry.id) ~= "string" then
		return out
	end
	if entry.u then
		table.insert(out, "Item.Unidentified")
		return out
	end
	local template = Items[entry.id]
	if not template then
		return out
	end
	if template.kind == "Spell" then
		table.insert(out, "Knowledge.Tome")
	elseif template.kind == "Runestone" then
		table.insert(out, "Item.Runestone")
	end
	if CursedEquipment.ByItem[entry.id] then
		table.insert(out, "Item.Cursed")
	end
	if template.rarity == "Mythical" or template.rarity == "Divine" then
		table.insert(out, "Item.Provenance")
	end
	return out
end

local STAT_USE: { [string]: string } = {
	Crafts = "Craft.Recipe",
	Bosses = "Boss.Nearby",
	Burglaries = "Law.Crime",
	TreasureMaps = "Site.Explore",
}

function DiscoveryService:Init(registry)
	DataService = registry.DataService
	registryRef = registry
end

function DiscoveryService:Start()
	local r = registryRef
	local function mark(featureId: string, event: DiscoveryRules.Event): (Player, ...any) -> ()
		return function(player: Player)
			DiscoveryService:Mark(player, featureId, event)
		end
	end
	DataService:OnLoaded(function(player: Player)
		if not enabled() then
			return
		end
		local experience = record(player)
		if experience then
			local clean, mode = DiscoveryRules.sanitize(experience.Discovery, experience.DiscoveryMode)
			experience.Discovery = clean
			experience.DiscoveryMode = mode
			send(player)
		end
	end)
	Net.get("RequestDiscovery").OnServerEvent:Connect(onRequest)
	Net.get("RequestMapDirectory").OnServerEvent:Connect(onRequestDirectory)
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
	end)

	if r.SpellService then
		r.SpellService:OnCastAccepted(mark("Combat.Cast", "use"))
	end
	if r.AIService then
		r.AIService:OnObserved(function(player: Player, model: Model)
			DiscoveryService:Mark(player, if boss(model) then "Boss.Nearby" else "Combat.Telegraph", "encounter")
		end)
	end
	if r.LootService then
		r.LootService:OnFound(function(player: Player, found: { any })
			if #found == 0 then
				return
			end
			DiscoveryService:Mark(player, "Loot.First", "encounter")
			for _, entry in found do
				for _, featureId in itemFeatures(entry) do
					DiscoveryService:Mark(player, featureId, "encounter")
				end
			end
		end)
	end
	if r.InventoryService then
		r.InventoryService:OnEquipPreviewed(mark("Gear.Upgrade", "encounter"))
		r.InventoryService:OnEquippedChanged(function(player: Player)
			-- used only after the comparison was met (load-time equips are not a choice)
			if DiscoveryService:State(player, "Gear.Upgrade") >= DiscoveryRules.ENCOUNTERED then
				DiscoveryService:Mark(player, "Gear.Upgrade", "use")
			end
		end)
	end
	if r.RaidService then
		r.RaidService:OnRunStarted(function(player: Player)
			DiscoveryService:Mark(player, "Extraction.Waygate", "encounter")
			if type(workspace:GetAttribute("ActiveEvent")) == "string" then
				DiscoveryService:Mark(player, "Event.Nearby", "encounter")
			end
		end)
		r.RaidService:OnRunEnded(function(player: Player, summary: any)
			local outcome = type(summary) == "table" and summary.outcome or nil
			if outcome == "Extracted" then
				DiscoveryService:Mark(player, "Extraction.Waygate", "use")
				DiscoveryService:Mark(player, "Loot.First", "use")
			elseif outcome == "Died" or outcome == "Arrested" then
				DiscoveryService:Struggle(player, "Extraction.Waygate")
			end
		end)
		r.RaidService:OnStatChanged(function(player: Player, key: string)
			local featureId = STAT_USE[key]
			if featureId then
				DiscoveryService:Mark(player, featureId, "use")
			end
		end)
	end
	if r.StateService then
		r.StateService:OnTurnedRed(mark("Law.Crime", "use"))
	end
	if r.IdentityService then
		r.IdentityService:OnChanged(mark("Identity.Path", "encounter"))
	end
	if r.ExplorationService then
		r.ExplorationService:OnSurveyPoint(mark("Site.Explore", "encounter"))
	end
	if r.FixtureService then
		r.FixtureService:OnUsed(mark("Utility.Magic", "use"))
	end
	if r.SpellbookService then
		r.SpellbookService:OnSchoolChosen(mark("School.Starter", "use"))
	end
	if r.QuestService then
		r.QuestService:OnChanged(function(player: Player)
			local summary = r.QuestService:GuideSummary(player)
			if summary and (summary.active or 0) + (summary.active047 or 0) > 0 then
				DiscoveryService:Mark(player, "Quest.Tracker", "encounter")
			end
		end)
	end
	if r.ProgressionService then
		r.ProgressionService:OnGrimoireChanged(mark("Collection.Log", "encounter"))
	end
	if r.AppraisalService then
		r.AppraisalService:OnAppraised(mark("Item.Unidentified", "use"))
	end
	if r.CursedGearService then
		r.CursedGearService:OnPurified(mark("Item.Cursed", "use"))
	end
	if r.RunestoneService then
		r.RunestoneService:OnSocketed(mark("Item.Runestone", "use"))
	end
end

return DiscoveryService
