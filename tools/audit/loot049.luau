--!strict
-- 0.49 F4 loot audit: what the Hollowmere containers actually give in the
-- Studio "Gameplay" profile (every Config/Features.Profiles.Gameplay flag on),
-- rolled with the REAL Util/LootRoll + Config/LootTables + item values.
-- Seeded: the same numbers every run. Prophecy (+1 roll on one building type
-- a day), Lucky Clover, Mimics and the 0.47 special-relic overlay are left out.
--   rojo sourcemap default.project.json -o sourcemap.json
--   lune run tools/audit/loot049 [samples] [out.md] [--release]
-- Prints markdown tables; with an out path also writes them there
-- (docs/audits/0.49/LOOT_AUDIT.md keeps the committed before/after record).
-- Every container is rolled as a PLACED container (LootService) at its
-- building's risk (LootTables.Capacity049.SiteRisk). --release turns the
-- 0.49 capacity flag off (= the Release / pre-0.49 tables).
local fs = require("@lune/fs")
local process = require("@lune/process")
local Runtime = require("../../tests/lib/Runtime")
Runtime.init("sourcemap.json")

local SAMPLES = tonumber(process.args[1]) or 20000
local OUT = process.args[2]
local RELEASE = table.find(process.args, "--release") ~= nil
if OUT == "--release" then
	OUT = nil
end

local Features = Runtime.require("ReplicatedStorage/Shared/Config/Features")
local FeatureFlags = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")
local LootTables = Runtime.require("ReplicatedStorage/Shared/Config/LootTables")
for name, on in Features.Profiles.Gameplay do
	FeatureFlags._set(name, on)
end
if RELEASE then
	FeatureFlags._set(LootTables.Capacity049.Flag, false)
end
local LootRoll = Runtime.require("ServerScriptService/Server/Util/LootRoll")
local MapBuildings = Runtime.require("ReplicatedStorage/Shared/Config/MapBuildings")
local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
local Rarity = Runtime.require("ReplicatedStorage/Shared/Config/Rarity")
local ItemRules = Runtime.require("ReplicatedStorage/Shared/Util/ItemRules")
local Layout = Runtime.require("ReplicatedStorage/Shared/Config/Layouts/Hollowmere")

type Stats = {
	samples: number,
	counts: { [number]: number }, -- item count -> samples
	gold: { number }, -- total sell value per sample
	rarity: { [string]: number }, -- valuables + extras by rarity
	items: number,
}

