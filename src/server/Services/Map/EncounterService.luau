--!strict
-- Boss encounters in a map (0.3 completion, F02). Inert while the
-- Encounters flag is off. Rules: Util/EncounterRules + Util/Contribution.
--   * Spawns the bound stand-in enemy (Config/Encounters) at the arena,
--     health scaled; "EncounterId" / "EncounterPhase" attributes on the model
--     and a notice when the phase changes (three beats).
--   * Credit = effective damage dealt by players to the boss (server-side
--     CombatService facts only).
--   * Full wipe (no living contributor within the arena for wipeSeconds):
--     the boss heals, the attempt's credit is cleared, same instance id.
--   * Defeat: each eligible contributor in the server gets the personal
--     claim once through ReceiptService ("boss:<instanceId>"), as run gold.
-- Live spawns need a bound arena (Config/Encounters.Arenas, empty until the
-- crosswalk is accepted): unbound = fail closed. Studio only:
-- ServerStorage.DebugStartEncounter:Fire(encounterId, position).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Encounters = require(Shared.Config.Encounters)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local MapTags = require(Shared.Util.MapTags)
local Util = script.Parent.Parent.Parent.Util
local EncounterRules = require(Util.EncounterRules)
local Contribution = require(Util.Contribution)
local Prompts = require(Util.Prompts)

local EncounterService = {}

local AIService: any
local CombatService: any
local RaidService: any
local ReceiptService: any
local Notify = Net.get("Notify")

type Running = {
	def: Encounters.Binding,
	instance: EncounterRules.Instance,
	humanoid: Humanoid,
	model: Model,
	center: Vector3,
	phase: number,
	quietSince: number?,
}
local running: { [Humanoid]: Running } = {}
local counter = 0

local function notifyAll(text: string, kind: string)
	for _, player in Players:GetPlayers() do
		Notify:FireClient(player, text, kind)
	end
end

local function settle(entry: Running)
	local key = EncounterRules.receiptKey(entry.instance)
	for _, userId in EncounterRules.succeed(entry.instance) do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			local outcome = ReceiptService:Claim(player, key, "Boss", function()
				if not RaidService:AddCarriedGold(player, entry.def.rewardGold) then
					error("not in a run")
				end
			end)
			if outcome == "committed" then
				Notify:FireClient(player, `{entry.def.displayName} defeated: +{entry.def.rewardGold} gold.`, "good")
			end
		end
	end
end

function EncounterService:Start_(encounterId: string, position: Vector3): Model?
	local def = Encounters.ById[encounterId]
	if not def or not FeatureFlags.isEnabled("Encounters") then
		return nil
	end
	local model = AIService:Spawn(def.enemy, position)
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	if not model or not humanoid then
		return nil
	end
	counter += 1
	humanoid.MaxHealth *= def.healthScale
	humanoid.Health = humanoid.MaxHealth
	model:SetAttribute("EncounterId", def.id)
	model:SetAttribute("EncounterPhase", 1)
	local entry: Running = {
		def = def,
		instance = EncounterRules.new(`{def.id}:{game.JobId ~= "" and game.JobId or "studio"}:{counter}`),
		humanoid = humanoid,
		model = model,
		center = position,
		phase = 1,
	}
	running[humanoid] = entry
	humanoid.Died:Connect(function()
		if running[humanoid] == entry then
			running[humanoid] = nil
			settle(entry)
		end
	end)
	notifyAll(`{def.displayName} has awakened: {def.phases[1]}.`, "info")
	return model
end

-- Starts an encounter at its bound arena (fails closed when unbound).
function EncounterService:StartAtArena(encounterId: string): Model?
	local def = Encounters.ById[encounterId]
	if not def then
		return nil
	end
	for _, entry in running do
		if entry.def.id == encounterId then
			return nil
		end
	end
	local position = Encounters.Arenas[def.arena]
	local marker: BasePart? = nil
	for _, instance in CollectionService:GetTagged(MapTags.EncounterArena) do
		if
			instance:IsA("BasePart")
			and instance:IsDescendantOf(workspace)
			and instance:GetAttribute("EncounterId") == encounterId
		then
			if marker then
				return nil
			end
			marker = instance
		end
	end
	if marker then
		position = marker.Position
	end
	if not position then
		return nil
	end
	return self:Start_(encounterId, position)
end

local function onDamaged(humanoid: Humanoid, info: any)
	local entry = running[humanoid]
	if not entry or not info.source or info.amount <= 0 then
		return
	end
	Contribution.record(entry.instance.ledger, info.source.UserId, info.amount)
	entry.quietSince = nil
	local phase = EncounterRules.phase(humanoid.Health / math.max(1, humanoid.MaxHealth))
	if phase ~= entry.phase then
		entry.phase = phase
		entry.model:SetAttribute("EncounterPhase", phase)
		notifyAll(`{entry.def.displayName}: {entry.def.phases[phase]}.`, "info")
	end
end

-- Wipe check: any living contributor of this attempt near the arena?
local function checkWipes()
	local now = os.clock()
	for humanoid, entry in running do
		local alive = false
		for userId in entry.instance.ledger.actions do
			local player = Players:GetPlayerByUserId(userId)
			local root = player
				and player.Character
				and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local h = player and player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if root and h and h.Health > 0 and (root.Position - entry.center).Magnitude <= entry.def.arenaRadius then
				alive = true
			end
		end
		if alive or next(entry.instance.ledger.actions) == nil then
			entry.quietSince = nil
		else
			entry.quietSince = entry.quietSince or now
			if now - (entry.quietSince :: number) >= entry.def.wipeSeconds then
				EncounterRules.wipe(entry.instance)
				humanoid.Health = humanoid.MaxHealth
				entry.phase = 1
				entry.quietSince = nil
				entry.model:SetAttribute("EncounterPhase", 1)
				notifyAll(`{entry.def.displayName} recovers. Try again.`, "info")
			end
		end
	end
end

function EncounterService:Init(registry)
	AIService = registry.AIService
	CombatService = registry.CombatService
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
end

function EncounterService:Start()
	if not FeatureFlags.isEnabled("Encounters") then
		return
	end
	CombatService:OnDamaged(onDamaged)
	if FeatureFlags.isEnabled("AuthoredWorld") then
		for _, marker in CollectionService:GetTagged(MapTags.EncounterArena) do
			local id = marker:GetAttribute("EncounterId")
			local def = if typeof(id) == "string" then Encounters.ById[id] else nil
			if marker:IsA("BasePart") and marker:IsDescendantOf(workspace) and def then
				local prompt =
					Prompts.create(marker, { actionText = "Challenge", objectText = def.displayName, maxDistance = 10 })
				Prompts.onTriggered(prompt, function(player)
					if RaidService:IsInRun(player) then
						EncounterService:StartAtArena(def.id)
					end
				end)
			end
		end
	end
	if RunService:IsStudio() then
		local hook = Instance.new("BindableEvent")
		hook.Name = "DebugStartEncounter"
		hook.Event:Connect(function(encounterId: string, position: Vector3)
			EncounterService:Start_(encounterId, position)
		end)
		hook.Parent = ServerStorage
	end
	task.spawn(function()
		while true do
			task.wait(2)
			checkWipes()
		end
	end)
end

return EncounterService
