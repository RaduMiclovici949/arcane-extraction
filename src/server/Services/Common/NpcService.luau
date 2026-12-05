--!strict
-- Scheduled NPCs (0.3 completion). Inert while the LivingNpcs flag is off.
-- Each NPC in Config/NpcSchedules gets a body (placeholder look) and walks
-- to the anchor its schedule names for the current world time
-- (Util/WorldClock + Util/NpcRoutine). Anchors are map parts with a string
-- attribute "Anchor" = logical id (bound by the accepted crosswalk / world
-- placement tools). Authored routes require every waypoint to be bound.
-- Danger (a Red player within DangerRadius) sends them to their shelter
-- anchor if bound. "Talk" prompt: their greeting line (Config/NpcSchedules
-- dialogue). Attributes on the model: "NpcId", "Activity".
-- 0.46: authored NPCs speak by the approved precedence (Util/NpcDialogue:
-- the player's active quest from them, danger, routine, rumor and unlocked
-- topic, greeting); an NPC that cannot make progress towards its next point
-- tries the next route point (alternate edge), then resets to a safe local
-- anchor while no player can see it (Util/NpcRoutine.recovery).
-- 0.46 WP16:
--   * FD42.14: one reusable route network per place (Util/RouteNetwork:
--     every authored route + every bound anchor); NPCs walk node to node
--     with local pathfinding and blocked-leg recovery (Enemies/Navigator).
--   * WS.28: only NPCs near players simulate (Util/NpcSimulation); dormant
--     ones are placed where their schedule says, out of every player's view.
--     Attributes "Simulated" (bool) and "Occupying" (anchor id).
--   * WS.29: danger response by one priority resolver (Util/DangerResponse):
--     shelter / flee > observe / report > investigate (NoiseService ->
--     NpcService:Hear) > routine. Attribute "Response".
-- 0.47 D01 (NpcRoster047 flag): the 79 new roster NPCs (server
--   Config/NpcRoster047, Util/NpcRoster047) join the same framework; their
--   bible anchors are derived from real catalog anchors of their district
--   (marker parts tagged Anchor, attribute DerivedFrom). They talk through
--   Util/NpcRapport (relationship tier + rumors from saved facts only).
--   Essential Tavern staff stay at their workstation all day (no wander, no
--   noise investigation). Attributes "NpcKind", "DistrictId", "Essential".
-- 0.49 (founder F18 / F20; rules Util/NpcPlacement, live side Util/NpcGround):
--   * F18: an NPC never stops on the exact point another uses. Shared
--     anchors (district shelters, site entries, the route hub, the Tavern
--     shelter) hand out claimed spots in rings; intermediate route / network
--     nodes get a personal lane offset; bodies are in the Npc collision
--     group (they pass through each other, never stand on one).
--   * F20: openings are no-go for paths (PathfindingModifier volumes), the
--     walk probes the ground ahead, a spot is never claimed in an opening,
--     and an NPC that falls (or loses its body) is put back on its route.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local NpcSchedules = require(Shared.Config.NpcSchedules)
local MapTags = require(Shared.Util.MapTags)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Schedule = require(Shared.Util.Schedule)
local WorldClock = require(Shared.Util.WorldClock)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local NpcRoutine = require(Util.NpcRoutine)
local AuthoredNpcContent = require(Util.AuthoredNpcContent)
local AuthoredCatalog = require(Util.AuthoredCatalog)
local NpcDialogue = require(Util.NpcDialogue)
local Prompts = require(Util.Prompts)
local Services = require(Util.AuthoredNpcServices)
local RouteNetwork = require(Util.RouteNetwork)
local NpcSimulation = require(Util.NpcSimulation)
local DangerResponse = require(Util.DangerResponse)
local NpcRoster047 = require(Util.NpcRoster047)
local NpcRapport = require(Util.NpcRapport)
local Build = require(Util.Build)
local Roster = require(script.Parent.Parent.Parent.Config.NpcRoster047)
local Trails = require(script.Parent.Parent.Parent.Config.TreasureTrails)
local LegacyQuests = require(Shared.Config.Quests)
local Quests047 = require(Shared.Config.Quests047)
local QuestRules047 = require(Shared.Util.QuestRules047)
local Exploration047 = require(Shared.Config.Exploration047)
local Secrets = require(Shared.Config.Secrets)
local Body = require(script.Parent.Parent.Parent.Enemies.Body)
local Navigator = require(script.Parent.Parent.Parent.Enemies.Navigator)
local NpcGround = require(Util.NpcGround)
local NpcPlacement = require(Util.NpcPlacement)

