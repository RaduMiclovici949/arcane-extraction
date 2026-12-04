--!strict
-- 0.47 H03 remote abuse (OB-H-152 / 153). Every client -> server remote that
-- 0.47 added to Shared/Net (plus RequestPreset, whose "Template" action is 0.47)
-- is driven through its REAL service handler under the Lune service harness
-- (tests/lib/Services), table-driven:
--   * wrong types, NaN / inf / out-of-range numbers, oversized strings and
--     tables, unknown ids and junk extra arguments, each in every argument
--     position while the others stay valid;
--   * a call in the wrong place (hub remote in a map run, map remote in a hub)
--     and with every flag off;
--   * spam past the rate limit (60 calls in the same instant);
-- in a permissive world: every flag on, the right place, a loaded v-current
-- profile with items, and (map remotes) a live run. Expected: no Lua error, no
-- change to the profile, and no call to a state-changing method of any other
-- service (Add / Remove / Grant / Claim / Transact / Deliver / Credit ...).
-- A valid control call shows each handler is really connected and reached.

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end

-- First difference between two values ("" = equal). NaN equals NaN.
local function diff(a: any, b: any, path: string): string
	if type(a) ~= type(b) then
		return `{path}: {type(a)} -> {type(b)}`
	end
	if type(a) ~= "table" then
		if a == b or (a ~= a and b ~= b) then
			return ""
		end
		return `{path}: {tostring(a)} -> {tostring(b)}`
	end
	for key, value in a do
		local found = diff(value, b[key], `{path}.{tostring(key)}`)
		if found ~= "" then
			return found
		end
	end
	for key, value in b do
		if a[key] == nil then
			return `{path}.{tostring(key)}: nil -> {type(value)}`
		end
	end
	return ""
end

-- Same structure, strings and booleans; numbers only need to stay numbers
-- (two worlds can stamp a different second).
local function shapeDiff(a: any, b: any, path: string): string
	if type(a) ~= type(b) then
		return `{path}: {type(a)} vs {type(b)}`
	end
	if type(a) == "table" then
		for key, value in a do
			local found = shapeDiff(value, b[key], `{path}.{tostring(key)}`)
			if found ~= "" then
				return found
			end
		end
		for key in b do
			if a[key] == nil then
				return `{path}.{tostring(key)}: only in the second`
			end
		end
		return ""
	end
	if type(a) == "number" or a == b then
		return ""
	end
	return `{path}: {tostring(a)} vs {tostring(b)}`
end

-- Method names that change state somewhere (a call to one of them on a
-- dependency during a refused request is a finding).
local WRITE_VERBS = {
	"Add",
	"Remove",
	"Grant",
	"Give",
	"Take",
	"Spend",
	"TrySpend",
	"Claim",
	"Transact",
	"Deliver",
	"Commit",
	"Consume",
	"Award",
	"Record",
	"Credit",
	"Set",
	"Unlock",
	"Equip",
	"Unequip",
	"Apply",
	"Mark",
	"Destroy",
	"Drop",
	"Learn",
	"Settle",
	"Plant",
	"Note",
	"Discover",
	"Create",
	"Move",
	"Replace",
	"Complete",
	"Finish",
	"Reserve",
	"Pay",
	"Charge",
	"Debit",
	"Store",
	"Put",
	"Insert",
	"Reset",
	"Clear",
}

