--!strict
-- 0.47 E03 caravans: pure rules (no engine calls), unit-tested in
-- tests/Caravans047.spec.luau. CaravanService owns the live trips.
--   * Schedule: an "HH:MM" departure is the real moment Util/WorldClock shows
--     that hour (inverse of WorldClock.hour); one departure per schedule
--     entry per in-game day.
--   * A trip: dwell at stop 1, travel, dwell at stop 2, ... dwell at the last
--     stop, then it is over (Config/Caravans047 DwellSeconds / LegSeconds).
--   * Stock: the bible ids that have a runtime template; the rest are seams.
--     One trip carries stockCap units shared by its offers; PerPlayerCap per
--     player per trip.
--   * Prices: the item's vendor price (lowest existing shop offer, else the
--     derived material price) x a server roll inside priceBounds, clamped.
--   * Failure: the trip ends on the road; its unsold stock becomes a public
--     fallback supply at the district it was heading for. Purchases already
--     made are never touched.
--   * Roads (0.47 E OB-E-30a): a wagon drives the region's district road
--     network (Util/RouteNetwork: nodes = the "<district>.route" anchors,
--     edges = the catalog district neighbours, the roads AuthoredWorld
--     builds) between stops: stop -> route nodes -> next stop. A leg whose
--     districts the network does not connect is the documented straight
--     segment (legPath returns no nodes; CaravanService counts it).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Caravans = require(Shared.Config.Caravans047)
local Items = require(Shared.Config.Items)
local Shops = require(Shared.Config.Shops)
local Crafting = require(Shared.Config.Crafting)
local World = require(Shared.Config.World)
local RouteNetwork = require(script.Parent.RouteNetwork)

local CaravanRules = {}

export type Offer = { itemId: string, price: number }
export type Trip = {
	id: string,
	caravanId: string,
	startsAt: number,
	endsAt: number,
	stops: number,
	offers: { Offer },
	left: number, -- units still on the wagon
	bought: { [number]: number }, -- userId -> units bought this trip
	failedAt: number?, -- when the escort failed (nil = on the road / done)
	fallbackStop: number?, -- stop index of the public fallback supply
}
export type Position = {
	phase: string, -- "Dwell" | "Travel" | "Done" | "Failed"
	stop: number, -- dwelling at / leaving this stop
	nextStop: number?, -- while travelling
	alpha: number, -- 0..1 along the leg while travelling
}

---------------------------------------------------------------------------
-- Schedule (in-game clock)
---------------------------------------------------------------------------

local CYCLE = (World.DayMinutes + World.NightMinutes) * 60

function CaravanRules.cycleSeconds(): number
	return CYCLE
end

-- "HH:MM" -> hour (8.5 for "08:30"); nil when malformed.
function CaravanRules.parseHHMM(text: string): number?
	local h, m = string.match(text, "^(%d%d):(%d%d)$")
	local hour, minute = tonumber(h), tonumber(m)
	if not hour or not minute or hour > 23 or minute > 59 then
		return nil
	end
	return hour + minute / 60
end

-- Seconds into the world-clock cycle at which WorldClock.hour shows `hour`
-- (time 0 = 06:00; day 06-18 lasts DayMinutes, night 18-06 NightMinutes).
function CaravanRules.secondsOfHour(hour: number): number
	local day = World.DayMinutes * 60
	local night = World.NightMinutes * 60
	if hour >= 6 and hour < 18 then
		return (hour - 6) / 12 * day
	end
	return day + ((hour - 18) % 24) / 12 * night
end

-- Real seconds one trip of `stops` stops takes.
function CaravanRules.tripSeconds(stops: number): number
	return stops * Caravans.DwellSeconds + math.max(0, stops - 1) * Caravans.LegSeconds
end

-- Every departure (os.time) of `caravan` in the cycle of `now` and the one
-- before, sorted.
function CaravanRules.departures(caravan: Caravans.Caravan, now: number): { number }
	local base = math.floor(now / CYCLE) * CYCLE
	local out: { number } = {}
	for _, cycleStart in { base - CYCLE, base } do
		for _, text in caravan.schedule do
			local hour = CaravanRules.parseHHMM(text)
			if hour then
				table.insert(out, cycleStart + math.floor(CaravanRules.secondsOfHour(hour)))
			end
		end
	end
	table.sort(out)
	return out
end

-- The departure of the trip running at `now` (nil = no trip on the road).
function CaravanRules.activeDeparture(caravan: Caravans.Caravan, now: number, stops: number): number?
	local length = CaravanRules.tripSeconds(stops)
	local found: number? = nil
	for _, at in CaravanRules.departures(caravan, now) do
		if now >= at and now < at + length then
			found = at
		end
	end
	return found
