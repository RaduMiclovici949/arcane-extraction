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
local Prompts = require(Util.Prompts)
local Services = require(Util.AuthoredNpcServices)
local Body = require(script.Parent.Parent.Parent.Enemies.Body)

local NpcService = {}
NpcService.OptionalDependencies = { "MerchantService" }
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
}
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

local function dangerNear(position: Vector3): boolean
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if
			root
			and player:GetAttribute("RunState") == "Red"
			and (root.Position - position).Magnitude <= DANGER_RADIUS
		then
			return true
		end
	end
	return false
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

local function spawnNpc(id: string, position: Vector3, authored: AuthoredNpcContent.Record?)
	local displayName = if authored then authored.name else id
	local model, humanoid, root = Body.build({
		name = displayName,
		color = Color3.fromRGB(150, 120, 90),
		health = 1e6,
		walkSpeed = 9,
		showHealth = false,
	}, position)
	model:SetAttribute("NpcId", id)
	if authored then
		root:SetAttribute("Station", "Quests")
		model:SetAttribute("NpcRole", authored.role)
		root:SetAttribute("Giver", id)
		CollectionService:AddTag(root, MapTags.Station)
		CollectionService:AddTag(model, MapTags.Npc)
	end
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
			local dialogue = authored.dialogue
			local activity = model:GetAttribute("Activity")
			if activity == "shelter" or activity == "cower" then
				line = dialogue.danger or dialogue.greeting
			elseif activity == "work" then
				line = dialogue.work or dialogue.help or dialogue.greeting
			elseif activity == "socialize" then
				line = dialogue.rumor or dialogue.offDuty or dialogue.greeting
			else
				line = dialogue.offDuty or dialogue.greeting
			end
		end
		Notify:FireClient(player, `{displayName}: {line}`, "info")
	end)
	npcs[id] = { id = id, model = model, humanoid = humanoid, root = root, authored = authored, waypoint = 1 }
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
	for _, npc in npcs do
		local authored = npc.authored
		local rows = if authored then authored.schedule else NpcSchedules.ByNpc[npc.id]
		local shelter = if authored then authored.shelter else NpcSchedules.Shelters and NpcSchedules.Shelters[npc.id]
		local danger = dangerNear(npc.root.Position)
		local decision = NpcRoutine.decide(rows, hhmm, boundSet, danger, shelter)
		local row = Schedule.at(rows, hhmm)
		local routeId = if authored and row then row.anchor else nil
		local route = if authored and routeId then authored.routes[routeId] else nil
		local destination = if decision.anchor then bound[decision.anchor] else nil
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
			if route then
				while npc.waypoint < #route and (npc.root.Position - bound[route[npc.waypoint]]).Magnitude <= 4 do
					npc.waypoint += 1
				end
				destination = bound[route[npc.waypoint]]
			end
		end
		npc.route = routeId
		npc.model:SetAttribute("Activity", decision.activity)
		npc.humanoid:MoveTo(destination or npc.root.Position)
	end
end

function NpcService:Init(registry)
	npcServices = {
		merchant = registry.MerchantService,
		duties = registry.NpcDutyService,
		inventory = registry.InventoryService,
		combat = registry.CombatService,
		data = registry.DataService,
		raid = registry.RaidService,
	}
end

function NpcService:Start()
	if not FeatureFlags.isEnabled("LivingNpcs") then
		return
	end
	local bound = anchors()
	local localRecords: { [string]: AuthoredNpcContent.Record } = {}
	for id, record in AuthoredNpcContent do
		if bound[record.home] or bound[record.workAnchor] then
			localRecords[id] = record
		end
	end
	if next(localRecords) == nil then
		for id, rows in NpcSchedules.ByNpc do
			local first = rows[1] and bound[rows[1].anchor]
			local start = first or (bound["TAVERN"] or Vector3.new(0, 5, 0))
			spawnNpc(id, start, nil)
		end
	end
	task.spawn(function()
		while true do
			step(bound, localRecords)
			task.wait(2)
		end
	end)
end

return NpcService
