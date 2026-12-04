--!strict
-- 0.47 E02 bosses: 16 permanent bosses with distinct phases (8 inherited
-- unchanged + 8 new), the 9 event / quest variants preserved, signature pool
-- math, one jackpot draw + one signature roll per eligible participant in the
-- SAME activity claim, the boss challenge, the summon gate and the wandering
-- single instance. Runtime: docs/audits/0.47/E/BOSSES.md (Studio script).

local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Bosses047 = Runtime.require(Shared .. "Config/Bosses047")
	local Encounters = Runtime.require(Shared .. "Config/Encounters")
	local BossPools = Runtime.require(Shared .. "Config/BossPools")
	local Items = Runtime.require(Shared .. "Config/Items")
	local SpecialLoot = Runtime.require(Shared .. "Config/SpecialLoot047")
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local Regions = Runtime.require(Shared .. "Config/Regions")
	local Cosmetics = Runtime.require(Shared .. "Config/Cosmetics")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Catalog = Runtime.require(Server .. "Util/AuthoredCatalog")
	local Rules = Runtime.require(Server .. "Util/BossRules047")
	local BossJackpot = Runtime.require(Server .. "Util/BossJackpot")
	local EncounterRules = Runtime.require(Server .. "Util/EncounterRules")
	local engine = Services.engine(Runtime, {
		CollectionService = {
			GetTagged = function()
				return {}
			end,
			AddTag = function() end,
		},
	})
	local AuthoredArena = Runtime.loadFresh(Server .. "Util/AuthoredArena", engine)
	local Arena047 = Runtime.loadFresh(Server .. "Util/BossArena047", engine)

	local Vector3 = Runtime.Vector3
	local INHERITED = { "H.B1", "H.B2", "S.B1", "S.B2", "M.B1", "M.B2", "A.B1", "A.B2" }

	local function fixed(values: { number }): any
		local i = 0
		return {
			NextNumber = function()
				i += 1
				return values[i] or 0
			end,
			NextInteger = function(_, lo: number, _hi: number)
				return lo
			end,
		}
	end

	describe("E02 | sixteen permanent bosses, distinct phases", function()
		it("eight new bosses, each with three distinct mechanics, bible thresholds and a real stand-in", function()
			expect(#Bosses047.List).toBe(8)
			for index, boss in Bosses047.List do
				expect(boss.id).toBe(string.format("GDE.Boss.%02d", index))
				expect(Regions.ById[boss.region] ~= nil).toBe(true)
				expect(Guards[boss.enemy] ~= nil).toBe(true)
				expect(#boss.phases).toBe(3)
				local verbs: { [string]: boolean } = {}
				for phase, def in boss.phases do
					expect(#def.telegraph > 0 and #def.counter > 0).toBe(true)
					expect(verbs[def.mechanic.verb]).toBeNil()
					verbs[def.mechanic.verb] = true
					expect(def.threshold).toBe(({ 0.7, 0.35, 0 })[phase])
				end
				expect(boss.stats.hp > 0 and boss.stats.damage > 0).toBe(true)
				expect(Cosmetics[boss.title].slot).toBe("Title")
				expect(Arena047.habitatPosition(boss) ~= nil).toBe(true)
			end
			-- every habitat is an authored site; the arena stands in front of it
			local atSites = 0
			for _, boss in Bosses047.List do
				if Exploration.SiteById[boss.habitat] then
					atSites += 1
				end
			end
			expect(atSites).toBe(#Bosses047.List) -- every arena at its authored site (OB-E-09)
		end)

		it("the eight inherited bosses keep their own three distinct objectives", function()
			for _, id in INHERITED do
				local def = AuthoredArena.defs[id]
				expect(def ~= nil).toBe(true)
				local verbs: { [string]: boolean } = {}
				for _, stage in def.stages do
					expect(verbs[stage[1]]).toBeNil()
					verbs[stage[1]] = true
				end
				expect(#def.stages).toBe(3)
			end
		end)

		it("every new boss's mechanic data is complete for its verb", function()
			for _, boss in Bosses047.List do
				for _, def in boss.phases do
					local m = def.mechanic
					if m.verb == "ground" or m.verb == "turn" or m.verb == "strike" then
						expect(#(m.parts or {}) >= 1).toBe(true)
					elseif m.verb == "fit" then
						expect(#(m.parts or {})).toBe(#(m.sockets or {}))
					elseif m.verb == "path" then
						expect((m.rounds or 0) >= 1).toBe(true)
					end
				end
				expect(boss.phases[3].mechanic.verb).toBe("strike")
			end
		end)
	end)

	describe("E02 | inherited bindings preserved (never re-counted)", function()
		it("catalog bosses, event / quest variants and their bindings are unchanged", function()
			local catalogIds = {}
			for id in Catalog.Bosses do
				table.insert(catalogIds, id)
			end
			table.sort(catalogIds)
			local inherited = table.clone(INHERITED)
			table.sort(inherited)
			expect(table.concat(catalogIds, ",")).toBe(table.concat(inherited, ","))
			for id in AuthoredArena.defs do
				expect(string.sub(id, 1, 4) ~= "GDE.").toBe(true)
			end
			for _, id in { "EB.EV11.M", "EB.EV11.A", "EB.EV14.H", "EB.EV14.M" } do
				expect(AuthoredArena.defs[id] ~= nil).toBe(true)
				expect(BossPools.Signature.ByBoss[id]).toBeNil()
			end
			expect(Encounters.ById["H.B1"].healthScale).toBe(4)
			expect(Encounters.ById["H.B1"].rewardGold).toBe(300)
			expect(Encounters.ById["EB.EV14.H"].healthScale).toBe(6)
			for _, id in INHERITED do
				expect(Encounters.RespawnSecondsByBoss[id]).toBe(1800)
				expect(Bosses047.ById[id]).toBeNil()
			end
		end)

		it("new bosses bind in Config/Encounters with their own respawn time", function()
			for _, boss in Bosses047.List do
				local binding = Encounters.ById[boss.id]
				expect(binding.bosses047).toBe(true)
				expect(binding.enemy).toBe(boss.enemy)
				expect(Catalog.Bosses[boss.id]).toBeNil()
				expect(EncounterRules.respawnSeconds(Encounters, boss.id)).toBe(1800)
				expect(Arena047.defs[boss.id].major).toBe(true)
			end
		end)

		it("flag is new, off by default and in the Gameplay profile", function()
			expect(Features.Flags.Bosses047.default).toBe(false)
			expect(Features.Profiles.Gameplay.Bosses047).toBe(true)
		end)
	end)

	describe("E02 | signature pools", function()
		it("16 pools, one per permanent boss, weights within the denominator", function()
			expect(#BossPools.Signature.List).toBe(16)
			for _, id in INHERITED do
				expect(BossPools.Signature.ByBoss[id] ~= nil).toBe(true)
			end
			for _, boss in Bosses047.List do
				expect(BossPools.Signature.ByBoss[boss.id] ~= nil).toBe(true)
			end
			for _, pool in BossPools.Signature.List do
				local total = 0
				for _, entry in pool.entries do
					total += entry.weight
				end
				expect(total).toBe(8905)
				expect(pool.denominator).toBe(10000)
			end
		end)

		it("every rollable entry has a template of the boss's tier; Mythical stays the jackpot", function()
			for _, pool in BossPools.Signature.List do
				local region = Bosses047.ById[pool.boss] and Bosses047.ById[pool.boss].region
					or Catalog.Bosses[pool.boss].region
				local tier = Regions.ById[region].tier
				for _, entry in pool.entries do
					local template = Items[entry.item]
					if entry.excluded then
						expect(entry.excluded).toBe("jackpot")
						-- 0.47 E special loot (FA-0.47-05): the Perfect Echo is a share
						-- of the boss's jackpot outcome, never a signature roll
						expect(template.rarity == "Mythical" or template.rarity == "Divine").toBe(true)
						expect(SpecialLoot.ById[entry.item].path).toBe("Jackpot")
						expect(SpecialLoot.ById[entry.item].source).toBe(pool.boss)
					else
						expect(`{entry.item} {template ~= nil}`).toBe(`{entry.item} true`)
						expect(template.tier).toBe(tier)
						expect(template.rarity == "Mythical" or template.rarity == "Divine").toBe(false)
						expect(template.sourcePending).toBeNil() -- 0.47 E seams (OB-E-12): live source
					end
				end
			end
		end)

		it("live weights: challenge entry empty unless challenged, excluded always empty", function()
			local plain, denominator = BossJackpot.signatureWeights("GDE.Boss.01", false)
			local challenged = BossJackpot.signatureWeights("GDE.Boss.01", true)
			local function sum(list: { any }): number
				local n = 0
				for _, e in list do
					n += e.weight
				end
				return n
			end
			expect(denominator).toBe(10000)
			expect(sum(plain)).toBe(8650)
			expect(sum(challenged)).toBe(8900)
			-- 7800 / 10000 is the challenge-only band for a challenger
			local won = BossJackpot.signature("GDE.Boss.01", { 1 }, { [1] = true }, fixed({ 0.78 }))
			expect(won["1"]).toBe("GDE.Boss.0070")
			-- without the challenge its weight is empty: 8700 is past every live entry
			expect(next(BossJackpot.signature("GDE.Boss.01", { 1 }, {}, fixed({ 0.87 })))).toBeNil()
			expect(BossJackpot.signature("GDE.Boss.01", { 1 }, { [1] = true }, fixed({ 0.87 }))["1"]).toBe(
				"GDE.Boss.0071"
			)
			-- no roll ever reaches the excluded Mythical entry
			for _, challenged in { false, true } do
				local hits: { [string]: boolean } = {}
				for step = 0, 999 do
					local got = BossJackpot.signature(
						"GDE.Boss.01",
						{ 1 },
						{ [1] = challenged },
						fixed({ step / 1000 })
					)
					if got["1"] then
						hits[got["1"]] = true
					end
				end
				expect(hits["GDE.Boss.0072"]).toBeNil()
				expect(hits["GDE.Boss.0070"] == true).toBe(challenged)
			end
			-- the first weight band
			expect(BossJackpot.signature("H.B1", { 1 }, {}, fixed({ 0 }))["1"]).toBe("GDE.Boss.0001")
			-- a boss without a pool rolls nothing (event variants)
			expect(next(BossJackpot.signature("EB.EV14.H", { 1 }, {}, fixed({ 0 })))).toBeNil()
		end)

		it("one signature roll and one jackpot draw per eligible participant", function()
			local eligible = { 1, 2, 2, 3, 1 }
			local always = fixed({ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 })
			local signature = BossJackpot.signature("S.B1", eligible, {}, always)
			local rolls = 0
			for _ in signature do
				rolls += 1
			end
			expect(rolls).toBe(BossJackpot.drawCount(eligible))
			expect(rolls).toBe(3)
			local jackpot = BossJackpot.bonus("BossPool.S", eligible, fixed({ 0.0019, 0, 0.0019, 0, 0.0019, 0 }))
			local draws = 0
			for _ in jackpot do
				draws += 1
			end
			expect(draws).toBe(3)
			expect(BossJackpot.poolForRegion("S")).toBe("BossPool.S")
		end)
	end)

	describe("E02 | same activity claim, no duplicate major draw", function()
		local function harness()
			local env, fakes = Services.engine(Runtime)
			local queued = {}
			env.task = {
				spawn = function(fn)
					table.insert(queued, fn)
				end,
				defer = function(fn, p)
					fn(p)
				end,
				delay = function() end,
			}
			env.__modules = {
				FeatureFlags = {
					isEnabled = function()
						return true
					end,
				},
				Net = {
					get = function()
						return { FireClient = function() end }
					end,
				},
			}
			local awards = Runtime.loadFresh(Server .. "Services/Common/ActivityAwardService", env)
			local h = { awards = awards, queued = queued, data = {}, claims = {}, fakes = fakes }
			awards:Init({
				DataService = {
					GetData = function(_, p)
						return h.data[p]
					end,
					OnLoaded = function(_, fn)
						h.loaded = fn
					end,
					IsUsingMock = function()
						return true
					end,
				},
				InventoryService = {
					GetFreeBagSlots = function()
						return 20
					end,
					CreateIntoBag = function(_, p, id)
						local item = { id = id }
						table.insert(h.data[p].Run.Carried, item)
						return item
					end,
				},
				ReceiptService = {
					Claim = function(_, p, key, family, fn)
						table.insert(h.claims, `{p.UserId}:{key}:{family}`)
						local save = h.data[p]
						if save.seen[key] then
							return "duplicate"
						end
						local ok, problem = pcall(fn, save)
						if not ok then
							return "rejected", tostring(problem)
						end
						save.seen[key] = true
						return "committed"
					end,
				},
			})
			awards:Start()
			table.clear(queued)
			return h
		end

		it("jackpot + signature land in ONE activity claim per player, once on retry", function()
			local h = harness()
			local a = Services.player(1, h.fakes.Players)
			local b = Services.player(2, h.fakes.Players)
			for _, p in { a, b } do
				h.data[p] = { Progress = {}, Quests = {}, seen = {}, Run = { StartedAt = 100, Carried = {} } }
				h.awards:Track(p, "boss-guid", 1, "GDE.Boss.01")
			end
			h.awards:Close(
				"boss-guid",
				1,
				"GDE.Boss.01",
				"Encounter",
				{ 1, 2 },
				nil,
				0,
				{ ["1"] = "Val_SilverportHeart" },
				{ ["1"] = "GDE.Boss.0065", ["2"] = "GDE.Boss.0067" }
			)
			h.queued[1]()
			h.loaded(a)
			h.loaded(b)
			h.loaded(a) -- retry: nothing twice
			local ids = {}
			for _, item in h.data[a].Run.Carried do
				table.insert(ids, item.id)
			end
			table.sort(ids)
			expect(table.concat(ids, ",")).toBe("GDE.Boss.0065,Val_SilverportHeart")
			expect(#h.data[b].Run.Carried).toBe(1)
			expect(h.data[b].Run.Carried[1].id).toBe("GDE.Boss.0067")
			for _, claim in h.claims do
				expect(string.find(claim, ":activity:boss-guid:Encounter", 1, true) ~= nil).toBe(true)
			end
			expect(#h.claims).toBe(2) -- one committed claim per player (the retry found nothing pending)
		end)

		-- 0.47 E closure (FA-0.47-06, OB-E-17; tests/BossGear047)
		it("a challenger's Witness Seal lands in the SAME activity claim as the signature, once on retry", function()
			local h = harness()
			local a = Services.player(1, h.fakes.Players)
			local b = Services.player(2, h.fakes.Players)
			for _, p in { a, b } do
				h.data[p] = { Progress = {}, Quests = {}, seen = {}, Run = { StartedAt = 100, Carried = {} } }
				h.awards:Track(p, "boss-guid", 1, "GDE.Boss.01")
			end
			h.awards:Close(
				"boss-guid",
				1,
				"GDE.Boss.01",
				"Encounter",
				{ 1, 2 },
				nil,
				0,
				nil,
				{ ["1"] = "GDE.Boss.0065", ["2"] = "GDE.Boss.0067" },
				{ ["1"] = "BossSeal_Reedwheel" }
			)
			h.queued[1]()
			h.loaded(a)
			h.loaded(b)
			h.loaded(a) -- retry: nothing twice
			local ids = {}
			for _, item in h.data[a].Run.Carried do
				table.insert(ids, item.id)
			end
			table.sort(ids)
			expect(table.concat(ids, ",")).toBe("BossSeal_Reedwheel,GDE.Boss.0065")
			expect(#h.data[b].Run.Carried).toBe(1) -- no challenge, no seal
			expect(#h.claims).toBe(2)
		end)

		it(
			"EncounterService closes once with both maps (+ the 0.47 E closure seals); no new receipt family in the boss files",
			function()
				local service = fs.readFile("src/server/Services/Map/EncounterService.luau")
				local _, closes = string.gsub(
					service,
					'Awards:Close%(%s*entry%.guid,%s*entry%.instance%.attempt,%s*entry%.def%.id,%s*"Encounter",%s*eligible,%s*item,%s*0,%s*bonus,%s*signature,%s*seals%s*%)',
					""
				)
				expect(closes).toBe(1)
				expect(string.find(service, "BossJackpot.signature(", 1, true) ~= nil).toBe(true)
				expect(string.find(service, "LootRoll.rollJackpot", 1, true)).toBeNil()
				for _, path in
					{
						"src/server/Util/BossArena047.luau",
						"src/server/Util/BossRules047.luau",
						"src/server/Util/BossJackpot.luau",
					}
				do
					expect(string.find(fs.readFile(path), ":Claim(", 1, true)).toBeNil()
				end
			end
		)
	end)

	describe("E02 | challenge, phases and zones", function()
		it("the challenge needs every phase's mechanic receipt and no marked hit, per player", function()
			local state = Rules.newChallenge()
			for phase = 1, 3 do
				Rules.recordMechanic(state, 1, phase)
			end
			Rules.recordMechanic(state, 2, 1)
			Rules.recordMechanic(state, 2, 3) -- missed phase 2
			for phase = 1, 3 do
				Rules.recordMechanic(state, 3, phase)
			end
			Rules.recordHit(state, 3)
			local passed = Rules.challengers(state, { 1, 2, 3, 4 })
			expect(passed[1]).toBe(true)
			expect(passed[2]).toBeNil()
			expect(passed[3]).toBeNil()
			expect(passed[4]).toBeNil()
			Rules.resetChallenge(state) -- a full wipe clears the failed attempt
			expect(Rules.passed(state, 1)).toBe(false)
			-- EncounterService's wipe clears it with the attempt's contribution
			local service = fs.readFile("src/server/Services/Map/EncounterService.luau")
			local wipe = assert(string.find(service, "EncounterRules.wipe(entry.instance)", 1, true))
			expect(string.find(service, "Rules047.resetChallenge(entry.challenge)", wipe, true) ~= nil).toBe(true)
		end)

		it("a phase ends at its threshold: one big hit never skips a phase", function()
			local boss = Bosses047.ById["GDE.Boss.04"]
			local keep, advance = Rules.clamp(boss, 1, 0.1)
			expect(keep).toBe(0.7)
			expect(advance).toBe(true)
			keep, advance = Rules.clamp(boss, 2, 0.5)
			expect(keep).toBe(0.5)
			expect(advance).toBe(false)
			keep, advance = Rules.clamp(boss, 3, 0.01)
			expect(keep).toBe(0.01)
			expect(advance).toBe(false)
		end)

		it("zones: marked lanes / rings / flood island / path rounds partition the arena", function()
			local lane = { kind = "lane", index = 1, count = 3 }
			expect(Rules.inZone(lane, Vector3.new(Rules.laneX(1, 3), 0, 5))).toBe(true)
			expect(Rules.inZone(lane, Vector3.new(Rules.laneX(3, 3), 0, 5))).toBe(false)
			expect(Rules.inZone({ kind = "ring", inner = 8, outer = 16 }, Vector3.new(12, 0, 0))).toBe(true)
			expect(Rules.inZone({ kind = "ring", inner = 8, outer = 16 }, Vector3.new(2, 0, 0))).toBe(false)
			local flood = { kind = "flood", inner = 10 }
			expect(Rules.inZone(flood, Rules.IslandAt)).toBe(false)
			expect(Rules.inZone(flood, Vector3.new(-15, 0, 0))).toBe(true)
			for _, boss in Bosses047.List do
				for _, def in boss.phases do
					if def.mechanic.verb == "path" then
						local safe, marked = Rules.pathRound(def.mechanic, fixed({}))
						local n = if def.mechanic.shape == "grid" then 9 else def.mechanic.count
						expect(#safe + #marked).toBe(n)
						expect(#safe >= 1 and #marked >= 1).toBe(true)
					end
					if def.hazard then
						expect(#Rules.hazardZones(def.hazard, fixed({})) >= 1).toBe(true)
					end
				end
			end
		end)
	end)

	describe("E02 | summons and wandering", function()
		it("16 summon contracts; a verified regional clue is the only gate", function()
			expect(#Bosses047.Summons).toBe(16)
			local byDistrict = Rules.clueSecrets(Bosses047.SummonByBoss["H.B1"], Exploration.Secrets)
			expect(#byDistrict).toBe(3)
			for _, id in byDistrict do
				expect(Exploration.SecretById[id].district).toBe("H.D07")
			end
			-- no explored secret in S.D07: any explored secret of Silverport counts
			local regional = Rules.clueSecrets(Bosses047.SummonByBoss["GDE.Boss.03"], Exploration.Secrets)
			expect(#regional >= 1).toBe(true)
			for _, id in regional do
				expect(Exploration.SecretById[id].region).toBe("S")
			end
			expect(Rules.hasClue({ Receipts = {}, Quests = {} }, byDistrict)).toBe(false)
			expect(Rules.hasClue({ Receipts = { [`discovery:{byDistrict[1]}`] = 1 } }, byDistrict)).toBe(true)
			for _, summon in Bosses047.Summons do
				expect(#Rules.clueSecrets(summon, Exploration.Secrets) >= 1).toBe(true)
			end
		end)

		it("the summon runs through the boss's own scheduler (no reset, reroll or reward)", function()
			local service = fs.readFile("src/server/Services/Map/EncounterService.luau")
			local start = assert(string.find(service, "local function summon(", 1, true))
			local finish = assert(string.find(service, "\nend\n", start, true))
			local body = string.sub(service, start, finish)
			expect(string.find(body, "Rules047.hasClue", 1, true) ~= nil).toBe(true)
			expect(string.find(body, "respawnReady", 1, true) ~= nil).toBe(true)
			expect(string.find(body, "StartAtArena", 1, true) ~= nil).toBe(true)
			expect(string.find(body, "defeatedAt[def.id] =", 1, true)).toBeNil()
			expect(string.find(body, "Claim", 1, true)).toBeNil()
		end)

		it("one wandering instance per region, never a second copy of its boss", function()
			expect(#Bosses047.Wandering).toBe(4)
			for _, variant in Bosses047.Wandering do
				local boss = Bosses047.ById[variant.boss]
				expect(boss.region).toBe(variant.region)
				expect(variant.route[1]).toBe(boss.district)
				for _, district in variant.route do
					expect(Arena047.routePosition(district) ~= nil).toBe(true)
				end
			end
			local h = Bosses047.WanderingById["GDE.Wandering.H"]
			expect((Rules.canWander(h, "H", {}, {}, true))).toBe(true)
			expect((Rules.canWander(h, "S", {}, {}, true))).toBe(false)
			expect((Rules.canWander(h, "H", {}, { H = true }, true))).toBe(false)
			expect((Rules.canWander(h, "H", { ["GDE.Boss.01"] = true }, {}, true))).toBe(false)
			expect((Rules.canWander(h, "H", {}, {}, false))).toBe(false)
		end)
	end)

	describe("E02 | EncounterService end to end (fake engine)", function()
		local Roblox = require("@lune/roblox")
		local function boot()
			local env, fakes = Services.engine(Runtime)
			local world = Roblox.Instance.new("Folder")
			env.workspace = world
			env.Instance = Roblox.Instance
			env.Random = {
				new = function()
					return fixed({})
				end,
			}
			local deferred = {}
			env.task = {
				spawn = function() end, -- loops (hazards, charge, wipe ticker) are driven by hand
				delay = function() end,
				defer = function(fn, ...)
					table.insert(deferred, { fn = fn, args = { ... } })
				end,
				wait = function() end,
			}
			local handlers: { [string]: (any) -> () } = {}
			local h: any =
				{ closes = {}, grants = {}, tracked = 0, handlers = handlers, deferred = deferred, world = world }
			env.__modules = {
				FeatureFlags = {
					isEnabled = function()
						return true
					end,
				},
				Net = {
					get = function()
						return { FireClient = function() end }
					end,
				},
				Prompts = {
					create = function(part)
						return { part = part, SetAttribute = function() end }
					end,
					onTriggered = function(prompt, fn)
						handlers[prompt.part.Name] = fn
					end,
				},
				MovementGuard = {
					withinRange = function()
						return true
					end,
				},
			}
			local service = Runtime.loadFresh(Server .. "Services/Map/EncounterService", env)
			local hooks: any = { damaged = {}, preventers = {} }
			h.hooks = hooks
			service:Init({
				DataService = {},
				UnlockService = {
					Grant = function(_, player, unlockId)
						table.insert(h.grants, `{player.UserId}:{unlockId}`)
						return true
					end,
				},
				ActivityAwardService = {
					Track = function()
						h.tracked += 1
					end,
					Close = function(_, ...)
						table.insert(h.closes, { ... })
					end,
				},
				QuestService = {},
				RaidService = {
					IsInRun = function()
						return true
					end,
				},
				ReceiptService = {},
				CombatService = {
					OnDamaged = function(_, fn)
						table.insert(hooks.damaged, fn)
					end,
					OnKilled = function() end,
					OnHealed = function() end,
					SetEncounterCheck = function() end,
					AddDeathPreventer = function(_, fn)
						table.insert(hooks.preventers, fn)
					end,
					ApplyDamage = function() end,
				},
				AIService = {
					Spawn = function(_, enemy)
						local attrs = {}
						local humanoid = { MaxHealth = 100, Health = 100, DisplayName = "", Died = Services.signal() }
						local model = {
							Parent = world,
							enemy = enemy,
							SetAttribute = function(_, k, v)
								attrs[k] = v
							end,
							GetAttribute = function(_, k)
								return attrs[k]
							end,
							FindFirstChildOfClass = function()
								return humanoid
							end,
							PivotTo = function() end,
							Destroy = function() end,
						}
						h.model, h.humanoid = model, humanoid
						return model
					end,
				},
			})
			service:Start()
			h.service = service
			h.player = Services.player(1, fakes.Players)
			table.insert(fakes.Players.list, h.player)
			return h
		end

		local function damage(h: any, target: any, amount: number, health: number)
			target.Health = health
			for _, fn in h.hooks.damaged do
				fn(target, { source = h.player, effective = amount })
			end
		end

		local function arenaPart(h: any, name: string): any
			local folder = h.world:FindFirstChild(Bosses047.ById["GDE.Boss.01"].name .. " arena")
			return folder and folder:FindFirstChild(name)
		end

		it("solo: three phases by mechanic + threshold, then one close with jackpot + signature", function()
			local h = boot()
			expect(h.service:Start_("GDE.Boss.01", Vector3.new(0, 0, 0)) ~= nil).toBe(true)
			expect(h.model.enemy).toBe("MineGolem")
			expect(h.humanoid.MaxHealth).toBe(1700)
			expect(h.model:GetAttribute("EncounterPhase")).toBe(1)
			expect(h.model:GetAttribute("EncounterProtected")).toBe(true)
			-- phase 1 (ground): an uncharged gear can't be grounded
			h.handlers["River gear"](h.player)
			expect(h.model:GetAttribute("EncounterProtected")).toBe(true)
			arenaPart(h, "River gear"):SetAttribute("Charged", true)
			h.handlers["River gear"](h.player)
			expect(h.model:GetAttribute("EncounterProtected")).toBe(false)
			-- a lethal hit in phase 1 stops at the threshold (no phase skip)
			expect(h.hooks.preventers[1](h.humanoid, {})).toBe(0.7 * 1700)
			damage(h, h.humanoid, 600, 1100)
			expect(h.model:GetAttribute("EncounterPhase")).toBe(2)
			expect(h.humanoid.Health).toBe(0.7 * 1700)
			expect(h.model:GetAttribute("EncounterProtected")).toBe(true)
			-- phase 2 (turn): both bypass handles
			h.handlers["West bypass handle"](h.player)
			expect(h.model:GetAttribute("EncounterProtected")).toBe(true)
			h.handlers["East bypass handle"](h.player)
			expect(h.model:GetAttribute("EncounterProtected")).toBe(false)
			damage(h, h.humanoid, 700, 500)
			expect(h.model:GetAttribute("EncounterPhase")).toBe(3)
			-- phase 3 (strike): break the stalled axle, the boss is exposed
			local axle = arenaPart(h, "Stalled axle")
			expect(axle ~= nil).toBe(true)
			damage(h, axle:FindFirstChildOfClass("Humanoid"), 200, 1e6)
			expect(h.model:GetAttribute("EncounterProtected")).toBe(false)
			-- defeat: settles once
			h.humanoid.Health = 0
			h.humanoid.Died:Fire()
			for _, job in h.deferred do
				job.fn(table.unpack(job.args))
			end
			expect(#h.closes).toBe(1)
			local close = h.closes[1]
			expect(close[3]).toBe("GDE.Boss.01")
			expect(close[5][1]).toBe(1)
			expect(close[8]["1"] ~= nil).toBe(true) -- one jackpot draw (fixed rng: a hit)
			expect(close[9]["1"]).toBe("GDE.Boss.0065") -- one signature roll, same close
			expect(close[10]["1"]).toBe("BossSeal_Reedwheel") -- 0.47 E closure: the challenger's Witness Seal
			-- every phase receipt and no hit: the title (permanent unlock) is granted
			expect(table.concat(h.grants, ",")).toBe("1:Cosmetic_TitleWitnessReedwheel")
		end)

		it("a marked hazard hit or a missed phase loses the challenge (no title)", function()
			local h = boot()
			h.service:Start_("GDE.Boss.01", Vector3.new(0, 0, 0))
			arenaPart(h, "River gear"):SetAttribute("Charged", true)
			h.handlers["River gear"](h.player)
			damage(h, h.humanoid, 600, 1100)
			-- phase 2 solved by nobody's control: skip straight to a defeat
			h.model:SetAttribute("EncounterProtected", false)
			h.humanoid.Health = 0
			h.humanoid.Died:Fire()
			for _, job in h.deferred do
				job.fn(table.unpack(job.args))
			end
			expect(#h.closes).toBe(1)
			expect(#h.grants).toBe(0)
			expect(h.closes[1][10] == nil or next(h.closes[1][10]) == nil).toBe(true) -- no seal either
		end)

		it("flag off: a new boss does not bind (inherited bosses unchanged)", function()
			local env = Services.engine(Runtime)
			env.__modules = {
				FeatureFlags = {
					isEnabled = function(name)
						return name ~= "Bosses047"
					end,
				},
				Net = {
					get = function()
						return { FireClient = function() end }
					end,
				},
			}
			env.Random = {
				new = function()
					return fixed({})
				end,
			}
			local service = Runtime.loadFresh(Server .. "Services/Map/EncounterService", env)
			expect(service:Start_("GDE.Boss.01", Vector3.new(0, 0, 0))).toBeNil()
			expect(service:TryStartWandering("GDE.Wandering.H")).toBeNil()
		end)
	end)

	it("E02 | every boss string key exists", function()
		for _, key in
			{
				"Encounter.Boss047.Phase",
				"Encounter.Boss047.Exposed",
				"Encounter.Boss047.NeedClue",
				"Encounter.Boss047.Wandering",
				"ActivityAward.Signature047",
			}
		do
			expect(Strings.en[key] ~= nil).toBe(true)
		end
	end)
end
