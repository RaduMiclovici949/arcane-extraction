--!strict
-- Decides whether a loaded save may be used by this server (0.25 WP4).
-- Pure (unit-tested). DataService calls it before touching the save.
--
--   "ok"        use it (migrate, then Reconcile)
--   "future"    written by a NEWER server version: refuse, never downgrade it
--   "malformed" a field has the wrong type / an impossible value: refuse
--
-- A refused save is never changed: DataService ends the session without
-- having modified the data and kicks the player with a clear message.

local ItemLedger = require(script.Parent.ItemLedger)

local SaveGuard = {}

-- The DataVersion in which each top-level field first existed (0.25
-- corrective H03). A save at version v must already have every field from
-- versions <= v; a missing one means the profile was damaged, and is refused
-- instead of being silently refilled with empty template data.
SaveGuard.REQUIRED_SINCE = table.freeze({
	Gold = 1,
	Stash = 1,
	StashSlots = 1,
	Equipped = 1,
	NewPlayerItemsGiven = 1,
	ClaimTimes = 1,
	Packed = 1,
	OwnedBrooms = 1,
	House = 1,
	Research = 1,
	Stats = 1,
	Unlocks = 3,
	Cosmetics = 3,
	Materials = 4,
	Trophies = 5,
	Level = 6,
	XP = 6,
	Grimoire = 6,
	Quests = 7,
	Settlements = 8,
	Receipts = 9,
	Identity = 10,
	Expedition = 11,
	Sigils = 11,
	Contracts = 12,
	Ascension = 12,
	Onboarding = 13,
	Entitlements = 14,
	Storage = 15,
	Progress = 16,
	Trades = 17,
	Extras = 18,
	Property = 18,
	SettledRuns = 20,
	Law = 20,
	-- 0.47 H03 (OB-H-154): the v21-v23 fields were missing here, so a damaged
	-- v21+ save without them (Recovery.Inbox holds items) was refilled with
	-- empty template data instead of being refused.
	Spellbook = 21,
	Conduct = 22,
	Settings = 23,
	Recovery = 23,
	Social = 23,
	Crafting = 26,
	Businesses = 26,
	Estate = 26,
	Study = 28,
	Professions = 30,
	Experience = 34, -- 0.48 WP00
} :: { [string]: number })

export type Verdict = "ok" | "future" | "malformed"

---------------------------------------------------------------------------
-- Nested shape (0.45 AE-SEC-002). Services index nested records directly
-- (RaidService reads Settlements[i].Done, ReceiptService reads Receipts[k].At,
-- ...), so a damaged nested value must refuse the save BEFORE any service
-- sees it, exactly like a damaged top-level field (quarantined, untouched).
-- Rules are version-agnostic minima: a field may be missing (an old save,
-- filled by migrations / Reconcile) but a present one must have its shape.
---------------------------------------------------------------------------

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function isArray(t: any): boolean
	if type(t) ~= "table" then
		return false
	end
	local n = #t
	for key in t do
		if type(key) ~= "number" or key < 1 or key > n or key % 1 ~= 0 then
			return false
		end
	end
	return true
end

-- Template sub-tables whose values are player data of a different type than
-- the template default (an equipped slot holds an item table or false).
local LOOSE: { [string]: { [string]: boolean } } = {
	["Equipped.Armor"] = { boolean = true, table = true },
	["Equipped.Bag"] = { boolean = true, table = true },
	["Equipped.Wand"] = { boolean = true, table = true },
	["Equipped.Trinket"] = { boolean = true, table = true },
}

-- Every declared (string-keyed, non-empty) template table is walked: a
-- present value must have the template's type. Arrays and empty template
-- tables hold player data and are checked by RECORDS below instead.
local function templateProblems(data: any, template: any, prefix: string, out: { string })
	for key, expected in template do
		if type(key) ~= "string" or key == "DataVersion" then
			continue
		end
		local path = if prefix == "" then key else `{prefix}.{key}`
		local actual = data[key]
		if actual == nil then
			continue
		end
		local loose = LOOSE[path]
		if loose then
			if not loose[type(actual)] or actual == true then
				table.insert(out, `{path} is {type(actual)}`)
			end
			continue
		end
		if type(actual) ~= type(expected) then
			table.insert(out, `{path} is {type(actual)}, expected {type(expected)}`)
		elseif type(expected) == "number" and not finite(actual) then
			table.insert(out, `{path} is not a finite number`)
		elseif type(expected) == "table" and #expected == 0 and next(expected) ~= nil then
			templateProblems(actual, expected, path, out)
		end
	end
