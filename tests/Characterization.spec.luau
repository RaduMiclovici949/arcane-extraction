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
local Fake = require("./lib/FakeModules")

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
	{ "Settlements" },
	{ "Receipts" }, -- v9 (0.3 WP1)
	{ "Identity", "Identity.Lineage", "Identity.Path", "Identity.PathChosen", "Identity.PathXP" }, -- v10 (0.3 WP2)
	{
		"Expedition",
		"Expedition.Completed",
		"Expedition.LastMapId",
		"Expedition.LastSettledAt",
		"Sigils",
		"Sigils.Armed",
		"Sigils.Credits",
		"Sigils.Items",
		"Sigils.RunId",
	}, -- v11 (0.3 WP3)
	{
		"Contracts",
		"Contracts.Active",
		"Contracts.Boards",
		"Contracts.Next",
		"Ascension",
		"Ascension.AscendedAt",
		"Ascension.Lineage",
		"Ascension.Proofs",
		"Ascension.Rank",
	}, -- v12 (0.3 WP7)
	{ "Onboarding", "Onboarding.Done", "Onboarding.Skipped" }, -- v13 (0.3 WP8)
	{
		"Entitlements",
		"Entitlements.Balances",
		"Entitlements.History",
		"Entitlements.Owned",
		"Entitlements.Pending",
		"Entitlements.Subscriptions",
	}, -- v14 (0.3 WP9)
	{
		"Storage",
		"Storage.Eternal",
		"Storage.Pouch",
		"Storage.PouchBefore",
		"Storage.Presets",
		"Storage.Quick",
	}, -- v15 (0.3 completion)
	{ "Progress", "Progress.Achievements", "Progress.Atlas" }, -- v16 (0.3 completion)
	{ "Trades", "Trades.Applied", "Trades.Escrow", "Trades.Open" }, -- v17 (0.3 completion)
	{
		"Extras",
		"Extras.History",
		"Extras.Login",
		"Extras.Login.Cycle",
		"Extras.Login.LastDay",
		"Extras.Mastery",
		"Extras.Reputation",
		"Extras.Reputation.Criminal",
		"Extras.Reputation.Merchant",
		"Extras.Reputation.Watch",
		"Extras.Rested",
		"Extras.Rested.LastSeen",
		"Extras.Rested.Pool",
		"Property",
		"Property.Chests",
		"Property.Id",
		"Property.MigratedFrom",
		"Property.Neighborhood",
		"Property.Visits",
	}, -- v18 (0.3 completion)
	{}, -- v19: quest history alias, no new fields
	{ "Law", "Law.BountyPairs", "SettledRuns" }, -- v20 (0.45 security, v19 before integration)
	{ "Spellbook", "Spellbook.Learned" }, -- v21 (0.46 A10 spell knowledge)
	{ "Conduct", "Conduct.Confirmed" }, -- v22 (0.46 first-crime confirmation)
	{
		"Extras.Records",
		"Extras.Records.BestValue",
		"Extras.Records.MostItems",
		"Extras.Records.Totals",
		"Extras.Records.Totals.Arrested",
		"Extras.Records.Totals.Died",
		"Extras.Records.Totals.Extracted",
		"Extras.Records.Totals.Gold",
		"Extras.Records.Totals.Runs",
		"Identity.Archive",
		"Identity.Paths",
		"Identity.Tickets",
		"Law.WatchXP",
		"Recovery",
		"Recovery.Inbox",
		"Settings",
		"Settings.Prefs",
		"Social",
		"Social.Recent",
	}, -- v23 (0.46 WP16 records, settings, recovery inbox, social, identity archive, Watch XP)
	{
		"Sigils.Bought",
		"Social.Privacy",
		"Social.Privacy.Duels",
		"Social.Privacy.Emotes",
		"Social.Privacy.Inspect",
		"Social.Privacy.Invites",
		"Social.Privacy.Trades",
		"Trades.Gifts",
		"Trades.Gifts.Count",
		"Trades.Gifts.Day",
		"Trades.Orders",
		"Trades.Searches",
	}, -- v24 (0.46 WP16 gold Sigils, buy orders, gifts, saved searches, privacy)
	{
		"Stats.Kills",
		"Stats.Bosses",
		"Stats.Burglaries",
		"Stats.TreasureMaps",
		"Stats.Crafts",
		"Stats.Trades",
		"Stats.GoldEarned",
		"Stats.CleanExtractions",
		"Stats.CloseCalls",
		"Extras.Reputation.Veiled",
		"Extras.Reputation.Exchange",
	}, -- v25 (0.46 WP16 achievement counters, Veiled/Exchange reputation, wearable titles)
	{
		"Businesses",
		"Businesses.LastCollected",
		"Businesses.Owned",
		"Crafting",
		"Crafting.Jobs",
		"Crafting.Tracked",
		"Estate",
		"Estate.Community",
		"Estate.Community.Count",
		"Estate.Community.Day",
		"Estate.Recommended",
		"Estate.Recommends",
		"Estate.Showcase",
		"House.Decor",
		"House.Theme",
		"House.Theme.Exterior",
		"House.Theme.Interior",
		"Research.Queue",
	}, -- v26 (0.46 WP11 housing: themes, decor, research queue, timed crafting, businesses, estate)
	{
		"Cosmetics.CastEffect",
		"Cosmetics.ExtractEffect",
		"Cosmetics.ImpactEffect",
		"Cosmetics.WandSkin",
	}, -- v27 (0.46 M12.9 cosmetic slots)
	{
		"Spellbook.Starter",
		"Study",
		"Study.Active",
		"Study.Proven",
	}, -- v28 (0.47A school starter + public study)
	{}, -- v29 (0.47 E OB-E-22: item instances may carry u; no template change)
	{
		"Professions",
		"Professions.Daily",
		"Professions.Day",
		"Professions.Done",
		"Professions.Garden",
		"Professions.Restored",
		"Professions.Xp",
	}, -- v30 (0.47 F professions)
	{ "Extras.MasteryChoice" }, -- v31 (0.47 G02 spell mastery choices)
	{ "Identity.Secondary" }, -- v32 (0.47 G-dual dual-identity secondary)
	{ "Expedition.Recent" }, -- v33 (0.47 H OB-G-46 recent run outcomes)
	{
		"Settings.Layout",
		"Experience",
		"Experience.Discovery",
		"Experience.DiscoveryMode",
		"Experience.Favorites",
		"Experience.Guide",
		"Experience.Guide.Dismissed",
		"Experience.Guide.Interests",
		"Experience.Guide.Mode",
		"Experience.Guide.Pins",
		"Experience.Guide.Primary",
		"Experience.Guide.Session",
		"Experience.Return",
		"Experience.Return.LastSeen",
		"Experience.Return.RecapAt",
	}, -- v34 (0.48 WP00 touch layout + player-experience block)
	{ "Identity.Creation" }, -- v35 (0.48 founder amendment: Entry048 creation stage)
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
	Receipts = true,
	-- v30 (0.47 F professions): id -> value maps
	["Professions.Xp"] = true,
	["Professions.Daily"] = true,
	["Professions.Done"] = true,
	["Professions.Garden"] = true,
	["Professions.Restored"] = true,
	["Sigils.Items"] = true,
	["Contracts.Boards"] = true,
	["Contracts.Active"] = true,
	["Ascension.Proofs"] = true,
	["Onboarding.Done"] = true,
	["Entitlements.Owned"] = true,
	["Entitlements.Balances"] = true,
	["Entitlements.Subscriptions"] = true,
	["Storage.Presets"] = true,
	["Progress.Achievements"] = true,
	["Progress.Atlas"] = true,
	["Trades.Applied"] = true,
	["Trades.Open"] = true,
	["Extras.Mastery"] = true,
	["Extras.MasteryChoice"] = true, -- v31: spellId -> choice id
	["Law.BountyPairs"] = true,
	["Spellbook.Learned"] = true,
	["Conduct.Confirmed"] = true,
	["Businesses.Owned"] = true,
	["Crafting.Jobs"] = true,
	["Estate.Recommended"] = true,
	["Sigils.Bought"] = true,
	["Trades.Orders"] = true,
	["Trades.Searches"] = true,
	["Settings.Prefs"] = true,
	["Recovery.Inbox"] = true,
	["Social.Recent"] = true,
	["Identity.Paths"] = true,
	["Identity.Archive"] = true,
	-- v34 (0.48 WP00): id -> value maps
	["Settings.Layout"] = true,
	["Experience.Discovery"] = true,
	["Experience.Favorites"] = true,
	["Experience.Guide.Dismissed"] = true,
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

	-- DataService.loadPlayer (0.25 WP4): SaveGuard.check, normalizeVersion,
	-- SaveMigrations.run, then profile:Reconcile(). (0.2 reconciled first.)
	local SaveGuard = Runtime.require("ServerScriptService/Server/Util/SaveGuard")
	local function loadLikeProduction(save: any): any
		assert(SaveGuard.check(save, Data.Template) == "ok", "fixture refused")
		SaveGuard.normalizeVersion(save)
		SaveMigrations.run(save)
		reconcile(save, Data.Template)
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

	describe("Characterization | migrating every historical save (as loaded in production)", function()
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
				-- Intended (0.3 WP3, v11): the Personal Vault grows to 50 slots.
				-- It may only grow, never shrink.
				for i = #lost, 1, -1 do
					if string.sub(lost[i], 1, 11) == "StashSlots " then
						expect(migrated.StashSlots).toBeAtLeast(original.StashSlots)
						table.remove(lost, i)
					end
				end
				-- Intended (0.46 FB.25, v26): the Alchemy Lab leaves the building list and
				-- becomes the Potion Distillery business at the same tier, for free.
				for i = #lost, 1, -1 do
					if string.sub(lost[i], 1, 16) == "House.Buildings." then
						expect(migrated.Businesses.Owned.PotionDistillery ~= nil).toBe(true)
						table.remove(lost, i)
					end
				end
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

	-- The WP1 "Characterization (KNOWN DEFECT -> WP4) | unsupported save versions"
	-- tests were replaced by Regression tests in Persistence.spec.luau.

	describe("Characterization | Loader lifecycle (0.2)", function()
		it("every Init runs before any Start; one shared registry across folders", function()
			local env = Fake.loader(Runtime)
			local registry = env.Loader.run({
				Fake.folder("Common", { A = Fake.service(env.log, "A"), B = Fake.service(env.log, "B") }),
				nil,
				Fake.folder("Map", { C = Fake.service(env.log, "C") }),
			}, { startTimeout = 1 })
			expect(registry.A ~= nil and registry.C ~= nil).toBeTruthy()
			local lastInit, firstStart = 0, math.huge
			for index, line in env.log do
				if string.sub(line, 1, 4) == "init" then
					lastInit = index
				elseif string.sub(line, 1, 5) == "start" then
					firstStart = math.min(firstStart, index)
				end
			end
			expect(Fake.count(env.log, "init")).toBe(3)
			expect(Fake.count(env.log, "start")).toBe(3)
			expect(lastInit < firstStart).toBeTruthy()
		end)
		it("a duplicate module name across folders is an error", function()
			local env = Fake.loader(Runtime)
			local ok = pcall(env.Loader.run, { Fake.folder("Common", { A = {} }), Fake.folder("Map", { A = {} }) })
			expect(ok).toBe(false)
		end)
	end)
	-- The WP1 "Characterization (KNOWN DEFECT -> WP2) | Loader keeps going after
	-- failures" tests were replaced by Regression tests in Lifecycle.spec.luau.
end
