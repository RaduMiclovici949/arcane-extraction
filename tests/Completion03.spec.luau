--!strict
-- 0.3 completion phase: arrest outcome (real RaidService), and the further
-- completion systems added to this file as they land.
-- "Regression | ..." = intended 0.3 behavior.

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect

	describe("Regression | 0.4 authored NPC data", function()
		it("carries every roster schedule and resolves each authored route to physical waypoints", function()
			local records = Runtime.require("ServerScriptService/Server/Util/AuthoredNpcContent")
			local rosterSize = 0
			for id, record in records do
				rosterSize += 1
				expect(#record.schedule).toBe(8)
				for _, row in record.schedule do
					if string.find(row.anchor, ".route.", 1, true) then
						local route = record.routes[row.anchor]
						assert(route and #route > 1, `Missing route {row.anchor} for {id}`)
						for _, waypoint in route do
							assert(not record.routes[waypoint], `Nested route {waypoint} for {id}`)
						end
					end
				end
			end
			expect(rosterSize).toBe(101)
		end)
	end)

	-- A real RaidService with a fake inventory that keeps items in `data`.
	local function raidWorld(data: any)
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(31, fakes.Players)
		table.insert(fakes.Players.list, player)
		local ended = {}
		local inventory = {
			MovePackedIntoBag = function()
				for _, item in data.Packed do
					table.insert(data.Run.Carried, item)
				end
				data.Packed = {}
			end,
			ConfiscateRunItems = function(_, _, keep)
				local taken = {}
				for i = #data.Run.Carried, 1, -1 do
					if not keep[data.Run.Carried[i].uid] then
						table.insert(taken, table.remove(data.Run.Carried, i))
					end
				end
				return taken
			end,
			MoveBagToStash = function()
				local moved = data.Run.Carried
				data.Run.Carried = {}
				for _, item in moved do
					table.insert(data.Stash, item)
				end
				return moved
			end,
			LoseRunItems = function()
				local lost = data.Run.Carried
				data.Run.Carried = {}
				return lost
			end,
			Refresh = function() end,
			OnInventoryLoaded = function() end,
		}
		local raid = Services.load(Runtime, "ServerScriptService/Server/Services/Common/RaidService", env, {
			Net = Services.net(),
		})
		raid:Init({
			DataService = {
				GetData = function(_, p)
					return if p == player then data else nil
				end,
				AddGold = function(_, _, amount)
					data.Gold += amount
					return true, amount
				end,
				OnLoaded = function() end,
				OnReleasing = function() end,
				SaveNow = function() end,
			},
			InventoryService = inventory,
			TravelService = {},
		})
		raid:OnRunEnded(function(_, summary)
			table.insert(ended, summary)
		end)
		return raid, player, ended
	end

	describe("Regression | arrest outcome (no prison)", function()
		it("brought items are kept, loot and coins are confiscated, the run ends once", function()
			local data = Saves.ByVersion[14]()
			data.Run = nil
			data.Stash = {}
			data.Gold = 0
			data.Packed = { { uid = "brought-1", id = "Val_HexBag", tier = 1, c = "F" } }
			local raid, player = raidWorld(data)
			expect(raid:StartRun(player, "Map1")).toBe(true)
			expect(data.Run.Brought[1]).toBe("brought-1")
			table.insert(data.Run.Carried, { uid = "loot-1", id = "Val_SilverChalice", tier = 1, c = "F" })
			raid:MarkRed(player)
			raid:AddCarriedGold(player, 120)
			local summary = raid:Arrest(player, "arrested by an officer")
			expect(summary.outcome).toBe("Arrested")
			expect(#data.Stash).toBe(1)
			expect(data.Stash[1].uid).toBe("brought-1")
			expect(#summary.items).toBe(1)
			expect(summary.items[1].uid).toBe("loot-1")
			expect(data.Gold).toBe(0) -- carried coins confiscated
			expect(data.Run).toBeNil()
			expect(raid:Arrest(player, "again")).toBeNil() -- one terminal outcome
			expect(raid:Die(player, "again")).toBeNil()
		end)
		it("only Red runs can be arrested", function()
			local data = Saves.ByVersion[14]()
			data.Run = nil
			data.Packed = {}
			local raid, player = raidWorld(data)
			raid:StartRun(player, "Map1")
			expect(raid:Arrest(player, "ghost")).toBeNil()
			expect(data.Run ~= nil).toBe(true)
		end)
	end)

	describe("Regression | Soulbound Pouch, Eternal Vault, presets (StorageRules)", function()
		local StorageRules = Runtime.require("ServerScriptService/Server/Util/StorageRules")
		local ItemLedger = Runtime.require("ServerScriptService/Server/Util/ItemLedger")
		it("the pouch takes small valuables and scrolls, never gear; 1 free slot, max 4", function()
			expect((StorageRules.canPouch({ uid = "a", id = "Val_HexBag" }))).toBe(true)
			expect((StorageRules.canPouch({ uid = "b", id = "Scroll_MinorHeal" }))).toBe(true)
			expect((StorageRules.canPouch({ uid = "c", id = "Armor_ApprenticeRobe" }))).toBe(false)
			expect(StorageRules.pouchCapacity(0)).toBe(1)
			expect(StorageRules.pouchCapacity(9)).toBe(4)
		end)
		it("the Eternal Vault refuses free-kit (bound) items", function()
			expect((StorageRules.canEternal({ uid = "a", id = "Armor_ApprenticeRobe" }))).toBe(true)
			expect((StorageRules.canEternal({ uid = "b", id = "Armor_ApprenticeRobe", bound = true }))).toBe(false)
			expect((StorageRules.canEternal({ uid = "c", id = "Scroll_MinorHeal" }))).toBe(false)
		end)
		it("arrest confiscates pouch items found during the run only", function()
			local pouch = { { uid = "old", id = "X" }, { uid = "brought", id = "X" }, { uid = "found", id = "X" } }
			local taken = StorageRules.pouchConfiscated(pouch, { brought = true }, { old = true })
			expect(table.concat(taken, ",")).toBe("found")
		end)
		it("a preset re-equips owned items once each and lists the missing ones", function()
			local stash = { { uid = "r1", id = "Armor_ApprenticeRobe" }, { uid = "t1", id = "Tome_FrostBolt" } }
			local plan, missing = StorageRules.planPreset(stash, {
				Spells = { "Tome_FrostBolt", "Tome_FrostBolt" },
				Armor = "Armor_ApprenticeRobe",
				Bag = "",
				Wand = "Wand_Nope",
				Trinket = "",
			})
			expect(#plan).toBe(2)
			expect(table.concat(missing, ",")).toBe("Wand_Nope,Tome_FrostBolt")
		end)
		it("slots already holding the wanted item aren't reported missing (found in Studio)", function()
			local plan, missing = StorageRules.planPreset({}, {
				Spells = { "Tome_FrostBolt" },
				Armor = "Armor_ApprenticeRobe",
				Bag = "",
				Wand = "",
				Trinket = "",
			}, {
				Spells = { { uid = "s", id = "Tome_FrostBolt" } },
				Armor = { uid = "r", id = "Armor_ApprenticeRobe" },
			})
			expect(#plan).toBe(0)
			expect(#missing).toBe(0)
		end)
		it("the ledger audit sees an item in both the stash and the Eternal Vault as a duplicate", function()
			local data = Saves.ByVersion[15]()
			table.insert(data.Stash, { uid = "dup", id = "Val_HexBag", tier = 1 })
			data.Storage.Eternal = { { uid = "dup", id = "Val_HexBag", tier = 1 } }
			local report = ItemLedger.audit(data)
			expect(report.ok).toBe(false)
			expect(report.duplicates[1].uid).toBe("dup")
		end)
	end)

	describe("Regression | boss encounters (F02)", function()
		local EncounterRules = Runtime.require("ServerScriptService/Server/Util/EncounterRules")
		local Contribution = Runtime.require("ServerScriptService/Server/Util/Contribution")
		it("three beats by health", function()
			expect(EncounterRules.phase(1)).toBe(1)
			expect(EncounterRules.phase(0.6)).toBe(2)
			expect(EncounterRules.phase(0.2)).toBe(3)
			expect(EncounterRules.phase(0 / 0)).toBe(1)
		end)
		it("a wipe clears that attempt's credit but keeps the instance and its receipt key", function()
			local instance = EncounterRules.new("H.B1:job:1")
			local key = EncounterRules.receiptKey(instance)
			Contribution.record(instance.ledger, 1, 500) -- attempt 1: only player 1
			EncounterRules.wipe(instance)
			expect(instance.attempt).toBe(2)
			Contribution.record(instance.ledger, 2, 300) -- attempt 2: only player 2
			local eligible = EncounterRules.succeed(instance)
			expect(table.concat(eligible, ",")).toBe("2")
			expect(EncounterRules.receiptKey(instance)).toBe(key)
			expect(#EncounterRules.succeed(instance)).toBe(0) -- settles once
		end)
		it("idle presence never counts", function()
			local instance = EncounterRules.new("H.B1:job:2")
			expect(#EncounterRules.succeed(instance)).toBe(0)
		end)
	end)

	describe("Regression | scheduled NPC decisions", function()
		local NpcRoutine = Runtime.require("ServerScriptService/Server/Util/NpcRoutine")
		local rows = {
			{ at = "06:00", activity = "Sleep", anchor = "A.home" },
			{ at = "12:00", activity = "Trade", anchor = "A.route.work" },
		}
		local routes = { { id = "A.route.work", points = { "A.home", "A.road", "A.work" } } }
		it("walks to the current row's anchor; a route resolves to its last point", function()
			local d = NpcRoutine.decide(rows, "13:00", { ["A.work"] = true }, false, nil, routes)
			expect(d.anchor).toBe("A.work")
			expect(d.activity).toBe("Trade")
		end)
		it("an unbound anchor fails closed (stays put)", function()
			local d = NpcRoutine.decide(rows, "07:00", {}, false, nil, routes)
			expect(d.anchor).toBeNil()
		end)
		it("danger: shelter if bound, else cower in place", function()
			expect(NpcRoutine.decide(rows, "13:00", { shelter = true }, true, "shelter", routes).anchor).toBe("shelter")
			local d = NpcRoutine.decide(rows, "13:00", { ["A.work"] = true }, true, "shelter", routes)
			expect(d.anchor).toBeNil()
			expect(d.activity).toBe("cower")
		end)
	end)

	describe("Regression | equipment mechanics (sets, enhancement effects, combat model gate)", function()
		local GearBonuses = Runtime.require("ReplicatedStorage/Shared/Util/GearBonuses")
		local CombatMath = Runtime.require("ReplicatedStorage/Shared/Util/CombatMath")
		it("a set bonus needs both pieces; only one set is active", function()
			expect(#GearBonuses.setBonus({ Wand = { id = "Wand_EmberStaff" } })).toBe(0)
			local mods =
				GearBonuses.setBonus({ Wand = { id = "Wand_EmberStaff" }, Armor = { id = "Armor_FirewovenRobe" } })
			expect(#mods).toBe(1)
			expect(mods[1].stat).toBe("fireDamage")
			expect(mods[1].value).toBe(0.04)
		end)
		it("an enhanced trinket scales its numeric traits 2% per level; un-enhanced gear is unchanged", function()
			local mods = {
				{ source = "gear:4:Trinket:ManaPearl", stat = "maxMana", value = 15 },
				{ source = "gear:4:Trinket:Quick", stat = "cooldown", value = 0.9 },
				{ source = "gear:3:Wand:Oak", stat = "projectileRange", value = 1.15 },
			}
			GearBonuses.scaleTrinket(mods, { Trinket = { id = "x", e = 5 } })
			expect(mods[1].value).toBeNear(16.5, 1e-9)
			expect(mods[2].value).toBeNear(0.89, 1e-9)
			expect(mods[3].value).toBe(1.15)
			local plain = { { source = "gear:4:Trinket:ManaPearl", stat = "maxMana", value = 15 } }
			GearBonuses.scaleTrinket(plain, { Trinket = { id = "x" } })
			expect(plain[1].value).toBe(15)
		end)
		it("an enhanced armor adds 1 HP per plate per level (A04)", function()
			expect(GearBonuses.armorBuffer({ Armor = { id = "Armor_ApprenticeRobe", e = 3 } })).toBe(3)
			expect(GearBonuses.armorBuffer({ Armor = { id = "Armor_ApprenticeRobe" } })).toBe(0)
		end)
		it("real crits never happen while the combat model is off", function()
			expect(CombatMath.rollCrit(1, 0)).toBe(false)
		end)
	end)

	describe("Regression | Path mastery XP", function()
		local env = Services.engine(Runtime)
		local IdentityService =
			Services.load(Runtime, "ServerScriptService/Server/Services/Common/IdentityService", env, {
				Net = Services.net(),
			})
		it("0.46 M5.B4: next level = 100 + 20 x level, clamped 1-50; bad input is level 1", function()
			expect(IdentityService.levelOf(0)).toBe(1)
			expect(IdentityService.levelOf(119)).toBe(1)
			expect(IdentityService.levelOf(120)).toBe(2)
			expect(IdentityService.levelOf(260)).toBe(3)
			expect(IdentityService.levelOf(1e9)).toBe(50)
			expect(IdentityService.levelOf(0 / 0)).toBe(1)
		end)
	end)

	describe("Regression | achievements, inspect privacy", function()
		local env = Services.engine(Runtime)
		local AchievementService = Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Common/AchievementService",
			env,
			{ Net = Services.net() }
		)
		local SocialService = Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Common/SocialService",
			env,
			{ Net = Services.net() }
		)
		it("achievements are earned once when their stat reaches the count", function()
			local data = Saves.ByVersion[16]()
			data.Progress = { Achievements = {}, Atlas = {} }
			data.Stats.Extractions = 1
			local first = AchievementService.check(data, 100)
			expect(table.find(first, "FirstEscape") ~= nil).toBe(true)
			expect(#AchievementService.check(data, 200)).toBe(0)
			expect(data.Progress.Achievements.FirstEscape).toBe(100)
		end)
		it("an inspect card shows only public facts (no gold, items or position)", function()
			local data = Saves.ByVersion[16]()
			local card = SocialService.card({ UserId = 5, DisplayName = "Ada" } :: any, data, 3)
			for key in card do
				expect(({
					userId = true,
					name = true,
					level = true,
					lineage = true,
					path = true,
					gearScore = true,
					title = true, -- 0.46 M9.9 worn title
					badges = true, -- 0.46 M9.9 achievement ids
				} :: any)[key]).toBe(true)
			end
			expect(card.gearScore).toBe(3)
		end)
	end)

	describe("Regression | durable direct trades (TradeLedger)", function()
		local TradeLedger = Runtime.require("ServerScriptService/Server/Util/TradeLedger")
		local ItemLedger = Runtime.require("ServerScriptService/Server/Util/ItemLedger")
		local function profile(gold: number, uids: { string }): any
			local stash = {}
			for _, uid in uids do
				table.insert(stash, { uid = uid, id = "Wand_Oak", tier = 1 })
			end
			return { Gold = gold, Stash = stash, Trades = { Escrow = {}, Applied = {}, Open = {} } }
		end
		local function owners(uid: string, ...: any): number
			local n = 0
			for _, save in { ... } do
				for _, location in ItemLedger.locations(save) do
					if location.item.uid == uid and location.place ~= "Trades.Escrow" then
						n += 1
					end
				end
			end
			return n
		end
		it("a full trade: item moves once, gold moves once, the fee leaves the economy", function()
			local store = TradeLedger.memoryStore()
			local seller, buyer = profile(0, { "w1" }), profile(500, {})
			local record = TradeLedger.list(store, seller, 1, "t1", "w1", 100, 5)
			expect(record ~= nil).toBe(true)
			expect(#seller.Stash).toBe(0)
			expect(#seller.Trades.Escrow).toBe(1)
			expect((TradeLedger.accept(store, buyer, 2, "t1"))).toBe(true)
			TradeLedger.sync(store, seller, 1, "t1")
			expect(buyer.Gold).toBe(400)
			expect(seller.Gold).toBe(95)
			expect(owners("w1", seller, buyer)).toBe(1)
			expect(#seller.Trades.Escrow).toBe(0)
		end)
		it("syncing any number of times (crash / reload) changes nothing more", function()
			local store = TradeLedger.memoryStore()
			local seller, buyer = profile(0, { "w1" }), profile(500, {})
			TradeLedger.list(store, seller, 1, "t2", "w1", 100, 5)
			TradeLedger.accept(store, buyer, 2, "t2")
			for _ = 1, 3 do
				TradeLedger.sync(store, buyer, 2, "t2")
				TradeLedger.sync(store, seller, 1, "t2")
			end
			expect(buyer.Gold).toBe(400)
			expect(seller.Gold).toBe(95)
			expect(#buyer.Stash).toBe(1)
		end)
		it("the seller offline: the item stays escrowed (unusable) until they load, then completes", function()
			local store = TradeLedger.memoryStore()
			local seller, buyer = profile(0, { "w1" }), profile(500, {})
			TradeLedger.list(store, seller, 1, "t3", "w1", 100, 5)
			TradeLedger.accept(store, buyer, 2, "t3") -- seller not loaded
			expect(seller.Gold).toBe(0)
			expect(#seller.Stash).toBe(0) -- never usable by the seller again
			TradeLedger.sync(store, seller, 1, "t3") -- next load
			expect(seller.Gold).toBe(95)
			expect(#seller.Trades.Escrow).toBe(0)
		end)
		it("two buyers: only one is accepted; not enough gold is refused; own listing refused", function()
			local store = TradeLedger.memoryStore()
			local seller, alice, bob, poor = profile(0, { "w1" }), profile(500, {}), profile(500, {}), profile(10, {})
			TradeLedger.list(store, seller, 1, "t4", "w1", 100, 5)
			expect((TradeLedger.accept(store, poor, 4, "t4"))).toBe(false)
			expect((TradeLedger.accept(store, seller, 1, "t4"))).toBe(false)
			expect((TradeLedger.accept(store, alice, 2, "t4"))).toBe(true)
			expect((TradeLedger.accept(store, bob, 3, "t4"))).toBe(false)
			expect(bob.Gold).toBe(500)
			expect(poor.Gold).toBe(10)
		end)
		it("cancel returns the item; can't cancel after acceptance; bound items can't be listed", function()
			local store = TradeLedger.memoryStore()
			local seller, buyer = profile(0, { "w1", "w2" }), profile(500, {})
			TradeLedger.list(store, seller, 1, "t5", "w1", 100, 5)
			expect(TradeLedger.cancel(store, seller, 1, "t5")).toBe(true)
			expect(#seller.Stash).toBe(2)
			TradeLedger.list(store, seller, 1, "t6", "w2", 100, 5)
			TradeLedger.accept(store, buyer, 2, "t6")
			expect(TradeLedger.cancel(store, seller, 1, "t6")).toBe(false)
			seller.Stash[1].bound = true
			expect((TradeLedger.list(store, seller, 1, "t7", seller.Stash[1].uid, 100, 5))).toBeNil()
		end)
	end)

	describe("Regression | housing migration plan (not applied to saves)", function()
		local HousingMigration = Runtime.require("ServerScriptService/Server/Util/HousingMigration")
		it("each 0.25 tier maps to the same-named property; nothing is dropped; never a downgrade", function()
			local names = {}
			for tier = 0, 4 do
				local plan = HousingMigration.plan({
					Tier = tier,
					Buildings = { { Type = "Garden" } },
					Furniture = { Seat = "Chair" },
				})
				table.insert(names, plan.property)
				expect(plan.sourceTier).toBe(tier)
				expect(#plan.buildings).toBe(1)
				expect(plan.furniture.Seat).toBe("Chair")
				expect(plan.neighborhood).toBe("Willowbrook")
			end
			expect(table.concat(names, ",")).toBe("TavernRoom,Cottage,Townhouse,Manor,Tower")
			local previous = 0
			for tier = 0, 4 do
				local spots = HousingMigration.chestSpots(HousingMigration.plan({ Tier = tier }))
				expect(spots).toBeAtLeast(previous)
				previous = spots
			end
		end)
		it("malformed houses become the free room, never an error", function()
			expect(HousingMigration.plan(nil).property).toBe("TavernRoom")
			expect(HousingMigration.plan({ Tier = 99 }).property).toBe("Tower")
		end)
	end)

	describe("Regression | progression extras, property migration, chests in the ledger", function()
		local ProgressRules = Runtime.require("ServerScriptService/Server/Util/ProgressRules")
		local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
		local ItemLedger = Runtime.require("ServerScriptService/Server/Util/ItemLedger")
		it("0.46 M9.18: rested = one hour at +25 % after 72 h away (never from a clock going back)", function()
			expect(ProgressRules.restedAfter(0, 1000, 1000 + 3600 * 4)).toBe(0)
			expect(ProgressRules.restedAfter(0, 1000, 1000 + 3600 * 72)).toBe(3600)
			expect(ProgressRules.restedAfter(100, 5000, 1000)).toBe(100)
			expect(ProgressRules.restedTick(3600, 30)).toBe(3570)
			expect(ProgressRules.restedTick(10, 30)).toBe(0)
			expect(ProgressRules.bonusMultiplier(0, true)).toBe(1.25)
			expect(ProgressRules.bonusMultiplier(10, true, 0.1)).toBe(1.55) -- 20 + 25 + 10 = 55 %
			expect(ProgressRules.bonusMultiplier(10, true, 0.5)).toBe(1.55) -- capped
		end)
		it("login reward once per day; the cycle never resets on a missed day", function()
			local gold, day, index = ProgressRules.login(0, 0, 86400 * 10)
			expect(gold).toBe(50)
			expect((ProgressRules.login(day, index, 86400 * 10 + 5))).toBeNil()
			local gold2, _, index2 = ProgressRules.login(day, index, 86400 * 15) -- missed days
			expect(index2).toBe(2)
			expect(gold2).toBe(75)
		end)
		it("reputation and bounded history", function()
			-- 0.46 M9.10: gains scaled to the faction standings (Config/Factions.Gain)
			expect(ProgressRules.reputation({ outcome = "Extracted", gold = 10 }, true).Criminal).toBe(10)
			expect(ProgressRules.reputation({ outcome = "Extracted", role = "Police" }, false).Watch).toBe(10)
			local history = {}
			for i = 1, 60 do
				ProgressRules.pushHistory(history, { RunId = tostring(i) })
			end
			expect(#history).toBe(50) -- 0.46 M9.21
			expect(history[1].RunId).toBe("60")
			expect(ProgressRules.masteryRank(0)).toBe(1) -- 0.46 M5.B5: Initiate
			expect(ProgressRules.masteryRank(250)).toBe(2)
		end)
		it("v18 migrates every house tier to its property and keeps the House for rollback", function()
			local save = Saves.ByVersion[17]()
			save.House = { Tier = 3, Buildings = {}, Furniture = {} }
			SaveMigrations.run(save)
			expect(save.Property.Id).toBe("Manor")
			expect(save.Property.MigratedFrom).toBe(3)
			expect(save.House.Tier).toBe(3)
		end)
		it("house chest items are audited item locations", function()
			local data = Saves.ByVersion[18]()
			data.Stash = { { uid = "x", id = "Val_HexBag", tier = 1 } }
			data.Property.Chests = { { Size = 10, Items = { { uid = "x", id = "Val_HexBag", tier = 1 } } } }
			expect(ItemLedger.audit(data).ok).toBe(false)
		end)
	end)

	describe("Regression | rarity secondaries and the v0.1 spell balance", function()
		local GearRarity = Runtime.require("ReplicatedStorage/Shared/Util/GearRarity")
		local SpellBalance = Runtime.require("ReplicatedStorage/Shared/Config/SpellBalance")
		local Spells = Runtime.require("ReplicatedStorage/Shared/Config/Spells")
		it(
			"secondaries spend exactly the rarity budget over distinct attributes, max 6 each, from the slot pool",
			function()
				math.randomseed(3)
				local rng: any = { -- a Random-like stand-in (Lune tests have no Random global)
					NextInteger = function(_, low: number, high: number)
						return math.random(low, high)
					end,
					NextNumber = function()
						return math.random()
					end,
				}
				for _ = 1, 300 do
					for _, kind in { "Wand", "Armor", "Trinket" } do
						for rarity, budget in GearRarity.Budget do
							local s = GearRarity.roll(rng, kind, rarity)
							local total, count = 0, 0
							for attribute, points in s do
								expect(table.find(GearRarity.Pools[kind], attribute) ~= nil).toBe(true)
								expect(points).toBeAtMost(GearRarity.MaxPerAttribute)
								expect(points).toBeAtLeast(1)
								total += points
								count += 1
							end
							local expectedCount = math.min(GearRarity.Attributes[rarity], #GearRarity.Pools[kind])
							if budget > 0 and expectedCount > 0 then
								expect(total).toBe(budget)
								expect(count).toBe(expectedCount)
							end
						end
					end
				end
				expect(next(GearRarity.roll(rng, "Bag", "Divine"))).toBeNil()
			end
		)
		it("secondaries become modifiers (Mult stats shrink below 1)", function()
			local mods = GearRarity.modifiers("Wand", { s = { damage = 3, cooldown = 2 } })
			local byStat = {}
			for _, m in mods do
				byStat[m.stat] = m.value
			end
			expect(byStat.damageBonus).toBeNear(0.03, 1e-9)
			expect(byStat.cooldown).toBeNear(0.99, 1e-9)
		end)
		it("the v0.1 balance covers all 62 spells and only real ids", function()
			local n = 0
			for id in SpellBalance.ById do
				expect(Spells[id] ~= nil).toBe(true)
				n += 1
			end
			expect(n).toBe(62)
			expect(SpellBalance.ById.Fireball.damage).toBe(22)
			expect(SpellBalance.ById.Fireball.cooldown).toBe(1.2)
		end)
	end)

	describe("Regression | aim assist, disconnect markers", function()
		local AimAssist = Runtime.require("StarterPlayer/StarterPlayerScripts/Client/Util/AimAssist")
		local roblox = require("@lune/roblox") :: any
		local Vector2, Vector3 = roblox.Vector2, roblox.Vector3
		it("aim assist picks the nearest on-screen target within the radius only", function()
			local picked = AimAssist.pick({
				{ screen = Vector2.new(100, 100), world = Vector3.new(1, 0, 0), onScreen = true },
				{ screen = Vector2.new(520, 300), world = Vector3.new(2, 0, 0), onScreen = true },
				{ screen = Vector2.new(505, 305), world = Vector3.new(3, 0, 0), onScreen = false },
			}, Vector2.new(500, 300))
			expect(picked).toBe(Vector3.new(2, 0, 0))
			expect(
				AimAssist.pick(
					{ { screen = Vector2.new(0, 0), world = Vector3.zero, onScreen = true } },
					Vector2.new(500, 300)
				)
			).toBeNil()
		end)
		it("a disconnect death marker is taken once and must match the run", function()
			local env = Services.engine(Runtime)
			local DisconnectService =
				Services.load(Runtime, "ServerScriptService/Server/Services/Map/DisconnectService", env, {})
			local store = DisconnectService.memoryStore()
			store.set(7, "run-1")
			expect(store.take(7)).toBe("run-1")
			expect(store.take(7)).toBeNil()
		end)
	end)

	describe("Regression | cross-server market (index + trade records)", function()
		local TradeLedger = Runtime.require("ServerScriptService/Server/Util/TradeLedger")
		local MarketIndex = Runtime.require("ServerScriptService/Server/Util/MarketIndex")
		local function profile(gold: number, uids: { string }): any
			local stash = {}
			for _, uid in uids do
				table.insert(stash, { uid = uid, id = "Wand_Oak", tier = 1 })
			end
			return { Gold = gold, Stash = stash, Trades = { Escrow = {}, Applied = {}, Open = {} } }
		end
		it(
			"search finds open listings cheapest first; a buyer on another server buys; the seller settles on load",
			function()
				local records, index = TradeLedger.memoryStore(), TradeLedger.memoryStore()
				local now = os.time()
				local seller, other, buyer = profile(0, { "a" }), profile(0, { "b" }), profile(500, {})
				TradeLedger.expiresAt = now + 3600
				TradeLedger.list(records, seller, 1, "m1", "a", 120, 6)
				TradeLedger.list(records, other, 2, "m2", "b", 90, 5)
				TradeLedger.expiresAt = nil
				MarketIndex.add(
					index,
					{ tradeId = "m1", templateId = "Wand_Oak", price = 120, seller = 1, expiresAt = now + 3600 }
				)
				MarketIndex.add(
					index,
					{ tradeId = "m2", templateId = "Wand_Oak", price = 90, seller = 2, expiresAt = now + 3600 }
				)
				local found = MarketIndex.search(index, "Wand_Oak", nil, now)
				expect(found[1].tradeId).toBe("m2")
				expect((TradeLedger.accept(records, buyer, 3, "m2"))).toBe(true)
				MarketIndex.remove(index, "Wand_Oak", "m2")
				expect(#MarketIndex.search(index, "Wand_Oak", nil, now)).toBe(1)
				TradeLedger.sync(records, other, 2, "m2") -- seller's next load, any server
				expect(other.Gold).toBe(85)
				expect(buyer.Gold).toBe(410)
			end
		)
		it("an expired listing can't be bought and returns to the seller on sync", function()
			local records = TradeLedger.memoryStore()
			local seller, buyer = profile(0, { "a" }), profile(500, {})
			TradeLedger.expiresAt = os.time() - 1
			TradeLedger.list(records, seller, 1, "m3", "a", 100, 5)
			TradeLedger.expiresAt = nil
			expect((TradeLedger.accept(records, buyer, 2, "m3"))).toBe(false)
			TradeLedger.sync(records, seller, 1, "m3")
			expect(#seller.Stash).toBe(1)
			expect(#seller.Trades.Escrow).toBe(0)
		end)
	end)

	describe("Regression | Ascension execution rules and entitlement effects", function()
		local Ascension = Runtime.require("ServerScriptService/Server/Util/Ascension")
		it("ascending resets gold-funded brooms and chest contents, keeps chest ownership", function()
			local data = Saves.ByVersion[18]()
			data.Level = 100
			data.OwnedBrooms = { "Oak" }
			data.Property.Chests = { { Size = 10, Items = { { uid = "c1", id = "Val_HexBag", tier = 1 } } } }
			Ascension.apply(data, 1)
			expect(#data.OwnedBrooms).toBe(0)
			expect(#data.Property.Chests).toBe(1)
			expect(#data.Property.Chests[1].Items).toBe(0)
			expect(data.Ascension.Rank).toBe(1)
		end)
		it("the Hollow King event runs a bound boss variant", function()
			local Events = Runtime.require("ReplicatedStorage/Shared/Config/Events")
			local Encounters = Runtime.require("ReplicatedStorage/Shared/Config/Encounters")
			local king = Events.ById.HollowKing
			expect(king.runtime).toBe("Boss")
			expect(Encounters.ById[king.variants[1]] ~= nil).toBe(true)
		end)
	end)
end