local function isWrite(method: string): boolean
	for _, verb in WRITE_VERBS do
		if string.sub(method, 1, #verb) == verb then
			local nextChar = string.sub(method, #verb + 1, #verb + 1)
			if nextChar == "" or string.match(nextChar, "%u") ~= nil then
				return true
			end
		end
	end
	return false
end

-- A value that absorbs any use (index, call, assignment): stands in for engine
-- helpers (Build, Prompts, MovementGuard) a service's Start touches.
local function absorber(): any
	local self: any
	self = setmetatable({}, {
		__index = function()
			return self
		end,
		__call = function()
			return self
		end,
		__newindex = function() end,
	})
	return self
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Data = Runtime.require(Shared .. "Config/Data")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Sinks = Runtime.require(Shared .. "Config/MaterialSinks047")
	local Restoration = Runtime.require(Shared .. "Config/Restoration047")
	local Gardening = Runtime.require(Shared .. "Config/Gardening047")
	local Counters = Runtime.require(Shared .. "Config/SiteCounters047")
	local Caravans = Runtime.require(Shared .. "Config/Caravans047")
	local Orders = Runtime.require(Shared .. "Config/ProfessionOrders047")
	local Social = Runtime.require(Shared .. "Config/Social047")
	local Mastery047 = Runtime.require(Shared .. "Config/Mastery047")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
	-- a real FrostBolt mastery choice (the fixture's FrostBolt rank is too low to equip it)
	local frostChoice = ""
	for choiceId, record in Mastery047.RecordOfChoice do
		if record == Mastery047.BySpell.FrostBolt and (frostChoice == "" or choiceId < frostChoice) then
			frostChoice = choiceId
		end
	end
	assert(frostChoice ~= "", "FrostBolt has mastery choices")

	local function profile(): any
		local save = Saves.ByVersion[Data.Template.DataVersion]()
		SaveMigrations.run(save)
		save.Gold = 50000
		return save
	end

	type World = {
		player: any,
		data: any,
		net: any,
		calls: { { service: string, method: string } },
		fire: (remote: string, ...any) -> (boolean, string?),
		listeners: (remote: string) -> number,
		settles: { [string]: (any, any, any) -> () },
	}

	-- One real service in a permissive (or restricted) world.
	local function world(
		spec: any,
		opts: { place: string?, inRun: boolean?, flags: boolean?, rateLimit: boolean? }
	): World
		local place = opts.place or spec.place
		local inRun = if opts.inRun ~= nil then opts.inRun else place == "Map"
		local flagsOn = opts.flags ~= false
		local data = profile()
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(4701, fakes.Players)
		table.insert(fakes.Players.list, player)
		local net = Services.net()
		local calls: { { service: string, method: string } } = {}
		local settles: { [string]: (any, any, any) -> () } = {}
		local live = false
		local loadedCallbacks: { (any, any) -> () } = {}
		local fakeTask = {
			spawn = function(fn: any, ...)
				if live and type(fn) == "function" then
					pcall(fn, ...)
				end
				return nil
			end,
			defer = function(fn: any, ...)
				if live and type(fn) == "function" then
					pcall(fn, ...)
				end
				return nil
			end,
			delay = function()
				return nil
			end,
			wait = function()
				return 0
			end,
			cancel = function() end,
		}
		local run = {
			Id = "run-4701",
			MapId = "Map1",
			StartedAt = 0,
			CarriedGold = 0,
			Carried = {},
			IsRed = false,
			Role = "Wizard",
		}
		local DataService = {
			GetData = function(_, p)
				table.insert(calls, { service = "DataService", method = "GetData" })
				return if p == player then data else nil
			end,
			IsLoaded = function(_, p)
				return p == player
			end,
			GetGold = function(_, p)
				return if p == player then data.Gold else 0
			end,
			AddGold = function(_, p, amount)
				table.insert(calls, { service = "DataService", method = "AddGold" })
				if p ~= player then
					return false, 0
				end
				data.Gold += amount
				return true, amount
			end,
			TrySpendGold = function(_, p, amount)
				table.insert(calls, { service = "DataService", method = "TrySpendGold" })
				if p ~= player or data.Gold < amount then
					return false
				end
				data.Gold -= amount
				return true
			end,
			SaveAndWait = function(_, _, _, accept)
				return if accept then accept(data) else true
			end,
			IsUsingMock = function()
				return false
			end,
			OnLoaded = function(_, callback)
				table.insert(loadedCallbacks, callback)
			end,
			OnReleasing = function() end,
			Refresh = function() end,
			SaveNow = function() end,
		}
		-- Every other dependency: a spy that records each method call. Reads
		-- answer "no" / nothing; RaidService knows the live run in a map.
		local function spy(name: string): any
			return setmetatable({}, {
				__index = function(_, method: string)
					return function(_, ...)
						table.insert(calls, { service = name, method = method })
						if name == "RaidService" and method == "OnSettle" then
							local stepName, step = ...
							settles[stepName] = step
							return nil
						end
						if name == "RaidService" then
							if method == "IsInRun" then
								return inRun
							elseif method == "GetRun" then
								return if inRun then run else nil
							elseif method == "IsPolice" or method == "IsTravelling" then
								return false
							end
						end
						if
							string.match(method, "^Is")
							or string.match(method, "^Has")
							or string.match(method, "^Can")
						then
							return false
						end
						-- counts / levels / ranks answer 0 (nothing built, nothing earned)
						if
							string.match(method, "Level$")
							or string.match(method, "Count$")
							or string.match(method, "Rank$")
							or string.match(method, "Tier$")
							or string.match(method, "Gold$")
						then
							return 0
						end
						return nil
					end
				end,
			})
		end
		local registry: any = setmetatable({ DataService = DataService }, {
			__index = function(self, name: string)
				local made = spy(name)
				rawset(self, name, made)
				return made
			end,
		})
		local modules: { [string]: any } = {
			Net = net,
			FeatureFlags = {
				isEnabled = function(name: string)
					assert(Features.Flags[name] ~= nil, `unknown flag {name}`)
					return flagsOn and name ~= "Monetization"
				end,
				retired = function()
					return false
				end,
				version = function()
					return Features.Version
				end,
			},
			PlaceInfo = {
				kind = function()
					return place
				end,
				mapId = function()
					return if place == "Map" then "Map1" else nil
				end,
				neighborhoodId = function()
					return if place == "Neighborhood" then "Willowbrook" else nil
				end,
				placeIdFor = function()
					return nil
				end,
			},
			Build = absorber(),
			Prompts = absorber(),
			MovementGuard = absorber(),
		}
		if opts.rateLimit ~= true then
			modules.RateLimit = {
				new = function()
					return function()
						return true
					end
				end,
			}
		end
		local overrides = {
			game = env.game,
			workspace = env.workspace,
			Instance = {
				new = function(className: string)
					return { ClassName = className, SetExperimentalFeatures = function() end }
				end,
			},
			task = fakeTask,
			warn = function() end,
			__modules = modules,
		}
		-- The item and receipt owners are REAL (their changes land in `data`).
		local inventory = Runtime.loadFresh("ServerScriptService/Server/Services/Common/InventoryService", overrides)
		inventory:Init(registry)
		rawset(registry, "InventoryService", inventory)
		local receipts = Runtime.loadFresh("ServerScriptService/Server/Services/Common/ReceiptService", overrides)
		receipts:Init(registry)
		rawset(registry, "ReceiptService", receipts)
		local service = Runtime.loadFresh(`ServerScriptService/Server/Services/{spec.service}`, overrides)
		service:Init(registry)
		local startOk, startErr = pcall(function()
			service:Start()
		end)
		assert(startOk, `{spec.service}:Start failed in the harness: {startErr}`)
		-- the player joins and the profile loads (identity reveal, snapshots...)
		live = true
		for _, listener in fakes.Players.PlayerAdded.listeners do
			pcall(listener, player)
		end
		for _, callback in loadedCallbacks do
			pcall(callback, player, data)
		end
		live = false
		table.clear(calls) -- only what the requests do counts
		table.clear(net.sent)
		return {
			player = player,
			data = data,
			net = net,
			calls = calls,
			fire = function(remote: string, ...)
				live = true
				local ok, err = true, nil
				for _, listener in net.get(remote).OnServerEvent.listeners do
					local callOk, callErr = pcall(listener, player, ...)
					if not callOk then
						ok, err = false, tostring(callErr)
					end
				end
				live = false
				return ok, err
			end,
			listeners = function(remote: string)
				return #net.get(remote).OnServerEvent.listeners
			end,
			settles = settles,
		}
	end

	---------------------------------------------------------------------------
	-- The 0.47 client -> server remotes (Net.luau), their owner and a valid,
	-- side-effect-free control call. `args` = argument kinds per position:
	--   "string" | "string?" | "number" | "number?" | "boolean?"
	-- `wrongPlace` = where the handler must refuse.
	---------------------------------------------------------------------------
	local GUID = "00000000-0000-0000-0000-000000000000"
	local REMOTES = {
		{
			remote = "RequestDeepExpedition",
			service = "Map/DeepExpeditionService",
			place = "Map",
			wrongPlace = "Tavern",
			control = { "Status" },
			args = { "string" },
		},
		{
			remote = "RequestMasteryChoice",
			service = "Common/ProgressExtrasService",
			place = "Tavern",
			wrongPlace = "Map",
			control = { "FrostBolt", frostChoice },
			args = { "string", "string" },
		},
		{
			remote = "RequestMasterySnapshot",
			service = "Common/ProgressExtrasService",
			place = "Tavern",
			control = {},
			args = {},
		},
		{
			remote = "RequestProfessionSnapshot",
			service = "Common/ProfessionService",
			place = "Tavern",
			control = {},
			args = {},
		},
		{
			remote = "RequestMaterialSink",
			service = "Map/ServiceDeskService",
			place = "Map",
			wrongPlace = "Tavern",
			control = { Sinks.List[1].id },
			args = { "string" },
		},
		{
			remote = "RequestRestore",
			service = "Map/ServiceDeskService",
			place = "Map",
			wrongPlace = "Tavern",
			control = { Restoration.List[1].id, "uid-stash-1" },
			args = { "string", "string" },
		},
		{
			remote = "RequestEndgame",
			service = "Common/EndgameService",
			place = "Tavern",
			control = { "Status" },
			args = { "string" },
		},
		{
			remote = "RequestGarden",
			service = "Neighborhood/GardenService",
			place = "Neighborhood",
			wrongPlace = "Tavern",
			control = { "Harvest", "public", Gardening.List[1].id },
			args = { "string", "string?", "string?" },
		},
		{
			remote = "RequestRestore",
			service = "Neighborhood/GardenService",
			place = "Neighborhood",
			wrongPlace = "Tavern",
			control = { Restoration.List[1].id, "uid-stash-1" },
			args = { "string", "string" },
		},
		{
			remote = "RequestSiteCounterBuy",
			service = "Map/SiteCounterService",
			place = "Map",
			wrongPlace = "Tavern",
			control = { Counters.List[1].id, 1 },
			args = { "string", "number" },
		},
		{
			remote = "RequestCaravanBuy",
			service = "Map/CaravanService",
			place = "Map",
			wrongPlace = "Tavern",
			control = { Caravans.List[1].id, 1 },
			args = { "string", "number" },
		},
		{
			remote = "RequestAppraise",
			service = "Common/AppraisalService",
			place = "Tavern",
			wrongPlace = "Map",
			control = { GUID, false },
			args = { "string", "boolean?" },
		},
		{
			remote = "RequestCollections",
			service = "Common/RegionalCollectionService",
			place = "Tavern",
			control = {},
			args = {},
		},
		{
			remote = "RequestSocket",
			service = "Common/RunestoneService",
			place = "Tavern",
			wrongPlace = "Map",
			control = { "uid-stash-1", "uid-stash-2" },
			args = { "string", "string" },
		},
		{
			remote = "RequestUnsocket",
			service = "Common/RunestoneService",
			place = "Tavern",
			wrongPlace = "Map",
			control = { "uid-stash-1" },
			args = { "string" },
		},
		{
			remote = "RequestPurify",
			service = "Common/CursedGearService",
			place = "Tavern",
			wrongPlace = "Map",
			control = { "uid-stash-1" },
			args = { "string" },
		},
		{
			remote = "RequestGearProject",
			service = "Common/GearProjectService",
			place = "Tavern",
			wrongPlace = "Map",
			control = { "Status" },
			args = { "string", "string?", "string?" },
		},
		{
			remote = "RequestStudyTome",
			service = "Common/SpellbookService",
			place = "Tavern",
			wrongPlace = "Map",
			control = { GUID },
			args = { "string" },
		},
		{
			remote = "RequestSchoolStarter",
			service = "Common/SpellbookService",
			place = "Tavern",
			wrongPlace = "Map",
			control = { "Frost" },
			args = { "string" },
		},
		{
			remote = "RequestStudy",
			service = "Common/SchoolStudyService",
			place = "Tavern",
			wrongPlace = "Map",
			control = { "view" },
			args = { "string", "string?" },
		},
		{
			remote = "RequestLineageEvolve",
			service = "Common/IdentityService",
			place = "Tavern",
			wrongPlace = "Map",
			control = { "Bogus" },
			args = { "string" },
		},
		{
			remote = "RequestSetSecondary",
			service = "Common/IdentityService",
			place = "Tavern",
			wrongPlace = "Map",
			control = { 5 },
			args = { "number?" },
		},
		{
			remote = "RequestProfessionOrder",
			service = "Map/ProfessionOrderService",
			place = "Map",
			wrongPlace = "Tavern",
			control = { Orders.List[1].id },
			args = { "string" },
		},
		{
			-- the same remote's FA-0.47-15 salvage commission path (its own desk)
			remote = "RequestProfessionOrder",
			label = "salvage",
			service = "Map/ProfessionOrderService",
			place = "Map",
			wrongPlace = "Tavern",
			control = { Orders.Salvage[1].id },
			args = { "string" },
		},
		{
			remote = "RequestTournament",
			service = "Common/TournamentService",
			place = "Tavern",
			control = { Social.Cups[1].id, 4702 },
			args = { "string", "number" },
		},
		{
			remote = "RequestCommunity047",
			service = "Common/CommunityRestorationService",
			place = "Tavern",
			control = { "Status" },
			args = { "string" },
		},
		{
			remote = "RequestExhibition",
			service = "Neighborhood/ExhibitionService",
			place = "Neighborhood",
			control = { "List" },
			args = { "string", "number?", "string?" },
		},
		{
			remote = "RequestPreset",
			service = "Common/StorageService",
			place = "Tavern",
			wrongPlace = "Map",
			control = { 1, "Quote" },
			args = { "number", "string", "string?" },
		},
	}

	local function bigTable(n: number): any
		local t = {}
		for i = 1, n do
			t[i] = `x{i}`
		end
		return t
	end
	local function deepTable(depth: number): any
		local t: any = {}
		local at = t
		for _ = 1, depth do
			at.x = {}
			at = at.x
		end
		return t
	end
	local HUGE_STRING = string.rep("x", 100000)
	local COMMON_BAD: { { label: string, value: any } } = {
		{ label = "true", value = true },
		{ label = "table", value = {} },
		{ label = "big table", value = bigTable(20000) },
		{ label = "deep table", value = deepTable(300) },
		{ label = "Vector3 NaN", value = Runtime.Vector3.new(0 / 0, 0, 0) },
	}
	local STRING_BAD: { { label: string, value: any } } = {
		{ label = "number", value = 7 },
		{ label = "NaN", value = 0 / 0 },
		{ label = "huge string", value = HUGE_STRING },
		{ label = "binary string", value = "\255\0\254" },
		{ label = "unknown id", value = "Bogus.Id.47" },
	}
	local NUMBER_BAD: { { label: string, value: any } } = {
		{ label = "string", value = "1" },
		{ label = "NaN", value = 0 / 0 },
		{ label = "inf", value = math.huge },
		{ label = "-inf", value = -math.huge },
		{ label = "negative", value = -1 },
		{ label = "zero", value = 0 },
		{ label = "fraction", value = 1.5 },
		{ label = "huge", value = 2 ^ 53 },
	}

	-- Every abusive argument list for a remote: each bad value in each position.
	local function cases(spec: any): { { label: string, args: { any }, n: number } }
		local out = {}
		for position, kind in spec.args do
			local optional = string.sub(kind, -1) == "?"
			local base = string.gsub(kind, "%?", "")
			local list = table.clone(COMMON_BAD)
			if not optional then
				table.insert(list, { label = "nil", value = nil })
			end
			for _, bad in (if base == "number" then NUMBER_BAD elseif base == "string" then STRING_BAD else {}) do
				table.insert(list, bad)
			end
			if base == "boolean" then
				table.insert(list, { label = "string", value = "yes" })
				table.insert(list, { label = "number", value = 1 })
			end
			for _, bad in list do
				-- RequestSetSecondary: 0 means "clear" (documented); its own test covers it
				if not (spec.remote == "RequestSetSecondary" and bad.label == "zero") then
					local args = table.clone(spec.control)
					for i = #args + 1, #spec.args do
						args[i] = nil
					end
					args[position] = bad.value
					table.insert(
						out,
						{ label = `arg {position} {bad.label}`, args = args, n = math.max(#spec.args, 1) }
					)
				end
			end
		end
		return out
	end

	local function writesIn(calls: { { service: string, method: string } }): { string }
		local out = {}
		for _, call in calls do
			if isWrite(call.method) then
				table.insert(out, `{call.service}:{call.method}`)
			end
		end
		return out
	end

	local function name(spec: any): string
		return `{spec.remote} ({spec.service}{if spec.label then `, {spec.label}` else ""})`
	end

	describe("0.47 H03 | remote abuse through the real handlers", function()
		it("the table covers every 0.47 client -> server remote in Shared/Net", function()
			local fs = require("@lune/fs")
			local source = fs.readFile("src/shared/Net.luau")
			local covered = {}
			for _, spec in REMOTES do
				covered[spec.remote] = true
			end
			-- every Request* remote declared after the 0.47 anchor line
			local anchor = string.find(source, '"RequestDeepExpedition"', 1, true)
			local finish = string.find(source, '"RequestCrimeConsent"', 1, true)
			assert(anchor and finish, "Net.luau anchors moved")
			local missing = {}
			for remote in string.gmatch(string.sub(source, anchor - 1, finish), '"(Request[%w]+)"') do
				if not covered[remote] then
					table.insert(missing, remote)
				end
			end
			-- 0.47 remotes declared between older ones (by their 0.47 comment)
			for line in string.gmatch(source, "[^\n]+") do
				local remote = string.match(line, '^%s*"(Request[%w]+)",%s*%-%-.*0%.47')
				if remote and not covered[remote] then
					table.insert(missing, remote)
				end
			end
			expect(table.concat(missing, ", ")).toBe("")
		end)

		it("the harness sees real changes: valid requests do change the profile", function()
			local cases = {
				{ index = "RequestSchoolStarter", args = { "Frost" }, path = "Spellbook.Starter", want = "Frost" },
				{ index = "RequestSetSecondary", args = { 0 }, path = "Identity.Secondary", want = "" },
				{ index = "RequestMasteryChoice", args = { "Fireball", "" }, path = "Extras.MasteryChoice.Fireball" },
			}
			for _, case in cases do
				local spec
				for _, candidate in REMOTES do
					if candidate.remote == case.index then
						spec = candidate
					end
				end
				local w = world(spec, {})
				local before = deepCopy(w.data)
				local ok, err = w.fire(spec.remote, table.unpack(case.args))
				expect(err or "").toBe("")
				expect(ok).toBe(true)
				local value: any = w.data
				for part in string.gmatch(case.path, "[^%.]+") do
					value = value[part]
				end
				expect(`{case.index} {tostring(value)}`).toBe(`{case.index} {tostring(case.want)}`)
				expect(diff(before, w.data, "data") ~= "").toBe(true)
			end
		end)

		it("no 0.47 remote owner is ungated: every one checks a feature flag (OB-H-158, FA-0.47-16)", function()
			local fs = require("@lune/fs")
			local ungated = {}
			for _, spec in REMOTES do
				local source = fs.readFile(`src/server/Services/{spec.service}.luau`)
				if string.find(source, "FeatureFlags.isEnabled", 1, true) == nil then
					table.insert(ungated, `{spec.remote} ({spec.service})`)
				end
			end
			table.sort(ungated)
			expect(table.concat(ungated, ", ")).toBe("")
			-- FA-0.47-16: Chapter A learning is behind its own flag
			for _, service in { "Common/SpellbookService", "Common/SchoolStudyService" } do
				local source = fs.readFile(`src/server/Services/{service}.luau`)
				expect(`{service} {string.find(source, 'isEnabled("SpellLearning047")', 1, true) ~= nil}`).toBe(
					`{service} true`
				)
			end
		end)

		for _, spec in REMOTES do
			it(`{name(spec)}: connected, and a valid control call is reached`, function()
				local w = world(spec, {})
				expect(w.listeners(spec.remote)).toBeAtLeast(1)
				local ok, err = w.fire(spec.remote, table.unpack(spec.control, 1, math.max(#spec.args, 1)))
				expect(err or "").toBe("")
				expect(ok).toBe(true)
				-- reached = it looked at a dependency or answered the client
				expect(#w.calls + #w.net.sent).toBeAtLeast(1)
			end)

			it(`{name(spec)}: bad types / numbers / oversized input change nothing and never error`, function()
				local failures = {}
				for _, case in cases(spec) do
					local w = world(spec, {})
					local before = deepCopy(w.data)
					local ok, err = w.fire(spec.remote, table.unpack(case.args, 1, case.n))
					local changed = diff(before, w.data, "data")
					local writes = writesIn(w.calls)
					if not ok then
						table.insert(failures, `{case.label}: error {err}`)
					elseif changed ~= "" then
						table.insert(failures, `{case.label}: changed {changed}`)
					elseif #writes > 0 then
						table.insert(failures, `{case.label}: wrote {table.concat(writes, ",")}`)
					end
				end
				expect(table.concat(failures, "\n")).toBe("")
			end)

			it(`{name(spec)}: junk extra arguments are ignored (same outcome as the valid call)`, function()
				local control = world(spec, {})
				local n = math.max(#spec.args, 1)
				control.fire(spec.remote, table.unpack(spec.control, 1, n))
				local junk = world(spec, {})
				local args = table.clone(spec.control)
				args[n + 1] = HUGE_STRING
				args[n + 2] = bigTable(20000)
				local ok, err = junk.fire(spec.remote, table.unpack(args, 1, n + 2))
				expect(err or "").toBe("")
				expect(ok).toBe(true)
				expect(shapeDiff(control.data, junk.data, "data")).toBe("")
			end)

			it(`{name(spec)}: refused with every flag off and in the wrong place`, function()
				local failures = {}
				local variants: { { label: string, opts: any } } = {}
				table.insert(variants, { label = "flags off", opts = { flags = false } })
				if spec.wrongPlace then
					table.insert(variants, { label = `in {spec.wrongPlace}`, opts = { place = spec.wrongPlace } })
				end
				if spec.place ~= "Map" then
					-- a hub request while a run is live for this player (travel window)
					table.insert(variants, { label = "during a run", opts = { inRun = true } })
				end
				for _, variant in variants do
					local w = world(spec, variant.opts)
					local before = deepCopy(w.data)
					local ok, err = w.fire(spec.remote, table.unpack(spec.control, 1, math.max(#spec.args, 1)))
					local changed = diff(before, w.data, "data")
					local writes = writesIn(w.calls)
					if not ok then
						table.insert(failures, `{variant.label}: error {err}`)
					elseif changed ~= "" then
						table.insert(failures, `{variant.label}: changed {changed}`)
					elseif #writes > 0 then
						table.insert(failures, `{variant.label}: wrote {table.concat(writes, ",")}`)
					end
				end
				expect(table.concat(failures, "\n")).toBe("")
			end)

			it(`{name(spec)}: spam past the rate limit is cut off`, function()
				local once = world(spec, { rateLimit = true })
				once.fire(spec.remote, table.unpack(spec.control, 1, math.max(#spec.args, 1)))
				local single = #once.calls + #once.net.sent
				local spam = world(spec, { rateLimit = true })
				for _ = 1, 60 do
					spam.fire(spec.remote, table.unpack(spec.control, 1, math.max(#spec.args, 1)))
				end
				local total = #spam.calls + #spam.net.sent
				-- 60 calls in the same instant do at most twice the work of one
				expect(total).toBeAtMost(math.max(single, 1) * 2)
			end)
		end
	end)
	-- 0.47 settlement steps (RaidService:OnSettle). A crash after a step ran but
	-- before its Done mark was saved replays it on the next load
	-- (RaidService:RetrySettlements), so every step must be idempotent or
	-- receipt-guarded: the replay changes nothing.
	describe("0.47 H03 | settlement replayed after a crash changes nothing", function()
		local STEPS = {
			{ service = "Common/SchoolStudyService", place = "Tavern", step = "SchoolStudy" },
			{ service = "Common/SecretCustodyService", place = "Tavern", step = "SecretCustody" },
			{ service = "Common/FactionService", place = "Tavern", step = "Factions" },
			{ service = "Map/DeepExpeditionService", place = "Map", step = "DeepExpeditions" },
			{ service = "Map/TreasureMapService", place = "Map", step = "TreasureTrails" },
			-- FA-0.47-16: the 0.46 extraction learning, live while SpellLearning047 is off
			{ service = "Common/SpellbookService", place = "Tavern", step = "Spellbook", opts = { flags = false } },
		}
		for _, entry in STEPS do
			it(`{entry.step} ({entry.service}): a replay after Extracted / Died / Arrested is a no-op`, function()
				for _, outcome in { "Extracted", "Died", "Arrested", "Returned" } do
					local w = world(entry, (entry :: any).opts or {})
					local step = w.settles[entry.step]
					assert(step ~= nil, `{entry.step} is registered with RaidService:OnSettle`)
					local summary = {
						outcome = outcome,
						runId = "run-4701",
						mapId = "Silverport",
						gold = 40,
						items = {
							{ uid = "uid-run-47", id = "Val_HexBag", c = "F" },
							{ uid = "uid-run-48", id = "Spell_Fireball" },
						},
						startedAt = 0,
						settledAt = 100,
					}
					local ok, err = pcall(step, w.player, w.data, summary)
					expect(`{outcome} {err or ""}`).toBe(`{outcome} `)
					expect(ok).toBe(true)
					local once = deepCopy(w.data)
					local again, againErr = pcall(step, w.player, w.data, summary)
					expect(`{outcome} {againErr or ""}`).toBe(`{outcome} `)
					expect(again).toBe(true)
					expect(`{outcome} {diff(once, w.data, "data")}`).toBe(`{outcome} `)
				end
			end)
		end
		it("SchoolStudy: an extraction proof is recorded once and never lowered by a replay", function()
			local w = world({ service = "Common/SchoolStudyService", place = "Tavern" }, {})
			w.data.Study.Proven = 1
			local step = w.settles.SchoolStudy
			local summary = { outcome = "Extracted", runId = "run-4701", mapId = "Silverport", gold = 0, items = {} }
			step(w.player, w.data, summary)
			local proven = w.data.Study.Proven
			expect(proven).toBeAtLeast(2)
			step(w.player, w.data, summary)
			step(w.player, w.data, { outcome = "Extracted", runId = "run-1", mapId = "Map1", gold = 0, items = {} })
			expect(w.data.Study.Proven).toBe(proven)
		end)
		it("FA-0.47-16: SpellLearning047 off = no proof is recorded, the 0.46 extraction learning runs", function()
			local summary = {
				outcome = "Extracted",
				runId = "run-4702",
				mapId = "Silverport",
				gold = 0,
				items = { { uid = "uid-run-49", id = "Spell_Fireball" } },
			}
			local school = world({ service = "Common/SchoolStudyService", place = "Tavern" }, { flags = false })
			local before = deepCopy(school.data)
			school.settles.SchoolStudy(school.player, school.data, summary)
			expect(diff(before, school.data, "data")).toBe("")
			local off = world({ service = "Common/SpellbookService", place = "Tavern" }, { flags = false })
			off.data.Spellbook.Learned.Fireball = nil
			off.settles.Spellbook(off.player, off.data, summary)
			expect(off.data.Spellbook.Learned.Fireball ~= nil).toBe(true)
			local on = world({ service = "Common/SpellbookService", place = "Tavern" }, {})
			on.data.Spellbook.Learned.Fireball = nil
			local onBefore = deepCopy(on.data)
			on.settles.Spellbook(on.player, on.data, summary)
			expect(diff(onBefore, on.data, "data")).toBe("") -- FA-0.47-01: study, never automatic
		end)
	end)
end
