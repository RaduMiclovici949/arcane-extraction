--!strict
-- 0.47 F research (bible F04; docs/audits/0.47/F/RESEARCH.md): what a new
-- knowledge project (Config/Research047, appended to Config/Research) needs
-- before it starts and what finishing it records. Pure and shared:
-- ResearchService decides with it, the Arcane Library and reading-room
-- windows show the same answers (sent by the server), Lune tests pin it.
--
-- Experiment (bible `experiment`: field observation, actual result required).
-- A project starts only with real proof, never with a bare click:
--   * its specimen inputs in the stash (taken when it starts, like every
--     research: Config/Research047 `valuables`);
--   * its field observation: the project's district recorded in the Atlas
--     (Progress.Atlas[district], written only by AchievementService when the
--     player uses that district's record stone in person)
--     [DEFAULT] (0.47 autonomous design);
--   * a clue study only while its secret is still unsolved
--     (ExploreRules.discovered: the one discovery predicate).
--   Tier 3-4 projects are Laboratory experiments: the home Laboratory room at
--   the research tier (PropertyRooms.laboratoryAllows), never a public
--   station (founder FA-0.47-10). Inherited (0.46) research is untouched.
--
-- Effect, settled once under the knowledge receipt "research:<id>" (kind
-- Research, ReceiptService) through the owners' APIs:
--   recipe_knowledge  the id in Research.Done is the knowledge
--                     (CraftingService reads Research.Done)
--   grimoire_entry    a Path oath: Chronicles "Quest:<id>" Discovered
--                     (completing the oath catalogues it, GrimoireRules.derive);
--                     a lore entry: Chronicles "Lore:<id>" Catalogued and the
--                     readable lore page "Lore_<id>" (UnlockService)
--   clue_index        Atlas "Place:<secret>" Discovered: its Grimoire page
--                     shows the clue; nothing is solved, claimed or granted
-- Every effect is an upgrade-only fact, so a retry never grants twice.

local Config = script.Parent.Parent.Config
local Research = require(Config.Research)
local Research047 = require(Config.Research047)
local Exploration = require(Config.Exploration047)
local ExploreRules = require(script.Parent.ExploreRules)
local PropertyRooms = require(script.Parent.PropertyRooms)
local PublicStations = require(script.Parent.PublicStations)

local ResearchKnowledge = {}

ResearchKnowledge.ReceiptKind = "Research"
ResearchKnowledge.LorePrefix = "Lore_" -- readable lore pages (UnlockService, like Config/Lore pages)

export type Effect = {
	discover: string?, -- Grimoire key to mark Discovered
	catalogue: string?, -- Grimoire key to mark Catalogued
	unlock: string?, -- UnlockService unlock id (readable lore page)
}

function ResearchKnowledge.receiptKey(researchId: string): string
	return `research:{researchId}`
end

-- A 0.47 knowledge project (it has an `unlock`), as opposed to inherited research.
function ResearchKnowledge.isKnowledge(def: Research.ResearchDef?): boolean
	return def ~= nil and def.unlock ~= nil
end

-- The Grimoire key a grimoire_entry / clue_index target is recorded under.
function ResearchKnowledge.grimoireKey(kind: string, target: string): string?
	if kind == "clue_index" then
		return `Place:{target}`
	elseif kind == "grimoire_entry" then
		return if string.sub(target, 1, 9) == "GDE.Lore." then `Lore:{target}` else `Quest:{target}`
	end
	return nil
end

function ResearchKnowledge.effect(def: Research.ResearchDef): Effect
	local unlock = def.unlock
	if not unlock then
		return {}
	end
	local key = ResearchKnowledge.grimoireKey(unlock.kind, unlock.target)
	if unlock.kind == "grimoire_entry" and key and string.sub(key, 1, 5) == "Lore:" then
		return { catalogue = key, unlock = ResearchKnowledge.LorePrefix .. unlock.target }
	elseif key then
		return { discover = key }
	end
	return {} -- recipe_knowledge: Research.Done is the record
end

-- Is the project's effect already in this save (upgrade-only facts)?
function ResearchKnowledge.applied(data: any, def: Research.ResearchDef): boolean
	local done = data and data.Research and data.Research.Done
	if type(done) ~= "table" or not table.find(done, def.id) then
		return false
	end
	local effect = ResearchKnowledge.effect(def)
	local grimoire = type(data.Grimoire) == "table" and data.Grimoire or {}
	if effect.discover and grimoire[effect.discover] == nil then
		return false
	end
	if effect.catalogue and grimoire[effect.catalogue] ~= true then
		return false
	end
	if effect.unlock and not (type(data.Unlocks) == "table" and data.Unlocks[effect.unlock] == true) then
		return false
	end
	return true
end

-- The field observation: the project's district recorded in the Atlas.
function ResearchKnowledge.observed(data: any, def: Research.ResearchDef): boolean
	local atlas = data and data.Progress and data.Progress.Atlas
	return def.district ~= nil and type(atlas) == "table" and atlas[def.district] ~= nil
end

-- Where the district's record stone stands (its second site, Util/ExploreWorld).
function ResearchKnowledge.recordSite(def: Research.ResearchDef): string
	local site = def.district and Exploration.SiteById[`GDE.Site.{def.district}.2`]
	return if site then site.name else def.district or ""
end

-- Why this save can't start the project yet (Strings key + args), or nil.
-- Inherited research has no experiment and is never refused here.
function ResearchKnowledge.prerequisite(data: any, def: Research.ResearchDef): (string?, { [string]: any }?)
	local unlock = def.unlock
	if not unlock then
		return nil, nil
	end
	if unlock.kind == "clue_index" and ExploreRules.discovered(data, unlock.target) then
		return "Research.ClueSolved", nil
	end
	if not ResearchKnowledge.observed(data, def) then
		return "Research.NeedsObservation", { district = def.district, site = ResearchKnowledge.recordSite(def) }
	end
	return nil, nil
end

-- Tier 3-4 knowledge projects are Laboratory experiments at home.
function ResearchKnowledge.laboratory(data: any, def: Research.ResearchDef): (string?, { [string]: any }?)
	-- laboratoryAllows is true below Config/PropertyRooms047.LaboratoryMinTier
	if not def.unlock or PropertyRooms.laboratoryAllows(data, def.minHouseTier) then
		return nil, nil
	end
	return "Research.NeedsLaboratory", { tier = def.minHouseTier }
end

-- The project as public-station content (Util/PublicStations.Entry).
function ResearchKnowledge.entry(def: Research.ResearchDef): PublicStations.Entry
	local inputs: { [string]: number } = {}
	for _, req in def.valuables do
		inputs[req.templateId] = (inputs[req.templateId] or 0) + req.count
	end
	return {
		access = def.access,
		publicStation = def.publicStation,
		where = "Research",
		valuables = inputs,
	}
end

-- Content rule only (same answer for every player): may this station serve it?
function ResearchKnowledge.servedAt(stationId: string, def: Research.ResearchDef): boolean
	return PublicStations.contentBlocked(stationId, ResearchKnowledge.entry(def), def.minHouseTier) == nil
end

-- Ids a public research station serves, sorted (reading-room window, tests).
function ResearchKnowledge.served(stationId: string): { string }
	local out: { string } = {}
	for _, def in Research.List do
		if ResearchKnowledge.servedAt(stationId, def) then
			table.insert(out, def.id)
		end
	end
	table.sort(out)
	return out
end

-- The Strings key of the completion message of a knowledge project.
function ResearchKnowledge.completeKey(def: Research.ResearchDef): string
	local unlock = def.unlock
	if not unlock then
		return "Research.ResearchCompleteItsNow"
	elseif unlock.kind == "recipe_knowledge" then
		return "Research.CompleteRecipe"
	elseif unlock.kind == "clue_index" then
		return "Research.CompleteClue"
	elseif ResearchKnowledge.effect(def).unlock then
		return "Research.CompleteLore"
	end
	return "Research.CompleteGrimoire"
end

-- The Strings key naming what a knowledge project records (window rows).
function ResearchKnowledge.kindLabel(def: Research.ResearchDef): string
	local unlock = def.unlock
	if not unlock then
		return ""
	elseif unlock.kind == "recipe_knowledge" then
		return "Ui.Research.KindRecipe"
	elseif unlock.kind == "clue_index" then
		return "Ui.Research.KindClue"
	elseif ResearchKnowledge.effect(def).unlock then
		return "Ui.Research.KindLore"
	end
	return "Ui.Research.KindGrimoire"
end

-- The readable lore a project grants (Config/Research047.Lore), or nil.
function ResearchKnowledge.loreOf(def: Research.ResearchDef): Research047.Lore?
	local unlock = def.unlock
	return if unlock and unlock.kind == "grimoire_entry" then Research047.LoreById[unlock.target] else nil
end

return table.freeze(ResearchKnowledge)
