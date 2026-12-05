--!strict
-- 0.48 WP10 squad readiness and transparency (Social048; docs/audits/0.48/SOCIAL.md).
-- Owns nothing saved: one session "Ready" mark per player (cleared when a run
-- starts or the squad changes). A read model built from the owners' facts:
--   * PX07-04 readiness per member: the queue's own admission verdict
--     (QueueService:Admission = Util/Admission.verdict, text unchanged),
--     equipped tier, free-kit due, packed items, Ready mark;
--   * PX07-03 maps every member is admitted to (intersection, no bypass);
--   * PX07-05 / 09 personal credit rules; PX07-28 matchmaking status;
--   * PX07-27 / 18 existing solo alternatives when the server is quiet;
--   * PX07-10 regroup: last-run squad mates here (Social.Recent) - the
--     client re-invites through the normal RequestSquadInvite (privacy,
--     blocks and the invite limits all apply);
--   * PX07-29 mentoring recognised (a beginner with a much higher level
--     mate), recognition only, no currency.
-- RequestSquadReady(action: "View"|"Ready", arg) -> SquadReadiness(view).
-- Grants nothing and never starts, blocks or changes a queue.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local DisplayNames = require(Shared.Util.DisplayNames)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Maps = require(Shared.Config.Maps)
local Squads = require(Shared.Config.Squads)
local SquadPlay = require(Shared.Config.SquadPlay)
local PlayerConfig = require(Shared.Config.Player)
local Items = require(Shared.Config.Items)
local Config = require(Shared.Config.Social048)
local SocialRules = require(Shared.Util.SocialRules048)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Admission = require(Util.Admission)

local SquadReadinessService = {}
SquadReadinessService.OptionalDependencies = { "AdventureGuideService" }

local DataService: any
local SquadService: any
local QueueService: any
local RaidService: any
local InventoryService: any
local AdventureGuideService: any

local Snapshot = Net.get("SquadReadiness")
local canRequest = RateLimit.new(0.4)

local readyOf: { [Player]: boolean } = {}
local mapOf: { [Player]: string } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Social048")
end

local function kitDue(equipped: any): boolean
	if type(equipped) ~= "table" then
		return false
	end
	for _, grant in PlayerConfig.FreeClaims.StarterKit.items do
		if grant.equipKind == "Spell" then
			local spells = equipped.Spells
			if type(spells) == "table" and not spells[grant.equipIndex or 1] then
				return true
			end
		elseif not equipped[grant.equipKind] then
			return true
		end
	end
	return false
end

local function highestTier(equipped: any): number
	local best = 0
	local function visit(item: any)
		if type(item) == "table" then
			local template = Items[item.id]
			local tier = item.tier or (template and template.tier)
			if type(tier) == "number" then
				best = math.max(best, tier)
			end
		end
	end
	if type(equipped) == "table" then
		for kind, value in equipped do
			if kind == "Spells" and type(value) == "table" then
				for _, item in value do
					visit(item)
				end
			else
				visit(value)
			end
		end
	end
	return best
end

local function memberOf(player: Player, mapId: string, leader: boolean): SocialRules.Member
	local data = DataService:GetData(player)
	local equipped = InventoryService:GetEquipped(player)
	local text, kind = QueueService:Admission(player, mapId)
	local completed = data and data.Expedition and data.Expedition.Completed or 0
	return {
		userId = player.UserId,
		name = player.DisplayName,
		level = data and data.Level or 1,
		leader = leader,
		verdictText = text,
		verdictKind = kind,
		highestTier = highestTier(equipped),
		kitDue = kitDue(equipped),
		packed = if data and type(data.Packed) == "table" then #data.Packed else 0,
		beginner = Admission.isBeginner(completed),
		ready = readyOf[player] == true,
	}
end

local function lines(list: { SocialRules.Line }): { { text: string, tone: string } }
	local out: { { text: string, tone: string } } = {}
	for _, line in list do
		local tone: string = line.tone
		table.insert(out, { text = Text.format(line.key, line.args or {}), tone = tone })
	end
	return out
end

local function regroupRows(player: Player, members: { Player }): { SocialRules.RegroupRow }
	local data = DataService:GetData(player)
	local recent = data and data.Social and data.Social.Recent or {}
	return SocialRules.regroup(recent, os.time(), Config.RegroupSeconds, function(id: number)
		return Players:GetPlayerByUserId(id) ~= nil
	end, function(id: number)
		local other = Players:GetPlayerByUserId(id)
		return other ~= nil and table.find(members, other) ~= nil
	end)
end

-- PX07-03 / PX07-10 Adventure Guide rows (the WP02 contract): "regroup with
-- your last squad" and "check your squad's readiness". Both open the Social
-- window here; neither grants anything. Facts are empty while Social048 is off.
SquadReadinessService.GuideRows = {
	{
		key = "Social048.Regroup",
		category = "Community",
		tags = { "Social" },
		source = "SquadReadinessService (Social.Recent squad mates here)",
		flags = { "Social048" },
		places = { "Tavern" },
		when = { { fact = "social.regroup", min = 1 } },
		at = { { place = "Tavern", kind = "Here", id = "SocialHub" } },
		duration = "Short",
		risk = "Safe",
		requires = {},
		squad = "Solo",
		action = "Open",
		base = 6, -- [DEFAULT] (0.48 autonomous design) small tie-shaping weight
	},
	{
		key = "Social048.Readiness",
		category = "Community",
		tags = { "Social" },
		source = "SquadReadinessService (SquadService members, QueueService:Admission)",
		flags = { "Social048" },
		places = { "Tavern", "Neighborhood" },
		when = { { fact = "social.squad", min = 2 } },
		at = { { place = "Any", kind = "Here", id = "SocialHub" } },
		duration = "Short",
		risk = "Safe",
		requires = {},
		squad = "Either",
		action = "Open",
		base = 5, -- [DEFAULT] (0.48 autonomous design)
	},
}

