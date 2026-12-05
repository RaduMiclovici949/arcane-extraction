--!strict
-- 0.48 ED-0.48-01 (OB-H-168): the Grimoire counts only live content. An
-- entry whose every acquisition source is gated off under the current flags
-- is neither listed nor counted; chapter % and the 25/50/75/100 milestones
-- use the live denominator (GrimoireRules.progress / due). Pure and shared:
-- the server decides with the real flags, the client draws the same numbers
-- with the flag values the server put in GrimoireSnapshot (`liveFlags`).
--
-- A correctness fix, NOT behind Discovery048: it applies in both profiles.
-- Under the Gameplay profile every flag named here is on, so every entry is
-- live and the 0.47 denominators are unchanged (tests/Discovery048 pins it).
-- Under Release (every flag at its default) only the 0.46 Hollowmere game is
-- live, so 0.47 catalogue entries, the gated regions and their secrets, the
-- Feats (Achievements), Spell Mastery (ProgressExtras) and the world events
-- (LivingWorld) leave the denominators.
--
-- Need = { all = flags that must all be on, any = at least one of these on }
-- (nil = always live). Rules by entry key:
--   item (bare id)  spell tome / scroll: its spell's flag (Shared/Util/ReleaseGates);
--                   an item of a generated 0.47 part / 0.47 furniture: any of
--                   the flags that run that part's sources (PART_FLAGS);
--                   a regional catalogue valuable of S / M / A: its region flag
--   Enemy:<x>       Bestiary journal subject: Enemies047 (bosses: Bosses047 or
--                   Encounters) + its district's region flag; a 0.47 Guards type:
--                   Enemies047 + region; wildlife: Enemies047 + Exploration047
--                   + region; constables T2..T4: their region; night variants:
--                   LivingWorld
--   Place:<id>      a region: its flag; a secret: its region flag (+ Exploration047
--                   for the 0.47 exploration secrets)
--   Quest:<id>      0.46 quests: live; a Path oath quest (research entry): any of
--                   Recipes047 / Quests047
--   Lore:<id>       Recipes047 (the 0.47 F knowledge projects)
--   Feat:<id>       Achievements (AchievementService is the only writer)
--   Spell:<id>      ProgressExtras (mastery XP owner) + the spell's own flag
--   Event:<id>      LivingWorld (WorldService runs events only with it)
-- [DEFAULT] (0.48 autonomous design): the per-part flag sets. They are exact
-- for both shipped profiles (all off / all on). For a hand-picked Studio mix
-- they err towards counting (any one source flag on counts the entry);
-- per-source precision is an open seam (docs/audits/0.48/DISCOVERY.md).

local Config = script.Parent.Parent.Config
local Items = require(Config.Items)
local Spells = require(Config.Spells)
local Regions = require(Config.Regions)
local Secrets = require(Config.Secrets)
local Quests = require(Config.Quests)
local Furniture = require(Config.Furniture)
local Bestiary047 = require(Config.Bestiary047)
local Enemies047 = require(Config.Enemies047)
local Wildlife047 = require(Config.Wildlife047)
local Exploration047 = require(Config.Exploration047)
local Night = require(Config.Night)
local ReleaseGates = require(script.Parent.ReleaseGates)

export type Need = { all: { string }?, any: { string }? }
export type IsOn = (flag: string) -> boolean

local GrimoireLive = {}

-- Which flags run the sources of each generated 0.47 item part.
local PART_FLAGS: { [string]: { string } } = {
	Catalog047 = {
		"Exploration047", -- district-site sockets roll the district pools
		"Enemies047", -- 0.47 enemy kills roll their district pool
		"Bosses047",
		"WorldEvents047",
		"Caravans047",
		"EconomyVendors",
		"Gathering047",
		"FieldKit047",
		"Quests047",
		"TreasureTrails",
		"Recipes047",
		"GearProgression",
		"Unidentified047",
		"DeepExpeditions",
	},
	Runestones = { "GearProgression" },
	Quests047 = { "Quests047" },
	Bosses047 = { "Bosses047" },
	Special047 = {
		"SpecialLoot047",
		"Bosses047",
		"WorldEvents047",
		"Exploration047",
		"TreasureTrails",
		"RareProvenance",
		"Endgame047",
		"Collections047",
	},
	Crafted047F = { "Recipes047" },
	Furniture047 = { "Housing047", "Exploration047", "Enemies047", "WorldEvents047", "Recipes047" },
}
GrimoireLive.PartFlags = PART_FLAGS

