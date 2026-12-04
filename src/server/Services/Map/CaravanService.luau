--!strict
-- 0.47 Chapter E03: supply caravans (Config/Caravans047, rules in
-- Util/CaravanRules). Inert while the Caravans047 flag is off.
--   * Each caravan of this map's region leaves at its in-game schedule times
--     (Util/WorldClock: the same clock WorldService shows) as a visible
--     placeholder wagon with a driver, dwells at each district of its route
--     (beside the "<district>.route" anchor) and drives to the next along
--     the region's district roads (CaravanRules.network / legPath on
--     Util/RouteNetwork, 0.47 E OB-E-30a). Stops without an anchor in this
--     map are skipped; a leg the network does not connect is the documented
--     straight segment, warned and counted (CaravanService:PathStats()).
--   * While it dwells, anyone in an expedition (Ghost or Red; not the Watch)
--     may buy from its stock: one trip carries stockCap units, PerPlayerCap
--     per player, prices rolled by the server inside the bible bounds of the
--     item's vendor price. Buying spends banked gold and puts the item in
--     the bag as run loot (like the Veiled Exchange, but legal: no crime).
--   * Escort interface (events lane seam): OnDeparture(callback) tells the
--     events lane a trip left; OnEscortResult(eventId, success) reports the
--     escort event's outcome. A failed escort stops the wagon and turns its
--     unsold stock into a public fallback supply at the district it was at
--     or heading for, until the trip's scheduled end. Player goods are never
--     touched (purchases are already in their bags).
-- Nothing here is saved.
--   prompt on the wagon / supply -> CaravanStock(snapshot) to that player
--   RequestCaravanBuy(tripId: string, index: number)
-- Studio only: ServerStorage.DebugCaravan:Fire(caravanId, action?) with
-- action "start" (default: a trip departs now) or "fail" / "succeed" (the
-- escort result of its event).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Caravans = require(Shared.Config.Caravans047)
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local StableIds = require(Shared.Util.StableIds)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ItemRules = require(Shared.Util.ItemRules)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local Catalog = require(Util.AuthoredCatalog)
local CaravanRules = require(Util.CaravanRules)
local RouteNetwork = require(Util.RouteNetwork)
local MovementGuard = require(Util.MovementGuard)
local Prompts = require(Util.Prompts)
local RateLimit = require(Util.RateLimit)

local CaravanService = {}

local RaidService: any
local StateService: any
local DataService: any
local InventoryService: any

local Notify = Net.get("Notify")
local Snapshot = Net.get("CaravanStock")
local canBuy = RateLimit.new(0.4)

type Live = {
	trip: CaravanRules.Trip,
	caravan: Caravans.Caravan,
	districts: { string }, -- the reachable stops' districts
	stops: { Vector3 }, -- ground positions of the reachable stops
	legs: { { Vector3 } }, -- leg i: stop i -> road nodes -> stop i + 1 (OB-E-30a)
	model: Model?, -- the wagon (nil after a failure)
	supply: BasePart?, -- the fallback supply (after a failure)
	prompt: ProximityPrompt?,
}

local enabled = false
local region: string? = nil
local folder: Folder? = nil
local seed = Random.new():NextInteger(1, 2 ^ 30)
local live: { [string]: Live } = {} -- caravanId ->
local byTrip: { [string]: Live } = {} -- tripId ->
local lastDeparture: { [string]: number } = {} -- caravanId -> departure already run
local departureCallbacks: { (string, string, string) -> () } = {}
local roads: RouteNetwork.Graph? = nil -- this region's road network (built at the first departure)
local pathStats = { legs = 0, road = 0, straight = 0 } -- legs planned since start (OB-E-30a)

local WOOD = Color3.fromRGB(123, 92, 63)

local function now(): number
	return workspace:GetServerTimeNow()
end

