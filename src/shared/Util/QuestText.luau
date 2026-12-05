--!strict
-- 0.48 guidance pass: what a quest row on the Quests page says, from what the
-- client already has (QuestSnapshot / QuestJournal + shared config). Pure,
-- no instances, no remotes; every line falls back to words, never to an id.
--
-- 0.49 quest comprehension (FA-0.49-02 F8 / F11 / F17): the objective is the
-- CURRENT step only, written from the mechanic the player physically meets
-- (examine three marked stones, cast a named spell on marked objects, run
-- glowing markers, touch an altar), verb first, with the place named. The
-- authored narrative label is kept as `story` (shown on demand), never lost.
--
--   QuestText.board(questId, entry?)  -> Info?   a Config/Quests board quest;
--       entry = the QuestSnapshot.active row { id, progress, count } when taken
--   QuestText.authored(row)           -> Info    a QuestSnapshot.authored row
--       (catalog quests and the 0.47 district quests: { id, title, category?,
--       giver?, where?, detail?, nextLabel?, prerequisites?, active, progress,
--       required } + 0.49 { stepId?, options?, place?, nextSource?, here?,
--       startAnchor?, nextAnchor? })
--   QuestText.of(quest)               -> Info?   any of: a board quest id
--       (QuestSnapshot.available), an active board row, an authored row
--   QuestText.list(snapshot)          -> { Info } the whole snapshot, active first
--   QuestText.step047(def, step, options?) -> string  a district quest step's action
--   QuestText.catalogStep(label, source?)  -> string  a catalogue requirement's action
--
--   Info = {
--     id: string,          (for buttons / pins only; never shown)
--     title: string,       the quest's name
--     objective: string,   what to do now (the current step, verb first)
--     progress: string?,   "2 / 5 Toads defeated", "1 / 3 steps done",
--                          "Ready: return to ..." (nil = nothing counted yet)
--     where: string,       who gives it and where ("Pip the Fence, in the
--                          Tavern · the task is in Hollowmere")
--     reward: string?,     "150 gold, 75 XP" (nil when the client can't know it:
--                          catalog rewards are server data)
--     context: string?,    Watch duty / remediation / "Unlocks after: ..."
--     active: boolean, ready: boolean,
--     -- 0.49
--     place: string?,      where the current step happens (district / region)
--     have: number?, need: number?   steps (or counts) done / needed, for a bar
--     giver: string?,      who gives it / takes it back
--     story: string?,      the authored narrative of the current step
--     needs: string?,      one thing the step needs that the player may lack
--     target: Target?,     where the pointer goes (resolved in the world)
--     here: boolean?,      an open quest that can be accepted where you stand
--     board: boolean?,     a Config/Quests board quest
--   }
--   Target = { kind = "anchor" | "station" | "container" | "building" |
--              "enemy" | "landmark", id: string }

local Shared = script.Parent.Parent
local Quests = require(Shared.Config.Quests)
local Quests047 = require(Shared.Config.Quests047)
local Items = require(Shared.Config.Items)
local Guards = require(Shared.Config.Guards)
local Regions = require(Shared.Config.Regions)
local Fixtures = require(Shared.Config.Fixtures)
local Bosses047 = require(Shared.Config.Bosses047)
local Text = require(script.Parent.Text)
local DisplayNames = require(script.Parent.DisplayNames)
local QuestRules047 = require(script.Parent.QuestRules047)

export type Target = { kind: string, id: string }

export type Info = {
	id: string,
	title: string,
	objective: string,
	progress: string?,
	where: string,
	reward: string?,
	context: string?,
	active: boolean,
	ready: boolean,
	place: string?,
	have: number?,
	need: number?,
	giver: string?,
	story: string?,
	needs: string?,
	target: Target?,
	here: boolean?,
	board: boolean?,
}

local QuestText = {}

-- Board quests run in Hollowmere (Config/Quests: Map1 tasks).
local BOARD_REGION = (Regions.ById :: any).H

-- An internal-looking token (a config id) is never shown.
local function idLike(text: any): boolean
	if type(text) ~= "string" or text == "" or text == "Unknown" then
		return true
	end
	return string.find(text, "^GDE%.") ~= nil
		or string.find(text, "^%u%.D%d+") ~= nil
		or string.find(text, "^[%w]+_[%w_]+$") ~= nil
end

local function capital(text: string): string
	return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

-- "GiantRat" -> "Giant Rat" (word fallback for a missing display name).
local function words(id: string): string
	local spaced = string.gsub(string.gsub(id, "^%a+_", ""), "(%l)(%u)", "%1 %2")
	return spaced
end

local function itemName(id: string?): string
	local template = id and (Items :: any)[id]
	return if template and template.displayName then template.displayName else words(id or "")
end

local function enemyName(id: string?): string
	local guard = id and (Guards :: any)[id]
	return if guard and guard.displayName then guard.displayName else words(id or "")
end

local function rewardText(gold: number?, xp: number?, items: { string }?): string?
	if not gold and not xp then
		return nil
	end
	local base = if gold and gold > 0
		then Text.format("QuestText.Reward.GoldXp", { gold = gold, xp = xp or 0 })
		else Text.format("QuestText.Reward.Xp", { xp = xp or 0 })
	if items and #items > 0 then
		local names: { string } = {}
		for _, id in items do
			table.insert(names, itemName(id))
		end
		base = Text.format("QuestText.Reward.Items", { reward = base, items = table.concat(names, ", ") })
	end
	return base
end

local function regionName(region: any): string
	return if region then region.displayName else Regions.List[1].displayName
end

-- A place name the server sent, else words for a district id, else nil.
local function placeOf(name: any, districtId: string?): string?
	if type(name) == "string" and not idLike(name) then
		return name
	end
	if districtId then
		if string.find(districtId, "^TAVERN") then
			return Text.get("QuestCopy.Where.Tavern")
		end
		if string.find(districtId, "%u%.D%d+") then
			return DisplayNames.district(districtId)
		end
	end
	return nil
end

---------------------------------------------------------------------------
-- 0.49: step actions from the mechanic the player meets
---------------------------------------------------------------------------

local function fixtureObject(kind: string?, count: number): string
	local def = kind and (Fixtures.Kinds :: any)[kind]
	local sign = if def then string.lower(Text.get(def.sign)) else ""
	if sign == "" or string.find(sign, "%.") then
		sign = string.lower(words(kind or ""))
	end
	return if count > 1 then sign .. "s" else sign
end

local function fixtureSpell(kind: string?): string
	local def = kind and (Fixtures.Kinds :: any)[kind]
	return DisplayNames.spell(def and def.spell)
end

local function bossName(enemyType: string?): string
	local boss = enemyType and (Bosses047.ById :: any)[enemyType]
	return if boss and type(boss.name) == "string" then boss.name else enemyName(enemyType)
end

-- One mechanic (a step or a branch) as a full action sentence.
local function mechanicAction(mechanic: any): string
	local kind = mechanic.kind
	if kind == "identify" then
		return Text.format("Quest049.Step.Identify", {
			count = mechanic.count or 3,
			verb = if type(mechanic.verb) == "string" then mechanic.verb else Text.get("DistrictQuest.Examine"),
		})
	elseif kind == "fixture" then
		local count = mechanic.count or 1
		local spell = fixtureSpell(mechanic.fixture)
		if mechanic.fixture == "Levitate" then
			return Text.format("Quest049.Step.Levitate", { spell = spell })
		end
		local action = if count > 1
			then Text.format(
				"Quest049.Step.Fixture",
				{ spell = spell, count = count, object = fixtureObject(mechanic.fixture, count) }
			)
			else Text.format(
				"Quest049.Step.FixtureOne",
				{ spell = spell, object = fixtureObject(mechanic.fixture, 1) }
			)
		if mechanic.ordered and count > 1 then
			action = Text.format("Quest049.Step.InOrder", { action = action })
		end
		if mechanic.decoy then
			action = Text.format("Quest049.Step.NotRed", { action = action })
		end
		return action
	elseif kind == "route" then
		return Text.format(
			"Quest049.Step.Route",
			{ count = mechanic.count or 3, seconds = QuestRules047.ROUTE_SECONDS }
		)
	elseif kind == "defeat" then
		if mechanic.boss then
			return Text.format("Quest049.Step.Boss", { boss = bossName(mechanic.enemyType) })
		end
		return Text.get("Quest049.Step.Defeat")
	elseif kind == "present" then
		return Text.get("Quest049.Step.Present")
	end
	return capital(if type(mechanic.label) == "string" then mechanic.label else Text.get("QuestText.Untitled"))
end

-- The short form of a branch inside "Choose one: A, or B".
local function branchShort(branch: any): string
	local kind = branch.kind
	if kind == "identify" then
		return Text.get("Quest049.Short.Identify")
	elseif kind == "fixture" then
		return Text.format("Quest049.Short.Fixture", {
			spell = fixtureSpell(branch.fixture),
			object = fixtureObject(branch.fixture, branch.count or 1),
		})
	elseif kind == "route" then
		return Text.get("Quest049.Short.Route")
	elseif kind == "defeat" then
		if branch.boss then
			return Text.format("Quest049.Short.Boss", { boss = bossName(branch.enemyType) })
		end
		return Text.get("Quest049.Short.Defeat")
	end
	return string.lower(mechanicAction(branch))
end

-- What to do at a 0.47 district quest step. `options` = the branch ids the
-- server offers this player (nil: every branch without a recorded seam).
function QuestText.step047(def: any, step: any, options: { string }?): string
	local kind = step.kind
	if kind == "recover" then
		local legal = def.legalOnly == true
		if options then
			legal = table.find(options, "covert") == nil and #options > 0
		end
		return Text.get(if legal then "Quest049.Step.RecoverLegal" else "Quest049.Step.Recover")
	elseif kind == "extract" then
		return Text.format("Quest049.Step.Extract", { region = regionName((Regions.ById :: any)[def.region]) })
	elseif kind == "branch" then
		local branches: { any } = {}
		for _, branch in step.branches or {} do
			local offered = if options then table.find(options, branch.id) ~= nil else branch.seam == nil
			if offered then
				table.insert(branches, branch)
			end
		end
		if #branches == 1 then
			return mechanicAction(branches[1])
		elseif #branches >= 2 then
			return Text.format("Quest049.Step.Choose", {
				first = branchShort(branches[1]),
				second = branchShort(branches[2]),
			})
		end
		return capital(step.label)
	end
	return mechanicAction(step)
end

-- The one thing a district step needs that a new player may lack: the
-- utility spell of a fixture step.
local function stepNeeds(step: any, options: { string }?): string?
	local kinds: { string } = {}
	if step.kind == "fixture" and step.fixture then
		table.insert(kinds, step.fixture)
	elseif step.kind == "branch" then
		for _, branch in step.branches or {} do
			local offered = if options then table.find(options, branch.id) ~= nil else branch.seam == nil
			if offered and branch.kind == "fixture" and branch.fixture then
				table.insert(kinds, branch.fixture)
			end
		end
	end
	if #kinds == 0 then
		return nil
	end
	return Text.format("Quest049.NeedsSpell", { spell = fixtureSpell(kinds[1]) })
end

-- Catalogue requirement sources (content/0.4.2 quests.json `source`) -> verb.
local SOURCE_VERB: { [string]: string } = {
	handoff = "Quest049.Do.Handoff",
	inspection = "Quest049.Do.Inspect",
	survey = "Quest049.Do.Survey",
	craft = "Quest049.Do.Craft",
	quest_item = "Quest049.Do.Find",
	fixture = "Quest049.Do.Repair",
	gather = "Quest049.Do.Gather",
	encounter = "Quest049.Do.Defeat",
	escort = "Quest049.Do.Escort",
	dialogue = "Quest049.Do.Talk",
	quest_branch = "Quest049.Do.Decide",
	expedition = "Quest049.Do.Extract",
	watch = "Quest049.Do.Watch",
	puzzle = "Quest049.Do.Solve",
	discovery = "Quest049.Do.Discover",
}
-- Labels that already start with an instruction keep it.
local VERBS: { [string]: true } = {}
for _, verb in
	{
		"accept",
		"authenticate",
		"balance",
		"bind",
		"brew",
		"bring",
		"carry",
		"cast",
		"check",
		"claim",
		"clear",
		"collect",
		"compare",
		"complete",
		"cut",
		"deliver",
		"deposit",
		"enter",
		"equip",
		"escort",
		"file",
		"fill",
		"find",
		"finish",
		"follow",
		"fulfill",
		"guide",
		"identify",
		"lift",
		"make",
		"match",
		"move",
		"observe",
		"pair",
		"place",
		"produce",
		"read",
		"reconcile",
		"record",
		"register",
		"reinforce",
		"replay",
		"restore",
		"retrieve",
		"return",
		"review",
		"settle",
		"sort",
		"take",
	}
do
	VERBS[verb] = true
end
local ARTICLES: { [string]: true } = { the = true, a = true, an = true, your = true, one = true }

-- What to do for one catalogue requirement: its label with a verb in front
-- when the label is only a thing ("the miller's loose rain shutter").
function QuestText.catalogStep(label: string, source: string?): string
	local first = string.lower(string.match(label, "^(%S+)") or "")
	if VERBS[first] then
		return capital(label)
	end
	local family = source and string.match(source, "^([%w_]+)")
	local key = family and SOURCE_VERB[family]
	if not key then
		return capital(label)
	end
	local target = label
	if not ARTICLES[first] and not string.find(first, "'s$") then
		target = "the " .. label
	end
	return Text.format(key, { target = target })
end

---------------------------------------------------------------------------
-- Board quests (Config/Quests)
---------------------------------------------------------------------------

local PROGRESS_KEY: { [string]: string } = {
	Kill = "QuestText.Progress.Kill",
	ExtractFrom = "QuestText.Progress.ExtractFrom",
	FindInRun = "QuestText.Progress.FindInRun",
	GhostTour = "QuestText.Progress.GhostTour",
	Arrest = "QuestText.Progress.Arrest",
	Alarm = "QuestText.Progress.Alarm",
	Fish = "QuestText.Progress.Fish",
}

-- Where the pointer goes for a board quest's task (nearest match in the map).
local function boardTarget(task: any, giver: string): Target?
	if task.kind == "ExtractItem" and task.lootIn then
		return { kind = "container", id = task.lootIn }
	elseif task.kind == "ExtractFrom" and task.container then
		return { kind = "container", id = task.container }
	elseif task.kind == "Survive" and task.building then
		return { kind = "building", id = task.building }
	elseif task.kind == "Kill" and task.enemy then
		return { kind = "enemy", id = task.enemy }
	elseif task.kind == "GhostTour" then
		return { kind = "landmark", id = "" }
	elseif task.kind == "TurnIn" then
		return { kind = "station", id = giver }
	end
	return nil
end

function QuestText.board(questId: string, entry: any?): Info?
	local def = Quests.ById[questId]
	if not def then
		return nil
	end
	local giver = Quests.Givers[def.giver]
	local giverName = if giver then giver.displayName else Text.get("QuestText.Giver.Unknown")
	local task = def.task
	local need = task.count or 1
	local active = type(entry) == "table"
	local have = if active and type(entry.progress) == "number" then entry.progress else 0
	if active and type(entry.count) == "number" then
		need = entry.count
	end
	local progress: string? = nil
	if task.kind == "TurnIn" then
		progress =
			Text.format("QuestText.Progress.TurnIn", { need = need, item = itemName(task.item), giver = giverName })
	elseif active then
		local key = PROGRESS_KEY[task.kind]
		if key then
			progress = Text.format(key, { have = have, need = need, enemy = enemyName(task.enemy) })
		elseif need > 1 then
			progress = Text.format("QuestText.Progress.Count", { have = have, need = need })
		else
			progress = Text.get(if have >= need then "QuestText.Progress.Done" else "QuestText.Progress.Once")
		end
	end
	local context: string? = nil
	if def.remediation then
		context = Text.get("QuestText.Context.Remediation")
	elseif def.police then
		context = Text.get("QuestText.Context.Police")
	end
	return {
		id = def.id,
		title = def.displayName,
		objective = def.description,
		progress = progress,
		where = Text.format("QuestText.Where.Board", { giver = giverName, region = regionName(BOARD_REGION) }),
		reward = rewardText(def.reward.gold, def.reward.xp, def.reward.items),
		context = context,
		active = active,
		ready = active and have >= need and task.kind ~= "TurnIn",
		place = regionName(BOARD_REGION),
		have = if active and need > 1 then have else nil,
		need = if active and need > 1 then need else nil,
		giver = giverName,
		target = if active then boardTarget(task, def.giver) else { kind = "station", id = def.giver },
		board = true,
	}
end

---------------------------------------------------------------------------
-- Authored quests (catalog + 0.47 district quests)
---------------------------------------------------------------------------

local function currentStep047(def: any, row: any): any?
	if type(row.stepId) == "string" then
		local _, step = QuestRules047.stepOf(def, row.stepId)
		if step then
			return step
		end
	end
	local done = if type(row.progress) == "number" then row.progress else 0
	return def.steps[math.clamp(done + 1, 1, #def.steps)]
end

function QuestText.authored(row: any): Info
	local id = if type(row.id) == "string" then row.id else ""
	local def = (Quests047.ById :: any)[id]
	local giver = if not idLike(row.giver)
		then row.giver
		elseif def then def.giverName
		else Text.get("QuestText.Giver.Unknown")
	local place: string? = if not idLike(row.where) then row.where else nil
	if not place and def then
		place = placeOf(nil, def.district) or regionName((Regions.ById :: any)[def.region])
	end
	local where = if place then Text.format("QuestText.Where.Giver", { giver = giver, where = place }) else giver
	local active = row.active == true
	local have = if type(row.progress) == "number" then row.progress else 0
	local need = if type(row.required) == "number" then row.required else 0
	local ready = active and need > 0 and have >= need
	local options: { string }? = if type(row.options) == "table" then row.options else nil
	-- what to do now: the current step's mechanic (0.49), else the authored label
	local objective: string? = nil
	local story: string? = nil
	local needs: string? = nil
	local stepPlace: string? = place
	if ready then
		objective = Text.format("Quest049.ReturnTo", { giver = giver })
	elseif def then
		local step = if active then currentStep047(def, row) else def.steps[1]
		if step then
			objective = QuestText.step047(def, step, if active then options else nil)
			story = capital(step.label)
			needs = stepNeeds(step, if active then options else nil)
			local district = QuestRules047.districtOfSite(step.site or "")
			if district and district ~= def.district then
				stepPlace = placeOf(row.stepPlace, district) or stepPlace
			end
		end
	elseif type(row.nextLabel) == "string" and not idLike(row.nextLabel) then
		objective = QuestText.catalogStep(row.nextLabel, row.nextSource)
		story = if type(row.detail) == "string" and row.detail ~= "" then row.detail else nil
		local anchor = if type(row.nextAnchor) == "string" then row.nextAnchor else nil
		stepPlace = placeOf(row.stepPlace, anchor) or stepPlace
	elseif type(row.detail) == "string" and row.detail ~= "" then
		objective = row.detail
	end
	local progress: string? = nil
	if ready then
		progress = Text.format("QuestText.Progress.Ready", { giver = giver })
	elseif active and need > 0 then
		progress = Text.format("QuestText.Progress.Steps", { have = have, need = need })
	elseif not active then
		progress = Text.format("QuestText.Progress.Start", { giver = giver })
	end
	local context: string? = nil
	if not active and type(row.prerequisites) == "table" and #row.prerequisites > 0 then
		local names: { string } = {}
		for _, name in row.prerequisites do
			if type(name) == "string" and not idLike(name) then
				table.insert(names, name)
			end
		end
		if #names > 0 then
			context = Text.format("QuestText.Context.After", { list = table.concat(names, ", ") })
		end
	end
	local title = if type(row.title) == "string" and not idLike(row.title)
		then row.title
		elseif def then def.title
		else Text.get("QuestText.Untitled")
	-- the pointer: the current step's site (or whoever takes it back), else the giver
	local anchor: string? = nil
	if active and type(row.nextAnchor) == "string" then
		anchor = row.nextAnchor
	elseif not active and type(row.startAnchor) == "string" then
		anchor = row.startAnchor
	end
	return {
		id = id,
		title = title,
		objective = objective or title,
		progress = progress,
		where = where,
		reward = if def then rewardText(def.reward.gold, def.reward.xp, nil) else nil,
		context = context,
		active = active,
		ready = ready,
		place = if ready or not active then place else stepPlace,
		have = if active and need > 1 then have else nil,
		need = if active and need > 1 then need else nil,
		giver = giver,
		story = story,
		needs = needs,
		target = if anchor then { kind = "anchor", id = anchor } else nil,
		here = if not active then row.here == true else nil,
	}
end

function QuestText.of(quest: any): Info?
	if type(quest) == "string" then
		return QuestText.board(quest, nil)
	elseif type(quest) ~= "table" or type(quest.id) ~= "string" then
		return nil
	elseif Quests.ById[quest.id] and quest.title == nil then
		return QuestText.board(quest.id, quest)
	end
	return QuestText.authored(quest)
end

-- The one line a tracker or a notice shows: "<action> · <place>".
function QuestText.line(info: Info): string
	if info.place and info.place ~= "" then
		return Text.format("Quest049.Line", { action = info.objective, place = info.place })
	end
	return info.objective
end

-- Every quest in a QuestSnapshot: active ones first (board, then authored),
-- then the ones you can start.
function QuestText.list(snapshot: any): { Info }
	local out: { Info } = {}
	if type(snapshot) ~= "table" then
		return out
	end
	local authored: { any } = if type(snapshot.authored) == "table" then snapshot.authored else {}
	for _, entry in snapshot.active or {} do
		local info = QuestText.board(entry.id, entry)
		if info then
			table.insert(out, info)
		end
	end
	for _, row in authored do
		if row.active then
			table.insert(out, QuestText.authored(row))
		end
	end
	for _, row in authored do
		if not row.active then
			table.insert(out, QuestText.authored(row))
		end
	end
	for _, questId in snapshot.available or {} do
		local info = QuestText.board(questId, nil)
		if info then
			table.insert(out, info)
		end
	end
	return out
end

return table.freeze(QuestText)