local regionFlag: { [string]: string? } = {}
for _, region in Regions.List do
	regionFlag[region.id] = region.flag
end

-- "H.D09" / "GDE.Site.S.D01.2" -> "H" / "S" (nil when no region letter is found)
local function regionOfDistrict(district: string?): string?
	if type(district) ~= "string" then
		return nil
	end
	local id = string.match(district, "^(%u)%.") or string.match(district, "%.(%u)%.D%d")
	return if id and Regions.ById[id] then id else nil
end

local function withRegion(region: string?, all: { string }): { string }
	local flag = region and regionFlag[region]
	if flag and not table.find(all, flag) then
		table.insert(all, flag)
	end
	return all
end

local partOf: { [string]: string } = {}
for _, part in { "Catalog047", "Runestones", "Quests047", "Bosses047", "Special047", "Crafted047F" } do
	for _, template in require((Config.Items :: any)[part]) :: { any } do
		partOf[template.id] = part
	end
end
for _, template in Furniture.Items047 do
	partOf[template.id] = "Furniture047"
end

local REGIONAL_TIER: { [number]: string } = { [2] = "S", [3] = "M", [4] = "A" }

local function itemNeed(id: string): Need?
	local template = Items[id]
	if not template then
		return nil
	end
	local spellFlag = ReleaseGates.itemFlag(id)
	if spellFlag then
		return { all = { spellFlag } }
	end
	local part = partOf[id]
	if part then
		return { any = PART_FLAGS[part] }
	end
	-- regional catalogue valuables (content/0.4.2 items "<R>.I<n>")
	local region = string.match(id, "^(%u)%.I%d+$")
	if region and REGIONAL_TIER[template.tier] == region then
		local flag = regionFlag[region]
		return if flag then { all = { flag } } else nil
	end
	return nil
end

local bestiaryByKey: { [string]: any } = {}
for _, entry in Bestiary047.List do
	bestiaryByKey[entry.key] = entry
end
local enemy047: { [string]: any } = {}
for _, enemy in Enemies047.List do
	enemy047[enemy.id] = enemy
end
local wildlife: { [string]: any } = {}
for _, creature in Wildlife047.List do
	wildlife[creature.id] = creature
end
local nightVariant: { [string]: boolean } = {}
for _, variant in Night.Variants :: { [string]: string } do
	nightVariant[variant] = true
end
local CONSTABLE_REGION: { [string]: string } = { ConstableT2 = "S", ConstableT3 = "M", ConstableT4 = "A" }

local function enemyNeed(subject: string): Need?
	local entry = bestiaryByKey[`Enemy:{subject}`]
	if entry then
		local region = regionOfDistrict(entry.district)
		if entry.kind == "boss" then
			return { all = withRegion(region, {}), any = { "Bosses047", "Encounters" } }
		end
		return { all = withRegion(region, { "Enemies047" }) }
	end
	local enemy = enemy047[subject]
	if enemy then
		return { all = withRegion(enemy.region, { "Enemies047" }) }
	end
	local creature = wildlife[subject]
	if creature then
		return { all = withRegion(creature.region, { "Enemies047", "Exploration047" }) }
	end
	local constable = CONSTABLE_REGION[subject]
	if constable then
		return { all = withRegion(constable, {}) }
	end
	if nightVariant[subject] then
		return { all = { "LivingWorld" } }
	end
	return nil
end

local exploreSecret: { [string]: boolean } = {}
for _, secret in Exploration047.Secrets do
	exploreSecret[secret.id] = true
end

local function placeNeed(id: string): Need?
	if Regions.ById[id] then
		local flag = regionFlag[id]
		return if flag then { all = { flag } } else nil
	end
	local secret = Secrets.ById[id]
	if secret then
		local all = withRegion(secret.region, {})
		if exploreSecret[id] then
			table.insert(all, "Exploration047")
		end
		return if #all > 0 then { all = all } else nil
	end
	return nil
