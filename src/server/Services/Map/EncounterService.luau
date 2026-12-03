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
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local MapTags = require(Shared.Util.MapTags)
local Util = script.Parent.Parent.Parent.Util
local EncounterRules = require(Util.EncounterRules)
local CombatRules = require(Util.CombatRules)
local Contribution = require(Util.Contribution)
local Clock = require(Util.Clock)
local Prompts = require(Util.Prompts)

local Arena = require(Util.AuthoredArena)
local Catalog = require(Util.AuthoredCatalog)
local LootRoll = require(Util.LootRoll)
local Regions = require(Shared.Config.Regions)
local MovementGuard = require(Util.MovementGuard)
local HttpService = game:GetService("HttpService")
local EncounterService = {}
local Awards: any
local QuestService: any
local function binding(id: string): any
	return if FeatureFlags.isEnabled("AuthoredWorld") and Arena.defs[id] then Arena.defs[id] else Encounters.ById[id]
end

local AIService: any
local CombatService: any
local RaidService: any
local ReceiptService: any
local Notify = Net.get("Notify")

type Running = {
	def: any,
	controller: any?,
	guid: string,
	event: any?,
	instance: EncounterRules.Instance,
	humanoid: Humanoid,
	model: Model,
	center: Vector3,
	phase: number,
	quietSince: number?,
}
local running: { [Humanoid]: Running } = {}
local counter = 0
-- last successful kill per permanent boss on this server (D8 respawn time)
local defeatedAt: { [string]: number } = {}
local jackpotRng = Random.new()

-- 0.46: OnSucceeded(fn(userIds)) after a successful encounter (action XP "boss").
local succeededCallbacks: { (userIds: { number }) -> () } = {}

local function notifyAll(text: string, kind: string)
	for _, player in Players:GetPlayers() do
		Notify:FireClient(player, text, kind)
	end
end

local function settle(entry: Running)
	if not entry.def.quest and not entry.event then
		defeatedAt[entry.def.id] = Clock.now()
	end
	if entry.controller or entry.def.quest then
		if entry.event and entry.event.onSuccess then
			entry.event.onSuccess(entry.center + Vector3.new(7, 1, 7))
		end
		local item = entry.def.rewardItem
		if entry.def.variant then
			for _, pool in Catalog.Regions[entry.def.region].lootPools do
				if pool.id == entry.def.variant.reward then
					item = pool.localItem
				end
			end
		end
		if entry.controller then
			entry.controller.destroy()
		end
		local eligible = EncounterRules.succeed(entry.instance)
		for _, callback in succeededCallbacks do
			task.spawn(callback, eligible)
		end
		-- 0.46 FD46-02: one independent jackpot draw per eligible participant,
		-- rolled once here and stored with the result (same on every retry)
		local bonus: { [string]: string } = {}
		if entry.def.major then
			local region = Regions.ById[entry.def.region]
			for _, userId in eligible do
				local won = LootRoll.rollJackpot(jackpotRng, region and region.tier or 1)
				if won then
					bonus[tostring(userId)] = won
				end
			end
		end
		Awards:Close(entry.guid, entry.instance.attempt, entry.def.id, "Encounter", eligible, item, 0, bonus)
		return
	end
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
				Notify:FireClient(
					player,
					Text.format(
						"Encounter.DefeatedGold",
						{ displayName = entry.def.displayName, rewardGold = entry.def.rewardGold }
					),
					"good"
				)
			end
		end
	end
end

function EncounterService:OnSucceeded(callback: (userIds: { number }) -> ())
	table.insert(succeededCallbacks, callback)
end

