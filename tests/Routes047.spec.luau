--!strict
-- 0.47 Chapter B01 (ROUTES): extraction route profiles (Config/ExtractionRoutes,
-- Util/RouteRules) and expedition modifiers (Config/ExpeditionModifiers,
-- Shared/Util/ModifierRules). Pure rules and config bindings to real ids.

local fs = require("@lune/fs")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Routes = Runtime.require(Shared .. "Config/ExtractionRoutes")
	local RouteRules = Runtime.require(Server .. "Util/RouteRules")
	local Catalog = Runtime.require(Server .. "Util/AuthoredCatalog")
	local Hollowmere = Runtime.require(Shared .. "Config/Layouts/Hollowmere")
	local Expedition = Runtime.require(Shared .. "Config/Expedition")
	local Modifiers = Runtime.require(Shared .. "Config/ExpeditionModifiers")
	local ModifierRules = Runtime.require(Shared .. "Util/ModifierRules")
	local Regions = Runtime.require(Shared .. "Config/Regions")
	local World = Runtime.require(Shared .. "Config/World")
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Features = Runtime.require(Shared .. "Config/Features")

	-- Every gate the runtime can build: the Hollowmere layout channels (+ the
	-- additional public gates) and the authored catalog gates AuthoredWorld
	-- places for every region.
	local function runtimeGates(): { [string]: { permanent: boolean, windowed: boolean, region: string } }
		local gates = {}
		for _, region in Catalog.Regions do
			for _, gate in region.gates do
				gates[gate.id] = {
					permanent = gate.type == "permanent",
					windowed = gate.eventWindow ~= nil,
					region = region.id,
				}
			end
		end
		for _, list in { Hollowmere.channels, Hollowmere.additionalChannels } do
			for _, spec in list do
				local known = gates[spec.id]
				if known then
					known.windowed = known.windowed or spec.openEvery ~= nil
				else
					gates[spec.id] =
						{ permanent = spec.openEvery == nil, windowed = spec.openEvery ~= nil, region = "H" }
				end
			end
		end
		return gates
	end

	local function secrets(): { [string]: string }
		local out = {}
		for id, secret in Catalog.Secrets do
			out[id] = secret.region
		end
		return out
	end

	describe("0.47 B01 | Extraction route profiles", function()
		it("16 profiles: standard, conditional, secret and recovery per region, bible ids", function()
			expect(#Routes.List).toBe(16)
			for _, region in { "H", "S", "M", "A" } do
				local kinds = {}
				for index = 1, 4 do
					local route = Routes.ById[`GDE.Extraction.{region}.{index}`]
					expect(route ~= nil).toBe(true)
					expect(route.region).toBe(region)
					kinds[route.type] = true
					expect(route.channelSeconds).toBe(Expedition.ExtractionSeconds)
				end
				expect(kinds.standard and kinds.conditional and kinds.secret_route and kinds.emergency_recovery).toBe(
					true
				)
			end
		end)
		it("every profile's gate and fallback exist in the runtime gate lists (layout + AuthoredWorld)", function()
			local gates = runtimeGates()
			for _, route in Routes.List do
				expect(`{route.id} {gates[route.gate] ~= nil}`).toBe(`{route.id} true`)
				expect(`{route.id} {gates[route.fallback] ~= nil}`).toBe(`{route.id} true`)
			end
			-- the Hollowmere gates the layout builds itself keep their ids
			local layout = {}
			for _, spec in Hollowmere.channels do
				layout[spec.id] = true
			end
			for _, spec in Hollowmere.additionalChannels do
				layout[spec.id] = true
			end
			for _, id in { "H.G1", "H.G5", "H.G6" } do
				expect(layout[id]).toBe(true)
			end
		end)
		it("config is valid: windows on conditional/secret gates, permanent fallbacks, regional clues", function()
			expect(table.concat(RouteRules.validate(Routes.List, runtimeGates(), secrets()), "\n")).toBe("")
		end)
		it("validation catches a fake gate, an un-windowed conditional and a missing clue", function()
			local gates = runtimeGates()
			local bad = {
				{ id = "x1", region = "H", type = "standard", gate = "H.G99", fallback = "H.G1" },
				{ id = "x2", region = "H", type = "conditional", gate = "H.G2", fallback = "H.G1" },
				{ id = "x3", region = "H", type = "secret_route", gate = "H.G7", fallback = "H.G1", clue = "S.X1" },
				{ id = "x4", region = "H", type = "emergency_recovery", gate = "H.G5", fallback = "H.G6" },
			}
			local problems = RouteRules.validate(bad, gates, secrets())
			expect(#problems).toBe(4)
		end)
		it("each secret route's clue is a catalog secret in the gate's district or a neighbour", function()
			for _, route in Routes.List do
				if route.type == "secret_route" then
					local secret = Catalog.Secrets[route.clue]
					local region = Catalog.Regions[route.region]
					local gateDistrict, neighbours = nil, {}
					for _, gate in region.gates do
						if gate.id == route.gate then
							gateDistrict = gate.at
						end
					end
					for _, district in region.districts do
						if district.id == gateDistrict then
							for _, n in district.neighbors do
								neighbours[n] = true
							end
						end
					end
					expect(secret.at == gateDistrict or neighbours[secret.at] == true).toBe(true)
				end
			end
		end)
		it("canBegin: standard/recovery follow the inherited rules; conditional needs the live window", function()
			local standard = Routes.ByGate["H.G1"]
			local conditional = Routes.ByGate["H.G6"]
			local secret = Routes.ByGate["H.G7"]
			local recovery = Routes.ByGate["H.G5"]
			expect(RouteRules.canBegin(standard, { open = nil, clue = false })).toBe("ok")
			expect(RouteRules.canBegin(recovery, { open = nil, clue = false })).toBe("ok")
			expect(RouteRules.canBegin(standard, { open = false, clue = true })).toBe("closed")
			expect(RouteRules.canBegin(conditional, { open = nil, clue = true })).toBe("closed")
			expect(RouteRules.canBegin(conditional, { open = false, clue = true })).toBe("closed")
			expect(RouteRules.canBegin(conditional, { open = true, clue = false })).toBe("ok")
			-- secret: window AND clue, no bypass either way
			expect(RouteRules.canBegin(secret, { open = true, clue = false })).toBe("noClue")
			expect(RouteRules.canBegin(secret, { open = false, clue = true })).toBe("closed")
			expect(RouteRules.canBegin(secret, { open = nil, clue = true })).toBe("closed")
			expect(RouteRules.canBegin(secret, { open = true, clue = true })).toBe("ok")
			expect(RouteRules.canBegin(nil, { open = nil, clue = false })).toBe("ok")
		end)
		it("a window closing mid-channel cancels; the fallback is shown only when refused", function()
			local conditional = Routes.ByGate["S.G6"]
			local standard = Routes.ByGate["S.G1"]
			expect(RouteRules.shouldCancel(conditional, true)).toBe(false)
			expect(RouteRules.shouldCancel(conditional, false)).toBe(true)
			expect(RouteRules.shouldCancel(conditional, nil)).toBe(true)
			expect(RouteRules.shouldCancel(standard, nil)).toBe(false)
			expect(RouteRules.shouldCancel(standard, false)).toBe(true)
			expect(RouteRules.shouldCancel(nil, nil)).toBe(false)
			expect(RouteRules.fallbackFor(conditional, "closed")).toBe("S.G1")
			expect(RouteRules.fallbackFor(Routes.ByGate["S.G7"], "noClue")).toBe("S.G1")
			expect(RouteRules.fallbackFor(conditional, "ok")).toBeNil()
			expect(RouteRules.signState(conditional, false)).toBe("closed")
			expect(RouteRules.signState(conditional, true)).toBe("open")
			expect(RouteRules.signState(Routes.ByGate["S.G5"], nil)).toBe("recovery")
			expect(RouteRules.signState(standard, nil)).toBeNil()
		end)
		it("clueKnown: Atlas discovery, revealed puzzle or first stage solved; nothing else", function()
			expect(RouteRules.clueKnown({ Atlas = { ["H.X4"] = true } }, "H.X4")).toBe(true)
			expect(RouteRules.clueKnown({ Puzzles = { ["H.X4"] = { step = 1, revealed = true } } }, "H.X4")).toBe(true)
			expect(RouteRules.clueKnown({ Puzzles = { ["H.X4"] = { step = 2 } } }, "H.X4")).toBe(true)
			expect(RouteRules.clueKnown({ Puzzles = { ["H.X4"] = { step = 1 } } }, "H.X4")).toBe(false)
			expect(RouteRules.clueKnown({ Atlas = { ["H.X3"] = true } }, "H.X4")).toBe(false)
			expect(RouteRules.clueKnown({}, "H.X4")).toBe(false)
			expect(RouteRules.clueKnown(nil, "H.X4")).toBe(false)
			expect(RouteRules.clueKnown({ Atlas = { ["H.X4"] = true } }, nil)).toBe(false)
		end)
		it("ExtractionService keeps every inherited cancel and uses RouteRules", function()
			local source = fs.readFile("src/server/Services/Map/ExtractionService.luau")
			for _, needle in
				{
					"you took damage",
					"you cast a spell",
					"a spell broke your focus",
					"you moved too far from the channel",
					"RouteRules.canBegin",
					"RouteRules.shouldCancel",
					"RaidService:Extract(player, entry.gateId)",
				}
			do
				expect(`{needle} {string.find(source, needle, 1, true) ~= nil}`).toBe(`{needle} true`)
			end
			-- no teleport or new gate from the route code
			expect(string.find(source, "PivotTo", 1, true)).toBeNil()
			expect(string.find(source, "AddTag", 1, true)).toBeNil()
		end)
	end)

	describe("0.47 B01 | Expedition modifiers", function()
		it("16 modifiers, 4 kinds per region; every region exists in Config/Regions", function()
			expect(#Modifiers.List).toBe(16)
			for _, def in Modifiers.List do
				expect(Regions.ById[def.region] ~= nil).toBe(true)
				expect(def.duration).toBe(900)
				expect(def.announcedBeforeEntry).toBe(true)
			end
			for regionId in Regions.ById do
				local kinds = {}
				for _, def in Modifiers.ByRegion[regionId] do
					kinds[def.kind] = true
				end
				for _, kind in Modifiers.Kinds do
					expect(`{regionId} {kind} {kinds[kind] == true}`).toBe(`{regionId} {kind} true`)
				end
			end
			expect(Modifiers.ConcurrencyCap).toBe(1)
		end)
		it("schedule is deterministic: same answer for the whole window, on every server", function()
			local base = 1_800_000_000
			for _, region in { "H", "S", "M", "A" } do
				for w = 0, 50 do
					local t = base + w * Modifiers.WindowSeconds
					local a = ModifierRules.at(region, t)
					local b = ModifierRules.at(region, t + Modifiers.WindowSeconds - 1)
					local c = ModifierRules.at(region, t + 123)
					expect(if a then a.id else "none").toBe(if b then b.id else "none")
					expect(if a then a.id else "none").toBe(if c then c.id else "none")
					if a then
						expect(a.region).toBe(region)
						expect(a.endsAt - a.startsAt).toBe(900)
					end
				end
			end
			expect(ModifierRules.hash("H:42")).toBe(ModifierRules.hash("H:42"))
			expect(ModifierRules.at("Z", base)).toBeNil()
		end)
		it("over a week every region sees all four kinds and quiet windows", function()
			local base = 1_800_000_000
			for _, region in { "H", "S", "M", "A" } do
				local seen, quiet = {}, 0
				for w = 0, 7 * 96 do
					local active = ModifierRules.at(region, base + w * Modifiers.WindowSeconds)
					if active then
						seen[active.kind] = true
					else
						quiet += 1
					end
				end
				for _, kind in Modifiers.Kinds do
					expect(`{region} {kind} {seen[kind] == true}`).toBe(`{region} {kind} true`)
				end
				expect(quiet).toBeAtLeast(1)
			end
		end)
		it("one modifier at a time: never more than the cap, windows never overlap", function()
			local base = 1_800_000_000
			for _, region in { "H", "S", "M", "A" } do
				local lastEnd = -math.huge
				for step = 0, 2000 do
					local t = base + step * 97
					local list = ModifierRules.activeList(region, t)
					expect(#list).toBeAtMost(Modifiers.ConcurrencyCap)
					local active = list[1]
					if active then
						expect(t >= active.startsAt and t < active.endsAt).toBe(true)
						if active.startsAt >= lastEnd then
							lastEnd = active.endsAt
						else
							expect(active.endsAt).toBe(lastEnd) -- same window, same modifier
						end
					end
				end
				local nextOne = ModifierRules.nextAfter(region, base)
				expect(nextOne ~= nil and nextOne.startsAt > base).toBe(true)
			end
		end)
		it("effects reference real ids: weather, loot container + pool, routes, habitats, districts", function()
			local weather = {}
			for _, row in World.Weather do
				weather[row.id] = true
			end
			-- AuthoredWorld's catalog role -> Config/Guards type map (source)
			local source = fs.readFile("src/server/Util/AuthoredWorld.luau")
			local block = assert(string.match(source, "local enemyTypes.-=%s*(%b{})"))
			local enemyTypes = {}
			for role, guard in string.gmatch(block, '(%w+)%s*=%s*"(%w+)"') do
				enemyTypes[role] = guard
			end
			for tier = 1, 4 do
				expect(Guards[`ConstableT{tier}`] ~= nil).toBe(true)
			end
			for _, def in Modifiers.List do
				local region = Catalog.Regions[def.region]
				local districts = {}
				for _, d in region.districts do
					districts[d.id] = true
				end
				if def.kind == "AnomalyWatch" then
					expect(`{def.id} {weather[def.weather] == true}`).toBe(`{def.id} true`)
					expect(LootTables.Containers[def.cache.container] ~= nil).toBe(true)
					local pool = false
					for _, p in region.lootPools do
						pool = pool or p.id == def.cache.pool
					end
					expect(`{def.id} {pool}`).toBe(`{def.id} true`)
					expect(districts[def.district]).toBe(true)
				elseif def.kind == "HeightenedWatch" then
					expect(#def.routes).toBe(2)
					for _, routeId in def.routes do
						local npc = Catalog.Npcs[string.match(routeId, "^(.-)%.route%.")]
						local found = nil
						for _, route in npc.routes do
							if route.id == routeId then
								found = route
							end
						end
						expect(`{routeId} {found ~= nil}`).toBe(`{routeId} true`)
						for _, point in found.points do
							expect(`{point} {Catalog.Anchors[point] ~= nil}`).toBe(`{point} true`)
						end
					end
				elseif def.kind == "RoamingInfestation" then
					for _, enemyId in def.habitats do
						local enemy = Catalog.Enemies[enemyId]
						expect(enemy.region).toBe(def.region)
						local guardType = enemyTypes[enemy.mechanic]
						expect(`{enemyId} {guardType ~= nil and Guards[guardType] ~= nil}`).toBe(`{enemyId} true`)
					end
				else
					expect(districts[def.district]).toBe(true)
				end
			end
		end)
		it("one rare cache attempt per run: the run-scoped guard takes a key once", function()
			local ledger = {}
			local key = ModifierRules.cacheKey("run-1")
			expect(ModifierRules.takeOnce(ledger, key)).toBe(true)
			expect(ModifierRules.takeOnce(ledger, key)).toBe(false)
			expect(ModifierRules.takeOnce(ledger, ModifierRules.cacheKey("run-2"))).toBe(true)
		end)
		it("both 0.47 B01 flags exist and default off", function()
			expect(Features.Flags.ExtractionRoutes.default).toBe(false)
			expect(Features.Flags.ExpeditionModifiers.default).toBe(false)
		end)
	end)
end
