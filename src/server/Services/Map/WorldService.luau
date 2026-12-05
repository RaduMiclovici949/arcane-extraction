--!strict
-- The living map (Update 0.3 WP4). Inert while the LivingWorld flag is off.
--   * World clock -> Lighting.ClockTime; Workspace attributes "WorldTime"
--     (HH:MM), "Weather" (cosmetic, never changes damage), "EclipseOpen",
--     "EclipseStartsAt" (F04 countdown).
--   * World events: Util/EventScheduler plans this server's events; only
--     events with a runtime run. "Gather" (Fairy Migration, legal): wisps
--     appear; each server-checked gather is an authorized action
--     (Util/Contribution); at the end the eligible set is frozen and each
--     eligible player in the server gets the reward once via ReceiptService
--     (key "event:<instanceId>"), as run gold (secured by extracting).
--     Cleanup never touches claimed items. Disconnected eligible players are
--     NOT paid yet (cross-server delivery is a follow-up; recorded).
-- Studio only: ServerStorage.DebugStartEvent:Fire(eventId) starts one now.
--
-- 0.47 E03 (WorldEvents047 flag, needs AuthoredWorld): the 40 district events
-- and 12 chains of Config/Events047 join THIS scheduler (district events in
-- the Minor track, chains in the Major track); at start time a planned event
-- that is not ready (Util/DistrictEvents047.ready: running, site busy, anomaly
-- weather absent, chain predecessors not both resolved on this server) is
-- replaced through EventScheduler.resolve. Util/DistrictEventField047 runs
-- them. Lifecycle signal for other lanes:
--   WorldService:OnEvent047(fn(eventId, instanceId, phase, state)) -> disconnect
--   state: "started" | "phase" | "success" | "failure" | "ended".
--   eventId = GDE.Event.* (district events, chains) or EVn.<region> (the 28
--   existing variants: "started" / "ended" only). instanceId = the instance
--   guid (receipt activity:<guid> for 0.47 events; the scheduler instance id
--   for existing variants). Listeners run in their own thread.
-- Studio only: DebugStartEvent:Fire(eventId, seconds?, force?) also takes a
-- GDE.Event id; force = true skips ready() (chain predecessors, anomaly).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Events = require(Shared.Config.Events)
local Text = require(Shared.Util.Text)
local World = require(Shared.Config.World)
local MapTags = require(Shared.Util.MapTags)
local StableIds = require(Shared.Util.StableIds)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local WorldClock = require(Shared.Util.WorldClock)
local EventScheduler = require(Shared.Util.EventScheduler)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Contribution = require(Util.Contribution)
local Prompts = require(Util.Prompts)
local Build = require(Util.Build)
local Catalog = require(Util.AuthoredCatalog)

local FieldEvents = require(Util.AuthoredFieldEvents)
local Events047 = require(Shared.Config.Events047)
local DistrictEvents = require(Shared.Util.DistrictEvents047)
local Field047 = require(Util.DistrictEventField047)
local field: any
local WorldService = {}

local RaidService: any
local ReceiptService: any
local AIService: any
local EncounterService: any
local CombatService: any
local Notify = Net.get("Notify")

local seed = math.random(1, 2 ^ 30)
local active: { [string]: { def: any, ledger: Contribution.Ledger, parts: { BasePart } } } = {}
local huntGoals: { [Contribution.Ledger]: number } = {} -- 0.46: hunt event goal (raiders spawned)
-- 0.47 B01: a scheduled local weather window (ExpeditionModifierService)
local weatherOverride: { id: string, endsAt: number }? = nil
-- 0.47 E03: district events and chains
local enabled047 = false
local scheduledDefs: { any } = {}
local currentWeather: string? = nil
local history047: DistrictEvents.History = {} -- per server: event id -> last outcome
local running047: { [string]: { eventId: string, sites: { string } } } = {} -- instance guid ->
local listeners047: { [number]: (string, string, number, string) -> () } = {}
local listenerCount = 0
local variantRuntime: { [string]: string } = {} -- scheduler instance id -> EVn.<region>

local function notifyAll(text: string, kind: string)
	for _, player in Players:GetPlayers() do
		Notify:FireClient(player, text, kind)
	end
end