-- The guide facts for `player` (exposed for tests).
function SquadReadinessService:GuideFacts(player: Player): { [string]: any }
	if not enabled() or RaidService:IsInRun(player) then
		return {}
	end
	local members = SquadService:GetMembers(player) or { player }
	return {
		["social.squad"] = #members,
		["social.regroup"] = if #members <= 1 then #regroupRows(player, members) else 0,
	}
end

-- The read model for `player` (exposed for tests).
function SquadReadinessService:View(player: Player): any?
	if not enabled() then
		return nil
	end
	local members = SquadService:GetMembers(player) or { player }
	local mapId = mapOf[player] or Maps.Order[1]
	local facts: { SocialRules.Member } = {}
	local verdicts: { { [string]: string } } = {}
	for index, member in members do
		table.insert(facts, memberOf(member, mapId, index == 1))
		local byMap: { [string]: string } = {}
		for _, id in Maps.Order do
			local text = QueueService:Admission(member, id)
			if text then
				byMap[id] = text
			end
		end
		table.insert(verdicts, byMap)
	end
	local readiness = SocialRules.readiness(mapId, facts, Config.MentorLevelGap)
	local rows = {}
	for _, row in readiness.rows do
		table.insert(rows, {
			userId = row.userId,
			name = row.name,
			admitted = row.admitted,
			ready = row.ready,
			lines = lines(row.lines),
		})
	end
	local shared = {}
	for _, id in SocialRules.sharedMaps(Maps.Order, verdicts) do
		local map = Maps.ById[id]
		table.insert(shared, { id = id, name = map and map.displayName or DisplayNames.region(id) })
	end
	local regroup = regroupRows(player, members)
	local here = #Players:GetPlayers()
	local map = Maps.ById[mapId]
	return {
		mapId = mapId,
		mapName = map and map.displayName or DisplayNames.region(mapId),
		maps = shared,
		rows = rows,
		summary = lines({ readiness.summary })[1],
		mentoring = if readiness.mentoring then Text.get("Social.Ready.Mentoring") else nil,
		match = lines(SocialRules.matchStatus({
			squadSize = #members,
			maxSize = Squads.MaxSize,
			leader = members[1] == player,
			autoFillLive = FeatureFlags.isEnabled("AutoFill"),
			autoFillOn = player:GetAttribute("AutoFill") == true,
			poolSize = SquadService:FillPoolSize(),
			playersHere = here,
		})),
		alternatives = (function()
			local out = {}
			for _, key in SocialRules.alternatives(PlaceInfo.kind(), here, #members) do
				table.insert(out, Text.get(key))
			end
			return out
		end)(),
		credit = lines(SocialRules.creditLines(SquadPlay.CoopRange)),
		regroup = regroup,
		ready = readyOf[player] == true,
	}
end

local function send(player: Player)
	local view = SquadReadinessService:View(player)
	if view then
		Snapshot:FireClient(player, view)
	end
end

local function sendSquad(player: Player)
	for _, member in SquadService:GetMembers(player) or { player } do
		send(member)
	end
end

local function onRequest(player: Player, action: unknown, arg: unknown)
	if typeof(action) ~= "string" or (action ~= "View" and action ~= "Ready") then
		return
	end
	if action == "View" and arg ~= nil and (typeof(arg) ~= "string" or not Maps.ById[arg :: string]) then
		return
	end
	if action == "Ready" and typeof(arg) ~= "boolean" then
		return
	end
	if not canRequest(player) or not enabled() or RaidService:IsInRun(player) then
		return
	end
	if action == "View" then
		if arg then
			mapOf[player] = tostring(arg)
		end
		send(player)
	else
		if arg then
			readyOf[player] = true
		else
			readyOf[player] = nil
		end
		sendSquad(player)
	end
end

function SquadReadinessService:Init(registry)
	DataService = registry.DataService
	SquadService = registry.SquadService
	QueueService = registry.QueueService
	RaidService = registry.RaidService
	InventoryService = registry.InventoryService
	AdventureGuideService = registry.AdventureGuideService
end

function SquadReadinessService:Start()
	Net.get("RequestSquadReady").OnServerEvent:Connect(onRequest)
	if AdventureGuideService then
		AdventureGuideService:RegisterSource("Social048.Squad", {
			facts = function(player: Player, _data: any)
				return SquadReadinessService:GuideFacts(player)
			end,
			rows = SquadReadinessService.GuideRows :: any,
		})
	end
	RaidService:OnRunStarted(function(player: Player)
		readyOf[player] = nil
	end)
	local function watch(player: Player)
		player:GetAttributeChangedSignal("SquadMembers"):Connect(function()
			readyOf[player] = nil -- a new squad starts unready
			if enabled() and not RaidService:IsInRun(player) then
				send(player)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		readyOf[player] = nil
		mapOf[player] = nil
	end)
end

return SquadReadinessService
