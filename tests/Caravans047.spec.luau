--!strict
-- 0.47 Chapter E03 caravans and natural hazards: config bound to the real
-- catalog / items / shops, schedule math against Util/WorldClock, stock cap,
-- price clamp, purchase validation, escort failure fallback; hazard pulses,
-- tick and exposure cap, never on Ghosts, never near exits / spawns, every
-- contract valid.

local fs = require("@lune/fs")
local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Caravans = Runtime.require(Shared .. "Config/Caravans047")
	local Hazards = Runtime.require(Shared .. "Config/NaturalHazards047")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local WorldClock = Runtime.require(Shared .. "Util/WorldClock")
	local CaravanRules = Runtime.require("ServerScriptService/Server/Util/CaravanRules")
	local HazardRules = Runtime.require("ServerScriptService/Server/Util/HazardRules")
	local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
	local World = Runtime.loadFresh(
		"ServerScriptService/Server/Util/AuthoredWorld",
		Services.engine(Runtime, {
			CollectionService = {
				GetTagged = function()
					return {}
				end,
				AddTag = function() end,
			},
		})
	)
	local V = Runtime.Vector3.new

	local function districtExists(id: string): boolean
		local region = Catalog.Regions[string.sub(id, 1, 1)]
		for _, district in (region and region.districts or {}) :: { any } do
			if district.id == id then
				return true
			end
		end
		return false
	end

	local caravan = Caravans.ById["GDE.Caravan.H.1"]

	describe("0.47 E03 | caravan config bound to the catalog", function()
		it("8 caravans, 2 per region, flags off by default and in the Gameplay profile", function()
			expect(#Caravans.List).toBe(8)
			local perRegion: { [string]: number } = {}
			for _, def in Caravans.List do
				perRegion[def.region] = (perRegion[def.region] or 0) + 1
			end
			for _, id in { "H", "S", "M", "A" } do
				expect(perRegion[id]).toBe(2)
			end
			expect(Features.Flags.Caravans047.default).toBe(false)
			expect(Features.Flags.NaturalHazards047.default).toBe(false)
			expect(Features.Profiles.Gameplay.Caravans047).toBe(true)
			expect(Features.Profiles.Gameplay.NaturalHazards047).toBe(true)
		end)

		it("every route stop is a catalog district of the caravan's region with a route anchor", function()
			local problems = {}
			for _, def in Caravans.List do
				expect(#def.route).toBe(5)
				for _, district in def.route do
					if string.sub(district, 1, 1) ~= def.region or not districtExists(district) then
						table.insert(problems, `{def.id}: {district}`)
					end
					if World.anchorPosition(district .. ".route") == nil then
						table.insert(problems, `{def.id}: {district}.route has no layout position`)
					end
				end
				expect(string.match(def.escortEvent, "^GDE%.Event%.%a%.Chain%.%d+$") ~= nil).toBe(true)
				expect(string.sub(def.escortEvent, 11, 11)).toBe(def.region)
			end
			expect(table.concat(problems, "\n")).toBe("")
		end)

		it("stock: real templates only (never a Valuable); missing ids are the recorded seams", function()
			local seams = {}
			for _, def in Caravans.List do
				local sold, missing = CaravanRules.offers(def)
				expect(#sold >= 1).toBe(true)
				for _, id in sold do
					expect(Items[id] ~= nil).toBe(true)
					expect(Items[id].kind ~= "Valuable").toBe(true)
				end
				for _, id in missing do
					table.insert(seams, id)
				end
			end
			table.sort(seams)
			expect(table.concat(seams, ",")).toBe(
				"GDE.Material.0058,GDE.Material.0060,GDE.Material.0061,GDE.Material.0078,GDE.Material.0120,"
					.. "GDE.Material.0138,GDE.Material.0139,GDE.Material.0140,GDE.Material.0141"
			)
		end)
	end)

	describe("0.47 E03 | caravan schedule follows the world clock", function()
		it("HH:MM parsing and the inverse of WorldClock.hour", function()
			expect(CaravanRules.parseHHMM("08:00")).toBe(8)
			expect(CaravanRules.parseHHMM("16:30")).toBe(16.5)
			expect(CaravanRules.parseHHMM("24:00")).toBeNil()
			expect(CaravanRules.parseHHMM("8:00")).toBeNil()
			for _, hour in { 0, 3, 6, 8, 12, 16, 17.5, 18, 21, 23.5 } do
				local at = CaravanRules.secondsOfHour(hour)
				expect(WorldClock.hour(at)).toBeNear(hour, 1e-6)
			end
		end)

		it("each departure is the moment the world clock shows its time, every in-game day", function()
			for _, base in { 0, 1765000000, 1765001234 } do
				local list = CaravanRules.departures(caravan, base)
				expect(#list).toBe(4) -- two schedule entries x (previous + current cycle)
				for _, at in list do
					local shown = WorldClock.hhmm(at)
					expect(shown == "08:00" or shown == "15:59" or shown == "16:00").toBe(true)
					expect(math.abs(WorldClock.hour(at) - 8) < 0.01 or math.abs(WorldClock.hour(at) - 16) < 0.01).toBe(
						true
					)
				end
			end
		end)

		it("a trip fits between departures and is active only while it runs", function()
			local length = CaravanRules.tripSeconds(5)
			expect(length).toBe(5 * Caravans.DwellSeconds + 4 * Caravans.LegSeconds)
			local departures = CaravanRules.departures(caravan, 1765000000)
			for i = 2, #departures do
				expect(departures[i] - departures[i - 1] > length).toBe(true)
			end
			local at = departures[3]
			expect(CaravanRules.activeDeparture(caravan, at, 5)).toBe(at)
			expect(CaravanRules.activeDeparture(caravan, at + length - 1, 5)).toBe(at)
			expect(CaravanRules.activeDeparture(caravan, at + length, 5)).toBeNil()
			expect(CaravanRules.activeDeparture(caravan, at - 1, 5) ~= at).toBe(true)
			expect(CaravanRules.nextDeparture(caravan, at - 1)).toBe(at)
		end)

		it("position: dwell at each stop, travel between, then done", function()
			local trip = CaravanRules.newTrip(caravan, 1000, 5, 7)
			local d, l = Caravans.DwellSeconds, Caravans.LegSeconds
			expect(CaravanRules.position(trip, 1000).phase).toBe("Dwell")
			expect(CaravanRules.position(trip, 1000).stop).toBe(1)
			local travel = CaravanRules.position(trip, 1000 + d + l / 2)
			expect(travel.phase).toBe("Travel")
			expect(travel.nextStop).toBe(2)
			expect(travel.alpha).toBeNear(0.5, 1e-6)
			expect(CaravanRules.position(trip, 1000 + 4 * (d + l)).stop).toBe(5)
			expect(CaravanRules.position(trip, 1000 + 4 * (d + l)).phase).toBe("Dwell")
			expect(CaravanRules.position(trip, trip.endsAt).phase).toBe("Done")
			expect(CaravanRules.sellingStop(trip, 1000 + 10)).toBe(1)
			expect(CaravanRules.sellingStop(trip, 1000 + d + 1)).toBeNil()
		end)
	end)

	describe("0.47 E03 | caravan stock, prices and purchases", function()
		it("vendor price: the shop offer when one exists, else the derived material price", function()
			local lacquer, basis = CaravanRules.vendorPrice("GDE.Item.BondingLacquer")
			expect(lacquer).toBe(44)
			expect(basis).toBe("shop")
			local brass, derived = CaravanRules.vendorPrice("GDE.Material.0038") -- tier 1
			expect(derived).toBe("derived")
			expect(brass).toBe(22)
			expect((CaravanRules.vendorPrice("GDE.Material.0041"))).toBe(88) -- tier 4
		end)

		it("rolled prices stay inside the bible bounds of the vendor price", function()
			for _, roll in { 0, 0.001, 0.25, 0.5, 0.75, 0.999, 1, -5, 7 } do
				local p = CaravanRules.price(44, { 0.9, 1.1 }, roll)
				expect(p >= 40 and p <= 48).toBe(true) -- ceil(39.6) .. floor(48.4)
			end
			local low, high = CaravanRules.priceRange(3, { 0.9, 1.1 })
			expect(low).toBe(3)
			expect(high).toBe(3)
			for _, def in Caravans.List do
				for seed = 1, 20 do
					local trip = CaravanRules.newTrip(def, 5000 + seed, 5, seed)
					for _, offer in trip.offers do
						local base = CaravanRules.vendorPrice(offer.itemId)
						local a, b = CaravanRules.priceRange(base, def.priceBounds)
						expect(offer.price >= a and offer.price <= b).toBe(true)
					end
				end
			end
		end)

		it("one trip carries stock_cap units shared by its offers; a per-player share", function()
			local trip = CaravanRules.newTrip(caravan, 1000, 5, 3)
			expect(trip.left).toBe(caravan.stockCap)
			local bought = 0
			for userId = 1, 10 do
				while CaravanRules.checkBuy(trip, 1, userId, 1001) == nil do
					CaravanRules.take(trip, userId)
					bought += 1
				end
			end
			expect(bought).toBe(caravan.stockCap)
			expect(trip.left).toBe(0)
			expect(CaravanRules.checkBuy(trip, 1, 99, 1001)).toBe("Caravan.SoldOut")
			local fresh = CaravanRules.newTrip(caravan, 1000, 5, 3)
			for _ = 1, Caravans.PerPlayerCap do
				expect(CaravanRules.checkBuy(fresh, 2, 7, 1001)).toBeNil()
				CaravanRules.take(fresh, 7)
			end
			expect(CaravanRules.checkBuy(fresh, 2, 7, 1001)).toBe("Caravan.YourShareIsBought")
			CaravanRules.release(fresh, 7) -- a failed payment gives the unit back
			expect(CaravanRules.checkBuy(fresh, 2, 7, 1001)).toBeNil()
			expect(fresh.left).toBe(caravan.stockCap - Caravans.PerPlayerCap + 1)
		end)

		it("purchase rules: only while stopped, only a listed offer; every reason is a string key", function()
			local trip = CaravanRules.newTrip(caravan, 1000, 5, 3)
			expect(CaravanRules.checkBuy(trip, 1, 1, 1000 + Caravans.DwellSeconds + 1)).toBe("Caravan.NotSelling")
			expect(CaravanRules.checkBuy(trip, 9, 1, 1001)).toBe("Caravan.NoSuchOffer")
			expect(CaravanRules.checkBuy(trip, 1, 1, trip.endsAt)).toBe("Caravan.NotSelling")
			for _, key in
				{ "Caravan.NotSelling", "Caravan.NoSuchOffer", "Caravan.SoldOut", "Caravan.YourShareIsBought" }
			do
				expect(typeof(Strings.en[key])).toBe("string")
			end
		end)

		it("the buy handler validates types -> range -> rate limit -> state -> rules, and is Ghost-legal", function()
			local source = fs.readFile("src/server/Services/Map/CaravanService.luau")
			local function at(needle: string): number
				local i = string.find(source, needle, string.find(source, "local function onBuy", 1, true), true)
				return i or -1
			end
			local order = {
				at('typeof(tripId) ~= "string"'),
				at("index ~= math.floor(index)"),
				at("canBuy(player)"),
				at("canTrade(player, entry)"),
				at("CaravanRules.checkBuy"),
				at("DataService:TrySpendGold"),
				at("InventoryService:CreateIntoBag"),
			}
			for i, position in order do
				expect(position > 0).toBe(true)
				if i > 1 then
					expect(position > order[i - 1]).toBe(true)
				end
			end
			-- legal: no crime, no state change
			expect(string.find(source, "MakeRed", 1, true)).toBeNil()
			expect(string.find(source, "CrimeConsentService", 1, true)).toBeNil()
		end)

		it("escort failure: unsold stock becomes a public fallback supply; nothing else changes", function()
			local d, l = Caravans.DwellSeconds, Caravans.LegSeconds
			local trip = CaravanRules.newTrip(caravan, 1000, 5, 3)
			CaravanRules.take(trip, 1)
			CaravanRules.take(trip, 1)
			local left = trip.left
			-- failing while travelling from stop 2 to 3: the supply waits at stop 3
			local stop = CaravanRules.fail(trip, 1000 + (d + l) + d + 5)
			expect(stop).toBe(3)
			expect(trip.left).toBe(left)
			expect(trip.bought[1]).toBe(2)
			expect(CaravanRules.position(trip, 1000 + 300).phase).toBe("Failed")
			expect(CaravanRules.sellingStop(trip, 1000 + 300)).toBe(3)
			expect(CaravanRules.checkBuy(trip, 1, 2, 1000 + 300)).toBeNil()
			expect(CaravanRules.sellingStop(trip, trip.endsAt)).toBeNil()
			expect(CaravanRules.fail(trip, 1000 + 301)).toBeNil() -- once
			-- failing while dwelling keeps the supply at that stop
			local dwelling = CaravanRules.newTrip(caravan, 1000, 5, 3)
			expect(CaravanRules.fail(dwelling, 1000 + 2 * (d + l) + 1)).toBe(3)
			-- after the end nothing fails
			local over = CaravanRules.newTrip(caravan, 1000, 5, 3)
			expect(CaravanRules.fail(over, over.endsAt)).toBeNil()
		end)
	end)

	describe("0.47 E03 | natural hazard contracts", function()
		local cold = Hazards.ById["SP.Hazard.cold"]
		local spores = Hazards.ById["SP.Hazard.spore_dust"]

		it("16 contracts, every one valid and bound to a real district and event", function()
			expect(#Hazards.List).toBe(16)
			local sites: { [string]: boolean } = {}
			for _, site in Exploration.Sites do
				sites[site.id] = true
			end
			local problems = {}
			for _, c in Hazards.List do
				local label = c.id
				if not districtExists(c.district) then
					table.insert(problems, `{label}: district {c.district}`)
				end
				if c.event ~= "GDE.Event." .. c.district then
					table.insert(problems, `{label}: event {c.event}`)
				end
				-- a placed explored site, else the district route anchor
				if not sites[c.site] and World.anchorPosition(c.district .. ".route") == nil then
					table.insert(problems, `{label}: no anchor`)
				end
				if c.kind == "damage" then
					if not (c.damagePerTick > 0 and c.tickSeconds and c.tickSeconds > 0 and c.speedPct == 0) then
						table.insert(problems, `{label}: damage fields`)
					end
				elseif c.kind == "debuff" then
					if not (c.damagePerTick == 0 and c.speedPct < 0 and c.speedPct > -50) then
						table.insert(problems, `{label}: debuff fields`)
					end
				else
					table.insert(problems, `{label}: kind {c.kind}`)
				end
				if not (c.warning > 0 and c.duration > 0 and c.maxExposure > 0 and c.maxExposure <= c.duration) then
					table.insert(problems, `{label}: timing`)
				end
				if c.radius ~= 4 or string.match(c.counterRecipe, "^GDE%.Recipe%.%d%d%d$") == nil then
					table.insert(problems, `{label}: radius / counter`)
				end
				if c.name == "" then
					table.insert(problems, `{label}: name`)
				end
			end
			expect(table.concat(problems, "\n")).toBe("")
		end)

		it("pulses: warning first, then active, then calm, until the instance ends", function()
			expect(HazardRules.phase(cold, 0, 100, 0)).toBe("Warning")
			expect(HazardRules.phase(cold, 0, 100, cold.warning + 0.1)).toBe("Active")
			expect(HazardRules.phase(cold, 0, 100, cold.warning + cold.duration + 0.1)).toBe("Calm")
			local cycle = cold.warning + cold.duration + Hazards.CalmSeconds
			expect(HazardRules.phase(cold, 0, 100, cycle + 0.1)).toBe("Warning")
			expect(HazardRules.phase(cold, 0, 100, 100)).toBe("Ended")
		end)

		it("damage ticks each interval and is capped at max exposure per player per instance", function()
			local exposure = {}
			local total, t = 0, 0
			while t < 60 do
				local effect = HazardRules.step(cold, exposure, 1, t, true)
				if effect then
					total += effect.damage
					expect(effect.speed).toBeNil()
				end
				t += 0.25
			end
			expect(total).toBe(HazardRules.maxDamage(cold))
			expect(total).toBe(cold.damagePerTick * cold.maxExposure)
			-- a second player has their own budget; a new instance starts fresh
			expect(HazardRules.step(cold, exposure, 2, 61, true) ~= nil).toBe(true)
			expect(HazardRules.step(cold, {}, 1, 61, true) ~= nil).toBe(true)
			-- no double tick inside one interval
			local fresh = {}
			expect(HazardRules.step(cold, fresh, 1, 0, true) ~= nil).toBe(true)
			expect(HazardRules.step(cold, fresh, 1, 0.5, true)).toBeNil()
		end)

		it("debuffs slow through the existing Slow magnitude, capped the same way", function()
			local exposure = {}
			local count = 0
			for t = 0, 30 do
				local effect = HazardRules.step(spores, exposure, 1, t, true)
				if effect then
					count += 1
					expect(effect.damage).toBe(0)
					expect(effect.speed).toBeNear(0.92, 1e-9)
				end
			end
			expect(count).toBe(spores.maxExposure / Hazards.DebuffInterval)
		end)

		it("never on Ghosts: an ineligible player takes nothing and uses no exposure", function()
			local exposure = {}
			for t = 0, 20 do
				expect(HazardRules.step(cold, exposure, 1, t, false)).toBeNil()
			end
			expect(exposure[1]).toBeNil()
			-- the service decides eligibility by the accepted environment rule
			local source = fs.readFile("src/server/Services/Map/NaturalHazardService.luau")
			expect(string.find(source, "inside and StateService:CanBeHurt(player)", 1, true) ~= nil).toBe(true)
			-- event-only: no remote can create or extend a hazard
			expect(string.find(source, "OnServerEvent", 1, true)).toBeNil()
			-- environment damage: no player source on the damage info
			expect(string.find(source, "source =", 1, true)).toBeNil()
		end)

		it("never near a mandatory exit, Waygate or spawn: placement refuses those spots", function()
			local anchor = V(100, 0, 100)
			local free = HazardRules.choose(anchor, 4, {})
			expect(free ~= nil).toBe(true)
			-- a Waygate right at the anchor: every ring spot is too close
			expect(HazardRules.choose(anchor, 4, { anchor })).toBeNil()
			-- a spawn on one side: the chosen spot keeps the clearance
			local spawn = V(112, 0, 100)
			local spot = HazardRules.choose(anchor, 4, { spawn })
			if spot then
				local dx, dz = spot.X - spawn.X, spot.Z - spawn.Z
				expect(math.sqrt(dx * dx + dz * dz) >= 4 + Hazards.ExitClearance).toBe(true)
			end
			expect(HazardRules.placementOk(V(0, 0, 0), 4, { V(27, 0, 0) })).toBe(false)
			expect(HazardRules.placementOk(V(0, 0, 0), 4, { V(28, 0, 0) })).toBe(true)
			-- the building check can refuse the rest
			expect(HazardRules.choose(anchor, 4, {}, function()
				return false
			end)).toBeNil()
			-- anchors: the site's frame, its entry, then the district route
			local ids = HazardRules.anchorIds(cold)
			expect(table.concat(ids, ",")).toBe("GDE.Site.M.D03.1,GDE.Site.M.D03.1.entry,M.D03.route")
		end)

		it("every hazard / caravan message is in Config/Strings", function()
			for _, key in
				{
					"NaturalHazard.Sign",
					"NaturalHazard.Cause",
					"NaturalHazard.StepOut",
					"Caravan.Departed",
					"Caravan.FallbackSupply",
					"Caravan.Bought",
				}
			do
				expect(typeof(Strings.en[key])).toBe("string")
			end
		end)
	end)
end
