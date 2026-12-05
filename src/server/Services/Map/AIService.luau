--!strict
-- Owns AI enemies in a map (DESIGN §4, UPDATE_0.2 §7.1). Types and all
-- numbers: Config/Guards. How they hurt you: src/server/Enemies/Attacks.
--
-- Where enemies come from:
--   * building guards: Config/MapBuildings `guards` (respawn when it relocks)
--   * parts tagged "EnemySpawn" (attributes EnemyType, Count, RespawnSeconds):
--     bandit camp, manor, mine, sewers
--   * AIService:Spawn at runtime (constables, mimics, toads, the goblin)
--   * the Golden Goblin: 10% chance every 10 minutes somewhere on a road
--
-- Behaviour (server-owned physics, checked 5x per second):
--   * Ignores Ghosts, police and hidden players (Vanish, Glamour). Notices a
--     Red player within aggroRange with line of sight. Mimics bite anyone.
--   * Melee enemies chase; Ranged ones keep their distance and shoot; the
--     goblin runs away. Specials (bomb, hex, entangle, bark, calling
--     constables, blink) are config flags.
--   * Gives up beyond leashRange from its post and walks back.
--   * Killer gets the `drops` (Red only: police don't loot).
-- Every spawned model carries the "EnemyType" attribute (quests count it).
-- 0.46 WS.53 / WS.56 (rules: Util/EnemyTactics, data: Config/EnemyBehavior):
--   * one shared state machine; the state is replicated as the model
--     attribute "AIState" (client EnemyIntentController draws "?" / "!" ...)
--   * every attack is telegraphed: a ground marker (EnemyTelegraph remote),
--     a server windup, then the hit lands only if the target is still in it
--   * rank ("EnemyRank" / "EnemyRankName") gives tactics, not stats: calling
--     allies, flanking, kiting, cover, retreat-and-heal, hazard zones and
--     hazard combos composed across enemies (Config/EnemyBehavior.Combos)
-- Parts tagged "HostileZone" (the bandit camp) turn Ghosts who walk in Red.
-- 0.47 E01 (flag Enemies047, Config/Enemies047): the 32 bible enemies spawn
-- at their habitats (a "Enemies047" folder of EnemySpawn parts) and run
-- their behavior family's handler (server/Enemies/Families) on this state
-- machine: patrol, shaped telegraphs, counter windows, leash + full reset,
-- rare variants. Every guard keeps a contribution ledger (Util/EnemyFamilies);
-- OnDefeated / OnObserved feed the Bestiary (GrimoireService).
-- 0.49 F7 / F19 / F14 (rules: Util/EnemyTactics, data: EnemyBehavior.Commit;
-- tests/Enemies049.spec.luau):
--   * the replicated "AIState" changes only on real transitions (setState ->
--     EnemyTactics.commit: events and reactions at once, flips held 1 s)
--   * a target out of reach is kept targetGrace seconds and may stand
--     leashMargin studs past the leash; "in range" has hysteresis
--   * movement goals and blinks stay inside the leash (no drift -> no reset)
--   * a hit from a prey player inside the leash makes the enemy fight back
--   * RetreatHeal mends at most 15 % once per fight, nothing while being hit
--   * one overhead stack, drawn by the client (EnemyIntentController): this
--     service only sets the facts (AIState, Telegraph, Counter, EnemyRank)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Guards = require(Shared.Config.Guards)
local Text = require(Shared.Util.Text)
local MapBuildings = require(Shared.Config.MapBuildings)
local Items = require(Shared.Config.Items)
local Regions = require(Shared.Config.Regions)
local Maps = require(Shared.Config.Maps)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local MapTags = require(Shared.Util.MapTags)
local ItemRules = require(Shared.Util.ItemRules)
local Net = require(Shared.Net)
local Enemies = script.Parent.Parent.Parent.Enemies
local Body = require(Enemies.Body)
local BossBody = require(Enemies.BossBody)
local Attacks = require(Enemies.Attacks)
local LootRoll = require(script.Parent.Parent.Parent.Util.LootRoll)
local Catalog = require(script.Parent.Parent.Parent.Util.AuthoredCatalog)
local Noise = require(script.Parent.Parent.Parent.Util.Noise)
local EnemyRespawn = require(script.Parent.Parent.Parent.Util.EnemyRespawn)
local Clock = require(script.Parent.Parent.Parent.Util.Clock)
local Night = require(Shared.Config.Night)
local WorldClock = require(Shared.Util.WorldClock)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Behavior = require(Shared.Config.EnemyBehavior)
local EnemyTactics = require(script.Parent.Parent.Parent.Util.EnemyTactics)
local EnemyFamilies = require(script.Parent.Parent.Parent.Util.EnemyFamilies)
local Families = require(Enemies.Families)
local Enemies047 = require(Shared.Config.Enemies047)
local Exploration047 = require(Shared.Config.Exploration047)

-- 0.46 M10.4: the type an EnemySpawn of `typeName` spawns now (Config/Night).
local function spawnTypeFor(typeName: string): (string, boolean)
	local night = Night.Variants[typeName]
	if night and FeatureFlags.isEnabled("LivingWorld") and WorldClock.isNight(Clock.now()) then
		return night, true
	end
	return typeName, false
end

export type SpawnOptions = {
	building: Model?, -- despawns/respawns with this building
	target: Player?, -- starts chasing this player
	leash: number?, -- overrides leashRange (constables)
	lawful: boolean?, -- 0.46: Watch constables (attacking them is a crime, not a hunt)
	elite: boolean?, -- 0.46 WS.56: an authored elite spawn is one rank higher
	pack: Families.Pack?, -- 0.47 E01: the pack a family "pack" member hunts with
	authored: string?, -- OB-E-29: catalog AuthoredEnemyId (its behavior binding with Enemies047)
	body: string?, -- 0.47 E OB-E-30a: a permanent boss's own body (Config/BossBodies047 key)
}

type Guard = {
	legal: boolean?, -- 0.46: a wild creature anyone may hunt (no crime)
	provokers: { [Player]: number }?, -- 0.46: Ghost hunters it fights back against (os.clock)
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	def: Guards.GuardDef,
	typeName: string,
	post: Vector3,
	target: Player?,
	lastAttack: number,
	lastBomb: number,
	lastSpecial: number,
	lastBlink: number,
	diversion: Vector3?,
	diversionEndsAt: number?,
	building: Model?,
	leash: number,
	-- 0.46 WS.53 / WS.56
	traits: EnemyTactics.Traits,
	state: string,
	windup: boolean,
	side: number, -- flank / strafe side (1 or -1)
	retreatUntil: number,
	lastRetreat: number,
	coverUntil: number,
	coverPoint: Vector3?,
	lastCover: number,
	ledger: EnemyFamilies.Ledger, -- 0.47 E01: contribution (who damaged it)
	fam: any?, -- 0.47 E01: behavior-family state (server/Enemies/Families)
	-- 0.49 F7 / F19
	stateSince: number, -- os.clock() when the replicated state last changed
	lostSince: number?, -- the target has been out of reach since (grace)
	inRange: boolean, -- attack range with hysteresis
	home: boolean, -- at its post, with hysteresis
	lastHurt: number, -- os.clock() of the last damage taken
	retreats: number, -- RetreatHeal retreats in this fight
}

type Zone = { kind: string, position: Vector3, radius: number, endsAt: number, owner: Guard, def: Behavior.HazardDef }

local AIService = {}

local StateService: any
local CrimeConsentService: any
local StatusService: any
local CombatService: any
local BreakInService: any
local InventoryService: any
local ReservedDropService: any
local ConstableService: any -- optional
local guards: { Guard } = {}
local hazardZones: { Zone } = {} -- 0.46 WS.56 live hazard zones
local byHumanoid: { [Humanoid]: Guard } = {} -- kept until the body is gone (drops)
local defeatedCallbacks: { (Model, { Player }) -> () } = {}
local observedCallbacks: { (Player, Model) -> () } = {}
local rng = Random.new()

local Notify = Net.get("Notify")
local LootFound = Net.get("LootFound")
local SpellFx = Net.get("SpellFx")

local TICK = 0.2
local GOBLIN_EVERY = 600
local GOBLIN_CHANCE = 0.1

local function remove(guard: Guard)
	local index = table.find(guards, guard)
	if index then
		table.remove(guards, index)
	end
end

-- A target's root, if they're alive and not hidden (Vanish, Glamour).
local function targetRoot(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 and not StatusService:IsHiddenFromGuards(humanoid) then
		return root, humanoid
	end
	return nil, nil
end

local function canSee(guard: Guard, player: Player, root: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { guard.model, player.Character :: any }
	local origin = guard.root.Position + Vector3.new(0, 2, 0)
	return workspace:Raycast(origin, root.Position - origin, params) == nil
end

local PROVOKED_SECONDS = 20

local function isPrey(guard: Guard, player: Player): boolean
	-- 0.46 (legal PvE): a creature fights back against a Ghost who hit it
	local provoked = guard.provokers and guard.provokers[player]
	if provoked and os.clock() - provoked <= PROVOKED_SECONDS and StateService:IsGhost(player) then
		return true
	end
	if guard.def.biteAnyone then
		return StateService:IsRed(player) or StateService:IsPolice(player)
	end
	return StateService:IsRed(player) -- thieves only, never ghosts or police
end

local function giveDrops(guard: Guard, killer: Player)
	local hunter = guard.legal == true and StateService:IsGhost(killer) -- legal hunt drops (0.46)
	if guard.model:GetAttribute("EncounterId") or (not StateService:CanLoot(killer) and not hunter) then
		return
	end
	local id = guard.model:GetAttribute("AuthoredEnemyId")
	local enemy = if typeof(id) == "string" then Catalog.Enemies[id] else nil
	local drops = guard.def.drops
	local ids
	local bible = Enemies047.ById[guard.typeName]
	if bible then
		-- 0.47 E01: the bible reward pool through the district pool path; a
		-- rare variant rolls the richer container like catalog elites
		local tier = Regions.ById[bible.region] and Regions.ById[bible.region].tier or 1
		local rare = guard.model:GetAttribute("EliteProfile") ~= nil
		ids = LootRoll.roll(if rare then "HouseChest" else "SupplyCrate", rng, 0, 0, nil, tier, bible.pool)
	elseif enemy then
		-- 0.46 (F-08): drops follow the enemy's region tier like containers
		local tier = Regions.ById[enemy.region] and Regions.ById[enemy.region].tier or 1
		ids = LootRoll.roll(
			if enemy.mechanic == "elite" then "HouseChest" else "SupplyCrate",
			rng,
			0,
			0,
			enemy.dropPool,
			tier
		)
	elseif drops then
		local region = Regions.ByMapId[PlaceInfo.mapId() or Maps.Order[1]]
		-- 0.46 M10.4: night variants roll Night.Bonus extra and may add a night valuable
		local nightKill = guard.model:GetAttribute("Night") == true
		local extra = if nightKill then Night.Bonus.extraRolls else 0
		ids = LootRoll.roll(drops.from, rng, 0, drops.rolls - 1 + extra, nil, if region then region.tier else 1)
		if drops.item then
			table.insert(ids, drops.item)
		end
		if nightKill and Night.Bonus.item and rng:NextNumber() < Night.Bonus.itemChance then
			table.insert(ids, Night.Bonus.item)
		end
	else
		return
	end
	local found = {}
	local root = guard.model.PrimaryPart
	for _, templateId in ids do
		local template = Items[templateId]
		local condition = if template and template.kind == "Valuable" then LootRoll.rollCondition(rng, 0) else nil
		local item = InventoryService:CreateIntoBag(killer, templateId, condition)
		if not item then
			-- QA46-01: what does not fit lies where the enemy fell, reserved for the killer
			if not ReservedDropService:Drop(killer, templateId, condition, root and root.Position, "enemy") then
				Notify:FireClient(killer, Text.get("AI.TooMuchLootOn"), "bad")
			end
		else
			table.insert(found, {
				id = templateId,
				c = item.c,
				uid = item.uid,
				rarity = ItemRules.rarityOf({ id = templateId }),
				value = ItemRules.sellPrice(item) or 0,
			})
		end
	end
	if #found > 0 then
		LootFound:FireClient(killer, found)
	end
end

-- Spawns an enemy of `typeName` at `position`. Returns its model.
function AIService:Spawn(typeName: string, position: Vector3, options: SpawnOptions?): Model?
	local def = Guards[typeName]
	if not def then
		warn(`[AIService] unknown enemy type {typeName}`)
		return nil
	end
	local opts: SpawnOptions = options or {}
	local spec =
		{ name = def.displayName, color = def.color, health = def.health, walkSpeed = def.walkSpeed, size = def.size }
	local model: Model, humanoid: Humanoid, root: BasePart
	if opts.body then
		-- 0.47 E OB-E-30a: a permanent boss's own body; same root / Humanoid
		-- (the stand-in type's size) so this AI runs unchanged
		local m, h, r = BossBody.build(opts.body, spec, position)
		if not m or not h or not r then
			return nil
		end
		model, humanoid, root = m, h, r
	else
		model, humanoid, root = Body.build(spec, position)
	end
	model:SetAttribute("EnemyType", typeName)
	-- 0.46: building guards and Watch constables are crime targets; every
	-- other enemy (camps, habitats, events, bosses, mimics) is a legal hunt
	local legal = opts.building == nil and not opts.lawful
	model:SetAttribute("LegalHunt", legal)
	local rank = EnemyTactics.rankOf(def, opts.elite)
	model:SetAttribute("EnemyRank", rank)
	model:SetAttribute("EnemyRankName", EnemyTactics.rankName(rank))
	model:SetAttribute("AIState", "Idle")
	-- 0.49 F14: the client draws name, health and state in one stack
	-- (EnemyIntentController), so Roblox's own overhead name is off
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	if def.slowImmune then
		model:SetAttribute("SlowImmune", true)
	end
	CollectionService:AddTag(model, MapTags.Npc) -- spells can target it
	CollectionService:AddTag(model, MapTags.Guard)
	model.Parent = workspace
	root:SetNetworkOwner(nil) -- server simulates enemies (no client can move them)
	local guard: Guard = {
		model = model,
		humanoid = humanoid,
		root = root,
		def = def,
		typeName = typeName,
		post = position,
		target = opts.target,
		lastAttack = 0,
		lastBomb = 0,
		lastSpecial = os.clock(),
		lastBlink = 0,
		building = opts.building,
		leash = opts.leash or def.leashRange,
		legal = legal,
		traits = EnemyTactics.traits(def, opts.elite),
		state = "Idle",
		stateSince = os.clock(),
		inRange = false,
		home = true,
		lastHurt = -math.huge,
		retreats = 0,
		windup = false,
		side = if rng:NextNumber() < 0.5 then 1 else -1,
		retreatUntil = 0,
		lastRetreat = -math.huge,
		coverUntil = 0,
		lastCover = -math.huge,
		ledger = EnemyFamilies.ledger(),
	}
	if opts.body then
		-- 0.47 E-BENCH-1: a permanent boss's fight is its authored phases
		-- (exposure windows + thresholds). The generic rank tactics that undo
		-- progress (RetreatHeal mends ~24 % per retreat, Cover hides it during
		-- an exposure window) are off for it; Flank / Combo / CallAllies stay.
		local traits = table.clone(guard.traits)
		traits.RetreatHeal = false
		traits.Cover = false
		guard.traits = traits
	end
	if def.enemy047 then
		Families.attach(guard, opts.pack) -- 0.47 E01 behavior family, rare variant roll
	elseif opts.authored and FeatureFlags.isEnabled("Enemies047") then
		-- OB-E-29: a catalog enemy runs its own binding on its Config/Guards type
		local binding = Enemies047.CatalogById[opts.authored]
		if binding then
			Families.attach(guard, opts.pack, binding)
		end
	end
	table.insert(guards, guard)
	byHumanoid[humanoid] = guard
	model.Destroying:Connect(function()
		remove(guard)
		byHumanoid[humanoid] = nil
	end)
	humanoid.Died:Connect(function()
		if guard.fam then
			Families.onDied(guard)
		end
		remove(guard)
		task.delay(4, function()
			model:Destroy()
		end)
	end)
	if def.blinkOnHit then
		local last = humanoid.Health
		humanoid.HealthChanged:Connect(function(health)
			local now = os.clock()
			if health < last and health > 0 and now - guard.lastBlink > 3 then
				guard.lastBlink = now
				local angle = rng:NextNumber(0, math.pi * 2)
				local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * (def.blinkOnHit :: number)
				-- 0.49 F7: never out of its leash (that walked it home to a full reset)
				local from = model:GetPivot().Position
				local to = EnemyTactics.clampToLeash(guard.post, from + offset, guard.leash)
				model:PivotTo(model:GetPivot() + (to - from))
			end
			last = health
		end)
	end
	if def.lifetime then
		task.delay(def.lifetime, function()
			if model.Parent and humanoid.Health > 0 then
				remove(guard)
				model:Destroy()
			end
		end)
	end
	if def.summons then
		-- summons never wear the summoner's boss body (OB-E-30a)
		local summonOpts: SpawnOptions = table.clone(opts)
		summonOpts.body = nil
		-- 0.49 F14: summons are plain summons, never the summoner's catalog
		-- binding (toads ran the Mire Hexer's curse pattern)
		summonOpts.authored = nil
		for i = 1, def.summons.count do
			local angle = i / def.summons.count * math.pi * 2
			self:Spawn(
				def.summons.type,
				position + Vector3.new(math.cos(angle) * 6, 0, math.sin(angle) * 6),
				summonOpts
			)
		end
	end
	return model
end

local function postsFor(building: Model, count: number): { Vector3 }
	local posts: { Vector3 } = {}
	for _, descendant in building:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name == "GuardPost" then
			table.insert(posts, descendant.Position)
		end
	end
	if #posts == 0 then
		local center, size = building:GetBoundingBox()
		local floor = center.Position - Vector3.new(0, size.Y / 2, 0)
		for i = 1, count do
			table.insert(posts, floor + Vector3.new((i - (count + 1) / 2) * 4, 0, 0))
		end
	end
	return posts
end

local function despawnBuilding(building: Model)
	for i = #guards, 1, -1 do
		if guards[i].building == building then
			guards[i].model:Destroy()
			table.remove(guards, i)
		end
	end
end

local function spawnBuilding(building: Model)
	local typeName = building:GetAttribute("BuildingType")
	local buildingDef = if typeof(typeName) == "string" then MapBuildings[typeName] else nil
	local spec = buildingDef and buildingDef.guards
	if not spec or not Guards[spec.type] then
		return
	end
	despawnBuilding(building)
	local posts = postsFor(building, spec.count)
	for i = 1, spec.count do
		AIService:Spawn(spec.type, posts[((i - 1) % #posts) + 1], { building = building })
	end
end

-- EnemySpawn parts: keep `Count` alive, refill `RespawnSeconds` after the
-- last one died.
local function runSpawnPoint(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	local typeName = part:GetAttribute("EnemyType")
	if typeof(typeName) ~= "string" or not Guards[typeName] then
		warn(`[AIService] {part:GetFullName()} needs an EnemyType attribute from Config/Guards`)
		return
	end
	local count = tonumber(part:GetAttribute("Count")) or 1
	-- 0.47 E01: a pack spawn's members hunt together (Families "pack")
	local pack: Families.Pack? = if part:GetAttribute("Pack") == true then { members = {} } else nil
	-- 0.46 (GC D.4): each slot respawns on its own after 120 s (600 s elite)
	-- once no player is within 60 studs; RespawnSeconds still overrides.
	local elite = part:GetAttribute("AuthoredMechanic") == "elite"
	local respawn = EnemyRespawn.delay(elite, tonumber(part:GetAttribute("RespawnSeconds")))
	local function nearestPlayer(): number
		local best = math.huge
		for _, player in Players:GetPlayers() do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				best = math.min(best, (root.Position - part.Position).Magnitude)
			end
		end
		return best
	end
	local function spawnSlot(i: number): Model?
		local offset = Vector3.new((i - (count + 1) / 2) * 4, 0, 0)
		local spawnType, atNight = spawnTypeFor(typeName)
		local authoredId = part:GetAttribute("AuthoredEnemyId")
		local model = AIService:Spawn(spawnType, part.Position + offset, {
			elite = elite,
			pack = pack,
			authored = if typeof(authoredId) == "string" then authoredId else nil,
		})
		if not model then
			return nil
		end
		if atNight then
			model:SetAttribute("Night", true)
		end
		local authoredName = part:GetAttribute("AuthoredEnemyName")
		if typeof(authoredId) == "string" then
			model:SetAttribute("AuthoredEnemyId", authoredId)
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if typeof(authoredName) == "string" and humanoid then
			humanoid.DisplayName = authoredName
		end
		-- 0.46 (CAT.en.2): the catalog tell and counter, readable over the enemy.
		-- 0.49 F14: facts only; the client shows them in the enemy's one
		-- overhead stack while it winds up or stands exposed (was a second,
		-- always-on board that overlapped the state badge)
		local tell, counter = part:GetAttribute("AuthoredTelegraph"), part:GetAttribute("AuthoredCounter")
		if typeof(tell) == "string" and typeof(counter) == "string" then
			model:SetAttribute("Telegraph", tell)
			model:SetAttribute("Counter", counter)
		end
		return model
	end
	task.spawn(function()
		local slots: { Model? } = {}
		local diedAt: { number } = {}
		for i = 1, count do
			slots[i] = spawnSlot(i)
		end
		while part.Parent do
			task.wait(2)
			local now = os.clock()
			for i = 1, count do
				local model = slots[i]
				local humanoid = model and model:FindFirstChildOfClass("Humanoid")
				if model and (not model.Parent or not humanoid or humanoid.Health <= 0) then
					slots[i] = nil
					diedAt[i] = now
				end
				if slots[i] == nil and EnemyRespawn.ready(diedAt[i] or now, now, respawn, nearestPlayer()) then
					slots[i] = spawnSlot(i)
					diedAt[i] = now
				end
			end
		end
	end)
end

-- 0.46 WS.53: replicate the shared state machine's state (on change only).
-- 0.49 F19: only real transitions (EnemyTactics.commit): an event or a
-- reaction changes it at once; a flip between calm / engaged states waits
-- until the current one was held Commit.holdSeconds (the next tick applies it).
local function setState(guard: Guard, state: string)
	local now = os.clock()
	if EnemyTactics.commit(guard.state, guard.stateSince, state, now) then
		guard.state = state
		guard.stateSince = now
		guard.model:SetAttribute("AIState", state)
	end
end

-- 0.46 WS.56 CallAllies: idle allies of the same side close by join the hunt.
local function callAllies(guard: Guard, position: Vector3, player: Player)
	local radius = Behavior.Traits.CallAllies.radius
	for _, other in guards do
		if
			other ~= guard
			and other.target == nil
			and other.legal == guard.legal
			and not other.def.flees
			and other.humanoid.Health > 0
			and (other.root.Position - position).Magnitude <= radius
		then
			other.target = player
		end
	end
end

local function acquire(guard: Guard, position: Vector3, range: number?)
	local def = guard.def
	local best: Player? = nil
	local bestDistance = range or def.aggroRange -- OB-E-29: a hidden ambusher's own reveal range
	for _, player in Players:GetPlayers() do
		if isPrey(guard, player) then
			local root = targetRoot(player)
			if root then
				local distance = (root.Position - position).Magnitude
				if
					distance < bestDistance
					and (root.Position - guard.post).Magnitude <= guard.leash
					and canSee(guard, player, root)
				then
					best = player
					bestDistance = distance
				end
			end
		end
	end
	if best and not guard.target then
		if def.barkRadius then
			AIService:Alert(position, def.barkRadius, best)
		end
		if guard.traits.CallAllies then
			callAllies(guard, position, best)
		end
		if def.callsConstables and ConstableService then
			ConstableService:Alarm(position, best, `{def.displayName} spotted a thief`)
		end
	end
	guard.target = best
	guard.lostSince = nil
end

-- 0.46 WS.56: a hazard zone left by `guard` (Hazard trait + Config/Guards `hazard`).
local function leaveHazard(guard: Guard, on: string, position: Vector3)
	local spec = guard.def.hazard
	local def = spec and Behavior.Hazards[spec.kind]
	if not spec or not def or spec.on ~= on or not guard.traits.Hazard then
		return
	end
	table.insert(hazardZones, {
		kind = spec.kind,
		position = position,
		radius = def.radius,
		endsAt = os.clock() + def.seconds,
		owner = guard,
		def = def,
	})
	Attacks.hazard(spec.kind, position)
end

-- Hazards hurt only the players their owner would attack.
local function tickHazards(now: number)
	for i = #hazardZones, 1, -1 do
		if now >= hazardZones[i].endsAt then
			table.remove(hazardZones, i)
		end
	end
	if #hazardZones == 0 then
		return
	end
	for _, player in Players:GetPlayers() do
		local root, humanoid = targetRoot(player)
		if root and humanoid then
			for _, zone in hazardZones do
				if
					(Vector3.new(root.Position.X - zone.position.X, 0, root.Position.Z - zone.position.Z)).Magnitude
						<= zone.radius
					and isPrey(zone.owner, player)
				then
					local def = zone.def
					if def.damagePerSecond then
						CombatService:ApplyDamage(
							humanoid,
							{ amount = def.damagePerSecond * TICK, isTick = true, cause = def.displayName }
						)
					end
					if def.status then
						StatusService:Apply(humanoid, def.status, { duration = TICK * 3, magnitude = def.magnitude })
					end
				end
			end
		end
	end
end

-- 0.46 WS.53: an attack in three steps: marker + windup (the enemy stands
-- still, "Telegraph"), then the hit only if the target stayed in the marker.
-- Hazards and combos (WS.56) resolve on the landed hit.
local function telegraphed(
	guard: Guard,
	kind: Behavior.TelegraphKind,
	player: Player,
	humanoid: Humanoid,
	aim: Vector3,
	ctx: Attacks.Ctx
)
	local def = guard.def
	local tele = EnemyTactics.telegraph(def, kind)
	local marked = if kind == "Melee" then guard.root.Position else aim
	local radius = if kind == "Melee" then def.attackRange + tele.grace else tele.radius
	guard.windup = true
	setState(guard, "Telegraph")
	guard.humanoid:MoveTo(guard.root.Position)
	Attacks.telegraph(kind, marked, radius, tele.windup, guard.model)
	task.delay(tele.windup, function()
		guard.windup = false
		if guard.humanoid.Health <= 0 or not guard.model.Parent then
			return
		end
		local root, current = targetRoot(player)
		local from = guard.root.Position
		if not root or current ~= humanoid or not EnemyTactics.landed(kind, def, tele, from, marked, root.Position) then
			if kind ~= "Melee" then
				SpellFx:FireAllClients("Spark", "Chain", { points = { from, marked } }) -- dodged: the bolt hits the marker
			end
			return
		end
		local hitAt = root.Position
		local combo = if guard.traits.Combo
			then EnemyTactics.combo(
				EnemyTactics.hazardKindsAt(hazardZones :: any, hitAt, os.clock()),
				EnemyTactics.trigger(kind, def.knockback)
			)
			else nil
		if kind == "Melee" then
			Attacks.melee(ctx, def, from, humanoid)
		elseif kind == "Ranged" then
			Attacks.ranged(ctx, def, from, humanoid, hitAt)
		else
			local special = def.hex or def.entangle
			local seconds = if special then special.duration else 1
			Attacks.status(ctx, humanoid, if def.hex then "Frog" else "Root", seconds, from, hitAt)
		end
		if combo then
			Attacks.combo(ctx, combo, humanoid, hitAt)
		end
		leaveHazard(guard, kind, hitAt)
	end)
end

-- 0.46 WS.56 Cover: the first candidate spot the target cannot see.
local function findCover(guard: Guard, player: Player, targetPosition: Vector3): Vector3?
	local p = Behavior.Traits.Cover
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { guard.model, player.Character :: any }
	local eye = targetPosition + Vector3.new(0, 2, 0)
	for _, spot in EnemyTactics.coverCandidates(guard.root.Position, targetPosition, p.radius, p.samples) do
		if workspace:Raycast(eye, spot + Vector3.new(0, 1, 0) - eye, params) ~= nil then
			return spot
		end
	end
	return nil
end

-- How many other enemies are already fighting `player` up close (Flank).
local function engagedAllies(guard: Guard, player: Player, at: Vector3): number
	local n = 0
	for _, other in guards do
		if
			other ~= guard
			and other.target == player
			and (other.root.Position - at).Magnitude <= Behavior.Traits.Flank.engagedWithin
		then
			n += 1
		end
	end
	return n
end

local function think(guard: Guard, now: number)
	if guard.fam then
		Families.think(guard, now) -- 0.47 E01 behavior families
		return
	end
	if guard.windup then
		setState(guard, "Telegraph")
		return -- standing still until the telegraphed hit resolves
	end
	if guard.diversion and guard.diversionEndsAt and now < guard.diversionEndsAt then
		setState(guard, "Investigate")
		guard.humanoid:MoveTo(guard.diversion)
		return
	end
	local def = guard.def
	local position = guard.root.Position

	if def.flees then
		local nearest: BasePart? = nil
		for _, player in Players:GetPlayers() do
			local root = targetRoot(player)
			if root and (root.Position - position).Magnitude < def.aggroRange then
				if not nearest or (root.Position - position).Magnitude < (nearest.Position - position).Magnitude then
					nearest = root
				end
			end
		end
		setState(guard, EnemyTactics.state({ flees = true, threatened = nearest ~= nil }))
		if nearest then
			local away = Vector3.new(position.X - nearest.Position.X, 0, position.Z - nearest.Position.Z)
			if away.Magnitude > 0.01 then
				guard.humanoid:MoveTo(position + away.Unit * 20)
			end
		end
		return
	end

	-- 0.46 WS.56 RetreatHeal: fall back towards the post and mend. 0.49 F7:
	-- no mend while it is being hit (EnemyTactics.retreatHeal)
	if now < guard.retreatUntil then
		setState(guard, "Retreat")
		guard.humanoid:MoveTo(guard.post)
		CombatService:Heal(
			guard.humanoid,
			EnemyTactics.retreatHeal(guard.humanoid.MaxHealth, TICK, now, guard.lastHurt)
		)
		return
	end
	-- 0.46 WS.56 Cover: hold a spot out of the target's sight
	if now < guard.coverUntil and guard.coverPoint then
		setState(guard, "Cover")
		guard.humanoid:MoveTo(guard.coverPoint)
		return
	end

	-- Keep the current target only while it's still valid and reachable.
	-- 0.49 F7 / F19: death, hiding, leaving or the law end the chase at once;
	-- out of reach (past the leash margin, or far out of sight range) ends it
	-- only after Commit.targetGrace (a step back in keeps the fight going)
	local target = guard.target
	if target then
		local root = targetRoot(target)
		if not root or target.Parent ~= Players or not isPrey(guard, target) then
			guard.target = nil
			guard.lostSince = nil
		else
			local outside = EnemyTactics.pastLeash(guard.post, root.Position, guard.leash)
				or (root.Position - position).Magnitude > def.aggroRange * 1.5
			local keep, since = EnemyTactics.holdTarget(outside, guard.lostSince, now)
			guard.lostSince = since
			if not keep then
				guard.target = nil
				guard.lostSince = nil
			end
		end
	end
	if not guard.target then
		acquire(guard, position)
	end

	local player = guard.target
	if player then
		local root, humanoid = targetRoot(player)
		if root and humanoid then
			local damageScale = guard.model:GetAttribute("DamageScale")
			local provokedAt = guard.provokers and guard.provokers[player]
			local ctx = {
				Combat = CombatService,
				Status = StatusService,
				scale = if typeof(damageScale) == "number" then math.clamp(damageScale, 1, 1.5) else 1,
				provoked = provokedAt ~= nil and os.clock() - provokedAt <= PROVOKED_SECONDS,
			}
			local distance = (root.Position - position).Magnitude
			local health = guard.humanoid.Health / math.max(guard.humanoid.MaxHealth, 1)
			if EnemyTactics.shouldRetreat(guard.traits, health, now, guard.lastRetreat, guard.retreats) then
				guard.lastRetreat = now
				guard.retreats += 1
				guard.retreatUntil = now + Behavior.Traits.RetreatHeal.seconds
				setState(guard, "Retreat")
				return
			end
			if EnemyTactics.shouldCover(guard.traits, health, now, guard.lastCover) then
				guard.lastCover = now
				local spot = findCover(guard, player, root.Position)
				if spot then
					guard.coverPoint = spot
					guard.coverUntil = now + Behavior.Traits.Cover.seconds
					setState(guard, "Cover")
					guard.humanoid:MoveTo(spot)
					return
				end
			end
			-- 0.49 F19: "Fighting" holds until the target is rangeExit x away
			guard.inRange = def.attack ~= "None" and EnemyTactics.inRange(guard.inRange, distance, def.attackRange)
			setState(guard, EnemyTactics.state({ hasTarget = true, inRange = guard.inRange }))
			local special = def.hex or def.entangle
			if
				special
				and now - guard.lastSpecial >= special.cooldown
				and distance <= math.max(def.attackRange, 30)
			then
				guard.lastSpecial = now
				telegraphed(guard, "Special", player, humanoid, root.Position, ctx)
				return
			end
			if
				def.bomb
				and distance > def.attackRange
				and distance <= def.bomb.range
				and now - guard.lastBomb >= def.bomb.cooldown
			then
				guard.lastBomb = now
				Attacks.bomb(ctx, def.bomb, root.Position, function(at: Vector3)
					leaveHazard(guard, "Bomb", at)
				end)
			end
			if def.attack == "Ranged" then
				local move = EnemyTactics.rangedMove(distance, def.attackRange, guard.traits.Kite == true)
				if move == "Back" then
					local away = Vector3.new(position.X - root.Position.X, 0, position.Z - root.Position.Z)
					guard.humanoid:MoveTo(position + (if away.Magnitude > 0.01 then away.Unit else Vector3.xAxis) * 10)
				elseif move == "Forward" then
					guard.humanoid:MoveTo(root.Position)
				elseif move == "Strafe" then
					guard.humanoid:MoveTo(
						EnemyTactics.strafePoint(position, root.Position, guard.side, Behavior.Traits.Kite.strafe)
					)
				else
					guard.humanoid:MoveTo(position)
				end
				if distance <= def.attackRange and now - guard.lastAttack >= def.attackCooldown then
					guard.lastAttack = now
					guard.side = -guard.side -- strafe the other way after each shot
					telegraphed(guard, "Ranged", player, humanoid, root.Position, ctx)
				end
			elseif def.attack ~= "None" then
				if distance <= def.attackRange then
					guard.humanoid:MoveTo(position) -- stop and swing
					if now - guard.lastAttack >= def.attackCooldown then
						guard.lastAttack = now
						telegraphed(guard, "Melee", player, humanoid, root.Position, ctx)
					end
				elseif guard.traits.Flank and engagedAllies(guard, player, root.Position) > 0 then
					local p = Behavior.Traits.Flank
					guard.humanoid:MoveTo(
						EnemyTactics.flankPoint(position, root.Position, guard.side, p.angle, def.attackRange * 0.8)
					)
				else
					guard.humanoid:MoveTo(root.Position)
				end
			end
			return
		end
	end

	-- No target: return to post
	-- horizontal: the root stands above the post's ground point (hip height).
	-- 0.49 F19: home with hysteresis (no Idle <-> Leash flicker at the post);
	-- back home, the next fight may retreat again
	guard.inRange = false
	guard.home = EnemyTactics.atHome(guard.home, guard.post, position)
	if guard.home then
		guard.retreats = 0
	end
	setState(guard, EnemyTactics.state({ awayFromPost = not guard.home }))
	if not guard.home then
		guard.humanoid:MoveTo(guard.post)
	end
end

local function insideZone(zone: BasePart, position: Vector3): boolean
	local localPos = zone.CFrame:PointToObjectSpace(position)
	local half = zone.Size / 2
	return math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y + 6 and math.abs(localPos.Z) <= half.Z
end

local function checkHostileZones()
	local zones = CollectionService:GetTagged(MapTags.HostileZone)
	if #zones == 0 then
		return
	end
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and StateService:IsGhost(player) then
			for _, zone in zones do
				if zone:IsA("BasePart") and insideZone(zone, root.Position) then
					-- 0.46 (GC B.1/B.2): marked boundary + one-time confirmation
					if CrimeConsentService then
						CrimeConsentService:Commit(
							player,
							"restricted",
							`entered {zone:GetAttribute("ZoneName") or "a hostile camp"}`
						)
					else
						StateService:MakeRed(player, `entered {zone:GetAttribute("ZoneName") or "a hostile camp"}`)
					end
					break
				end
			end
		end
	end
end

-- Golden Goblin: somewhere near a random building door.
local function trySpawnGoblin()
	if rng:NextNumber() > GOBLIN_CHANCE then
		return
	end
	local buildings = CollectionService:GetTagged(MapTags.Building)
	if #buildings == 0 then
		return
	end
	local building = buildings[rng:NextInteger(1, #buildings)]
	if building:IsA("Model") then
		local pivot = building:GetPivot()
		AIService:Spawn("GoldenGoblin", pivot.Position + pivot.LookVector * 14)
		for _, player in Players:GetPlayers() do
			Notify:FireClient(player, Text.get("AI.AGoldenGoblinIs"), "info")
		end
	end
end

-- Sends every living enemy within `radius` after `player` (loud entries, barks).
function AIService:Alert(position: Vector3, radius: number, player: Player)
	for _, guard in guards do
		if
			(guard.root.Position - position).Magnitude <= radius
			and guard.humanoid.Health > 0
			and not guard.def.flees
		then
			guard.target = player
		end
	end
end

function AIService:Divert(model: Model, destination: Vector3, seconds: number)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local guard = humanoid and byHumanoid[humanoid]
	if guard then
		guard.target = nil
		guard.diversion = destination
		guard.diversionEndsAt = os.clock() + seconds
		guard.humanoid:MoveTo(destination)
	end
end

-- A noise (Util/Noise) of `radius` at `position`: every idle guard that hears
-- it (walls halve the reach) walks to the last heard position and looks
-- around. Never a sighting: chasing still needs `acquire` (line of sight).
-- Returns how many guards turned to investigate.
-- creaturesOnly (0.46 GC.D.13 Hollow Heart): only wild creatures respond.
function AIService:Hear(position: Vector3, radius: number, source: Instance?, creaturesOnly: boolean?): number
	local turned = 0
	for _, guard in guards do
		local root = guard.root
		local distance = (root.Position - position).Magnitude
		if
			guard.target == nil
			and (not creaturesOnly or guard.legal == true)
			and not guard.def.flees
			and guard.humanoid.Health > 0
			and distance <= radius
			and (position - guard.post).Magnitude <= guard.leash
		then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = if source then { guard.model, source } else { guard.model }
			local hit = workspace:Raycast(root.Position, position - root.Position, params)
			if Noise.heard(radius, distance, hit == nil) then
				guard.diversion = position
				guard.diversionEndsAt = os.clock() + Noise.InvestigateSeconds
				guard.humanoid:MoveTo(position)
				turned += 1
			end
		end
	end
	return turned
end

-- 0.47 B01: move a living enemy's post (modifier patrols and roaming elites).
-- With no target it walks there; leash and chase rules follow the new post.
function AIService:SetPost(model: Model, position: Vector3)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local guard = humanoid and byHumanoid[humanoid]
	if guard and guard.humanoid.Health > 0 then
		guard.post = position
		if guard.fam then
			Families.moved(guard) -- 0.47 E01: its route anchors follow the post
		end
		if guard.target == nil then
			guard.humanoid:MoveTo(position)
		end
	end
end

-- 0.47 E01: every defeated enemy with its verified contributors (players
-- whose damage landed since its last full reset; the killer included).
function AIService:OnDefeated(callback: (Model, { Player }) -> ())
	table.insert(defeatedCallbacks, callback)
end

-- 0.47 E01: a player near an enemy saw it prepare an attack (Bestiary: observed).
function AIService:OnObserved(callback: (Player, Model) -> ())
	table.insert(observedCallbacks, callback)
end

function AIService:GetGuardCount(): number
	return #guards
end

-- How many living enemies of a type exist (ConstableService caps).
function AIService:CountOf(typePrefix: string): number
	local count = 0
	for _, guard in guards do
		if string.sub(guard.typeName, 1, #typePrefix) == typePrefix and guard.humanoid.Health > 0 then
			count += 1
		end
	end
	return count
end

-- 0.47 E01: the bible enemies of this map's region at their habitats, as
-- EnemySpawn parts (individual respawn, night rules and the catalog tell
-- board come from runSpawnPoint). Only where the authored region is built.
local function placeEnemies047()
	if not FeatureFlags.isEnabled("Enemies047") then
		return
	end
	local region = Regions.ByMapId[PlaceInfo.mapId() or Maps.Order[1]]
	local built = false
	for _, child in workspace:GetChildren() do
		if region and child:GetAttribute("AuthoredRegionId") == region.id then
			built = true
		end
	end
	if not region or not built then
		return
	end
	local sitesBuilt = FeatureFlags.isEnabled("Exploration047")
	local folder = Instance.new("Folder")
	folder.Name = "Enemies047"
	local unplaced: { string } = {}
	for _, enemy in Enemies047.ByRegion[region.id] or {} do
		local site = if sitesBuilt then Exploration047.SiteById[enemy.habitat] else nil
		local at = EnemyFamilies.spawnPoint(site) -- the authored habitat only (OB-E-03)
		if not at then
			table.insert(unplaced, enemy.id)
		end
		if at then
			local part = Instance.new("Part")
			part.Name = enemy.id
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Transparency = 1
			part.Size = Vector3.one
			part.Position = at
			part:SetAttribute("EnemyType", enemy.id)
			part:SetAttribute("AuthoredEnemyId", enemy.id)
			part:SetAttribute("AuthoredEnemyName", enemy.name)
			part:SetAttribute("AuthoredTelegraph", enemy.attack)
			part:SetAttribute("AuthoredCounter", enemy.counter)
			part:SetAttribute("AuthoredLootPool", enemy.pool)
			part:SetAttribute("Habitat", enemy.habitat)
			part:SetAttribute("Family", enemy.family)
			local family = Enemies047.Families[enemy.family]
			if family.packSize then
				part:SetAttribute("Count", family.packSize)
				part:SetAttribute("Pack", true)
			end
			part.Parent = folder
			CollectionService:AddTag(part, MapTags.EnemySpawn)
		end
	end
	if #unplaced > 0 then
		local list = table.concat(unplaced, ", ")
		warn(`[AIService] Enemies047 habitat sites not built here; not placed: {list}`)
	end
	folder.Parent = workspace
end

function AIService:Init(registry)
	StateService = registry.StateService
	StatusService = registry.StatusService
	CombatService = registry.CombatService
	CrimeConsentService = registry.CrimeConsentService
	Families.init({
		isPrey = isPrey,
		targetRoot = targetRoot,
		canSee = canSee,
		setState = setState,
		acquire = acquire,
		provoked = function(guard: any, player: Player): boolean
			local at = guard.provokers and guard.provokers[player]
			return at ~= nil and os.clock() - at <= PROVOKED_SECONDS
		end,
		observed = function(player: Player, guard: any)
			for _, callback in observedCallbacks do
				task.spawn(callback, player, guard.model)
			end
		end,
		combat = CombatService,
		status = StatusService,
	})
	BreakInService = registry.BreakInService
	InventoryService = registry.InventoryService
	ReservedDropService = registry.ReservedDropService
	ConstableService = registry.ConstableService
end

function AIService:Start()
	-- 0.46 (legal PvE): remember the Ghost hunters a wild creature fights back against
	-- 0.47 E01 Families: shields, guarded fronts and exposed recovery windows
	CombatService:AddIncomingModifier(function(humanoid: Humanoid, info: any): number
		local guard = byHumanoid[humanoid]
		return if guard and guard.fam then Families.damageFactor(guard, info) else 1
	end)
	-- OB-E-29: tether posts break on any hit and never die (no kill credit)
	CombatService:AddDeathPreventer(function(humanoid: Humanoid): number?
		return if Families.isMark(humanoid) then 1 else nil
	end)
	CombatService:OnDamaged(function(humanoid: Humanoid, info: any)
		if Families.onMarkDamaged(humanoid) then
			return
		end
		local guard = byHumanoid[humanoid]
		local source = info.source
		if guard and source then
			EnemyFamilies.contribute(guard.ledger, source, info.healthLost or info.amount or 0)
		end
		if guard and (info.healthLost or info.amount or 0) > 0 then
			guard.lastHurt = os.clock() -- 0.49 F7: no RetreatHeal mend while being hit
		end
		-- 0.49 F19: a hit from a player it hunts, standing inside its leash,
		-- is a sighting (it fights back instead of standing idle or walking home)
		if
			guard
			and not guard.target
			and not guard.def.flees
			and typeof(source) == "Instance"
			and source:IsA("Player")
			and isPrey(guard, source)
		then
			local root = targetRoot(source)
			if root and (root.Position - guard.post).Magnitude <= guard.leash then
				guard.target = source
				guard.lostSince = nil
			end
		end
		-- 0.46 (legal PvE): a wild creature fights back against a Ghost who hit
		-- it (0.49: recorded first, so a homeward family enemy turns back too)
		if guard and guard.legal and source and StateService:IsGhost(source) then
			local provokers: { [Player]: number } = guard.provokers or {}
			provokers[source] = os.clock()
			guard.provokers = provokers
			if not guard.target then
				guard.target = source
			end
		end
		if guard and guard.fam then
			Families.onDamaged(guard, info)
			-- a pack defends its member: a Ghost who hunts one is fair game for all
			local pack = guard.fam.pack
			if pack and guard.legal and source and StateService:IsGhost(source) then
				for _, member in pack.members do
					local provokers: { [Player]: number } = member.provokers or {}
					provokers[source] = os.clock()
					member.provokers = provokers
				end
			end
		end
	end)
	CollectionService:GetInstanceAddedSignal(MapTags.Building):Connect(function(instance)
		if instance:IsA("Model") then
			spawnBuilding(instance)
		end
	end)
	for _, instance in CollectionService:GetTagged(MapTags.Building) do
		if instance:IsA("Model") then
			spawnBuilding(instance)
		end
	end
	BreakInService:OnReset(spawnBuilding) -- fresh guards when the building relocks
	placeEnemies047()
	CollectionService:GetInstanceAddedSignal(MapTags.EnemySpawn):Connect(runSpawnPoint)
	for _, part in CollectionService:GetTagged(MapTags.EnemySpawn) do
		runSpawnPoint(part)
	end
	CombatService:OnKilled(function(humanoid: Humanoid, killer: Player?)
		local guard = byHumanoid[humanoid]
		if guard and killer then
			giveDrops(guard, killer)
		end
		if guard then
			if killer then
				EnemyFamilies.contribute(guard.ledger, killer, 1)
			end
			local contributors: { Player } = {}
			for _, who in EnemyFamilies.commit(guard.ledger) do
				if typeof(who) == "Instance" and who:IsA("Player") and who.Parent == Players then
					table.insert(contributors, who)
				end
			end
			for _, callback in defeatedCallbacks do
				task.spawn(callback, guard.model, contributors)
			end
		end
	end)

	task.spawn(function()
		local nextGoblin = os.clock() + GOBLIN_EVERY
		while true do
			task.wait(TICK)
			local now = os.clock()
			for _, guard in table.clone(guards) do
				if guard.humanoid.Health > 0 then
					think(guard, now)
				end
			end
			checkHostileZones()
			tickHazards(now)
			if now >= nextGoblin then
				nextGoblin = now + GOBLIN_EVERY
				trySpawnGoblin()
			end
		end
	end)
end

return AIService
