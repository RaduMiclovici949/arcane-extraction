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
--
-- 0.47 E02 (Bosses047 flag, with AuthoredWorld): the eight new permanent
-- bosses GDE.Boss.01-08 (Config/Bosses047, phases in Util/BossArena047,
-- rules in Util/BossRules047): arena markers at their habitat, three
-- threshold phases each with its own marked hazard and counter mechanic, the
-- boss challenge (every phase's mechanic receipt + no marked hazard hit,
-- per player; reward = a title unlock and the challenge-only signature
-- entry), one personal signature roll per eligible contributor for all 16
-- permanent bosses in the SAME activity claim as the jackpot draw
-- (Util/BossJackpot), summon rituals (a verified regional clue, the normal
-- scheduler) and wandering variants (TryStartWandering: one per region).
-- Studio only: ServerStorage.DebugStartWandering:Fire(variantId).
--
-- 0.47 E seams: the 8 inherited permanent bosses (Util/AuthoredArena) get the
-- same challenge (a mechanic receipt per phase on the arena's verbs + no
-- marked-hazard hit, OB-E-11), so their challenge-only signature entry is
-- reachable. Every boss feeds the Bestiary (OB-E-06): damage or a phase
-- action = observed, an eligible contributor of a defeat = verified
-- (GrimoireService:BestiaryObserved / BestiaryVerified, subject = boss id).
-- 0.47 E closure (FA-0.47-06, OB-E-17): a passed challenge also grants the
-- boss's Witness Seal (Config/BossGear047) inside the same activity claim.
-- OnSucceeded callbacks also get the encounter id (quest finale branches).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Encounters = require(Shared.Config.Encounters)
local Text = require(Shared.Util.Text)
local Refusal = require(Shared.Util.Refusal) -- 0.48 WP07 next action (Recovery048)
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
local Regions = require(Shared.Config.Regions)
local MovementGuard = require(Util.MovementGuard)
local BossJackpot = require(Util.BossJackpot)
local BossGearRules = require(Shared.Util.BossGearRules)
local Arena047 = require(Util.BossArena047)
local Rules047 = require(Util.BossRules047)
local Bosses047 = require(Shared.Config.Bosses047)
local BossBodies047 = require(Shared.Config.BossBodies047)
local Exploration047 = require(Shared.Config.Exploration047)
local Maps = require(Shared.Config.Maps)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local HttpService = game:GetService("HttpService")
local EncounterService = {}
local Awards: any
local QuestService: any
local DataService: any
local UnlockService: any
local GrimoireService: any

-- 0.47 E02: the new permanent bosses need their flag (and the authored world)
local function bosses047On(): boolean
	return FeatureFlags.isEnabled("Bosses047") and FeatureFlags.isEnabled("AuthoredWorld")
end

local function binding(id: string): any
	if Arena047.defs[id] then
		return if bosses047On() then Arena047.defs[id] else nil
	end
	return if FeatureFlags.isEnabled("AuthoredWorld") and Arena.defs[id] then Arena.defs[id] else Encounters.ById[id]
end

-- The region this map server serves (nil outside a regional map).
local function currentRegion(): string?
	local region = Regions.ByMapId[PlaceInfo.mapId() or Maps.Order[1]]
	return region and region.id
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
	challenge: Rules047.Challenge?, -- 0.47 E02 new bosses
	wander: any?, -- 0.47 E02 wandering variant: { variant, stop, arrivedAt }
	rebuild: (() -> ())?, -- 0.47 E02: rebuild the arena at entry.center
}
local running: { [Humanoid]: Running } = {}
local counter = 0
-- last successful kill per permanent boss on this server (D8 respawn time)
local defeatedAt: { [string]: number } = {}
local jackpotRng = Random.new()

-- 0.46: OnSucceeded(fn(userIds, encounterId)) after a successful encounter
-- (action XP "boss"; 0.47 E seams: quest finale branches naming a boss).
local succeededCallbacks: { (userIds: { number }, encounterId: string) -> () } = {}