function EncounterService:Start_(encounterId: string, position: Vector3, event: any?): Model?
	local def = binding(encounterId)
	if def and def.variant and (not event or os.time() >= event.endsAt) then
		return nil
	end
	if not def or not FeatureFlags.isEnabled("Encounters") then
		return nil
	end
	local model = AIService:Spawn(def.enemy, position)
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	if not model or not humanoid then
		return nil
	end
	counter += 1
	-- 0.46 M10.10: solo-capable base scaled by the region's tier (group
	-- difficulty is added by rescale() as more players take part)
	local regionId = string.match(def.id, "^(%a)%.")
	local region = regionId and Regions.ById[regionId]
	humanoid.MaxHealth *= def.healthScale * CombatRules.bossTierScale(region and region.tier)
	humanoid.Health = humanoid.MaxHealth
	model:SetAttribute("BaseMaxHealth", humanoid.MaxHealth)
	model:SetAttribute("DamageScale", 1)
	model:SetAttribute("EncounterId", def.id)
	model:SetAttribute("EncounterPhase", 1)
	local entry: Running = {
		def = def,
		guid = if event then event.guid else HttpService:GenerateGUID(false),
		event = event,
		instance = EncounterRules.new(`{def.id}:{game.JobId ~= "" and game.JobId or "studio"}:{counter}`),
		humanoid = humanoid,
		model = model,
		center = position,
		phase = 1,
	}
	running[humanoid] = entry
	humanoid.DisplayName = def.displayName
	if def.stages then
		Arena.begin(
			entry,
			{ raid = RaidService, combat = CombatService, ai = AIService, announce = notifyAll },
			function(player)
				if Contribution.record(entry.instance.ledger, player.UserId) then
					Awards:Track(player, entry.guid, entry.instance.attempt, def.id)
				end
			end,
			function(open)
				if event and event.setGate then
					event.setGate(open)
				end
			end
		)
		if event then
			task.delay(math.max(0, event.endsAt - os.time()), function()
				if running[humanoid] ~= entry then
					return
				end
				running[humanoid] = nil
				entry.controller.destroy()
				Awards:Close(entry.guid, entry.instance.attempt, def.id, "Encounter", {}, nil, 0)
				model:Destroy()
			end)
		end
	end
	humanoid.Died:Connect(function()
		task.defer(function()
			if running[humanoid] == entry then
				running[humanoid] = nil
				settle(entry)
			end
		end)
	end)
	notifyAll(Text.format("Encounter.HasAwakened", { displayName = def.displayName, value = def.phases[1] }), "info")
	return model
end

-- Starts an encounter at its bound arena (fails closed when unbound).
function EncounterService:StartAtArena(encounterId: string): Model?
	local def = binding(encounterId)
	if not def then
		return nil
	end
	for _, entry in running do
		if entry.def.id == encounterId then
			return nil
		end
	end
	local respawn = EncounterRules.respawnSeconds(Encounters, encounterId)
	if not EncounterRules.respawnReady(defeatedAt[encounterId], Clock.now(), respawn) then
		return nil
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

-- 0.46 (M10.7): raise health (same fraction) and damage as more players
-- take part in the active attempt; a wipe goes back to the base.
local function rescale(entry: Running)
	local base = entry.model:GetAttribute("BaseMaxHealth")
	if typeof(base) ~= "number" then
		return
	end
	local hp, damage = EncounterRules.scale(EncounterRules.participants(entry.instance))
	local humanoid = entry.humanoid
	local target = base * hp
	if math.abs(humanoid.MaxHealth - target) > 0.5 and humanoid.Health > 0 then
		local fraction = humanoid.Health / math.max(1, humanoid.MaxHealth)
		humanoid.MaxHealth = target
		humanoid.Health = target * fraction
	end
	entry.model:SetAttribute("DamageScale", damage)
	entry.model:SetAttribute("Participants", EncounterRules.participants(entry.instance))
end

local function onDamaged(humanoid: Humanoid, info: any)
	local entry = running[humanoid]
	if not entry or not info.source or (info.effective or 0) <= 0 then
		return
	end
	if entry.controller or entry.def.quest then
		if entry.def.quest and not QuestService:AuthoredInstanceId(info.source, entry.def.quest) then
			return
		end
		if
			not RaidService:IsInRun(info.source)
			or not MovementGuard.withinRange(info.source, entry.center, entry.def.arenaRadius)
		then
			return
		end
		Awards:Track(info.source, entry.guid, entry.instance.attempt, entry.def.id)
	end
	Contribution.record(entry.instance.ledger, info.source.UserId, info.effective)
	rescale(entry)
	if entry.controller or entry.def.quest then
		return
	end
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
				rescale(entry)
				if entry.controller then
					if entry.event and entry.event.setGate then
						entry.event.setGate(false)
					end
					entry.model:PivotTo(CFrame.new(entry.center + Vector3.new(0, 3, 0)))
					entry.controller.phase(1)
				end
				humanoid.Health = humanoid.MaxHealth
				entry.phase = 1
				entry.quietSince = nil
				entry.model:SetAttribute("EncounterPhase", 1)
				notifyAll(Text.format("Encounter.RecoversTryAgain", { displayName = entry.def.displayName }), "info")
			end
		end
	end
