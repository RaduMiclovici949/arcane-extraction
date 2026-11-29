--!strict
-- CHARACTERIZATION tests (0.25 WP1): they pin down what the 0.2 baseline
-- (tag v0.2-baseline, 46bbe94) actually does today, so the 0.25 refactors can
-- prove they preserve it. They are NOT statements of intended behavior.
--
-- Naming:
--   "Characterization | ..."              current 0.2 behavior to preserve.
--   "Characterization (KNOWN DEFECT) | ..." current behavior that is a known
--       defect. The work package named in the test is expected to change it;
--       that WP must replace the test with a "Regression | ..." test for the
--       intended behavior (never just delete it).
--   "Regression | ..." (none yet)          intended behavior a bug fix enforces.

local Saves = require("./fixtures/Saves")

-- Template key paths of Config/Data.Template at each historical DataVersion,
-- read from git history (see tests/fixtures/Saves.luau for the commits).
-- Arrays (item lists, spell slots) are data, not shape.
local V1 = {
	"ClaimTimes",
	"DataVersion",
	"Equipped",
	"Equipped.Armor",
	"Equipped.Bag",
	"Equipped.Spells",
	"Gold",
	"House",
	"House.Buildings",
	"House.Tier",
	"NewPlayerItemsGiven",
	"OwnedBrooms",
	"Packed",
	"Research",
	"Research.Done",
	"Stash",
	"StashSlots",
	"Stats",
	"Stats.Arrests",
	"Stats.Deaths",
	"Stats.Extractions",
	"Stats.Raids",
}
local ADDED: { { string } } = {
	{},
	{ "Equipped.Trinket", "Equipped.Wand" },
	{
		"Cosmetics",
		"Cosmetics.Aura",
		"Cosmetics.BroomSkin",
		"Cosmetics.Dye",
		"Cosmetics.Hat",
		"Cosmetics.Title",
		"Cosmetics.Trail",
		"Unlocks",
	},
	{
		"Materials",
		"Materials.Bone",
		"Materials.Cloth",
		"Materials.Essence",
		"Materials.Gem",
		"Materials.Glass",
		"Materials.Metal",
		"Materials.Wood",
	},
	{
		"House.Furniture",
		"House.Furniture.Floor",
		"House.Furniture.Light",
		"House.Furniture.Seat",
		"House.Furniture.Wall",
		"Trophies",
	},
	{ "Grimoire", "Level", "XP" },
	{ "Quests", "Quests.Active", "Quests.Done" },
}

-- Template keys whose contents are player data (an item, an id -> value map),
-- so a played save has extra keys under them that are not shape.
local DATA_HOLDERS = {
	ClaimTimes = true,
	["Equipped.Armor"] = true,
	["Equipped.Bag"] = true,
	["Equipped.Wand"] = true,
	["Equipped.Trinket"] = true,
	Unlocks = true,
	Grimoire = true,
	["Quests.Done"] = true,
}

local function isUnderDataHolder(path: string): boolean
	local parent = string.match(path, "^(.*)%.[^%.]+$")
	while parent do
		if DATA_HOLDERS[parent] then
			return true
		end
		parent = string.match(parent, "^(.*)%.[^%.]+$")
	end
	return false
end

local function historicalPaths(version: number): { string }
	local list = table.clone(V1)
	for v = 2, version do
		for _, path in ADDED[v] do
			table.insert(list, path)
		end
	end
	table.sort(list)
	return list
end

-- Key paths of a value (string keys; recurse into non-array tables).
local function pathsOf(value: any, prefix: string, out: { string }): { string }
	for key, child in value do
		if type(key) == "string" then
			local path = if prefix == "" then key else `{prefix}.{key}`
			table.insert(out, path)
			if type(child) == "table" and #child == 0 and next(child) ~= nil then
				pathsOf(child, path, out)
			end
		end
	end
	return out
end

-- Template-style paths: also descends into empty tables' declared keys.
local function templatePaths(value: any, prefix: string, out: { string }): { string }
	for key, child in value do
		if type(key) == "string" then
			local path = if prefix == "" then key else `{prefix}.{key}`
			table.insert(out, path)
			if type(child) == "table" and #child == 0 then
				templatePaths(child, path, out)
			end
		end
	end
	return out
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end

-- Mirror of the vendored ProfileStore ReconcileTable
-- (src/server/Packages/ProfileStore.luau, ReconcileTable): string keys only;
-- missing keys get a deep copy of the template value; existing tables recurse.
local function reconcile(target: any, template: any)
	for k, v in template do
		if type(k) == "string" then
			if target[k] == nil then
				target[k] = deepCopy(v)
			elseif type(target[k]) == "table" and type(v) == "table" then
				reconcile(target[k], v)
			end
		end
	end
end

