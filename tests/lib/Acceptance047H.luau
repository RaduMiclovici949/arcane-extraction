--!strict
-- 0.47 H05 acceptance crosswalk (bible Data/SP_and_Crafting_Acceptance_Tests,
-- 484 records): the runtime side of every record. Shared by
-- tools/audit/h047_acceptance.luau (the dump tools/audit/h047_acceptance.py
-- builds the crosswalk from) and tests/Acceptance047H.spec.luau (which
-- recomputes every row's facts and checks them against
-- tests/fixtures/Acceptance047H.json on every run).
--
-- facts(row) -> a FLAT table (string keys; string | number | boolean values,
-- lists joined with ","), so a JSON round trip is lossless. It answers "does
-- the record's runtime target exist, and what is it?" from the real config:
--   journey     SP04.<School>.T<n>: the tier's bible spells, their school /
--               tier, the no-premium route of each, the region of the tier
--   spell       SP04.Spell.<id>: the definition, its tome, its numbers
--   research    SP.Research.Test.<id>: Catalogue047F research facts (`cat.*`)
--               + the public study quote, replacement price and tome loot
--   inscription SP.Craft.FirstKnown.<id>: Catalogue047F recipe facts + fees
--   recipe      CRAFT.Use.<id>: Catalogue047F recipe facts + the output's use
--   questCraft  CRAFT.Quest.<binding>: Catalogue047F quest craft facts
--   hazard      CRAFT.Hazard.<id>: Catalogue047E hazard facts
--   station     SP.Station.Test.<id>: Catalogue047F public station facts
--               (FA-0.47-11: removed, the facts prove no substitute exists)
-- The catalogue libraries are reused, never re-implemented, so the H
-- crosswalk and the E / F catalogue audits can't disagree about a record.

local CatalogueE = require("./Catalogue047E")
local CatalogueF = require("./Catalogue047F")

local Acceptance = {}

local SHARED = "ReplicatedStorage/Shared/"
local SERVER = "ServerScriptService/Server/"

local ctx: any = nil

local function load(Runtime: any): any
	if ctx then
		return ctx
	end
	local c: any = {}
	c.Spells = Runtime.require(SHARED .. "Config/Spells")
	c.Items = Runtime.require(SHARED .. "Config/Items")
	c.Statuses = Runtime.require(SHARED .. "Config/Statuses")
	c.Shops = Runtime.require(SHARED .. "Config/Shops")
	c.Research = Runtime.require(SHARED .. "Config/Research")
	c.Regions = Runtime.require(SHARED .. "Config/Regions")
	c.Mastery = Runtime.require(SHARED .. "Config/Mastery047")
	c.Exploration = Runtime.require(SHARED .. "Config/Exploration047")
	c.SchoolStudyConfig = Runtime.require(SHARED .. "Config/SchoolStudy")
	c.SchoolStudy = Runtime.require(SHARED .. "Util/SchoolStudy")
	c.ItemRules = Runtime.require(SHARED .. "Util/ItemRules")
	c.Spellbook = Runtime.require(SERVER .. "Util/Spellbook")
	c.CombatRules = Runtime.require(SERVER .. "Util/CombatRules")
	c.LootRoll = Runtime.require(SERVER .. "Util/LootRoll")
	c.sold = {}
	for _, list in { c.Shops.Tavern, c.Shops.Home } :: { any } do
		for _, offer in list do
			c.sold[offer.templateId] = true
		end
	end
	c.tomeLoot = {}
	for _, pool in { "Tome", "ResearchTome" } do
		for _, templateId in c.LootRoll.poolCandidates(pool, 1, 4) do
			c.tomeLoot[templateId] = pool
		end
	end
	ctx = c
	return c
end

local function fmt(v: number): string
	if v == math.floor(v) and math.abs(v) < 1e15 then
		return string.format("%d", v)
	end
	return string.format("%.6g", v)
end