end

type Check = (value: any) -> string?

local function arrayOf(check: Check): Check
	return function(value)
		if not isArray(value) then
			return "is not a list"
		end
		for i, entry in value do
			local problem = check(entry)
			if problem then
				return `[{i}] {problem}`
			end
		end
		return nil
	end
end

local function mapOf(check: Check): Check
	return function(value)
		if type(value) ~= "table" then
			return "is not a table"
		end
		for key, entry in value do
			if type(key) ~= "string" then
				return `has a non-string key {tostring(key)}`
			end
			local problem = check(entry)
			if problem then
				return `[{key}] {problem}`
			end
		end
		return nil
	end
end

-- fields[name] = "string" | "number" | "boolean" | "table"; a trailing "?"
-- means optional. Extra fields are allowed (newer optional data).
local function record(fields: { [string]: string }): Check
	return function(value)
		if type(value) ~= "table" then
			return "is not a record"
		end
		for name, spec in fields do
			local optional = string.sub(spec, -1) == "?"
			local kind = if optional then string.sub(spec, 1, -2) else spec
			local v = value[name]
			if v == nil then
				if not optional then
					return `missing {name}`
				end
			elseif type(v) ~= kind or (kind == "number" and not finite(v)) then
				return `{name} is {type(v)}`
			end
		end
		return nil
	end
end

local function isString(value: any): string?
	return if type(value) == "string" then nil else "is not a string"
end

local function isFinite(value: any): string?
	return if finite(value) then nil else "is not a finite number"
end

local function isTrue(value: any): string?
	return if value == true then nil else "is not true"
end

