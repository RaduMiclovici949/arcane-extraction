--!strict
-- 0.48 final corrections: what a lineage gives and how it compares with
-- another, for the pending-claim preview (choose which archived lineage a
-- new one replaces) and the guaranteed-purchase list. Lineage benefits only:
-- the Path is the same whichever lineage is active, so it is left out of
-- the comparison. Readable stat names (Shared/Util/StatNames), never keys.

local Lineages = require(script.Parent.Parent.Config.Lineages)
local IdentityStats = require(script.Parent.IdentityStats)
local StatNames = require(script.Parent.StatNames)
local Text = require(script.Parent.Text)

local IdentityPreview = {}

local function pct(value: number): string
	local n = math.floor(math.abs(value) * 1000 + 0.5) / 10
	return if value < 0 then `-{n}%` else `+{n}%`
end

-- { [stat] = value } of a lineage's own benefits.
function IdentityPreview.benefits(lineageId: string?): { [string]: number }
	local out: { [string]: number } = {}
	if type(lineageId) ~= "string" or not Lineages.ById[lineageId] then
		return out
	end
	for _, modifier in IdentityStats.modifiers(lineageId, nil, 1) do
		out[modifier.stat] = (out[modifier.stat] or 0) + modifier.value
	end
	return out
end

local function sortedStats(map: { [string]: number }): { string }
	local keys = {}
	for stat in map do
		table.insert(keys, stat)
	end
	table.sort(keys, function(a, b)
		return StatNames.label(a) < StatNames.label(b)
	end)
	return keys
end

-- "Fire damage +5%, Burn resistance +4%" (or "no bonuses").
function IdentityPreview.describe(lineageId: string?): string
	local map = IdentityPreview.benefits(lineageId)
	local parts = {}
	for _, stat in sortedStats(map) do
		table.insert(parts, `{StatNames.label(stat)} {pct(map[stat])}`)
	end
	return if #parts > 0 then table.concat(parts, ", ") else Text.get("Ui.IdentityPreview.None")
end

-- What changes going from `fromId` to `toId`: "+2% Fire damage, -3% Maximum
-- mana" (or "the same bonuses").
function IdentityPreview.compare(toId: string?, fromId: string?): string
	local a, b = IdentityPreview.benefits(fromId), IdentityPreview.benefits(toId)
	local union: { [string]: number } = {}
	for stat in a do
		union[stat] = 0
	end
	for stat in b do
		union[stat] = 0
	end
	local parts = {}
	for _, stat in sortedStats(union) do
		local delta = (b[stat] or 0) - (a[stat] or 0)
		if math.abs(delta) > 1e-9 then
			table.insert(parts, `{pct(delta)} {StatNames.label(stat)}`)
		end
	end
	return if #parts > 0 then table.concat(parts, ", ") else Text.get("Ui.IdentityPreview.Same")
end

-- "Emberkin · Uncommon · Fire family"
function IdentityPreview.title(lineageId: string?): string
	local lineage = if type(lineageId) == "string" then Lineages.ById[lineageId] else nil
	if not lineage then
		return Text.get("Ui.IdentityPreview.Unknown")
	end
	return Text.format(
		"Ui.IdentityPreview.Title",
		{ name = lineage.displayName, rarity = lineage.rarity, family = lineage.family }
	)
end

return IdentityPreview
