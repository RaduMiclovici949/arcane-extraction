--!strict
-- 0.47 E closure custody (docs/audits/0.47/E/SPECIAL_LOOT.md, "Custody"):
--   OB-E-21 a secret's artifact lost before extraction is never permanently
--           unreachable: the secret re-yields it once per loss to an account
--           that holds no copy (Util/SecretCustody, SecretCustodyService,
--           ExplorationService), with no repeated Atlas credit.
--   OB-E-22 "unidentified until appraised", narrowed by founder FA-0.47-07:
--           only the few mysterious finds of Config/Unidentified047; rarity
--           always shows; appraisal (fee or lens) reveals in one Transact;
--           save v29.

local Roblox = require("@lune/roblox")
local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime, Test)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Items = Runtime.require(Shared .. "Config/Items")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Data = Runtime.require(Shared .. "Config/Data")
	local Unidentified = Runtime.require(Shared .. "Config/Unidentified047")
	local Special = Runtime.require(Shared .. "Config/SpecialLoot047")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Bosses047 = Runtime.require(Shared .. "Config/Items/Bosses047")
	local Identification = Runtime.require(Shared .. "Util/Identification")
	local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
	local Appraisal = Runtime.require(Shared .. "Util/Appraisal")
	local ExploreRules = Runtime.require(Shared .. "Util/ExploreRules")
	local SecretCustody = Runtime.require("ServerScriptService/Server/Util/SecretCustody")
	local SpecialLoot = Runtime.require("ServerScriptService/Server/Util/SpecialLoot047")
	local ReceiptLedger = Runtime.require("ServerScriptService/Server/Util/ReceiptLedger")
	local SaveGuard = Runtime.require("ServerScriptService/Server/Util/SaveGuard")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
	local ItemLedger = Runtime.require("ServerScriptService/Server/Util/ItemLedger")

	local MIRROR = "GDE.Item.TheMirroroftheAbsentCourt" -- tier 4 Mythical, the one live unidentified source
	local flags: { [string]: boolean } = {}
	local fakeFlags = {
		isEnabled = function(name: string)
			return flags[name] == true
		end,
	}

	describe("0.47 E custody | OB-E-22 the unidentified set is narrow (FA-0.47-07)", function()
		it("eight bible mystery finds, all real relic valuables, never cursed; the flag is new and off", function()
			expect(#Unidentified.Ids).toBe(8)
			for _, id in Unidentified.Ids do
				local template = Items[id]
				expect(`{id} {template ~= nil}`).toBe(`{id} true`)
				expect(`{id} {template.kind}`).toBe(`{id} Valuable`)
				expect(`{id} cursed {template.cursed == true}`).toBe(`{id} cursed false`) -- no silent curses
			end
			expect(Features.Flags.Unidentified047.default).toBe(false)
			expect(Features.Profiles.Gameplay.Unidentified047).toBe(true)
			for _, key in
				{
					"Ui.ItemUi.Unidentified",
					"Ui.ItemUi.CategoryRelic",
					"Ui.ItemUi.CategoryItem",
					"Ui.Appraiser.Identified",
					"Appraisal.Identified",
					"Ui.LootReveal.AppraiseToReveal",
					"Explore.ReclaimTrail",
					"Explore.Reclaimed",
					"Explore.ReclaimedThisRun",
				}
			do
				expect(`{key} {Strings.en[key] ~= nil}`).toBe(`{key} true`)
			end
		end)

		it(
			"always identified: equipment, boss rewards, Perfect Echoes, secret artifacts / relics, jackpot items",
			function()
				local never: { [string]: string } = {}
				for _, row in Special.List do
					if row.path == "Jackpot" or row.path == "Secret" then
						never[row.id] = `special {row.group}`
					end
				end
				for _, secret in Exploration.SecretById do
					for _, id in SpecialLoot.secretGrants(secret.id, secret.reward) do
						never[id] = "secret artifact / relic"
					end
				end
				for _, template in Bosses047 do
					never[template.id] = "boss reward"
				end
				local count = 0
				for id, template in Items do
					if type(template) == "table" and template.kind then
						if template.theme == "Jackpot" then
							never[id] = "jackpot collectible"
						elseif template.kind ~= "Valuable" then
							never[id] = `kind {template.kind}`
						end
						if Identification.spawnsUnidentified(id) then
							count += 1
							expect(`{id} {never[id] or "ok"}`).toBe(`{id} ok`)
							-- never a secret's own grant; a puzzle-cache relic (0.47 E closure
							-- OB-E-24) is owed back by its cache, keyed by its trigger secret
							local puzzle = Special.ById[id] and Special.ById[id].path == "PuzzleCache"
							expect(SecretCustody.secretOf(id)).toBe(if puzzle then Special.ById[id].requires else nil)
						end
					end
				end
				expect(count).toBe(8)
			end
		)

		it(
			"ordinary loot never needs appraisal: container / pool loot is identified, sells and trades as before",
			function()
				flags.Unidentified047, flags.RareProvenance = true, true
				for id, template in Items do
					if type(template) == "table" and (template.theme or template.dropPool) then
						expect(`{id} {Identification.spawnsNow(id)}`).toBe(`{id} false`)
					end
				end
				local ordinary = { uid = "o1", id = "Val_DriedMandrake", tier = 1, c = "F" }
				expect(Identification.isUnidentified(ordinary)).toBe(false)
				expect(Identification.redact(ordinary)).toBe(ordinary)
				expect((ItemRules.sellPrice(ordinary) or 0) > 0).toBe(true)
				local echo = { uid = "e1", id = "GDE.Boss.0008" }
				expect(ItemRules.tradeBlockReason(echo)).toBeNil()
				flags.Unidentified047, flags.RareProvenance = false, false
			end
		)
	end)

	describe("0.47 E custody | OB-E-22 the client sees rarity, never identity", function()
		local template = Items[MIRROR]
		local real = { uid = "m1", id = MIRROR, tier = template.tier, c = "P", u = true, lk = true }

		it("the redacted copy keeps uid, tier, rarity, slots and marks; no name, value, condition or lore", function()
			local copy = Identification.redact(real)
			expect(copy.uid).toBe("m1")
			expect(copy.id).toBe("Unidentified.Relic")
			expect(Items[copy.id]).toBeNil()
			expect(copy.tier).toBe(template.tier)
			expect(copy.u).toBe(true)
			expect(copy.lk).toBe(true)
			expect(copy.c).toBeNil()
			expect(ItemRules.rarityOf(copy)).toBe(template.rarity)
			expect(ItemRules.slotsOf(copy)).toBe(ItemRules.slotsOf(real))
			for key, value in copy do
				expect(`{key} {value == template.displayName or value == template.lore or value == MIRROR}`).toBe(
					`{key} false`
				)
			end
			-- the teaser: rarity + category, never the name
			expect(Identification.name(copy)).toBe(`Unidentified {template.rarity} relic`)
			expect(Identification.name(real)).toBe(`Unidentified {template.rarity} relic`)
			expect(Identification.name({ uid = "x", id = "Val_DriedMandrake" })).toBe(
				Items.Val_DriedMandrake.displayName
			)
			-- lists: untouched when nothing is unidentified, else a redacted copy
			local plain = { { uid = "a", id = "Val_DriedMandrake", tier = 1 } }
			expect(Identification.redactList(plain)).toBe(plain)
			local mixed = Identification.redactList({ plain[1], real })
			expect(mixed[1]).toBe(plain[1])
			expect(mixed[2].id).toBe("Unidentified.Relic")
		end)

		it("its loot card still sends the rarity (reveal colour, sound, effects); no value", function()
			local card =
				Identification.card(real, { id = MIRROR, c = "P", uid = "m1", rarity = template.rarity, value = 999 })
			expect(card.rarity).toBe(template.rarity)
			expect(card.u).toBe(true)
			expect(card.value).toBe(0)
			expect(card.c).toBeNil()
			expect(card.id).toBe("Unidentified.Relic")
			local plainCard = { id = "Val_DriedMandrake", uid = "o", rarity = "Common", value = 3 }
			expect(Identification.card({ uid = "o", id = "Val_DriedMandrake" }, plainCard)).toBe(plainCard)
		end)

		it("appraisal fee is the bible 20 x tier on both sides; can't be traded until appraised", function()
			expect(Appraisal.fee(real)).toBe(20 * template.tier)
			expect(Appraisal.fee(Identification.redact(real))).toBe(20 * template.tier)
			expect(Appraisal.refusal(Identification.redact(real))).toBeNil()
			expect(ItemRules.tradeBlockReason(real) ~= nil).toBe(true)
			expect(ItemRules.tradeBlockReason(Identification.redact(real)) ~= nil).toBe(true)
			local known = table.clone(real)
			known.u, known.lk = nil, nil
			expect(ItemRules.tradeBlockReason(known)).toBeNil() -- Mythical: tradable once identified
			expect(Appraisal.report(real).identified).toBe(true)
			expect(Appraisal.report(known).identified).toBeNil()
		end)
	end)

	describe("0.47 E custody | OB-E-22 spawn, snapshot and appraisal (real services)", function()
		local lensId: string? = nil
		for _, row in Special.List do
			if row.group == "Lens" and (Items[row.id] :: any).appraises >= 4 then
				lensId = row.id
			end
		end

		local function setup()
			local data: any = Saves.ByVersion[29]()
			data.Gold = 500
			local net = Services.net()
			local env, fakes = Services.engine(Runtime)
			local player = Services.player(1, fakes.Players)
			table.insert(fakes.Players.list, player)
			local dataService = {
				GetData = function(_, p)
					return if p == player then data else nil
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
			}
			local modules = { Net = net, FeatureFlags = fakeFlags }
			local Inventory =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/InventoryService", env, modules)
			Inventory:Init({ DataService = dataService })
			local catalogued: { string } = {}
			local Appraiser = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/AppraisalService",
				Services.engine(Runtime),
				{
					Net = net,
					FeatureFlags = fakeFlags,
					PlaceInfo = {
						kind = function()
							return "Tavern"
						end,
					},
				}
			)
			Appraiser:Init({
				DataService = dataService,
				InventoryService = Inventory,
				RaidService = {
					IsInRun = function()
						return false
					end,
				},
				ProgressionService = {
					CatalogueEntries = function(_, _player, keys)
						for _, key in keys do
							table.insert(catalogued, key)
						end
						return #keys
					end,
				},
			})
			return data, player, net, Inventory, Appraiser, catalogued
		end

		local function lastSnapshot(net: any): any
			for i = #net.sent, 1, -1 do
				if net.sent[i].remote == "InventorySnapshot" then
					return net.sent[i].args[1]
				end
			end
			return nil
		end

		it("only a set item found with the flags on is unidentified; everything else spawns identified", function()
			local _, _, _, Inventory = setup()
			flags.Unidentified047, flags.RareProvenance = true, true
			expect(Inventory:CreateLoot(MIRROR).u).toBe(true)
			expect(Inventory:CreateLoot("Val_DriedMandrake").u).toBeNil()
			expect(Inventory:CreateLoot("GDE.Boss.0008").u).toBeNil() -- a Perfect Echo
			expect(Inventory:CreateLoot("GDE.Flex.0141").u).toBeNil() -- a secret relic
			expect(Inventory:CreateLoot("Val_StarboundCompass").u).toBeNil() -- a jackpot collectible
			flags.RareProvenance = false -- no appraiser: never spawn a mystery nobody can solve
			expect(Inventory:CreateLoot(MIRROR).u).toBeNil()
			flags.Unidentified047 = false
			expect(Inventory:CreateLoot(MIRROR).u).toBeNil()
		end)

		it("the snapshot never carries an unidentified item's id; the save keeps it", function()
			local data, player, net, Inventory = setup()
			Inventory:Refresh(player)
			local snap = lastSnapshot(net)
			local seen = false
			for _, item in snap.stash do
				expect(item.id == MIRROR).toBe(false)
				if item.uid == "uid-v29-mirror" then
					seen = true
					expect(item.u).toBe(true)
					expect(item.r).toBe(Items[MIRROR].rarity)
				end
			end
			expect(seen).toBe(true)
			expect(data.Stash[#data.Stash].id).toBe(MIRROR) -- the server's own record is real
		end)

		it("the fee path reveals it in one step: gold taken, flag cleared, Grimoire catalogued", function()
			flags.RareProvenance = true
			local data, player, net, _, Appraiser, catalogued = setup()
			local report = Appraiser:Appraise(player, "uid-v29-mirror")
			expect(report ~= nil).toBe(true)
			expect(report.name).toBe(Items[MIRROR].displayName)
			expect(report.identified).toBe(true)
			expect(report.fee).toBe(20 * Items[MIRROR].tier)
			expect(data.Gold).toBe(500 - 20 * Items[MIRROR].tier)
			expect(data.Stash[#data.Stash].u).toBeNil()
			expect(data.Stash[#data.Stash].uid).toBe("uid-v29-mirror") -- same item, same UID
			expect(catalogued[1]).toBe(MIRROR)
			-- the client snapshot now shows it by name
			local snap = lastSnapshot(net)
			expect(snap.stash[#snap.stash].id).toBe(MIRROR)
			-- appraising again: an ordinary (identified) appraisal, nothing more revealed
			local again = Appraiser:Appraise(player, "uid-v29-mirror")
			expect(again.identified).toBeNil()
			flags.RareProvenance = false
		end)

		it("not enough gold: refused, nothing changes", function()
			flags.RareProvenance = true
			local data, player, _, _, Appraiser = setup()
			data.Gold = 5
			local report, problem = Appraiser:Appraise(player, "uid-v29-mirror")
			expect(report).toBeNil()
			expect(problem).toBe("Appraisal.NotEnoughGold")
			expect(data.Stash[#data.Stash].u).toBe(true)
			flags.RareProvenance = false
		end)

		it("the lens path reveals it and uses the lens up instead of the fee", function()
			flags.RareProvenance, flags.SpecialLoot047 = true, true
			expect(lensId ~= nil).toBe(true)
			local data, player, _, _, Appraiser = setup()
			table.insert(data.Stash, { uid = "lens-1", id = lensId, tier = Items[lensId :: string].tier })
			local report = Appraiser:Appraise(player, "uid-v29-mirror", true)
			expect(report ~= nil).toBe(true)
			expect(report.fee).toBe(0)
			expect(report.identified).toBe(true)
			expect(data.Gold).toBe(500)
			local lensLeft, mirror = false, nil
			for _, item in data.Stash do
				if item.uid == "lens-1" then
					lensLeft = true
				elseif item.uid == "uid-v29-mirror" then
					mirror = item
				end
			end
			expect(lensLeft).toBe(false)
			expect(mirror.u).toBeNil()
			flags.RareProvenance, flags.SpecialLoot047 = false, false
		end)

		it("a transaction can clear `u` but never set it", function()
			local _, player, _, Inventory = setup()
			local ok = Inventory:Transact(
				player,
				{ reason = "Cheat", setFields = { uid = "uid-v29-mirror", fields = { u = true } } }
			)
			expect(ok).toBe(false)
		end)
	end)

	describe("0.47 E custody | OB-E-22 save v29", function()
		it("v28 -> v29: existing items stay identified (a stray flag is removed); the guard accepts it", function()
			expect(Data.Template.DataVersion).toBeAtLeast(29)
			local save = Saves.ByVersion[28]()
			save.Stash[1].u = true -- never existed before v29
			SaveMigrations.run(save)
			expect(save.DataVersion).toBeAtLeast(29)
			for _, at in ItemLedger.locations(save) do
				expect(at.item.u).toBeNil()
			end
			expect(SaveGuard.check(save, Data.Template)).toBe("ok")
		end)
		it("a v29 save with an unidentified item is ok; a bad flag anywhere refuses the save", function()
			expect(SaveGuard.check(Saves.ByVersion[29](), Data.Template)).toBe("ok")
			for _, bad in { false, "yes", 1 } do
				local save = Saves.ByVersion[29]()
				save.Stash[#save.Stash].u = bad
				expect(SaveGuard.check(save, Data.Template)).toBe("malformed")
			end
			local inbox = Saves.ByVersion[29]()
			inbox.Recovery.Inbox = { { uid = "r1", id = MIRROR, tier = 4, u = "true" } }
			expect(SaveGuard.check(inbox, Data.Template)).toBe("malformed")
			-- a save from a newer version is refused as before
			local future = Saves.ByVersion[29]()
			future.DataVersion = Data.Template.DataVersion + 1
			expect(SaveGuard.check(future, Data.Template)).toBe("future")
		end)
	end)

	describe("0.47 E custody | OB-E-21 a lost secret artifact can be recovered", function()
		it("pure rules: owed only after a loss of a solved secret's item that is held nowhere", function()
			local secret = Exploration.SecretById["GDE.Secret.H.D01.1"]
			local ids = SecretCustody.itemsOf(secret.id)
			expect(table.concat(ids, ",")).toBe("GDE.Flex.0021,GDE.Flex.0141")
			expect(SecretCustody.secretOf("GDE.Flex.0141")).toBe(secret.id)
			expect(SecretCustody.secretOf("Val_DriedMandrake")).toBeNil()
			local data: any = { Quests = {}, Receipts = {} }
			local none = function()
				return false
			end
			-- an unsolved secret owes nothing (the first solve grants normally)
			expect(#SecretCustody.markLost(data, ids, none)).toBe(0)
			data.Quests.ItemClaims = { [ExploreRules.claimKey(secret.id)] = true }
			-- still held somewhere (e.g. a Sigil restored it): nothing owed
			expect(#SecretCustody.markLost(data, ids, function()
				return true
			end)).toBe(0)
			expect(#SecretCustody.markLost(data, { "GDE.Flex.0141", "Val_DriedMandrake" }, none)).toBe(1)
			expect(SecretCustody.isOwed(data, "GDE.Flex.0141")).toBe(true)
			expect(table.concat(SecretCustody.reclaimable(data, secret.id, none), ",")).toBe("GDE.Flex.0141")
			-- holding it again clears the mark (no second copy later)
			expect(SecretCustody.clearHeld(data, function(id)
				return id == "GDE.Flex.0141"
			end)).toBe(1)
			expect(#SecretCustody.reclaimable(data, secret.id, none)).toBe(0)
			expect(ReceiptLedger.validKey(SecretCustody.reclaimKey(secret.id, string.rep("f", 36)))).toBe(true)
		end)

		it("real services: lose -> recover once -> no duplicate while held -> recover after another loss", function()
			local net = Services.net()
			local markers: { any } = {}
			local secret = Exploration.SecretById["GDE.Secret.H.D01.1"]
			for i, step in secret.steps do
				local part = Roblox.Instance.new("Part")
				part.Name = `{secret.id}.step.{i}`
				part:SetAttribute("SecretId", secret.id)
				part:SetAttribute("Step", i)
				part:SetAttribute("StepKind", step.kind)
				table.insert(markers, part)
			end
			local engine = Services.engine(Runtime, {
				CollectionService = {
					GetTagged = function(_, tag)
						return if tag == "ExploreStep" then markers else {}
					end,
					GetInstanceAddedSignal = function()
						return Services.signal()
					end,
					AddTag = function() end,
				},
			})
			local handlers: { [any]: (any) -> () } = {}
			local allOn = {
				isEnabled = function()
					return true
				end,
			}
			local Explore =
				Services.load(Runtime, "ServerScriptService/Server/Services/Map/ExplorationService", engine, {
					Net = net,
					FeatureFlags = allOn,
					RateLimit = {
						new = function()
							return function()
								return true
							end
						end,
					},
					Prompts = {
						create = function(part)
							return { part = part }
						end,
						onTriggered = function(prompt, handler)
							handlers[prompt.part] = handler
						end,
					},
				})
			local data: any = {
				Receipts = {},
				Quests = {},
				Progress = { Atlas = {} },
				Stash = {},
				Grimoire = {},
				Unlocks = {},
				Run = { Id = "run-1", Carried = {} },
			}
			local discovered, made = 0, 0
			local onChanged: any, onReleased: any, settle: any = nil, nil, nil
			local function holds(_, _player, id)
				for _, place in { data.Stash, data.Run.Carried } do
					for _, item in place do
						if item.id == id then
							return true
						end
					end
				end
				return false
			end
			local inventory = {
				GetFreeBagSlots = function()
					return 10
				end,
				CreateIntoBag = function(_, _player, id)
					made += 1
					table.insert(data.Run.Carried, { uid = `u{made}`, id = id })
					return true
				end,
				HoldsTemplate = holds,
				OnChanged = function(_, callback)
					onChanged = callback
				end,
			}
			local receipts = {
				Claim = function(_, _player, key, kind, apply)
					if ReceiptLedger.has(data.Receipts, key) then
						return "duplicate"
					end
					apply(data)
					ReceiptLedger.record(data.Receipts, key, kind, 1)
					return "committed"
				end,
			}
			local reserved = {
				CanDrop = function()
					return false
				end,
				Holds = function()
					return false
				end,
				OnReleased = function(_, callback)
					onReleased = callback
				end,
			}
			Explore:Init({
				DataService = {
					GetData = function()
						return data
					end,
				},
				RaidService = {
					IsInRun = function()
						return true
					end,
				},
				ReceiptService = receipts,
				InventoryService = inventory,
				ReservedDropService = reserved,
				AchievementService = {
					OnDiscovered = function() end,
					Discover = function()
						discovered += 1
						return true
					end,
				},
				UnlockService = { Grant = function() end },
				FixtureService = { OnUsed = function() end },
			})
			Explore:Start()
			local Custody = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/SecretCustodyService",
				Services.engine(Runtime),
				{}
			)
			Custody:Init({
				DataService = {
					GetData = function()
						return data
					end,
					OnReleasing = function() end, -- OB-E-25: tests/Closure047E
				},
				InventoryService = inventory,
				RaidService = {
					OnSettle = function(_, name, callback)
						expect(name).toBe("SecretCustody")
						settle = callback
					end,
				},
				ReservedDropService = reserved,
			})
			Custody:Start()
			local player = Services.player(7, nil)
			local function walk()
				for step = 1, 3 do
					handlers[markers[step]](player)
				end
			end
			local function die(runId: string)
				local lost = data.Run.Carried
				data.Run = { Id = runId, Carried = {} }
				settle(player, data, { outcome = "Died", items = lost })
			end
			local function said(key: string): number
				local n = 0
				for _, sent in net.sent do
					local prefix = string.match(Strings.en[key], "^[^{]*") :: string
					if sent.remote == "Notify" and string.find(sent.args[1], prefix, 1, true) == 1 then
						n += 1
					end
				end
				return n
			end

			-- the first solve: two items into the bag, one Atlas credit
			walk()
			expect(made).toBe(2)
			expect(discovered).toBe(1)
			-- held in the bag: the trail stays closed
			walk()
			expect(made).toBe(2)
			-- died with them before extracting: owed, recovered once, no Atlas credit
			die("run-2")
			expect(SecretCustody.isOwed(data, "GDE.Flex.0021")).toBe(true)
			walk()
			expect(made).toBe(4)
			expect(discovered).toBe(1)
			expect(SecretCustody.isOwed(data, "GDE.Flex.0021")).toBe(false)
			expect(data.Receipts[SecretCustody.reclaimKey(secret.id, "run-2")] ~= nil).toBe(true)
			-- held again: no duplicate
			walk()
			expect(made).toBe(4)
			-- arrested in the same run: owed again, but one recovery per secret per run
			local confiscated = data.Run.Carried
			data.Run.Carried = {}
			settle(player, data, { outcome = "Arrested", items = confiscated })
			expect(SecretCustody.isOwed(data, "GDE.Flex.0141")).toBe(true)
			walk()
			expect(made).toBe(4)
			expect(said("Explore.ReclaimedThisRun")).toBe(1)
			-- next run: recovered again (one artifact per loss)
			data.Run = { Id = "run-3", Carried = {} }
			walk()
			expect(made).toBe(6)
			-- extracted: banked; sold or traded later is NOT a loss: nothing owed
			for _, item in data.Run.Carried do
				table.insert(data.Stash, item)
			end
			data.Run = { Id = "run-4", Carried = {} }
			settle(player, data, { outcome = "Extracted", items = data.Stash })
			data.Stash = {}
			walk()
			expect(made).toBe(6)
			-- a reserved drop left on the ground when the run ended is a loss too
			onReleased(player, { "GDE.Flex.0141" })
			expect(SecretCustody.isOwed(data, "GDE.Flex.0141")).toBe(true)
			-- ... unless the account holds it again (e.g. a Sigil restored it)
			table.insert(data.Stash, { uid = "s1", id = "GDE.Flex.0141" })
			onChanged(player)
			expect(SecretCustody.isOwed(data, "GDE.Flex.0141")).toBe(false)
			walk()
			expect(made).toBe(6)
			expect(discovered).toBe(1) -- the Atlas credit is never repeated
		end)
	end)
end
