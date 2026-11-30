--!strict
-- Scheduled NPCs (0.3 completion). Inert while the LivingNpcs flag is off.
-- Each NPC in Config/NpcSchedules gets a body (placeholder look) and walks
-- to the anchor its schedule names for the current world time
-- (Util/WorldClock + Util/NpcRoutine). Anchors are map parts with a string
-- attribute "Anchor" = logical id (bound by the accepted crosswalk / world
-- placement tools); unbound anchors fail closed (the NPC stays put).
-- Danger (a Red player within DangerRadius) sends them to their shelter
-- anchor if bound. "Talk" prompt: their greeting line (Config/NpcSchedules
-- dialogue). Attributes on the model: "NpcId", "Activity".

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local NpcSchedules = require(Shared.Config.NpcSchedules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local WorldClock = require(Shared.Util.WorldClock)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local NpcRoutine = require(Util.NpcRoutine)
local AuthoredNpcContent = require(Util.AuthoredNpcContent)
local Prompts = require(Util.Prompts)
local Body = require(script.Parent.Parent.Parent.Enemies.Body)

local NpcService = {}

local DANGER_RADIUS = 40
local Notify = Net.get("Notify")

type Npc = { id: string, model: Model, humanoid: Humanoid, root: BasePart, target: string? }
local npcs: { Npc } = {}

-- Bound anchors in this place: logical id -> position.
local function anchors(): { [string]: Vector3 }
	local out: { [string]: Vector3 } = {}
	for _, part in CollectionService:GetTagged("Anchor") do
		local id = part:GetAttribute("Anchor")
		if part:IsA("BasePart") and typeof(id) == "string" then
			out[id] = part.Position
		end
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

local function spawnNpc(id: string, position: Vector3, authored: any?)
	local displayName = if authored then authored.name else id
	local model, humanoid, root = Body.build({
		name = displayName,
		color = Color3.fromRGB(150, 120, 90),
		health = 1e6,
		walkSpeed = 9,
		showHealth = false,
	}, position)
	model:SetAttribute("NpcId", id)
	model.Parent = workspace
	root:SetNetworkOwner(nil)
	local dialogue = if authored then authored.dialogue else NpcSchedules.Dialogue and NpcSchedules.Dialogue[id]
	local prompt =
		Prompts.create(root, { actionText = "Talk", objectText = displayName, holdDuration = 0, maxDistance = 10 })
	Prompts.onTriggered(prompt, function(player: Player)
		Notify:FireClient(player, `{displayName}: {dialogue and dialogue.greeting or "..."}`, "info")
	end)
	table.insert(npcs, { id = id, model = model, humanoid = humanoid, root = root })
end

local function step()
	local bound = anchors()
	local boundSet: { [string]: boolean } = {}
	for id in bound do
		boundSet[id] = true
	end
	local hhmm = WorldClock.hhmm(os.time())
	for _, npc in npcs do
		local authored = (AuthoredNpcContent :: any)[npc.id]
		local rows = if authored then authored.schedule else NpcSchedules.ByNpc[npc.id]
		local shelter = if authored then authored.shelter else NpcSchedules.Shelters and NpcSchedules.Shelters[npc.id]
		local decision = NpcRoutine.decide(rows, hhmm, boundSet, dangerNear(npc.root.Position), shelter)
		npc.model:SetAttribute("Activity", decision.activity)
		if decision.anchor and decision.anchor ~= npc.target then
			npc.target = decision.anchor
			npc.humanoid:MoveTo(bound[decision.anchor])
		elseif not decision.anchor then
			npc.target = nil
			npc.humanoid:MoveTo(npc.root.Position) -- stop (fail closed / cower)
		end
	end
end

function NpcService:Start()
	if not FeatureFlags.isEnabled("LivingNpcs") then
		return
	end
	local bound = anchors()
	local hasAuthored = false
	for id, authored in AuthoredNpcContent :: any do
		local start = bound[authored.workAnchor]
		if start then
			hasAuthored = true
			spawnNpc(id, start, authored)
		end
	end
	if not hasAuthored then
		for id, rows in NpcSchedules.ByNpc do
			local first = rows[1] and bound[rows[1].anchor]
			local start = first or (bound["TAVERN"] or Vector3.new(0, 5, 0))
			spawnNpc(id, start, nil)
		end
	end
	task.spawn(function()
		while true do
			step()
			task.wait(2)
		end
	end)
end

return NpcService
