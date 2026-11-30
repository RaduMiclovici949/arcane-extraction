--!strict
-- 0.25 corrective batch (Codex findings H01-H03, M01-M03): SERVICE-LEVEL
-- failure injection. Real services (InventoryService, RaidService,
-- DataService, Loader, MovementGuard) run under Lune with fake engine
-- services (tests/lib/Services.luau). All "Regression | ...".

local Services = require("./lib/Services")
local Fake = require("./lib/FakeModules")
local Saves = require("./fixtures/Saves")
local task = require("@lune/task")

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local c = {}
	for k, x in v do
		c[k] = deepCopy(x)
	end
	return c
end

local function same(a: any, b: any): boolean
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function item(uid: string, id: string, extra: { [string]: any }?): any
	local made = { uid = uid, id = id, tier = 1 }
	for k, v in extra or {} do
		made[k] = v
	end
	return made
end

-- A loaded v8 save with an OVERFLOWING stash (35 items, 30 slots).
local function overflowingSave(): any
	local data = Saves.ByVersion[8]()
	data.Stash = {}
	for i = 1, 35 do
		table.insert(data.Stash, item(`s{i}`, if i <= 3 then "Val_DriedMandrake" else "Val_HexBag", { c = "F" }))
	end
	data.StashSlots = 30
	data.House = { Tier = 0, Buildings = {}, Furniture = { Seat = "", Wall = "", Light = "", Floor = "" } }
	data.Materials = { Cloth = 10, Metal = 10, Glass = 10, Wood = 10, Gem = 10, Bone = 10, Essence = 10 }
	data.Gold = 1000
	return data
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect

	-------------------------------------------------------------------------
	-- InventoryService:Transact (M01 overflow, M03 commit-time failures)
	-------------------------------------------------------------------------
	local function inventory(data: any, options: { failSpend: boolean?, ledger: any? }?)
		local opts = options or {}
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
				if opts.failSpend or data.Gold < amount then
					return false -- injected: the debit fails at commit time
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
		local modules: { [string]: any } = { Net = Services.net() }
		if opts.ledger then
			modules.ItemLedger = opts.ledger
		end
		local Inventory =
			Services.load(Runtime, "ServerScriptService/Server/Services/Common/InventoryService", env, modules)
		Inventory:Init({ DataService = dataService })
		return Inventory, player, env
	end

	describe("Regression | M01 overflowing stash (service level)", function()
		it("salvage (one item out, materials in) works on an overflowing stash", function()
			local data = overflowingSave()
			local Inventory, player = inventory(data)
			local ok =
				Inventory:Transact(player, { reason = "Salvage", takeUid = "s10", grantMaterials = { Metal = 2 } })
			expect(ok).toBe(true)
			expect(#data.Stash).toBe(34)
			expect(data.Materials.Metal).toBe(12)
		end)
		it("research (gold + items out) works on an overflowing stash", function()
			local data = overflowingSave()
			local Inventory, player = inventory(data)
			local ok = Inventory:Transact(player, {
				reason = "Research:Test",
				spendGold = 100,
				takeFromStash = { { templateId = "Val_DriedMandrake", count = 2 } },
			})
			expect(ok).toBe(true)
			expect(#data.Stash).toBe(33)
			expect(data.Gold).toBe(900)
		end)
		it("enchanting costs (gold + materials, no stash change) work on an overflowing stash", function()
			local data = overflowingSave()
			local Inventory, player = inventory(data)
			local ok = Inventory:Transact(
				player,
				{ reason = "Enchant", spendGold = 500, takeMaterials = { Essence = 10, Gem = 2 } }
			)
			expect(ok).toBe(true)
			expect(#data.Stash).toBe(35)
		end)
		it("a craft that keeps the count is allowed; one that grows an overflowing stash is not", function()
			local data = overflowingSave()
			local Inventory, player = inventory(data)
			expect((Inventory:Transact(player, {
				reason = "Craft:same",
				takeFromStash = { { templateId = "Val_DriedMandrake", count = 1 } },
				grantToStash = { { templateId = "Tool_Lockpick", count = 1 } },
			}))).toBe(true)
			local before = deepCopy(data)
			local ok, why = Inventory:Transact(player, {
				reason = "Craft:grow",
				takeFromStash = { { templateId = "Val_DriedMandrake", count = 1 } },
				grantToStash = { { templateId = "Tool_Lockpick", count = 3 } },
			})
			expect(ok).toBe(false)
			expect(why).toBe("stash full")
			expect(same(before, data)).toBe(true)
		end)
		it("buying into an overflowing stash is refused (no unauthorized extra overflow)", function()
			local data = overflowingSave()
			local Inventory, player = inventory(data)
			local ok, why = Inventory:Transact(
				player,
				{ reason = "Shop", spendGold = 10, grantToStash = { { templateId = "Tool_Lockpick" } } }
			)
			expect(ok).toBe(false)
			expect(why).toBe("stash full")
			expect(data.Gold).toBe(1000)
		end)
	end)

	describe("Regression | M03 commit-time failures leave nothing half done (service level)", function()
		it("the gold debit failing at commit changes no items and no gold", function()
			local data = overflowingSave()
			local Inventory, player = inventory(data, { failSpend = true })
			local before = deepCopy(data)
			local ok = Inventory:Transact(player, {
				reason = "Craft",
				spendGold = 100,
				takeMaterials = { Metal = 3 },
				takeFromStash = { { templateId = "Val_DriedMandrake", count = 1 } },
				grantToStash = { { templateId = "Tool_Lockpick" } },
			})
			expect(ok).toBe(false)
			expect(same(before, data)).toBe(true)
		end)
		it("an item that can't be created aborts before anything changes", function()
			local data = overflowingSave()
			data.Stash = { item("a", "Val_DriedMandrake") }
			local Inventory, player = inventory(data)
			Inventory.CreateItem = function()
				return nil -- injected mint failure
			end
			local before = deepCopy(data)
			local ok = Inventory:Transact(player, {
				reason = "Shop",
				spendGold = 10,
				grantToStash = { { templateId = "Tool_Lockpick" } },
			})
			expect(ok).toBe(false)
			expect(same(before, data)).toBe(true)
		end)
		it("an error in the middle of applying rolls everything back; gold is never debited", function()
			local real = Runtime.require("ServerScriptService/Server/Util/ItemLedger")
			local broken = table.clone(real)
			broken.apply = function(data: any)
				table.remove(data.Stash, 1) -- half-applied...
				data.Materials.Metal -= 5
				error("injected failure mid-commit")
			end
			local data = overflowingSave()
			local Inventory, player = inventory(data, { ledger = broken })
			local before = deepCopy(data)
			local ok, why = Inventory:Transact(player, {
				reason = "Craft",
				spendGold = 100,
				takeMaterials = { Metal = 5 },
				takeFromStash = { { templateId = "Val_DriedMandrake", count = 1 } },
			})
			expect(ok).toBe(false)
			expect(why).toBe("commit failed")
			expect(same(before, data)).toBe(true) -- stash, materials and gold restored / untouched
		end)
		it("a successful transaction keeps item identity: exactly the planned UIDs leave, new UIDs arrive", function()
			local data = overflowingSave()
			local Inventory, player = inventory(data)
			local ok, _, result = Inventory:Transact(player, {
				reason = "Craft",
				takeUid = "s20",
				grantToStash = { { templateId = "Tool_Lockpick" } },
			})
			expect(ok).toBe(true)
			expect(result.removed[1].uid).toBe("s20")
			expect(result.granted[1].uid ~= "s20").toBeTruthy()
			local uids = {}
			for _, it in data.Stash do
				expect(uids[it.uid]).toBeNil()
				uids[it.uid] = true
			end
			expect(uids.s20).toBeNil()
			expect(uids.s21).toBe(true)
		end)
	end)

	-------------------------------------------------------------------------
	-- RaidService settlement (H01)
	-------------------------------------------------------------------------
	local function raid(data: any)
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(7, fakes.Players)
		table.insert(fakes.Players.list, player)
		local dataService = {
			GetData = function(_, p)
				return if p == player then data else nil
			end,
			AddGold = function(_, _, amount)
				data.Gold += amount
				return true, amount
			end,
			OnLoaded = function() end,
			OnReleasing = function() end,
		}
		local inventoryService = {
			MoveBagToStash = function()
				local moved = data.Run.Carried
				data.Run.Carried = {}
				for _, it in moved do
					table.insert(data.Stash, it)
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
		local Raid = Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Common/RaidService",
			env,
			{ Net = Services.net() }
		)
		Raid:Init({ DataService = dataService, InventoryService = inventoryService, TravelService = {} })
		return Raid, player, env
	end

	local function inRun(): any
		local data = Saves.ByVersion[8]()
		data.Run = {
			Id = "run-1",
			MapId = "Map1",
			IsRed = true,
			Carried = { item("loot-1", "Val_HexBag", { c = "P" }) },
			CarriedGold = 40,
			StartedAt = 1790000000,
		}
		return data
	end

	describe("Regression | H01 durable settlement (service level)", function()
		it("a failing required step stays pending in the save; the others complete once", function()
			local data = inRun()
			local Raid, player, env = raid(data)
			local ranA, ranB = 0, 0
			local failB = true
			Raid:OnSettle("A", function()
				ranA += 1
			end)
			Raid:OnSettle("B", function()
				if failB then
					error("injected: step B failed")
				end
				ranB += 1
			end)
			local summary = Raid:Extract(player)
			expect(summary ~= nil and summary.runId == "run-1").toBeTruthy()
			expect(ranA).toBe(1)
			expect(#data.Settlements).toBe(1)
			local record = data.Settlements[1]
			expect(record.Done.A).toBe(true)
			expect(record.Done.B).toBeNil()
			expect(record.Outcome).toBe("Extracted")
			expect(data.Stash[#data.Stash].uid).toBe("loot-1") -- core settlement happened
			expect(string.find(table.concat(env.warnings, "\n"), "kept for retry", 1, true) ~= nil).toBeTruthy()
		end)
		it("the pending record survives a save + rejoin and finishes exactly once", function()
			local data = inRun()
			local Raid, player = raid(data)
			local fail = true
			Raid:OnSettle("XP", function(_, saveData)
				if fail then
					error("injected")
				end
				saveData.XP += 50
			end)
			Raid:Extract(player)
			expect(#data.Settlements).toBe(1)
			-- "server dies after the save": a new server loads a copy of the saved data
			local saved = deepCopy(data)
			local Raid2, player2 = raid(saved)
			Raid2:OnSettle("XP", function(_, saveData)
				saveData.XP += 50
			end)
			local xpBefore = saved.XP
			expect(Raid2:RetrySettlements(player2)).toBe(0)
			expect(saved.XP).toBe(xpBefore + 50)
			expect(#saved.Settlements).toBe(0)
			Raid2:RetrySettlements(player2) -- repeated retry: nothing more
			expect(saved.XP).toBe(xpBefore + 50)
		end)
		it("a second terminal request (or death after extraction) grants nothing", function()
			local data = inRun()
			local Raid, player = raid(data)
			local runs = 0
			Raid:OnSettle("Count", function()
				runs += 1
			end)
			expect(Raid:Extract(player) ~= nil).toBeTruthy()
			expect(Raid:Extract(player)).toBeNil()
			expect(Raid:Die(player, "late")).toBeNil()
			expect(runs).toBe(1)
			expect(#data.Settlements).toBe(0)
		end)
		it("all steps succeeding leaves no record", function()
			local data = inRun()
			local Raid, player = raid(data)
			Raid:OnSettle("Fine", function() end)
			Raid:Die(player, "test")
			expect(#data.Settlements).toBe(0)
		end)
	end)

	-------------------------------------------------------------------------
	-- DataService (H03 corrupt / malformed profiles; H01 confirmed saves)
	-------------------------------------------------------------------------
	local function dataService(raw: any, profileData: any, options: { failReads: boolean?, saveFires: boolean? }?)
		local opts = options or {}
		local calls = { started = 0, ended = 0, quarantined = {} :: { any } }
		local profile: any = {
			Data = profileData,
			SessionLoadCount = 2,
			OnSessionEnd = Services.signal(),
			OnAfterSave = Services.signal(),
		}
		function profile:AddUserId() end
		function profile:Reconcile()
			for k, v in Runtime.require("ReplicatedStorage/Shared/Config/Data").Template do
				if profile.Data[k] == nil then
					profile.Data[k] = deepCopy(v)
				end
			end
		end
		function profile:EndSession()
			calls.ended += 1
		end
		function profile:IsActive()
			return true
		end
		function profile:Save()
			if opts.saveFires ~= false then
				profile.OnAfterSave:Fire(profile.Data)
			end
		end
		local store = {
			StartSessionAsync = function()
				calls.started += 1
				return profile
			end,
		}
		store.Mock = store
		local fakeProfileStore = {
			New = function()
				return store
			end,
		}
		local dataStores = {
			GetDataStore = function(_, name: string)
				return {
					GetAsync = function()
						if opts.failReads then
							error("DataStore unavailable")
						end
						return raw
					end,
					SetAsync = function(_, key, value)
						table.insert(calls.quarantined, { store = name, key = key, value = value })
					end,
				}
			end,
		}
		local env, fakes = Services.engine(Runtime, { DataStoreService = dataStores })
		local player = Services.player(42, fakes.Players)
		table.insert(fakes.Players.list, player)
		local readyLifecycle = {
			whenReady = function(fn)
				fn()
			end,
			onFailed = function() end,
		}
		local Data = Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Common/DataService",
			env,
			{ ProfileStore = fakeProfileStore, Lifecycle = readyLifecycle }
		)
		Data:Init({})
		Data:Start() -- loads the players already in the server
		task.wait(0.05)
		return Data, player, calls, profile, env
	end

	describe("Regression | H03 corrupt and malformed profiles are refused and preserved (service level)", function()
		it(
			"a corrupt stored record is never handed to ProfileStore (which would overwrite it); it is quarantined",
			function()
				local _, player, calls = dataService("garbage-not-a-profile", nil)
				expect(calls.started).toBe(0) -- ProfileStore never touched the key
				expect(player.kicked ~= nil).toBeTruthy()
				expect(#calls.quarantined).toBe(1)
				expect(calls.quarantined[1].value.value).toBe("garbage-not-a-profile")
				expect(string.find(calls.quarantined[1].store, "_Quarantine", 1, true) ~= nil).toBeTruthy()
			end
		)
		it(
			"a profile missing fields its version always had is refused unchanged (not refilled with an empty stash)",
			function()
				local data = Saves.ByVersion[7]()
				data.Stash = nil
				local before = deepCopy(data)
				local _, player, calls, profile = dataService({ Data = {}, MetaData = {}, GlobalUpdates = {} }, data)
				expect(player.kicked ~= nil).toBeTruthy()
				expect(calls.ended).toBe(1)
				expect(same(before, profile.Data)).toBe(true) -- nothing reconciled / migrated
				expect(#calls.quarantined).toBe(1)
			end
		)
		it("an inventory with a duplicated item UID is refused before any economic operation", function()
			local data = Saves.ByVersion[7]()
			table.insert(data.Packed, deepCopy(data.Stash[1])) -- same uid in two places
			local _, player, _, profile = dataService({ Data = {}, MetaData = {}, GlobalUpdates = {} }, data)
			expect(player.kicked ~= nil).toBeTruthy()
			expect(player:GetAttribute("DataLoaded")).toBeNil()
			expect(profile.Data.Settlements).toBeNil() -- never migrated
		end)
		it("AE-SEC-002: a damaged NESTED settlement record is refused unchanged and quarantined", function()
			local data = Saves.ByVersion[8]()
			data.Settlements = { { Id = "run-1", Outcome = "Extracted" } } -- Done missing: RaidService indexes it
			local before = deepCopy(data)
			local _, player, calls, profile = dataService({ Data = {}, MetaData = {}, GlobalUpdates = {} }, data)
			expect(player.kicked ~= nil).toBeTruthy()
			expect(player:GetAttribute("DataLoaded")).toBeNil()
			expect(calls.ended).toBe(1)
			expect(same(before, profile.Data)).toBe(true) -- never migrated / reconciled
			expect(#calls.quarantined).toBe(1)
		end)
		it("when the stored record can't be read, the player is not loaded at all (fail closed)", function()
			local _, player, calls = dataService(nil, nil, { failReads = true })
			task.wait(2) -- three reads with backoff (0.5 s + 1 s) before giving up
			expect(calls.started).toBe(0)
			expect(player.kicked ~= nil).toBeTruthy()
		end)
		it(
			"a valid v7 save loads and is migrated to the current version (v8 in 0.25, v15 since the 0.3 completion)",
			function()
				local data = Saves.ByVersion[7]()
				local _, player, calls, profile = dataService({ Data = {}, MetaData = {}, GlobalUpdates = {} }, data)
				expect(calls.started).toBe(1)
				expect(player.kicked).toBeNil()
				expect(player:GetAttribute("DataLoaded")).toBe(true)
				expect(profile.Data.DataVersion).toBe(19)
				expect(type(profile.Data.Settlements)).toBe("table")
				expect(type(profile.Data.Receipts)).toBe("table")
			end
		)
	end)

	describe("Regression | H01 saving is only reported when ProfileStore confirms it (service level)", function()
		it("SaveAndWait is true only after OnAfterSave", function()
			local Data, player = dataService({ Data = {}, MetaData = {}, GlobalUpdates = {} }, Saves.ByVersion[8]())
			expect(Data:SaveAndWait(player, 0.3)).toBe(true)
		end)
		it("SaveAndWait is false when the save never confirms", function()
			local Data, player = dataService(
				{ Data = {}, MetaData = {}, GlobalUpdates = {} },
				Saves.ByVersion[8](),
				{ saveFires = false }
			)
			expect(Data:SaveAndWait(player, 0.3)).toBe(false)
		end)
	end)

	-------------------------------------------------------------------------
	-- Loader (M02)
	-------------------------------------------------------------------------
	describe("Regression | M02 startup failures (real Loader)", function()
		it("a module that errors while loading publishes Failed and nothing starts", function()
			local env = Fake.loader(Runtime)
			local failed = false
			env.Lifecycle.onFailed(function()
				failed = true
			end)
			local _, report = env.Loader.run({
				Fake.folder(
					"Common",
					{ Broken = { __requireError = "syntax error in Broken" }, Ok = Fake.service(env.log, "Ok") }
				),
			})
			task.wait()
			expect(report.state).toBe("Failed")
			expect(report.failures[1].phase).toBe("Require")
			expect(env.Lifecycle.state()).toBe("Failed")
			expect(failed).toBe(true)
			expect(Fake.count(env.log, "init")).toBe(0)
			expect(Fake.count(env.log, "start")).toBe(0)
		end)
		it("a dependent never starts after its predecessor failed (client, non-critical)", function()
			local env = Fake.loader(Runtime)
			local _, report = env.Loader.run({
				Fake.folder("Common", {
					A = Fake.service(env.log, "A", { failStart = true }),
					B = Fake.service(env.log, "B", { startAfter = { "A" } }),
					C = Fake.service(env.log, "C"),
				}),
			}, { critical = false, startTimeout = 1 })
			expect(Fake.count(env.log, "start B")).toBe(0)
			expect(Fake.count(env.log, "start C")).toBe(1)
			expect(report.state).toBe("Degraded")
		end)
		it("a dependent never starts after its predecessor timed out", function()
			local env = Fake.loader(Runtime)
			local _, report = env.Loader.run({
				Fake.folder("Common", {
					A = Fake.service(env.log, "A", { startSeconds = 2 }),
					B = Fake.service(env.log, "B", { startAfter = { "A" } }),
				}),
			}, { critical = false, startTimeout = 0.1 })
			expect(Fake.count(env.log, "start B")).toBe(0)
			expect(report.state).toBe("Degraded")
		end)
		it("on a server, nothing else starts once a Start failed", function()
			local env = Fake.loader(Runtime)
			local _, report = env.Loader.run({
				Fake.folder(
					"Common",
					{ A = Fake.service(env.log, "A", { failStart = true }), Z = Fake.service(env.log, "Z") }
				),
			}, { startTimeout = 1 })
			expect(report.state).toBe("Failed")
			expect(Fake.count(env.log, "start Z")).toBe(0)
		end)
		it("a Start that completes after the timeout can't turn the boot Ready", function()
			local env = Fake.loader(Runtime)
			local ready = false
			env.Lifecycle.whenReady(function()
				ready = true
			end)
			local _, report = env.Loader.run(
				{ Fake.folder("Common", { Slow = Fake.service(env.log, "Slow", { startSeconds = 0.3 }) }) },
				{ startTimeout = 0.1 }
			)
			expect(report.state).toBe("Failed")
			task.wait(0.5) -- round 2 (M02): the timed-out Start is cancelled, it never finishes
			expect(Fake.count(env.log, "started Slow")).toBe(0)
			expect(env.Lifecycle.state()).toBe("Failed")
			expect(ready).toBe(false)
		end)
	end)

	-------------------------------------------------------------------------
	-- MovementGuard (H02)
	-------------------------------------------------------------------------
	describe("Regression | H02 interaction range uses the server-accepted position", function()
		local V = Runtime.Vector3.new
		local function character(position: any)
			local root = { Position = position }
			local humanoid = { Health = 100, WalkSpeed = 16, JumpHeight = 7.2 }
			local model: any = {}
			function model:FindFirstChild(name: string)
				return if name == "HumanoidRootPart" then root else nil
			end
			function model:FindFirstChildOfClass(className: string)
				return if className == "Humanoid" then humanoid else nil
			end
			return model, root
		end
		local function guard()
			local env, fakes = Services.engine(Runtime)
			local Guard = Services.load(Runtime, "ServerScriptService/Server/Util/MovementGuard", env)
			local player = Services.player(9, fakes.Players)
			return Guard, player
		end
		it("after an unexplained jump, range is measured from the accepted position", function()
			local Guard, player = guard()
			local model, root = character(V(0, 0, 0))
			player.Character = model
			Guard._setAccepted(player, V(0, 0, 0), os.clock())
			root.Position = V(300, 0, 0) -- client-side teleport next to a container
			expect(Guard.withinRange(player, V(302, 0, 0), 10)).toBe(false)
			-- round 2 (H02): a rejected position authorizes nothing, not even near the old anchor
			expect(Guard.withinRange(player, V(2, 0, 0), 10)).toBe(false)
			expect(Guard.isConsistent(player)).toBe(false)
		end)
		it("ordinary movement is accepted at once", function()
			local Guard, player = guard()
			local model, root = character(V(0, 0, 0))
			player.Character = model
			Guard._setAccepted(player, V(0, 0, 0), os.clock() - 0.5)
			root.Position = V(6, 0, 0)
			expect(Guard.withinRange(player, V(10, 0, 0), 6)).toBe(true)
			expect(Guard.isConsistent(player)).toBe(true)
		end)
		it("a server-authorized teleport is accepted", function()
			local Guard, player = guard()
			local model, root = character(V(0, 0, 0))
			player.Character = model
			Guard._setAccepted(player, V(0, 0, 0), os.clock())
			root.Position = V(500, 0, 0)
			Guard.teleported(player, V(500, 0, 0)) -- round 2: the server names the destination
			expect(Guard.withinRange(player, V(502, 0, 0), 10)).toBe(true)
		end)
	end)
end