-- 0.47 E seams (OB-E-06): the Bestiary entry of a boss ("Enemy:<boss id>";
-- GrimoireService ignores ids without an entry, e.g. event bosses).
local function observed(player: Player, def: any)
	if GrimoireService and not def.quest then
		GrimoireService:BestiaryObserved(player, def.id)
	end
end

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
			task.spawn(callback, eligible, entry.def.id)
		end
		if GrimoireService and not entry.def.quest then
			for _, userId in eligible do
				local player = Players:GetPlayerByUserId(userId)
				if player then
					GrimoireService:BestiaryVerified(player, entry.def.id) -- 0.47 E seams (OB-E-06)
				end
			end
		end
		-- 0.46 FD46-02: one independent jackpot draw per eligible participant,
		-- rolled once here and stored with the result (same on every retry);
		-- 0.47 E02: through the C03 pool interface (Util/BossJackpot)
		local bonus: { [string]: string } = {}
		local pool = BossJackpot.poolForRegion(entry.def.region)
		local challengers: { [number]: boolean } = if entry.challenge
			then Rules047.challengers(entry.challenge, eligible)
			else {}
		if entry.def.major and pool then
			-- 0.47 E closure (FA-0.47-05): a permanent boss's Perfect Echo (and the
			-- Wyrm's Skull for GDE.Boss.07 challengers) is a share of this same
			-- draw's outcome (Util/SpecialLoot047): rates unchanged
			local special: BossJackpot.Special? = if FeatureFlags.isEnabled("SpecialLoot047")
					and not entry.event
					and not entry.def.quest
				then { boss = entry.def.id, challengers = if bosses047On() then challengers else {} }
				else nil
			bonus = BossJackpot.bonus(pool, eligible, jackpotRng, special)
		end
		-- 0.47 E02: one personal signature roll per eligible contributor of a
		-- permanent boss (pools in Config/BossPools.Signature), delivered in the
		-- same activity claim; the challenge opens the challenge-only entry
		local signature: { [string]: string }? = nil
		local seals: { [string]: string }? = nil
		if bosses047On() and not entry.event and not entry.def.quest then
			if entry.challenge then
				-- new bosses: their own title; inherited: the bible title (catalogue audit)
				local title = Rules047.challengeTitle(entry.def.id)
				for userId in challengers do
					local player = Players:GetPlayerByUserId(userId)
					if player and title then
						-- a permanent cosmetic unlock (idempotent: once ever)
						UnlockService:Grant(
							player,
							`Cosmetic_{title}`,
							Text.format("Encounter.Boss047.ChallengePassed", { displayName = entry.def.displayName })
						)
					end
				end
			end
			signature = BossJackpot.signature(entry.def.id, eligible, challengers, jackpotRng)
			-- 0.47 E closure (FA-0.47-06, OB-E-17): every challenger also gets the
			-- boss's Witness Seal (Witness attunement), in this same claim
			seals = BossGearRules.challengeRewards(entry.def.id, challengers)
		end
		Awards:Close(
			entry.guid,
			entry.instance.attempt,
			entry.def.id,
			"Encounter",
			eligible,
			item,
			0,
			bonus,
			signature,
			seals
		)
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

-- 0.48 WP07 (read only, PX05-47): this server's bosses that are fighting now
-- or resting after a defeat, with the seconds until they can be challenged
-- again. Only this server's own facts: no other server's state is ever
-- listed (no server-hop incentive; the hop fix itself is 0.65 balance).
function EncounterService:Availability(): { { id: string, name: string, state: string, left: number? } }
	local out: { { id: string, name: string, state: string, left: number? } } = {}
	local fighting: { [string]: boolean } = {}
	for _, entry in running do
		if not entry.def.quest and not entry.event and not fighting[entry.def.id] then
			fighting[entry.def.id] = true
			table.insert(out, { id = entry.def.id, name = entry.def.displayName, state = "Active", left = nil })
		end
	end
	local now = Clock.now()
	for id, at in defeatedAt do
		local def = binding(id)
		local left = EncounterRules.respawnSeconds(Encounters, id) - (now - at)
		if def and left > 0 and not fighting[id] then
			table.insert(out, { id = id, name = def.displayName, state = "Resting", left = math.ceil(left) })
		end
	end
	table.sort(out, function(a, b)
		return a.id < b.id
	end)
	return out