end

-- The next departure strictly after `now`.
function CaravanRules.nextDeparture(caravan: Caravans.Caravan, now: number): number
	local best = math.huge
	for _, at in CaravanRules.departures(caravan, now + CYCLE) do
		if at > now and at < best then
			best = at
		end
	end
	return best
end

-- Where a trip is at `now`.
function CaravanRules.position(trip: Trip, now: number): Position
	if trip.failedAt then
		return { phase = "Failed", stop = trip.fallbackStop or 1, alpha = 0 }
	end
	local elapsed = now - trip.startsAt
	if elapsed < 0 then
		return { phase = "Dwell", stop = 1, alpha = 0 }
	end
	local step = Caravans.DwellSeconds + Caravans.LegSeconds
	local index = math.floor(elapsed / step) + 1
	if index > trip.stops or now >= trip.endsAt then
		return { phase = "Done", stop = trip.stops, alpha = 1 }
	end
	local into = elapsed - (index - 1) * step
	if into < Caravans.DwellSeconds then
		return { phase = "Dwell", stop = index, alpha = 0 }
	end
	if index >= trip.stops then
		return { phase = "Done", stop = trip.stops, alpha = 1 }
	end
	return {
		phase = "Travel",
		stop = index,
		nextStop = index + 1,
		alpha = math.clamp((into - Caravans.DwellSeconds) / Caravans.LegSeconds, 0, 1),
	}
end

---------------------------------------------------------------------------
-- Stock and prices
---------------------------------------------------------------------------

-- The stock ids a caravan really sells, and the ids that are seams (no
-- runtime template, or a template shops may not sell).
function CaravanRules.offers(caravan: Caravans.Caravan): ({ string }, { string })
	local sold, seams = {}, {}
	for _, id in caravan.stock do
		local template = (Items :: any)[id]
		if template and template.kind ~= "Valuable" then
			table.insert(sold, id)
		else
			table.insert(seams, id)
		end
	end
	return sold, seams
end

-- The item's existing vendor price: its lowest shop offer (any shop list),
-- else the derived material price; second value = which basis.
function CaravanRules.vendorPrice(itemId: string): (number, string)
	local best = math.huge
	local function scan(list: { any })
		for _, offer in list do
			if offer.templateId == itemId and offer.price < best then
				best = offer.price
			end
		end
	end
	scan(Shops.Tavern)
	scan(Shops.Home)
	scan(Shops.Vendor047.Tavern)
	scan(Shops.Vendor047.Home)
	if best < math.huge then
		return best, "shop"
	end
	local template = (Items :: any)[itemId]
	local tier = if template and typeof(template.tier) == "number" then template.tier else 1
	return math.max(1, math.floor(Crafting.goldPerMaterial * Caravans.DerivedPricePerTier * tier + 0.5)), "derived"
end

-- The inclusive whole-gold price range a vendor price allows.
function CaravanRules.priceRange(base: number, bounds: { number }): (number, number)
	local low = math.max(1, math.ceil(base * bounds[1] - 1e-9))
	local high = math.max(low, math.floor(base * bounds[2] + 1e-9))
	return low, high
end

-- A rolled price (roll in [0, 1)), clamped into priceRange.
function CaravanRules.price(base: number, bounds: { number }, roll: number): number
	local low, high = CaravanRules.priceRange(base, bounds)
	local raw = math.floor(base * (bounds[1] + (bounds[2] - bounds[1]) * roll) + 0.5)
	return math.clamp(raw, low, high)
end

local function hash(text: string): number
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + string.byte(text, i)) % 2147483647
	end
	return h
end

-- A fresh trip departing at `startsAt` with `stops` reachable stops.
function CaravanRules.newTrip(caravan: Caravans.Caravan, startsAt: number, stops: number, seed: number): Trip
	local id = `{caravan.id}@{startsAt}`
	local rng = Random.new((seed + hash(id)) % 2147483647)
	local offers: { Offer } = {}
	for _, itemId in (CaravanRules.offers(caravan)) do
		local base = CaravanRules.vendorPrice(itemId)
		table.insert(
			offers,
			{ itemId = itemId, price = CaravanRules.price(base, caravan.priceBounds, rng:NextNumber()) }
		)
	end
	return {
		id = id,
		caravanId = caravan.id,
		startsAt = startsAt,
		endsAt = startsAt + CaravanRules.tripSeconds(stops),
		stops = stops,
		offers = offers,
		left = if #offers > 0 then caravan.stockCap else 0,
		bought = {},
	}
