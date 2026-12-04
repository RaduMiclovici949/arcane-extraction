--!strict
-- 0.47 Chapter G, lane G-commissions (docs/audits/0.47/G/COMMISSIONS.md):
--   OB-F-50  the Horizon Lock Resonator Chip's commission source is bound to its
--            authored quest GDE.Quest.A.D08.4: the quest's real completion
--            grants it once (receipt acq:<source>), its source is `bound`, its
--            template is live and in the Grimoire, nothing waits for it;
--   OB-F-51  profession rank 3 "advanced public service" and rank 4
--            "specialist commission" of the seven built tracks
--            (Config/ProfessionOrders047): offered only at their rank, once per
--            cycle, real proof, bounded reward, no combat power, no public
--            crafting / research / garden / restoration station.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Sources = Runtime.require(Shared .. "Config/AcquisitionSources")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Recipes047F = Runtime.require(Shared .. "Config/Recipes047F")
	local Research = Runtime.require(Shared .. "Config/Research")
	local Research047 = Runtime.require(Shared .. "Config/Research047")
	local Quests047 = Runtime.require(Shared .. "Config/Quests047")
	local Professions = Runtime.require(Shared .. "Config/Professions047")
	local Orders = Runtime.require(Shared .. "Config/ProfessionOrders047")
	local Gathering = Runtime.require(Shared .. "Config/Gathering047")
	local Restoration = Runtime.require(Shared .. "Config/Restoration047")
	local Sinks = Runtime.require(Shared .. "Config/MaterialSinks047")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings").en
	local Rules = Runtime.require(Shared .. "Util/QuestRules047")
	local ProfessionOrders = Runtime.require(Shared .. "Util/ProfessionOrders")
	local AcquisitionKeys = Runtime.require(Shared .. "Util/AcquisitionKeys")
	local Runtime047 = Runtime.require(Server .. "Util/Quests047Runtime")
	local CommissionSources = Runtime.require(Server .. "Util/CommissionSources")
	local FactionCredit = Runtime.require(Server .. "Util/FactionCredit")
	local recipeFixture = serde.decode("json", fs.readFile("tests/fixtures/Recipes047F.json"))
	local obligations = fs.readFile("docs/audits/0.47/OBLIGATIONS.md")

	local CHIP = "GDE.Item.HorizonLockResonatorChip"
	local SOURCE = "GDE.SpecialSource.GdeItemHorizonlockresonatorchip"
	local QUEST = "GDE.Quest.A.D08.4"

	local function source(path: string): string
		return fs.readFile(path)
	end

	local function latestSave(): any
		return Saves.ByVersion[#Saves.ByVersion]()
	end

	-- the status column of obligation row `id`
	local function rowStatus(id: string): string?
		for line in string.gmatch(obligations, "[^\n]+") do
			if string.sub(line, 1, #id + 3) == `| {id} ` then
				return string.split(line, " | ")[6]
			end
		end
		return nil
	end

	-- A valid proof of `step` (the quest runtime's own record rules).
	local function proofFor(def: any, instance: any, step: any, branch: any?): any
		local fields: { [string]: any } = {}
		local kind = if branch and branch.kind then branch.kind else step.kind
		if kind == "present" then
			fields.recordDone = true
		elseif kind == "extract" then
			fields.extracted, fields.regionId = true, def.region
		elseif kind == "defeat" then
			fields.encounterKilled = true
		elseif kind == "fixture" then
			fields.fixturesDone = true
		elseif kind == "route" then
			fields.routeDone = true
		elseif kind == "identify" then
			fields.identified = true
		elseif kind == "recover" then
			fields.authorizationReceiptId = "permit-receipt"
		end
		if step.converge then
			fields.convergenceId = step.converge
		end
		return {
			characterId = instance.characterId,
			questInstanceId = instance.id,
			stepId = step.id,
			receiptId = `r-{step.id}`,
			at = instance.acceptedAt,
			branchId = if branch then branch.id else nil,
			fields = fields,
		}
	end

	---------------------------------------------------------------------------
	-- the real ReceiptService + InventoryService (+ the service under test)
	local function harness(save: any, flags: { [string]: boolean }, clock: { now: number })
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(47, fakes.Players)
		table.insert(fakes.Players.list, player)
		player.Character = {
			FindFirstChildOfClass = function()
				return { Health = 100 }
			end,
		}
		local net = Services.net()
		local modules = {
			Net = net,
			FeatureFlags = {
				isEnabled = function(name: string)
					return flags[name] == true
				end,
			},
			Clock = {
				now = function()
					return clock.now
				end,
			},
			RateLimit = {
				new = function()
					return function()
						return true
					end
				end,
			},
		}
		local dataService = {
			GetData = function(_, p)
				return if p == player then save else nil
			end,
			GetGold = function()
				return save.Gold
			end,
			AddGold = function(_, _p, amount: number)
				save.Gold += amount
				return true, save.Gold
			end,
			OnLoaded = function() end,
		}
		local function load(path: string): any
			return Services.load(Runtime, `{Server}Services/{path}`, env, modules)
		end
		local receipts = load("Common/ReceiptService")
		receipts:Init({ DataService = dataService })
		local inventory = load("Common/InventoryService")
		inventory:Init({ DataService = dataService })
		return {
			player = player,
			net = net,
			load = load,
			receipts = receipts,
			inventory = inventory,
			dataService = dataService,
		}
	end

	---------------------------------------------------------------------------
	describe("0.47 G commissions | OB-F-50 the Horizon Lock Resonator Chip", function()
		it("its commission source is bound to the authored quest, which is live and completable", function()
			local src = Sources.ById[SOURCE]
			expect(`{src.family} {src.item} {src.trigger} {src.status} {src.owner}`).toBe(
				`Commission {CHIP} {QUEST} bound G`
			)
			local def = Quests047.ById[QUEST]
			expect(def ~= nil and def.blocked == nil).toBe(true)
			-- a legal, offered branch exists (no runtime seam), so the finale can be done
			local legal = false
			for _, step in def.steps do
				for _, branch in Rules.branches(def, step, nil) do
					legal = legal or (branch.path == "legal" and branch.seam == nil)
				end
			end
			expect(legal).toBe(true)
			local grants = CommissionSources.ByQuest[QUEST]
			expect(#grants).toBe(1)
			local key, kind = AcquisitionKeys.forSource(SOURCE, src.chance)
			expect(`{grants[1].item} {grants[1].key} {grants[1].kind}`).toBe(`{CHIP} {key} {kind}`)
			expect(kind).toBe("Acquisition")
			-- only bound commission rows are granted (the pending ones are not wired)
			for _, grant in CommissionSources.List do
				expect(Sources.ById[grant.source].status).toBe("bound")
			end
		end)

		it("the template is live (no sourcePending) and a Grimoire Arcana entry", function()
			expect(Items[CHIP].sourcePending).toBeNil()
			expect(table.find(Grimoire.ById.Arcana.entries, CHIP) ~= nil).toBe(true)
			expect(#Grimoire.ById.Arcana.entries).toBe(Grimoire.ById.Arcana.size)
		end)

		it("no waiting list still contains it: ThunderRelay and research 024 / 072 are live", function()
			local thunder = recipeFixture.recipes["SP.Recipe.ThunderRelay"]
			expect(thunder.live).toBe(true)
			expect(#thunder.pendingInputs).toBe(0)
			expect(Recipes047F.LiveOutputs.Spell_ThunderRelay).toBe(true)
			for id, row in recipeFixture.recipes do
				expect(`{id} {table.find(row.pendingInputs, CHIP) ~= nil}`).toBe(`{id} false`)
			end
			for _, id in { "GDE.Research.024", "GDE.Research.072" } do
				local uses = false
				for _, req in Research047.ById[id].valuables do
					uses = uses or req.templateId == CHIP
				end
				expect(uses).toBe(true) -- the bible input is kept, now with a live source
			end
			expect(rowStatus("OB-F-50")).toBe("IMPLEMENTED")
		end)

		it("granted once by the real quest completion (quest receipt -> acq:<source>), never before", function()
			local save = latestSave()
			save.Gold = 0
			local clock = { now = 1.9e9 }
			local h = harness(save, { Quests047 = true }, clock)
			local service = h.load("Common/CommissionSourceService")
			service:Init({ DataService = h.dataService, InventoryService = h.inventory, ReceiptService = h.receipts })
			local function chips(): number
				local n = 0
				for _, item in save.Stash do
					n += if item.id == CHIP then 1 else 0
				end
				for _, item in (save.Recovery and save.Recovery.Inbox) or {} do
					n += if item.id == CHIP then 1 else 0
				end
				return n
			end
			-- the real quest runtime on the real ReceiptService
			local quests = Runtime047.new(h.receipts, {
				holds = function()
					return true
				end,
				grant = function(_p, target, def)
					target.Gold += def.reward.gold
				end,
			})
			local def = Quests047.ById[QUEST]
			for _, prerequisite in def.prerequisites do
				save.Quests.Done[prerequisite] = 1
			end
			-- nothing is owed before the quest is completed
			expect(#service:Settle(h.player)).toBe(0)
			expect(chips()).toBe(0)
			expect(quests.issue(h.player, save, QUEST, "fin-1", {})).toBe(true)
			expect(#service:Settle(h.player)).toBe(0) -- accepted is not completed
			local instance = save.Quests.Authored[QUEST]
			for _, step in def.steps do
				local branch = if step.branches then Rules.branches(def, step, nil)[1] else nil
				expect(quests.record(save, QUEST, proofFor(def, instance, step, branch))).toBe(true)
			end
			expect(quests.turnIn(h.player, save, QUEST)).toBe("committed")
			expect(save.Gold).toBe(def.reward.gold)
			-- the quest receipt's post-commit event grants the chip, once
			local event = { kind = "ReceiptCommitted", key = Rules.claimKey(QUEST), receiptKind = "AuthoredQuest" }
			service._onReceipt(h.player, event)
			expect(chips()).toBe(1)
			expect(h.receipts:Has(h.player, `acq:{SOURCE}`)).toBe(true)
			service._onReceipt(h.player, event)
			expect(#service:Settle(h.player)).toBe(0)
			expect(quests.turnIn(h.player, save, QUEST)).toBe("rejected") -- the quest is done
			expect(chips()).toBe(1)
		end)

		it("a profile that finished the quest before the grant gets it on load; flag off grants nothing", function()
			local save = latestSave()
			save.Quests.Done[QUEST] = 123
			local off = harness(save, {}, { now = 1.9e9 })
			local idle = off.load("Common/CommissionSourceService")
			idle:Init({ DataService = off.dataService, InventoryService = off.inventory, ReceiptService = off.receipts })
			expect(#idle:Settle(off.player)).toBe(0)
			local h = harness(save, { Quests047 = true }, { now = 1.9e9 })
			local service = h.load("Common/CommissionSourceService")
			service:Init({ DataService = h.dataService, InventoryService = h.inventory, ReceiptService = h.receipts })
			local granted = service:Settle(h.player)
			expect(`{#granted} {granted[1]}`).toBe(`1 {SOURCE}`)
			expect(#service:Settle(h.player)).toBe(0)
			-- the service subscribes to the ledger and settles on load
			local text = source("src/server/Services/Common/CommissionSourceService.luau")
			expect(string.find(text, "LedgerEvents.subscribe(onReceipt)", 1, true) ~= nil).toBe(true)
			expect(string.find(text, "DataService:OnLoaded(", 1, true) ~= nil).toBe(true)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 G commissions | OB-F-51 profession rank 3 / 4 orders (catalogue)", function()
		it("one rank 3 service and one rank 4 commission per built track; none for fishing", function()
			local tracks = 0
			for _, track in Professions.List do
				tracks += 1
				local pair = Orders.ByTrack[track.key]
				expect(`{track.key} {pair ~= nil}`).toBe(`{track.key} true`)
				expect(`{pair.service.rank} {pair.commission.rank}`).toBe("3 4")
				-- the bible rank reward text names them
				expect(track.rewards[3]).toBe("advanced public service")
				expect(track.rewards[4]).toBe("specialist commission")
			end
			expect(tracks).toBe(7)
			expect(#Orders.List).toBe(14)
			expect(Orders.ByTrack.Fishing).toBeNil()
		end)

		it("rewards are gold, standing and profession xp only, bounded (no combat power)", function()
			local allowed = {
				id = true,
				track = true,
				kind = true,
				rank = true,
				fact = true,
				count = true,
				minTier = true,
				quality = true,
				grade = true,
				gold = true,
				reputation = true,
				xp = true,
				source = true,
			}
			for _, order in Orders.List do
				for key in order do
					expect(`{order.id} {key} {allowed[key] == true}`).toBe(`{order.id} {key} true`)
				end
				expect(order.gold > 0 and order.gold <= 1000).toBe(true)
				expect(order.reputation >= 0 and order.reputation <= 2).toBe(true)
				expect(order.xp >= 0 and order.xp <= Professions.DailyCap).toBe(true)
				-- the xp goes to the order's own track
				expect(Professions.Sources[order.source]).toBe(order.track)
				if order.kind == "service" then
					expect(order.xp).toBe(0)
				end
				expect(Strings[`ProfessionOrder.{order.id}`] ~= nil).toBe(true)
				expect(Strings[`ProfessionOrder.{order.id}.Need`] ~= nil).toBe(true)
			end
		end)

		it("every order's proof exists in the live game (a live template or a real receipt)", function()
			local function anyTemplate(order: any): boolean
				for id, template in Items do
					local tier = template.tier
					local item = { uid = "probe", id = id, tier = tier, c = "P" }
					if not template.sourcePending then
						local has = function()
							return true
						end
						if order.fact == "restored" then
							item.c = "F"
						end
						if ProfessionOrders.matches(order, item, has) then
							return true
						end
					end
				end
				return false
			end
			for _, order in Orders.List do
				if Orders.Facts[order.fact] == "item" then
					expect(`{order.id} {anyTemplate(order)}`).toBe(`{order.id} true`)
				elseif order.fact == "research" and order.minTier then
					local any = false
					for _, def in Research.List do
						any = any or def.minHouseTier >= order.minTier
					end
					expect(any).toBe(true)
				end
			end
			-- a bought potion is never a brew
			for id in ProfessionOrders.Brewed do
				expect(Items[id].kind).toBe("Consumable")
			end
		end)

		it("pure rules: rank gate, one receipt per cycle, the fact must be real", function()
			local herb = Orders.ById["Prof047.Herbalism.Commission"]
			local tier3: string? = nil
			for id in Gathering.LiveItems do
				if Items[id].tier >= 3 then
					tier3 = id
					break
				end
			end
			assert(tier3, "a tier 3+ gathered material")
			local never = function()
				return false
			end
			local bag = { { uid = "s1", id = tier3, tier = Items[tier3].tier, c = "W" } }
			local ctx = { rank = 4, done = false, carried = bag, has = never, now = 0 }
			expect(ProfessionOrders.refusal(herb, ctx)).toBe("ProfessionOrder.NeedsGoods") -- not Pristine
			bag[1].c = "P"
			expect(ProfessionOrders.refusal(herb, ctx)).toBeNil()
			ctx.rank = 3
			expect(ProfessionOrders.refusal(herb, ctx)).toBe("ProfessionOrder.NeedsRank")
			ctx.rank, ctx.done = 4, true
			expect(ProfessionOrders.refusal(herb, ctx)).toBe("ProfessionOrder.DoneThisWeek")
			bag[1].bound = true
			expect(ProfessionOrders.pick(herb, bag, never)).toBeNil() -- a bound item is no proof
			-- cycles: a service per UTC day, a commission per UTC week
			local service = Orders.ById["Prof047.Herbalism.Service"]
			local t = 20000 * 86400
			expect(ProfessionOrders.receiptKey(service, t)).toBe(`proforder:{service.id}:20000`)
			expect(ProfessionOrders.receiptKey(service, t + 86400 - 1)).toBe(ProfessionOrders.receiptKey(service, t))
			expect(ProfessionOrders.receiptKey(service, t + 86400) ~= ProfessionOrders.receiptKey(service, t)).toBe(
				true
			)
			expect(ProfessionOrders.cycleSeconds(herb)).toBe(7 * 86400)
			expect(ProfessionOrders.receiptKind(herb)).toBe("ProfessionCommission")
			expect(ProfessionOrders.receiptKind(service)).toBe("ProfessionService")
			-- restored: the UID must carry a committed restoration receipt
			local restore = Orders.ById["Prof047.Restoration.Commission"]
			local relic: string? = nil
			for _, profile in Restoration.List do
				for _, id in profile.eligible do
					if Items[id] and Items[id].tier >= 3 then
						relic = id
					end
				end
			end
			assert(relic, "a tier 3+ restorable item")
			local item = { uid = "r1", id = relic, tier = Items[relic].tier, c = "F" }
			expect(ProfessionOrders.matches(restore, item, never)).toBe(false)
			local keys = ProfessionOrders.restoredKeys(item)
			local hasW = function(key: string)
				return key == keys[2]
			end
			expect(ProfessionOrders.matches(restore, item, hasW)).toBe(true)
			item.c = "W"
			expect(ProfessionOrders.matches(restore, item, hasW)).toBe(false) -- not Fine now
			-- receipt facts count only this cycle's receipts
			local scholar = Orders.ById["Prof047.ArcaneScholarship.Commission"]
			local high, low
			for _, def in Research.List do
				if def.minHouseTier >= 3 then
					high = def.id
				elseif def.minHouseTier <= 2 then
					low = def.id
				end
			end
			local now = t + 3 * 86400
			local receipts = {
				[`research:{low}`] = { Kind = "Research", At = now - 10 },
				[`research:{high}`] = { Kind = "Research", At = ProfessionOrders.cycleStart(scholar, now) - 1 },
			}
			expect(ProfessionOrders.receiptCount(scholar, receipts, now)).toBe(0) -- low tier / last week
			receipts[`research:{high}`].At = now - 5
			expect(ProfessionOrders.receiptCount(scholar, receipts, now)).toBe(1)
			expect(ProfessionOrders.parse(42)).toBeNil()
			expect(ProfessionOrders.parse(string.rep("x", 200))).toBeNil()
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 G commissions | OB-F-51 ProfessionOrderService (real) at a site service desk", function()
		local site = Sinks.List[1].site
		local region = Exploration.SiteById[site].region

		local function setup(xp: { [string]: number }, carried: { any })
			local save = latestSave()
			save.Gold = 0
			save.Professions.Xp = xp
			save.Run = { Carried = carried, MapId = "Map1" }
			local clock = { now = 20000 * 86400 + 3600 }
			local h = harness(save, { Professions047 = true }, clock)
			local standing: { [string]: number } = {}
			local reach: string? = site
			local professions = h.load("Common/ProfessionService")
			professions:Init({ DataService = h.dataService, ReceiptService = h.receipts })
			local orders = h.load("Map/ProfessionOrderService")
			orders:Init({
				RaidService = {
					IsInRun = function()
						return true
					end,
					IsPolice = function()
						return false
					end,
				},
				DataService = h.dataService,
				InventoryService = h.inventory,
				ReceiptService = h.receipts,
				ProfessionService = professions,
				ProgressExtrasService = {
					AddReputation = function(_, _p, kind: string, points: number)
						standing[kind] = (standing[kind] or 0) + points
						return true
					end,
				},
				ServiceDeskService = {
					SiteInReach = function()
						return reach
					end,
				},
			})
			return {
				save = save,
				clock = clock,
				orders = orders,
				professions = professions,
				player = h.player,
				standing = standing,
				net = h.net,
				setReach = function(value: string?)
					reach = value
				end,
			}
		end

		local function gathered(n: number, minTier: number, quality: string): { any }
			local out = {}
			local id: string? = nil
			for templateId in Gathering.LiveItems do
				if Items[templateId].tier >= minTier and not Items[templateId].sourcePending then
					id = templateId
					break
				end
			end
			assert(id, "gathered template")
			for i = 1, n do
				table.insert(out, { uid = `g{i}`, id = id, tier = Items[id].tier, c = quality })
			end
			return out
		end

		it("a rank 3 player can use the advanced service; a rank 2 player cannot (nothing taken)", function()
			local rank2 = setup({ Herbalism = 80 }, gathered(3, 1, "W"))
			expect(rank2.orders:Fulfil(rank2.player, "Prof047.Herbalism.Service")).toBe("ProfessionOrder.NeedsRank")
			expect(#rank2.save.Run.Carried).toBe(3)
			expect(rank2.save.Gold).toBe(0)

			local s = setup({ Herbalism = 240 }, gathered(4, 1, "W"))
			expect(s.professions:Rank(s.player, "Herbalism")).toBe(3)
			expect(s.orders:Fulfil(s.player, "Prof047.Herbalism.Service")).toBe("committed")
			expect(#s.save.Run.Carried).toBe(1) -- three proof items left the bag
			expect(s.save.Gold).toBe(90)
			expect(s.standing[FactionCredit.regionKey(region)]).toBe(1) -- the desk's region
			-- once per day: the same day refuses, the next day needs new proof
			expect(s.orders:Fulfil(s.player, "Prof047.Herbalism.Service")).toBe("ProfessionOrder.DoneToday")
			s.clock.now += 86400
			expect(s.orders:Fulfil(s.player, "Prof047.Herbalism.Service")).toBe("ProfessionOrder.NeedsGoods")
			expect(s.save.Gold).toBe(90)
			-- away from a desk: refused before anything else
			s.setReach(nil)
			expect(s.orders:Fulfil(s.player, "Prof047.Herbalism.Service")).toBe("ServiceDesk.TooFar")
		end)

		it("the rank 4 commission is offered only at rank 4+, needs the real fact and pays once per cycle", function()
			local r3 = setup({ Herbalism = 599 }, gathered(1, 3, "P"))
			expect(r3.orders:Fulfil(r3.player, "Prof047.Herbalism.Commission")).toBe("ProfessionOrder.NeedsRank")

			local s = setup({ Herbalism = 600 }, gathered(1, 3, "W"))
			expect(s.orders:Fulfil(s.player, "Prof047.Herbalism.Commission")).toBe("ProfessionOrder.NeedsGoods")
			s.save.Run.Carried[1].c = "P"
			expect(s.orders:Fulfil(s.player, "Prof047.Herbalism.Commission")).toBe("committed")
			expect(s.save.Gold).toBe(450)
			expect(s.save.Professions.Xp.Herbalism).toBe(660) -- the commission's bounded xp
			expect(#s.save.Run.Carried).toBe(0)
			-- a second delivery the same week pays nothing
			table.insert(s.save.Run.Carried, gathered(1, 3, "P")[1])
			expect(s.orders:Fulfil(s.player, "Prof047.Herbalism.Commission")).toBe("ProfessionOrder.DoneThisWeek")
			expect(s.save.Gold).toBe(450)
			expect(#s.save.Run.Carried).toBe(1)
			s.clock.now += 7 * 86400
			expect(s.orders:Fulfil(s.player, "Prof047.Herbalism.Commission")).toBe("committed")
			expect(s.save.Gold).toBe(900)
			-- the Professions tab snapshot shows it done this cycle
			local last: any = nil
			for _, entry in s.net.sent do
				if entry.remote == "ProfessionSnapshot" then
					last = entry.args[1]
				end
			end
			expect(last ~= nil and last.orders["Prof047.Herbalism.Commission"] == true).toBe(true)
			expect(last.orders["Prof047.Herbalism.Service"]).toBeNil()
		end)

		it("a receipt commission needs this week's committed research; reading it takes nothing", function()
			local s = setup({ ArcaneScholarship = 600 }, {})
			expect(s.orders:Fulfil(s.player, "Prof047.ArcaneScholarship.Commission")).toBe(
				"ProfessionOrder.NeedsRecord"
			)
			local high: string? = nil
			for _, def in Research.List do
				if def.minHouseTier >= 3 then
					high = def.id
					break
				end
			end
			s.save.Receipts[`research:{high}`] = { Kind = "Research", At = s.clock.now - 60 }
			expect(s.orders:Fulfil(s.player, "Prof047.ArcaneScholarship.Commission")).toBe("committed")
			expect(s.save.Receipts[`research:{high}`] ~= nil).toBe(true)
			expect(s.save.Gold).toBe(450)
		end)

		-- FA-0.47-15 (OB-G-69): the repeatable salvage commission of the Resonator Chip
		it("FA-0.47-15 salvage: the bible source, its own desk, quantities unchanged, a reasonable time", function()
			local entry = Orders.SalvageById["Prof047.Salvage.HorizonLock"]
			local src = Sources.ById[entry.source]
			expect(`{entry.item} {entry.site}`).toBe(`{src.item} {src.site}`)
			expect(entry.item).toBe(CHIP)
			expect(Restoration.ById[entry.profile].site).toBe(entry.site)
			-- the authored consumer quantities are unchanged
			local thunder = recipeFixture.recipes["SP.Recipe.ThunderRelay"]
			local relay: any = nil
			for _, row in Recipes047F.List do
				if row.id == "SP.Recipe.ThunderRelay" then
					relay = row
				end
			end
			expect(relay.valuables[CHIP]).toBe(2)
			expect(thunder ~= nil).toBe(true)
			local need = 2
			for _, id in { "GDE.Research.024", "GDE.Research.072" } do
				for _, req in Research047.ById[id].valuables do
					if req.templateId == CHIP then
						expect(req.count).toBe(6)
						need += req.count
					end
				end
			end
			expect(Sinks.ById["GDE.Service.Material." .. CHIP].quantity).toBe(1)
			-- time to complete: the quest chip + perWeek a week covers 2 + 6 + 6 within 8 weeks
			expect(need).toBe(14)
			expect(entry.perWeek >= 1 and entry.perWeek <= 7).toBe(true)
			expect(math.ceil((need - 1) / entry.perWeek) <= 8).toBe(true)
			expect(rowStatus("OB-G-69")).toBe("IMPLEMENTED")
		end)

		it("FA-0.47-15 salvage: one chip per verified A.D08 repair, capped a week, receipts per slot", function()
			local entry = Orders.SalvageById["Prof047.Salvage.HorizonLock"]
			local s = setup({}, {}) -- rank 1 on every track: no rank gate
			local profile = Restoration.ById[entry.profile]
			local function chips(): number
				local n = 0
				for _, item in s.save.Stash do
					n += if item.id == CHIP then 1 else 0
				end
				for _, item in (s.save.Recovery and s.save.Recovery.Inbox) or {} do
					n += if item.id == CHIP then 1 else 0
				end
				return n
			end
			local repairs = 0
			local function repair(prefix: string?, at: number?)
				repairs += 1
				s.save.Receipts[`{prefix or profile.receipt}:u{repairs}:D`] =
					{ Kind = "Restoration", At = at or (s.clock.now - 30) }
			end
			s.setReach(entry.site)
			expect(s.orders:Fulfil(s.player, entry.id)).toBe("ProfessionOrder.SalvageNeedsRepair") -- no idle path
			-- another district's repair and last week's repair are no proof
			repair(Restoration.ById["GDE.Restore.A.D09"].receipt)
			repair(nil, ProfessionOrders.salvageWeek(s.clock.now) * Orders.SalvageWeek - 1)
			expect(s.orders:Fulfil(s.player, entry.id)).toBe("ProfessionOrder.SalvageNeedsRepair")
			repair()
			s.setReach(Sinks.List[1].site ~= entry.site and Sinks.List[1].site or nil)
			expect(s.orders:Fulfil(s.player, entry.id) ~= "committed").toBe(true) -- only its own desk
			s.setReach(entry.site)
			expect(s.orders:Fulfil(s.player, entry.id)).toBe("committed")
			expect(chips()).toBe(1)
			-- one repair pays once
			expect(s.orders:Fulfil(s.player, entry.id)).toBe("ProfessionOrder.SalvageNeedsRepair")
			for _ = 1, entry.perWeek + 2 do
				repair()
			end
			for _ = 2, entry.perWeek do
				expect(s.orders:Fulfil(s.player, entry.id)).toBe("committed")
			end
			expect(chips()).toBe(entry.perWeek)
			expect(s.orders:Fulfil(s.player, entry.id)).toBe("ProfessionOrder.SalvageWeekDone")
			for slot = 1, entry.perWeek do
				expect(s.save.Receipts[(ProfessionOrders.salvageKey(entry, s.clock.now, slot))] ~= nil).toBe(true)
			end
			-- next week: this week's surplus repairs do not carry over; a new repair pays
			s.clock.now += Orders.SalvageWeek
			expect(s.orders:Fulfil(s.player, entry.id)).toBe("ProfessionOrder.SalvageNeedsRepair")
			repair()
			expect(s.orders:Fulfil(s.player, entry.id)).toBe("committed")
			expect(chips()).toBe(entry.perWeek + 1)
			expect(s.save.Professions.Xp.Restoration).toBeNil() -- pays a chip, nothing else
		end)

		it("no combat stats change: equipment, loadout and stats are untouched", function()
			local s = setup({ Herbalism = 600 }, gathered(1, 3, "P"))
			local before = serde.encode("json", { s.save.Equipped, s.save.Level, s.save.Identity })
			expect(s.orders:Fulfil(s.player, "Prof047.Herbalism.Commission")).toBe("committed")
			expect(serde.encode("json", { s.save.Equipped, s.save.Level, s.save.Identity })).toBe(before)
			for _, path in
				{
					"src/server/Services/Map/ProfessionOrderService.luau",
					"src/shared/Util/ProfessionOrders.luau",
					"src/shared/Config/ProfessionOrders047.luau",
				}
			do
				local text = source(path)
				for _, word in
					{
						"GearService",
						"CombatService",
						"PlayerStateService",
						"StatusService",
						"SpellService",
						"Equipped",
					}
				do
					expect(`{path} {word} {string.find(text, word, 1, true) ~= nil}`).toBe(`{path} {word} false`)
				end
			end
		end)

		it("no public crafting / research / garden / restoration station reappears (FA-0.47-11)", function()
			local text = source("src/server/Services/Map/ProfessionOrderService.luau")
			for _, word in
				{
					"CraftingService",
					"ResearchService",
					"GardenService",
					"RequestRestore",
					"Build.part",
					"Instance.new",
					"Station",
					"SP.Public",
					"Prompts.create",
				}
			do
				expect(`{word} {string.find(text, word, 1, true) ~= nil}`).toBe(`{word} false`)
			end
			-- the orders are served at the existing site desks only (reach check, no new desk)
			expect(string.find(text, "ServiceDeskService:SiteInReach(player)", 1, true) ~= nil).toBe(true)
			-- an order names no facility, recipe, research project, plot or bench
			for _, order in Orders.List do
				for _, field in { "where", "station", "recipe", "project", "garden", "bench" } do
					expect(`{order.id} {field} {order[field] == nil}`).toBe(`{order.id} {field} true`)
				end
			end
		end)

		it("the Professions tab shows them; the remote, strings and flag exist", function()
			local tabs = source("src/client/Util/MenuTabs.luau")
			expect(string.find(tabs, "professionOrders(ctx, track, s.orders or {})", 1, true) ~= nil).toBe(true)
			expect(string.find(tabs, 'Net.get("RequestProfessionOrder"):FireServer(order.id)', 1, true) ~= nil).toBe(
				true
			)
			local profession = source("src/server/Services/Common/ProfessionService.luau")
			expect(string.find(profession, "ProfessionOrders.doneMap(", 1, true) ~= nil).toBe(true)
			expect(string.find(source("src/shared/Net.luau"), '"RequestProfessionOrder"', 1, true) ~= nil).toBe(true)
			for _, path in
				{
					"src/server/Services/Map/ProfessionOrderService.luau",
					"src/server/Services/Common/CommissionSourceService.luau",
					"src/shared/Util/ProfessionOrders.luau",
					"src/client/Util/MenuTabs.luau",
				}
			do
				for key in string.gmatch(source(path), '"((%u%a+)%.[%w%.]+)"') do
					if
						string.match(key, "^ProfessionOrder%.")
						or string.match(key, "^CommissionSource%.")
						or string.match(key, "^Ui%.Professions%.")
					then
						expect(`{key} {Strings[key] ~= nil}`).toBe(`{key} true`)
					end
				end
			end
			expect(Features.Flags.Professions047.default).toBe(false)
			expect(Orders.Flag).toBe("Professions047")
			-- IMPLEMENTED, or RUNTIME_VERIFIED once a Studio bench records it (G-BENCH-3)
			local status = rowStatus("OB-F-51") or ""
			local closed = string.sub(status, 1, 11) == "IMPLEMENTED" or string.sub(status, 1, 16) == "RUNTIME_VERIFIED"
			expect(`OB-F-51 {closed}`).toBe("OB-F-51 true")
		end)
	end)
end