local function percentile(sorted: { number }, p: number): number
	if #sorted == 0 then
		return 0
	end
	return sorted[math.clamp(math.floor(p * #sorted + 0.5), 1, #sorted)]
end

local function roll(containerType: string, site: string?, seed: number): Stats
	local rng = Runtime.Random.new(seed)
	local stats: Stats = { samples = SAMPLES, counts = {}, gold = {}, rarity = {}, items = 0 }
	for _ = 1, SAMPLES do
		local ids = LootRoll.roll(containerType, rng, 0, 0, nil, 1, nil, { site = site })
		stats.counts[#ids] = (stats.counts[#ids] or 0) + 1
		local gold = 0
		for _, id in ids do
			local template = Items[id]
			local condition = if template and template.kind == "Valuable" then LootRoll.rollCondition(rng, 0) else nil
			gold += ItemRules.sellPrice({ id = id, c = condition }) or 0
			local rarity = ItemRules.rarityOf({ id = id })
			stats.rarity[rarity] = (stats.rarity[rarity] or 0) + 1
			stats.items += 1
		end
		table.insert(stats.gold, gold)
	end
	table.sort(stats.gold)
	return stats
end

local function mean(list: { number }): number
	local sum = 0
	for _, v in list do
		sum += v
	end
	return if #list > 0 then sum / #list else 0
end

local function pct(n: number, d: number): string
	return string.format("%d%%", math.floor(n / math.max(d, 1) * 100 + 0.5))
end

-- Every layout container (buildings + fixture caches), keyed "<type>" or
-- "<type>@<risk>" (the same type pays more at a guarded / secured site)
local placed: { [string]: number } = {}
local buildings: { { name: string, type: string, risk: string, list: { string } } } = {}
local total = 0
local function keyOf(containerType: string, site: string?): string
	return if site then `{containerType}@{site}` else containerType
end
for _, b in Layout.buildings do
	local list = {}
	local site = if RELEASE then nil else LootRoll.siteRisk(b.type)
	for _, c in b.containers do
		local key = keyOf(c.type, site)
		placed[key] = (placed[key] or 0) + 1
		table.insert(list, key)
		total += 1
	end
	local guards = MapBuildings[b.type] and MapBuildings[b.type].guards
	local risk = LootRoll.siteRisk(b.type) or "-"
	if guards then
		risk ..= ` ({guards.count}x {guards.type})`
	end
	table.insert(buildings, { name = b.name, type = b.type, risk = risk, list = list })
end
for _, f in Layout.fixtures or {} do
	if f.cache then
		placed[f.cache.type] = (placed[f.cache.type] or 0) + 1
		total += 1
	end
end

local types: { string } = {}
for t in placed do
	table.insert(types, t)
end
table.sort(types)

local results: { [string]: Stats } = {}
for index, key in types do
	local parts = string.split(key, "@")
	results[key] = roll(parts[1], parts[2], 4900 + index)
end

local out: { string } = {}
local function line(s: string)
	table.insert(out, s)
end

line(
	`Hollowmere layout: {total} containers, {#buildings} buildings; {SAMPLES} seeded rolls per type; {if RELEASE
		then "capacity flag OFF (Release / pre-0.49)"
		else "Gameplay profile"}; region tier 1.`
)
line("")
line("### Per container type")
line("")
line(
	"| Type | Placed | Rolls | Items 0 / 1 / 2 / 3 / 4 / 5+ | Empty or 1 | Mean items | Mean gold | p50 / p90 gold | Rarity mix C/U/R/E/L+ |"
)
line("|---|---|---|---|---|---|---|---|---|")
for _, t in types do
	local s = results[t]
	local class = if RELEASE then nil else LootRoll.capacityOf(string.split(t, "@")[1])
	local c = class or LootTables.Containers[string.split(t, "@")[1]]
	local five = 0
	for n, k in s.counts do
		if n >= 5 then
			five += k
		end
	end
	local dist = string.format(
		"%s / %s / %s / %s / %s / %s",
		pct(s.counts[0] or 0, s.samples),
		pct(s.counts[1] or 0, s.samples),
		pct(s.counts[2] or 0, s.samples),
		pct(s.counts[3] or 0, s.samples),
		pct(s.counts[4] or 0, s.samples),
		pct(five, s.samples)
	)
	local legendaryUp = 0
	for _, r in { "Legendary", "Mythical", "Divine" } do
		legendaryUp += s.rarity[r] or 0
	end
	local mix = string.format(
		"%s/%s/%s/%s/%s",
		pct(s.rarity.Common or 0, s.items),
		pct(s.rarity.Uncommon or 0, s.items),
		pct(s.rarity.Rare or 0, s.items),
		pct(s.rarity.Epic or 0, s.items),
		pct(legendaryUp, s.items)
	)
	local rolls = if c.minRolls and c.minRolls ~= c.rolls then `{c.minRolls}-{c.rolls}` else tostring(c.rolls)
	line(
		string.format(
			"| %s | %d | %s | %s | %s | %.2f | %.0f | %d / %d | %s |",
			t,
			placed[t],
			rolls,
			dist,
			pct((s.counts[0] or 0) + (s.counts[1] or 0), s.samples),
			s.items / s.samples,
			mean(s.gold),
			percentile(s.gold, 0.5),
			percentile(s.gold, 0.9),
			mix
		)
	)
end
local _ = Rarity

line("")
line("### Per building (expected gold = sum of its containers' mean gold)")
line("")
line("| Building | Type | Risk (guards) | Containers | Expected items | Expected gold |")
line("|---|---|---|---|---|---|")
local byGold = table.clone(buildings)
local expected: { [string]: number } = {}
local expectedItems: { [string]: number } = {}
for _, b in buildings do
	local gold, items = 0, 0
	for _, t in b.list do
		gold += mean(results[t].gold)
		items += results[t].items / results[t].samples
	end
	expected[b.name] = gold
	expectedItems[b.name] = items
end
table.sort(byGold, function(a, b)
	return expected[a.name] > expected[b.name]
end)
local mapGold = 0
for _, b in byGold do
	mapGold += expected[b.name]
	if #b.list > 0 then
		line(
			string.format(
				"| %s | %s | %s | %d | %.1f | %.0f |",
				b.name,
				b.type,
				b.risk,
				#b.list,
				expectedItems[b.name],
				expected[b.name]
			)
		)
	end
end
line("")
line(string.format("Whole map, one full clear (buildings): %.0f gold expected.", mapGold))

local text = table.concat(out, "\n")
print(text)
if OUT then
	fs.writeFile(OUT, text .. "\n")
end