-- every number in a spell definition (nested tables too), in the statuses it
-- applies or consumes (Config/Statuses: a mark's bonus lives there), its real
-- wind-up (server Util/CombatRules.windUp) and the spacing of its timed pattern
-- strikes (`at` differences), sorted, unique. The bible states these derived
-- values ("0.75s-spaced waves", "after 0.6s windup"), so they are facts too.
local function numbers(c: any, def: any): string
	local seen: { [string]: number } = {}
	local function walk(t: any, depth: number)
		if depth > 6 then
			return
		end
		for _, v in t do
			if type(v) == "number" then
				seen[fmt(v)] = v
			elseif type(v) == "table" then
				walk(v, depth + 1)
			end
		end
	end
	walk(def, 0)
	local related: { string } = {}
	for _, s in def.statuses or {} do
		table.insert(related, s.id)
	end
	if def.consumeMark and def.consumeMark.status then
		table.insert(related, def.consumeMark.status)
	end
	for _, statusId in related do
		local status = c.Statuses[statusId]
		if type(status) == "table" then
			walk(status, 0)
		end
	end
	local windUp = c.CombatRules.windUp(def)
	if windUp > 0 then
		seen[fmt(windUp)] = windUp
	end
	local last: number? = nil
	for _, strike in def.pattern or {} do
		if type(strike.at) == "number" then
			if last and strike.at > last then
				local gap = math.floor((strike.at - last) * 1000 + 0.5) / 1000
				seen[fmt(gap)] = gap
			end
			last = strike.at
		end
	end
	local list = {}
	for text, v in seen do
		table.insert(list, { text = text, v = v })
	end
	table.sort(list, function(a, b)
		return a.v < b.v
	end)
	local out = {}
	for _, e in list do
		table.insert(out, e.text)
	end
	return table.concat(out, ",")
end

-- the no-premium route of an ordinary spell (nil = none)
local function route(c: any, id: string): string?
	local spell = c.Spells[id]
	if not spell then
		return nil
	end
	local tome = `Spell_{id}`
	if spell.source == "Buy" then
		return if c.sold[tome] then "Buy" else nil
	elseif spell.source == "Research" then
		local def = c.Research.ById[id]
		if not def or def.unlocksItem ~= tome then
			return nil
		end
		local public = spell.tier <= c.SchoolStudyConfig.PublicMaxTier
		return if public then "Research:public+home" else "Research:home"
	elseif spell.source == "Loot" then
		return if c.tomeLoot[tome] then "Loot" else nil
	end
	return nil -- Issued: never an ordinary route
end

-- applies or consumes a caster mark (Config/Statuses `mark`)
local function marks(c: any, spell: any): boolean
	if spell.consumeMark then
		return true
	end
	for _, s in spell.statuses or {} do
		local status = c.Statuses[s.id]
		if type(status) == "table" and status.mark then
			return true
		end
	end
	return false
end

local function mastery(c: any, id: string): boolean
	return c.Mastery.BySpell[id] ~= nil
end

local H: { [string]: (any, any, any) -> { [string]: any } } = {}

H.journey = function(_Runtime, c, row)
	local school = row.bind.school
	local tier = row.bind.tier
	local bad, routes, missing, damaging = {}, {}, {}, 0
	for _, id in row.bind.spells do
		local spell = c.Spells[id]
		if not spell or spell.element ~= school or spell.tier ~= tier then
			table.insert(bad, id)
		else
			local r = route(c, id)
			if r then
				table.insert(routes, `{id}:{r}`)
			else
				table.insert(missing, id)
			end
			if (spell.damage or 0) > 0 or spell.pattern ~= nil or spell.touchDps ~= nil then
				damaging += 1
			end
		end
	end
	local region = c.Regions.List[tier]
	local schoolDef = c.SchoolStudy.school(school)
	return {
		present = schoolDef ~= nil and #bad == 0,
		school = school,
		starter = if schoolDef then schoolDef.starter else "",
		tier = tier,
		mismatched = table.concat(bad, ","),
		routes = table.concat(routes, ","),
		noRoute = table.concat(missing, ","),
		damaging = damaging,
		region = if region then region.id else "",
		lessonLevel = c.SchoolStudy.lessonLevel(tier),
		proofTier = c.SchoolStudy.proofTier(tier),
		site = row.bind.site or "",
		siteBuilt = row.bind.site ~= nil and c.Exploration.SiteById[row.bind.site] ~= nil,
	}
end

H.spell = function(_Runtime, c, row)
	local id = row.bind.spell
	local spell = c.Spells[id]
	if not spell then
		return { present = false }
	end
	local tome = c.Items[`Spell_{id}`]
	return {
		present = true,
		element = spell.element,
		tier = spell.tier,
		kind = spell.kind,
		source = spell.source,
		mode = spell.mode or "",
		tome = tome ~= nil,
		route = route(c, id) or "",
		mastery = mastery(c, id),
		pattern = spell.pattern ~= nil,
		major = spell.major == true,
		mark = marks(c, spell),
		numbers = numbers(c, spell),
	}
end

H.research = function(Runtime, c, row)
	local id = row.bind.spell
	local out = {}
	for k, v in CatalogueF.facts(Runtime, row.bind.cat) do
		out[`cat.{k}`] = v
	end
	local spell = c.Spells[id]
	local quote = c.SchoolStudy.quote(id)
	out.spellTier = if spell then spell.tier else ""
	out.quoteGold = if quote then quote.gold else ""
	out.quoteSeconds = if quote then quote.seconds else ""
	out.public = spell ~= nil and spell.tier <= c.SchoolStudyConfig.PublicMaxTier
	out.replacement = if spell then c.Spellbook.ReplacementPrice[spell.tier] else ""
	out.tomeLoot = c.tomeLoot[`Spell_{id}`] or ""
	out.tome = c.Items[`Spell_{id}`] ~= nil
	return out
end

local function withRecipe(Runtime: any, c: any, row: any): { [string]: any }
	local out = {}
	for k, v in CatalogueF.facts(Runtime, row.bind.cat) do
		out[`cat.{k}`] = v
	end
	local output = out["cat.output"]
	local template = if type(output) == "string" then c.Items[output] else nil
	local use = ""
	if template then
		use = template.kind
		local effect = template.consumable and template.consumable.effect
		if effect then
			use ..= `:{effect}`
		elseif template.siteTool then
			use ..= ":SiteTool"
		elseif template.appraises then
			use ..= ":Lens"
		end
	end
	out.use = use
	local sell = if template then c.ItemRules.sellPrice({ uid = "h", id = output, tier = template.tier }) else nil
	out.sell = sell or 0
	return out
end

H.inscription = withRecipe
H.recipe = withRecipe

H.questCraft = function(Runtime, _c, row)
	local out = {}
	for k, v in CatalogueF.facts(Runtime, row.bind.cat) do
		out[`cat.{k}`] = v
	end
	return out
end

H.station = H.questCraft

H.hazard = function(Runtime, _c, row)
	local out = {}
	for k, v in CatalogueE.facts(Runtime, row.bind.cat) do
		out[`cat.{k}`] = v
	end
	return out
end

-- ===== API =====

function Acceptance.facts(Runtime: any, row: any): { [string]: any }
	local c = load(Runtime)
	local fn = assert(H[row.family], `Acceptance047H: unknown family {row.family}`)
	return fn(Runtime, c, row)
end

-- the numbers of a spell definition (the spec re-checks the SP04 clause with it)
function Acceptance.numbers(Runtime: any, spellId: string): string
	local c = load(Runtime)
	local spell = c.Spells[spellId]
	return if spell then numbers(c, spell) else ""
end

Acceptance.canon = CatalogueF.canon

return Acceptance