end

function EncounterService:Init(registry)
	AIService = registry.AIService
	Awards = registry.ActivityAwardService
	QuestService = registry.QuestService
	CombatService = registry.CombatService
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
end

function EncounterService:Start()
	if not FeatureFlags.isEnabled("Encounters") then
		return
	end
	CombatService:OnDamaged(onDamaged)
	CombatService:OnKilled(Arena.killed)
	if FeatureFlags.isEnabled("AuthoredWorld") then
		CombatService:SetEncounterCheck(function(player: Player?, h: Humanoid)
			local entry = running[h]
			if not entry then
				return true
			end
			return player ~= nil
				and RaidService:IsInRun(player)
				and MovementGuard.withinRange(player, entry.center, entry.def.arenaRadius)
				and (not entry.def.quest or QuestService:AuthoredInstanceId(player, entry.def.quest) ~= nil)
		end)
		local function register(marker: Instance)
			local id = marker:GetAttribute("EncounterId")
			local def = if typeof(id) == "string" then binding(id) else nil
			if marker:IsA("BasePart") and marker:IsDescendantOf(workspace) and def then
				local prompt =
					Prompts.create(marker, { actionText = "Challenge", objectText = def.displayName, maxDistance = 10 })
				if def.quest then
					prompt:SetAttribute("QuestId", def.quest)
					prompt:SetAttribute("RequirementId", marker:GetAttribute("RequirementId"))
					CollectionService:AddTag(prompt, "AuthoredQuestPrompt")
				end
				Prompts.onTriggered(prompt, function(player)
					if def.quest then
						if
							not RaidService:IsInRun(player) or not QuestService:AuthoredInstanceId(player, def.quest)
						then
							return
						end
						for _, other in running do
							if other.def.id == def.id then
								return
							end
						end
						EncounterService:Start_(def.id, marker.Position + Vector3.new(0, 0, 9))
					elseif RaidService:IsInRun(player) then
						local last = defeatedAt[def.id]
						local respawn = EncounterRules.respawnSeconds(Encounters, def.id)
						if not EncounterRules.respawnReady(last, Clock.now(), respawn) then
							local wait = respawn - (Clock.now() - (last :: number))
							Notify:FireClient(
								player,
								Text.format(
									"Encounter.WasDefeatedRecentlyIt",
									{ displayName = def.displayName, value = math.ceil(wait / 60) }
								),
								"info"
							)
							return
						end
						EncounterService:StartAtArena(def.id)
					end
				end)
			end
		end
		CollectionService:GetInstanceAddedSignal("QuestEncounterSite"):Connect(register)
		for _, marker in CollectionService:GetTagged("QuestEncounterSite") do
			register(marker)
		end
		CollectionService:GetInstanceAddedSignal(MapTags.EncounterArena):Connect(register)
		for _, marker in CollectionService:GetTagged(MapTags.EncounterArena) do
			register(marker)
		end
		CombatService:OnHealed(function(h: Humanoid, healer: Player, amount: number)
			local recipient = Players:GetPlayerFromCharacter(h.Parent)
			if not recipient or recipient == healer or not RaidService:IsInRun(healer) then
				return
			end
			for _, entry in running do
				if
					entry.controller
					and entry.instance.ledger.actions[recipient.UserId]
					and MovementGuard.withinRange(healer, entry.center, entry.def.arenaRadius)
					and MovementGuard.withinRange(recipient, entry.center, entry.def.arenaRadius)
				then
					Contribution.record(entry.instance.ledger, healer.UserId, amount)
					rescale(entry)
					Awards:Track(healer, entry.guid, entry.instance.attempt, entry.def.id)
				end
			end
		end)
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
