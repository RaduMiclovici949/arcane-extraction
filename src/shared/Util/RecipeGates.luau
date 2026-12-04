--!strict
-- 0.47 F recipes (bible F03, Config/Recipes047F): who may make which recipe
-- and at what fee. Pure: CraftingService decides with it, tests pin it. It
-- only READS facts other owners keep in the save (never writes them):
--   research    : known only when the id is in Research.Done (ResearchService)
--   regionTier  : extraction proof Study.Proven (SchoolStudyService) >=
--                 SchoolStudy.proofTier(tier) (tier 1 open to everyone)
--   boss        : "Enemy:<boss>" catalogued (true) in the Grimoire
--                 (ProgressionService; a verified boss contribution)
--   quest       : the quest is in Quests.Done (QuestService)
--   inscription : a spell tome inscription. A spell you already know is a
--                 known replacement (knownGold). A first learning (firstGold)
--                 needs the school's starter spell, the school lesson level
--                 (SchoolStudy.lessonLevel) and the extraction proof of its
--                 tier: the same rules as public school study, so it is never
--                 a free spell bypass. The output is an ordinary risked tome;
--                 learning stays the canonical study of that tome.
-- A recipe with none of these fields (the 36 canonical recipes) is never
-- blocked here and costs exactly its `gold`. Refusals are Config/Strings keys.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local SchoolStudy = require(Shared.Util.SchoolStudy)
local Research = require(Shared.Config.Research)
local Spells = require(Shared.Config.Spells)
local Bestiary = require(Shared.Config.Bestiary047)
local Quests047 = require(Shared.Config.Quests047)

export type Recipe = {
	gold: number?,
	tier: number?,
	research: string?,
	regionTier: number?,
	boss: string?,
	quest: string?,
	inscription: { spell: string, starter: string, firstGold: number, knownGold: number }?,
}

export type Facts = {
	researchDone: { [string]: boolean },
	proven: number, -- highest region tier extracted from
	catalogued: { [string]: boolean }, -- Grimoire entries at Catalogued
	questsDone: { [string]: boolean },
	learned: { [string]: boolean }, -- spells known (Spellbook + research)
	level: number,
}

local RecipeGates = {}

-- The facts from a save (`learned` = Spellbook.list(data) on the server).
function RecipeGates.facts(data: any, level: number, learned: { string }): Facts
	local facts: Facts = {
		researchDone = {},
		proven = 0,
		catalogued = {},
		questsDone = {},
		learned = {},
		level = level,
	}
	for _, id in (data and data.Research and data.Research.Done or {}) :: { string } do
		facts.researchDone[id] = true
	end
	local study = data and data.Study
	facts.proven = if study and type(study.Proven) == "number" then study.Proven else 0
	for key, state in (data and data.Grimoire or {}) :: { [string]: any } do
		if state == true then
			facts.catalogued[key] = true
		end
	end
	for id in (data and data.Quests and data.Quests.Done or {}) :: { [string]: any } do
		facts.questsDone[id] = true
	end
	for _, spellId in learned do
		facts.learned[spellId] = true
	end
	return facts
end

-- Is the recipe known (its research done)? Unknown recipes stay hidden / refused.
function RecipeGates.known(recipe: Recipe, facts: Facts): boolean
	return recipe.research == nil or facts.researchDone[recipe.research] == true
end

-- A first learning of the inscribed spell (vs a known replacement)?
function RecipeGates.firstLearning(recipe: Recipe, facts: Facts): boolean
	local inscription = recipe.inscription
	return inscription ~= nil and not facts.learned[inscription.spell]
end

-- The gold fee of this craft for this wizard.
function RecipeGates.fee(recipe: Recipe, facts: Facts): number
	local inscription = recipe.inscription
	if inscription then
		return if RecipeGates.firstLearning(recipe, facts) then inscription.firstGold else inscription.knownGold
	end
	return recipe.gold or 0
end

local function spellName(spellId: string): string
	local spell = (Spells :: any)[spellId]
	return if spell then spell.displayName else spellId
end

function RecipeGates.bossName(bossId: string): string
	local entry = Bestiary.BySubject[bossId]
	return if entry then entry.name else bossId
end

-- Why this wizard can't make the recipe (nil = may): Strings key + args.
function RecipeGates.blocked(recipe: Recipe, facts: Facts): (string?, { [string]: any }?)
	if not RecipeGates.known(recipe, facts) then
		local def = Research.ById[recipe.research :: string]
		return "Recipes047.NeedsResearch", { name = if def then def.displayName else recipe.research }
	end
	if recipe.regionTier and facts.proven < SchoolStudy.proofTier(recipe.regionTier) then
		return "Recipes047.NeedsRegion", { tier = SchoolStudy.proofTier(recipe.regionTier) }
	end
	if recipe.boss and not facts.catalogued[`Enemy:{recipe.boss}`] then
		return "Recipes047.NeedsBoss", { boss = RecipeGates.bossName(recipe.boss) }
	end
	if recipe.quest and not facts.questsDone[recipe.quest] then
		local quest = Quests047.ById[recipe.quest]
		return "Recipes047.NeedsQuest", { quest = if quest then quest.title else recipe.quest }
	end
	local inscription = recipe.inscription
	if inscription and RecipeGates.firstLearning(recipe, facts) then
		local tier = recipe.tier or 1
		if not facts.learned[inscription.starter] then
			return "Recipes047.NeedsStarter", { spell = spellName(inscription.starter) }
		end
		if facts.level < SchoolStudy.lessonLevel(tier) then
			return "Recipes047.NeedsLesson", { level = SchoolStudy.lessonLevel(tier) }
		end
		if facts.proven < SchoolStudy.proofTier(tier) then
			return "Recipes047.NeedsRegion", { tier = SchoolStudy.proofTier(tier) }
		end
	end
	return nil, nil
end

return RecipeGates