local NpcService = {}
NpcService.OptionalDependencies = { "MerchantService", "VeiledExchangeService" }
local npcServices: any

local DANGER_RADIUS = 40
local Notify = Net.get("Notify")

type Npc = {
	id: string,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	authored: AuthoredNpcContent.Record?,
	route: string?,
	waypoint: number,
	stuck: number, -- steps without progress towards the destination
	lastPosition: Vector3?,
	nav: Navigator.Nav,
	mode: NpcSimulation.Mode,
	heard: { position: Vector3, at: number }?,
	netTarget: string?,
	netPath: { string }?,
	netIndex: number,
	essential: boolean, -- 0.47 D01: anchored Tavern staff (no noise investigation)
	owner: string, -- 0.49: claim owner key (Util/NpcGround)
	lane: Vector3, -- 0.49: personal offset on intermediate nodes
	watch: NpcGround.Watch, -- 0.49 F20: last safe ground
	spotFor: Vector3?, -- 0.49 F18: the point the current claim was made for
	spot: Vector3?,
}

local network: RouteNetwork.Graph = RouteNetwork.new()
local HEARD_SECONDS = 8 -- looks at a noise this long
local FLEE_DISTANCE = 25

-- 0.48 WP05: NpcLineService's presentation hook (World048 only; nil = 0.47
-- behaviour). Receives the line NpcService chose; returns true when it showed
-- a line itself. It can never change a schedule, a service or a quest.
export type TalkHook = (
	player: Player,
	id: string,
	model: Model,
	displayName: string,
	lines: { string },
	line: string,
	blocked: boolean
) -> boolean
local talkHook: TalkHook? = nil

function NpcService:SetTalkHook(hook: TalkHook?)
	talkHook = hook
end

-- Talk counter per player and NPC: talking again soon steps to the next line.
local talks: { [Player]: { [string]: { n: number, at: number } } } = {}
local TALK_MEMORY = 45

-- Quests by giver, and the quest ids behind each unlocked topic title.
local questsByGiver: { [string]: { string } } = {}
local questIdsByTitle: { [string]: { string } } = {}
for id, def in AuthoredCatalog.Quests do
	questsByGiver[def.giver] = questsByGiver[def.giver] or {}
	table.insert(questsByGiver[def.giver], id)
	questIdsByTitle[def.title] = questIdsByTitle[def.title] or {}
	table.insert(questIdsByTitle[def.title], id)
end

local function dialogueContext(player: Player, npcId: string, authored: AuthoredNpcContent.Record, activity: any)
	local data = npcServices and npcServices.data and npcServices.data:GetData(player)
	local quests = data and data.Quests
	local context: NpcDialogue.Context = { activity = if typeof(activity) == "string" then activity else nil }
	if not quests then
		return context
	end
	local given: { string } = questsByGiver[npcId] or {}
	for _, id in given do
		if quests.Authored and quests.Authored[id] then
			local def = AuthoredCatalog.Quests[id]
			context.quest = { title = def.title, hint = def.hint or def.playerText }
			break
		end
	end
	local topic = authored.dialogue.unlockedTopic
	local behind: { string } = if topic then questIdsByTitle[topic] or {} else {}
	for _, id in behind do
		if quests.Done and quests.Done[id] then
			context.topicUnlocked = true
		end
	end
	return context
end

-- 0.47 D01: rumor targets and quest facts for the roster NPCs (read only).
-- 0.47 D seams: the Quests047 quests count for their roster giver and district.
local questIndex = NpcRapport.questIndex(AuthoredCatalog.Quests, LegacyQuests.ById, Quests047.ById)
local rumorTargets: { [string]: NpcRapport.Target } = {}
local function resolveRumors()
	local secrets: { [string]: boolean } = {}
	-- 0.47 D seams: an exploration secret is a rumor target only where its
	-- batch is built (Exploration047 + AuthoredWorld); else the trail serves.
	local explored = FeatureFlags.isEnabled("Exploration047") and FeatureFlags.isEnabled("AuthoredWorld")
	for id in Secrets.ById do
		if explored or not Exploration047.SecretById[id] then
			secrets[id] = true
		end
	end
	for id in AuthoredCatalog.Secrets do
		secrets[id] = true
	end
	local live = FeatureFlags.isEnabled("TreasureTrails") and FeatureFlags.isEnabled("AuthoredWorld")
	local sources: NpcRapport.Sources = { secrets = secrets, trails = if live then Trails.Trails else {} }
	for _, rumor in Roster.Rumors do
		local target = NpcRapport.resolve(rumor.target, sources)
		if target then
			rumorTargets[rumor.npc] = target
		end
	end