-- Nested records that services index. path = dotted path from the save root.
SaveGuard.RECORDS = table.freeze({
	{
		path = "Run",
		check = record({
			Id = "string?",
			MapId = "string?",
			StartedAt = "number?",
			CarriedGold = "number?",
			Carried = "table?",
			IsRed = "boolean?",
		}),
	},
	{
		path = "Settlements",
		check = arrayOf(record({
			Id = "string",
			Outcome = "string",
			MapId = "string?",
			Reason = "string?",
			Gold = "number?",
			Items = "table?",
			Done = "table",
			At = "number?",
			Attempts = "number?",
			Stuck = "boolean?",
			-- v33 (0.47 H OB-G-52 / OB-G-46): run evidence captured at settlement
			-- (RaidService:OnCapture; readers validate every field and fail
			-- closed), the death's cause class and its count of real losses
			Evidence = "table?",
			LossClass = "string?",
			LostReal = "number?",
		})),
	},
	-- v33 (0.47 H OB-G-46, owner ExpeditionService): bounded recent run outcomes
	{
		path = "Expedition.Recent",
		check = arrayOf(record({ R = "string", O = "string", At = "number", L = "boolean?" })),
	},
	{ path = "SettledRuns", check = arrayOf(isString) },
	{ path = "Receipts", check = mapOf(record({ Kind = "string", At = "number" })) },
	{ path = "Law.BountyPairs", check = mapOf(isFinite) },
	{ path = "Quests.Active", check = arrayOf(record({ Id = "string", Progress = "number?" })) },
	{ path = "Quests.Done", check = mapOf(isFinite) },
	{ path = "ClaimTimes", check = mapOf(isFinite) },
	{ path = "Trades.Open", check = mapOf(isTrue) },
	{ path = "Trades.Applied", check = mapOf(isTrue) },
	{ path = "Trades.Orders", check = mapOf(isTrue) }, -- v24
	{ path = "Trades.Searches", check = arrayOf(record({ Query = "string", Rarity = "string?" })) }, -- v24
	{ path = "Sigils.Bought", check = arrayOf(record({ Cover = "number", Gold = "boolean" })) }, -- v24
	{ path = "Extras.History", check = arrayOf(record({})) },
	{ path = "Extras.MasteryChoice", check = mapOf(isString) }, -- v31 (0.47 G02, owner ProgressExtrasService)
	-- v32 (0.47 G-dual, owner IdentityService): a lineage id or "" (none). A
	-- non-string refuses the save; an unknown or no longer valid id is a string
	-- and is cleared with a notice on load (IdentityService), never applied.
	{ path = "Identity.Secondary", check = isString },
	-- v35 (0.48 Entry048, owner IdentityService): the creation stage. An
	-- unknown string is read as its safe stage (Shared/Util/EntryRules.stage:
	-- a lineage means the free roll is spent), never as a new roll.
	{ path = "Identity.Creation", check = isString },
	-- v26 (0.46 WP11 housing)
	{
		path = "House.Decor",
		check = arrayOf(record({ Id = "string", Zone = "string", X = "number", Z = "number", R = "number" })),
	},
	{ path = "Research.Queue", check = arrayOf(record({ Id = "string", Seconds = "number" })) },
	{ path = "Crafting.Jobs", check = mapOf(record({ Recipe = "string", EndsAt = "number" })) },
	{ path = "Crafting.Tracked", check = arrayOf(isString) },
	{ path = "Businesses.Owned", check = mapOf(isFinite) },
	{ path = "Estate.Recommended", check = mapOf(isFinite) },
	-- FB.14; v29 (0.47 E OB-E-22): an item may carry u = true (unidentified)
	{
		path = "Recovery.Inbox",
		check = arrayOf(record({ uid = "string", id = "string", tier = "number?", u = "boolean?" })),
	},
	-- 0.46 WP16 staged tutorial (optional; owner TutorialService, no version bump)
	{
		path = "Onboarding.Tutorial",
		check = record({
			StartedAt = "number",
			Steps = "table",
			Crime = "string?",
			FirstRunAt = "number?",
			SkippedAt = "number?",
			DoneAt = "number?",
		}),
	},
	{ path = "Onboarding.Tutorial.Steps", check = mapOf(isFinite) },
	-- 0.48 WP01 (optional; owner TutorialService, no version bump): the protected
	-- prologue stage and the optional extra steps (Ward / Path)
	{
		path = "Onboarding.Tutorial.Prologue",
		check = record({ Stage = "string", StartedAt = "number", Carried = "boolean?" }),
	},
	{ path = "Onboarding.Tutorial.Extra", check = mapOf(isFinite) },
	{ path = "Study", check = record({ Proven = "number" }) }, -- v28 (Active: false or { Id, EndsAt })
	-- v30 (0.47 F professions, owner ProfessionService)
	{
		path = "Professions",
		check = record({
			Xp = "table",
			Day = "number",
			Daily = "table",
			Done = "table",
			Garden = "table",
			Restored = "table",
		}),
	},
	{ path = "Professions.Xp", check = mapOf(isFinite) },
	{ path = "Professions.Daily", check = mapOf(isFinite) },
	{ path = "Professions.Done", check = mapOf(isTrue) },
	{ path = "Professions.Garden", check = mapOf(record({ P = "string", At = "number" })) },
	{ path = "Professions.Restored", check = mapOf(isFinite) },
	-- v34 (0.48 WP00): player-experience state (docs/audits/0.48/CONTRACTS.md)
	{ path = "Settings.Layout", check = mapOf(record({ X = "number", Y = "number", S = "number?" })) },
	{ path = "Experience.Discovery", check = mapOf(isFinite) },
	{ path = "Experience.DiscoveryMode", check = isString },
	{
		path = "Experience.Guide",
		check = record({
			Pins = "table",
			Primary = "string",
			Interests = "table",
			Session = "string",
			Dismissed = "table",
			Mode = "string",
		}),
	},
	{ path = "Experience.Guide.Pins", check = arrayOf(isString) },
	{ path = "Experience.Guide.Interests", check = arrayOf(isString) },
	{ path = "Experience.Guide.Dismissed", check = mapOf(isFinite) },
	{ path = "Experience.Favorites", check = mapOf(isTrue) },
	{ path = "Experience.Return", check = record({ LastSeen = "number", RecapAt = "number", Notes = "table?" }) },
	-- 0.48 WP11 (optional, lazily created; owner ReturnService, no version
	-- bump): Config/UpdateNotes048 ids already shown to this profile
	{ path = "Experience.Return.Notes", check = mapOf(isTrue) },
	-- 0.48 WP07 (optional, lazily created; owner RecoveryService, no version
	-- bump): the last expedition recap, a projection of its settlement record
	{ path = "Experience.Recovery", check = record({ Last = "table?" }) },
	{
		path = "Experience.Recovery.Last",
		check = record({
			Id = "string",
			O = "string",
			Why = "string",
			Map = "string",
			At = "number",
			Gold = "number",
			Lost = "table",
			Back = "table",
			Kept = "table",
			More = "number",
			Free = "number",
		}),
	},
} :: { { path: string, check: Check } })

local function at(data: any, path: string): any
	local value = data
	for part in string.gmatch(path, "[^%.]+") do
		if type(value) ~= "table" then
			return nil
		end
		value = value[part]
	end
	return value
