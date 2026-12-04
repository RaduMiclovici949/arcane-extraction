--!strict
-- Owns joining a map from the Tavern (DESIGN §4 power level lock).
--
-- RequestJoinMap(mapId), solo or as a squad leader:
--   validate -> every member's server-computed gear score must be inside the
--   map's bracket -> RaidService:StartRun for each (same SquadId) ->
--   TravelService teleports them together into one server.
-- If the teleport can't happen (Studio, place not registered, or it fails)
-- every run is cancelled and nothing is lost.
-- role = "Police": solo, no gear score check, issued loadout (PoliceService).
-- 0.3 WP3: with the Admission flag on, Util/Admission replaces the gear-score
-- bracket for wizards (region open, level, tier-compatible gear, reentry).
-- 0.47 B01 (ExpeditionModifiers flag): announces each region's scheduled
-- modifier before entry: Workspace ExpeditionModifier_<mapId> (id, "" = none)
-- and ExpeditionModifierEndsAt_<mapId> (os.time), from Shared/Util/
-- ModifierRules, the same clock rule the map server runs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Maps = require(Shared.Config.Maps)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Regions = require(Shared.Config.Regions)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local StableIds = require(Shared.Util.StableIds)
local Admission = require(script.Parent.Parent.Parent.Util.Admission)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local LawRules = require(script.Parent.Parent.Parent.Util.LawRules)
local Clock = require(script.Parent.Parent.Parent.Util.Clock)
local ModifierRules = require(Shared.Util.ModifierRules)

local QueueService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
QueueService.OptionalDependencies = { "BuildingService" }

local RaidService: any
local BuildingService: any -- Neighborhood only
local TravelService
local InventoryService
local DataService
local SquadService
local ExpeditionService

local Notify = Net.get("Notify")
local canRequestJoin = RateLimit.new(2)

local function regionEnabled(mapId: string): boolean
	local region = Regions.ByMapId[mapId]
	return not region
		or not region.flag
		or (FeatureFlags.isEnabled(region.flag) and FeatureFlags.isEnabled("AuthoredWorld"))
end

local function notifyAll(players: { Player }, text: string, kind: string)
	for _, player in players do
		Notify:FireClient(player, text, kind)
	end
end

-- Why this member can't go right now (nil = ready).
local function blockedReason(member: Player, map: Maps.MapDef): string?
	if not DataService:IsLoaded(member) or RaidService:IsInRun(member) or TravelService:IsTraveling(member) then
		return `{member.DisplayName} isn't ready.`
	end
	if FeatureFlags.isEnabled("Admission") or Regions.ByMapId[map.id] and Regions.ByMapId[map.id].flag ~= nil then
		local facts = ExpeditionService:AdmissionMember(member)
		if not facts then
			return `{member.DisplayName} isn't ready.`
		end
		local regionId = StableIds.region(map.id)
		local region = regionId and Regions.ById[regionId]
		local open = region ~= nil
			and region.mapId == map.id
			and (region.flag == nil or FeatureFlags.isEnabled(region.flag))
		return Admission.check(facts, { mapId = map.id, region = region, regionOpen = open, now = os.time() })
	end
	local score = InventoryService:GetGearScore(member)
	if score < map.gearScore.min or score > map.gearScore.max then
		return `{map.displayName} needs gear score {map.gearScore.min}-{map.gearScore.max}. {member.DisplayName} has {score}.`
	end
	return nil
end

-- Police (DESIGN §5): solo only [DEFAULT], issued loadout so no gear score check.
local function joinAsPolice(player: Player, map: Maps.MapDef)
	if SquadService:GetMembers(player) then
		Notify:FireClient(player, Text.get("Queue.PoliceJoinAloneLeave"), "bad")
		return
	end
	if not DataService:IsLoaded(player) or RaidService:IsInRun(player) or TravelService:IsTraveling(player) then
		return
	end
	-- 0.3 A15 (wired in 0.46): wizard level 20 + the Watch qualification
	-- (WATCH.001 issues data.Quests.WatchLicense); A16/GC B.20 suspension
	local data = DataService:GetData(player)
	local level = data and data.Level or 1
	local licensed = data ~= nil and data.Quests ~= nil and data.Quests.WatchLicense ~= nil
	if not LawRules.canQualify(level, licensed) then
		Notify:FireClient(
			player,
			if level < LawRules.WatchMinLevel
				then Text.format("Queue.TheArcaneWatchTakes", { WatchMinLevel = LawRules.WatchMinLevel })
				else Text.get("Queue.QualifyWithTheWatch"),
			"bad"
		)
		return
	end
	if data and data.Law and data.Law.SuspendedUntilQuest then
		Notify:FireClient(player, Text.get("Queue.YourWatchQualificationIs"), "bad")
		return
	end
	if not RaidService:StartRun(player, map.id, nil, "Police") then
		return
	end
	local teleporting = TravelService:ToMap(player, map.id, function()
		RaidService:CancelRun(player)
		Notify:FireClient(player, Text.get("Queue.CouldntReachTheMap"), "bad")
	end)
	if teleporting then
		Notify:FireClient(player, Text.format("Queue.ReportingForDutyIn", { displayName = map.displayName }), "info")
	else
		RaidService:CancelRun(player)
		Notify:FireClient(player, Text.get("Queue.TeleportingNeedsThePublished"), "info")
	end
