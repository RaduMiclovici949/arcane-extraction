--!strict
-- 0.48 player-experience reassessment (Language lane): the readable name of
-- every kind of id a surface can show (items, spells, quests, contracts,
-- NPCs, regions, districts, products, factions). Pure; no instances.
-- Every function falls back to words made from the id ("D.Kills.5" ->
-- "Kills 5") and, when no word survives, to a plain noun
-- ("Language.Fallback.*"). The raw id never reaches the screen
-- (docs/audits/0.48/UI_ARCHITECTURE.md §1.5; tests/Language048).
-- Stats have their own helper (Shared/Util/StatNames); contract titles,
-- objectives and rewards live in Shared/Util/ContractText.

local Config = script.Parent.Parent.Config
local Text = require(script.Parent.Text)
local Items = require(Config.Items)
local Spells = require(Config.Spells)
local Quests = require(Config.Quests)
local Quests047 = require(Config.Quests047)
local Regions = require(Config.Regions)
local Factions = require(Config.Factions)
local Products = require(Config.Products)
local Contracts = require(Config.Contracts)

local DisplayNames = {}

-- Leading words that only say what kind of id it is ("Spell_Fireball",
-- "GDE.NPC.A.D01.1"); dropped from the word fallback.
local NOISE: { [string]: true } = {
	gde = true,
	npc = true,
	spell = true,
	armor = true,
	wand = true,
	trinket = true,
	bag = true,
	valuable = true,
	consumable = true,
	cosmetic = true,
	material = true,
	tool = true,
	key = true,
	unlock = true,
	runestone = true,
	broom = true,
	quest = true,
	enemy = true,
	site = true,
	item = true,
	vet = true,
}

-- True when the text looks like an implementation identifier rather than
-- words: a dotted id ("W.Kills.60"), an underscore ("Spell_Fireball"), a
-- camelCase word ("healBonus", "LineageRare") or a letter-digit code ("T1").
function DisplayNames.isIdShaped(text: string): boolean
	return string.find(text, "%w%.%w") ~= nil
		or string.find(text, "_") ~= nil
		or string.find(text, "%l%u") ~= nil
		or string.find(text, "%a%d") ~= nil
		or string.find(text, "%d%a") ~= nil
end

-- Words from an id: "W.ExtractItems.20" -> "Extract items 20",
-- "Spell_FrostBolt" -> "Frost bolt", "GDE.Quest.H.D01.3" -> "" (no word).
function DisplayNames.words(id: string): string
	local spaced = string.gsub(id, "[%._%-:/]", " ")
	spaced = string.gsub(spaced, "(%l)(%u)", "%1 %2")
	spaced = string.gsub(spaced, "(%u)(%u%l)", "%1 %2")
	spaced = string.gsub(spaced, "(%a)(%d)", "%1 %2")
	spaced = string.gsub(spaced, "(%d)(%a)", "%1 %2")
	local out: { string } = {}
	local hasWord = false
	for token in string.gmatch(spaced, "%S+") do
		local lower = string.lower(token)
		if string.find(token, "^%d+$") then
			if hasWord then
				table.insert(out, tostring(tonumber(token)))
			end
		elseif #token <= 1 or NOISE[lower] or (#token <= 3 and string.upper(token) == token) then
			continue
		else
			hasWord = true
			table.insert(out, lower)
		end
	end
	if not hasWord then
		return ""
	end
	local text = table.concat(out, " ")
	return (string.gsub(text, "^%l", string.upper))
end

local function fallback(id: string?, kind: string): string
	local words = if typeof(id) == "string" then DisplayNames.words(id) else ""
	return if words ~= "" then words else Text.get(`Language.Fallback.{kind}`)
end

-- A server-provided display string: kept when it reads as words, else made
-- into words (old saves stored ids as titles).
function DisplayNames.safe(text: string?, kind: string?): string
	if typeof(text) == "string" and text ~= "" and not DisplayNames.isIdShaped(text) then
		return text
	end
	return fallback(text, kind or "Thing")
end

-- "Fearless (when it fails you have nothing)." -> "Fearless (...)" without
-- the closing punctuation, so a wrapper sentence adds exactly one.
function DisplayNames.reason(why: string): string
	local trimmed = string.gsub(why, "[%s%.!]+$", "")
	return trimmed
end

function DisplayNames.item(templateId: string?): string
	local template = templateId and (Items :: any)[templateId]
	if template and template.displayName and template.displayName ~= "" then
		return template.displayName
	end
	return fallback(templateId, "Item")
end

