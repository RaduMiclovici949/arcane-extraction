--!strict
-- 0.25 corrective batch 2 (Codex targeted review of 181a067: H01, H02, H03,
-- M02). Service-level acceptance tests, written BEFORE the fixes: each one
-- reproduces the confirmed defect. All "Regression | ...".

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

-- A Net whose FireClient can be made to fail once (injected failure).
local function failingNet(shouldFail: (string, { any }) -> boolean): any
	local net = Services.net()
	local get = net.get
	net.get = function(name: string)
		local remote = get(name)
		if not remote.__wrapped then
			remote.__wrapped = true
			local fire = remote.FireClient
			remote.FireClient = function(self, player, ...)
				if shouldFail(name, { ... }) then
					error(`injected failure while sending {name}`)
				end
				return fire(self, player, ...)
			end
		end
		return remote
	end
	return net
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect

	---------------------------------------------------------------------------
	-- H01: a whole "server" (real RaidService + ProgressionService + QuestService)
	---------------------------------------------------------------------------
	type World = { data: any, player: any, raid: any, grants: { string }, gold: { number } }

	-- failures: { addGold = fn(amount) -> bool, grant = fn(id) -> bool, notify = fn(remote, args) -> bool }
	local function world(data: any, failures: { [string]: any }?): World
		local f = failures or {}
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(5, fakes.Players)
		table.insert(fakes.Players.list, player)
		local grants: { string } = {}
		local gold: { number } = {}
		local dataService = {
			GetData = function(_, p)
				return if p == player then data else nil
			end,
			AddGold = function(_, _, amount)
				if f.addGold and f.addGold(amount) then
					error("injected AddGold failure")
				end
				data.Gold += amount
				table.insert(gold, amount)
				return true, amount
			end,
			OnLoaded = function() end,
			OnReleasing = function() end,
		}
		local inventory = {
			CreateItem = function(_, templateId)
				return { uid = `new-{templateId}-{math.random(1, 1e9)}`, id = templateId, tier = 1 }
			end,
			AddToStash = function(_, _, it)
				table.insert(data.Stash, it)
				return true
			end,
			TakeFromStashByTemplate = function()
				return true
			end,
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
		local unlocks = {
			Grant = function(_, _, id)
				if f.grant and f.grant(id) then
					error("injected Grant failure")
				end
				data.Unlocks[id] = true
				table.insert(grants, id)
			end,
		}
		local combat = { OnKilled = function() end }
		local net = failingNet(f.notify or function()
			return false
		end)
		local modules = { Net = net }
		local Raid = Services.load(Runtime, "ServerScriptService/Server/Services/Common/RaidService", env, modules)
		local Progression =
			Services.load(Runtime, "ServerScriptService/Server/Services/Common/ProgressionService", env, modules)
		local Quests = Services.load(Runtime, "ServerScriptService/Server/Services/Common/QuestService", env, modules)
		local registry = {
			DataService = dataService,
			InventoryService = inventory,
			UnlockService = unlocks,
			RaidService = Raid,
			CombatService = combat,
			ProgressionService = Progression,
			TravelService = {},
		}
		Raid:Init(registry)
		Progression:Init(registry)
		Quests:Init(registry)
		Progression:Start() -- registers the "Progression" settlement step
		Quests:Start() -- registers the "Quests" settlement step
		return { data = data, player = player, raid = Raid, grants = grants, gold = gold }
	end

	-- A save in a run, one level-up away from level 5 (which grants a title).
	local function nearLevel5(): any
		local data = Saves.ByVersion[8]()
		data.Level = 4
		data.XP = 340 -- 350 needed for 4 -> 5
		data.Gold = 0
		data.Grimoire = {}
		-- Mayor's Ledger completes on extracting its quest item (150 gold + 75 XP).
		-- (Pristine Taste has its own tests below.)
		data.Quests = { Active = { { Id = "MayorsLedger", Progress = 0 } }, Done = {} }
		data.Run = {
			Id = "run-42",
			MapId = "Map1",
			IsRed = true,
			Carried = {
				{ uid = "loot-1", id = "Val_HexBag", tier = 1, c = "P" },
				{ uid = "ledger-1", id = "Quest_MayorsLedger", tier = 1 },
			},
			CarriedGold = 0,
			StartedAt = 1790000000,
		}
		return data
	end

	-- What a clean, failure-free settlement produces (the intended result).
	local function intended(): any
		local w = world(nearLevel5())
		w.raid:Extract(w.player)
		return w.data
	end

	local function progressOf(data: any): any
		return {
			Level = data.Level,
			XP = data.XP,
			Gold = data.Gold,
			Grimoire = data.Grimoire,
			Unlocks = data.Unlocks,
			QuestsActive = #data.Quests.Active,
			QuestsDone = data.Quests.Done.MayorsLedger ~= nil,
			Stash = #data.Stash,
			Pending = #data.Settlements,
		}
	end

	describe("Regression | H01 settlement steps are atomic and exactly-once", function()
		it(
			"failure after the XP change but before the level reward: retry gives exactly the intended XP + rewards",
			function()
				local goal = progressOf(intended())
				local failOnce = true
				local w = world(nearLevel5(), {
					grant = function()
						if failOnce then
							failOnce = false
							return true
						end
						return false
					end,
				})
				w.raid:Extract(w.player)
				expect(#w.data.Settlements).toBe(1) -- the failed step is pending
				w.raid:RetrySettlements(w.player)
				local got = progressOf(w.data)
				if not same(goal, got) then
					error(
						`retry result differs: XP {got.XP} vs {goal.XP}, Level {got.Level} vs {goal.Level}, Gold {got.Gold} vs {goal.Gold}`
					)
				end
			end
		)
		it("failure after the Grimoire change: retry doesn't duplicate progress", function()
			local goal = progressOf(intended())
			local failOnce = true
			local w = world(nearLevel5(), {
				notify = function(_, args)
					if failOnce and type(args[1]) == "string" and string.find(args[1], "Grimoire", 1, true) then
						failOnce = false
						return true
					end
					return false
				end,
			})
			w.raid:Extract(w.player)
			w.raid:RetrySettlements(w.player)
			expect(same(goal, progressOf(w.data))).toBe(true)
		end)
		it("failure after the quest completion but before its reward: retry delivers exactly one reward", function()
			local goal = progressOf(intended())
			local failOnce = true
			local w = world(nearLevel5(), {
				addGold = function(amount)
					if failOnce and amount == 150 then -- the Mayor's Ledger reward
						failOnce = false
						return true
					end
					return false
				end,
			})
			w.raid:Extract(w.player)
			w.raid:RetrySettlements(w.player)
			local got = progressOf(w.data)
			expect(got.QuestsDone).toBe(true)
			if not same(goal, got) then
				local diff = {}
				for k, v in goal do
					if not same(v, got[k]) then
						table.insert(diff, `{k}: {tostring(v)} vs {tostring(got[k])}`)
					end
				end
				error(table.concat(diff, "; "))
			end
		end)
		it("an unfinished settlement saved on one server finishes on another without duplicates", function()
			local goal = progressOf(intended())
			local w = world(nearLevel5(), {
				grant = function()
					return true -- this server can never grant
				end,
			})
			local summary = w.raid:Extract(w.player, "H.G3")
			expect(summary.gateId).toBe("H.G3")
			local saved = deepCopy(w.data) -- what the DataStore holds
			expect(saved.Settlements[1].GateId).toBe("H.G3")
			local other = world(saved) -- rejoin on a healthy server
			other.raid:RetrySettlements(other.player)
			other.raid:RetrySettlements(other.player) -- a second retry changes nothing
			expect(same(goal, progressOf(other.data))).toBe(true)
		end)
		it("settlement retries are bounded: a step that always fails stops being retried and is kept", function()
			local calls = 0
			local w = world(nearLevel5())
			w.raid:OnSettle("AlwaysFails", function()
				calls += 1
				error("never works")
			end)
			w.raid:Extract(w.player)
			for _ = 1, 20 do
				w.raid:RetrySettlements(w.player)
			end
			expect(calls <= 5).toBeTruthy()
			expect(#w.data.Settlements).toBe(1) -- kept for support, not dropped
			expect(w.data.Settlements[1].Stuck).toBe(true)
		end)
	end)

	-- 0.2 defect found in 0.25 (UPDATE_0.25 C2.6): Pristine Taste compared the
	-- condition name with the stored instance code, so it never completed.
	describe("Regression | Pristine Taste completes on extracting a Pristine valuable", function()
		local function withQuest(code: string): any
			local data = nearLevel5()
			data.Quests = { Active = { { Id = "PristineTaste", Progress = 0 } }, Done = {} }
			data.Run.Carried = { { uid = "loot-1", id = "Val_HexBag", tier = 1, c = code } }
			return data
		end
		it("a Pristine valuable completes it", function()
			local w = world(withQuest("P"))
			w.raid:Extract(w.player)
			expect(w.data.Quests.Done.PristineTaste ~= nil).toBe(true)
			expect(#w.data.Quests.Active).toBe(0)
		end)
		it("a valuable in any other condition doesn't", function()
			for _, code in { "D", "W", "F" } do
				local w = world(withQuest(code))
				w.raid:Extract(w.player)
				expect(w.data.Quests.Done.PristineTaste).toBeNil()
				expect(#w.data.Quests.Active).toBe(1)
			end
		end)
	end)

	---------------------------------------------------------------------------
	-- H01: travel authorization (real MapSessionService and DataService)
	---------------------------------------------------------------------------
	local function session(raidFake: any, dataFake: any)
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(11, fakes.Players)
		table.insert(fakes.Players.list, player)
		local travels = 0
		local ended: any = nil
		local raid = raidFake
		raid.OnRunEnded = function(_, callback)
			ended = callback
		end
		raid.OnRunStarted = function() end
		local travel = {
			ToTavern = function()
				travels += 1
				return true
			end,
		}
		local Session = Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Map/MapSessionService",
			env,
			{ Net = Services.net() }
		)
		Session.SaveRetry = { attempts = 3, delay = 0.01 }
		Session:Init({ RaidService = raid, TravelService = travel, DataService = dataFake })
		Session:Start()
		return player, function()
			return travels
		end, ended
	end

	describe("Regression | H01 travel only after the settled run is durably saved", function()
		it("pending required settlement rewards don't authorize travel", function()
			local player, travels, ended = session({
				HasPendingSettlement = function()
					return true
				end,
				RetrySettlements = function()
					return 1
				end,
			}, {
				SaveAndWait = function()
					return true
				end,
			})
			task.spawn(ended, player, { outcome = "Extracted", runId = "r1", items = {}, gold = 0 })
			task.wait(0.3)
			expect(travels()).toBe(0)
		end)
		it("lost session ownership (save never confirmed) prevents travel, and retries stop", function()
			local attempts = 0
			local player, travels, ended = session({
				HasPendingSettlement = function()
					return false
				end,
				RetrySettlements = function()
					return 0
				end,
			}, {
				SaveAndWait = function()
					attempts += 1
					return false -- session lost / not active
				end,
			})
			task.spawn(ended, player, { outcome = "Extracted", runId = "r1", items = {}, gold = 0 })
			task.wait(0.5)
			expect(travels()).toBe(0)
			expect(attempts).toBe(3) -- bounded
		end)
		it("a confirmed save of the settled run authorizes travel once", function()
			local player, travels, ended = session({
				HasPendingSettlement = function()
					return false
				end,
				RetrySettlements = function()
					return 0
				end,
			}, {
				SaveAndWait = function()
					return true
				end,
			})
			task.spawn(ended, player, { outcome = "Extracted", runId = "r1", items = {}, gold = 0 })
			task.wait(0.3)
			expect(travels()).toBe(1)
		end)
	end)

	-- DataService:SaveAndWait with a fake ProfileStore profile.
	local function dataWithProfile(onSave: (any) -> ())
		local env, fakes = Services.engine(Runtime, {
			DataStoreService = {
				GetDataStore = function()
					return {
						GetAsync = function()
							return nil
						end,
						SetAsync = function() end,
					}
				end,
			},
		})
		local player = Services.player(12, fakes.Players)
		table.insert(fakes.Players.list, player)
		local profile: any = {
			Data = Saves.ByVersion[8](),
			SessionLoadCount = 2,
			OnSessionEnd = Services.signal(),
			OnAfterSave = Services.signal(),
			active = true,
		}
		function profile:AddUserId() end
		function profile:Reconcile() end
		function profile:EndSession() end
		function profile:IsActive()
			return profile.active
		end
		function profile:Save()
			onSave(profile)
		end
		local store = {
			StartSessionAsync = function()
				return profile
			end,
		}
		store.Mock = store
		local Data = Services.load(Runtime, "ServerScriptService/Server/Services/Common/DataService", env, {
			ProfileStore = {
				New = function()
					return store
				end,
				OnOverwrite = Services.signal(),
			},
			Lifecycle = {
				whenReady = function(fn)
					fn()
				end,
				onFailed = function() end,
			},
		})
		Data:Init({})
		Data:Start()
		task.wait(0.05)
		assert(player:GetAttribute("DataLoaded") == true, "test setup: the profile must be loaded")
		return Data, player, profile
	end

	describe("Regression | H01 a save acknowledgment must match the settled data", function()
		it("an earlier, unrelated save finishing now does not authorize travel", function()
			local Data, player, profile = dataWithProfile(function(p)
				local stale = deepCopy(p.Data)
				stale.Run = { Id = "run-77" } -- saved BEFORE the run was settled
				p.OnAfterSave:Fire(stale)
			end)
			profile.Data.Run = nil
			local ok = Data:SaveAndWait(player, 0.3, function(saved)
				return saved.Run == nil
			end)
			expect(ok).toBe(false)
		end)
		it("losing the session while waiting means no confirmation", function()
			local Data, player, profile = dataWithProfile(function(p)
				p.active = false
			end)
			local _ = profile
			expect(Data:SaveAndWait(player, 0.3, function()
				return true
			end)).toBe(false)
		end)
	end)

	---------------------------------------------------------------------------
	-- H02
	---------------------------------------------------------------------------
	describe("Regression | H02 only server-accepted positions authorize interactions", function()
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
			return Guard, Services.player(9, fakes.Players)
		end
		it("with no accepted anchor yet, the replicated position authorizes nothing", function()
			local Guard, player = guard()
			local model = character(V(300, 0, 0))
			player.Character = model
			expect(Guard.withinRange(player, V(301, 0, 0), 10)).toBe(false)
		end)
		it("while a reset is pending, only the server's own destination is accepted", function()
			local Guard, player = guard()
			local model, root = character(V(0, 0, 0))
			player.Character = model
			Guard._setAccepted(player, V(0, 0, 0), os.clock())
			Guard.teleported(player, V(100, 0, 0)) -- server moves the player to x = 100
			root.Position = V(400, 0, 0) -- client claims somewhere else during the window
			expect(Guard.withinRange(player, V(401, 0, 0), 10)).toBe(false)
			root.Position = V(100, 0, 0)
			expect(Guard.withinRange(player, V(102, 0, 0), 10)).toBe(true)
		end)
		it("a rejected position doesn't authorize interactions, even near the old anchor", function()
			local Guard, player = guard()
			local model, root = character(V(0, 0, 0))
			player.Character = model
			Guard._setAccepted(player, V(0, 0, 0), os.clock())
			root.Position = V(300, 0, 0) -- rejected jump
			expect(Guard.withinRange(player, V(2, 0, 0), 10)).toBe(false)
			expect(Guard.withinRange(player, V(302, 0, 0), 10)).toBe(false)
		end)
		it("ordinary movement from the anchor still works", function()
			local Guard, player = guard()
			local model, root = character(V(0, 0, 0))
			player.Character = model
			Guard._setAccepted(player, V(0, 0, 0), os.clock() - 0.5)
			root.Position = V(6, 0, 0)
			expect(Guard.withinRange(player, V(10, 0, 0), 6)).toBe(true)
		end)
	end)

	---------------------------------------------------------------------------
	-- H03: the REAL ProfileStore over a fake DataStore
	---------------------------------------------------------------------------
	local function realStore(stored: { [string]: any }, hooks: { beforeUpdate: (() -> ())? }?)
		local h = hooks or {}
		local writes = {}
		local function dataStore(name: string)
			return {
				GetAsync = function(_, key)
					return deepCopy(stored[name .. "/" .. key])
				end,
				SetAsync = function(_, key, value)
					stored[name .. "/" .. key] = deepCopy(value)
					table.insert(writes, { store = name, key = key })
				end,
				UpdateAsync = function(_, key, transform)
					if h.beforeUpdate then
						h.beforeUpdate()
					end
					local result = transform(deepCopy(stored[name .. "/" .. key]), nil)
					if result ~= nil then
						stored[name .. "/" .. key] = deepCopy(result)
						table.insert(writes, { store = name, key = key })
					end
					return deepCopy(result), nil
				end,
			}
		end
		local env, fakes = Services.engine(Runtime, {
			DataStoreService = {
				GetDataStore = function(_, name)
					return dataStore(name)
				end,
			},
			MessagingService = {
				SubscribeAsync = function() end,
				PublishAsync = function() end,
			},
		})
		local player = Services.player(77, fakes.Players)
		table.insert(fakes.Players.list, player)
		local ProfileStore = Services.load(Runtime, "ServerScriptService/Server/Packages/ProfileStore", env)
		task.wait(0.1) -- its DataStore access check
		local Data = Services.load(Runtime, "ServerScriptService/Server/Services/Common/DataService", env, {
			ProfileStore = ProfileStore,
			Lifecycle = {
				whenReady = function(fn)
					fn()
				end,
				onFailed = function() end,
			},
		})
		return Data, player, writes
	end

	describe("Regression | H03 the record acquired by ProfileStore itself is validated", function()
		it(
			"corruption appearing between the earlier read and the atomic acquisition is refused, record unchanged",
			function()
				local Data = Runtime.require("ReplicatedStorage/Shared/Config/Data")
				local key = `{Data.StoreName}/Player_77`
				local valid = {
					Data = Saves.ByVersion[8](),
					MetaData = { SessionLoadCount = 3, ProfileCreateTime = 1 },
					GlobalUpdates = { 0, {} },
				}
				local stored = { [key] = deepCopy(valid) }
				local DataService, player = realStore(stored, {
					beforeUpdate = function()
						stored[key] = "corrupted-just-now" -- after any pre-read, before acquisition
					end,
				})
				DataService:Init({})
				DataService:Start()
				task.wait(3)
				expect(stored[key]).toBe("corrupted-just-now") -- never replaced with a template
				expect(player:GetAttribute("DataLoaded")).toBeNil()
				expect(player.kicked ~= nil).toBeTruthy()
			end
		)
	end)

	---------------------------------------------------------------------------
	-- M02
	---------------------------------------------------------------------------
	describe("Regression | M02 timed-out services are contained", function()
		it("a Start that times out never resumes to finish its initialization", function()
			local env = Fake.loader(Runtime)
			env.Loader.run(
				{ Fake.folder("Common", { Slow = Fake.service(env.log, "Slow", { startSeconds = 0.3 }) }) },
				{ startTimeout = 0.1 }
			)
			task.wait(0.6)
			expect(Fake.count(env.log, "started Slow")).toBe(0)
		end)
		it("a failed boot disconnects every remote (late handlers can't serve requests)", function()
			local destroyed = 0
			local remotes = {}
			for i = 1, 3 do
				table.insert(remotes, {
					Name = `R{i}`,
					IsA = function(_, c)
						return c == "RemoteEvent"
					end,
					Destroy = function()
						destroyed += 1
					end,
				})
			end
			local folder = {
				GetChildren = function()
					return remotes
				end,
			}
			local attrs = {}
			local replicated = setmetatable({
				SetAttribute = function(_, k, v)
					attrs[k] = v
				end,
				FindFirstChild = function(_, name)
					return if name == "Remotes" then folder else nil
				end,
			}, {
				__index = function(_, k)
					return Runtime.rootChild("ReplicatedStorage")[k]
				end,
			})
			local env = Services.engine(Runtime, { ReplicatedStorage = replicated })
			local BootGuard = Services.load(Runtime, "ServerScriptService/Server/Util/BootGuard", env, {
				Lifecycle = {
					whenReady = function() end,
					onFailed = function(callback)
						callback({ { module = "X", phase = "Start", message = "boom" } })
					end,
				},
			})
			BootGuard.install()
			expect(attrs.ServerLifecycle).toBe("Failed")
			expect(destroyed).toBe(3)
		end)
	end)
	---------------------------------------------------------------------------
	-- 0.45 AE-SEC-001: travel needs POSITIVE durable evidence of this run
	---------------------------------------------------------------------------
	describe("Regression | AE-SEC-001 travel requires positive evidence of the specific settlement", function()
		local function travelWith(savedCopy: any): number
			local player, travels, ended = session({
				HasPendingSettlement = function()
					return false
				end,
				RetrySettlements = function()
					return 0
				end,
			}, {
				SaveAndWait = function(_, _, _, accept)
					return accept(deepCopy(savedCopy))
				end,
			})
			task.spawn(ended, player, { outcome = "Extracted", runId = "run-42", items = {}, gold = 0 })
			task.wait(0.3)
			return travels()
		end
		it("a snapshot without the run (written before it, or unrelated) does not authorize travel", function()
			local unrelated = Saves.ByVersion[20]() -- no Run, no pending record, other settled ids
			expect(travelWith(unrelated)).toBe(0)
		end)
		it("a snapshot with the run active or pending does not authorize travel", function()
			local active = Saves.ByVersion[20]()
			active.Run = { Id = "run-42", MapId = "Map1", Carried = {} }
			expect(travelWith(active)).toBe(0)
			local pending = Saves.ByVersion[20]()
			pending.SettledRuns = { "run-42" }
			pending.Settlements = { { Id = "run-42", Outcome = "Extracted", Done = {} } }
			expect(travelWith(pending)).toBe(0)
		end)
		it("a snapshot that records this run as settled authorizes travel", function()
			local settled = Saves.ByVersion[20]()
			table.insert(settled.SettledRuns, "run-42")
			expect(travelWith(settled)).toBe(1)
		end)
		it("no run id is never evidence", function()
			local Session = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Map/MapSessionService",
				Services.engine(Runtime),
				{ Net = Services.net() }
			)
			expect(Session.settledIn(Saves.ByVersion[20](), nil)).toBe(false)
			expect(Session.settledIn("garbage", "run-42")).toBe(false)
		end)
		it("a real settlement writes the run id in the same frame its record is removed", function()
			local w = world(nearLevel5())
			w.raid:Extract(w.player)
			expect(#w.data.Settlements).toBe(0)
			expect(table.find(w.data.SettledRuns, "run-42") ~= nil).toBe(true)
		end)
		it("a settlement still pending leaves no evidence (travel keeps waiting)", function()
			local w = world(nearLevel5(), {
				grant = function()
					return true
				end,
			})
			w.raid:Extract(w.player)
			expect(#w.data.Settlements).toBe(1)
			expect(w.data.SettledRuns == nil or table.find(w.data.SettledRuns, "run-42") == nil).toBe(true)
		end)
		it("the evidence list is bounded, newest kept", function()
			local data = nearLevel5()
			data.SettledRuns = {}
			for i = 1, 20 do
				table.insert(data.SettledRuns, `old-{i}`)
			end
			local w = world(data)
			w.raid:Extract(w.player)
			expect(#w.data.SettledRuns).toBe(20)
			expect(w.data.SettledRuns[20]).toBe("run-42")
			expect(w.data.SettledRuns[1]).toBe("old-2")
		end)
	end)
end