end

-- Every nested problem of a save, sorted (empty = fine). Pure.
function SaveGuard.nestedProblems(data: any, template: any): { string }
	local problems: { string } = {}
	templateProblems(data, template, "", problems)
	for _, rule in SaveGuard.RECORDS do
		local value = at(data, rule.path)
		if value ~= nil then
			local problem = rule.check(value)
			if problem then
				table.insert(problems, `{rule.path} {problem}`)
			end
		end
	end
	table.sort(problems)
	return problems
end

-- Top-level fields whose type must match the template when present (a field
-- missing from an old save is fine: migrations / Reconcile add it).
local function typeProblems(data: any, template: any): { string }
	local problems: { string } = {}
	for key, value in template do
		local actual = data[key]
		if actual ~= nil and type(actual) ~= type(value) then
			table.insert(problems, `{key} is {type(actual)}, expected {type(value)}`)
		end
	end
	table.sort(problems)
	return problems
end

-- `data` = the save as loaded, `template` = Config/Data.Template.
function SaveGuard.check(data: any, template: any): (Verdict, string)
	if type(data) ~= "table" then
		return "malformed", "save is not a table"
	end
	local version = data.DataVersion
	if version ~= nil then
		if type(version) ~= "number" or version ~= version or version % 1 ~= 0 or version < 1 then
			return "malformed", `bad DataVersion {tostring(version)}`
		end
		if version > template.DataVersion then
			return "future", `save is v{version}, this server knows up to v{template.DataVersion}`
		end
	end
	local problems = typeProblems(data, template)
	if #problems > 0 then
		return "malformed", table.concat(problems, "; ")
	end
	local savedAt = if type(version) == "number" then version else 1
	local missing: { string } = {}
	for field, since in SaveGuard.REQUIRED_SINCE do
		if since <= savedAt and data[field] == nil then
			table.insert(missing, field)
		end
	end
	if #missing > 0 then
		table.sort(missing)
		return "malformed", `missing {table.concat(missing, ", ")} (a v{savedAt} save always has them)`
	end
	local nested = SaveGuard.nestedProblems(data, template)
	if #nested > 0 then
		return "malformed", nested[1]
	end
	-- Item corruption (duplicate UIDs, items without uid / id, v29: a `u`
	-- flag that is not true, ItemLedger.audit) refuses the save
	-- BEFORE any economic operation can touch it. Retired templates are fine.
	local audit = ItemLedger.audit(data, nil)
	if #audit.duplicates > 0 or #audit.malformed > 0 then
		local first = audit.duplicates[1]
		return "malformed",
			if first
				then `duplicate item uid {first.uid} at {table.concat(first.places, ", ")}`
				else `malformed item at {audit.malformed[1].place}: {audit.malformed[1].problem}`
	end
	local gold = data.Gold
	if gold ~= nil and (gold ~= gold or gold < 0 or gold == math.huge) then
		return "malformed", `bad Gold {tostring(gold)}`
	end
	return "ok", ""
end

-- What a stored DataStore value looks like BEFORE ProfileStore touches it
-- (mirrors its load: anything else is "Invalid profile was overwritten" with
-- a fresh template, i.e. the player's data would be lost):
--   "new"     nothing stored yet
--   "ok"      a normal ProfileStore record
--   "corrupt" ProfileStore would overwrite it: refuse + quarantine instead
function SaveGuard.checkRaw(raw: any): "new" | "ok" | "corrupt"
	if raw == nil then
		return "new"
	end
	if type(raw) ~= "table" then
		return "corrupt"
	end
	if type(raw.Data) == "table" and type(raw.MetaData) == "table" and type(raw.GlobalUpdates) == "table" then
		return "ok"
	end
	if raw.Data == nil and raw.MetaData == nil and type(raw.GlobalUpdates) == "table" then
		return "ok" -- no profile yet, only queued global updates (ProfileStore keeps them)
	end
	return "corrupt"
end

-- A save that never got a DataVersion is treated as v1 (all migration steps
-- run; they only fill what's missing). Call only after check() said "ok".
function SaveGuard.normalizeVersion(data: any)
	if data.DataVersion == nil then
		data.DataVersion = 1
	end
end

-- Gold credit with the cap applied: the new balance and what was actually added.
function SaveGuard.credit(balance: number, amount: number, cap: number): (number, number)
	local newBalance = math.min(cap, balance + amount)
	return newBalance, math.max(0, newBalance - balance)
end

return SaveGuard