function DisplayNames.spell(spellId: string?): string
	local def = spellId and (Spells :: any)[spellId]
	if def and def.displayName and def.displayName ~= "" then
		return def.displayName
	end
	return fallback(spellId, "Spell")
end

function DisplayNames.quest(questId: string?): string
	if questId then
		local legacy = Quests.ById[questId]
		if legacy then
			return legacy.displayName
		end
		local authored = (Quests047.ById :: any)[questId]
		if authored and authored.title then
			return authored.title
		end
		-- a regional chronicle story: "GDE.Quest.Region.H.2"
		local regionId, n = string.match(questId, "^GDE%.Quest%.Region%.(%u)%.(%d+)$")
		local region = regionId and Regions.ById[regionId]
		if region then
			return Text.format("Language.Chronicle", { region = region.displayName, n = tonumber(n) })
		end
	end
	return fallback(questId, "Quest")
end

-- NPC names: a giver name an authored quest records, else words.
local npcNames: { [string]: string } = {}
for _, def in Quests047.List :: { any } do
	if def.giver and def.giverName and def.giverName ~= "" then
		npcNames[def.giver] = def.giverName
	end
end

-- `name` = the name the caller already has (server roster), used when it
-- reads as words.
function DisplayNames.npc(npcId: string?, name: string?): string
	if typeof(name) == "string" and name ~= "" and not DisplayNames.isIdShaped(name) then
		return name
	end
	local known = npcId and npcNames[npcId]
	if known then
		return known
	end
	return fallback(npcId, "Npc")
end

-- A region by id ("H"), by map id ("Map1") or by display name.
function DisplayNames.region(id: string?): string
	if id then
		local region = Regions.ById[id] or Regions.ByMapId[id]
		if region then
			return region.displayName
		end
		for _, row in Regions.List do
			if row.displayName == id then
				return id
			end
		end
	end
	return fallback(id, "Region")
end

-- "H.D01" -> "Hollowmere, district 1"; a Watch sighting quarter
-- ("NorthWest") -> "north-west quarter". A name that already reads as words
-- (a district sign, a journal site name) is kept.
function DisplayNames.district(id: string?): string
	if typeof(id) ~= "string" or id == "" then
		return Text.get("Language.Fallback.District")
	end
	local regionId, number = string.match(id, "^(%u)%.D(%d+)")
	if not regionId then
		-- a district inside a longer id ("GDE.Pool.H.D02.Work")
		regionId, number = string.match(id, "%.(%u)%.D(%d+)")
	end
	if regionId and number then
		local region = Regions.ById[regionId]
		local n = tonumber(number)
		if region then
			return Text.format("Language.District", { region = region.displayName, n = n })
		end
		return Text.format("Language.DistrictPlain", { n = n })
	end
	local quarter = Text.get(`Language.Quarter.{id}`)
	if quarter ~= `Language.Quarter.{id}` then
		return quarter
	end
	if not DisplayNames.isIdShaped(id) then
		return id
	end
	return fallback(id, "District")
end

function DisplayNames.product(sku: string?): string
	if typeof(sku) == "string" then
		local key = `Language.Product.{sku}`
		local text = Text.get(key)
		if text ~= key then
			return text
		end
	end
	return fallback(sku, "Product")
end

-- True when a product has an authored name (tests).
function DisplayNames.hasProduct(sku: string): boolean
	return Products.BySku[sku] ~= nil and Text.get(`Language.Product.{sku}`) ~= `Language.Product.{sku}`
end

function DisplayNames.faction(id: string?): string
	if id then
		local faction = Factions.byId(id)
		if faction then
			return faction.displayName
		end
	end
	return fallback(id, "Faction")
end

-- A Practice Yard trial kind ("Course" / "SpellTrial", TrialService).
local TRIALS: { [string]: string } = { Course = "Ui.Trial.BroomCourse", SpellTrial = "Ui.Trial.SpellTrial" }
function DisplayNames.trial(kind: string?): string
	local key = kind and TRIALS[kind]
	return if key then Text.get(key) else fallback(kind, "Thing")
end

-- A contract template id (Config/Contracts title) or an authored contract
-- quest id (its quest title). Objectives and rewards: Shared/Util/ContractText.
function DisplayNames.contract(id: string?): string
	local template = id and Contracts.ById[id]
	if template and template.title and template.title ~= "" then
		return template.title
	end
	if id and (Quests.ById[id] or (Quests047.ById :: any)[id]) then
		return DisplayNames.quest(id)
	end
	return fallback(id, "Contract")
end

return DisplayNames
