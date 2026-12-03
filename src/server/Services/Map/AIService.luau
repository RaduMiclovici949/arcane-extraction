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
-- Parts tagged "HostileZone" (the bandit camp) turn Ghosts who walk in Red.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Guards = require(Shared.Config.Guards)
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
local Attacks = require(Enemies.Attacks)
local LootRoll = require(script.Parent.Parent.Parent.Util.LootRoll)
local Catalog = require(script.Parent.Parent.Parent.Util.AuthoredCatalog)
local Noise = require(script.Parent.Parent.Parent.Util.Noise)
local EnemyRespawn = require(script.Parent.Parent.Parent.Util.EnemyRespawn)
local Clock = require(script.Parent.Parent.Parent.Util.Clock)
local Night = require(Shared.Config.Night)
local WorldClock = require(Shared.Util.WorldClock)
local FeatureFlags = require(Shared.Util.FeatureFlags)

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
}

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
local byHumanoid: { [Humanoid]: Guard } = {} -- kept until the body is gone (drops)
local rng = Random.new()

local Notify = Net.get("Notify")
local LootFound = Net.get("LootFound")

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
	if enemy then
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
				Notify:FireClient(killer, "Too much loot on the ground: this drop is lost.", "bad")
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
	local model, humanoid, root = Body.build(
		{ name = def.displayName, color = def.color, health = def.health, walkSpeed = def.walkSpeed, size = def.size },
		position
	)
	model:SetAttribute("EnemyType", typeName)
	-- 0.46: building guards and Watch constables are crime targets; every
	-- other enemy (camps, habitats, events, bosses, mimics) is a legal hunt
	local legal = opts.building == nil and not opts.lawful
	model:SetAttribute("LegalHunt", legal)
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
	}
	table.insert(guards, guard)
	byHumanoid[humanoid] = guard
	model.Destroying:Connect(function()
		remove(guard)
		byHumanoid[humanoid] = nil
	end)
	humanoid.Died:Connect(function()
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
				model:PivotTo(model:GetPivot() + offset)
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
		for i = 1, def.summons.count do
			local angle = i / def.summons.count * math.pi * 2
			self:Spawn(def.summons.type, position + Vector3.new(math.cos(angle) * 6, 0, math.sin(angle) * 6), opts)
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
		local model = AIService:Spawn(spawnType, part.Position + offset)
		if not model then
			return nil
		end
		if atNight then
			model:SetAttribute("Night", true)
		end
		local authoredId = part:GetAttribute("AuthoredEnemyId")
		local authoredName = part:GetAttribute("AuthoredEnemyName")
		if typeof(authoredId) == "string" then
			model:SetAttribute("AuthoredEnemyId", authoredId)
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if typeof(authoredName) == "string" and humanoid then
			humanoid.DisplayName = authoredName
		end
		-- 0.46 (CAT.en.2): the catalog tell and counter, readable over the enemy
		local tell, counter = part:GetAttribute("AuthoredTelegraph"), part:GetAttribute("AuthoredCounter")
		local head = model:FindFirstChild("Head") or model.PrimaryPart
		if typeof(tell) == "string" and typeof(counter) == "string" and head then
			model:SetAttribute("Telegraph", tell)
			model:SetAttribute("Counter", counter)
			local board = Instance.new("BillboardGui")
			board.Name = "Tell"
			board.Size = UDim2.fromOffset(220, 36)
			board.StudsOffset = Vector3.new(0, 3.5, 0)
			board.MaxDistance = 45
			board.Adornee = head :: BasePart
			local text = Instance.new("TextLabel")
			text.Size = UDim2.fromScale(1, 1)
			text.BackgroundTransparency = 1
			text.TextScaled = true
			text.TextColor3 = Color3.fromRGB(255, 225, 150)
			text.TextStrokeTransparency = 0.4
			text.Text = `Tell: {tell}. Counter: {counter}.`
			text.Parent = board
			board.Parent = model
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

local function acquire(guard: Guard, position: Vector3)
	local def = guard.def
	local best: Player? = nil
	local bestDistance = def.aggroRange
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
		if def.callsConstables and ConstableService then
			ConstableService:Alarm(position, best, `{def.displayName} spotted a thief`)
		end
	end
	guard.target = best
end

local function think(guard: Guard, now: number)
	if guard.diversion and guard.diversionEndsAt and now < guard.diversionEndsAt then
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
		if nearest then
			local away = Vector3.new(position.X - nearest.Position.X, 0, position.Z - nearest.Position.Z)
			if away.Magnitude > 0.01 then
				guard.humanoid:MoveTo(position + away.Unit * 20)
			end
		end
		return
	end

	-- Keep the current target only while it's still valid and reachable
	local target = guard.target
	if target then
		local root = targetRoot(target)
		if
			not root
			or target.Parent ~= Players
			or not isPrey(guard, target)
			or (root.Position - guard.post).Magnitude > guard.leash
			or (root.Position - position).Magnitude > def.aggroRange * 1.5
		then
			guard.target = nil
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
			local special = def.hex or def.entangle
			if
				special
				and now - guard.lastSpecial >= special.cooldown
				and distance <= math.max(def.attackRange, 30)
			then
				guard.lastSpecial = now
				Attacks.status(
					ctx,
					humanoid,
					if def.hex then "Frog" else "Root",
					special.duration,
					position,
					root.Position
				)
			end
			if
				def.bomb
				and distance > def.attackRange
				and distance <= def.bomb.range
				and now - guard.lastBomb >= def.bomb.cooldown
			then
				guard.lastBomb = now
				Attacks.bomb(ctx, def.bomb, root.Position)
			end
			if def.attack == "Ranged" then
				if distance < def.attackRange * 0.4 then
					local away = Vector3.new(position.X - root.Position.X, 0, position.Z - root.Position.Z)
					guard.humanoid:MoveTo(position + (if away.Magnitude > 0.01 then away.Unit else Vector3.xAxis) * 10)
				elseif distance > def.attackRange * 0.9 then
					guard.humanoid:MoveTo(root.Position)
				else
					guard.humanoid:MoveTo(position)
				end
				if distance <= def.attackRange and now - guard.lastAttack >= def.attackCooldown then
					guard.lastAttack = now
					Attacks.ranged(ctx, def, position, humanoid, root.Position)
				end
			elseif def.attack ~= "None" then
				if distance <= def.attackRange then
					guard.humanoid:MoveTo(position) -- stop and swing
					if now - guard.lastAttack >= def.attackCooldown then
						guard.lastAttack = now
						Attacks.melee(ctx, def, position, humanoid)
					end
				else
					guard.humanoid:MoveTo(root.Position)
				end
			end
			return
		end
	end

	-- No target: return to post
	if (position - guard.post).Magnitude > 3 then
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
			Notify:FireClient(player, "A Golden Goblin is loose in the village!", "info")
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

function AIService:Init(registry)
	StateService = registry.StateService
	StatusService = registry.StatusService
	CombatService = registry.CombatService
	CrimeConsentService = registry.CrimeConsentService
	BreakInService = registry.BreakInService
	InventoryService = registry.InventoryService
	ReservedDropService = registry.ReservedDropService
	ConstableService = registry.ConstableService
end

function AIService:Start()
	-- 0.46 (legal PvE): remember the Ghost hunters a wild creature fights back against
	CombatService:OnDamaged(function(humanoid: Humanoid, info: any)
		local guard = byHumanoid[humanoid]
		local source = info.source
		if guard and guard.legal and source and StateService:IsGhost(source) then
			local provokers: { [Player]: number } = guard.provokers or {}
			provokers[source] = os.clock()
			guard.provokers = provokers
			if not guard.target then
				guard.target = source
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
	CollectionService:GetInstanceAddedSignal(MapTags.EnemySpawn):Connect(runSpawnPoint)
	for _, part in CollectionService:GetTagged(MapTags.EnemySpawn) do
		runSpawnPoint(part)
	end
	CombatService:OnKilled(function(humanoid: Humanoid, killer: Player?)
		local guard = byHumanoid[humanoid]
		if guard and killer then
			giveDrops(guard, killer)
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
			if now >= nextGoblin then
				nextGoblin = now + GOBLIN_EVERY
				trySpawnGoblin()
			end
		end
	end)
end

return AIService
