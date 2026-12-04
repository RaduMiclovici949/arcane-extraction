--!strict
-- 0.47 Chapter B01: owns the active expedition modifier of this map server
-- (Config/ExpeditionModifiers, schedule in Shared/Util/ModifierRules). Inert
-- while the ExpeditionModifiers flag is off.
--   * At most one modifier at a time (ConcurrencyCap): the clock picks it
--     (Util/Clock, so Studio DebugTimeOffset fast-forwards it); the Tavern
--     map board (QueueService) shows the same answer before entry. Announced
--     when it starts, when it ends and to every player who arrives.
--   * Effects reuse existing systems, and everything they place is removed
--     when the window ends:
--       AnomalyWatch       WorldService:SetWeatherOverride; telegraphed hazard
--                          pads (CombatService damage, like event hazards);
--                          lawful resource nodes (run gold, first valid
--                          gather wins); one rare cache attempt per player per
--                          run (LootRoll + InventoryService / ReservedDrop).
--       HeightenedWatch    extra lawful Watch constables (AIService) walking
--                          catalog NPC routes; they chase Red players only, so
--                          crimes stay crimes and legal work stays open.
--       RoamingInfestation one elite (AIService elite rank) per affected
--                          habitat, roaming around it, never respawned in the
--                          window; its reward is its normal kill drops.
--       RecoveryShift      a district marked damaged: repair fixtures (run
--                          gold, capped per player) and salvage nodes; nothing
--                          about PvP or crime changes.
--   * Police officers never take modifier rewards (police don't loot).
-- Workspace attributes: ExpeditionModifier (id), ExpeditionModifierEndsAt.
-- Nothing here is saved: the cache guard is keyed by the run id.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Modifiers = require(Shared.Config.ExpeditionModifiers)
local Regions = require(Shared.Config.Regions)
local Items = require(Shared.Config.Items)
local ModifierRules = require(Shared.Util.ModifierRules)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local StableIds = require(Shared.Util.StableIds)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ItemRules = require(Shared.Util.ItemRules)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Clock = require(Util.Clock)
local Prompts = require(Util.Prompts)
local Build = require(Util.Build)
local LootRoll = require(Util.LootRoll)
local MovementGuard = require(Util.MovementGuard)
local Catalog = require(Util.AuthoredCatalog)
local AuthoredWorld = require(Util.AuthoredWorld)

local ExpeditionModifierService = {}

local RaidService: any
local AIService: any
local WorldService: any
local CombatService: any
local InventoryService: any
local ReservedDropService: any
local DataService: any

local Notify = Net.get("Notify")
local LootFound = Net.get("LootFound")

local region: string? = nil
local current: ModifierRules.Active? = nil
local generation = 0 -- bumps on every start / stop: old effect loops end
local folder: Folder? = nil
local cleanups: { () -> () } = {}
local cacheLedger: { [string]: boolean } = {} -- ModifierRules.cacheKey(runId)
local repairs: { [number]: number } = {} -- UserId -> repairs this window
local rng = Random.new()

local function minutesLeft(active: ModifierRules.Active): number
	return math.max(1, math.ceil((active.endsAt - Clock.now()) / 60))
end

local function defOf(active: ModifierRules.Active): Modifiers.Modifier
	return Modifiers.ById[active.id]
end

local function notifyRunners(text: string, kind: string)
	for _, player in Players:GetPlayers() do
		if RaidService:IsInRun(player) then
			Notify:FireClient(player, text, kind)
		end
	end
end

-- May this player take a modifier reward? (in a run, not a Watch officer)
local function rewardable(player: Player): boolean
	if not RaidService:IsInRun(player) then
		return false
	end
	if RaidService:IsPolice(player) then
		Notify:FireClient(player, Text.get("ExpeditionModifier.PoliceNoReward"), "info")
		return false
	end
	return true
end

---------------------------------------------------------------------------
-- Places
---------------------------------------------------------------------------

local function anchorAt(id: string): Vector3?
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and part:GetAttribute("Anchor") == id then
			return part.Position
		end
	end
	return nil
end

-- Townsfolk waypoints in a stable order (legacy layouts without anchors).
local function waypoints(): { Vector3 }
	local parts = CollectionService:GetTagged(MapTags.Waypoint)
	table.sort(parts, function(a, b)
		return a:GetFullName() < b:GetFullName()
	end)
	local out: { Vector3 } = {}
	for _, part in parts do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			table.insert(out, part.Position)
		end
	end
	return out
end

-- The center of a catalog district: its route anchor, else a stable waypoint.
local function districtCenter(district: string): Vector3?
	local at = anchorAt(district .. ".route")
	if at then
		return at
	end
	local points = waypoints()
	if #points == 0 then
		return nil
	end
	return points[ModifierRules.hash(district) % #points + 1]
end

local function districtName(district: string): string
	local def = Catalog.Regions[string.sub(district, 1, 1)]
	for _, row in (def and def.districts or {}) :: { any } do
		if row.id == district then
			return row.name
		end
	end
	return district
end

-- A ground point on a ring around `center` (raycast down past our own parts).
local function ringPoint(center: Vector3, index: number, count: number, radius: number): Vector3
	local angle = (index / math.max(1, count)) * math.pi * 2
	local at = center + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if folder then { folder } else {}
	local hit = workspace:Raycast(at + Vector3.new(0, 60, 0), Vector3.new(0, -160, 0), params)
	return if hit then hit.Position else at
end

local function newPart(name: string, at: Vector3, size: Vector3, color: Color3, material: Enum.Material?): BasePart
	local part = Build.part(
		folder :: Folder,
		name,
		size,
		CFrame.new(at + Vector3.new(0, size.Y / 2, 0)),
		color,
		material or Enum.Material.SmoothPlastic
	)
	part.CanCollide = false
	return part
end

---------------------------------------------------------------------------
-- Shared effect pieces
---------------------------------------------------------------------------

-- Lawful nodes: the first valid gather takes it and pays run gold.
local function resourceNodes(center: Vector3, count: number, radius: number, gold: number, token: number)
	for i = 1, count do
		local node = newPart(
			"ResourceNode",
			ringPoint(center, i, count, radius),
			Vector3.new(2.5, 2.5, 2.5),
			Color3.fromRGB(120, 220, 255),
			Enum.Material.Neon
		)
		local prompt = Prompts.create(node, {
			actionText = Text.get("ExpeditionModifier.Prompt.Gather"),
			objectText = Text.get("ExpeditionModifier.Prompt.Node"),
			holdDuration = 1,
			maxDistance = 10,
		})
		Prompts.onTriggered(prompt, function(player: Player)
			if generation ~= token or node.Parent == nil or not rewardable(player) then
				return
			end
			if RaidService:AddCarriedGold(player, gold) then
				node:Destroy()
				Notify:FireClient(player, Text.format("ExpeditionModifier.Gathered", { gold = gold }), "good")
			end
		end)
	end
end

local function deliverLoot(player: Player, ids: { string }, at: Vector3)
	local found = {}
	for _, templateId in ids do
		local template = Items[templateId]
		local condition = if template and template.kind == "Valuable" then LootRoll.rollCondition(rng, 0) else nil
		local item = InventoryService:CreateIntoBag(player, templateId, condition)
		if not item then
			-- QA46-01: what does not fit lies here, reserved for this player and run
			if not ReservedDropService:Drop(player, templateId, condition, at, "modifier") then
				Notify:FireClient(player, Text.get("AI.TooMuchLootOn"), "bad")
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
		LootFound:FireClient(player, found)
	end
end

---------------------------------------------------------------------------
-- Effects
---------------------------------------------------------------------------

local function anomaly(def: Modifiers.Modifier, active: ModifierRules.Active, token: number)
	local cfg = Modifiers.Anomaly
	-- the scheduled local weather window (WorldService owns weather)
	WorldService:SetWeatherOverride(def.weather, os.time() + (active.endsAt - Clock.now()))
	table.insert(cleanups, function()
		WorldService:SetWeatherOverride(nil, nil)
	end)
	local center = districtCenter(def.district or "")
	if not center then
		return
	end
	-- telegraphed hazard pads: warning (faint), hot (solid, hurts), calm
	for i = 1, cfg.Hazards do
		local pad = newPart(
			"AnomalyHazard",
			ringPoint(center, i, cfg.Hazards, 22),
			Vector3.new(cfg.HazardRadius * 2, 0.4, cfg.HazardRadius * 2),
			Color3.fromRGB(150, 120, 255),
			Enum.Material.Neon
		)
		pad.CanQuery, pad.CanTouch = false, false
		task.spawn(function()
			local last: { [Player]: number } = {}
			while generation == token and pad.Parent do
				local phase = (Clock.now() - active.startsAt) % cfg.HazardPeriod
				local hot = phase >= cfg.HazardWarning and phase < cfg.HazardWarning + cfg.HazardHot
				pad.Transparency = if phase < cfg.HazardWarning then 0.55 elseif hot then 0.1 else 0.9
				if hot then
					for _, player in Players:GetPlayers() do
						local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
						if
							humanoid
							and RaidService:IsInRun(player)
							and MovementGuard.withinRange(player, pad.Position, cfg.HazardRadius)
							and (last[player] or 0) < os.time()
						then
							last[player] = os.time()
							CombatService:ApplyDamage(
								humanoid,
								{ amount = cfg.HazardDamage, cause = Text.get("ExpeditionModifier.HazardCause") }
							)
						end
					end
				end
				task.wait(0.35)
			end
		end)
	end
	resourceNodes(center, cfg.Nodes, 36, cfg.NodeGold, token)
	-- the rare cache: one attempt per player per run
	local cache = def.cache
	if not cache then
		return
	end
	local box = newPart(
		"AnomalyCache",
		ringPoint(center, 0, 1, 10),
		Vector3.new(3, 2.5, 2.5),
		Color3.fromRGB(210, 180, 90),
		Enum.Material.Neon
	)
	Build.sign(box, Text.get("ExpeditionModifier.CacheSign"), Color3.fromRGB(255, 230, 150))
	local prompt = Prompts.create(box, {
		actionText = Text.get("ExpeditionModifier.Prompt.Open"),
		objectText = Text.get("ExpeditionModifier.Prompt.Cache"),
		holdDuration = cfg.CacheHoldSeconds,
		maxDistance = 10,
	})
	local tier = Regions.ById[active.region] and Regions.ById[active.region].tier or 1
	Prompts.onTriggered(prompt, function(player: Player)
		if generation ~= token or not rewardable(player) then
			return
		end
		local run = RaidService:GetRun(player)
		if not run or not ModifierRules.takeOnce(cacheLedger, ModifierRules.cacheKey(run.Id)) then
			Notify:FireClient(player, Text.get("ExpeditionModifier.CacheUsed"), "info")
			return
		end
		local ids = LootRoll.roll(cache.container, rng, 0, 0, cache.pool, tier)
		if #ids == 0 then
			Notify:FireClient(player, Text.get("ExpeditionModifier.CacheEmpty"), "info")
			return
		end
		Notify:FireClient(player, Text.get("ExpeditionModifier.CacheOpened"), "good")
		deliverLoot(player, ids, box.Position)
	end)
end

-- The bound points of a catalog NPC route (anchors), else townsfolk waypoints.
local function routePoints(routeId: string): { Vector3 }
	local npcId = string.match(routeId, "^(.-)%.route%.")
	local npc = npcId and Catalog.Npcs[npcId]
	local points: { Vector3 } = {}
	for _, route in (npc and npc.routes or {}) :: { any } do
		if route.id == routeId then
			for _, anchor in route.points do
				local at = anchorAt(anchor)
				if at then
					table.insert(points, at)
				end
			end
		end
	end
	if #points >= 2 then
		return points
	end
	-- legacy layout: a stretch of the inherited townsfolk route network
	local all = waypoints()
	local out: { Vector3 } = {}
	local start = if #all > 0 then ModifierRules.hash(routeId) % #all + 1 else 1
	for i = 0, math.min(3, #all - 1) do
		table.insert(out, all[(start + i - 1) % #all + 1])
	end
	return out
end

local function heightenedWatch(def: Modifiers.Modifier, active: ModifierRules.Active, token: number)
	local cfg = Modifiers.Watch
	local tier = Regions.ById[active.region] and Regions.ById[active.region].tier or 1
	local constable = `ConstableT{math.clamp(tier, 1, 4)}`
	for _, routeId in (def.routes or {}) :: { string } do
		local points = routePoints(routeId)
		if #points < 2 then
			continue
		end
		for n = 1, cfg.PerRoute do
			task.spawn(function()
				local index, direction = math.min(n, #points), 1
				local model: Model? = nil
				local legStarted = os.clock()
				local missingSince: number? = nil
				while generation == token do
					local humanoid = model and model:FindFirstChildOfClass("Humanoid")
					if not model or not model.Parent or not humanoid or humanoid.Health <= 0 then
						missingSince = missingSince or os.clock()
						if model == nil or os.clock() - (missingSince :: number) >= cfg.RespawnSeconds then
							model = AIService:Spawn(constable, points[index], { lawful = true })
							if model then
								model:SetAttribute("ModifierPatrol", def.id)
							end
							missingSince = nil
							legStarted = os.clock()
						end
					else
						local root = model.PrimaryPart
						local arrived = root ~= nil and (root.Position - points[index]).Magnitude <= cfg.ArriveDistance
						if arrived or os.clock() - legStarted > cfg.LegSeconds then
							if index + direction > #points or index + direction < 1 then
								direction = -direction
							end
							index += direction
							legStarted = os.clock()
							AIService:SetPost(model, points[index])
						end
					end
					task.wait(1)
				end
				if model and model.Parent then
					model:Destroy()
				end
			end)
		end
	end
end

-- The EnemySpawn part of a catalog habitat enemy (authored), else a legacy
-- spawn of the same Config/Guards type.
local function habitatSpawn(enemyId: string, guardType: string): BasePart?
	local legacy: BasePart? = nil
	for _, part in CollectionService:GetTagged(MapTags.EnemySpawn) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			if part:GetAttribute("AuthoredEnemyId") == enemyId then
				return part
			elseif not legacy and part:GetAttribute("EnemyType") == guardType then
				legacy = part
			end
		end
	end
	return legacy
end

local function roamingInfestation(def: Modifiers.Modifier, _active: ModifierRules.Active, token: number)
	local cfg = Modifiers.Roaming
	for _, enemyId in (def.habitats or {}) :: { string } do
		local enemy = Catalog.Enemies[enemyId]
		local guardType = enemy and AuthoredWorld.enemyTypes[enemy.mechanic]
		local spawn = guardType and habitatSpawn(enemyId, guardType)
		if not spawn or not guardType then
			continue
		end
		local center = spawn.Position
		local authoredId = spawn:GetAttribute("AuthoredEnemyId")
		local model = AIService:Spawn(guardType, center + Vector3.new(6, 0, 6), {
			elite = true,
			authored = if typeof(authoredId) == "string" then authoredId else nil, -- OB-E-29 binding
		})
		if not model then
			continue
		end
		model:SetAttribute("ModifierElite", def.id)
		if typeof(authoredId) == "string" then
			model:SetAttribute("AuthoredEnemyId", authoredId) -- kill drops follow the habitat's pool
		end
		-- the window ended: remove a living elite at once (not at its next roam)
		table.insert(cleanups, function()
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if model.Parent and humanoid and humanoid.Health > 0 then
				model:Destroy()
			end
		end)
		task.spawn(function()
			while generation == token and model.Parent do
				task.wait(cfg.RoamEvery)
				local angle = rng:NextNumber(0, math.pi * 2)
				local distance = rng:NextNumber(10, cfg.RoamRadius)
				AIService:SetPost(model, center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance)
			end
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if model.Parent and humanoid and humanoid.Health > 0 then
				model:Destroy() -- the window ended: no elite outlives it
			end
		end)
	end
end

local function recoveryShift(def: Modifiers.Modifier, _active: ModifierRules.Active, token: number)
	local cfg = Modifiers.Recovery
	local district = def.district or ""
	local center = districtCenter(district)
	if not center then
		return
	end
	local marker = newPart("DamagedDistrict", center, Vector3.new(1, 1, 1), Color3.new(1, 1, 1))
	marker.Transparency = 1
	Build.sign(
		marker,
		Text.format("ExpeditionModifier.DamagedSign", { name = districtName(district) }),
		Color3.fromRGB(255, 200, 120),
		{ width = 300, height = 40, maxDistance = 260, alwaysOnTop = true }
	)
	for i = 1, cfg.Fixtures do
		local fixture = newPart(
			"DamagedFixture",
			ringPoint(center, i, cfg.Fixtures, 18),
			Vector3.new(3, 3, 3),
			Color3.fromRGB(110, 80, 60),
			Enum.Material.WoodPlanks
		)
		local prompt = Prompts.create(fixture, {
			actionText = Text.get("ExpeditionModifier.Prompt.Repair"),
			objectText = Text.get("ExpeditionModifier.Prompt.Fixture"),
			holdDuration = cfg.RepairHoldSeconds,
			maxDistance = 10,
		})
		Prompts.onTriggered(prompt, function(player: Player)
			if generation ~= token or not prompt.Enabled or not rewardable(player) then
				return
			end
			if (repairs[player.UserId] or 0) >= cfg.RepairsPerPlayer then
				Notify:FireClient(player, Text.get("ExpeditionModifier.RepairLimit"), "info")
				return
			end
			if RaidService:AddCarriedGold(player, cfg.RepairGold) then
				repairs[player.UserId] = (repairs[player.UserId] or 0) + 1
				prompt.Enabled = false
				fixture.Color = Color3.fromRGB(120, 200, 120)
				Notify:FireClient(player, Text.format("ExpeditionModifier.Repaired", { gold = cfg.RepairGold }), "good")
			end
		end)
	end
	resourceNodes(center, cfg.SalvageNodes, 30, Modifiers.Anomaly.NodeGold, token)
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local function stop()
	generation += 1
	for _, cleanup in cleanups do
		task.spawn(cleanup)
	end
	cleanups = {}
	if folder then
		folder:Destroy()
		folder = nil
	end
	local ended = current
	current = nil
	repairs = {}
	workspace:SetAttribute("ExpeditionModifier", nil)
	workspace:SetAttribute("ExpeditionModifierEndsAt", nil)
	if ended then
		notifyRunners(Text.format("ExpeditionModifier.Ended", { name = defOf(ended).name }), "info")
	end
end

local function start(active: ModifierRules.Active)
	generation += 1
	local token = generation
	current = active
	local def = defOf(active)
	local f = Instance.new("Folder")
	f.Name = "ExpeditionModifier"
	f:SetAttribute("ModifierId", def.id)
	f.Parent = workspace
	folder = f
	workspace:SetAttribute("ExpeditionModifier", def.id)
	workspace:SetAttribute("ExpeditionModifierEndsAt", os.time() + (active.endsAt - Clock.now()))
	notifyRunners(
		Text.format(
			"ExpeditionModifier.Started",
			{ name = def.name, condition = def.condition, minutes = minutesLeft(active) }
		),
		"info"
	)
	local effects: { [string]: (Modifiers.Modifier, ModifierRules.Active, number) -> () } = {
		AnomalyWatch = anomaly,
		HeightenedWatch = heightenedWatch,
		RoamingInfestation = roamingInfestation,
		RecoveryShift = recoveryShift,
	}
	local effect = effects[def.kind]
	local ok, err = pcall(function()
		effect(def, active, token)
	end)
	if not ok then
		warn(`[ExpeditionModifierService] {def.id}: {err}`)
	end
end

-- The modifier active on this server (nil = none).
function ExpeditionModifierService:GetActive(): ModifierRules.Active?
	return current
end

function ExpeditionModifierService:Init(registry)
	RaidService = registry.RaidService
	AIService = registry.AIService
	WorldService = registry.WorldService
	CombatService = registry.CombatService
	InventoryService = registry.InventoryService
	ReservedDropService = registry.ReservedDropService
	DataService = registry.DataService
end

function ExpeditionModifierService:Start()
	if not FeatureFlags.isEnabled("ExpeditionModifiers") then
		return
	end
	region = StableIds.region(PlaceInfo.mapId() or "Map1")
	-- announced on arrival as well as before entry
	DataService:OnLoaded(function(player: Player)
		task.delay(3, function()
			local active = current
			if active and player.Parent == Players then
				local def = defOf(active)
				Notify:FireClient(
					player,
					Text.format(
						"ExpeditionModifier.Arrival",
						{ name = def.name, condition = def.condition, minutes = minutesLeft(active) }
					),
					"info"
				)
			end
		end)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		repairs[player.UserId] = nil
	end)
	task.spawn(function()
		while true do
			local now = Clock.now()
			local list = if region then ModifierRules.activeList(region, now) else {}
			local want = list[1]
			local was = current
			if not want and was then
				stop()
			elseif want and (not was or was.id ~= want.id or was.window ~= want.window) then
				if was then
					stop()
				end
				start(want)
			end
			task.wait(1)
		end
	end)
end

return ExpeditionModifierService
