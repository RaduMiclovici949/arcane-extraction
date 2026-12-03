--!strict
-- 0.47 Chapter B01 deep expeditions + B05 treasure trails, journal and kit
-- templates: config bound to the real catalog, receipt keys, the pure stage
-- machine, trail validity / puzzles and presets that stay three.

local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Deep = Runtime.require(Shared .. "Config/DeepExpeditions")
	local Kits = Runtime.require(Shared .. "Config/KitTemplates")
	local Expedition = Runtime.require(Shared .. "Config/Expedition")
	local Items = Runtime.require(Shared .. "Config/Items")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Regions = Runtime.require(Shared .. "Config/Regions")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Trails = Runtime.require("ServerScriptService/Server/Config/TreasureTrails")
	local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
	local DeepRoute = Runtime.require("ServerScriptService/Server/Util/DeepRoute")
	local TreasureHunt = Runtime.require("ServerScriptService/Server/Util/TreasureHunt")
	local ReceiptLedger = Runtime.require("ServerScriptService/Server/Util/ReceiptLedger")
	local StorageRules = Runtime.require("ServerScriptService/Server/Util/StorageRules")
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

	local function districtRegion(id: string): string?
		for regionId, region in Catalog.Regions do
			for _, district in region.districts do
				if district.id == id then
					return regionId
				end
			end
		end
		return nil
	end
	local function regionPools(regionId: string): { [string]: boolean }
		local out = {}
		for _, pool in Catalog.Regions[regionId].lootPools do
			out[pool.id] = true
		end
		return out
	end

	describe("0.47 B01 | deep expeditions bound to the authored world", function()
		it("12 optional routes, 3 per region, 3 stages each, flag off by default", function()
			expect(#Deep.Routes).toBe(12)
			local perRegion: { [string]: number } = {}
			for _, route in Deep.Routes do
				perRegion[route.region] = (perRegion[route.region] or 0) + 1
				expect(#route.stages).toBe(3)
				expect(Regions.ById[route.region] ~= nil).toBe(true)
			end
			for _, id in { "H", "S", "M", "A" } do
				expect(perRegion[id]).toBe(3)
			end
			expect(Features.Flags.DeepExpeditions.default).toBe(false)
			expect(Features.Flags.TreasureTrails.default).toBe(false)
		end)

		it("every stage maps to a real catalog district and anchor of its route's region", function()
			local kinds: { [string]: number } = {}
			local problems = {}
			for _, route in Deep.Routes do
				for index, stage in route.stages do
					local label = `{route.id}#{index}`
					local anchor = Catalog.Anchors[stage.anchor]
					if districtRegion(stage.district) ~= route.region then
						table.insert(problems, `{label}: district {stage.district}`)
					end
					if not anchor or anchor.site ~= stage.district then
						table.insert(problems, `{label}: anchor {stage.anchor}`)
					end
					if World.anchorPosition(stage.anchor) == nil then
						table.insert(problems, `{label}: anchor has no layout position`)
					end
					if stage.interaction == "deliver" then
						local target = stage.deliverTo and Catalog.Anchors[stage.deliverTo]
						if not target or target.site ~= stage.district or stage.deliverTo == stage.anchor then
							table.insert(problems, `{label}: deliverTo {stage.deliverTo}`)
						end
					end
					if stage.interaction == "defeat" then
						local lives = false
						for _, enemy in Catalog.Enemies do
							lives = lives or enemy.habitat == stage.district
						end
						if not lives then
							table.insert(problems, `{label}: no authored creature lives in {stage.district}`)
						end
					end
					-- the bible site / event ids name the same district
					if not string.find(stage.bibleSite, stage.district, 1, true) then
						table.insert(problems, `{label}: bible site {stage.bibleSite}`)
					end
					if not LootTables.Containers[stage.container] then
						table.insert(problems, `{label}: container {stage.container}`)
					end
					if not regionPools(route.region)[stage.regionalPool] then
						table.insert(problems, `{label}: pool {stage.regionalPool}`)
					end
					kinds[stage.interaction] = (kinds[stage.interaction] or 0) + 1
				end
			end
			expect(table.concat(problems, "\n")).toBe("")
			-- distinct existing interactions, all four used
			for _, kind in { "search", "repair", "deliver", "defeat" } do
				expect((kinds[kind] or 0) >= 1).toBe(true)
			end
		end)

		it("receipt keys are valid, unique per stage and per run", function()
			local runA = "0F8FAD5B-D9CB-469F-A165-70867728950E"
			local runB = "7C9E6679-7425-40DE-944B-E07FC1F90AE7"
			local seen: { [string]: boolean } = {}
			for _, route in Deep.Routes do
				for _, stage in route.stages do
					for _, run in { runA, runB } do
						local key = DeepRoute.receiptKey(run, stage.receipt)
						expect(ReceiptLedger.validKey(key)).toBe(true)
						expect(seen[key] == nil).toBe(true)
						seen[key] = true
					end
				end
			end
			expect(ReceiptLedger.budget(Deep.ReceiptKind) >= 1000).toBe(true)
			expect(ReceiptLedger.retention(Deep.ReceiptKind)).toBe(7 * 24 * 3600)
			-- trail receipts never collide with deep ones
			expect(ReceiptLedger.validKey(TreasureHunt.trailReceipt(Trails.Trails[1].id))).toBe(true)
		end)
	end)

	describe("0.47 B01 | DeepRoute stage machine (pure)", function()
		local route = Deep.ById["GDE.DeepRoute.H.1"]
		local fake = {
			id = "T",
			region = "H",
			stages = {
				{ interaction = "search", receipt = "T.1" },
				{ interaction = "repair", receipt = "T.2" },
				{ interaction = "deliver", receipt = "T.3" },
			},
		}
		local ctx = { enabled = true, inRun = true, police = false, regionId = "H", startedThisRun = 0, perRun = 1 }

		it("start: opt-in only in a run of the route's region, once per run, never on Watch duty", function()
			expect((DeepRoute.canStart(route, ctx))).toBe(true)
			local function with(changes: { [string]: any }): boolean
				local copy = table.clone(ctx)
				for key, value in changes do
					copy[key] = value
				end
				return (DeepRoute.canStart(route, copy))
			end
			expect(with({ enabled = false })).toBe(false)
			expect(with({ inRun = false })).toBe(false)
			expect(with({ police = true })).toBe(false)
			expect(with({ regionId = "S" })).toBe(false)
			expect(with({ startedThisRun = 1 })).toBe(false)
			expect((DeepRoute.canStart(nil, ctx))).toBe(false)
		end)

		it("advance: each stage needs its own interaction; choice between stages", function()
			local state = DeepRoute.new("T", 0)
			expect(DeepRoute.act(state, fake, "repair", 3)).toBe(false) -- wrong action
			expect(DeepRoute.act(state, fake, "search", 3)).toBe(true)
			expect(state.status).toBe("Choice")
			expect(state.cleared).toBe(1)
			expect(DeepRoute.act(state, fake, "search", 3)).toBe(false) -- nothing while choosing
			expect(DeepRoute.advance(state, fake)).toBe(true)
			expect(state.stage).toBe(2)
			expect(DeepRoute.act(state, fake, "repair", 3)).toBe(false)
			expect(DeepRoute.act(state, fake, "repair", 3)).toBe(false)
			expect(DeepRoute.act(state, fake, "repair", 3)).toBe(true)
			expect(DeepRoute.advance(state, fake)).toBe(true)
			expect(DeepRoute.act(state, fake, "deliver", 3)).toBe(false) -- nothing carried yet
			expect(DeepRoute.act(state, fake, "take", 3)).toBe(false)
			expect(state.carrying).toBe(true)
			expect(DeepRoute.act(state, fake, "deliver", 3)).toBe(true)
			expect(state.status).toBe("Done")
			expect(DeepRoute.advance(state, fake)).toBe(false)
			expect(state.cleared).toBe(3)
		end)

		it("extract pays every cleared stage once; a second settle pays nothing", function()
			local state = DeepRoute.new("T", 0)
			DeepRoute.act(state, fake, "search", 3)
			local pay = DeepRoute.settle(state, "Extracted")
			expect(#pay).toBe(1)
			expect(pay[1]).toBe(1)
			expect(state.status).toBe("Settled")
			expect(#DeepRoute.settle(state, "Extracted")).toBe(0)
		end)

		it("death, arrest or a safe return lose the uncashed credit", function()
			for _, outcome in { "Died", "Arrested", "Returned" } do
				local state = DeepRoute.new("T", 0)
				DeepRoute.act(state, fake, "search", 3)
				DeepRoute.advance(state, fake)
				DeepRoute.act(state, fake, "repair", 1)
				expect(state.cleared).toBe(2)
				expect(#DeepRoute.settle(state, outcome)).toBe(0)
				expect(state.status).toBe("Lost")
				expect(#DeepRoute.settle(state, "Extracted")).toBe(0)
			end
		end)

		it("abandon keeps cleared stages (paid on extraction) and drops partial progress", function()
			local state = DeepRoute.new("T", 0)
			DeepRoute.act(state, fake, "search", 3)
			DeepRoute.advance(state, fake)
			DeepRoute.act(state, fake, "repair", 3)
			expect(state.progress).toBe(1)
			expect(DeepRoute.abandon(state)).toBe(true)
			expect(state.progress).toBe(0)
			expect(DeepRoute.act(state, fake, "repair", 1)).toBe(false)
			expect(DeepRoute.abandon(state)).toBe(false)
			expect(#DeepRoute.settle(state, "Extracted")).toBe(1)
		end)

		it("the local hazard escalates with every stage", function()
			local last = { damage = 0, period = math.huge, radius = 0 }
			for stage = 1, 3 do
				local h = DeepRoute.hazard(Deep.Hazard, stage)
				expect(h.damage > last.damage).toBe(true)
				expect(h.period < last.period).toBe(true)
				expect(h.radius > last.radius).toBe(true)
				last = h
			end
		end)
	end)

	describe("0.47 B05 | authored treasure trails", function()
		it("40 trails, ten per region, at least 3 clues on real anchors, steps 60-200 studs", function()
			expect(#Trails.Trails).toBe(40)
			local perRegion: { [string]: number } = {}
			local problems = {}
			local kindsUsed: { [string]: boolean } = {}
			for _, trail in Trails.Trails do
				perRegion[trail.region] = (perRegion[trail.region] or 0) + 1
				if not Regions.ById[trail.region] or districtRegion(trail.home) ~= trail.region then
					table.insert(problems, `{trail.id}: region / home`)
				end
				if not regionPools(trail.region)[trail.regionalPool] then
					table.insert(problems, `{trail.id}: pool`)
				end
				if #trail.clues < TreasureHunt.Stages then
					table.insert(problems, `{trail.id}: {#trail.clues} clues`)
				end
				local kinds: { [string]: boolean } = {}
				local distinct = 0
				local last: Vector3? = nil
				for index, clue in trail.clues do
					local anchor = Catalog.Anchors[clue.anchor]
					local at = World.anchorPosition(clue.anchor)
					if not anchor or anchor.site ~= clue.district or anchor.label ~= clue.landmark or not at then
						table.insert(problems, `{trail.id}#{index}: anchor {clue.anchor}`)
					elseif districtRegion(clue.district) ~= trail.region then
						table.insert(problems, `{trail.id}#{index}: other region`)
					end
					if not table.find(TreasureHunt.PuzzleKinds, clue.puzzle) then
						table.insert(problems, `{trail.id}#{index}: puzzle {clue.puzzle}`)
					end
					if clue.puzzle == "ordered" then
						if not clue.order or #clue.order ~= 3 then
							table.insert(problems, `{trail.id}#{index}: order`)
						end
						for _, symbol in clue.order or {} do
							if Strings.en[`TreasureTrail.Symbol{symbol}`] == nil then
								table.insert(problems, `{trail.id}#{index}: symbol {symbol}`)
							end
						end
					end
					if not kinds[clue.puzzle] then
						distinct += 1
					end
					kinds[clue.puzzle] = true
					kindsUsed[clue.puzzle] = true
					if last and at and not TreasureHunt.validStep(last, at) then
						table.insert(problems, `{trail.id}#{index}: step {math.floor((at - last).Magnitude)}`)
					end
					last = at
				end
				if distinct < 2 then
					table.insert(problems, `{trail.id}: one puzzle kind only`)
				end
			end
			expect(table.concat(problems, "\n")).toBe("")
			for _, id in { "H", "S", "M", "A" } do
				expect(perRegion[id]).toBe(10)
			end
			for _, kind in TreasureHunt.PuzzleKinds do
				expect(kindsUsed[kind] == true).toBe(true)
			end
			-- a trail needs at least one WorldClock day + night to open any window
			expect(Trails.Seconds >= 20 * 60).toBe(true)
		end)

		it("a map picks a trail of the current region: present, not completed, not running", function()
			local present = function()
				return true
			end
			local none = function()
				return false
			end
			local half = function()
				return 0.5
			end
			local trail = TreasureHunt.pickTrail(Trails.Trails, "S", present, none, none, half)
			expect(trail.region).toBe("S")
			expect(TreasureHunt.pickTrail(Trails.Trails, "S", none, none, none, half)).toBeNil()
			local all = function()
				return true
			end
			expect(TreasureHunt.pickTrail(Trails.Trails, "S", present, all, none, half)).toBeNil()
			expect(TreasureHunt.pickTrail(Trails.Trails, "S", present, none, all, half)).toBeNil()
			expect(TreasureHunt.pickTrail(Trails.Trails, "Z", present, none, none, half)).toBeNil()
			local only = function(id: string): boolean
				return id ~= "GDE.Trail.M.D04"
			end
			expect(TreasureHunt.pickTrail(Trails.Trails, "M", present, only, none, half).id).toBe("GDE.Trail.M.D04")
		end)

		it("ordered marks reset on a wrong mark; night / day windows follow the clock", function()
			local order = { "Moon", "Key", "Crown" }
			local pressed, done, reset = TreasureHunt.press({}, order, "Moon")
			expect(done or reset).toBe(false)
			pressed, done, reset = TreasureHunt.press(pressed, order, "Crown")
			expect(reset).toBe(true)
			expect(#pressed).toBe(0)
			pressed = TreasureHunt.press({}, order, "Moon")
			pressed = TreasureHunt.press(pressed, order, "Key")
			pressed, done = TreasureHunt.press(pressed, order, "Crown")
			expect(done).toBe(true)
			expect(TreasureHunt.windowOpen("night", true, true)).toBe(true)
			expect(TreasureHunt.windowOpen("night", false, true)).toBe(false)
			expect(TreasureHunt.windowOpen("day", true, true)).toBe(false)
			expect(TreasureHunt.windowOpen("day", false, false)).toBe(true) -- no living world: always open
			expect(TreasureHunt.windowOpen("riddle", true, true)).toBe(true)
		end)
	end)

	describe("0.47 B05 | exploration kit templates in the preset flow", function()
		it("16 templates of existing, unbound items within their region's gear tier", function()
			expect(#Kits.List).toBe(16)
			local problems = {}
			for _, kit in Kits.List do
				local tier = Regions.ById[kit.region] and Regions.ById[kit.region].tier
				if not tier then
					table.insert(problems, `{kit.id}: region`)
				end
				if not table.find(Expedition.PresetNames, kit.presetName) then
					table.insert(problems, `{kit.id}: name`)
				end
				for _, slot in { "Armor", "Bag", "Trinket" } do
					local id = kit[slot]
					if id then
						local template = Items[id]
						if not template or template.kind ~= slot or template.tier > (tier or 0) then
							table.insert(problems, `{kit.id}: {slot} {id}`)
						end
					end
				end
				for id, count in kit.Consumables do
					if not Items[id] or Items[id].kind ~= "Consumable" or count < 1 then
						table.insert(problems, `{kit.id}: consumable {id}`)
					end
				end
				if #kit.bibleItems ~= 3 then
					table.insert(problems, `{kit.id}: bible items`)
				end
			end
			expect(table.concat(problems, "\n")).toBe("")
		end)

		it("templates fill existing slots only: the default preset count stays 3", function()
			expect(Expedition.Presets).toBe(3)
			local presets: { [string]: any } = {}
			for i, kit in Kits.List do
				local index = (i - 1) % 5 + 1 -- tries slots 1..5
				if StorageRules.presetSlotValid(index, 0) then
					presets[tostring(index)] = StorageRules.presetFromTemplate(kit, presets[tostring(index)])
				end
			end
			local count = 0
			for _ in presets do
				count += 1
			end
			expect(count).toBe(Expedition.Presets)
			expect(StorageRules.presetSlotValid(4, 0)).toBe(false)
			expect(StorageRules.presetSlotValid(4, 3)).toBe(true) -- the Club's extra slots, unchanged
		end)

		it("a template keeps the slot's spells and wand and grants nothing", function()
			local kit = Kits.ById["GDE.Kit.S.3"]
			local old = {
				Spells = { "Spell_A", "" },
				Armor = "Armor_ApprenticeRobe",
				Wand = "Wand_Oak",
				Bag = "",
				Trinket = "",
			}
			local preset = StorageRules.presetFromTemplate(kit, old)
			expect(preset.Spells[1]).toBe("Spell_A")
			expect(preset.Wand).toBe("Wand_Oak")
			expect(preset.Armor).toBe(kit.Armor)
			expect(preset.Name).toBe(kit.presetName)
			-- applying with an empty stash equips nothing: every piece is "missing"
			local plan, missing = StorageRules.planPreset({}, preset, nil)
			expect(#plan).toBe(0)
			expect(#missing >= 2).toBe(true)
		end)
	end)
end