end

function EncounterService:OnSucceeded(callback: (userIds: { number }, encounterId: string) -> ())
	table.insert(succeededCallbacks, callback)
end

-- forward declaration (defined after Start_)
local rescale: (entry: Running) -> ()

function EncounterService:Start_(encounterId: string, position: Vector3, event: any?, wander: any?): Model?
	local def = binding(encounterId)
	if def and def.variant and (not event or os.time() >= event.endsAt) then
		return nil
	end
	if not def or not FeatureFlags.isEnabled("Encounters") then
		return nil
	end
	-- 0.47 E OB-E-31: a new boss's recovery lane must face its bible exit
	-- room; unresolved (site not built) = fail closed, logged by BossArena047
	if def.bosses047 and not Arena047.exitFor(def.boss, position) then
		return nil
	end
	-- 0.47 E OB-E-30: each of the 16 permanent bosses has its own body
	-- (Config/BossBodies047, Enemies/BossBody; BossAssets drop-in) while its
	-- Config/Guards type still drives the AI (melee, ranges, speed)
	local options: { [string]: any }? = nil
	if def.bosses047 then
		options = { leash = def.boss.stats.leash, body = def.id }
	elseif bosses047On() and BossBodies047.ById[def.id] and not def.variant and not def.quest and not event then
		options = { body = def.id }
	end
	local model = AIService:Spawn(def.enemy, position, options)
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	if not model or not humanoid then
		return nil
	end
	counter += 1
	if def.bosses047 then
		-- 0.47 E02: the bible stats_candidate health is the solo base
		humanoid.MaxHealth = def.boss.stats.hp
	else
		-- 0.46 M10.10: solo-capable base scaled by the region's tier (group
		-- difficulty is added by rescale() as more players take part)
		local regionId = string.match(def.id, "^(%a)%.")
		local region = regionId and Regions.ById[regionId]
		humanoid.MaxHealth *= def.healthScale * CombatRules.bossTierScale(region and region.tier)
	end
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
		wander = wander,
	}
	running[humanoid] = entry
	humanoid.DisplayName = def.displayName
	if def.bosses047 then
		local challenge = Rules047.newChallenge()
		entry.challenge = challenge
		local services = { raid = RaidService, combat = CombatService, ai = AIService, announce = notifyAll }
		local hooks = {
			-- a verified phase mechanic: challenge receipt + contribution
			mechanic = function(player: Player, phase: number)
				Rules047.recordMechanic(challenge, player.UserId, phase)
				observed(player, def)
				if Contribution.record(entry.instance.ledger, player.UserId) then
					Awards:Track(player, entry.guid, entry.instance.attempt, def.id)
				end
				rescale(entry)
			end,
			hit = function(player: Player)
				Rules047.recordHit(challenge, player.UserId)
			end,
		}
		entry.rebuild = function()
			if entry.controller then
				entry.controller.destroy()
			end
			Arena047.begin(entry, services, hooks)
		end
		Arena047.begin(entry, services, hooks)
	end
	if def.stages then
		-- 0.47 E seams (OB-E-11): the inherited permanent bosses' challenge
		local challengeHooks: Arena.ChallengeHooks? = nil
		if bosses047On() and not def.variant and not def.quest and not event then
			local challenge = Rules047.newChallenge()
			entry.challenge = challenge
			challengeHooks = {
				mechanic = function(player: Player, phase: number)
					Rules047.recordMechanic(challenge, player.UserId, phase)
					observed(player, def)
				end,
				hit = function(player: Player)
					Rules047.recordHit(challenge, player.UserId)
				end,
			}
		end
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
			end,
			challengeHooks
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
rescale = function(entry: Running)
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
	Arena047.damaged(humanoid, info) -- 0.47 E02 weak points (strike mechanic)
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
	observed(info.source, entry.def) -- 0.47 E seams (OB-E-06)
	rescale(entry)
	if entry.def.bosses047 and entry.controller then
		entry.controller.damaged() -- 0.47 E02: health thresholds end a phase
	end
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
				if entry.challenge then
					-- 0.47 E02: the failed attempt's challenge receipts are cleared too
					Rules047.resetChallenge(entry.challenge)
				end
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

