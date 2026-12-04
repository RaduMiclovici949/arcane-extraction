--!strict
-- 0.47 Chapter H integrity (H03 persistence + security, H04 gates).
-- docs/audits/0.47/H/INTEGRITY.md; obligations OB-H-150 .. OB-H-165.
--   * migration matrix: every played-save fixture from v20 to the current
--     DataVersion goes through the production load path (SaveGuard ->
--     normalize -> SaveMigrations.runAtomic) and comes out guard-clean, in
--     the full current shape, idempotent, with every item UID and every
--     player value kept; a future save is refused untouched; a crash in any
--     step leaves the save untouched and a retry equals a clean run. The
--     matrix follows Saves.ByVersion, so the next save version is covered as
--     soon as its fixture lands;
--   * SaveGuard requires every template field from the version it appeared in;
--   * one owner per 0.47 save field (static scan of every writer);
--   * receipts: 0.47 receipt keys are valid; a twice-claimed, failed, or
--     reloaded-mid-grant claim grants exactly once;
--   * gates: Release keeps every 0.47 flag and the external gates off; the
--     Studio profile and overrides do nothing outside Studio; no real
--     purchase path; Studio-only hooks exist only under RunService:IsStudio().
-- The remote-abuse matrix and settlement replay are in RemoteAbuse047H.spec.

local fs = require("@lune/fs")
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

-- Every leaf of `original` that is missing or different in `result`.
local function lostValues(original: any, result: any, prefix: string, out: { string }): { string }
	for key, value in original do
		local path = if prefix == "" then tostring(key) else `{prefix}.{tostring(key)}`
		if path ~= "DataVersion" then
			if type(value) == "table" then
				if type(result) ~= "table" or type(result[key]) ~= "table" then
					table.insert(out, path)
				else
					lostValues(value, result[key], path, out)
				end
			elseif type(result) ~= "table" or result[key] ~= value then
				table.insert(out, path)
			end
		end
	end
	return out
end

-- Template key paths and types (arrays are data, not shape).
local function shapeOf(value: any, path: string, out: { [string]: string }): { [string]: string }
	for key, child in value do
		if type(key) == "string" then
			local childPath = if path == "" then key else `{path}.{key}`
			out[childPath] = type(child)
			if type(child) == "table" and #child == 0 then
				shapeOf(child, childPath, out)
			end
		end
	end
	return out
end

local function luauFiles(dir: string, out: { string }): { string }
	for _, entry in fs.readDir(dir) do
		local path = `{dir}/{entry}`
		if fs.isDir(path) then
			luauFiles(path, out)
		elseif string.sub(entry, -5) == ".luau" then
			table.insert(out, path)
		end
	end
	table.sort(out)
	return out
end

