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
} :: { [string]: number })

export type Verdict = "ok" | "future" | "malformed"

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
	-- Item corruption (duplicate UIDs, items without uid / id) refuses the save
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
