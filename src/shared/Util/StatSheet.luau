--!strict
-- 0.46 WP16 IP.3: one stat snapshot shared by server and client views.
-- The server builds it from GearService's combined stats (never the client);
-- both sides format it with this module, so labels and numbers agree.

local GearStats = require(script.Parent.Parent.Config.GearStats)

export type Row = { key: string, value: any, text: string }
export type Sheet = {
	health: number,
	maxHealth: number,
	mana: number,
	maxMana: number,
	plates: number,
	maxPlates: number,
	gearScore: number,
	wandMultiplier: number,
	rows: { Row },
}

local StatSheet = {}

local function defaultOf(rule: string): any
	if rule == "Mult" then
		return 1
	elseif rule == "Flag" then
		return false
	end
	return 0
end

-- Human text for one stat value (percent change for Mult, +x for Add).
function StatSheet.format(rule: string, value: any): string
	if rule == "Flag" then
		return if value then "yes" else "no"
	elseif rule == "Mult" then
		local pct = math.floor(((value :: number) - 1) * 100 + 0.5)
		return if pct >= 0 then `+{pct}%` else `{pct}%`
	end
	local n = value :: number
	if math.abs(n) < 1 and n ~= 0 then
		return `+{math.floor(n * 100 + 0.5)}%`
	end
	return if n >= 0 then `+{n}` else tostring(n)
end

-- Only stats that differ from their default, sorted by key (stable output).
function StatSheet.rows(stats: { [string]: any }): { Row }
	local rows: { Row } = {}
	for key, rule in GearStats.Rules do
		local value = stats[key]
		if value ~= nil and value ~= defaultOf(rule) then
			table.insert(rows, { key = key, value = value, text = StatSheet.format(rule, value) })
		end
	end
	table.sort(rows, function(a, b)
		return a.key < b.key
	end)
	return rows
end

return StatSheet
