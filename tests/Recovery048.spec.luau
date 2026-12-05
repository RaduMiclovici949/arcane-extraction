--!strict
-- 0.48 WP07 Recovery and pacing (PX01-29, PX05-01..30, PX05-41..60; Bible
-- §21 / §22 / §28). Pure rules (RecoveryRules, Readiness048, TxAck, Refusal,
-- Config/Recovery048) and the real RecoveryService under the Lune service
-- harness: the recap equals the settlement record, no purchase prompt can
-- appear after a loss, readiness verdicts match Admission.verdict, recovery
-- is not farmable, refusals carry a reason + next action, pending is not
-- rejected, and flag off is inert.

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Config = Runtime.require("ReplicatedStorage/Shared/Config/Recovery048")
	local RecoveryRules = Runtime.require("ReplicatedStorage/Shared/Util/RecoveryRules")
	local TxAck = Runtime.require("ReplicatedStorage/Shared/Util/TxAck")
	local Refusal = Runtime.require("ReplicatedStorage/Shared/Util/Refusal")
	local FeatureFlags = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")
	local Features = Runtime.require("ReplicatedStorage/Shared/Config/Features")
	local Strings = Runtime.require("ReplicatedStorage/Shared/Config/Strings")
	local Text = Runtime.require("ReplicatedStorage/Shared/Util/Text")
	local Activities = Runtime.require("ReplicatedStorage/Shared/Config/Activities")
	local Regions = Runtime.require("ReplicatedStorage/Shared/Config/Regions")
	local Expedition = Runtime.require("ReplicatedStorage/Shared/Config/Expedition")
	local PlayerConfig = Runtime.require("ReplicatedStorage/Shared/Config/Player")
	local Data = Runtime.require("ReplicatedStorage/Shared/Config/Data")
	local GuideRules = Runtime.require("ReplicatedStorage/Shared/Util/GuideRules")
	local Admission = Runtime.require("ServerScriptService/Server/Util/Admission")
	local Readiness = Runtime.require("ServerScriptService/Server/Util/Readiness048")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
	local SaveGuard = Runtime.require("ServerScriptService/Server/Util/SaveGuard")

	local NOW = 1_800_000_000

	local function item(uid: string, name: string, tier: number?): any
		return { id = "T." .. name, name = name, tier = tier or 1, uid = uid }
	end

	-- A settlement record as RaidService writes it (data.Settlements) and the
	-- summary every step receives (RaidService summaryOf(record), field by field).
	local function settlementRecord(outcome: string, reason: string?, items: { any }, extra: { [string]: any }?): any
		local record: any = {
			Id = "run-" .. outcome,
			Outcome = outcome,
			MapId = "Map1",
			Reason = reason,
			Gold = 40,
			Items = items,
			StartedAt = NOW - 300,
			At = NOW,
			Done = {},
		}
		for key, value in extra or {} do
			record[key] = value
		end
		return record
	end
	local function summaryOf(record: any): any
		return {
			outcome = record.Outcome,
			runId = record.Id,
			mapId = record.MapId,
			gateId = record.GateId,
			reason = record.Reason,
			gold = record.Gold,
			items = record.Items,
			startedAt = record.StartedAt,
			role = record.Role,
			brought = record.Brought,
			settledAt = record.At,
			lossClass = record.LossClass,
			lostReal = record.LostReal,
		}
	end

	local function ctx(extra: { [string]: any }?): any
		local c: any = {
			place = "Tavern",
			pending = false,
			kitDue = false,
			inbox = 0,
			lossStreak = 0,
			gold = 120,
			stash = 7,
			level = 4,
			house = false,
		}
		for key, value in extra or {} do
			c[key] = value
		end
		return c
	end

	local function names(rows: { any }): string
		local out = {}
		for _, row in rows do
			table.insert(out, row.N)
		end
		table.sort(out)
		return table.concat(out, ",")
	end

	describe("0.48 WP07 | recap = the authoritative settlement record (PX05-01..04, PX01-29)", function()
		it("a defeat: recorded reason and cause, actually lost vs given back by a Sigil, free-kit count", function()
			local record = settlementRecord("Died", "Killed by a Bandit", {
				item("a", "Oak Wand"),
				item("b", "Silver Ring", 2),
				item("c", "Ward Robe"),
			}, { LossClass = "Hostile", LostReal = 2 })
			-- after every settlement step: the Sigil gave "b" back to the stash
			local owned = RecoveryRules.ownedUids({ Stash = { { uid = "b", id = "T.Silver Ring", tier = 2 } } })
			local recap = RecoveryRules.recap(summaryOf(record), owned, { c = true })
			expect(recap.Id).toBe(record.Id)
			expect(recap.O).toBe(record.Outcome)
			expect(recap.Map).toBe(record.MapId)
			expect(recap.At).toBe(record.At)
			expect(recap.Gold).toBe(record.Gold)
			expect(recap.Why).toBe("Defeated")
			expect(recap.Cause).toBe("Killed by a Bandit") -- the recorded cause, as is
			expect(recap.Class).toBe("Hostile")
			expect(names(recap.Lost)).toBe("Oak Wand,Ward Robe")
			expect(names(recap.Back)).toBe("Silver Ring")
			expect(recap.Free).toBe(1)
			-- lost + given back = exactly the record's items
			expect(#recap.Lost + #recap.Back).toBe(#record.Items)
			-- rows carry a name and a tier only: no item ids, no hidden stats
			for _, row in recap.Lost do
				for key in row do
					expect(key == "N" or key == "T" or key == "F").toBe(true)
				end
			end
		end)

		it("an extraction lists what was brought home; an arrest lists the confiscated and the kept", function()
			local extracted =
				RecoveryRules.recap(summaryOf(settlementRecord("Extracted", nil, { item("x", "Gold Cup") })), {}, nil)
			expect(extracted.Why).toBe("Extracted")
			expect(names(extracted.Kept)).toBe("Gold Cup")
			expect(#extracted.Lost).toBe(0)
			expect(extracted.Cause).toBe(nil)
			local arrestRecord = settlementRecord("Arrested", "arrested by Officer", { item("loot", "Candlestick") }, {
				Brought = { "wand" },
			})
			local owned = RecoveryRules.ownedUids({
				Stash = {},
				Equipped = { Wand = { uid = "wand", id = "OakWand", tier = 1 }, Spells = {} },
			})
			local arrested = RecoveryRules.recap(summaryOf(arrestRecord), owned, nil)
			expect(arrested.Why).toBe("Arrested")
			expect(names(arrested.Lost)).toBe("Candlestick")
			expect(#arrested.Kept).toBe(1)
		end)

		it("technical ends are told apart from play (PX05-51 / 52) and never get a cause or a tip", function()
			for reason, class in Config.Reasons do
				local outcome = if reason == "Disconnected while Red"
						or reason == "Left the game while Red"
						or reason == "your body was found while you were away"
					then "Died"
					else "Returned"
				local recap = RecoveryRules.recap(summaryOf(settlementRecord(outcome, reason, {})), {}, nil)
				expect(recap.Why).toBe(class)
				expect(recap.Cause).toBe(nil)
				expect(RecoveryRules.suggestion(recap)).toBe(nil)
				expect(Strings.en[`Recovery.Why.{class}`] ~= nil).toBe(true)
			end
			expect(RecoveryRules.isTechnical("Disconnected")).toBe(true)
			expect(RecoveryRules.isTechnical("Defeated")).toBe(false)
			expect(RecoveryRules.reasonClass("Died", "Killed")).toBe("Defeated")
			expect(RecoveryRules.reasonClass("Returned", "something new")).toBe("Returned")
		end)

		it("long lists are capped (the rest is counted) and a tip needs recorded evidence (PX05-05)", function()
			local many = {}
			for i = 1, Config.MaxRows + 5 do
				table.insert(many, item(`u{i}`, `Thing{i}`))
			end
			local recap = RecoveryRules.recap(
				summaryOf(settlementRecord("Died", "Killed", many, { LossClass = "Unknown" })),
				{},
				nil
			)
			expect(#recap.Lost).toBe(Config.MaxRows)
			expect(recap.More).toBe(5)
			expect(RecoveryRules.suggestion(recap)).toBe(nil) -- "Unknown": no guess
			recap.Class = "Fall"
			expect(RecoveryRules.suggestion(recap)).toBe("Recovery.Tip.Fall")
		end)

		it("view: retained facts after a loss, pending hides unconfirmed rewards (PX05-03 / PX05-54)", function()
			local recap = RecoveryRules.recap(summaryOf(settlementRecord("Died", "Killed", {})), {}, nil)
			recap.Xp = { action = 10, extraction = 0, discoveries = 0, discoveryXp = 0 }
			local settled = RecoveryRules.view(recap, ctx())
			expect(settled.state).toBe("Settled")
			expect(settled.xp ~= nil).toBe(true)
			expect(settled.retained.gold).toBe(120)
			expect(settled.goldKind).toBe("Lost")
			local pending = RecoveryRules.view(recap, ctx({ pending = true }))
			expect(pending.state).toBe("Pending")
			expect(pending.xp).toBe(nil)
			local extracted = RecoveryRules.view(
				RecoveryRules.recap(summaryOf(settlementRecord("Extracted", nil, {})), {}, nil),
				ctx()
			)
			expect(extracted.goldKind).toBe("Banked")
			expect(extracted.retained).toBe(nil)
			expect(extracted.repeated).toBe(false)
			-- repeated failures (PX05-14) at the guide's threshold
			local streak = RecoveryRules.view(recap, ctx({ lossStreak = Activities.LossStreakRecovery }))
			expect(streak.repeated).toBe(true)
		end)
	end)

	describe("0.48 WP07 | no sales pressure, voluntary choices (PX05-09 / 10 / 20)", function()
		local SALES = { "store", "shop", "buy", "purchase", "robux", "premium", "offer", "deal", "sale" }
		it("after any loss the choices are recover / practice / other / leave only, never a store", function()
			for _, outcome in { "Died", "Arrested" } do
				for _, c in { ctx({ kitDue = true }), ctx({ inbox = 2 }), ctx({ place = "Map" }) } do
					local recap = RecoveryRules.recap(summaryOf(settlementRecord(outcome, "Killed", {})), {}, nil)
					for _, choice in RecoveryRules.choices(recap, c) do
						expect(table.find(Config.Choices, choice.id) ~= nil).toBe(true)
						local words = string.lower(Text.get(choice.key) .. " " .. Text.get(choice.note or choice.key))
						for _, word in SALES do
							expect(`{choice.key}: {string.find(words, word, 1, true) ~= nil}`).toBe(
								`{choice.key}: false`
							)
						end
					end
				end
			end
		end)

		it("no Recovery text sells anything, and no recovery module can open a purchase", function()
			local source = fs.readFile("src/shared/Config/Strings048/Recovery.luau")
			for value in string.gmatch(source, '%]%s*=%s*"(.-)",\n') do
				local lower = string.lower(value)
				for _, word in { "robux", "purchase", "buy ", "store", "premium" } do
					expect(`{value}: {string.find(lower, word, 1, true) ~= nil}`).toBe(`{value}: false`)
				end
			end
			for _, path in
				{
					"src/server/Services/Common/RecoveryService.luau",
					"src/shared/Util/RecoveryRules.luau",
					"src/server/Util/Readiness048.luau",
					"src/client/Util/RecapView.luau",
					"src/client/Controllers/Common/RecoveryController.luau",
					"src/client/Controllers/Common/RunResultController.luau",
				}
			do
				local code = fs.readFile(path)
				for _, banned in
					{
						"MarketplaceService",
						"PromptProductPurchase",
						"PromptGamePassPurchase",
						"PurchaseService",
						"RequestMockPurchase",
						"RequestShop",
						"Entitlement",
					}
				do
					expect(`{path} {banned} {string.find(code, banned, 1, true) ~= nil}`).toBe(`{path} {banned} false`)
				end
			end
		end)

		it("there is no rematch button: the only expedition entry stays the map board", function()
			for _, id in Config.Choices do
				expect(id ~= "Again" and id ~= "Rematch" and id ~= "Queue").toBe(true)
			end
			local code = fs.readFile("src/client/Util/RecapView.luau")
			expect(string.find(code, "RequestJoinMap", 1, true)).toBe(nil)
		end)
	end)

	describe("0.48 WP07 | readiness preview (PX05-12, PX05-21..30)", function()
		local function member(level: number, tiers: { number }, last: string?, settledAt: number?): any
			return {
				name = "P",
				level = level,
				equippedTiers = tiers,
				lastMapId = last,
				lastSettledAt = settledAt,
				power = 1,
			}
		end
		local function target(mapId: string, open: boolean?): any
			return { mapId = mapId, region = Regions.ByMapId[mapId], regionOpen = open ~= false, now = NOW }
		end
		it("the verdict is Admission.verdict exactly, with the next legitimate action", function()
			local cases = {
				{ member(1, { 1 }), target("Map1") }, -- admitted
				{ member(1, { 1 }), target("Silverport") }, -- level
				{ member(40, { 3 }), target("Map1") }, -- gear above tier
				{ member(5, { 1 }, "Map1", NOW - 10), target("Map1") }, -- reentry cooldown
				{ member(5, { 1 }), target("Moonspire", false) }, -- closed
			}
			for _, case in cases do
				local text, kind = Admission.verdict(case[1], case[2])
				local t2, k2 = Readiness.verdictOf(case[1], case[2])
				expect(t2).toBe(text)
				expect(k2).toBe(kind)
				local model = Readiness.build({
					mapId = case[2].mapId,
					region = case[2].region,
					verdictText = text,
					verdictKind = kind,
					equippedTiers = case[1].equippedTiers,
					kitDue = false,
					flags = {},
				})
				expect(model.admitted).toBe(text == nil)
				expect(model.text).toBe(text)
				expect(model.kind).toBe(kind)
				if kind then
					expect(model.nextKey).toBe(Config.VerdictNext[kind])
					expect(Strings.en[model.nextKey] ~= nil).toBe(true)
				end
			end
		end)

		it("states loss, Ghost protection, law, leaving, extraction and honest danger; warns weak gear", function()
			local model = Readiness.build({
				mapId = "Silverport",
				region = Regions.ByMapId.Silverport,
				equippedTiers = { 1, 1 },
				kitDue = false,
				flags = { ExtractionRoutes = true, Encounters = true },
			})
			local keys = {}
			for _, row in model.rows do
				keys[row.key] = true
				expect(Strings.en[row.key] ~= nil).toBe(true)
				-- never imply safety or a guaranteed win (PX05-28 / PX05-30)
				local lower = string.lower(Text.format(row.key, row.args or {}))
				expect(string.find(lower, "you will win", 1, true)).toBe(nil)
				expect(string.find(lower, "guaranteed", 1, true)).toBe(nil)
			end
			for _, key in
				{
					"Recovery.Ready.GearBelow",
					"Recovery.Ready.Danger",
					"Recovery.Ready.Loss",
					"Recovery.Ready.Ghost",
					"Recovery.Ready.Crime",
					"Recovery.Ready.Arrest",
					"Recovery.Ready.Leave",
					"Recovery.Ready.Extract",
					"Recovery.Ready.Routes",
					"Recovery.Ready.Boss",
				}
			do
				expect(`{key} {keys[key] == true}`).toBe(`{key} true`)
			end
			local bare = Readiness.build({
				mapId = "Map1",
				region = Regions.ByMapId.Map1,
				equippedTiers = {},
				kitDue = true,
				flags = {},
			})
			expect(bare.rows[1].key).toBe("Recovery.Ready.NoGearKit")
			expect(bare.admitted).toBe(true)
		end)
	end)

	describe("0.48 WP07 | action-specific errors (PX05-55 / 56 / 57)", function()
		it("every audited refusal has its reason and a next action; flag off = the existing text", function()
			for key, nextKey in Config.NextAction do
				expect(`{key} {Strings.en[key] ~= nil}`).toBe(`{key} true`)
				expect(`{nextKey} {Strings.en[nextKey] ~= nil}`).toBe(`{nextKey} true`)
			end
			for _, nextKey in Config.VerdictNext do
				expect(Strings.en[nextKey] ~= nil).toBe(true)
			end
			FeatureFlags._set("Recovery048", nil)
			expect(Refusal.text("Inventory.YourBagIsFull")).toBe(Text.get("Inventory.YourBagIsFull"))
			expect(Refusal.append("x", "Recovery.Next.Unstuck")).toBe("x")
			FeatureFlags._set("Recovery048", true)
			expect(Refusal.text("Inventory.YourBagIsFull")).toBe(
				`{Text.get("Inventory.YourBagIsFull")} {Text.get("Recovery.Next.BagFull")}`
			)
			expect(Refusal.text("ReservedDrop.BagFullMakeRoom", { name = "Cup" })).toBe(
				`{Text.format("ReservedDrop.BagFullMakeRoom", { name = "Cup" })} {Text.get("Recovery.Next.BagFull")}`
			)
			-- a key without a next action stays exactly as it is
			expect(Refusal.text("Unstuck.YoureFree")).toBe(Text.get("Unstuck.YoureFree"))
			FeatureFlags._set("Recovery048", nil)
		end)

		it("the audited call sites really use the next-action helper", function()
			local sites = {
				["src/server/Services/Common/InventoryService.luau"] = "Inventory.YouCantClaimGear",
				["src/server/Services/Common/QueueService.luau"] = "Queue.ThatRegionIsntOpen",
				["src/server/Services/Common/RaidService.luau"] = "Raid.JoinMapsFromThe",
				["src/server/Services/Map/ReservedDropService.luau"] = "ReservedDrop.BagFullMakeRoom",
				["src/server/Services/Map/ExtractionService.luau"] = "Extraction.ExtractionInterrupted",
				["src/server/Services/Map/EncounterService.luau"] = "Encounter.WasDefeatedRecentlyIt",
				["src/server/Services/Map/MapSessionService.luau"] = "MapSession.WeCouldntConfirmYour",
			}
			for path, key in sites do
				local code = fs.readFile(path)
				expect(`{path} {string.find(code, `Refusal%.text%(%s*"{string.gsub(key, "%.", "%%.")}"`) ~= nil}`).toBe(
					`{path} true`
				)
			end
			expect(
				string.find(
					fs.readFile("src/server/Services/Map/UnstuckService.luau"),
					"Recovery.Next.Unstuck",
					1,
					true
				) ~= nil
			).toBe(true)
		end)
	end)

	describe("0.48 WP07 | acknowledgement: pending is not rejected (PX05-53)", function()
		it("only a server answer makes success or rejection; silence makes Unknown", function()
			local tx = TxAck.new()
			local id = TxAck.send(tx, 0)
			expect(TxAck.tick(tx, 3, 8)).toBe("Pending")
			expect(TxAck.tick(tx, 9, 8)).toBe("Unknown") -- not "Rejected"
			expect(TxAck.answer(tx, id, true)).toBe("Success") -- a late answer still resolves it
			local second = TxAck.send(tx, 10)
			expect(TxAck.answer(tx, id, false, "x")).toBe("Stale") -- the old request's answer
			expect(tx.state).toBe("Pending")
			expect(TxAck.answer(tx, second, false, "Inventory.NothingToClaimThose")).toBe("Rejected")
			expect(tx.reason).toBe("Inventory.NothingToClaimThose")
			expect(TxAck.answer(tx, second, true)).toBe("Stale") -- settled answers are final
			for _, state in { "Pending", "Success", "Rejected", "Unknown" } do
				expect(Strings.en[TxAck.textKey(state)] ~= nil).toBe(true)
			end
		end)
	end)

	describe("0.48 WP07 | pacing (PX05-41..43, 47, 59, 60)", function()
		it("the timer audit classifies every significant timer and its config value exists", function()
			local purposes = {
				Tension = true,
				Anticipation = true,
				Relaxation = true,
				Decision = true,
				Needless = true,
				Safety = true,
			}
			for _, row in Config.Timers do
				expect(`{row.id} {purposes[row.purpose] == true}`).toBe(`{row.id} true`)
				expect(row.keep).toBe(true) -- nothing shortened without founder authority
				if row.config then
					local value: any = Runtime.require(`ReplicatedStorage/Shared/Config/{row.config[1]}`)
					for i = 2, #row.config do
						value = value[row.config[i]]
					end
					expect(`{row.id} {type(value)}`).toBe(`{row.id} number`)
				end
			end
			expect(#Config.Timers >= 12).toBe(true)
		end)

		it("waits are read-only facts: reentry, claims, jobs, research (PX05-42 / 43)", function()
			local data = {
				Expedition = { LastMapId = "Map1", LastSettledAt = NOW - 30 },
				ClaimTimes = { FrostBolt = 500 },
				Crafting = {
					Jobs = { Workshop = { Recipe = "r", EndsAt = 600 }, Cauldron = { Recipe = "s", EndsAt = 100 } },
				},
				Research = { Active = { Id = "x", EndsAt = 900 } },
			}
			local waits = RecoveryRules.waits(data, NOW, 550, { study = { remaining = 60, name = "Fireball" } })
			local byId = {}
			for _, wait in waits do
				byId[wait.id] = wait
				expect(Strings.en[wait.key] ~= nil).toBe(true)
			end
			expect(byId.Reentry.left).toBe(Expedition.ReentryCooldownSeconds - 30)
			expect(byId["Claim.FrostBolt"].left).toBe(500 + PlayerConfig.FreeClaims.FrostBolt.cooldown - 550)
			expect(byId["Craft.Cauldron"].left).toBe(0) -- ready: collect at the facility
			expect(byId["Craft.Workshop"].left).toBe(50)
			expect(byId.Research.left).toBe(350)
			expect(byId.Study.left).toBe(60)
			expect(data.Crafting.Jobs.Cauldron.EndsAt).toBe(100) -- nothing written
		end)

		it("session: what leaving now means, by real run state (PX05-59 / PX05-25)", function()
			expect(RecoveryRules.session(false, nil, nil)).toBe(nil)
			expect(RecoveryRules.session(true, "Ghost", nil).key).toBe("Recovery.Session.Ghost")
			local red = RecoveryRules.session(true, "Red", 2)
			expect(red.key).toBe("Recovery.Session.Red")
			expect(red.resolve).toBe("Recovery.Session.RedResolve")
			expect(red.wanted).toBe(2)
			expect(RecoveryRules.session(true, "Police", nil).key).toBe("Recovery.Session.Police")
		end)

		it("friction categories keep technical problems apart from balance (PX05-60)", function()
			for kind in Config.Technical do
				if Config.Technical[kind] then
					expect(`{kind} {RecoveryRules.friction(kind)}`).toBe(`{kind} Technical`)
				end
			end
			expect(RecoveryRules.friction("Defeated")).toBe("Gameplay")
			expect(RecoveryRules.friction("ClaimRejected")).toBe("Rule")
			expect(RecoveryRules.friction("anything else")).toBe("Experience")
		end)
	end)

	---------------------------------------------------------------------------
	-- The real service under the harness
	---------------------------------------------------------------------------

	local function profile(): any
		local save = Saves.ByVersion[Data.Template.DataVersion]()
		SaveMigrations.run(save)
		return save
	end

	local function harness(opts: { flags: { [string]: boolean }?, place: string? }?)
		local options = opts or {}
		local flags = options.flags or { Recovery048 = true }
		local data = profile()
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(4807, fakes.Players)
		table.insert(fakes.Players.list, player)
		local net = Services.net()
		local noop = function() end
		local state: any = { pending = false, inRun = false, claims = 0, claimOk = true, equipped = { Spells = {} } }
		local settleSteps: { [string]: any } = {}
		local lostCallbacks = {}
		local loadedCallbacks = {}
		local guideSources = {}
		local registry: any = {
			DataService = {
				GetData = function(_, who)
					return if who == player then data else nil
				end,
				OnLoaded = function(_, callback)
					table.insert(loadedCallbacks, callback)
				end,
			},
			RaidService = {
				IsInRun = function()
					return state.inRun
				end,
				HasPendingSettlement = function()
					return state.pending
				end,
				OnSettle = function(_, name, fn)
					settleSteps[name] = fn
				end,
			},
			InventoryService = {
				GetEquipped = function()
					return state.equipped
				end,
				OnRunItemsLost = function(_, callback)
					table.insert(lostCallbacks, callback)
				end,
				ClaimFree = function(_, _who, claimId)
					state.claims += 1
					state.lastClaim = claimId
					if state.claimOk then
						return true, nil
					end
					return false, "Inventory.NothingToClaimThose"
				end,
			},
			ExpeditionService = {
				LossStreak = function()
					return state.streak or 0
				end,
				AdmissionMember = function()
					return { name = "P", level = 1, equippedTiers = { 1 }, power = 1 }
				end,
			},
			QueueService = {
				Admission = function(_, _who, mapId)
					if mapId == "Map1" then
						return nil, nil
					end
					return "Silverport needs wizard level 10. P is level 1.", "Level"
				end,
			},
			SchoolStudyService = {
				View = function()
					return nil
				end,
			},
			ProfessionService = {
				Garden = function()
					return {}
				end,
			},
			AdventureGuideService = {
				RegisterSource = function(_, name, source)
					guideSources[name] = source
				end,
				Invalidate = noop,
			},
		}
		local modules = {
			Net = net,
			FeatureFlags = {
				isEnabled = function(name: string): boolean
					assert(Features.Flags[name] ~= nil, `unknown flag {name}`)
					return flags[name] == true
				end,
				retired = function()
					return false
				end,
			},
			PlaceInfo = {
				kind = function()
					return options.place or "Tavern"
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
		local Service =
			Services.load(Runtime, "ServerScriptService/Server/Services/Common/RecoveryService", env, modules)
		Service:Init(registry)
		Service:Start()
		local function fire(action: any, arg: any?, seq: any?)
			net.get("RequestRecovery").OnServerEvent:Fire(player, action, arg, seq)
		end
		local function last(kind: string): any
			for index = #net.sent, 1, -1 do
				local sent = net.sent[index]
				if sent.remote == "RecoveryState" and sent.args[1].kind == kind then
					return sent.args[1]
				end
			end
			return nil
		end
		local function settle(record: any)
			local summary = summaryOf(record)
			if settleSteps.Recovery then
				settleSteps.Recovery(player, data, summary)
			end
			return summary
		end
		return {
			Service = Service,
			data = data,
			player = player,
			state = state,
			net = net,
			fire = fire,
			last = last,
			settle = settle,
			lost = lostCallbacks,
			steps = settleSteps,
			guide = guideSources,
		}
	end

	describe("0.48 WP07 | RecoveryService", function()
		it("flag off: inert. No settlement step, no answers, nothing saved", function()
			local h = harness({ flags = {} })
			expect(h.steps.Recovery).toBe(nil)
			expect(h.guide.Recovery).toBe(nil)
			h.fire("View")
			h.fire("Status")
			h.fire("Readiness", "Map1")
			h.fire("Claim", "StarterKit", 1)
			expect(#h.net.sent).toBe(0)
			expect(h.state.claims).toBe(0)
			expect(h.data.Experience.Recovery).toBe(nil)
		end)

		it("the settlement step saves the recap of THIS record once; View sends it with choices", function()
			local h = harness()
			for _, callback in h.lost do
				callback(h.player, { { uid = "k", id = "OakWand", bound = true } }, h.data)
			end
			local record = settlementRecord("Died", "Killed by a Bandit", { item("k", "Oak Wand") }, {
				LossClass = "Hostile",
			})
			h.settle(record)
			local saved = h.data.Experience.Recovery.Last
			expect(saved.Id).toBe(record.Id)
			expect(saved.Why).toBe("Defeated")
			expect(saved.Free).toBe(1)
			-- a retried settlement of the same run changes nothing
			saved.Seen = true
			h.settle(record)
			expect(h.data.Experience.Recovery.Last.Seen).toBe(true)
			-- the saved record passes the save guard
			expect(table.concat(SaveGuard.nestedProblems(h.data, Data.Template), "; ")).toBe("")
			h.state.equipped = { Spells = {} } -- nothing equipped: the free kit is due
			h.fire("View")
			local message = h.last("Recap")
			expect(message.recap.id).toBe(record.Id)
			expect(message.recap.outcome).toBe("Died")
			local ids = {}
			for _, choice in message.recap.choices do
				table.insert(ids, choice.id)
			end
			expect(table.concat(ids, ",")).toBe("Recover,Practice,ChangeActivity,Leave")
			-- debrief XP for another run id is ignored; for this run it is attached
			h.Service:AttachDebrief(h.player, "other", { action = 5 })
			expect(h.data.Experience.Recovery.Last.Xp).toBe(nil)
			h.Service:AttachDebrief(h.player, record.Id, { action = 5, extraction = 2, bogus = "x" })
			expect(h.data.Experience.Recovery.Last.Xp.action).toBe(5)
			expect(h.data.Experience.Recovery.Last.Xp.bogus).toBe(nil)
			h.fire("Seen")
			expect(h.data.Experience.Recovery.Last.Seen).toBe(true)
		end)

		it("recovery can't be farmed: the kit claim goes through the owner's rules once per request", function()
			local h = harness()
			local before = h.data.Gold
			h.fire("Claim", "StarterKit", 7)
			local ack = h.last("Ack")
			expect(ack.seq).toBe(7)
			expect(ack.ok).toBe(true)
			expect(h.state.claims).toBe(1)
			expect(h.state.lastClaim).toBe("StarterKit")
			-- only the recovery kit, never another claim or an invented one
			h.fire("Claim", "FrostBolt", 8)
			h.fire("Claim", "StarterKit") -- no seq: no acknowledgement, nothing done
			h.fire("Claim", "StarterKit", -1)
			h.fire("Claim", "StarterKit", 0 / 0)
			expect(h.state.claims).toBe(1)
			-- a refusal is a verified rejection with the owner's reason
			h.state.claimOk = false
			h.fire("Claim", "StarterKit", 9)
			local refused = h.last("Ack")
			expect(refused.seq).toBe(9)
			expect(refused.ok).toBe(false)
			expect(refused.key).toBe("Inventory.NothingToClaimThose")
			expect(h.data.Gold).toBe(before)
			-- the service has no grant path of its own
			local code = fs.readFile("src/server/Services/Common/RecoveryService.luau")
			for _, grant in { "CreateItem", ":Deliver(", "AddGold", "grantClaim", "ReceiptService" } do
				expect(`{grant} {string.find(code, grant, 1, true) ~= nil}`).toBe(`{grant} false`)
			end
		end)

		it("readiness answers with the queue's own verdict; status is read only", function()
			local h = harness()
			h.fire("Readiness", "Silverport")
			local model = h.last("Readiness").readiness
			expect(model.admitted).toBe(false)
			expect(model.kind).toBe("Level")
			expect(model.text).toBe("Silverport needs wizard level 10. P is level 1.")
			h.fire("Readiness", "Map1")
			expect(h.last("Readiness").readiness.admitted).toBe(true)
			h.fire("Readiness", "NoSuchMap")
			h.fire("Readiness", 42)
			expect(h.last("Readiness").readiness.mapId).toBe("Map1")
			h.data.Crafting = { Jobs = { Workshop = { Recipe = "r", EndsAt = 0 } }, Tracked = {} }
			local snapshot = table.clone(h.data.Crafting.Jobs.Workshop)
			h.fire("Status")
			local status = h.last("Status").status
			expect(typeof(status.waits)).toBe("table")
			expect(h.data.Crafting.Jobs.Workshop.EndsAt).toBe(snapshot.EndsAt)
			-- in a map, readiness is not answered (only before entry)
			local map = harness({ place = "Map" })
			map.fire("Readiness", "Map1")
			expect(map.last("Readiness")).toBe(nil)
		end)

		it("bad requests are dropped: unknown actions, long args, wrong types", function()
			local h = harness()
			h.fire("Grant")
			h.fire(42)
			h.fire("View", string.rep("x", 64))
			h.fire("Readiness", "Map1", 1.5)
			expect(#h.net.sent).toBe(0)
		end)

		it("registers a valid, flag-gated practice row with the Adventure Guide (PX05-14 / 15)", function()
			local h = harness()
			local source = h.guide.Recovery
			expect(source ~= nil).toBe(true)
			for _, row in source.rows do
				expect(GuideRules.validate(row)).toBe(nil)
				expect(table.find(row.flags, "Recovery048") ~= nil).toBe(true)
				expect(Strings.en[`Guide.Act.{row.key}.Title`] ~= nil).toBe(true)
				expect(row.risk).toBe("Safe")
			end
			h.state.streak = 0
			expect(source.facts(h.player, h.data).recoveryPractice).toBe(false)
			h.state.streak = Activities.LossStreakRecovery
			expect(source.facts(h.player, h.data).recoveryPractice).toBe(true)
		end)

		it("an arrest's confiscated pouch items join the recap's lost list once (WP07 seam)", function()
			local Rules = Runtime.require("ReplicatedStorage/Shared/Util/RecoveryRules")
			local recap: any = { Lost = {}, More = 0 }
			local seen = {}
			local items =
				{ { uid = "p1", id = "Val_SilverChalice", tier = 1 }, { uid = "p1", id = "Val_SilverChalice" } }
			Rules.addConfiscated(recap, items, seen)
			expect(#recap.Lost).toBe(1)
			expect(recap.Lost[1].T).toBe(1)
			Rules.addConfiscated(recap, items, seen)
			expect(#recap.Lost).toBe(1)
		end)
	end)
end