-- Every leaf of `original` (except DataVersion) still has the same value in `result`.
local function lostValues(original: any, result: any, prefix: string, out: { string }): { string }
	for key, value in original do
		local path = if prefix == "" then tostring(key) else `{prefix}.{key}`
		if path ~= "DataVersion" then
			if type(value) == "table" then
				if type(result[key]) ~= "table" then
					table.insert(out, path)
				else
					lostValues(value, result[key], path, out)
				end
			elseif result[key] ~= value then
				table.insert(out, `{path} ({tostring(value)} -> {tostring(result[key])})`)
			end
		end
	end
	return out
end

local function missingFrom(have: { string }, need: { string }): { string }
	local set = {}
	for _, p in have do
		set[p] = true
	end
	local missing = {}
	for _, p in need do
		if not set[p] then
			table.insert(missing, p)
		end
	end
	return missing
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Data = Runtime.require("ReplicatedStorage/Shared/Config/Data")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
	local current = Data.Template.DataVersion
	local templateNow = templatePaths(Data.Template, "", {})

	-- DataService.loadPlayer: profile:Reconcile() then SaveMigrations.run().
	local function loadLikeProduction(save: any): any
		reconcile(save, Data.Template)
		SaveMigrations.run(save)
		return save
	end

	describe("Characterization | save fixtures", function()
		it("there is a fixture for every DataVersion up to the current one", function()
			expect(#Saves.ByVersion).toBe(current)
		end)
		it("each fixture has exactly the field set of its historical template", function()
			for version, make in Saves.ByVersion do
				local fixture = make()
				expect(fixture.DataVersion).toBe(version)
				local have = templatePaths(fixture, "", {})
				local need = historicalPaths(version)
				local missing = missingFrom(have, need)
				local extra = {}
				for _, path in missingFrom(need, have) do
					if not isUnderDataHolder(path) then
						table.insert(extra, path)
					end
				end
				if #missing > 0 or #extra > 0 then
					error(`v{version} fixture: missing {table.concat(missing, ",")} extra {table.concat(extra, ",")}`)
				end
			end
		end)
		it("the newest historical template equals today's template", function()
			table.sort(templateNow)
			expect(table.concat(templateNow, ",")).toBe(table.concat(historicalPaths(current), ","))
		end)
	end)

	describe("Characterization | migrating every historical save (Reconcile, then SaveMigrations)", function()
		for version, make in Saves.ByVersion do
			it(`v{version} -> v{current}: current version, full shape, no player value lost`, function()
				local original = make()
				local migrated = loadLikeProduction(deepCopy(original))
				expect(migrated.DataVersion).toBe(current)
				local missing = missingFrom(templatePaths(migrated, "", {}), templateNow)
				if #missing > 0 then
					error(`missing after migration: {table.concat(missing, ", ")}`)
				end
				local lost = lostValues(original, migrated, "", {})
				if #lost > 0 then
					error(`changed or lost: {table.concat(lost, ", ")}`)
				end
			end)
		end
		it("SaveMigrations alone (no Reconcile) also produces the full current shape from v1", function()
			local migrated = deepCopy(Saves.ByVersion[1]())
			SaveMigrations.run(migrated)
			local missing = missingFrom(templatePaths(migrated, "", {}), templateNow)
			if #missing > 0 then
				error(`missing: {table.concat(missing, ", ")}`)
			end
		end)
		it("item UIDs, conditions and traits survive migration unchanged", function()
			local migrated = loadLikeProduction(deepCopy(Saves.ByVersion[3]()))
			expect(migrated.Stash[1].uid).toBe("uid-stash-1")
			expect(migrated.Stash[3].uid).toBe("uid-stash-3")
			expect(migrated.Stash[3].c).toBe("P")
			expect(migrated.Equipped.Wand.uid).toBe("uid-wand-1")
			expect(migrated.Equipped.Spells[1].uid).toBe("uid-spell-1")
			expect(migrated.Equipped.Spells[2]).toBe(false)
		end)
		it("migrating a current save again changes nothing", function()
			local once = loadLikeProduction(deepCopy(Saves.ByVersion[current]()))
			local twice = loadLikeProduction(deepCopy(once))
			expect(#lostValues(once, twice, "", {})).toBe(0)
			expect(#lostValues(twice, once, "", {})).toBe(0)
		end)
		it("a save written mid-run keeps its Run (carried items, gold) through load", function()
			local migrated = loadLikeProduction(Saves.v7MidRun())
			expect(migrated.Run.MapId).toBe("Map1")
			expect(migrated.Run.CarriedGold).toBe(55)
			expect(migrated.Run.Carried[1].uid).toBe("uid-run-1")
		end)
		it("Reconcile never overwrites existing values (Stats keeps its v1 key names)", function()
			local migrated = loadLikeProduction(deepCopy(Saves.ByVersion[1]()))
			expect(migrated.Stats.Raids).toBe(12)
			expect(migrated.Stats.Runs).toBeNil()
		end)
	end)

	describe("Characterization (KNOWN DEFECT -> WP4) | unsupported save versions", function()
		it("a save from a FUTURE version is stamped down to the current version (should be refused)", function()
			local future = deepCopy(Saves.ByVersion[current]())
			future.DataVersion = current + 1
			future.FutureField = "kept"
			loadLikeProduction(future)
			expect(future.DataVersion).toBe(current) -- downgrade stamp: an old writer would now own a newer save
			expect(future.FutureField).toBe("kept")
		end)
		it("a save with no DataVersion gets the current version from Reconcile, so no step runs", function()
			local unversioned = deepCopy(Saves.ByVersion[1]())
			unversioned.DataVersion = nil
			loadLikeProduction(unversioned)
			expect(unversioned.DataVersion).toBe(current)
			-- fields still appear, but only because Reconcile fills template defaults
			expect(unversioned.Equipped.Wand).toBe(false)
		end)
	end)

	-- Drives the real Shared/Util/Loader with fake module folders.
	local function makeLoader(log: { string })
		local fakeTask = {
			spawn = function(fn: (...any) -> ...any, ...: any)
				fn(...)
			end,
		}
		local function fakeWarn(...: any)
			local parts = {}
			for _, v in { ... } do
				table.insert(parts, tostring(v))
			end
			table.insert(log, "warn: " .. table.concat(parts, " "))
		end
		local function fakeRequire(target: any): any
			return target.module
		end
		return Runtime.loadFresh(
			"ReplicatedStorage/Shared/Util/Loader",
			{ task = fakeTask, warn = fakeWarn, require = fakeRequire }
		)
	end
	local function folder(name: string, modules: { [string]: any }): any
		local children = {}
		for moduleName, module in modules do
			table.insert(children, {
				Name = moduleName,
				module = module,
				IsA = function(_, className: string)
					return className == "ModuleScript"
				end,
			})
		end
		return {
			GetChildren = function()
				return children
			end,
			GetFullName = function()
				return name
			end,
		}
	end
	local function service(log: { string }, name: string, failInit: boolean?, failStart: boolean?): any
		return {
			Init = function(_, registry)
				table.insert(log, `init {name}`)
				assert(registry[name] ~= nil, "registry has every module before Init")
				if failInit then
					error(`{name} init boom`)
				end
			end,
			Start = function()
				table.insert(log, `start {name}`)
				if failStart then
					error(`{name} start boom`)
				end
			end,
		}
	end
	local function count(log: { string }, prefix: string): number
		local n = 0
		for _, line in log do
			if string.sub(line, 1, #prefix) == prefix then
				n += 1
			end
		end
		return n
	end

	describe("Characterization | Loader lifecycle (0.2)", function()
		it("every Init runs before any Start; one shared registry across folders", function()
			local log = {}
			local Loader = makeLoader(log)
			local registry = Loader.run({
				folder("Common", { A = service(log, "A"), B = service(log, "B") }),
				nil,
				folder("Map", { C = service(log, "C") }),
			})
			expect(registry.A ~= nil and registry.C ~= nil).toBeTruthy()
			local lastInit, firstStart = 0, math.huge
			for i, line in log do
				if string.sub(line, 1, 4) == "init" then
					lastInit = i
				elseif string.sub(line, 1, 5) == "start" then
					firstStart = math.min(firstStart, i)
				end
			end
			expect(count(log, "init")).toBe(3)
			expect(count(log, "start")).toBe(3)
			expect(lastInit < firstStart).toBeTruthy()
		end)
		it("a duplicate module name across folders is an error", function()
			local Loader = makeLoader({})
			local ok = pcall(Loader.run, {
				folder("Common", { A = {} }),
				folder("Map", { A = {} }),
			})
			expect(ok).toBe(false)
		end)
	end)

	describe("Characterization (KNOWN DEFECT -> WP2) | Loader keeps going after failures", function()
		it("a failing Init only warns; every module, even the failed one, still Starts", function()
			local log = {}
			local Loader = makeLoader(log)
			Loader.run({ folder("Common", { Data = service(log, "Data", true), Quest = service(log, "Quest") }) })
			expect(count(log, "warn: [Loader] Data:Init failed")).toBe(1)
			expect(count(log, "start Data")).toBe(1) -- half-initialized service is started anyway
			expect(count(log, "start Quest")).toBe(1)
		end)
		it("a failing Start only warns; the other modules keep running", function()
			local log = {}
			local Loader = makeLoader(log)
			Loader.run({ folder("Common", { Data = service(log, "Data", false, true), Quest = service(log, "Quest") }) })
			expect(count(log, "warn: [Loader] Data:Start failed")).toBe(1)
			expect(count(log, "start Quest")).toBe(1)
		end)
	end)
end