end

local function rosterLines(player: Player, entry: any, activity: any): { string }
	local target = rumorTargets[entry.id]
	local data = npcServices and npcServices.data and npcServices.data:GetData(player)
	local receipts = npcServices and npcServices.receipts
	local facts = NpcRapport.facts(entry, data, questIndex, target, function(key: string): boolean
		return receipts ~= nil and receipts:Has(player, key)
	end, player:GetAttribute("RunState") == "Red", FeatureFlags.isEnabled("Factions047"))
	local context: NpcDialogue.Context = { activity = if typeof(activity) == "string" then activity else nil }
	local quests = data and data.Quests
	for questId, def in AuthoredCatalog.Quests do
		if def.giver == entry.id and quests and quests.Authored and quests.Authored[questId] then
			context.quest = { title = def.title, hint = def.hint or def.playerText }
			break
		end
	end
	-- 0.47 D seams: an active Quests047 quest this NPC gave (its current step)
	if context.quest == nil and quests and quests.Authored then
		for _, def in Quests047.List do
			local active = if def.giver == entry.id then quests.Authored[def.id] else nil
			if active and active.q047 then
				local _, step = QuestRules047.current(def, active)
				context.quest = { title = def.title, hint = if step then step.label else def.turnIn }
				break
			end
		end
	end
	return NpcRapport.lines(entry, facts, target, context), context
end

local function playerSees(position: Vector3, range: number): boolean
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - position).Magnitude <= range then
			return true
		end
	end
	return false
end
local npcs: { [string]: Npc } = {}

-- Bound anchors in this place: logical id -> position.
local function anchors(): { [string]: Vector3 }
	local out: { [string]: Vector3 } = {}
	local duplicates: { [string]: boolean } = {}
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		local id = part:GetAttribute("Anchor")
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and typeof(id) == "string" then
			if out[id] then
				duplicates[id] = true
			end
			out[id] = part.Position
		end
	end
	for id in duplicates do
		out[id] = nil
	end
	return out
end

-- The nearest wanted wizard within DangerRadius, if any.
local function threatNear(position: Vector3): Vector3?
	local best: Vector3? = nil
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if
			root
			and player:GetAttribute("RunState") == "Red"
			and (root.Position - position).Magnitude <= DANGER_RADIUS
			and (best == nil or (root.Position - position).Magnitude < (best - position).Magnitude)
		then
			best = root.Position
		end
	end
	return best
end

local function playerPositions(): { Vector3 }
	local out: { Vector3 } = {}
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			table.insert(out, root.Position)
		end
	end
	return out
end

-- FD42.14: the next network node towards anchor `goal` (nil = not connected).
local function networkStep(npc: Npc, goal: string): Vector3?
	if npc.netTarget ~= goal then
		npc.netTarget = goal
		local start = RouteNetwork.nearest(network, npc.root.Position, RouteNetwork.AttachRange)
		npc.netPath = if start then RouteNetwork.path(network, start, goal) else nil
		npc.netIndex = 1
	end
	local path = npc.netPath
	if not path then
		return nil
	end
	while npc.netIndex < #path and (npc.root.Position - network.nodes[path[npc.netIndex]]).Magnitude <= 4 do
		npc.netIndex += 1
	end
	return network.nodes[path[npc.netIndex]]
end

-- 0.49 F18: the NPC's own spot near `point` (claimed once per point).
local function spotNear(npc: Npc, point: Vector3): Vector3
	local before = npc.spotFor
	if before and npc.spot and (before - point).Magnitude < 1 then
		return npc.spot :: Vector3
	end
	npc.spotFor = point
	local spot = NpcGround.claim(npc.owner, point)
	npc.spot = spot
	return spot
end

local function startPosition(
	record: AuthoredNpcContent.Record,
	row: Schedule.Row,
	bound: { [string]: Vector3 }
): Vector3?
	local route = record.routes[row.anchor]
	if not route then
		return bound[row.anchor]
	end
	for _, waypoint in route do
		if not bound[waypoint] then
			return nil
		end
	end
	return bound[route[1]]
