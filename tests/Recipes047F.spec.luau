--!strict
-- 0.47 Chapter F lane F-recipes: the recipe catalogue (bible F03,
-- Recipes_201), its gates, settlement and public / home access (FA-0.47-10),
-- the boss material sinks (OB-F-04 / OB-F-07, FA-0.47-06), the Bone sink, the
-- 0.46 Meteor benchmark, OB-F-05 and the 21 quest craft contracts.
-- Fixture: tests/fixtures/Recipes047F.json (tools/audit/recipes047f.py).

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local Recipes = Runtime.require(Shared .. "Config/Recipes047F")
	local QuestCrafts = Runtime.require(Shared .. "Config/QuestCrafts047")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Shops = Runtime.require(Shared .. "Config/Shops")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Research = Runtime.require(Shared .. "Config/Research")
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local BossMaterials = Runtime.require(Shared .. "Config/BossMaterials047")
	local GearProjects = Runtime.require(Shared .. "Config/GearProjects")
	local StationConfig = Runtime.require(Shared .. "Config/PublicStations047")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local PublicStations = Runtime.require(Shared .. "Util/PublicStations")
	local JobRules = Runtime.require(Shared .. "Util/JobRules")
	local RecipeGates = Runtime.require(Shared .. "Util/RecipeGates")
	local SchoolStudy = Runtime.require(Shared .. "Util/SchoolStudy")
	local fixture = serde.decode("json", fs.readFile("tests/fixtures/Recipes047F.json"))
	local obligations = fs.readFile("docs/audits/0.47/OBLIGATIONS.md")

	local CANONICAL_FIELDS =
		{ "access", "publicStation", "facilityTier", "research", "regionTier", "boss", "quest", "inscription" }

	-- obligation rows (id, owner, status) whose text names `id`
	local function rowsNaming(id: string): { { id: string, owner: string, status: string } }
		local out = {}
		for line in string.gmatch(obligations, "[^\n]+") do
			if string.sub(line, 1, 4) == "| OB" and string.find(line, id, 1, true) then
				local cols = string.split(line, " | ")
				table.insert(out, { id = string.sub(cols[1], 3), owner = cols[4], status = cols[6] })
			end
		end
		return out
	end
	local function openRowOwnedBy(id: string, owner: string): boolean
		for _, row in rowsNaming(id) do
			if row.status == "OPEN" and string.find(row.owner, owner, 1, true) then
				return true
			end
		end
		return false
	end
	local function bossInput(recipe: any): boolean
		for templateId in recipe.valuables or {} do
			if BossMaterials.ByItem[templateId] then
				return true
			end
		end
		return false
	end
	local workStations = {}
	for _, s in StationConfig.List do
		if s.kind ~= "Research" then
			table.insert(workStations, s.id)
		end
	end

	---------------------------------------------------------------------------
	describe("0.47 F recipes | the catalogue (F03): 36 canonical preserved, 177 bible rows", function()
		it("the 24 bible audit rows match their canonical recipe exactly; the 12 extra stay; no 0.47 field", function()
			expect(#fixture.legacy).toBe(24)
			for _, ref in fixture.legacy do
				local r = Crafting.Recipes[ref.id]
				expect(`{ref.id} {r ~= nil}`).toBe(`{ref.id} true`)
				expect(`{ref.id} {r.output} {r.count} {r.where} {r.gold or 0} {r.workshopLevel or "-"}`).toBe(
					`{ref.id} {ref.output} {ref.count} {ref.station} {ref.gold} {ref.workshopLevel or "-"}`
				)
				for material, count in ref.materials do
					expect(`{ref.id} {material} {r.materials[material]}`).toBe(`{ref.id} {material} {count}`)
				end
				for material in r.materials do
					expect(`{ref.id} {material} {ref.materials[material] ~= nil}`).toBe(`{ref.id} {material} true`)
				end
				for templateId, count in ref.valuables do
					expect(`{ref.id} {templateId} {(r.valuables or {})[templateId]}`).toBe(
						`{ref.id} {templateId} {count}`
					)
				end
			end
			expect(#fixture.extraCanonical).toBe(12)
			for _, list in { fixture.legacy, fixture.extraCanonical } do
				for _, entry in list do
					local id = if type(entry) == "table" then entry.id else entry
					local r = Crafting.Recipes[id]
					expect(`{id} {r ~= nil}`).toBe(`{id} true`)
					for _, field in CANONICAL_FIELDS do
						expect(`{id} {field} {r[field]}`).toBe(`{id} {field} nil`)
					end
					expect(r.overflow).toBeNil() -- the 0.46 stash-full refusal is unchanged
				end
			end
		end)

		it("213-id union: 201 bible rows = 24 audit + 169 built + 8 fishing baits not built; + 12 extra", function()
			expect(fixture.bibleCount).toBe(201)
			local built = 0
			for _ in fixture.recipes do
				built += 1
			end
			expect(built).toBe(169)
			expect(#fixture.blocked).toBe(8)
			expect(#Recipes.Blocked).toBe(8)
			for _, b in fixture.blocked do
				expect(Items[b.output]).toBeNil() -- FA-0.47-09: never a template, never a substitute
				expect(Crafting.Recipes[b.id]).toBeNil()
				expect(string.find(obligations, b.output, 1, true) ~= nil).toBe(true) -- OB-F-26
			end
			expect(24 + built + #fixture.blocked + #fixture.extraCanonical).toBe(213)
		end)

		it("each built recipe is its bible row: output, tier, station, inputs that resolve", function()
			for id, bible in fixture.recipes do
				local r = Crafting.Recipes[id]
				expect(`{id} {r ~= nil}`).toBe(`{id} true`)
				expect(`{id} {r.output} {r.tier} {r.where}`).toBe(`{id} {bible.output} {bible.tier} {bible.where}`)
				expect(`{id} {Items[r.output] ~= nil}`).toBe(`{id} true`)
				expect(Items[r.output].tier).toBe(r.tier)
				expect(r.facilityTier).toBe(r.tier)
				expect(r.workshopLevel).toBe(if r.where == "Workshop" and r.tier >= 3 then 2 else nil)
				expect(r.overflow).toBe(true)
				for material in r.materials do
					expect(table.find(Crafting.Materials, material) ~= nil).toBe(true)
				end
				for templateId in r.valuables or {} do
					expect(`{id} {templateId} {Items[templateId] ~= nil}`).toBe(`{id} {templateId} true`)
				end
				expect(r.research).toBe(bible.research)
				expect(r.boss).toBe(bible.boss)
				expect(r.quest).toBe(bible.quest)
				expect(r.gold).toBe(bible.gold)
			end
		end)

		it("every input is obtainable: a live source, or an OPEN row with its owner (F-professions / G)", function()
			local pending = 0
			for id, r in Crafting.Recipes do
				for templateId in r.valuables or {} do
					local t = Items[templateId]
					if t.sourcePending then
						pending += 1
						-- the Resonator Chip's commission source is G's (OB-F-50)
						local owned = openRowOwnedBy(templateId, "F-professions") or openRowOwnedBy(templateId, "G")
						expect(`{id} {templateId} {owned}`).toBe(`{id} {templateId} true`)
					end
				end
			end
			-- wave 3 (F professions) made the gather / work inputs live: pending may be 0
			expect(pending).toBeAtLeast(0)
		end)

		it("each output has a typed use (FA-0.47-05)", function()
			for _, row in Recipes.List do
				local t = Items[row.output]
				local use = if t.kind == "Consumable"
					then t.consumable ~= nil and t.consumable.effect ~= nil
					elseif t.kind == "Tool" then t.appraises ~= nil
					elseif
						t.kind == "Wand"
						or t.kind == "Trinket"
						or t.kind == "Armor"
					then true -- an equip slot (tier stats)
					elseif t.kind == "Broom" then t.broom ~= nil
					elseif t.kind == "Unlock" then t.unlockId ~= nil
					elseif t.kind == "Spell" then t.spellId ~= nil and Spells[t.spellId] ~= nil
					else false
				expect(`{row.id} {t.kind} {use}`).toBe(`{row.id} {t.kind} true`)
			end
		end)

		it("live recipes clear their output's sourcePending; the rest keep an OPEN row (no silent source)", function()
			local live, waiting = 0, 0
			for id, bible in fixture.recipes do
				local t = Items[bible.output]
				if bible.live then
					live += 1
					expect(`{bible.output} {t.sourcePending}`).toBe(`{bible.output} nil`)
					expect(Recipes.LiveOutputs[bible.output]).toBe(true)
				else
					waiting += 1
					expect(#bible.pendingInputs > 0).toBe(true)
					if t.sourcePending then
						expect(`{id} {#rowsNaming(bible.output) > 0}`).toBe(`{id} true`)
					end
				end
			end
			-- wave 3 sources move recipes from waiting to live: a floor + the fixed total
			expect(live).toBeAtLeast(90)
			expect(live + waiting).toBe(169)
			-- the newly live crafted items are Grimoire entries (versioned denominators bumped)
			for _, chapter in { "Arcana", "Artifacts", "Armory" } do
				expect(#Grimoire.ById[chapter].entries).toBe(Grimoire.ById[chapter].size)
			end
		end)

		it("job lengths follow the approved M8.22 tiers (T1 instant), not the bible candidates", function()
			for _, row in Recipes.List do
				local r = Crafting.Recipes[row.id]
				expect(JobRules.craftSeconds(r)).toBe(Crafting.TimedSeconds[r.tier] or 0)
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F recipes | public and home access (FA-0.47-10, OB-F-21 / OB-F-31)", function()
		it("tier <= 2 without boss input: public at its bible station; everything else home-only", function()
			for id, r in Crafting.Recipes do
				local bible = fixture.recipes[id]
				local publicOk = 0
				for _, stationId in workStations do
					if not PublicStations.contentBlocked(stationId, r, JobRules.recipeTier(r)) then
						publicOk += 1
						expect(PublicStations.offeredAt(r, stationId)).toBe(true)
						expect(StationConfig.ById[stationId].kind).toBe(r.where)
					end
				end
				if bible and r.tier <= StationConfig.MaxPublicTier and not bossInput(r) then
					-- its bible station + the same-kind station of the 3 other hubs [DEFAULT]
					expect(`{id} {r.access} {publicOk}`).toBe(`{id} public 4`)
					expect(r.publicStation).toBe(bible.publicStation)
					local hub = StationConfig.ById[r.publicStation].hub
					expect(PublicStations.stationIn(r, hub)).toBe(r.publicStation)
					for _, other in r.publicStations do
						expect(PublicStations.stationIn(r, StationConfig.ById[other].hub)).toBe(other)
					end
				else
					expect(`{id} {PublicStations.accessOf(r)} {publicOk}`).toBe(`{id} home 0`)
				end
			end
		end)

		it("each of the 8 public workshops / cauldrons serves at least one recipe", function()
			for _, stationId in workStations do
				local n = #PublicStations.served(stationId, Crafting.Recipes, JobRules.recipeTier)
				expect(`{stationId} {n > 0}`).toBe(`{stationId} true`)
			end
		end)

		it("tier >= 3 tome inscriptions, boss recipes and boss forges are home-only", function()
			for _, row in Recipes.List do
				if row.tier >= 3 or row.boss or row.forge then
					expect(`{row.id} {row.access}`).toBe(`{row.id} home`)
					expect(row.publicStation).toBeNil()
				end
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F recipes | gates (research, region, boss, quest, inscription)", function()
		local function facts(extra: { [string]: any }?): any
			local f = {
				researchDone = {},
				proven = 4,
				catalogued = {},
				questsDone = {},
				learned = { Fireball = true, FrostBolt = true },
				level = 80,
			}
			for k, v in extra or {} do
				f[k] = v
			end
			return f
		end

		it("36 recipes are known only once their bible research is done (ids from Research_100)", function()
			local bibleResearch = {}
			for _, id in fixture.researchIds do
				bibleResearch[id] = true
			end
			local gated, anyRuntime = 0, false
			for researchId in Research.ById do
				if string.sub(researchId, 1, 13) == "GDE.Research." then
					anyRuntime = true
				end
			end
			for id, bible in fixture.recipes do
				if bible.research then
					gated += 1
					expect(bibleResearch[bible.research]).toBe(true)
					if anyRuntime then -- once the research lane's defs are merged, every id resolves
						expect(`{id} {Research.ById[bible.research] ~= nil}`).toBe(`{id} true`)
					end
					local r = Crafting.Recipes[id]
					expect(RecipeGates.blocked(r, facts())).toBe("Recipes047.NeedsResearch")
					expect(RecipeGates.known(r, facts())).toBe(false)
					local done = facts({ researchDone = { [bible.research] = true } })
					expect(RecipeGates.known(r, done)).toBe(true)
				end
			end
			expect(gated).toBe(31) -- + 5 on the fishing baits (not built) = the bible's 36
		end)

		it("region tier: tier 1 is open; tier N needs an extraction from a tier N region", function()
			local t1 = Crafting.Recipes["GDE.Recipe.005"]
			expect(RecipeGates.blocked(t1, facts({ proven = 0 }))).toBeNil()
			local t2 = Crafting.Recipes["GDE.Recipe.002"]
			local f = facts({ proven = 1, researchDone = { [t2.research] = true } })
			local why, args = RecipeGates.blocked(t2, f)
			expect(why).toBe("Recipes047.NeedsRegion")
			expect(args.tier).toBe(2)
			f.proven = 2
			expect(RecipeGates.blocked(t2, f)).toBeNil()
		end)

		it("the 12 bible boss recipes need their boss catalogued and the chronicle GDE.Quest.Region.A.2", function()
			local n = 0
			for id, bible in fixture.recipes do
				if bible.boss then
					n += 1
					local r = Crafting.Recipes[id]
					expect(r.quest).toBe("GDE.Quest.Region.A.2")
					expect(bossInput(r)).toBe(true)
					expect(RecipeGates.blocked(r, facts())).toBe("Recipes047.NeedsBoss")
					local f = facts({ catalogued = { [`Enemy:{r.boss}`] = true } })
					expect(RecipeGates.blocked(r, f)).toBe("Recipes047.NeedsQuest")
					f.questsDone[r.quest] = true
					expect(RecipeGates.blocked(r, f)).toBeNil()
				end
			end
			expect(n).toBe(12)
		end)

		it(
			"21 tome inscriptions: first learning needs starter + lesson + proof and pays more; known = replacement",
			function()
				local n = 0
				for _, row in Recipes.List do
					local ins = row.inscription
					if ins then
						n += 1
						local r = Crafting.Recipes[row.id]
						expect(r.output).toBe(`Spell_{ins.spell}`)
						expect(Items[r.output].spellId).toBe(ins.spell)
						expect(ins.firstGold > ins.knownGold).toBe(true)
						-- known spell: the replacement fee, no first-learning gates
						local known = facts({ learned = { [ins.spell] = true }, level = 1, proven = 0 })
						expect(RecipeGates.blocked(r, known)).toBeNil()
						expect(RecipeGates.fee(r, known)).toBe(ins.knownGold)
						-- first learning
						local first = facts({ learned = {} })
						expect(RecipeGates.blocked(r, first)).toBe("Recipes047.NeedsStarter")
						first.learned[ins.starter] = true
						expect(RecipeGates.fee(r, first)).toBe(ins.firstGold)
						first.level = SchoolStudy.lessonLevel(r.tier) - 1
						expect(RecipeGates.blocked(r, first)).toBe("Recipes047.NeedsLesson")
						first.level = SchoolStudy.lessonLevel(r.tier)
						first.proven = SchoolStudy.proofTier(r.tier) - 1
						expect(RecipeGates.blocked(r, first)).toBe("Recipes047.NeedsRegion")
						first.proven = r.tier
						expect(RecipeGates.blocked(r, first)).toBeNil()
						-- no sale arbitrage: the cheapest crafted tome costs more than a merchant pays
						expect(ins.knownGold >= Items[r.output].goldValue * Shops.MerchantSpellShare).toBe(true)
					end
				end
				expect(n).toBe(21)
			end
		)

		it("canonical recipes have no gate and cost exactly their gold", function()
			for _, ref in fixture.legacy do
				local r = Crafting.Recipes[ref.id]
				expect(RecipeGates.blocked(r, facts({ learned = {}, level = 1, proven = 0 }))).toBeNil()
				expect(RecipeGates.fee(r, facts())).toBe(r.gold or 0)
			end
		end)
	end)

	---------------------------------------------------------------------------
	-- the real InventoryService + CraftingService
	local function harness(opts: { [string]: any }?): any
		local o = opts or {}
		local data = Saves.ByVersion[29]()
		data.Stash = {}
		for _, item in o.stash or {} do -- a copy: the caller may reuse its list
			table.insert(data.Stash, table.clone(item))
		end
		data.StashSlots = o.slots or 50
		data.Gold = o.gold or 10000
		data.Level = o.level or 80
		data.Materials = { Cloth = 50, Metal = 50, Glass = 50, Wood = 50, Gem = 50, Bone = 50, Essence = 50 }
		data.House = {
			Tier = o.houseTier or 4,
			Buildings = {},
			Furniture = { Seat = "", Wall = "", Light = "", Floor = "" },
		}
		data.Research = { Done = o.research or {}, Queue = {} }
		data.Study = { Active = false, Proven = o.proven or 4 }
		data.Grimoire = o.grimoire or {}
		data.Quests = { Active = {}, Done = o.quests or {} }
		data.Spellbook = { Learned = o.learned or { Fireball = 0 }, Starter = "" }
		data.Crafting = { Jobs = {}, Tracked = {} }
		data.Recovery = { Inbox = {} }
		data.TestBuildings = o.buildings or { WandWorkshop = 2, CauldronHut = 1 }
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(1, fakes.Players)
		table.insert(fakes.Players.list, player)
		local now = 1000
		local dataService = {
			GetData = function(_, p)
				return if p == player then data else nil
			end,
			IsLoaded = function()
				return true
			end,
			GetGold = function()
				return data.Gold
			end,
			TrySpendGold = function(_, _, amount)
				if data.Gold < amount then
					return false
				end
				data.Gold -= amount
				return true
			end,
			AddGold = function(_, _, amount)
				data.Gold += amount
				return true, amount
			end,
			IsUsingMock = function()
				return false
			end,
			OnLoaded = function() end,
		}
		local net = Services.net()
		local modules: { [string]: any } = {
			Net = net,
			FeatureFlags = {
				isEnabled = function()
					return false
				end,
			},
			PlaceInfo = {
				kind = function()
					return o.place or "Neighborhood"
				end,
				neighborhoodId = function()
					return o.here or "H.HOME"
				end,
			},
			RateLimit = {
				new = function()
					return function()
						return true
					end
				end,
			},
			Clock = {
				now = function()
					return now
				end,
			},
			PublicStationReach = {
				distance = function()
					return 2
				end,
			},
		}
		local Inventory = Services.load(Runtime, Server .. "Services/Common/InventoryService", env, modules)
		Inventory:Init({ DataService = dataService })
		local Crafter = Services.load(Runtime, Server .. "Services/Common/CraftingService", env, modules)
		Crafter:Init({
			DataService = dataService,
			InventoryService = Inventory,
			RaidService = {
				IsInRun = function()
					return false
				end,
				CountStat = function() end,
			},
			UnlockService = { CollectFromStash = function() end },
			BuildingService = {
				GetLevel = function(_, _, building: string)
					return data.TestBuildings[building] or 0
				end,
			},
		})
		Crafter:Start()
		return {
			data = data,
			player = player,
			net = net,
			Crafter = Crafter,
			craft = function(id: string)
				net.get("RequestCraft").OnServerEvent:Fire(player, id)
			end,
			claim = function(facility: string)
				net.get("RequestCraftClaim").OnServerEvent:Fire(player, facility)
			end,
			advance = function(seconds: number)
				now += seconds
			end,
			count = function(templateId: string): number
				local n = 0
				for _, item in data.Stash do
					if item.id == templateId then
						n += 1
					end
				end
				return n
			end,
			lastNotify = function(): string?
				for i = #net.sent, 1, -1 do
					if net.sent[i].remote == "Notify" then
						return net.sent[i].args[1]
					end
				end
				return nil
			end,
		}
	end
	local function stack(templateId: string, n: number, prefix: string?): { any }
		local out = {}
		for i = 1, n do
			table.insert(out, { uid = `{prefix or "in"}{i}`, id = templateId, tier = Items[templateId].tier })
		end
		return out
	end
	local function join(...: { any }): { any }
		local out = {}
		for _, list in { ... } do
			for _, v in list do
				table.insert(out, v)
			end
		end
		return out
	end

	describe("0.47 F recipes | settlement (real CraftingService + InventoryService)", function()
		-- GDE.Recipe.005: Aldermark Clarity Tea, Cauldron T1 (instant), 2 Lamplark Soap Root + 1 Glass + 4 g
		local TEA = "GDE.Recipe.005"
		local tea = Crafting.Recipes[TEA]

		it("an instant craft debits inputs + fee atomically and creates the output with a fresh UID", function()
			local h = harness({ stash = stack("GDE.Material.0138", 3) })
			h.craft(TEA)
			expect(h.count(tea.output)).toBe(1)
			expect(h.count("GDE.Material.0138")).toBe(1)
			expect(h.data.Materials.Glass).toBe(49)
			expect(h.data.Gold).toBe(10000 - tea.gold)
			local made
			for _, item in h.data.Stash do
				if item.id == tea.output then
					made = item
				end
			end
			expect(type(made.uid)).toBe("string")
			expect(string.sub(made.uid, 1, 2) ~= "in").toBe(true)
		end)

		it("missing inputs: refused, nothing taken, no output", function()
			local h = harness({ stash = stack("GDE.Material.0138", 1) })
			h.craft(TEA)
			expect(h.count(tea.output)).toBe(0)
			expect(h.count("GDE.Material.0138")).toBe(1)
			expect(h.data.Gold).toBe(10000)
			expect(h.data.Materials.Glass).toBe(50)
		end)

		it("a full stash: a canonical recipe still refuses exactly as in 0.46 (no overflow field)", function()
			-- Lockpicks (Tavern, 3 picks for 3 Metal) would grow a full stash: refused, nothing taken.
			-- A 0.47 instant recipe never grows the stash (it uses at least as many stash items as it
			-- makes); its timed claim is where the owner overflow acts (next test).
			local c = harness({ stash = stack("Wand_Willow", 2, "w"), place = "Tavern" })
			c.data.StashSlots = #c.data.Stash
			c.craft("Lockpicks")
			expect(c.count("Tool_Lockpick")).toBe(0)
			expect(c.data.Materials.Metal).toBe(50)
			expect(#c.data.Recovery.Inbox).toBe(0)
			expect(c.lastNotify()).toBe(Strings.en["Crafting.YourStashIsFull"])
		end)

		it("a timed job pays at start, claims once (no duplicate on retry), and overflows to the inbox", function()
			local id
			for _, row in Recipes.List do
				if row.tier == 2 and not row.research and not row.inscription and row.where == "Workshop" then
					id = row.id
					break
				end
			end
			local r = Crafting.Recipes[id]
			local stash = {}
			for templateId, n in r.valuables or {} do
				stash = join(stash, stack(templateId, n, templateId))
			end
			local h = harness({ stash = join(stash, stack("Wand_Willow", 2, "f")) })
			h.craft(id)
			expect(h.data.Crafting.Jobs.Workshop.Recipe).toBe(id)
			expect(h.data.Gold).toBe(10000 - (r.gold or 0))
			expect(h.count(r.output)).toBe(0)
			h.claim("Workshop") -- not finished yet
			expect(h.count(r.output)).toBe(0)
			h.advance(Crafting.TimedSeconds[2])
			h.data.StashSlots = #h.data.Stash -- full by now: the paid job overflows, never lost
			h.claim("Workshop")
			h.claim("Workshop")
			expect(#h.data.Recovery.Inbox).toBe(r.count)
			expect(h.data.Crafting.Jobs.Workshop).toBeNil()
		end)

		it("the service enforces the gates: research unknown -> refused, nothing taken", function()
			local id = "GDE.Recipe.002" -- research GDE.Research.001
			local r = Crafting.Recipes[id]
			local h = harness({ stash = stack("GDE.Item.BondingLacquer", 2) })
			h.craft(id)
			expect(h.data.Crafting.Jobs.Cauldron).toBeNil()
			expect(h.count("GDE.Item.BondingLacquer")).toBe(2)
			expect(h.data.Gold).toBe(10000)
			local ok = harness({ stash = stack("GDE.Item.BondingLacquer", 2), research = { r.research } })
			ok.craft(id)
			expect(ok.data.Crafting.Jobs.Cauldron.Recipe).toBe(id)
		end)

		it("home: the facility tier must reach the recipe tier (M8.17)", function()
			local t3
			for _, row in Recipes.List do
				if row.tier == 3 and not row.research and not row.boss and not row.inscription then
					t3 = row
					break
				end
			end
			local stash = {}
			for templateId, n in t3.valuables or {} do
				stash = join(stash, stack(templateId, n, templateId))
			end
			local low = harness({ stash = stash, houseTier = 2, here = "M.HOME" })
			low.craft(t3.id) -- a tier 2 house can't run a tier 3 recipe
			expect(low.data.Crafting.Jobs[t3.where]).toBeNil()
			expect(low.data.Gold).toBe(10000)
			expect(string.find(low.lastNotify() or "", "facility tier 3", 1, true) ~= nil).toBe(true)
			local ok = harness({ stash = stash, houseTier = 3, here = "M.HOME" })
			ok.craft(t3.id)
			expect(ok.data.Crafting.Jobs[t3.where].Recipe).toBe(t3.id)
		end)

		it("public station: no house at all, the tea is made at SP.Public.H.Cauldron; tier 3 is refused", function()
			local h = harness({ stash = stack("GDE.Material.0138", 2), houseTier = 0, buildings = {} })
			h.craft(TEA)
			expect(h.count(tea.output)).toBe(1)
			local t3
			for _, row in Recipes.List do
				if row.tier == 3 and not row.research and not row.boss and not row.inscription then
					t3 = row
					break
				end
			end
			local stash = {}
			for templateId, n in t3.valuables or {} do
				stash = join(stash, stack(templateId, n, templateId))
			end
			local home = harness({ stash = stash, houseTier = 0, buildings = {} })
			home.craft(t3.id)
			expect(home.data.Crafting.Jobs[StationConfig.JobSlot]).toBeNil()
			expect(home.data.Crafting.Jobs[t3.where]).toBeNil()
			expect(home.data.Gold).toBe(10000)
		end)

		it("an inscription charges the first-learning fee, then the known-replacement fee", function()
			local id = "SP.Recipe.Coalbrand"
			local r = Crafting.Recipes[id]
			local stash = {}
			for templateId, n in r.valuables do
				stash = join(stash, stack(templateId, n, templateId))
			end
			local first = harness({ stash = stash })
			first.craft(id)
			expect(first.data.Crafting.Jobs.Workshop.Recipe).toBe(id)
			expect(first.data.Gold).toBe(10000 - r.inscription.firstGold)
			local known = harness({ stash = stash, learned = { Fireball = 0, Coalbrand = 0 } })
			known.craft(id)
			expect(known.data.Gold).toBe(10000 - r.inscription.knownGold)
			local noStarter = harness({ stash = stash, learned = {} })
			noStarter.craft(id)
			expect(noStarter.data.Crafting.Jobs.Workshop).toBeNil()
			expect(noStarter.data.Gold).toBe(10000)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F recipes | boss materials (OB-F-04 / OB-F-07, FA-0.47-06)", function()
		it("each of the 32 boss materials has an exclusive consumer of its own boss, by template, home-only", function()
			local users: { [string]: { string } } = {}
			for id, r in Crafting.Recipes do
				for templateId in r.valuables or {} do
					local m = BossMaterials.ByItem[templateId]
					if m then
						users[templateId] = users[templateId] or {}
						table.insert(users[templateId], id)
						expect(`{id} {r.boss}`).toBe(`{id} {m.boss}`) -- its own boss only
						expect(PublicStations.accessOf(r)).toBe("home")
						expect(r.materials[templateId]).toBeNil() -- never a Materials counter
					end
				end
			end
			local forges = 0
			for _, m in BossMaterials.List do
				local list = users[m.item] or {}
				expect(`{m.item} {#list > 0}`).toBe(`{m.item} true`)
				if m.gap then
					expect(#list).toBe(1)
					local forge = Crafting.Recipes[list[1]]
					expect(forge.forge).toBe(m.item)
					forges += 1
				else
					expect(#list).toBe(#m.masterworks)
				end
			end
			expect(forges).toBe(28)
		end)

		it("a forge makes its own boss's piece of the same tier (Core -> Focus, Plate -> Wardcoat)", function()
			for _, row in Recipes.List do
				if row.forge then
					local m = BossMaterials.ByItem[row.forge]
					local out = Items[row.output]
					expect(`{row.id} {out.kind}`).toBe(`{row.id} {if m.role == "Core" then "Wand" else "Armor"}`)
					expect(string.find(out.trait, if m.role == "Core" then "%.Focus$" else "%.Wardcoat$") ~= nil).toBe(
						true
					)
					expect(out.tier).toBe(row.tier)
					expect(row.valuables[row.forge]).toBe(3)
				end
			end
		end)

		it("a forge takes the material from the stash and fails without it", function()
			local id = "BossForge_WeirBell_Focus"
			local r = Crafting.Recipes[id]
			local core = r.forge
			local none = harness({ grimoire = { ["Enemy:H.B1"] = true } })
			none.craft(id)
			expect(none.count(r.output)).toBe(0)
			expect(none.data.Gold).toBe(10000)
			local unverified = harness({ stash = stack(core, 3) })
			unverified.craft(id) -- the boss is not catalogued
			expect(unverified.count(core)).toBe(3)
			local h = harness({ stash = stack(core, 4), grimoire = { ["Enemy:H.B1"] = true } })
			h.craft(id)
			expect(h.count(r.output)).toBe(1)
			expect(h.count(core)).toBe(1)
			expect(h.data.Gold).toBe(10000 - r.gold)
		end)

		it("the C02 masterwork projects resolve to their bible recipe (output, component, chronicle)", function()
			for _, project in GearProjects.List do
				local r = Crafting.Recipes[project.recipe]
				expect(`{project.id} {r ~= nil}`).toBe(`{project.id} true`)
				expect(project.output).toBe(r.output)
				expect(r.valuables[project.trophy]).toBe(project.trophyCount)
				expect(project.quest).toBe(r.quest)
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F recipes | Bone sink, Meteor benchmark, OB-F-05", function()
		it(
			"legacy Bone has a live sink (boss Wardcoat forges); the bible's own Bone recipes are accounted for",
			function()
				local live = 0
				for _, row in Recipes.List do
					if (row.materials.Bone or 0) > 0 then
						local ok = true
						for templateId in row.valuables or {} do
							if Items[templateId].sourcePending then
								ok = false
							end
						end
						if ok then
							live += 1
						end
					end
				end
				expect(live).toBeAtLeast(1)
				-- GDE.Recipe.029 / 051 are fishing baits (FA-0.47-09); 141's gather input is live
				-- since F professions (OB-F-22 closed)
				local blockedIds = {}
				for _, b in fixture.blocked do
					blockedIds[b.id] = true
				end
				expect(blockedIds["GDE.Recipe.029"] and blockedIds["GDE.Recipe.051"]).toBe(true)
				expect(Crafting.Recipes["GDE.Recipe.141"].materials.Bone).toBe(2)
				expect(fixture.recipes["GDE.Recipe.141"].live).toBe(true)
			end
		)

		it("the 0.46 Meteor recipe is unchanged", function()
			local r = Crafting.Recipes.StarforgedMeteor
			expect(`{r.output} {r.count} {r.where} {r.gold} {r.workshopLevel} {r.valuables.Val_StarShard}`).toBe(
				"Spell_Meteor 1 Workshop 1500 2 5"
			)
			expect(r.materials.Essence).toBe(12)
			expect(r.materials.Gem).toBe(4)
		end)

		it("OB-F-05 / OB-F-33: 0014-0017 have their bible recipes and no stand-in offer remains", function()
			local recipeOf = {
				["GDE.Utility.0014"] = "GDE.Recipe.003",
				["GDE.Utility.0015"] = "GDE.Recipe.004",
				["GDE.Utility.0016"] = "GDE.Recipe.005",
				["GDE.Utility.0017"] = "GDE.Recipe.006",
			}
			for item, id in recipeOf do
				expect(Crafting.Recipes[id].output).toBe(item)
			end
			for item in recipeOf do
				expect(Shops.Vendor047ById.Tavern[item]).toBeNil()
				-- OB-F-33 closed: the recipe output is live (its inputs have a live source)
				expect(`{item} {Recipes.LiveOutputs[item] == true}`).toBe(`{item} true`)
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F recipes | the 21 quest craft contracts (Quest_Craft_21)", function()
		local catalog = serde.decode("json", fs.readFile("content/0.4.2/catalog/quests.json"))
		local questsById = {}
		for _, q in (if catalog.quests then catalog.quests else catalog) :: { any } do
			questsById[q.id] = q
		end

		it("each maps onto its existing quest: exact binding, count and anchors", function()
			expect(#QuestCrafts.List).toBe(21)
			for _, c in QuestCrafts.List do
				local q = questsById[c.quest]
				expect(`{c.quest} {q ~= nil}`).toBe(`{c.quest} true`)
				local anchors = {}
				for _, req in q.objective.requirements do
					if req.source == "craft.complete" then
						expect(req.recipeBinding).toBe(c.binding)
						table.insert(anchors, req.anchorId)
					end
				end
				expect(`{c.quest} {table.concat(anchors, ",")}`).toBe(`{c.quest} {table.concat(c.anchors, ",")}`)
				expect(#anchors).toBe(c.count)
			end
			local source = fs.readFile("src/server/Util/AuthoredFieldQuests.luau")
			expect(string.find(source, "Shared.Config.QuestCrafts047", 1, true) ~= nil).toBe(true)
		end)

		it("the output is quest custody: exact input, one per requirement, no duplicate, never an item", function()
			local h = harness()
			local c = QuestCrafts.ByQuest["SIDE.007"]
			local req = { id = "SIDE.007.V1", recipeBinding = c.binding, label = "memorial impression 1" }
			local active: any = { custody = {} }
			expect(h.Crafter:FinishFieldRecipe(active, req, c.input)).toBeNil() -- no input collected
			active.custody["SIDE.007.V1.material"] = { recipe = "SIDE.014.recipe", label = c.input, uid = "p" }
			expect(h.Crafter:FinishFieldRecipe(active, req, c.input)).toBeNil() -- wrong quest's packet
			active.custody["SIDE.007.V1.material"] = { recipe = c.binding, label = "waxed cloth", uid = "p" }
			expect(h.Crafter:FinishFieldRecipe(active, req, c.input)).toBeNil() -- wrong input
			active.custody["SIDE.007.V1.material"] = { recipe = c.binding, label = c.input, uid = "p" }
			local out = h.Crafter:FinishFieldRecipe(active, req, c.input)
			expect(out.recipe).toBe(c.binding)
			expect(out.label).toBe(req.label)
			expect(active.custody["SIDE.007.V1.material"]).toBeNil() -- the input is used up
			-- a repeat finds no input left: no second output, the first one stays
			expect(h.Crafter:FinishFieldRecipe(active, req, c.input)).toBeNil()
			expect(active.custody["SIDE.007.V1.output"].uid).toBe(out.uid)
			expect(Items[out.label]).toBeNil() -- not an item template: unsaleable, not in the stash
			expect(#h.data.Stash).toBe(0)
		end)
	end)

	describe("0.47 F recipes | strings", function()
		it("every refusal and label has its text", function()
			for _, key in
				{
					"Recipes047.NeedsResearch",
					"Recipes047.NeedsRegion",
					"Recipes047.NeedsBoss",
					"Recipes047.NeedsQuest",
					"Recipes047.NeedsStarter",
					"Recipes047.NeedsLesson",
					"Recipes047.NeedsFacilityTier",
					"Ui.CraftingWindow.FirstLearning",
					"Ui.CraftingWindow.Research",
				}
			do
				expect(`{key} {type(Strings.en[key])}`).toBe(`{key} string`)
			end
		end)
	end)
end