local function notifyRunners(text: string, kind: string)
	for _, player in Players:GetPlayers() do
		if RaidService:IsInRun(player) then
			Notify:FireClient(player, text, kind)
		end
	end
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

---------------------------------------------------------------------------
-- Places and art
---------------------------------------------------------------------------

local function anchorAt(id: string): Vector3?
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and part:GetAttribute("Anchor") == id then
			return part.Position
		end
	end
	return nil
end

local function ground(at: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if folder then { folder } else {}
	local hit = workspace:Raycast(at + Vector3.new(0, 40, 0), Vector3.new(0, -120, 0), params)
	return if hit then hit.Position else at
end

-- The reachable stops of a caravan in this map (districts with a route anchor).
local function resolveStops(caravan: Caravans.Caravan): ({ string }, { Vector3 })
	local districts, stops = {}, {}
	for _, district in caravan.route do
		local anchor = anchorAt(district .. ".route")
		if anchor then
			table.insert(districts, district)
			table.insert(stops, ground(anchor + Vector3.new(Caravans.StopSideOffset, 0, 0)))
		end
	end
	return districts, stops
end

-- The legs of a trip along this region's roads (OB-E-30a).
local function planLegs(caravan: Caravans.Caravan, districts: { string }, stops: { Vector3 }): { { Vector3 } }
	if not roads then
		local def = Catalog.Regions[region or ""]
		roads = CaravanRules.network(if def then def.districts else {}, anchorAt)
	end
	local graph = roads :: RouteNetwork.Graph
	local legs: { { Vector3 } } = {}
	for i = 1, #stops - 1 do
		local points, nodes = CaravanRules.legPath(graph, districts[i], districts[i + 1], stops[i], stops[i + 1])
		pathStats.legs += 1
		if nodes then
			pathStats.road += 1
			for n = 2, #points - 1 do
				points[n] = ground(points[n])
			end
		else
			pathStats.straight += 1
			warn(
				`[CaravanService] {caravan.id}: no road from {districts[i]} to {districts[i + 1]}; straight segment (OB-E-30a fallback)`
			)
		end
		table.insert(legs, points)
	end
	return legs
end

local function sellPrompt(part: BasePart, entry: Live, objectText: string)
	local prompt = Prompts.create(part, {
		actionText = Text.get("Caravan.PromptBrowse"),
		objectText = objectText,
		maxDistance = 10,
		holdDuration = 0.3,
		keyCode = Enum.KeyCode.E,
	})
	Prompts.onTriggered(prompt, function(player)
		CaravanService:Open(player, entry.trip.id)
	end)
	entry.prompt = prompt
end

local function buildWagon(entry: Live): Model
	local model = Instance.new("Model")
	model.Name = "Caravan"
	model:SetAttribute("CaravanId", entry.caravan.id)
	model:SetAttribute("TripId", entry.trip.id) -- Studio tests read it (RequestCaravanBuy)
	local root = Build.part(model, "Wagon", Vector3.new(6, 3, 10), CFrame.new(0, 2.5, 0), WOOD, Enum.Material.Wood)
	Build.part(
		model,
		"Canopy",
		Vector3.new(6.4, 3, 8),
		CFrame.new(0, 5.5, 1),
		Color3.fromRGB(225, 215, 190),
		Enum.Material.Fabric
	)
	for _, offset in
		{
			Vector3.new(-3.2, 1.2, -3.5),
			Vector3.new(3.2, 1.2, -3.5),
			Vector3.new(-3.2, 1.2, 3.5),
			Vector3.new(3.2, 1.2, 3.5),
		}
	do
		local wheel = Build.part(
			model,
			"Wheel",
			Vector3.new(0.6, 2.4, 2.4),
			CFrame.new(offset) * CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(70, 52, 36),
			Enum.Material.Wood
		)
		wheel.Shape = Enum.PartType.Cylinder
	end
	-- the driver on the front bench (placeholder figure)
	Build.part(
		model,
		"Driver",
		Vector3.new(2, 2.6, 1.4),
		CFrame.new(0, 5.3, -4.2),
		Color3.fromRGB(80, 96, 140),
		Enum.Material.Fabric
	)
	local head = Build.part(
		model,
		"DriverHead",
		Vector3.new(1.4, 1.4, 1.4),
		CFrame.new(0, 7.3, -4.2),
		Color3.fromRGB(234, 196, 160)
	)
	head.Shape = Enum.PartType.Ball
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end
	model.PrimaryPart = root
	Build.sign(root, Text.format("Caravan.Sign", { name = entry.caravan.name }), Color3.fromRGB(255, 225, 150), {
		maxDistance = 120,
	})
	model.Parent = folder
	sellPrompt(root, entry, entry.caravan.name)
	return model
end

local function vendorPart(entry: Live): BasePart?
	if entry.supply then
		return entry.supply
	end
	return if entry.model then entry.model.PrimaryPart else nil
end

local function remove(entry: Live)
	if live[entry.caravan.id] == entry then
		live[entry.caravan.id] = nil
	end
	byTrip[entry.trip.id] = nil
	if entry.model then
		entry.model:Destroy()
	end
	if entry.supply then
		entry.supply:Destroy()
	end
end

---------------------------------------------------------------------------
-- Trips
---------------------------------------------------------------------------

local function depart(caravan: Caravans.Caravan, startsAt: number): boolean
	local districts, stops = resolveStops(caravan)
	if #stops == 0 then
		return false -- no stop of its route exists in this map
	end
	local old = live[caravan.id]
	if old then
		remove(old)
	end
	local entry: Live = {
		trip = CaravanRules.newTrip(caravan, startsAt, #stops, seed),
		caravan = caravan,
		districts = districts,
		stops = stops,
		legs = planLegs(caravan, districts, stops),
	}
	live[caravan.id] = entry
	byTrip[entry.trip.id] = entry
	entry.model = buildWagon(entry)
	notifyRunners(
		Text.format("Caravan.Departed", { name = caravan.name, district = districtName(districts[1]) }),
		"info"
	)
	for _, callback in departureCallbacks do
		task.spawn(callback, caravan.id, entry.trip.id, caravan.escortEvent)
	end
	return true
end

local function moveWagon(entry: Live, t: number)
	local model = entry.model
	if not model then
		return
	end
	local where = CaravanRules.position(entry.trip, t)
	local from = entry.stops[where.stop] or entry.stops[#entry.stops]
	local at, facing = from, from + Vector3.new(0, 0, -1)
	if where.phase == "Travel" and where.nextStop then
		-- along the road network leg (OB-E-30a)
		local leg = entry.legs[where.stop] or { from, entry.stops[where.nextStop] }
		local direction
		at, direction = CaravanRules.along(leg, where.alpha)
		if direction.Magnitude > 0.1 then
			facing = at + direction
		end
	elseif entry.stops[where.stop + 1] then
		facing = from + (entry.stops[where.stop + 1] - from)
	end
	local flatFacing = Vector3.new(facing.X, at.Y, facing.Z)
	local frame = if (flatFacing - at).Magnitude > 0.01 then CFrame.lookAt(at, flatFacing) else CFrame.new(at)
	model:PivotTo(frame + Vector3.new(0, 2.5, 0))
	if entry.prompt then
		entry.prompt.Enabled = CaravanRules.sellingStop(entry.trip, t) ~= nil
	end
end

local function update()
	local t = now()
	for _, caravan in Caravans.List do
		if caravan.region == region then
			local running = live[caravan.id]
			if running and t >= running.trip.endsAt then
				remove(running)
			end
			if not live[caravan.id] then
				local departure = CaravanRules.activeDeparture(caravan, t, #caravan.route)
				if departure and lastDeparture[caravan.id] ~= departure then
					lastDeparture[caravan.id] = departure
					depart(caravan, departure)
				end
			end
			local current = live[caravan.id]
			if current then
				moveWagon(current, t)
			end
		end
	end
end

-- The escort failed: the wagon leaves the road, its unsold stock waits as
-- a public supply at the district it was at or heading for.
local function fail(entry: Live, t: number)
	local stop = CaravanRules.fail(entry.trip, t)
	if not stop then
		return
	end
	if entry.model then
		entry.model:Destroy()
		entry.model = nil
	end
	entry.prompt = nil
	local at = entry.stops[stop] or entry.stops[#entry.stops]
	local crate = Build.part(
		folder :: Folder,
		"CaravanSupply",
		Vector3.new(4, 3, 4),
		CFrame.new(at + Vector3.new(0, 1.5, 0)),
		Color3.fromRGB(170, 130, 80),
		Enum.Material.WoodPlanks
	)
	crate.CanCollide = false
	crate:SetAttribute("CaravanId", entry.caravan.id)
	crate:SetAttribute("TripId", entry.trip.id)
	Build.sign(crate, Text.format("Caravan.SupplySign", { name = entry.caravan.name }), Color3.fromRGB(255, 225, 150), {
		maxDistance = 120,
	})
	entry.supply = crate
	sellPrompt(crate, entry, Text.get("Caravan.PublicSupply"))
	notifyRunners(
		Text.format(
			"Caravan.FallbackSupply",
			{ name = entry.caravan.name, district = districtName(entry.districts[stop] or "") }
		),
		"info"
	)
end

---------------------------------------------------------------------------
-- Buying
---------------------------------------------------------------------------

local function send(player: Player, entry: Live)
	local trip = entry.trip
	local rows = {}
	for i, offer in trip.offers do
		local template = (Items :: any)[offer.itemId]
		table.insert(rows, {
			index = i,
			name = if template then template.displayName else offer.itemId,
			price = offer.price,
		})
	end
	Snapshot:FireClient(player, {
		tripId = trip.id,
		name = entry.caravan.name,
		fallback = trip.failedAt ~= nil,
		selling = CaravanRules.sellingStop(trip, now()) ~= nil,
		left = trip.left,
		mine = trip.bought[player.UserId] or 0,
		perPlayer = Caravans.PerPlayerCap,
		offers = rows,
	})
end

-- May `player` trade with this trip right now (state step)?
local function canTrade(player: Player, entry: Live): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or not RaidService:IsInRun(player) then
		return false
	end
	if StateService:IsPolice(player) then
		Notify:FireClient(player, Text.get("Caravan.NotForTheWatch"), "info")
		return false
	end
	local part = vendorPart(entry)
	if not part or not MovementGuard.withinRange(player, part.Position, Caravans.Reach) then
		Notify:FireClient(player, Text.get("Caravan.TooFar"), "info")
		return false
	end
	return true
end

-- Opens a trip's stock for `player` (from its prompt).
function CaravanService:Open(player: Player, tripId: string)
	local entry = byTrip[tripId]
	if entry and canTrade(player, entry) then
		send(player, entry)
	end
end

local function onBuy(player: Player, tripId: unknown, index: unknown)
	-- types -> range -> rate limit -> state -> rules
	if typeof(tripId) ~= "string" or typeof(index) ~= "number" then
		return
	end
	if #tripId > 80 or index ~= index or index ~= math.floor(index) or index < 1 or index > 16 then
		return
	end
	if not canBuy(player) then
		return
	end
	local entry = byTrip[tripId]
	if not entry then
		Notify:FireClient(player, Text.get("Caravan.Gone"), "info")
		return
	end
	if not canTrade(player, entry) then
		return
	end
	local trip = entry.trip
	local reason = CaravanRules.checkBuy(trip, index, player.UserId, now())
	if reason then
		Notify:FireClient(player, Text.get(reason), "info")
		send(player, entry)
		return
	end
	local offer = trip.offers[index]
	CaravanRules.take(trip, player.UserId)
	if
		InventoryService:GetFreeBagSlots(player) < ItemRules.slotsOf({ id = offer.itemId })
		or not DataService:TrySpendGold(player, offer.price)
	then
		CaravanRules.release(trip, player.UserId)
		Notify:FireClient(player, Text.get("Caravan.CheckYourGoldAndBag"), "bad")
		send(player, entry)
		return
	end
	local item = InventoryService:CreateIntoBag(player, offer.itemId)
	if not item then
		DataService:AddGold(player, offer.price)
		CaravanRules.release(trip, player.UserId)
		Notify:FireClient(player, Text.get("Caravan.CheckYourGoldAndBag"), "bad")
		send(player, entry)
		return
	end
	local template = (Items :: any)[offer.itemId]
	Notify:FireClient(
		player,
		Text.format("Caravan.Bought", { item = template.displayName, price = offer.price }),
		"good"
	)
	send(player, entry)
end

---------------------------------------------------------------------------
-- Interface for the events lane (seam)
---------------------------------------------------------------------------

-- callback(caravanId, tripId, escortEventId) when a trip leaves.
function CaravanService:OnDeparture(callback: (string, string, string) -> ())
	table.insert(departureCallbacks, callback)
end

-- The escort event `eventId` (GDE.Event.<R>.Chain.n) ended: success keeps
-- the caravans on the road; failure turns each of its caravans' running
-- trips into a public fallback supply.
function CaravanService:OnEscortResult(eventId: string, success: boolean)
	if not enabled or success then
		return
	end
	local t = now()
	for _, entry in table.clone(live) do
		if entry.caravan.escortEvent == eventId then
			fail(entry, t)
		end
	end
end

-- The running trips (tests, Studio checks, EventLinkService047):
-- { { caravanId, tripId, phase, left, endsAt } }
function CaravanService:Active(): { { caravanId: string, tripId: string, phase: string, left: number, endsAt: number } }
	local out = {}
	local t = now()
	for id, entry in live do
		table.insert(out, {
			caravanId = id,
			tripId = entry.trip.id,
			phase = CaravanRules.position(entry.trip, t).phase,
			left = entry.trip.left,
			endsAt = entry.trip.endsAt,
		})
	end
	return out
end

-- Legs planned since start: { legs, road (along the network), straight
-- (no network path: the documented fallback) } (tests, Studio checks).
function CaravanService:PathStats(): { legs: number, road: number, straight: number }
	return table.clone(pathStats)
end

function CaravanService:Init(registry)
	RaidService = registry.RaidService
	StateService = registry.StateService
	DataService = registry.DataService
	InventoryService = registry.InventoryService
end

function CaravanService:Start()
	if not FeatureFlags.isEnabled("Caravans047") then
		return
	end
	enabled = true
	region = StableIds.region(PlaceInfo.mapId() or "Map1")
	local f = Instance.new("Folder")
	f.Name = "Caravans"
	f.Parent = workspace
	folder = f
	Net.get("RequestCaravanBuy").OnServerEvent:Connect(onBuy)
	if RunService:IsStudio() then
		local hook = Instance.new("BindableEvent")
		hook.Name = "DebugCaravan"
		hook.Event:Connect(function(caravanId: string, action: string?)
			local caravan = Caravans.ById[caravanId]
			if not caravan then
				warn(`[CaravanService] unknown caravan {caravanId}`)
				return
			end
			if action == "fail" or action == "succeed" then
				CaravanService:OnEscortResult(caravan.escortEvent, action == "succeed")
				return
			end
			local ok = caravan.region == region and depart(caravan, math.floor(now()))
			print(`[CaravanService] DebugCaravan {caravanId}: {if ok then "departed" else "no stop in this map"}`)
		end)
		hook.Parent = ServerStorage
	end
	task.spawn(function()
		while true do
			update()
			task.wait(0.2)
		end
	end)
end

return CaravanService