end

local function spawnNpc(id: string, anchorAt: Vector3, authored: AuthoredNpcContent.Record?)
	local owner = `npc:{id}`
	local position = NpcGround.claim(owner, anchorAt) -- 0.49 F18: never spawned on another NPC
	local displayName = if authored then authored.name else id
	local model, humanoid, root = Body.build({
		name = displayName,
		color = Color3.fromRGB(150, 120, 90),
		health = 1e6,
		walkSpeed = 9,
		showHealth = false,
	}, position)
	model:SetAttribute("NpcId", id)
	local entry = Roster.ById[id]
	local essential = FeatureFlags.isEnabled("NpcRoster047") and NpcRoster047.isEssential(id)
	if entry then
		model:SetAttribute("NpcKind", entry.kind)
		model:SetAttribute("DistrictId", entry.district)
	end
	model:SetAttribute("Essential", essential)
	if authored then
		root:SetAttribute("Station", "Quests")
		model:SetAttribute("NpcRole", if entry then entry.role else authored.role)
		root:SetAttribute("Giver", id)
		CollectionService:AddTag(root, MapTags.Station)
		CollectionService:AddTag(model, MapTags.Npc)
	end
	NpcGround.setBody(model) -- 0.49 F18: NPCs never stand on each other
	model.Parent = workspace
	root:SetNetworkOwner(nil)
	if authored and FeatureFlags.isEnabled("AuthoredWorld") then
		Services.bind(model, authored.role, npcServices)
	end
	local fixtureDialogue = NpcSchedules.Dialogue[id]
	local prompt =
		Prompts.create(root, { actionText = "Talk", objectText = displayName, holdDuration = 0, maxDistance = 10 })
	Prompts.onTriggered(prompt, function(player: Player)
		local line = if fixtureDialogue then fixtureDialogue.greeting else "..."
		if authored then
			local activity = model:GetAttribute("Activity")
			local lines: { string }, context: NpcDialogue.Context
			if entry then
				lines, context = rosterLines(player, entry, activity)
			else
				context = dialogueContext(player, id, authored, activity)
				lines = NpcDialogue.lines(authored.dialogue, context)
			end
			local mine = talks[player] or {}
			talks[player] = mine
			local last = mine[id]
			local now = os.clock()
			local n = if last and now - last.at <= TALK_MEMORY then last.n + 1 else 1
			mine[id] = { n = n, at = now }
			line = NpcDialogue.pick(lines, n)
			-- 0.48 WP05 (World048 only; NpcLineService): presentation of the line.
			-- Quest, danger and law lines are passed through unchanged (blocked).
			local hook = talkHook
			if hook then
				local blocked = context.quest ~= nil
					or activity == "shelter"
					or activity == "cower"
					or player:GetAttribute("RunState") == "Red"
				if hook(player, id, model, displayName, lines, line, blocked) then
					return
				end
			end
		end
		Notify:FireClient(player, `{displayName}: {line}`, "info")
	end)
	npcs[id] = {
		id = id,
		model = model,
		humanoid = humanoid,
		root = root,
		authored = authored,
		waypoint = 1,
		stuck = 0,
		nav = Navigator.new(humanoid, root, { probe = true }),
		mode = "Active",
		netIndex = 1,
		essential = essential,
		owner = owner,
		lane = NpcPlacement.lane(NpcPlacement.hash(id)),
		watch = { safe = position },
		spotFor = anchorAt,
		spot = position,
	}
end