---------------------------------------------------------------------------
-- 0.47 E02: summon rituals and wandering variants
---------------------------------------------------------------------------

local function districtName(districtId: string): string
	local region = Catalog.Regions[string.sub(districtId, 1, 1)]
	for _, district in (region and region.districts or {}) :: { any } do
		if district.id == districtId then
			return district.name
		end
	end
	return districtId
end

-- A summon ritual: a verified regional clue, then the boss's own scheduler
-- (one instance, respawn time). Never resets, rerolls or adds a reward.
local function summon(player: Player, def: any, contract: Bosses047.Summon)
	if not RaidService:IsInRun(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data or not Rules047.hasClue(data, Rules047.clueSecrets(contract, Exploration047.Secrets)) then
		Notify:FireClient(player, Text.get("Encounter.Boss047.NeedClue"), "info")
		return
	end
	for _, other in running do
		if other.def.id == def.id then
			Notify:FireClient(
				player,
				Text.format("Encounter.Boss047.AlreadyAwake", { displayName = def.displayName }),
				"info"
			)
			return
		end
	end
	local last = defeatedAt[def.id]
	local respawn = EncounterRules.respawnSeconds(Encounters, def.id)
	if not EncounterRules.respawnReady(last, Clock.now(), respawn) then
		local wait = respawn - (Clock.now() - (last :: number))
		Notify:FireClient(
			player,
			Refusal.text(
				"Encounter.WasDefeatedRecentlyIt",
				{ displayName = def.displayName, value = math.ceil(wait / 60) }
			),
			"info"
		)
		return
	end
	if EncounterService:StartAtArena(def.id) then
		notifyAll(Text.format("Encounter.Boss047.Summoned", { displayName = def.displayName }), "info")
	end
end

-- The seam for the world events lane (0.47 E03): a wandering variant of a new
-- permanent boss starts at its route's first district when its chain event
-- reaches that stage. `rng` rolls the bible spawn chance (nil = always, for
-- Studio hooks and tests). One active wanderer per region; never while the
-- boss already runs; the boss's own respawn time, contribution and rewards
-- (a defeat starts the same respawn clock: never a second permanent boss).
function EncounterService:TryStartWandering(variantId: string, rng: Random?): Model?
	local variant = Bosses047.WanderingById[variantId]
	if not variant or not bosses047On() or not FeatureFlags.isEnabled("Encounters") then
		return nil
	end
	if rng and rng:NextNumber() >= variant.chance then
		return nil
	end
	local runningBosses: { [string]: boolean }, wanderingRegions: { [string]: boolean } = {}, {}
	for _, entry in running do
		runningBosses[entry.def.id] = true
		if entry.wander then
			wanderingRegions[entry.wander.variant.region] = true
		end
	end
	local ready = EncounterRules.respawnReady(
		defeatedAt[variant.boss],
		Clock.now(),
		EncounterRules.respawnSeconds(Encounters, variant.boss)
	)
	if not Rules047.canWander(variant, currentRegion(), runningBosses, wanderingRegions, ready) then
		return nil
	end
	local stop = Arena047.routePosition(variant.route[1])
	if not stop then
		return nil
	end
	local model = self:Start_(variant.boss, stop, nil, { variant = variant, stop = 1, arrivedAt = os.clock() })
	if model then
		notifyAll(
			Text.format(
				"Encounter.Boss047.Wandering",
				{ displayName = binding(variant.boss).displayName, district = districtName(variant.route[1]) }
			),
			"info"
		)
	end
	return model
end

-- An unengaged wanderer moves on along its route, and leaves after the last stop.
local function tickWanderers()
	for humanoid, entry in running do
		local wander = entry.wander
		if
			wander
			and next(entry.instance.ledger.actions) == nil
			and os.clock() - wander.arrivedAt >= Bosses047.WanderDwellSeconds
		then
			local nextStop = wander.stop + 1
			local district = wander.variant.route[nextStop]
			local position = district and Arena047.routePosition(district)
			if not position then
				running[humanoid] = nil
				if entry.controller then
					entry.controller.destroy()
				end
				-- settles any wiped attempt's pending pointers with no award
				Awards:Close(entry.guid, entry.instance.attempt, entry.def.id, "Encounter", {}, nil, 0)
				entry.model:Destroy()
				notifyAll(Text.format("Encounter.Boss047.Departed", { displayName = entry.def.displayName }), "info")
			else
				wander.stop = nextStop
				wander.arrivedAt = os.clock()
				entry.center = position
				entry.model:PivotTo(CFrame.new(position + Vector3.new(0, 3, 0)))
				humanoid.Health = humanoid.MaxHealth
				if entry.rebuild then
					entry.rebuild()
				end
				notifyAll(
					Text.format(
						"Encounter.Boss047.Wandering",
						{ displayName = entry.def.displayName, district = districtName(district) }
					),
					"info"
				)
			end
		end
	end
end

-- Arena markers of this region's new bosses (the inherited ones come from
-- Util/AuthoredWorld). EncounterArena-tagged: registered like every arena.
local function placeMarkers()
	local regionId = currentRegion()
	local folder = Instance.new("Folder")
	folder.Name = "Bosses047"
	for _, boss in Bosses047.List do
		local position = if boss.region == regionId then Arena047.arenaPosition(boss) else nil
		if position then
			local marker = Instance.new("Part")
			marker.Name = "Boss arena"
			marker.Anchored = true
			marker.Size = Vector3.one
			marker.Position = position
			marker.Transparency = 1
			marker.CanCollide = false
			marker.CanQuery = false
			marker.CanTouch = false
			marker:SetAttribute("EncounterId", boss.id)
			CollectionService:AddTag(marker, MapTags.EncounterArena)
			marker.Parent = folder
		end
	end
	folder.Parent = workspace