-- Source lines without comments (strings are kept; good enough for scans).
local function codeLines(source: string): { string }
	local out = {}
	local inBlock = false
	for line in string.gmatch(source .. "\n", "([^\n]*)\n") do
		if inBlock then
			if string.find(line, "]]", 1, true) then
				inBlock = false
			end
			table.insert(out, "")
		elseif string.match(line, "^%s*%-%-%[%[") then
			inBlock = string.find(line, "]]", 1, true) == nil
			table.insert(out, "")
		else
			local cut = string.find(line, "--", 1, true)
			table.insert(out, if cut then string.sub(line, 1, cut - 1) else line)
		end
	end
	return out
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local ServerUtil = "ServerScriptService/Server/Util/"
	local Data = Runtime.require(Shared .. "Config/Data")
	local Features = Runtime.require(Shared .. "Config/Features")
	local SaveGuard = Runtime.require(ServerUtil .. "SaveGuard")
	local SaveMigrations = Runtime.require(ServerUtil .. "SaveMigrations")
	local ItemLedger = Runtime.require(ServerUtil .. "ItemLedger")
	local ReceiptLedger = Runtime.require(ServerUtil .. "ReceiptLedger")
	local current = Data.Template.DataVersion
	local templateShape = shapeOf(Data.Template, "", {})

	-- DataService.loadPlayer's order: SaveGuard.check, normalizeVersion,
	-- SaveMigrations.runAtomic (then Reconcile, which only fills absent keys).
	local function load(save: any): (string, any)
		local verdict, why = SaveGuard.check(save, Data.Template)
		if verdict ~= "ok" then
			return `{verdict}: {why}`, save
		end
		SaveGuard.normalizeVersion(save)
		local ok, err = SaveMigrations.runAtomic(save)
		if not ok then
			return `migration: {err}`, save
		end
		return "ok", save
	end

	local function uids(save: any): string
		local list = {}
		for _, at in ItemLedger.locations(save) do
			table.insert(list, `{at.place}:{tostring(at.item.uid)}`)
		end
		table.sort(list)
		return table.concat(list, ",")
	end

	local FIRST = 20 -- the bible's migration range starts at the accepted 0.45 save

	---------------------------------------------------------------------------
	describe("0.47 H03 | migration matrix v20 -> current (OB-H-150)", function()
		it("there is a played-save fixture for every version up to the current one", function()
			expect(#Saves.ByVersion).toBe(current)
			expect(current).toBeAtLeast(32)
		end)

		for version = FIRST, #Saves.ByVersion do
			it(`v{version}: guard-clean, full shape, idempotent, every UID and value kept`, function()
				local original = Saves.ByVersion[version]()
				local verdict, migrated = load(deepCopy(original))
				expect(verdict).toBe("ok")
				expect(migrated.DataVersion).toBe(current)
				-- the migrated save is accepted again (a reload right after)
				local again, againWhy = SaveGuard.check(migrated, Data.Template)
				expect(`{again} {againWhy}`).toBe("ok ")
				-- full current shape without Reconcile
				local missing = {}
				for path, kind in templateShape do
					local value: any = migrated
					for part in string.gmatch(path, "[^%.]+") do
						value = if type(value) == "table" then value[part] else nil
					end
					-- an equipment slot holds the item itself (false = empty)
					local slot = string.sub(path, 1, 9) == "Equipped." and kind == "boolean" and type(value) == "table"
					if type(value) ~= kind and not slot then
						table.insert(missing, `{path}:{type(value)}`)
					end
				end
				table.sort(missing)
				expect(table.concat(missing, ", ")).toBe("")
				-- idempotent: loading the migrated save again changes nothing
				local twiceVerdict, twice = load(deepCopy(migrated))
				expect(twiceVerdict).toBe("ok")
				expect(diff(migrated, twice, "data")).toBe("")
				-- every item keeps its UID and place
				expect(uids(migrated)).toBe(uids(original))
				-- no field is reset: every pre-existing value survives, except the
				-- documented v26 FB.25 conversion (Alchemy Lab -> Potion Distillery)
				local lost = lostValues(original, migrated, "", {})
				local unexplained = {}
				for _, path in lost do
					local fb25 = string.sub(path, 1, 16) == "House.Buildings."
						and version < 26
						and migrated.Businesses.Owned.PotionDistillery ~= nil
					if not fb25 then
						table.insert(unexplained, path)
					end
				end
				expect(table.concat(unexplained, ", ")).toBe("")
			end)
		end

		it("a future save (current + 1, + 100) is refused untouched, before any migration", function()
			for version = FIRST, #Saves.ByVersion do
				for _, ahead in { 1, 100 } do
					local save = Saves.ByVersion[version]()
					save.DataVersion = current + ahead
					local before = deepCopy(save)
					local verdict = load(save)
					expect(string.sub(verdict, 1, 6)).toBe("future")
					expect(diff(before, save, "data")).toBe("")
				end
			end
			-- DataService checks the guard before it migrates (SaveMigrations.run
			-- alone would stamp a future save down)
			local source = fs.readFile("src/server/Services/Common/DataService.luau")
			local guard = string.find(source, "SaveGuard.check(profile.Data", 1, true)
			local migrate = string.find(source, "local migrated, migrateError = migrate(profile.Data)", 1, true)
			expect(guard ~= nil and migrate ~= nil and guard < migrate).toBe(true)
			expect(string.find(source, "SaveMigrations.runAtomic(data)", 1, true) ~= nil).toBe(true)
		end)

		it("a crash in any step leaves the save untouched; the retry equals a clean migration", function()
			for version = FIRST, #Saves.ByVersion - 1 do
				local clean = select(2, load(Saves.ByVersion[version]()))
				for failAt = version, #SaveMigrations.Steps do
					local save = Saves.ByVersion[version]()
					local before = deepCopy(save)
					local steps = table.clone(SaveMigrations.Steps)
					local real = steps[failAt]
					steps[failAt] = function(data: any)
						real(data) -- the step's writes happen, then the server dies
						data.HalfMigrated = true
						error(`crash in step {failAt}`)
					end
					local ok, err = SaveMigrations.runAtomic(save, steps)
					expect(ok).toBe(false)
					expect(string.find(err or "", `crash in step {failAt}`, 1, true) ~= nil).toBe(true)
					expect(`v{version} step {failAt}: {diff(before, save, "data")}`).toBe(`v{version} step {failAt}: `)
					local verdict, retried = load(save)
					expect(verdict).toBe("ok")
					expect(`v{version} step {failAt}: {diff(clean, retried, "data")}`).toBe(
						`v{version} step {failAt}: `
					)
				end
			end
		end)

		it("the one value-changing step (v23 mastery x10) applies exactly once across a crash and a retry", function()
			local save = Saves.ByVersion[22]()
			save.Extras.Mastery = { Fireball = 5 }
			local steps = table.clone(SaveMigrations.Steps)
			steps[#steps] = function()
				error("crash in the last step")
			end
			expect((SaveMigrations.runAtomic(save, steps))).toBe(false)
			expect(save.Extras.Mastery.Fireball).toBe(5)
			expect(save.DataVersion).toBe(22)
			expect(load(save)).toBe("ok")
			expect(save.Extras.Mastery.Fireball).toBe(50)
			expect(load(save)).toBe("ok")
			expect(save.Extras.Mastery.Fireball).toBe(50)
		end)

		it(
			"a malformed 0.47 field refuses the save untouched (Study, Professions, MasteryChoice, Secondary)",
			function()
				local corruptions: { (any) -> () } = {
					function(s)
						s.Study = "x"
					end,
					function(s)
						s.Study.Proven = "high"
					end,
					function(s)
						s.Professions = 5
					end,
					function(s)
						s.Professions.Xp.Herbalism = 0 / 0
					end,
					function(s)
						s.Professions.Garden.public = { P = 7 }
					end,
					function(s)
						s.Professions.Done["gather:x"] = 1
					end,
					function(s)
						s.Extras.MasteryChoice.Fireball = 3
					end,
					function(s)
						s.Identity.Secondary = false
					end,
					function(s)
						s.Stash[1].u = "yes"
					end,
					function(s)
						table.insert(s.Stash, deepCopy(s.Stash[1])) -- duplicated UID
					end,
				}
				for index, corrupt in corruptions do
					local save = Saves.ByVersion[current]()
					corrupt(save)
					local before = deepCopy(save)
					local verdict = load(save)
					expect(`{index} {string.sub(verdict, 1, 9)}`).toBe(`{index} malformed`)
					expect(diff(before, save, "data")).toBe("")
				end
			end
		)
	end)

	---------------------------------------------------------------------------
	describe("0.47 H03 | SaveGuard requires every field from its first version (OB-H-154)", function()
		it("every top-level template field is required from the first fixture that has it", function()
			local problems = {}
			for key in Data.Template do
				if key ~= "DataVersion" then
					local first = nil
					for version, make in Saves.ByVersion do
						if make()[key] ~= nil then
							first = version
							break
						end
					end
					local required = SaveGuard.REQUIRED_SINCE[key]
					if first == nil or required ~= first then
						table.insert(
							problems,
							`{key}: required since {tostring(required)}, first saved in v{tostring(first)}`
						)
					end
				end
			end
			table.sort(problems)
			expect(table.concat(problems, "\n")).toBe("")
		end)
		it(
			"a damaged v21+ save missing Spellbook / Conduct / Settings / Recovery / Social is refused untouched",
			function()
				for _, key in { "Spellbook", "Conduct", "Settings", "Recovery", "Social" } do
					local save = Saves.ByVersion[current]()
					save[key] = nil
					local before = deepCopy(save)
					local verdict = SaveGuard.check(save, Data.Template)
					expect(`{key} {verdict}`).toBe(`{key} malformed`)
					expect(diff(before, save, "data")).toBe("")
				end
				-- an older save that never had them is still accepted and gains them
				local v20 = Saves.ByVersion[20]()
				expect(SaveGuard.check(v20, Data.Template)).toBe("ok")
			end
		)
	end)

	---------------------------------------------------------------------------
	-- One owner per 0.47 save field (CLAUDE.md rule 1). Static: every write to
	-- the field (direct assignment, table.insert / remove / clear, or a write
	-- through a local alias of it) in src/server and src/shared must be in its
	-- owner, a pure util only its owner calls, the migration, or a documented
	-- exception.
	---------------------------------------------------------------------------
	describe("0.47 H03 | one owner per 0.47 save field (OB-H-151)", function()
		local MIGRATION = "src/server/Util/SaveMigrations.luau"
		local OWNERS = {
			{
				field = "Starter",
				save = "Spellbook.Starter (v28)",
				writers = { "src/server/Services/Common/SpellbookService.luau", MIGRATION },
			},
			{
				field = "Study",
				save = "Study (v28)",
				writers = { "src/server/Services/Common/SchoolStudyService.luau", MIGRATION },
			},
			{
				field = "Professions",
				save = "Professions (v30)",
				writers = {
					"src/server/Services/Common/ProfessionService.luau",
					MIGRATION,
					-- founder F01: the Ascension reset is one atomic receipt claim that resets
					-- ordinary goods of several owners (crops in progress reset, xp kept)
					"src/server/Util/Ascension.luau",
				},
			},
			{
				field = "MasteryChoice",
				save = "Extras.MasteryChoice (v31)",
				writers = { "src/server/Services/Common/ProgressExtrasService.luau", MIGRATION },
			},
			{
				field = "Secondary",
				save = "Identity.Secondary (v32)",
				writers = { "src/server/Services/Common/IdentityService.luau", MIGRATION },
			},
			{
				field = "u",
				save = "item.u (v29)",
				writers = {
					"src/server/Services/Common/InventoryService.luau",
					"src/server/Util/ItemLedger.luau", -- InventoryService's pure item transactions
					MIGRATION,
				},
			},
		}

		-- Lines of `path` that write `field` (directly or through an alias).
		local function writesOf(path: string, field: string): { string }
			local out = {}
			local lines = codeLines(fs.readFile(path))
			local aliases: { string } = {}
			local token = `%.{field}%f[^%w_]`
			for number, raw in lines do
				-- string literals are not code ("Ui.Professions.Intro")
				local line = string.gsub(string.gsub(raw, '"[^"]*"', '""'), "`[^`]*`", "``")
				local at = string.find(line, token)
				while at do
					local before = string.sub(line, 1, at - 1)
					-- a module's own table (AmbientRoster.Professions) is not the save
					local base = string.match(before, "([%w_]+)$") or ""
					local chained = string.match(before, "[%.%]]%s*[%w_]*$") ~= nil
					local moduleField = not chained and string.match(base, "^%u") ~= nil
					local after = string.sub(line, at + #field + 1)
					local assigned = string.match(after, '^[%w_%.%[%]"]*%s*=[^=]') ~= nil
					local beforeHasAssign = string.match(before, "[^=~<>]=[^=]") ~= nil
						or string.match(before, "^=[^=]") ~= nil
					if assigned and not beforeHasAssign and not moduleField then
						table.insert(out, `{path}:{number}: {line}`)
					end
					local alias = string.match(line, "^%s*local%s+([%w_]+)%s*=.-%." .. field .. "%s*$")
					if alias and field ~= "u" then
						table.insert(aliases, alias)
					end
					at = string.find(line, token, at + 1)
				end
				local mutated = string.match(line, "table%.%a+%(([^,%)]*)")
				if mutated and string.find(mutated, token) then
					table.insert(out, `{path}:{number}: {line}`)
				end
			end
			for _, alias in aliases do
				for number, line in lines do
					if
						string.match(line, `^%s*{alias}[%.%[][%w_%.%[%]\"]*%s*=[^=]`)
						or string.match(line, `table%.%a+%(%s*{alias}[%s,%.%[]`)
					then
						table.insert(out, `{path}:{number}: {line} (via {alias})`)
					end
				end
			end
			return out
		end

		local files = luauFiles("src/server", {})
		for _, path in luauFiles("src/shared", {}) do
			table.insert(files, path)
		end

		for _, owner in OWNERS do
			it(`{owner.save} is written only by {owner.writers[1]}`, function()
				local allowed = {}
				for _, writer in owner.writers do
					allowed[writer] = true
				end
				local foreign = {}
				local ownerWrites = 0
				for _, path in files do
					if not string.find(path, "/Packages/", 1, true) then
						local writes = writesOf(path, owner.field)
						if allowed[path] then
							if path == owner.writers[1] then
								ownerWrites += #writes
							end
						else
							for _, write in writes do
								table.insert(foreign, write)
							end
						end
					end
				end
				expect(table.concat(foreign, "\n")).toBe("")
				-- the scan really finds the owner's own writes
				expect(ownerWrites).toBeAtLeast(1)
			end)
		end

		it("the owner of each 0.47 field is the one named in Config/Data", function()
			local source = fs.readFile("src/shared/Config/Data.luau")
			for _, pair in
				{
					{ "owner: SchoolStudyService (v28", "Study" },
					{ "owner: ProfessionService (v30", "Professions" },
					{ "owner: SpellbookService (v21", "Spellbook" },
				}
			do
				expect(`{pair[2]} {string.find(source, pair[1], 1, true) ~= nil}`).toBe(`{pair[2]} true`)
			end
			expect(string.find(source, "v31 (0.47 G02)", 1, true) ~= nil).toBe(true) -- Extras (ProgressExtrasService)
			expect(string.find(source, "v32 (0.47 G-dual)", 1, true) ~= nil).toBe(true) -- Identity (IdentityService)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 H03 | receipts: retries, restart, reload mid-grant (OB-H-155)", function()
		local Collections = Runtime.require(Shared .. "Config/Collections047")
		local CollectionRules = Runtime.require(Shared .. "Util/CollectionRules")
		local Endgame = Runtime.require(Shared .. "Config/Endgame047")
		local Deep = Runtime.require(Shared .. "Config/DeepExpeditions")
		local Restoration = Runtime.require(Shared .. "Config/Restoration047")
		local RestorationRules = Runtime.require(Shared .. "Util/RestorationRules")
		local Sinks = Runtime.require(Shared .. "Config/MaterialSinks047")
		local ServiceDeskRules = Runtime.require(ServerUtil .. "ServiceDeskRules")
		local Trails = Runtime.require("ServerScriptService/Server/Config/TreasureTrails")
		local TreasureHunt = Runtime.require(ServerUtil .. "TreasureHunt")
		local GUID = "{8f14e45f-ceea-467a-9a36-dedd4bea2543}"
		local RUN = "8f14e45f-ceea-467a-9a36-dedd4bea2543"

		it("every config-derived 0.47 receipt key is a valid ledger key", function()
			local keys: { string } = {}
			for _, collection in Collections.Collections do
				for _, milestone in collection.milestones do
					table.insert(keys, CollectionRules.milestoneReceipt(collection.id, milestone.pct))
				end
			end
			for _, achievement in Collections.Achievements do
				table.insert(keys, CollectionRules.achievementReceipt(achievement.id))
			end
			for _, journey in Collections.Journeys do
				table.insert(keys, CollectionRules.journeyReceipt(journey.id))
			end
			for _, ladder in Endgame.Ladders do
				table.insert(keys, ladder.receipt)
			end
			for _, route in Deep.Routes do
				for _, stage in route.stages do
					table.insert(keys, `deep:{RUN}:{stage.receipt}`)
				end
			end
			for _, profile in Restoration.List do
				for _, grade in { "D", "W", "F" } do
					table.insert(keys, RestorationRules.receiptKey(profile, { uid = RUN, id = "x", c = grade }))
				end
			end
			for _, sink in Sinks.List do
				table.insert(keys, ServiceDeskRules.receiptKey(sink.id, 1790000000))
			end
			for _, trail in Trails.Trails do
				table.insert(keys, TreasureHunt.trailReceipt(trail.id))
			end
			expect(#keys).toBeAtLeast(300)
			local bad = {}
			local seen = {}
			for _, key in keys do
				if not ReceiptLedger.validKey(key) then
					table.insert(bad, key)
				end
				if seen[key] then
					table.insert(bad, `duplicate {key}`)
				end
				seen[key] = true
			end
			expect(table.concat(bad, "\n")).toBe("")
			-- a GUID with braces (HttpService default) would not be a valid key part
			expect(ReceiptLedger.validKey(`deep:{GUID}:x`)).toBe(false)
		end)

		it("every GUID in src is generated without braces (a braced GUID is not a valid receipt key part)", function()
			local braced = {}
			local calls = 0
			for _, path in luauFiles("src", {}) do
				for number, line in codeLines(fs.readFile(path)) do
					for args in string.gmatch(line, "GenerateGUID%(([^%)]*)%)") do
						calls += 1
						if args ~= "false" then
							table.insert(braced, `{path}:{number}`)
						end
					end
				end
			end
			expect(table.concat(braced, ", ")).toBe("")
			expect(calls).toBeAtLeast(20)
		end)

		local function receiptWorld(save: any)
			local state = { data = save }
			local env = Services.engine(Runtime)
			local player = Services.player(4702, nil)
			local registry = {
				DataService = {
					GetData = function()
						return state.data
					end,
				},
			}
			local service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReceiptService", env, {})
			service:Init(registry)
			return service, player, state
		end

		local CLAIMS = {
			{ key = "ladder:GDE.Ladder.H.1", kind = "Ladder" },
			{ key = "coll:GDE.Collection.H.Relics:25", kind = "Collection" },
			{ key = `deep:{RUN}:GDE.DeepRoute.H.1.1`, kind = "DeepExpedition" },
			{ key = `GDE.Restore.H.D01.receipt:{RUN}:D`, kind = "Restoration" },
			{ key = "sink:GDE.Sink.H.1:20720", kind = "MaterialSink" },
			{ key = "garden:public:1790200000", kind = "Garden" },
			{ key = "Study:Fireball", kind = "Study" },
			{ key = "SchoolStarter", kind = "Spellbook" },
			{ key = "trail:GDE.Trail.H.1", kind = "Trail" },
			{ key = "legend:GDE.Journey.1", kind = "Collection" },
		}

		for _, claim in CLAIMS do
			it(`{claim.kind} {claim.key}: twice, failed, and reloaded mid-grant -> granted exactly once`, function()
				local function grant(d: any)
					d.Gold += 100
					d.Professions.Xp.Herbalism = (d.Professions.Xp.Herbalism or 0) + 5
				end
				-- claimed twice
				local save = Saves.ByVersion[current]()
				local service, player, state = receiptWorld(save)
				local startGold = save.Gold
				expect(service:Claim(player, claim.key, claim.kind, grant)).toBe("committed")
				expect(service:Claim(player, claim.key, claim.kind, grant)).toBe("duplicate")
				expect(save.Gold).toBe(startGold + 100)

				-- a grant that fails half-way rolls back completely; the retry grants once
				local failing = Saves.ByVersion[current]()
				local service2, player2 = receiptWorld(failing)
				local before = deepCopy(failing)
				local outcome = service2:Claim(player2, claim.key, claim.kind, function(d: any)
					d.Gold += 100
					table.insert(d.Stash, { uid = "uid-half", id = "Val_HexBag", tier = 1 })
					error("server died mid-grant")
				end)
				expect(outcome).toBe("rejected")
				expect(diff(before, failing, "data")).toBe("")
				expect(service2:Claim(player2, claim.key, claim.kind, grant)).toBe("committed")
				expect(failing.Gold).toBe(before.Gold + 100)

				-- reload mid-grant: the last saved copy is from before the claim
				-- (crash before the autosave): the claim runs once on the reload;
				-- a reload of the committed save refuses it as a duplicate
				local saved = deepCopy(Saves.ByVersion[current]())
				state.data = deepCopy(saved)
				expect(service:Claim(player, claim.key, claim.kind, grant)).toBe("committed")
				local committed = deepCopy(state.data)
				expect(committed.Gold).toBe(saved.Gold + 100)
				state.data = deepCopy(committed)
				expect(service:Claim(player, claim.key, claim.kind, grant)).toBe("duplicate")
				expect(diff(committed, state.data, "data")).toBe("")
			end)
		end
	end)

	---------------------------------------------------------------------------
	describe("0.47 H04 | release gates hold (OB-H-156)", function()
		local GATED = { "Voice", "VoiceChannels", "Monetization", "Market" }

		it("Release (flag defaults) keeps every 0.47 flag off", function()
			local on = {}
			local count = 0
			for name, flag in Features.Flags do
				if string.sub(flag.since, 1, 4) == "0.47" then
					count += 1
					if flag.default ~= false then
						table.insert(on, name)
					end
				end
			end
			table.sort(on)
			expect(table.concat(on, ", ")).toBe("")
			expect(count).toBeAtLeast(20)
		end)

		it(
			"the external gates (A24 / B1 / B2 / voice) are off in Release; only Market is in the Studio profile",
			function()
				for _, name in GATED do
					expect(`{name} {Features.Flags[name].default}`).toBe(`{name} false`)
				end
				expect(Features.Profiles.Gameplay.Voice).toBe(false)
				expect(Features.Profiles.Gameplay.VoiceChannels).toBe(false)
				expect(Features.Profiles.Gameplay.Monetization).toBe(false)
				expect(Features.ProfileReasons.Gameplay.Monetization ~= nil).toBe(true)
				-- Market runs on mock profiles in the Studio Gameplay profile (0.45 / 0.46
				-- accepted); outside Studio it follows Release (test below)
				expect(Features.Profiles.Gameplay.Market).toBe(true)
				-- only Config/Features names profiles; there is no other profile
				local names = {}
				for profileName in Features.Profiles do
					table.insert(names, profileName)
				end
				expect(table.concat(names, ",")).toBe("Gameplay")
			end
		)

		local function flagsWith(isStudio: boolean, attributes: { [string]: any }): any
			local env = Services.engine(Runtime, {
				RunService = {
					IsStudio = function()
						return isStudio
					end,
					IsServer = function()
						return true
					end,
					IsClient = function()
						return false
					end,
				},
			})
			env.workspace = {
				GetAttribute = function(_, name: string)
					return attributes[name]
				end,
			}
			return Services.load(Runtime, "ReplicatedStorage/Shared/Util/FeatureFlags", env, {})
		end

		it("outside Studio the Gameplay profile and Feature_ overrides change nothing", function()
			local attributes: { [string]: any } = { FeatureProfile = "Gameplay" }
			for name in Features.Flags do
				attributes[`Feature_{name}`] = true
			end
			local live = flagsWith(false, attributes)
			for name, flag in Features.Flags do
				expect(`{name} {live.isEnabled(name)}`).toBe(`{name} {flag.default}`)
			end
			-- the same attributes do apply in Studio (the test can see a difference)
			local studio = flagsWith(true, { FeatureProfile = "Gameplay" })
			expect(studio.isEnabled("Market")).toBe(true)
			expect(studio.isEnabled("Monetization")).toBe(false)
			expect(studio.isEnabled("Voice")).toBe(false)
		end)

		it("nothing in src forces a flag (FeatureFlags._set is test-only)", function()
			local found = {}
			for _, path in luauFiles("src", {}) do
				if path ~= "src/shared/Util/FeatureFlags.luau" then
					local source = fs.readFile(path)
					if
						string.find(source, "FeatureFlags._set", 1, true)
						or string.find(source, "Flags%[[^%]]+%]%s*=[^=]")
					then
						table.insert(found, path)
					end
				end
			end
			expect(table.concat(found, ", ")).toBe("")
		end)

		it("no real purchase path exists: no receipt callback, prompt or MarketplaceService anywhere in src", function()
			local forbidden = {
				"ProcessReceipt",
				"MarketplaceService",
				"PromptProductPurchase",
				"PromptGamePassPurchase",
				"PromptPurchase",
				"PromptPremiumPurchase",
				"PromptBundlePurchase",
				"PromptSubscriptionPurchase",
				"PromptRobloxPurchase",
				"PerformPurchase",
				"SignalPromptProductPurchaseFinished",
			}
			local found = {}
			for _, path in luauFiles("src", {}) do
				if not string.find(path, "/Packages/", 1, true) then
					local source = fs.readFile(path)
					for _, word in forbidden do
						if string.find(source, word, 1, true) then
							table.insert(found, `{path}: {word}`)
						end
					end
				end
			end
			expect(table.concat(found, "\n")).toBe("")
		end)
	end)

	---------------------------------------------------------------------------
	-- Studio-only hooks (OB-H-157): every Debug* BindableEvent / BindableFunction,
	-- every Debug* attribute read and the mock purchase remote are created /
	-- read only under RunService:IsStudio() (an enclosing `if` whose condition
	-- calls IsStudio(), or a local alias assigned from it).
	---------------------------------------------------------------------------
	describe("0.47 H04 | Studio-only hooks exist only in Studio (OB-H-157)", function()
		-- Is line `index` of `lines` guarded by IsStudio()? Walks out through the
		-- enclosing blocks by indentation.
		local function guarded(lines: { string }, index: number, aliases: { string }, window: number): boolean
			local function isGuard(text: string): boolean
				if string.find(text, "IsStudio()", 1, true) then
					return true
				end
				for _, alias in aliases do
					if string.match(text, `%f[%w_]{alias}%f[^%w_]`) then
						return true
					end
				end
				return false
			end
			for offset = 0, window do
				local near = lines[index + offset]
				if near and isGuard(near) then
					return true
				end
			end
			local indent = #(string.match(lines[index], "^\t*") :: string)
			for at = index - 1, 1, -1 do
				local line = lines[at]
				if string.match(line, "%S") then
					local depth = #(string.match(line, "^\t*") :: string)
					if depth < indent then
						indent = depth
						if
							(string.match(line, "^%s*if ") or string.match(line, "^%s*elseif "))
							and isGuard(line)
							and not string.find(line, "not ", 1, true)
						then
							return true
						end
						if depth == 0 then
							return false
						end
					end
				end
			end
			return false
		end

		local function aliasesOf(lines: { string }): { string }
			local out = {}
			for _, line in lines do
				local name = string.match(line, "^%s*local%s+([%w_]+)%s*=%s*[^=]*IsStudio%(%)")
				if name then
					table.insert(out, name)
				end
				-- DataService: usingMock is only ever set true inside an IsStudio block
				local flagged = string.match(line, "^%s*([%w_]+)%s*=%s*true%s*$")
				if flagged == "usingMock" then
					table.insert(out, flagged)
				end
			end
			return out
		end

		it("every Debug* hook and Studio attribute is behind RunService:IsStudio()", function()
			local unguarded = {}
			local hooks = 0
			for _, path in luauFiles("src", {}) do
				if not string.find(path, "/Packages/", 1, true) then
					local lines = codeLines(fs.readFile(path))
					local aliases = aliasesOf(lines)
					for index, line in lines do
						local hook = string.match(line, '%.Name%s*=%s*"(Debug[%w_]+)"')
						local attribute = string.match(line, ':GetAttribute%("(Debug[%w_]+)"%)')
							or string.match(line, ':GetAttribute%("(Studio[%w_]+)"%)')
						local mock = string.find(line, 'Net.get("RequestMockPurchase").OnServerEvent', 1, true)
						if hook or attribute or mock then
							hooks += 1
							-- an attribute read may be guarded on the next lines that use it
							local window = if attribute then 2 else 0
							if not guarded(lines, index, aliases, window) then
								table.insert(unguarded, `{path}:{index}: {line}`)
							end
						end
					end
				end
			end
			expect(table.concat(unguarded, "\n")).toBe("")
			expect(hooks).toBeAtLeast(20)
		end)

		it("DataService's mock store (and its Studio starting gold / level) is Studio-only", function()
			local lines = codeLines(fs.readFile("src/server/Services/Common/DataService.luau"))
			local sets = 0
			for index, line in lines do
				if string.match(line, "^%s*usingMock%s*=%s*true") then
					sets += 1
					expect(guarded(lines, index, {}, 0)).toBe(true)
				end
			end
			expect(sets).toBeAtLeast(1)
		end)

		it("the scan catches an unguarded hook (self-check)", function()
			local lines = codeLines(table.concat({
				"function X:Start()",
				'\tlocal hook = Instance.new("BindableEvent")',
				'\thook.Name = "DebugEvil"',
				"\tif RunService:IsStudio() then",
				'\t\tlocal ok = Instance.new("BindableEvent")',
				'\t\tok.Name = "DebugFine"',
				"\tend",
				"end",
			}, "\n"))
			expect(guarded(lines, 3, {}, 0)).toBe(false)
			expect(guarded(lines, 6, {}, 0)).toBe(true)
		end)
	end)
end