local function step(bound: { [string]: Vector3 }, localRecords: { [string]: AuthoredNpcContent.Record })
	local boundSet: { [string]: boolean } = {}
	for id in bound do
		boundSet[id] = true
	end
	local hhmm = WorldClock.hhmm(os.time())
	for id, record in localRecords do
		local row = Schedule.at(record.schedule, hhmm)
		local at = row and startPosition(record, row, bound)
		local npc = npcs[id]
		if at and not npc then
			spawnNpc(id, at, record)
		elseif not at and npc then
			npc.model:Destroy()
			npcs[id] = nil
		end
	end
	local players = playerPositions()
	local now = os.clock()
	for id, npc in npcs do
		-- 0.49 F20: a lost body respawns next step; a fallen one goes back
		local ground = NpcGround.watch(npc.watch, npc.humanoid, npc.root)
		if ground == "lost" then
			npc.model:Destroy()
			npcs[id] = nil
			NpcGround.release(npc.owner)
			continue
		elseif ground == "fell" then
			local back = NpcGround.recoverTo(npc.watch, npc.spot or npc.root.Position)
			Navigator.snap(npc.nav, back)
			npc.watch.safe = back
			npc.netTarget = nil
			npc.netPath = nil
			npc.stuck = 0
			npc.lastPosition = nil
		end
		local authored = npc.authored
		local rows = if authored then authored.schedule else NpcSchedules.ByNpc[npc.id]
		local shelter = if authored then authored.shelter else NpcSchedules.Shelters and NpcSchedules.Shelters[npc.id]
		-- WS.28: simulate only near players
		npc.mode = NpcSimulation.mode(npc.root.Position, players, npc.mode)
		npc.model:SetAttribute("Simulated", npc.mode == "Active")
		-- WS.29: one priority resolver for the danger response
		local threat = if npc.mode == "Active" then threatNear(npc.root.Position) else nil
		local heard = npc.heard
		if heard and now - heard.at > HEARD_SECONDS then
			npc.heard = nil
			heard = nil
		end
		local response = DangerResponse.resolve({
			threat = threat ~= nil,
			shelter = shelter ~= nil and boundSet[shelter] == true,
			heard = heard ~= nil,
		})
		local danger = response.action == "Shelter" or response.action == "Flee"
		local decision = NpcRoutine.decide(rows, hhmm, boundSet, danger, shelter)
		local row = Schedule.at(rows, hhmm)
		local routeId = if authored and row then row.anchor else nil
		local route = if authored and routeId then authored.routes[routeId] else nil
		local destination = if decision.anchor then bound[decision.anchor] else nil
		local goal = decision.anchor -- the logical anchor walked to over the network
		if npc.route ~= routeId then
			npc.waypoint = 1
		end
		if route and not danger then
			for _, waypoint in route do
				if not boundSet[waypoint] then
					route = nil
					break
				end
			end
			destination = nil
			goal = nil
			if route then
				while npc.waypoint < #route and (npc.root.Position - bound[route[npc.waypoint]]).Magnitude <= 4 do
					npc.waypoint += 1
				end
				destination = bound[route[npc.waypoint]]
			end
		end
		npc.route = routeId
		local occupying = if route and not danger then route[#route] else decision.anchor
		npc.model:SetAttribute("Occupying", occupying)
		npc.model:SetAttribute("Activity", decision.activity)
		if npc.mode == "Dormant" then
			-- WS.28: no walking or observing; the schedule advances logically
			local anchorAt = if occupying then bound[occupying] else nil
			local scheduled = if anchorAt then spotNear(npc, anchorAt) else nil -- 0.49 F18
			local snap = NpcSimulation.logicalStep(npc.root.Position, scheduled, players)
			if snap then
				Navigator.snap(npc.nav, snap)
				npc.watch.safe = snap
				if route then
					npc.waypoint = #route
				end
			end
			npc.stuck = 0
			npc.lastPosition = nil
			npc.model:SetAttribute("Response", "Routine")
			continue
		end
		local fleeing = false
		if response.action == "Flee" and threat then
			local away = Vector3.new(npc.root.Position.X - threat.X, 0, npc.root.Position.Z - threat.Z)
			destination = npc.root.Position
				+ (if away.Magnitude > 0.01 then away.Unit else Vector3.xAxis) * FLEE_DISTANCE
			goal = nil
			fleeing = true
		elseif response.action == "Investigate" and heard then
			destination = heard.position
			goal = nil
		end
		-- 0.49 F18 / F20: stop on a claimed spot of its own; pass intermediate
		-- nodes on a personal lane; never aim into an opening
		if goal and destination then
			local final = destination
			local node = networkStep(npc, goal) -- FD42.14: over the route network
			destination = if node and (node - final).Magnitude > 0.5
				then NpcGround.clear(node + npc.lane)
				else spotNear(npc, final)
		else
			npc.netTarget = nil
			npc.netPath = nil
			if destination and fleeing then
				destination = NpcGround.clear(destination)
			elseif destination and route and not danger and npc.waypoint < #route then
				destination = NpcGround.clear(destination + npc.lane)
			elseif destination then
				destination = spotNear(npc, destination)
			end
		end
		local recovery = NpcRoutine.recovery(npc.stuck, npc.lastPosition, npc.root.Position, destination)
		npc.stuck = recovery.stuck
		npc.lastPosition = npc.root.Position
		if recovery.action == "alternate" then
			local netPath = npc.netPath
			if route and npc.waypoint < #route then
				npc.waypoint += 1 -- the next authored point: another edge around the blockage
				destination = NpcGround.clear(bound[route[npc.waypoint]] + npc.lane)
			elseif netPath and npc.netIndex < #netPath then
				npc.netIndex += 1 -- the next network node
				destination = NpcGround.clear(network.nodes[netPath[npc.netIndex]] + npc.lane)
			end
		elseif recovery.action == "reset" and not playerSees(npc.root.Position, NpcRoutine.ResetHiddenRange) then
			local home = if authored then bound[authored.home] or bound[authored.workAnchor] else nil
			local safe = destination or (if home then spotNear(npc, home) else nil)
			if safe then
				Navigator.snap(npc.nav, safe)
				npc.watch.safe = safe
			end
			npc.stuck = 0
		end
		npc.model:SetAttribute("Response", response.action)
		if destination then
			Navigator.go(npc.nav, destination)
		elseif npc.nav.status ~= "idle" then
			Navigator.stop(npc.nav)
		end
	end
end

-- WS.29: a noise near a simulated NPC makes it look (NoiseService).
function NpcService:Hear(position: Vector3, radius: number)
	local now = os.clock()
	for _, npc in npcs do
		if
			npc.mode == "Active"
			and not npc.essential
			and (npc.root.Position - position).Magnitude <= radius
			and (not npc.heard or now - npc.heard.at > HEARD_SECONDS)
		then
			npc.heard = { position = position, at = now }
		end
	end
end

function NpcService:Init(registry)
	npcServices = {
		merchant = registry.MerchantService,
		veiled = registry.VeiledExchangeService,
		duties = registry.NpcDutyService,
		inventory = registry.InventoryService,
		combat = registry.CombatService,
		data = registry.DataService,
		raid = registry.RaidService,
		receipts = registry.ReceiptService,
	}
end

function NpcService:Start()
	if not FeatureFlags.isEnabled("LivingNpcs") then
		return
	end
	NpcGround.install() -- 0.49 F20: openings are no-go before anyone walks
	local bound = anchors()
	local roster = FeatureFlags.isEnabled("NpcRoster047")
	local records: { [string]: AuthoredNpcContent.Record } = {}
	for id, record in AuthoredNpcContent do
		records[id] = if roster and NpcRoster047.isEssential(id) then NpcRoster047.anchored(record) else record
	end
	if roster then
		-- 0.47 D01: derived bible anchors as real marker parts beside their base
		local folder = Instance.new("Folder")
		folder.Name = "NpcRoster047 Anchors"
		for id, position in NpcRoster047.derive(bound) do
			local marker = Build.part(folder, "Anchor", Vector3.one, CFrame.new(position), Color3.new(0.5, 0.5, 0.5))
			marker.Transparency = 1
			marker.CanCollide, marker.CanQuery, marker.CanTouch = false, false, false
			marker:SetAttribute("Anchor", id)
			marker:SetAttribute("AnchorKind", "npc047")
			marker:SetAttribute("DerivedFrom", Roster.Anchors[id].base)
			CollectionService:AddTag(marker, MapTags.Anchor)
			bound[id] = position
		end
		folder.Parent = workspace
		for id, record in NpcRoster047.records() do
			records[id] = record
		end
		resolveRumors()
	end
	local localRecords: { [string]: AuthoredNpcContent.Record } = {}
	for id, record in records do
		if bound[record.home] or bound[record.workAnchor] then
			localRecords[id] = record
		end
	end
	-- FD42.14: one network for every NPC here (authored routes + anchors)
	local routes: { { string } } = {}
	for _, record in localRecords do
		for _, route in record.routes do
			table.insert(routes, route)
		end
	end
	network = RouteNetwork.fromRoutes(routes, bound)
	for id, position in bound do
		RouteNetwork.attach(network, id, position)
	end
	if next(localRecords) == nil then
		for id, rows in NpcSchedules.ByNpc do
			local first = rows[1] and bound[rows[1].anchor]
			local start = first or (bound["TAVERN"] or Vector3.new(0, 5, 0))
			spawnNpc(id, start, nil)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		talks[player] = nil
	end)
	task.spawn(function()
		while true do
			step(bound, localRecords)
			task.wait(2)
		end
	end)
end

return NpcService