end

function EncounterService:Init(registry)
	DataService = registry.DataService
	UnlockService = registry.UnlockService
	GrimoireService = registry.GrimoireService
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
	-- 0.47 E02: a new boss's health stops at its phase threshold (no phase skip)
	CombatService:AddDeathPreventer(function(h: Humanoid, _info: any): number?
		local entry = running[h]
		if entry and entry.def.bosses047 and entry.phase < 3 then
			return Rules047.threshold(entry.def.boss, entry.phase) * h.MaxHealth
		end
		return nil
	end)
	if bosses047On() then
		placeMarkers()
	end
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
								Refusal.text(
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
				-- 0.47 E02: the boss's optional summon ritual beside its arena
				local contract = Bosses047.SummonByBoss[def.id]
				if contract and bosses047On() and not def.quest then
					local stone = Instance.new("Part")
					stone.Name = contract.ritual
					stone.Anchored = true
					stone.Size = Vector3.new(3, 2, 3)
					stone.Position = marker.Position + Vector3.new(8, 1, 0)
					stone.Color = Color3.fromRGB(120, 90, 160)
					stone.Material = Enum.Material.Slate
					stone.Parent = marker.Parent or workspace
					local ritual = Prompts.create(stone, {
						actionText = Text.get("Encounter.Boss047.Ritual"),
						objectText = def.displayName,
						maxDistance = 8,
						holdDuration = 2,
					})
					ritual:SetAttribute("SummonId", contract.id)
					Prompts.onTriggered(ritual, function(player)
						summon(player, def, contract)
					end)
				end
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
		local wanderHook = Instance.new("BindableEvent")
		wanderHook.Name = "DebugStartWandering"
		wanderHook.Event:Connect(function(variantId: string)
			EncounterService:TryStartWandering(variantId)
		end)
		wanderHook.Parent = ServerStorage
	end
	task.spawn(function()
		while true do
			task.wait(2)
			checkWipes()
			tickWanderers()
		end
	end)
end

return EncounterService
