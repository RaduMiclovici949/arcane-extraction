--!strict
-- 0.48 WP05 NPC personality lines (World048; docs/audits/0.48/WORLD.md).
-- Owns nothing but a per-session, per-player line memory (NpcLineRules
-- Session): nothing is saved and nothing is granted.
--   * Talk: NpcService:SetTalkHook. The NPC's Talk prompt still runs
--     NpcService's own dialogue; this service shows the chosen line as a
--     speech bubble + caption, swapping in recognition, verified
--     accomplishment reactions and repeat-greeting suppression
--     (Shared/Util/NpcLineRules.talk). Quest, danger and law lines pass
--     through unchanged.
--   * Ambient: every TICK, the NPC nearest each player (Config/NpcLines048
--     set, within NpcLineRules.Caps.Radius) may say one capped ambient line
--     (occupational routine, rivalry, running joke, harmless mishap, lineage,
--     regional / weather / night / event small talk) to that player only.
-- Facts are read from the loaded profile (Quests.Done, Stats, Progress.Atlas,
-- Grimoire, Identity.Lineage); they are never written. This service never
-- moves an NPC, changes a schedule, opens a service, starts an encounter or
-- touches inventory, gold, receipts or permissions. Essential Tavern staff
-- keep their anchored workstation (Util/NpcRoster047.anchored).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local NpcLines = require(Shared.Config.NpcLines048)
local NpcLineRules = require(Shared.Util.NpcLineRules)
local Lineages = require(Shared.Config.Lineages)
local Paths = require(Shared.Config.Paths)
local LegacyQuests = require(Shared.Config.Quests)
local Quests047 = require(Shared.Config.Quests047)
local WorldClock = require(Shared.Util.WorldClock)
local World = require(Shared.Config.World)
local Util = script.Parent.Parent.Parent.Util
local AuthoredCatalog = require(Util.AuthoredCatalog)
local NpcRapport = require(Util.NpcRapport)
local Clock = require(Util.Clock)
local Roster = require(script.Parent.Parent.Parent.Config.NpcRoster047)

local NpcLineService = {}

local TICK = 2 -- seconds between ambient checks [DEFAULT] (0.48 autonomous design)
local HURT_QUIET = 8 -- seconds after taking damage with no ambient line [DEFAULT]

local NpcLine = Net.get("NpcLine")
local DataService: any
local NpcService: any

local sessions: { [Player]: NpcLineRules.Session } = {}
local hurtAt: { [Player]: number } = {}
local questIndex = NpcRapport.questIndex(AuthoredCatalog.Quests, LegacyQuests.ById, Quests047.ById)

local function sessionOf(player: Player): NpcLineRules.Session
	local s = sessions[player]
	if not s then
		s = NpcLineRules.newSession()
		sessions[player] = s
	end
	return s
end

local function count(t: any, onlyTrue: boolean?): number
	local n = 0
	if type(t) == "table" then
		for _, v in t do
			if not onlyTrue or v == true then
				n += 1
			end
		end
	end
	return n
end

local function districtOf(id: string): string?
	local entry = Roster.ById[id]
	if entry then
		return entry.district
	end
	local npc = AuthoredCatalog.Npcs[id]
	return if npc then npc.work else nil
end

-- Read-only facts from the loaded profile (nil while it is not loaded).
local function factsFor(player: Player, id: string): NpcLineRules.Facts?
	local data = DataService and DataService:GetData(player)
	if type(data) ~= "table" then
		return nil
	end
	local district = districtOf(id)
	local quest, local_ = 0, 0
	local done = type(data.Quests) == "table" and data.Quests.Done or nil
	if type(done) == "table" then
		for questId, finished in done do
			local def = if finished then questIndex[questId] else nil
			if def then
				if def.giver == id then
					quest += 1
				end
				if district and def.location == district then
					local_ += 1
				end
			end
		end
	end
	local stats = type(data.Stats) == "table" and data.Stats or {}
	local identity = type(data.Identity) == "table" and data.Identity or {}
	local lineage = Lineages.ById[identity.Lineage]
	local path = if identity.PathChosen then Paths.ById[identity.Path] else nil
	return {
		quest = quest,
		district = local_,
		boss = if type(stats.Bosses) == "number" then stats.Bosses else 0,
		extraction = if type(stats.Extractions) == "number" then stats.Extractions else 0,
		discovery = count(type(data.Progress) == "table" and data.Progress.Atlas or nil),
		grimoire = count(data.Grimoire, true),
		lineage = if lineage then lineage.displayName else nil,
		element = if lineage then Text.get(`World.Family.{lineage.family}`) else nil,
		path = if lineage and path then path.id else nil,
		pathMatch = if lineage and path then path.primary.element == lineage.family else nil,
	}
