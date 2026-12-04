--!strict
-- 0.47 Chapter F, lane F-items (docs/audits/0.47/F/ITEMS.md): every
-- non-furniture item the Chapter F data names is a runtime template with a
-- real use, through the existing frameworks:
--   * restore kit (Heal / Mana / Plate with a bible cooldown): CraftedKitService
--   * Warmth Elixirs / Clarity Teas / Survey Chalks: FieldKitService (exact hazard)
--   * appraisal lenses: Util/Appraisal scopes (AppraisalService)
--   * crafted gear: its own fixed trait (Config/CraftedGear047F), school-scoped
--   * named materials: stash items by template; live pool / caravan source or
--     an OPEN obligation row naming the id
-- Fishing baits stay unbuilt (founder FA-0.47-09).

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Roblox = require("@lune/roblox") :: any
local Vector3 = Roblox.Vector3

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Services = require("./lib/Services")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Crafted = Runtime.require(Shared .. "Config/Items/Crafted047F")
	local Recipes047F = Runtime.require(Shared .. "Config/Recipes047F")
	local Gathering047 = Runtime.require(Shared .. "Config/Gathering047")
	local CraftedGear = Runtime.require(Shared .. "Config/CraftedGear047F")
	local Traits = Runtime.require(Shared .. "Config/Traits")
	local GearStats = Runtime.require(Shared .. "Config/GearStats")
	local StatCaps = Runtime.require(Shared .. "Config/StatCaps")
	local Seams = Runtime.require(Shared .. "Config/ItemSeams047")
	local FieldKit = Runtime.require(Shared .. "Config/FieldKit047")
	local Hazards = Runtime.require(Shared .. "Config/NaturalHazards047")
	local Statuses = Runtime.require(Shared .. "Config/Statuses")
	local Caravans = Runtime.require(Shared .. "Config/Caravans047")
	local PoolItems = Runtime.require(Shared .. "Config/DistrictPoolItems")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Strings = Runtime.require(Shared .. "Config/Strings").en
	local MapTags = Runtime.require(Shared .. "Util/MapTags")
	local Modifiers = Runtime.require(Shared .. "Util/Modifiers")
	local Appraisal = Runtime.require(Shared .. "Util/Appraisal")
	local GearScore = Runtime.require(Shared .. "Util/GearScore")
	local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
	local KitRules = Runtime.require(Server .. "Util/CraftedKitRules")
	local HazardRules = Runtime.require(Server .. "Util/HazardRules")
	local FieldKitRules = Runtime.require(Server .. "Util/FieldKitRules")
	local CaravanRules = Runtime.require(Server .. "Util/CaravanRules")

	local fixture = serde.decode("json", fs.readFile("tests/fixtures/Items047F.json"))
	local obligations = fs.readFile("docs/audits/0.47/OBLIGATIONS.md")

	local function read(path: string): string
		return fs.readFile(path)
	end
	local function has(text: string, needle: string): boolean
		return string.find(text, needle, 1, true) ~= nil
	end

	local craftedById: { [string]: any } = {}
	for _, t in Crafted do
		craftedById[t.id] = t
	end
	local baits: { [string]: boolean } = {}
	for _, id in fixture.baits do
		baits[id] = true
	end

	-- live sources today: unconditioned district pool entries, caravan stock,
	-- 0.47 vendor offers
	local live: { [string]: string } = {}
	for poolId, entries in PoolItems do
		for _, entry in entries do
			if not entry.condition then
				live[entry.id] = poolId
			end
		end
	end
	for _, caravan in Caravans.List do
		for _, id in caravan.stock do
			live[id] = caravan.id
		end
	end
	for _, list in Runtime.require(Shared .. "Config/Shops").Vendor047 do
		for _, offer in list do
			live[offer.templateId] = "Vendor047"
		end
	end
	-- authored site counters (OB-E-20; OB-F-60 the research strip)
	for _, counter in Runtime.require(Shared .. "Config/SiteCounters047").List do
		for _, offer in counter.stock do
			live[offer.item] = counter.id
		end
	end

	-- the OPEN obligation rows (status column OPEN) of the register
	local openRows: { string } = {}
	for line in string.gmatch(obligations, "[^\n]+") do
		if string.sub(line, 1, 5) == "| OB-" then
			local cells = string.split(line, "|")
			local status = cells[7] and string.gsub(cells[7], "^%s*(.-)%s*$", "%1") or ""
			if string.sub(status, 1, 4) == "OPEN" or string.sub(status, 1, 15) == "ACCEPTED_BLOCKE" then
				table.insert(openRows, line)
			end
		end
	end
	local function inOpenRow(id: string): boolean
		for _, row in openRows do
			if has(row, `\`{id}\``) then
				return true
			end
		end
		return false
	end

	-------------------------------------------------------------------------
	-- fakes for the real services
	-------------------------------------------------------------------------
	local flags: { [string]: boolean } = { FieldKit047 = true }
	local fakeFlags = {
		isEnabled = function(name: string)
			return flags[name] == true
		end,
	}

	local function character(position: any)
		local humanoid: any = { Health = 60, MaxHealth = 100 }
		local root: any = { Position = position or Vector3.new(0, 3, 0) }
		local model: any = {}
		function model:FindFirstChildOfClass(class: string)
			return if class == "Humanoid" then humanoid else nil
		end
		function model:FindFirstChild(name: string)
			return if name == "HumanoidRootPart" then root else nil
		end
		humanoid.Parent = model
		return model, humanoid, root
	end

	-- CraftedKitService with fake owners (health / mana / plates are the
	-- owners' state; the service only calls their APIs)
	local function kitSetup()
		local net = Services.net()
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(1, fakes.Players)
		table.insert(fakes.Players.list, player)
		local model, humanoid = character()
		player.Character = model
		local state = {
			mana = 10,
			maxMana = 100,
			plateHp = 0,
			plateMax = 50,
			lastDamagedAt = 0,
			safe = true,
			damaged = nil :: any,
		}
		local combat = {
			GetPlates = function()
				return state.plateHp, state.plateMax
			end,
			MendPlates = function(_, _p, count, hpEach)
				local mended = KitRules.mendAmount(state.plateHp, state.plateMax, count, hpEach, 25)
				state.plateHp += mended
				return mended
			end,
			GetLastDamagedAt = function()
				return state.lastDamagedAt
			end,
			Heal = function(_, h, amount)
				h.Health = math.min(h.MaxHealth, h.Health + amount)
				return amount
			end,
			OnDamaged = function(_, fn)
				state.damaged = fn
			end,
		}
		local playerState = {
			GetMana = function()
				return state.mana, state.maxMana
			end,
			GiveMana = function(_, _p, amount)
				state.mana = math.min(state.maxMana, state.mana + amount)
			end,
		}
		local Kit = Services.load(Runtime, Server .. "Services/Map/CraftedKitService", env, { Net = net })
		Kit:Init({
			CombatService = combat,
			PlayerStateService = playerState,
			RaidService = { OnRunEnded = function() end },
			ArrivalService = {
				IsAtSafeArrival = function()
					return state.safe
				end,
			},
		})
		Kit:Start()
		return Kit, player, humanoid, state, net
	end

	-- FieldKitService with fake owners (status, hazards, inventory, squad)
	local function fieldKitSetup(anchors: { any }?)
		local net = Services.net()
		local env, fakes = Services.engine(Runtime, {
			CollectionService = {
				GetTagged = function(_, tag)
					return if tag == MapTags.Anchor then anchors or {} else {}
				end,
				GetInstanceAddedSignal = function()
					return Services.signal()
				end,
			},
		})
		local player = Services.player(2, fakes.Players)
		table.insert(fakes.Players.list, player)
		local model, humanoid = character(Vector3.new(0, 3, 0))
		player.Character = model
		local applied: { any } = {}
		local bag: { [string]: any } = {}
		local irritatedBy: { [string]: boolean } = {}
		local Kit = Services.load(Runtime, Server .. "Services/Map/FieldKitService", env, {
			Net = net,
			FeatureFlags = fakeFlags,
			MovementGuard = {
				withinRange = function()
					return true
				end,
			},
		})
		Kit:Init({
			InventoryService = {
				FindInBag = function(_, _p, uid)
					return bag[uid]
				end,
				TakeFromBag = function(_, _p, uid)
					local item = bag[uid]
					bag[uid] = nil
					return item
				end,
			},
			RaidService = {
				IsInRun = function()
					return true
				end,
			},
			StatusService = {
				Apply = function(_, h, status, opts)
					table.insert(applied, { humanoid = h, status = status, opts = opts })
					return true
				end,
			},
			-- the real hazard rule decides: a debuff live on you of that class
			NaturalHazardService = {
				CanCleanse = function(_, _p, class)
					for hazardId in irritatedBy do
						if HazardRules.inClass(Hazards.ById[hazardId], class) then
							return true
						end
					end
					return false
				end,
				Cleanse = function(_, _p, class)
					for hazardId in irritatedBy do
						if HazardRules.inClass(Hazards.ById[hazardId], class) then
							irritatedBy[hazardId] = nil
							return true
						end
					end
					return false
				end,
			},
			SquadService = {
				GetSquadmatesHere = function()
					return {}
				end,
			},
		})
		return Kit, player, humanoid, applied, bag, irritatedBy, net
	end

	-------------------------------------------------------------------------

	describe("0.47 F items | every F-named non-furniture id is a template", function()
		it("each id the F data names resolves to a template, except the fishing baits (FA-0.47-09)", function()
			expect(#fixture.named).toBe(324)
			local missing = {}
			for _, id in fixture.named do
				if baits[id] then
					expect(Items[id]).toBeNil() -- never built, never substituted
				elseif not Items[id] then
					table.insert(missing, id)
				end
			end
			expect(#missing .. " " .. table.concat(missing, ", ")).toBe("0 ")
			expect(#fixture.baits).toBe(8)
			for _, id in fixture.baits do
				expect(`{id} {inOpenRow(id)}`).toBe(`{id} true`)
			end
		end)

		it("149 new templates: 42 kit consumables, 7 lenses, 30 traited gear, 3 brooms, 67 materials", function()
			local kinds: { [string]: number } = {}
			for _, t in Crafted do
				kinds[t.kind] = (kinds[t.kind] or 0) + 1
				-- 0.47 F recipes / professions: a template with a live bible recipe or a live
				-- gather / work source is a clone without sourcePending
				if Recipes047F.LiveOutputs[t.id] or Gathering047.LiveItems[t.id] then
					expect(Items[t.id].kind).toBe(t.kind)
					expect(Items[t.id].sourcePending).toBeNil()
				else
					expect(Items[t.id]).toBe(t)
				end
				expect(string.match(t.id, "^GDE%.") ~= nil).toBe(true)
			end
			expect(#Crafted).toBe(149)
			expect(
				`{kinds.Consumable} {kinds.Tool} {kinds.Wand} {kinds.Trinket} {kinds.Armor} {kinds.Broom} {kinds.Material}`
			).toBe("42 7 14 9 7 3 67")
		end)

		it("no ItemSeams047 owner-F row is left except furniture and the fishing baits", function()
			for id, seam in Seams do
				if seam.owner == "F" then
					local ok = seam.category == "furniture"
						or (seam.category == "utility" and has(seam.reason, "FA-0.47-09"))
					expect(`{id} {ok}`).toBe(`{id} true`)
					expect(craftedById[id]).toBeNil()
				end
			end
			for _, t in Crafted do
				expect(Seams[t.id]).toBeNil()
			end
		end)
	end)

	describe("0.47 F items | sources: live now or an OPEN obligation row", function()
		it("each template has a live pool / caravan source (Grimoire entry) or is pending with an OPEN row", function()
			local nLive, nRecipe = 0, 0
			for _, t in Crafted do
				-- live through its bible recipe (tests/Recipes047F) or a gather / work source
				-- (0.47 F professions, tests/Professions047F)
				if t.sourcePending and (Recipes047F.LiveOutputs[t.id] or Gathering047.LiveItems[t.id]) then
					nRecipe += 1
					expect(Items[t.id].sourcePending).toBeNil()
					expect(Grimoire.ChapterOf[t.id] ~= nil).toBe(true)
				elseif t.sourcePending then
					expect(`{t.id} live {live[t.id] ~= nil}`).toBe(`{t.id} live false`)
					expect(Grimoire.ChapterOf[t.id]).toBeNil()
					expect(`{t.id} open row {inOpenRow(t.id)}`).toBe(`{t.id} open row true`)
				else
					nLive += 1
					expect(`{t.id} live {live[t.id] ~= nil}`).toBe(`{t.id} live true`)
					expect(Grimoire.ChapterOf[t.id]).toBe("Arcana")
				end
			end
			expect(nLive).toBeAtLeast(28) -- 22 pool + 5 caravan-only materials + the research strip (M.D03 site counter)
			expect(nRecipe > 0).toBe(true)
			expect(Grimoire.ById.Arcana.version).toBeAtLeast(11) -- v11: 0.47 F recipes (tests/Recipes047F)
			expect(#Grimoire.ById.Arcana.entries).toBe(Grimoire.ById.Arcana.size)
		end)

		it("the district pools bind the pool materials; OB-F-01 every caravan sells all its stock", function()
			for poolId, entries in PoolItems do
				for _, entry in entries do
					if craftedById[entry.id] and not entry.condition then
						local bound = false
						for _, item in LootTables.DistrictPools[poolId].items do
							bound = bound or item.id == entry.id
						end
						expect(`{entry.id} {bound}`).toBe(`{entry.id} true`)
					end
				end
			end
			for _, caravan in Caravans.List do
				local sold, seams = CaravanRules.offers(caravan)
				expect(`{caravan.id} {#seams}`).toBe(`{caravan.id} 0`)
				expect(#sold).toBe(#caravan.stock)
			end
			for _, id in { "0058", "0060", "0061", "0078", "0120", "0138", "0139", "0140", "0141" } do
				local t = Items[`GDE.Material.{id}`]
				expect(`{id} {t.kind} {t.sourcePending}`).toBe(`{id} Material nil`)
				local price = CaravanRules.vendorPrice(t.id)
				expect(price > 0).toBe(true)
			end
		end)

		it("named materials are stash items by template: no materialId, never sold, bible tier and rarity", function()
			for _, t in Crafted do
				if t.kind == "Material" then
					expect(t.materialId).toBeNil()
					expect(t.goldValue).toBe(0)
					expect(ItemRules.sellPrice({ uid = "x", id = t.id, tier = t.tier })).toBeNil()
				end
			end
			expect(Items["GDE.Item.ThermalWitnessStrip"].kind).toBe("Material")
			expect(Items["GDE.Material.0049"].displayName).toBe("Starbloom Star Seed")
		end)
	end)

	describe("0.47 F items | restore kit through the real CraftedKitService", function()
		local function kitOf(effect: string): { any }
			local out = {}
			for _, t in Crafted do
				if t.consumable and t.consumable.effect == effect then
					table.insert(out, t)
				end
			end
			return out
		end

		it("7 tonics, 7 draughts and 7 pastes, each a crafted kit item with a bible cooldown", function()
			for _, effect in { "Heal", "Mana", "Plate" } do
				local list = kitOf(effect)
				expect(`{effect} {#list}`).toBe(`{effect} 7`)
				for _, t in list do
					expect(KitRules.handles(t.consumable)).toBe(true)
					expect(t.consumable.cooldown >= 20 and t.consumable.cooldown <= 30).toBe(true)
				end
			end
			-- the inherited scrolls / draughts are untouched (no cooldown)
			expect(KitRules.handles(Items.Draught_Mana.consumable)).toBe(false)
			expect(KitRules.handles(Items.Scroll_GreaterHeal.consumable)).toBe(false)
			local consumable = read("src/server/Services/Map/ConsumableService.luau")
			expect(has(consumable, "CraftedKitService:Blocked(player, def)")).toBe(true)
			expect(has(consumable, "CraftedKitService:Apply(player, def")).toBe(true)
		end)

		it("every tonic heals its bible amount over its bible seconds; full health = refused", function()
			for _, t in kitOf("Heal") do
				local Kit, player, humanoid = kitSetup()
				local def = t.consumable
				humanoid.Health = 100
				expect(Kit:Blocked(player, def)).toBe(Strings["CraftedKit.HealthFull"])
				humanoid.Health = 10
				expect(Kit:Blocked(player, def)).toBeNil()
				expect(Kit:Apply(player, def, t.displayName)).toBe(true)
				local start = os.clock()
				for s = 1, (def.overSeconds or 0) + 1 do
					Kit:Step(start + s + 0.01)
				end
				expect(humanoid.Health).toBeNear(10 + def.amount, 1e-6)
				-- same category: cooling down, the next tonic waits (no bypass)
				humanoid.Health = 10
				expect(Kit:Blocked(player, def)).toBe(Strings["CraftedKit.Cooldown"])
				expect(Kit:CooldownLeft(player, "Heal") > def.cooldown - 1).toBe(true)
			end
		end)

		it("hostile damage ends a breakOnDamage restore; the rest is lost", function()
			local t = Items["GDE.Utility.0043"] -- Horizonward: 36 HP over 8 s, not in combat
			local Kit, player, humanoid, state, net = kitSetup()
			humanoid.Health = 20
			state.lastDamagedAt = os.clock() - 1
			expect(Kit:Blocked(player, t.consumable)).toBe(Strings["CraftedKit.InCombat"])
			state.lastDamagedAt = os.clock() - KitRules.CombatWindow - 1
			expect(Kit:Apply(player, t.consumable, t.displayName)).toBe(true)
			local start = os.clock()
			Kit:Step(start + 1.01)
			Kit:Step(start + 2.01)
			expect(humanoid.Health).toBeNear(20 + 2 * 36 / 8, 1e-6)
			state.damaged(humanoid, { amount = 5 })
			Kit:Step(start + 3.01)
			expect(humanoid.Health).toBeNear(20 + 2 * 36 / 8, 1e-6)
			expect(net.sent[#net.sent].args[1]).toBe(
				(string.gsub(Strings["CraftedKit.Interrupted"], "{name}", t.displayName))
			)
		end)

		it("every draught restores its bible mana (instant or over time), never past max; full = refused", function()
			for _, t in kitOf("Mana") do
				local Kit, player, _, state = kitSetup()
				state.mana = 100
				expect(Kit:Blocked(player, t.consumable)).toBe(Strings["CraftedKit.ManaFull"])
				state.mana = 10
				expect(Kit:Apply(player, t.consumable, t.displayName)).toBe(true)
				local start = os.clock()
				for s = 1, (t.consumable.overSeconds or 0) + 1 do
					Kit:Step(start + s + 0.01)
				end
				expect(state.mana).toBeNear(10 + t.consumable.amount, 1e-6)
				state.mana = 95
				-- a fresh service: cap at max (no overfill)
				local Kit2, player2, _, state2 = kitSetup()
				state2.mana = 95
				Kit2:Apply(player2, t.consumable, t.displayName)
				for s = 1, (t.consumable.overSeconds or 0) + 1 do
					Kit2:Step(os.clock() + s + 0.01)
				end
				expect(state2.mana).toBe(100)
			end
		end)

		it(
			"every paste mends its bible plates x HP each, outside combat; Anchorforge only at the safe arrival",
			function()
				for _, t in kitOf("Plate") do
					local def = t.consumable
					local Kit, player, _, state = kitSetup()
					state.plateMax = 0
					expect(Kit:Blocked(player, def)).toBe(Strings["CraftedKit.NoArmor"])
					state.plateMax, state.plateHp = 100, 100
					expect(Kit:Blocked(player, def)).toBe(Strings["CraftedKit.PlatesFull"])
					state.plateHp = 0
					state.lastDamagedAt = os.clock()
					expect(Kit:Blocked(player, def)).toBe(Strings["CraftedKit.InCombat"])
					state.lastDamagedAt = 0
					state.safe = false
					if def.safeOnly then
						expect(Kit:Blocked(player, def)).toBe(Strings["CraftedKit.NotSafe"])
						state.safe = true
					end
					expect(Kit:Blocked(player, def)).toBeNil()
					expect(Kit:Apply(player, def, t.displayName)).toBe(true)
					expect(state.plateHp).toBe(def.amount * math.min(def.plateHp, 25))
				end
				expect(Items["GDE.Utility.0031"].consumable.safeOnly).toBe(true)
				-- the mend math: one missing plate never takes more than it lacks
				expect(KitRules.mendAmount(40, 50, 2, 25, 25)).toBe(10)
				expect(KitRules.mendAmount(0, 50, 1, 12, 25)).toBe(12)
				expect(KitRules.mendAmount(50, 50, 2, 25, 25)).toBe(0)
				expect(has(read("src/server/Services/Common/CombatService.luau"), "CraftedKitRules.mendAmount(")).toBe(
					true
				)
			end
		)

		it("a dead player can use nothing", function()
			local Kit, player, humanoid = kitSetup()
			humanoid.Health = 0
			expect(Kit:Blocked(player, Items["GDE.Utility.0032"].consumable)).toBe(Strings["CraftedKit.Dead"])
		end)
	end)

	describe("0.47 F items | OB-E-28 hazard counters and chalks through the real FieldKitService", function()
		local WARDS = { "0021", "0028", "0039", "0046", "0057", "0064", "0075" }
		local TEAS = { "0027", "0034", "0041", "0048", "0052", "0063", "0070" }
		local CHALKS = { "0024", "0035", "0042", "0049", "0053", "0060", "0071" }

		it("every hazard's counter recipe output is a template whose effect covers exactly that hazard", function()
			local covered: { [string]: string } = {}
			for _, list in { WARDS, TEAS } do
				for _, n in list do
					local t = Items[`GDE.Utility.{n}`]
					local c = t.consumable
					local hazard = Hazards.ById[c.hazardClass]
					expect(`{t.id} {hazard ~= nil}`).toBe(`{t.id} true`)
					expect(HazardRules.inClass(hazard, c.hazardClass)).toBe(true)
					covered[c.hazardClass] = t.id
					-- exact target: no other hazard is in that class
					for _, other in Hazards.List do
						if other.id ~= hazard.id then
							expect(HazardRules.inClass(other, c.hazardClass)).toBe(false)
						end
					end
					if c.effect == "NaturalWard" then
						expect(hazard.kind).toBe("damage")
						expect(Statuses[FieldKit.Wards[c.hazardClass]].buff).toBe(true)
						expect(HazardRules.wardPct(hazard, { [c.hazardClass] = c.amount })).toBe(c.amount)
					else
						expect(c.effect).toBe("NaturalCleanse")
						expect(hazard.kind).toBe("debuff")
					end
				end
			end
			-- with the two E items (cold, spore_dust) all 16 hazards have a counter item
			covered["SP.Hazard.cold"] = "GDE.Utility.0014"
			covered["SP.Hazard.spore_dust"] = "GDE.Utility.0016"
			for _, def in Hazards.List do
				expect(`{def.id} {covered[def.id] ~= nil}`).toBe(`{def.id} true`)
			end
			-- rockfall now has its own ward; class wards are unchanged
			expect(FieldKit.Wards["SP.Hazard.rockfall"]).toBe("RockfallWard")
			expect(HazardRules.wardPct(Hazards.ById["SP.Hazard.rockfall"], { weather = 12, cold = 24 })).toBe(0)
		end)

		it("a ward is a buff of the bible size and time; a tea cleanses only its own hazard", function()
			for _, n in WARDS do
				local t = Items[`GDE.Utility.{n}`]
				local Kit, player, humanoid, applied = fieldKitSetup()
				expect(Kit:Blocked(player, t.consumable)).toBeNil()
				expect(Kit:Apply(player, t.consumable)).toBe(true)
				local last = applied[#applied]
				expect(last.humanoid).toBe(humanoid)
				expect(last.status).toBe(FieldKit.Wards[t.consumable.hazardClass])
				expect(last.opts.magnitude).toBeNear(t.consumable.amount / 100, 1e-9)
				expect(last.opts.duration).toBe(t.consumable.duration)
				-- the same category cools down (no bypass with another elixir)
				expect(Kit:Blocked(player, Items["GDE.Utility.0028"].consumable)).toBe(Strings["FieldKit.Cooldown"])
			end
			for _, n in TEAS do
				local t = Items[`GDE.Utility.{n}`]
				local Kit, player, _, _, _, irritatedBy = fieldKitSetup()
				-- nothing to cleanse: refused, the tea is kept
				expect(Kit:Blocked(player, t.consumable)).toBe(Strings["FieldKit.NothingToCleanse"])
				-- another hazard's debuff is not this tea's target
				for _, def in Hazards.List do
					if def.kind == "debuff" and def.id ~= t.consumable.hazardClass then
						irritatedBy[def.id] = true
					end
				end
				expect(Kit:Blocked(player, t.consumable)).toBe(Strings["FieldKit.NothingToCleanse"])
				irritatedBy[t.consumable.hazardClass] = true
				expect(Kit:Blocked(player, t.consumable)).toBeNil()
				expect(Kit:Apply(player, t.consumable)).toBe(true)
				expect(irritatedBy[t.consumable.hazardClass]).toBeNil()
			end
		end)

		it("a chalk marks only beside a visited site anchor, with its bible audience, time and cap", function()
			for _, n in CHALKS do
				local t = Items[`GDE.Utility.{n}`]
				local c = t.consumable
				expect(c.effect).toBe("RouteMark")
				expect(c.anchorOnly).toBe(true)
				expect(c.markCap == 1 or c.markCap == 2).toBe(true)
				-- no anchor near: refused, kept
				local Kit, player, _, _, bag, _, net = fieldKitSetup({})
				bag.a = { uid = "a", id = t.id }
				Kit:PlaceMark(player, "a", Vector3.new(4, 3, 0))
				expect(bag.a ~= nil).toBe(true)
				expect(net.sent[#net.sent].args[1]).toBe(Strings["FieldKit.MarkNeedsAnchor"])
				-- beside a built site anchor: placed, used up, timed
				local anchor = {
					Position = Vector3.new(6, 3, 0),
					IsA = function()
						return true
					end,
					IsDescendantOf = function()
						return true
					end,
				}
				local Kit2, player2, _, _, bag2 = fieldKitSetup({ anchor })
				bag2.a = { uid = "a", id = t.id }
				Kit2:PlaceMark(player2, "a", Vector3.new(4, 3, 0))
				expect(bag2.a).toBeNil()
				local marks = Kit2:MarksOf(player2)
				expect(#marks).toBe(1)
				expect(marks[1].squad).toBe(c.squad == true)
				expect(marks[1].expiresAt ~= nil).toBe(true)
			end
			-- the bible audience: owner + consenting squad for 0035 / 0049 / 0053 / 0071
			for _, n in { "0035", "0049", "0053", "0071" } do
				expect(Items[`GDE.Utility.{n}`].consumable.squad).toBe(true)
			end
			for _, n in { "0024", "0042", "0060" } do
				expect(Items[`GDE.Utility.{n}`].consumable.squad).toBeNil()
			end
			-- marker_cap 1: a second mark of the same chalk replaces the first
			local ledger = FieldKitRules.newLedger()
			local first = FieldKitRules.place(ledger, 1, Vector3.new(0, 0, 0), 0, 20, "GDE.Utility.0024", false, 1)
			FieldKitRules.place(ledger, 1, Vector3.new(1, 0, 0), 1, 20, "GDE.Utility.0024", false, 1)
			local marks = FieldKitRules.visibleTo(ledger, 1, 2)
			expect(#marks).toBe(1)
			expect(marks[1].id ~= first.id).toBe(true)
			-- Crownwalk (cap 2) keeps two
			FieldKitRules.place(ledger, 2, Vector3.new(0, 0, 0), 0, 60, "GDE.Utility.0035", true, 2)
			FieldKitRules.place(ledger, 2, Vector3.new(1, 0, 0), 1, 60, "GDE.Utility.0035", true, 2)
			expect(#FieldKitRules.visibleTo(ledger, 2, 2)).toBe(2)
		end)
	end)

	describe("0.47 F items | appraisal lenses (OB-F-05 keeps 0014-0017 as they are)", function()
		it("each lens appraises its bible tiers and classes only, instead of the fee", function()
			local cases = {
				{ "GDE.Utility.0022", 3, "Equipment" },
				{ "GDE.Utility.0029", 2, "Valuable" },
				{ "GDE.Utility.0036", 1, "Relic" },
				{ "GDE.Utility.0047", 4, "Boss" },
				{ "GDE.Utility.0058", 3, "Tome" },
				{ "GDE.Utility.0065", 2, "Coinage" },
				{ "GDE.Utility.0072", 1, "Valuable" },
			}
			-- one owned item of each class and tier
			local samples: { [string]: { [number]: string } } = {}
			for id, t in Items do
				if not t.sourcePending then
					for class in Appraisal.classesOf({ uid = "s", id = id, tier = t.tier }) do
						samples[class] = samples[class] or {}
						if not samples[class][t.tier] or id < samples[class][t.tier] then
							samples[class][t.tier] = id
						end
					end
				end
			end
			for _, case in cases do
				local lensId, tier, class = case[1], case[2], case[3]
				local lens = Items[lensId]
				expect(`{lensId} {lens.kind} {lens.appraises}`).toBe(`{lensId} Tool {tier}`)
				expect(table.find(lens.appraiseScope, class) ~= nil).toBe(true)
				local stash = { { uid = "lens", id = lensId, tier = lens.tier } }
				local inside = samples[class][tier] or samples[class][1]
				expect(`{lensId} sample {inside ~= nil}`).toBe(`{lensId} sample true`)
				local item = { uid = "item", id = inside, tier = Items[inside].tier }
				expect(Appraisal.lensFor(stash, item)).toBe(stash[1])
				-- above its tier: not covered
				if tier < 4 then
					for higher = tier + 1, 4 do
						local above = samples[class][higher]
						if above then
							expect(Appraisal.lensFor(stash, { uid = "h", id = above, tier = higher })).toBeNil()
							break
						end
					end
				end
				-- another class: not covered
				local other = if class == "Equipment" then "Tome" else "Equipment"
				local outside = samples[other][1]
				if not table.find(lens.appraiseScope, other) then
					expect(Appraisal.lensFor(stash, { uid = "o", id = outside, tier = 1 })).toBeNil()
				end
			end
			-- the E lenses (no scope) still cover any class up to their tier
			local eLens = { { uid = "e", id = "GDE.Utility.0015", tier = 4 } }
			expect(Appraisal.lensFor(eLens, { uid = "x", id = samples.Equipment[1], tier = 1 })).toBe(eLens[1])
			-- OB-F-05: the four stand-in offers keep their current effect until the recipe lane
			for _, id in { "GDE.Utility.0014", "GDE.Utility.0015", "GDE.Utility.0016", "GDE.Utility.0017" } do
				expect(craftedById[id]).toBeNil()
				expect(Items[id] ~= nil).toBe(true)
			end
		end)
	end)

	describe("0.47 F items | crafted equipment through the existing gear model", function()
		it("30 crafted traits: fixed, never rerolled, own tier, a bible trade-off, real stats", function()
			local n = 0
			for id, def in CraftedGear do
				n += 1
				local trait = Traits[id]
				expect(trait.crafted).toBe(true)
				expect(trait.tier).toBe(def.tier)
				local worse = false
				for stat, value in trait.mods do
					expect(GearStats.Rules[stat] ~= nil).toBe(true)
					local rule = GearStats.Rules[stat]
					local lowerBetter = stat == "manaCost"
						or stat == "cooldown"
						or stat == "searchTime"
						or stat == "hazardTaken"
						or stat == "gatherTime"
					if rule == "Mult" then
						worse = worse or (if lowerBetter then value > 1 else value < 1)
					else
						worse = worse or value < 0
					end
				end
				expect(`{id} trade-off {worse}`).toBe(`{id} trade-off true`)
			end
			expect(n).toBe(30)
			local crafting = read("src/server/Services/Common/CraftingService.luau")
			expect(has(crafting, "and not trait.crafted")).toBe(true)
		end)

		it(
			"no new power beyond the tier: a benefit never beats the best inherited trait at or below its tier",
			function()
				-- best inherited (non-crafted, non-boss) value per stat up to each tier
				local function better(stat: string, a: number, b: number): boolean
					if GearStats.Rules[stat] == "Mult" then
						local lower = stat == "manaCost" or stat == "cooldown" or stat == "searchTime"
						return if lower then a < b else a > b
					end
					return a > b
				end
				for id, def in CraftedGear do
					for stat, value in def.mods do
						local best: number? = nil
						for tid, t in Traits do
							if not t.crafted and not t.boss and t.tier <= def.tier and t.mods[stat] ~= nil then
								local v = t.mods[stat]
								if type(v) == "number" and (best == nil or better(stat, v, best :: number)) then
									best = v
								end
							end
							local _ = tid
						end
						local neutral = if GearStats.Rules[stat] == "Mult" then 1 else 0
						if better(stat, value, neutral) and best ~= nil then
							-- a school-scoped spell stat acts on one element only: it may
							-- exceed the best global inherited value by at most 5 points
							-- [DEFAULT] (0.47 autonomous design)
							local limit = best :: number
							if def.school and Modifiers.SchoolStats[stat] then
								limit = if better(stat, 0.5, 1) then limit - 0.05 else limit + 0.05
							end
							expect(`{id} {stat} {better(stat, value, limit)}`).toBe(`{id} {stat} false`)
						end
					end
				end
				-- the stats no inherited trait has are capped (StatCaps)
				expect(StatCaps.Caps.hazardTaken.min).toBe(0.7)
				expect(StatCaps.Caps.critChance.max).toBe(0.2)
			end
		)

		it(
			"templates: bible slot, tier and plates; gear score counts their tier; brooms carry the bible trait",
			function()
				for _, t in Crafted do
					if t.kind == "Wand" or t.kind == "Trinket" or t.kind == "Armor" then
						expect(Traits[t.trait].slot).toBe(t.kind)
						expect(Traits[t.trait].tier).toBe(t.tier)
						expect(t.sourcePending).toBe(true) -- crafted only (F recipes, OB-F-21)
						local equipped = { Spells = {} } :: any
						equipped[t.kind] = { uid = "g", id = t.id, tier = t.tier }
						expect(GearScore.compute(equipped)).toBe(t.tier)
					elseif t.kind == "Broom" then
						expect(t.broom.speed > 0 and t.broom.turn < 0).toBe(true)
					end
				end
				expect(Items["GDE.Equipment.0070"].plates).toBe(3)
				expect(Items["GDE.Equipment.0062"].broom.speed).toBe(8)
				expect(Items["GDE.Equipment.0062"].broom.turn).toBe(-12)
			end
		)

		it("school scope: a scoped trait's spell stats act only on its element; max mana stays global", function()
			local staff = { Wand = { uid = "w", id = "GDE.Equipment.0063", tier = 4 } } -- Arcane: +18 mana, +6 % cd
			local function stat(school: string?, key: string): any
				local list = Modifiers.fromGear(staff, Traits, ItemRules.traitOf, school)
				local result = Modifiers.combine(list, GearStats.Rules, StatCaps.Caps)
				return result[key]
			end
			expect(stat(nil, "maxMana")).toBe(18)
			expect(stat("Arcane", "maxMana")).toBe(18)
			expect(stat("Arcane", "cooldown")).toBeNear(1.06, 1e-9)
			expect(stat("Fire", "cooldown") == nil or stat("Fire", "cooldown") == 1).toBe(true)
			expect(stat(nil, "cooldown") == nil or stat(nil, "cooldown") == 1).toBe(true)
			-- an unscoped inherited trait is unchanged for every school
			local oak = { Wand = { uid = "o", id = "Wand_Oak", tier = 1 } }
			if Items.Wand_Oak then
				local a = Modifiers.combine(Modifiers.fromGear(oak, Traits, ItemRules.traitOf), GearStats.Rules, {})
				local b =
					Modifiers.combine(Modifiers.fromGear(oak, Traits, ItemRules.traitOf, "Fire"), GearStats.Rules, {})
				expect(a.projectileRange).toBe(b.projectileRange)
			end
			-- every spell-side reader passes the spell's element
			for path, needle in
				{
					["src/server/Services/Common/SpellService.luau"] = 'GearService:Get(player, "manaCost", spell.element)',
					["src/server/Spells/Beam.luau"] = '"manaCost", spell.element)',
					["src/server/Spells/Projectile.luau"] = 'Gear:Get(caster, "projectileRange", spell.element)',
					["src/server/Spells/Context.luau"] = 'ctx.Gear:Get(caster, "spellDamage", spell.element)',
				}
			do
				expect(`{path} {has(read(path), needle)}`).toBe(`{path} true`)
			end
			expect(has(read("src/server/Spells/Context.luau"), "ctx.Gear:GetAll(caster, spell.element)")).toBe(true)
			-- Hazard Mantles cut natural hazard damage (NaturalHazardService)
			expect(
				has(read("src/server/Services/Map/NaturalHazardService.luau"), 'GearService:Get(player, "hazardTaken")')
			).toBe(true)
		end)
	end)

	describe("0.47 F items | player text", function()
		it("every CraftedKit message is a string", function()
			for _, key in
				{
					"CraftedKit.Dead",
					"CraftedKit.Cooldown",
					"CraftedKit.HealthFull",
					"CraftedKit.ManaFull",
					"CraftedKit.NoArmor",
					"CraftedKit.PlatesFull",
					"CraftedKit.InCombat",
					"CraftedKit.NotSafe",
					"CraftedKit.Interrupted",
					"CraftedGear.NoReroll",
				}
			do
				expect(`{key} {type(Strings[key])}`).toBe(`{key} string`)
			end
		end)
	end)
end