-- Ground point near `center` (raycast down); nil if nothing below.
local function groundNear(center: Vector3, radius: number, rng: Random): Vector3?
	local angle = rng:NextNumber(0, math.pi * 2)
	local distance = rng:NextNumber(10, radius)
	local origin = center + Vector3.new(math.cos(angle) * distance, 200, math.sin(angle) * distance)
	local result = workspace:Raycast(origin, Vector3.new(0, -400, 0))
	return if result then result.Position + Vector3.new(0, 3, 0) else nil
end

-- 0.46 WP16 (IC.F03.4): replicate event progress for the event banner
-- (EventBannerController): workspace ActiveEventGoal / ActiveEventTotal and
-- each player's own EventContribution. nil ledger = clear.
local function publishProgress(ledger: Contribution.Ledger?, goal: number?)
	workspace:SetAttribute("ActiveEventGoal", if ledger then goal else nil)
	for _, player in Players:GetPlayers() do
		if ledger then
			local mine, total = Contribution.share(ledger, player.UserId)
			player:SetAttribute("EventContribution", mine)
			workspace:SetAttribute("ActiveEventTotal", total)
		else
			player:SetAttribute("EventContribution", nil)
		end
	end
	if not ledger then
		workspace:SetAttribute("ActiveEventTotal", nil)
	end
end

local function finish(instanceId: string)
	local entry = active[instanceId]
	if not entry then
		return
	end
	active[instanceId] = nil
	for _, part in entry.parts do
		part:Destroy()
	end
	Contribution.close(entry.ledger)
	local gold = entry.def.reward and entry.def.reward.gold or 0
	local key = Contribution.receiptKey(entry.ledger)
	for _, userId in Contribution.eligible(entry.ledger) do
		local player = Players:GetPlayerByUserId(userId)
		if player and gold > 0 then
			local outcome = ReceiptService:Claim(player, key, "Event", function()
				if not RaidService:AddCarriedGold(player, gold) then
					error("not in a run")
				end
			end)
			if outcome == "committed" then
				Notify:FireClient(
					player,
					Text.format("World.GoldForYourHelp", { displayName = entry.def.displayName, gold = gold }),
					"good"
				)
			end
		end
	end
	workspace:SetAttribute("ActiveEvent", nil)
	huntGoals[entry.ledger] = nil
	publishProgress(nil, nil)
	notifyAll(Text.format("World.HasEnded", { displayName = entry.def.displayName }), "info")
end