end

local function normalize(need: Need?): Need?
	if not need then
		return nil
	end
	local all = need.all
	local any = need.any
	if (all == nil or #all == 0) and (any == nil or #any == 0) then
		return nil
	end
	return table.freeze({
		all = if all and #all > 0 then table.freeze(table.clone(all)) else nil,
		any = if any and #any > 0 then table.freeze(table.clone(any)) else nil,
	})
end

-- The requirement of one Grimoire entry key (nil = always live).
function GrimoireLive.need(key: string): Need?
	local prefix, rest = string.match(key, "^(%a+):(.+)$")
	if not prefix then
		return normalize(itemNeed(key))
	end
	local id = rest :: string
	if prefix == "Enemy" then
		return normalize(enemyNeed(id))
	elseif prefix == "Place" then
		return normalize(placeNeed(id))
	elseif prefix == "Quest" then
		return if Quests.ById[id] then nil else normalize({ any = { "Recipes047", "Quests047" } })
	elseif prefix == "Lore" then
		return normalize({ all = { ReleaseGates.RecipeFlag } })
	elseif prefix == "Feat" then
		return normalize({ all = { "Achievements" } })
	elseif prefix == "Spell" then
		local all = { "ProgressExtras" }
		local spell = Spells[id]
		if spell and spell.flag then
			table.insert(all, spell.flag)
		end
		return normalize({ all = all })
	elseif prefix == "Event" then
		return normalize({ all = { "LivingWorld" } })
	end
	return nil
end

function GrimoireLive.satisfied(need: Need?, isOn: IsOn): boolean
	if not need then
		return true
	end
	for _, flag in (need.all or {}) :: { string } do
		if not isOn(flag) then
			return false
		end
	end
	local any = need.any
	if any then
		for _, flag in any do
			if isOn(flag) then
				return true
			end
		end
		return false
	end
	return true
end

-- Every flag the rules can name (the snapshot sends these values, so the
-- client never reads a flag at startup).
function GrimoireLive.flags(): { string }
	local seen: { [string]: boolean } = {}
	local out: { string } = {}
	local function add(flag: string)
		if not seen[flag] then
			seen[flag] = true
			table.insert(out, flag)
		end
	end
	for _, list in PART_FLAGS do
		for _, flag in list do
			add(flag)
		end
	end
	for _, region in Regions.List do
		if region.flag then
			add(region.flag)
		end
	end
	for _, spell in Spells do
		if spell.flag then
			add(spell.flag)
		end
	end
	for _, flag in
		{ "Enemies047", "Bosses047", "Encounters", "Exploration047", "LivingWorld", "Recipes047", "Quests047" }
	do
		add(flag)
	end
	for _, flag in { "Achievements", "ProgressExtras", ReleaseGates.RecipeFlag } do
		add(flag)
	end
	table.sort(out)
	return out
end

-- A memoizing flag reader: each flag is read once per evaluation pass.
function GrimoireLive.reader(isOn: IsOn): IsOn
	local cache: { [string]: boolean } = {}
	return function(flag: string): boolean
		local value = cache[flag]
		if value == nil then
			value = isOn(flag)
			cache[flag] = value
		end
		return value :: boolean
	end
end

-- Per-key requirements, computed once (the chapter lists never change at runtime).
local needs: { [string]: Need } = {}
local always: { [string]: boolean } = {}
function GrimoireLive.live(key: string, isOn: IsOn): boolean
	if always[key] then
		return true
	end
	local cached = needs[key]
	if cached == nil then
		local need = GrimoireLive.need(key)
		if not need then
			always[key] = true
			return true
		end
		needs[key] = need
		cached = need
	end
	return GrimoireLive.satisfied(cached, isOn)
end

-- A flag reader over a { [flag] = boolean } table (the snapshot's liveFlags).
function GrimoireLive.fromTable(values: { [string]: any }?): IsOn
	return function(flag: string): boolean
		return type(values) == "table" and values[flag] == true
	end
end

return table.freeze(GrimoireLive)