end

local function resolve(pick: NpcLineRules.Pick): string
	if pick.text then
		return pick.text
	end
	local key = pick.key or ""
	return if pick.values then Text.format(key, pick.values) else Text.get(key)
end

local function send(player: Player, model: Model?, text: string, kind: string, speaker: string, motif: string?)
	NpcLine:FireClient(player, model, text, kind, speaker, motif)
end

-- NpcService's Talk prompt (World048 only).
local function onTalk(
	player: Player,
	id: string,
	model: Model,
	displayName: string,
	lines: { string },
	line: string,
	blocked: boolean
): boolean
	local facts = factsFor(player, id)
	local pick = if facts
		then NpcLineRules.talk(NpcLines, id, facts, sessionOf(player), os.clock(), lines, blocked)
		else nil
	send(player, model, if pick then resolve(pick) else line, "talk", displayName)
	return true
end

local function rootOf(instance: Instance?): BasePart?
	if instance and instance:IsA("Model") then
		local root = instance.PrimaryPart or instance:FindFirstChild("HumanoidRootPart")
		return if root and root:IsA("BasePart") then root else nil
	end
	return nil
end

local function context(region: string?, near: { [string]: boolean }, combat: boolean): NpcLineRules.Context
	local now = Clock.now()
	local cycle = (World.DayMinutes + World.NightMinutes) * 60
	local weather = workspace:GetAttribute("Weather")
	local event = workspace:GetAttribute("ActiveEvent")
	return {
		combat = combat,
		region = region,
		weather = if typeof(weather) == "string" then weather else nil,
		weatherKey = if typeof(weather) == "string" then `{weather}:{math.floor(now / 240)}` else nil,
		nightKey = if WorldClock.isNight(now) then tostring(math.floor(now / cycle)) else nil,
		eventKey = if typeof(event) == "string" then event else nil,
		near = near,
	}
end

local function tick()
	local npcs: { { id: string, model: Model, root: BasePart } } = {}
	for _, model in CollectionService:GetTagged(MapTags.Npc) do
		local id = model:GetAttribute("NpcId")
		local root = rootOf(model)
		if typeof(id) == "string" and NpcLines.Sets[id] and root and model:IsDescendantOf(workspace) then
			table.insert(npcs, { id = id, model = model :: Model, root = root })
		end
	end
	if #npcs == 0 then
		return
	end
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local me = character and character:FindFirstChild("HumanoidRootPart")
		if not me or not me:IsA("BasePart") then
			continue
		end
		local best, bestDistance = nil, NpcLineRules.Caps.Radius
		local near: { [string]: boolean } = {}
		local byId: { [string]: Model } = {}
		for _, npc in npcs do
			local distance = (npc.root.Position - me.Position).Magnitude
			if distance <= NpcLineRules.Caps.PartnerRadius then
				near[npc.id] = true
				byId[npc.id] = npc.model
			end
			if distance <= bestDistance then
				best, bestDistance = npc, distance
			end
		end
		if not best then
			continue
		end
		local facts = factsFor(player, best.id)
		if not facts then
			continue
		end
		local combat = hurtAt[player] ~= nil and now - (hurtAt[player] :: number) < HURT_QUIET
		local set = NpcLines.Sets[best.id]
		local pick =
			NpcLineRules.ambient(NpcLines, best.id, facts, context(set.region, near, combat), sessionOf(player), now)
		if pick then
			local speaker = byId[pick.npc] or best.model
			send(player, speaker, resolve(pick), pick.kind, speaker.Name, pick.motif)
			local partner = if pick.partner then byId[pick.partner] else nil
			local partnerKey = pick.partnerKey
			if partner and partnerKey then
				task.delay(2.5, function()
					if player.Parent and partner.Parent then
						send(player, partner, Text.get(partnerKey), pick.kind, partner.Name)
					end
				end)
			end
		end
	end
end

local function watchHealth(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local last = humanoid.Health
	humanoid.HealthChanged:Connect(function(health: number)
		if health < last then
			hurtAt[player] = os.clock()
		end
		last = health
	end)
end

function NpcLineService:Init(registry)
	DataService = registry.DataService
	NpcService = registry.NpcService
end

function NpcLineService:Start()
	if not FeatureFlags.isEnabled("World048") then
		return -- flag off: NpcService keeps its 0.47 Notify line, no ambient lines
	end
	NpcService:SetTalkHook(onTalk)
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			watchHealth(player, character)
		end)
		if player.Character then
			task.spawn(watchHealth, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
		hurtAt[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(TICK)
			tick()
		end
	end)
end

return NpcLineService
