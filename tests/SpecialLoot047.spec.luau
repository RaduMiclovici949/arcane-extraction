--!strict
-- 0.47 E closure: special loot (founder FA-0.47-05, obligation OB-C-01).
-- Every special item (Config/SpecialLoot047, templates Config/Items/Special047)
-- has a live source, a function or purpose and a Grimoire entry; the boss
-- jackpot's aggregate rates are unchanged; each secret artifact rewards its
-- own secret; broom items fly; appraisal lenses appraise.

local Services = require("./lib/Services")

return function(Runtime, Test)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Random = Runtime.Random
	local Items = Runtime.require(Shared .. "Config/Items")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Special = Runtime.require(Shared .. "Config/SpecialLoot047")
	local Seams = Runtime.require(Shared .. "Config/ItemSeams047")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Events047 = Runtime.require(Shared .. "Config/Events047")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Shops = Runtime.require(Shared .. "Config/Shops")
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local Recipes047F = Runtime.require(Shared .. "Config/Recipes047F")
	local Jackpots = Runtime.require(Shared .. "Config/Jackpots")
	local Brooms = Runtime.require(Shared .. "Config/Brooms")
	local BossPools = Runtime.require(Shared .. "Config/BossPools")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
	local Provenance = Runtime.require(Shared .. "Util/Provenance")
	local Appraisal = Runtime.require(Shared .. "Util/Appraisal")
	local Rules = Runtime.require("ServerScriptService/Server/Util/SpecialLoot047")
	local BossJackpot = Runtime.require("ServerScriptService/Server/Util/BossJackpot")

	local function socketExists(id: string): boolean
		for _, site in Exploration.Sites do
			for _, socket in (site :: any).sockets or {} do
				if socket.id == id then
					return true
				end
			end
		end
		return false
	end

	local function poolBinds(poolId: string, id: string): boolean
		local pool = LootTables.DistrictPools[poolId]
		for _, entry in (if pool then pool.items else {}) :: { any } do
			if entry.id == id then
				return true
			end
		end
		return false
	end

	describe("0.47 E special loot | every special item is real (FA-0.47-05, OB-C-01)", function()
		it("the flag is new, off by default and in the Gameplay profile; strings exist", function()
			expect(Features.Flags.SpecialLoot047.default).toBe(false)
			expect(Features.Profiles.Gameplay.SpecialLoot047).toBe(true)
			for _, key in
				{
					"Appraisal.NoLens",
					"Appraisal.DoneLens",
					"Ui.Appraiser.LensButton",
					"Ui.Appraiser.Collection",
					"Ui.Appraiser.LensUsed",
					"Explore.BagFull",
				}
			do
				expect(`{key} {Strings.en[key] ~= nil}`).toBe(`{key} true`)
			end
		end)

		it("202 items in six groups, each with a template, a Grimoire entry and no seam", function()
			local groups: { [string]: number } = {}
			for _, row in Special.List do
				groups[row.group] = (groups[row.group] or 0) + 1
				local template = Items[row.id]
				expect(`{row.id} {template ~= nil}`).toBe(`{row.id} true`)
				expect(`{row.id} {template.sourcePending}`).toBe(`{row.id} nil`)
				expect(`{row.id} {Grimoire.ChapterOf[row.id] ~= nil}`).toBe(`{row.id} true`)
				expect(`{row.id} {Seams[row.id]}`).toBe(`{row.id} nil`)
				expect(template.rarity ~= nil).toBe(true)
			end
			expect(groups.Echo).toBe(16)
			expect(groups.SecretRelic).toBe(40)
			-- 0.47 E closure OB-E-24: + 7 puzzle-cache relics; 0.47 H OB-G-24: + 5 regional relics
			expect(groups.NamedRelic).toBe(20)
			expect(groups.SecretReward).toBe(100)
			expect(groups.Broom).toBe(19)
			expect(groups.Lens).toBe(7)
			expect(#Special.List).toBe(202)
		end)

		it(
			"every row's source is live: a boss, a secret, a socket, an event, a bound pool or a vendor offer",
			function()
				for _, row in Special.List do
					local live = false
					if row.path == "Jackpot" then
						live = BossPools.Signature.ByBoss[row.source] ~= nil
							and (row.share or 0) > 0
							and (row.share or 0) <= 1
					elseif row.path == "Secret" then
						live = Exploration.SecretById[row.source] ~= nil
					elseif row.path == "Cache" then
						live = socketExists(row.source) and Jackpots.Rates[row.rate :: string] ~= nil
						if row.requires then
							live = live and Exploration.SecretById[row.requires] ~= nil
						end
					elseif row.path == "PuzzleCache" then
						-- 0.47 E closure OB-E-24: its site socket (or the retained legacy
						-- container standing in for it: tests/Closure047E) + its secret
						live = (socketExists(row.source) or row.container ~= nil)
							and Exploration.SecretById[row.requires :: string] ~= nil
					elseif row.path == "Event" then
						for _, def in Events047.List do
							if def.id == row.source then
								live = true
							end
						end
						for _, existing in Events047.Existing or {} do
							if existing.source == row.source then
								live = true
							end
						end
						live = live and Jackpots.Rates[row.rate :: string] ~= nil
					elseif row.path == "Pool" then
						live = true
						for poolId in string.gmatch(row.source, "%S+") do
							live = live and poolBinds(poolId, row.id)
						end
					elseif row.path == "Vendor" then
						live = Shops.Vendor047ById[row.source][row.id] ~= nil
					elseif row.path == "Recipe" then -- 0.47 F recipes: a live bible recipe
						local recipe = Crafting.Recipes[row.source]
						live = recipe ~= nil and recipe.output == row.id and Recipes047F.LiveOutputs[row.id] == true
					end
					expect(`{row.id} {row.path} {live}`).toBe(`{row.id} {row.path} true`)
				end
			end
		)

		it("each has its function or purpose; binding, trade and provenance follow the item rules", function()
			for _, row in Special.List do
				local template = Items[row.id]
				local item = { uid = "u1", id = row.id }
				if template.kind == "Valuable" then
					-- a collectible: its lore, a historical set (Echo / named relic), a value
					expect(`{row.id} {type(template.lore) == "string"}`).toBe(`{row.id} true`)
					expect(template.goldValue > 0).toBe(true)
					expect(template.theme).toBeNil() -- never a themed container roll
					local mythic = template.rarity == "Mythical" or template.rarity == "Divine"
					expect(`{row.id} {Provenance.applies(item)}`).toBe(`{row.id} {mythic}`)
					-- F02: Mythical / Divine trade between players, the rest is merchant loot
					expect(`{row.id} {ItemRules.tradeBlockReason(item) == nil}`).toBe(`{row.id} {mythic}`)
					expect(ItemRules.sellPrice(item) ~= nil).toBe(true)
				elseif template.kind == "Broom" then
					expect(template.broom ~= nil).toBe(true)
					expect(ItemRules.tradeBlockReason(item)).toBeNil()
					expect(ItemRules.sellPrice(item)).toBeNil()
				else
					expect(template.kind).toBe("Tool")
					expect(template.appraises).toBe(template.tier)
					expect(ItemRules.sellPrice(item)).toBeNil()
				end
				expect(ItemRules.slotsOf(item) <= 3).toBe(true)
			end
		end)
	end)

	describe("0.47 E special loot | Perfect Echoes share the boss jackpot (rates unchanged)", function()
		local function special(boss: string, challenger: boolean): any
			return { boss = boss, challengers = if challenger then { [1] = true } else {} }
		end

		it("the same seeds give the same winners and rarities; about half the Mythicals become the Echo", function()
			local pool = BossJackpot.poolForRegion("H")
			-- exact: the draw with the special share has the same winners and rarities
			local same = 0
			for seed = 1, 20000 do
				local plain = BossJackpot.bonus(pool, { 1 }, Random.new(seed))
				local shared = BossJackpot.bonus(pool, { 1 }, Random.new(seed), special("H.B1", false))
				local a, b = plain["1"], shared["1"]
				expect(a == nil).toBe(b == nil)
				if a then
					same += 1
					expect(Items[b].rarity).toBe(Items[a].rarity)
					expect(b == a or b == "GDE.Boss.0008").toBe(true)
				end
			end
			expect(same > 0).toBe(true)
			-- the aggregate: still the Config/Jackpots "major" rates
			local rng = Random.new(7)
			local n, mythic, divine, echoes = 100000, 0, 0, 0
			for _ = 1, n do
				local won = BossJackpot.bonus(pool, { 1 }, rng, special("H.B1", false))["1"]
				if won then
					if Items[won].rarity == "Mythical" then
						mythic += 1
						if won == "GDE.Boss.0008" then
							echoes += 1
						end
					else
						divine += 1
					end
				end
			end
			expect(mythic / n).toBeNear(Jackpots.Rates.major.Mythical / 100, 0.002)
			expect(divine / n).toBeNear(Jackpots.Rates.major.Divine / 100, 0.001)
			expect(echoes / mythic).toBeNear(0.5, 0.06)
		end)

		it("only the outcome's own rarity changes; the Skull needs a GDE.Boss.07 challenger", function()
			local rng = Random.new(3)
			local divine, mythical = nil, nil
			for _, template in Items do
				if
					template.theme == "Jackpot"
					and template.tier == 4
					and (template.rarity == "Mythical" or template.rarity == "Divine")
				then
					if template.rarity == "Divine" then
						divine = template.id
					else
						mythical = template.id
					end
				end
			end
			expect(Rules.jackpotOutcome("GDE.Boss.07", nil, true, rng)).toBeNil()
			-- the Skull: every Divine outcome of a challenger, never without the challenge
			expect(Rules.jackpotOutcome("GDE.Boss.07", divine, true, rng)).toBe("GDE.Item.TheLastWyrmsSkull")
			expect(Rules.jackpotOutcome("GDE.Boss.07", divine, false, rng)).toBe(divine)
			-- a boss with no special entry never changes anything
			expect(Rules.jackpotOutcome("No.Boss", mythical, true, rng)).toBe(mythical)
			local seen: { [string]: boolean } = {}
			for _ = 1, 200 do
				seen[Rules.jackpotOutcome("GDE.Boss.07", mythical, false, rng) :: string] = true
			end
			expect(seen[mythical :: string]).toBe(true)
			expect(seen["GDE.Boss.0120"]).toBe(true)
		end)

		it("the eight jackpot items stay distinct: none is a special item, each outvalues its class", function()
			local jackpot = 0
			for id, template in Items do
				if template.theme == "Jackpot" and (template.rarity == "Mythical" or template.rarity == "Divine") then
					jackpot += 1
					expect(Special.ById[id]).toBeNil()
					for _, row in Special.List do
						local other = Items[row.id]
						if
							other.kind == "Valuable"
							and other.tier == template.tier
							and other.rarity == template.rarity
						then
							expect(`{row.id} {other.goldValue < template.goldValue}`).toBe(`{row.id} true`)
						end
					end
				end
			end
			expect(jackpot).toBe(8)
		end)
	end)

	describe("0.47 E special loot | secret artifacts reward their own secret", function()
		it("all 100 secrets give their bible artifact; no district-pool substitute is left", function()
			for _, secret in Exploration.Secrets do
				expect(`{secret.id} {secret.reward}`).toBe(`{secret.id} {secret.bibleReward}`)
				expect(Special.ById[secret.reward].group).toBe("SecretReward")
				expect(Special.ById[secret.reward].source).toBe(secret.id)
				expect(Rules.secretGrants(secret.id, secret.reward)[1]).toBe(secret.reward)
			end
		end)

		it("each of the 40 relics belongs to exactly one secret and is never a pool roll", function()
			local owner: { [string]: number } = {}
			for _, secret in Exploration.Secrets do
				for _, id in Rules.secretRelics(secret.id) do
					owner[id] = (owner[id] or 0) + 1
				end
			end
			local relics = 0
			for _, row in Special.List do
				if row.group == "SecretRelic" then
					relics += 1
					expect(`{row.id} {owner[row.id]}`).toBe(`{row.id} 1`)
					for poolId in LootTables.DistrictPools do
						expect(`{row.id} {poolBinds(poolId, row.id)}`).toBe(`{row.id} false`)
					end
				end
			end
			expect(relics).toBe(40)
			-- the Index of Missing Names is the M.D07.1 secret's relic
			expect(table.find(Rules.secretRelics("GDE.Secret.M.D07.1"), "GDE.Item.TheIndexofMissingNames") ~= nil).toBe(
				true
			)
		end)
	end)

	describe("0.47 E special loot | named relics' caches and events", function()
		it("a cache relic rolls at its socket's vault rate; the Mirror needs its secret", function()
			local rng = Random.new(11)
			local function never(_: string): boolean
				return false
			end
			local function always(_: string): boolean
				return true
			end
			local anchor = "GDE.Socket.A.D10.02"
			local hits = 0
			for _ = 1, 20000 do
				if Rules.cacheRelic(anchor, rng, never) then
					hits += 1
				end
			end
			local entry = Rules.cacheEntry(anchor) :: any
			expect(hits / 20000).toBeNear(Rules.chance(entry.rarity, "vault"), 0.003)
			expect(Rules.cacheRelic("GDE.Socket.None", rng, always)).toBeNil()
			for _ = 1, 2000 do
				expect(Rules.cacheRelic("GDE.Socket.A.D04.06", rng, never)).toBeNil()
			end
			local mirror = 0
			for _ = 1, 20000 do
				if Rules.cacheRelic("GDE.Socket.A.D04.06", rng, always) then
					mirror += 1
				end
			end
			expect(mirror > 0).toBe(true)
		end)

		it("event relics roll once per eligible contributor, at the major rate", function()
			local rng = Random.new(5)
			local eligible = {}
			for userId = 1, 20000 do
				table.insert(eligible, userId)
			end
			table.insert(eligible, 1) -- a duplicate is rolled once
			local won = 0
			for _, id in Rules.eventRelics("EV1:H", eligible, rng) do
				expect(id).toBe("GDE.Item.TheFirstPhoenixFeather")
				won += 1
			end
			local rarity = Items["GDE.Item.TheFirstPhoenixFeather"].rarity
			expect(won / 20000).toBeNear(Rules.chance(rarity, "major"), 0.004)
			expect(next(Rules.eventRelics("EV2:H", eligible, rng))).toBeNil()
			expect(#Rules.eventEntries("GDE.Event.M.D05")).toBe(1)
		end)
	end)

	describe("0.47 E special loot | broom items fly", function()
		local function loadBroom(carried: { any })
			local engine = Services.engine(Runtime)
			local Service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/BroomService", engine, {
				Net = Services.net(),
				FeatureFlags = {
					isEnabled = function()
						return true
					end,
				},
			})
			Service:Init({
				DataService = {
					GetData = function()
						return { OwnedBrooms = {} }
					end,
				},
				GearService = {
					Get = function()
						return 1
					end,
				},
				InventoryService = {
					GetCarried = function()
						return carried
					end,
				},
				UnlockService = {},
				RaidService = {},
				CombatService = {},
			})
			return Service
		end

		it("the broom in the bag is the one flown: tier speed scaled by its trait, its handling sent", function()
			local brooms: { any } = {}
			for _, row in Special.List do
				if row.group == "Broom" then
					table.insert(brooms, Items[row.id])
				end
			end
			for _, template in brooms do
				local Service = loadBroom({ { uid = "b1", id = template.id } })
				local flight = Service:FlightOf(Services.player(1, nil))
				local base = Brooms.List[template.tier].speed
				expect(flight.item).toBe(template.id)
				expect(flight.speed).toBeNear(base * (1 + (template.broom.speed or 0) / 100), 1e-6)
				expect(flight.turn ~= nil and flight.accel ~= nil).toBe(true)
				expect(flight.landing > 0).toBe(true)
			end
			-- without a broom item nothing changes: the best owned broom, no handling
			local Service = loadBroom({})
			local flight = Service:FlightOf(Services.player(1, nil))
			expect(flight.item).toBeNil()
			expect(flight.turn).toBeNil()
			expect(flight.landing).toBe(1)
			expect(Service:LandingScale(Services.player(1, nil))).toBe(1)
		end)
	end)

	describe("0.47 E special loot | appraisal lenses", function()
		local lenses: { any } = {}
		for _, row in Special.List do
			if row.group == "Lens" then
				table.insert(lenses, Items[row.id])
			end
		end
		table.sort(lenses, function(a, b)
			return a.appraises < b.appraises
		end)

		it("the lowest lens that covers the item's tier pays; never a lower tier", function()
			local item = { uid = "z9", id = "Val_FracturingCore" } -- tier 4
			local low = { uid = "l1", id = lenses[1].id }
			local high = { uid = "l2", id = lenses[#lenses].id }
			expect(lenses[1].appraises < 4).toBe(true)
			expect(lenses[#lenses].appraises).toBe(4)
			expect(Appraisal.lensFor({ low }, item)).toBeNil()
			expect(Appraisal.lensFor({ low, high }, item).uid).toBe("l2")
			local cheap = { uid = "z1", id = "GDE.Boss.0008" } -- a tier 1 Echo
			expect(Appraisal.lensFor({ high, low }, cheap).uid).toBe("l1")
			-- a locked lens is kept
			expect(Appraisal.lensFor({ { uid = "l3", id = lenses[1].id, lk = true } }, cheap)).toBeNil()
			-- the report names a collectible's historical set and lore
			local report = Appraisal.report(cheap)
			expect(report.collection).toBe("Perfect Echoes")
			expect(type(report.lore)).toBe("string")
		end)

		it("the real AppraisalService takes the lens instead of the fee, in one step", function()
			local echo = { uid = "e1", id = "GDE.Boss.0008" }
			local lens = { uid = "l1", id = lenses[1].id }
			local stash = { echo, lens }
			local txs: { any } = {}
			local engine = Services.engine(Runtime)
			local Service =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/AppraisalService", engine, {
					Net = Services.net(),
					FeatureFlags = {
						isEnabled = function()
							return true
						end,
					},
					PlaceInfo = {
						kind = function()
							return "Tavern"
						end,
					},
				})
			Service:Init({
				DataService = {
					GetData = function()
						return { Stash = stash }
					end,
				},
				RaidService = {
					IsInRun = function()
						return false
					end,
				},
				InventoryService = {
					GetStash = function()
						return stash
					end,
					Transact = function(_, _player, tx)
						table.insert(txs, tx)
						return true
					end,
				},
			})
			local player = Services.player(1, nil)
			local report = Service:Appraise(player, "e1", true)
			expect(report ~= nil).toBe(true)
			expect(report.fee).toBe(0)
			expect(report.lens).toBe(lenses[1].displayName)
			expect(#txs).toBe(1)
			expect(txs[1].takeUid).toBe("l1")
			expect(txs[1].spendGold).toBeNil()
			-- without a covering lens: refused, nothing taken
			stash[2] = nil
			local none, problem = Service:Appraise(player, "e1", true)
			expect(none).toBeNil()
			expect(problem).toBe("Appraisal.NoLens")
			expect(#txs).toBe(1)
		end)
	end)
end