end

local function onRequestJoinMap(player: Player, mapId: unknown, role: unknown)
	-- types -> range -> rate limit -> state -> rules (CLAUDE.md rule 5)
	if typeof(mapId) ~= "string" or #(mapId :: string) > 32 then
		return
	end
	if role ~= nil and role ~= "Wizard" and role ~= "Police" then
		return
	end
	local map = Maps.ById[mapId :: string]
	if not map or not canRequestJoin(player) then
		return
	end
	if not regionEnabled(map.id) then
		Notify:FireClient(player, Text.get("Queue.ThatRegionIsntOpen"), "bad")
		return
	end
	-- From the Tavern map board, or your house's Teleport Circle (UPDATE_0.2 §5)
	local kind = PlaceInfo.kind()
	if kind == "Neighborhood" and (not BuildingService or BuildingService:GetLevel(player, "TeleportCircle") <= 0) then
		Notify:FireClient(player, Text.get("Queue.BuildATeleportCircle"), "bad")
		return
	elseif kind ~= "Tavern" and kind ~= "Neighborhood" then
		return
	end
	if role == "Police" then
		joinAsPolice(player, map)
		return
	end

	local members = SquadService:GetMembers(player) or { player }
	if not SquadService:IsLeader(player) then
		Notify:FireClient(player, Text.get("Queue.OnlyTheSquadLeader"), "bad")
		return
	end
	for _, member in members do
		local reason = blockedReason(member, map)
		if reason then
			notifyAll(members, reason, "bad")
			return
		end
	end

	local squadId = if #members > 1 then SquadService:GetSquadId(player) else nil
	local started: { Player } = {}
	for _, member in members do
		if RaidService:StartRun(member, map.id, squadId) then
			table.insert(started, member)
		end
	end
	local function cancelAll()
		for _, member in started do
			RaidService:CancelRun(member)
		end
	end

	local teleporting = TravelService:ToMapTogether(started, map.id, function()
		cancelAll()
		notifyAll(started, Text.get("Queue.CouldntReachTheMap"), "bad")
	end)
	if teleporting then
		notifyAll(started, Text.format("Queue.TravellingTo", { displayName = map.displayName }), "info")
	else
		cancelAll()
		notifyAll(started, Text.get("Queue.TeleportingNeedsThePublished2"), "info")
	end
end

function QueueService:Init(registry)
	RaidService = registry.RaidService
	TravelService = registry.TravelService
	InventoryService = registry.InventoryService
	DataService = registry.DataService
	SquadService = registry.SquadService
	ExpeditionService = registry.ExpeditionService
	BuildingService = registry.BuildingService
end

function QueueService:Start()
	workspace:SetAttribute("ExpeditionAdmission", FeatureFlags.isEnabled("Admission"))
	for _, mapId in Maps.Order do
		workspace:SetAttribute("ExpeditionOpen_" .. mapId, regionEnabled(mapId))
	end
	Net.get("RequestJoinMap").OnServerEvent:Connect(onRequestJoinMap)
	local hub = PlaceInfo.kind() == "Tavern" or PlaceInfo.kind() == "Neighborhood"
	if hub and FeatureFlags.isEnabled("ExpeditionModifiers") then
		task.spawn(function()
			while true do
				local now = Clock.now()
				for _, mapId in Maps.Order do
					local regionId = StableIds.region(mapId)
					local active = if regionId then ModifierRules.activeList(regionId, now)[1] else nil
					workspace:SetAttribute("ExpeditionModifier_" .. mapId, if active then active.id else "")
					workspace:SetAttribute(
						"ExpeditionModifierEndsAt_" .. mapId,
						if active then os.time() + (active.endsAt - now) else nil
					)
				end
				task.wait(5)
			end
		end)
	end
end

return QueueService