end

---------------------------------------------------------------------------
-- Selling, failure
---------------------------------------------------------------------------

-- Is the trip selling at `now`, and at which stop (the wagon while it
-- dwells; the fallback supply after a failure until the trip's end).
function CaravanRules.sellingStop(trip: Trip, now: number): number?
	if now >= trip.endsAt then
		return nil
	end
	local where = CaravanRules.position(trip, now)
	if where.phase == "Dwell" or where.phase == "Failed" then
		return where.stop
	end
	return nil
end

-- The rule step of a purchase (after types / range / rate / state):
-- nil = allowed, else a Config/Strings key.
function CaravanRules.checkBuy(trip: Trip, index: number, userId: number, now: number): string?
	if not CaravanRules.sellingStop(trip, now) then
		return "Caravan.NotSelling"
	end
	if not trip.offers[index] then
		return "Caravan.NoSuchOffer"
	end
	if trip.left <= 0 then
		return "Caravan.SoldOut"
	end
	if (trip.bought[userId] or 0) >= Caravans.PerPlayerCap then
		return "Caravan.YourShareIsBought"
	end
	return nil
end

-- Reserves one unit (call after checkBuy); undo with release.
function CaravanRules.take(trip: Trip, userId: number)
	trip.left -= 1
	trip.bought[userId] = (trip.bought[userId] or 0) + 1
end

function CaravanRules.release(trip: Trip, userId: number)
	trip.left += 1
	trip.bought[userId] = math.max(0, (trip.bought[userId] or 1) - 1)
end

-- The escort failed at `now`: the wagon stops, unsold stock becomes a
-- public fallback supply at the district it was dwelling at or heading for.
-- Only the trip's own stock changes; nothing a player owns is touched.
-- Returns the fallback stop (nil when the trip had already ended).
function CaravanRules.fail(trip: Trip, now: number): number?
	if trip.failedAt or now >= trip.endsAt then
		return nil
	end
	local where = CaravanRules.position(trip, now)
	trip.fallbackStop = if where.phase == "Travel" then where.nextStop else where.stop
	trip.failedAt = now
	return trip.fallbackStop
end

---------------------------------------------------------------------------
-- Roads (0.47 E OB-E-30a)
---------------------------------------------------------------------------

export type District = { id: string, neighbors: { string } }

-- The road network of a region: one node per district whose route anchor
-- exists here (node id = district id), one edge per neighbour pair.
function CaravanRules.network(districts: { District }, anchorOf: (string) -> Vector3?): RouteNetwork.Graph
	local positions: { [string]: Vector3 } = {}
	for _, district in districts do
		positions[district.id] = anchorOf(district.id .. ".route") :: any
	end
	local routes: { { string } } = {}
	for _, district in districts do
		for _, neighbor in district.neighbors do
			if district.id < neighbor then
				table.insert(routes, { district.id, neighbor })
			end
		end
	end
	return RouteNetwork.fromRoutes(routes, positions)
end

-- One leg's polyline: the stop beside `fromDistrict`, the road nodes of the
-- network path, the stop beside `toDistrict`. nodes = nil: no network path
-- (the straight segment, counted by the caller).
function CaravanRules.legPath(
	graph: RouteNetwork.Graph,
	fromDistrict: string,
	toDistrict: string,
	fromStop: Vector3,
	toStop: Vector3
): ({ Vector3 }, { string }?)
	local nodes = RouteNetwork.path(graph, fromDistrict, toDistrict)
	if not nodes then
		return { fromStop, toStop }, nil
	end
	local points = { fromStop }
	for _, id in nodes do
		table.insert(points, graph.nodes[id])
	end
	table.insert(points, toStop)
	return points, nodes
end

-- The point `alpha` (0..1) of the way along a polyline by length, and the
-- unit direction of travel there (zero when the line has no length).
function CaravanRules.along(points: { Vector3 }, alpha: number): (Vector3, Vector3)
	local total = 0
	for i = 2, #points do
		total += (points[i] - points[i - 1]).Magnitude
	end
	if #points == 0 then
		return Vector3.zero, Vector3.zero
	end
	if total <= 1e-6 then
		return points[1], Vector3.zero
	end
	local want = math.clamp(alpha, 0, 1) * total
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		local length = (b - a).Magnitude
		if length > 1e-6 and (want <= length or i == #points) then
			return a:Lerp(b, math.clamp(want / length, 0, 1)), (b - a).Unit
		end
		want -= length
	end
	return points[#points], Vector3.zero
end

return CaravanRules