local function startGather(instanceId: string, def: any, endsAt: number, center: Vector3)
	local ledger = Contribution.new(instanceId)
	local entry = { def = def, ledger = ledger, parts = {} :: { BasePart } }
	active[instanceId] = entry
	local rng = Random.new(seed + #instanceId)
	for _ = 1, def.gather.count do
		local position = groundNear(center, def.gather.radius, rng)
		if position then
			local wisp = Build.part(
				workspace,
				"FairyWisp",
				Vector3.new(1.5, 1.5, 1.5),
				CFrame.new(position),
				Color3.fromRGB(170, 255, 200),
				Enum.Material.Neon
			)
			wisp.Shape = Enum.PartType.Ball
			wisp.CanCollide = false
			local prompt = Prompts.create(
				wisp,
				{ actionText = "Gather", objectText = "Fairy Wisp", holdDuration = 0.5, maxDistance = 10 }
			)
			Prompts.onTriggered(prompt, function(player: Player)
				if wisp.Parent == nil or not RaidService:IsInRun(player) then
					return
				end
				if Contribution.record(ledger, player.UserId) then
					wisp:Destroy() -- first valid gather wins
					publishProgress(ledger, def.gather.count)
				end
			end)
			table.insert(entry.parts, wisp)
		end
	end
	workspace:SetAttribute("ActiveEvent", def.id)
	publishProgress(ledger, def.gather.count)
	notifyAll(Text.format("World.HasBegunSomewhereIn", { displayName = def.displayName }), "info")
	task.delay(math.max(1, endsAt - os.time()), finish, instanceId)
end

-- "Hunt" (Goblin Invasion, legal): raiders spawn; each kill by a player in a
-- run is an authorized action; leftover raiders are removed at the end.
local huntTargets: { [Humanoid]: Contribution.Ledger } = {}

local function startHunt(instanceId: string, def: any, endsAt: number, center: Vector3)
	local ledger = Contribution.new(instanceId)
	local entry = { def = def, ledger = ledger, parts = {} :: { BasePart } }
	active[instanceId] = entry
	local rng = Random.new(seed + #instanceId)
	local spawned: { Model } = {}
	for _ = 1, def.hunt.count do
		local position = groundNear(center, def.hunt.radius, rng)
		local model = position and AIService:Spawn(def.hunt.enemy, position)
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		if model and humanoid then
			huntTargets[humanoid] = ledger
			table.insert(spawned, model)
		end
	end
	workspace:SetAttribute("ActiveEvent", def.id)
	huntGoals[ledger] = #spawned
	publishProgress(ledger, #spawned)
	notifyAll(Text.format("World.RaidersAreInThe", { displayName = def.displayName }), "info")
	task.delay(math.max(1, endsAt - os.time()), function()
		for _, model in spawned do
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if humanoid then
				huntTargets[humanoid] = nil
			end
			if model.Parent then
				model:Destroy()
			end
		end
		finish(instanceId)
	end)
end

local function authoredVariant(def: Events.EventDef, region: string): any?
	local number = tonumber(string.sub(def.code, 3))
	local event = number and Catalog.Events["EV" .. tostring(number)]
	for _, variant in (event and event.variants or {}) :: { any } do
		if variant.region == region then
			return variant
		end
	end
	return nil
end

local function variantCenter(variant: any): Vector3?
	local anchor = variant.district .. ".route"
	local center: Vector3? = nil
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and part:GetAttribute("Anchor") == anchor then
			if center then
				return nil
			end
			center = part.Position
		end
	end
	return center
end

local function emit047(eventId: string, instanceId: string, phase: number, state: string)
	for _, fn in listeners047 do
		task.spawn(fn, eventId, instanceId, phase, state)
	end
end

local function readyContext(): DistrictEvents.ReadyContext
	local running: { [string]: boolean } = {}
	local busy: { [string]: boolean } = {}
	for _, entry in running047 do
		running[entry.eventId] = true
		for _, site in entry.sites do
			busy[site] = true
		end
	end
	return { history = history047, running = running, busySites = busy, weather = currentWeather }
end

local hooks047: Field047.Hooks = {
	emit = emit047,
	finished = function(def: Events047.Def, outcome: string, instanceId: string)
		DistrictEvents.recordOutcome(history047, def.id, outcome, os.time())
		-- its sites are free for the next event (a chain) once it concluded;
		-- the event itself stays "running" until its aftermath ended
		local entry = running047[instanceId]
		if entry then
			entry.sites = {}
		end
	end,
	release = function(instanceId: string)
		running047[instanceId] = nil
	end,
	-- 0.47 E seams (OB-E-10): read before start047 consumes the outcomes
	origins = function(def: Events047.Def): { string }?
		return DistrictEvents.origins(def, history047)
	end,
}

-- Starts a district event or chain now (force skips ready()).
local function start047(def: Events047.Def, endsAt: number, force: boolean?): string?
	if not field or not (force or DistrictEvents.ready(def, readyContext())) then
		return nil
	end
	local guid = Field047.start(def, endsAt, field, hooks047)
	if guid then
		running047[guid] = { eventId = def.id, sites = DistrictEvents.sitesOf(def) }
		if def.chain then
			DistrictEvents.consume(history047, def)
		end
	end
	return guid
end

local function start(planned: EventScheduler.Instance)
	local instance: EventScheduler.Instance? = planned
	if enabled047 then
		instance = EventScheduler.resolve(planned, scheduledDefs, function(candidate: any): boolean
			local def047 = Events047.ById[candidate.id]
			return def047 == nil or (DistrictEvents.ready(def047, readyContext()))
		end, Random.new(seed + math.floor(planned.startsAt)))
	end
	if not instance then
		return
	end
	local def047 = Events047.ById[instance.eventId]
	if def047 then
		start047(def047, instance.endsAt)
		return
	end
	local def = Events.ById[instance.eventId]
	if not def or active[instance.id] then
		return
	end
	local region = StableIds.region(PlaceInfo.mapId() or "Map1")
	local center = Vector3.zero
	if FeatureFlags.isEnabled("AuthoredWorld") then
		local variant = region and authoredVariant(def, region)
		local location = variant and variantCenter(variant)
		if not location then
			return
		end
		if field and variant then
			local authored = Catalog.Events["EV" .. tostring(tonumber(string.sub(def.code, 3)))]
			-- 0.47 E03: the normalized runtime id EVn.<region> on the lifecycle signal
			local runtimeId = DistrictEvents.runtimeId(`{authored.id}:{variant.region}`)
			if enabled047 and runtimeId and not variantRuntime[instance.id] then
				variantRuntime[instance.id] = runtimeId
				emit047(runtimeId, instance.id, 1, "started")
			end
			FieldEvents.start(authored, variant, instance, location, field)
			return
		end
		center = location
	end
	if def.runtime == "Gather" then
		startGather(instance.id, def, instance.endsAt, center)
	elseif def.runtime == "Hunt" then
		startHunt(instance.id, def, instance.endsAt, center)
	elseif def.runtime == "Boss" and EncounterService then
		-- the region's variant; nothing spawns while its arena is unbound
		for _, encounterId in def.variants or {} :: { string } do
			if
				region
				and string.sub(encounterId, -2) == "." .. region
				and EncounterService:StartAtArena(encounterId)
			then
				notifyAll(Text.format("World.HasBegun", { displayName = def.displayName }), "info")
				break
			end
		end
	end
end

-- 0.47 B01: show weather `id` (a Config/World Weather id) until `endsAt`
-- (os.time); nil clears it. Visibility only, like every weather.
function WorldService:SetWeatherOverride(id: string?, endsAt: number?)
	local known = false
	for _, weather in World.Weather do
		known = known or weather.id == id
	end
	weatherOverride = if id and known and endsAt then { id = id, endsAt = endsAt } else nil
end

-- 0.47 E seams (EventLinkService047): start district event / chain `eventId`
-- now if it is ready (the same ready() rule as the scheduler: chains need
-- their resolved predecessors). endsAt = os.time (nil = its bible duration).
-- Returns the instance guid, nil when not started.
function WorldService:StartEvent047(eventId: string, endsAt: number?): string?
	local def = if enabled047 then Events047.ById[eventId] else nil
	if not def then
		return nil
	end
	return start047(def, endsAt or (os.time() + def.seconds))
end

-- 0.47 E03: lifecycle of district events, chains and the existing variants
-- (see the header). Returns a function that disconnects `fn`.
function WorldService:OnEvent047(
	fn: (eventId: string, instanceId: string, phase: number, state: string) -> ()
): () -> ()
	listenerCount += 1
	local key = listenerCount
	listeners047[key] = fn
	return function()
		listeners047[key] = nil
	end
end

function WorldService:Init(registry)
	if FeatureFlags.isEnabled("AuthoredWorld") then
		field = {
			raid = registry.RaidService,
			awards = registry.ActivityAwardService,
			state = registry.StateService,
			inventory = registry.InventoryService,
			extraction = registry.ExtractionService,
			ai = registry.AIService,
			combat = registry.CombatService,
			encounter = registry.EncounterService,
			merchant = registry.MerchantService,
			data = registry.DataService,
			receipts = registry.ReceiptService,
			quests = registry.QuestService,
			announce = notifyAll,
			notify = Notify,
		}
	end
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
	AIService = registry.AIService
	EncounterService = registry.EncounterService
	CombatService = registry.CombatService
end

-- 0.49 CH05 F16: the readability floor (Config/World.Readability): shadow
-- and interiors never go near-black at night, with or without LivingWorld.
function WorldService.applyReadableLight(lighting: any)
	local floor = World.Readability
	lighting.Ambient = floor.Ambient
	lighting.OutdoorAmbient = floor.OutdoorAmbient
end

-- Hollowmere production H01: the region's base light (Config/World.RegionLight),
-- under the weather look. Never touches Ambient / OutdoorAmbient (Readability).
local regionAir: Color3? = nil
function WorldService.applyRegionLight(lighting: any, regionId: string?)
	local look = regionId and (World.RegionLight :: any)[regionId]
	if not look then
		return
	end
	lighting.ColorShift_Top = look.sunTint
	local grade = lighting:FindFirstChild("RegionGrade") or Instance.new("ColorCorrectionEffect")
	grade.Name = "RegionGrade"
	grade.Brightness = look.grade.brightness
	grade.Contrast = look.grade.contrast
	grade.Saturation = look.grade.saturation
	grade.TintColor = look.grade.tint
	grade.Parent = lighting
	local rays = lighting:FindFirstChildOfClass("SunRaysEffect") or Instance.new("SunRaysEffect")
	rays.Intensity = look.sunRays.intensity
	rays.Spread = look.sunRays.spread
	rays.Parent = lighting
	local air = lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	air.Decay = look.decay
	air.Parent = lighting
	regionAir = look.airTint
end

function WorldService:Start()
	WorldService.applyReadableLight(Lighting)
	WorldService.applyRegionLight(Lighting, StableIds.region(PlaceInfo.mapId() or "Map1"))
	if not FeatureFlags.isEnabled("LivingWorld") then
		return
	end
	enabled047 = field ~= nil and FeatureFlags.isEnabled("WorldEvents047")
	if enabled047 then
		field.onClosed = function(instanceId: string)
			local runtimeId = variantRuntime[instanceId]
			if runtimeId then
				variantRuntime[instanceId] = nil
				emit047(runtimeId, instanceId, 1, "ended")
			end
		end
		game:BindToClose(function()
			Field047.closeAll() -- stop, settle only committed contributions
		end)
	end
	CombatService:OnKilled(function(humanoid: Humanoid, killer: Player?)
		if field then
			FieldEvents.killed(humanoid, killer)
		end
		if enabled047 then
			Field047.killed(humanoid, killer)
		end
		local ledger = huntTargets[humanoid]
		if ledger and killer and RaidService:IsInRun(killer) then
			huntTargets[humanoid] = nil
			if Contribution.record(ledger, killer.UserId) then
				publishProgress(ledger, huntGoals[ledger])
			end
		end
	end)
	if RunService:IsStudio() then
		local debugStart = Instance.new("BindableEvent")
		debugStart.Name = "DebugStartEvent"
		local counter = 0
		debugStart.Event:Connect(function(eventId: string, seconds: number?, force: boolean?)
			counter += 1
			local now = os.time()
			local def047 = if enabled047 then Events047.ById[eventId] else nil
			if def047 then
				start047(def047, now + (seconds or def047.seconds), force)
				return
			end
			start({
				id = `{eventId}:debug:{counter}`,
				eventId = eventId,
				size = "Minor",
				startsAt = now,
				endsAt = now + (seconds or 60),
			})
		end)
		debugStart.Parent = ServerStorage
	end
	local defs: { any } = Events.List :: any
	scheduledDefs = defs
	if field then
		defs = {}
		local region = StableIds.region(PlaceInfo.mapId() or "Map1")
		for _, definition in Events.List do
			local variant = region and authoredVariant(definition, region)
			if variant and (not variant.encounter or FeatureFlags.isEnabled("Encounters")) then
				local candidate = table.clone(definition)
				candidate.enabled = true
				table.insert(defs, candidate)
			end
		end
		if enabled047 and region then
			for _, def047 in DistrictEvents.schedulerDefs(region) do
				table.insert(defs, def047)
			end
		end
		scheduledDefs = defs
	end
	local planEnd = os.time() + 12 * 3600
	local plan = EventScheduler.plan(seed, os.time(), 12 * 3600, defs)
	-- 0.46 M10.2: weather changes visibility (Config/World WeatherLook), never damage
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Parent = Lighting
	local shownWeather: string? = nil
	local function showWeather(id: string)
		local look = (World.WeatherLook :: any)[id]
		if look and shownWeather ~= id then
			shownWeather = id
			atmosphere.Density = look.density
			atmosphere.Haze = look.haze
			local air = regionAir
			atmosphere.Color = if air
				then Color3.new(look.tint.R * air.R, look.tint.G * air.G, look.tint.B * air.B)
				else look.tint
			Lighting.Brightness = look.brightness
		end
	end
	task.spawn(function()
		local nextIndex = 1
		while true do
			local now = os.time()
			Lighting.ClockTime = WorldClock.hour(now)
			workspace:SetAttribute("WorldTime", WorldClock.hhmm(now))
			local override = weatherOverride
			local weather = if override and now < override.endsAt then override.id else WorldClock.weather(now, seed)
			workspace:SetAttribute("Weather", weather)
			currentWeather = weather
			showWeather(weather)
			local eclipse = WorldClock.eclipse(now)
			workspace:SetAttribute("EclipseOpen", eclipse.open)
			workspace:SetAttribute("EclipseStartsAt", eclipse.startsAt)
			if now >= planEnd then
				planEnd = now + 12 * 3600
				plan = EventScheduler.plan(seed + math.floor(now / 3600), now, 12 * 3600, defs)
				nextIndex = 1
			end
			while plan[nextIndex] and plan[nextIndex].startsAt <= now do
				start(plan[nextIndex])
				nextIndex += 1
			end
			task.wait(1)
		end
	end)
end

return WorldService
