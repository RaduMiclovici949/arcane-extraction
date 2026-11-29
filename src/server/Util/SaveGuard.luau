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

local SaveGuard = {}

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
	local gold = data.Gold
	if gold ~= nil and (gold ~= gold or gold < 0 or gold == math.huge) then
		return "malformed", `bad Gold {tostring(gold)}`
	end
	return "ok", ""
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
