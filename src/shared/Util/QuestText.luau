--!strict
-- 0.48 guidance pass: what a quest row on the Quests page says, from what the
-- client already has (QuestSnapshot / QuestJournal + shared config). Pure,
-- no instances, no remotes; every line falls back to words, never to an id.
--
--   QuestText.board(questId, entry?)  -> Info?   a Config/Quests board quest;
--       entry = the QuestSnapshot.active row { id, progress, count } when taken
--   QuestText.authored(row)           -> Info    a QuestSnapshot.authored row
--       (catalog quests and the 0.47 district quests: { id, title, category?,
--       giver?, where?, detail?, nextLabel?, prerequisites?, active, progress,
--       required })
--   QuestText.of(quest)               -> Info?   any of: a board quest id
--       (QuestSnapshot.available), an active board row, an authored row
--   QuestText.list(snapshot)          -> { Info } the whole snapshot, active first
--
--   Info = {
--     id: string,          (for buttons / pins only; never shown)
--     title: string,       the quest's name
--     objective: string,   what to do now (the next step once it is under way)
--     progress: string?,   "2 / 5 Toads defeated", "1 / 3 steps done",
--                          "Ready: return to ..." (nil = nothing counted yet)
--     where: string,       who gives it and where ("Pip the Fence, in the
--                          Tavern · the task is in Hollowmere")
--     reward: string?,     "150 gold, 75 XP" (nil when the client can't know it:
--                          catalog rewards are server data)
--     context: string?,    Watch duty / remediation / "Unlocks after: ..."
--     active: boolean, ready: boolean,
--   }

local Shared = script.Parent.Parent
local Quests = require(Shared.Config.Quests)
local Quests047 = require(Shared.Config.Quests047)
local Items = require(Shared.Config.Items)
local Guards = require(Shared.Config.Guards)
local Regions = require(Shared.Config.Regions)
local Text = require(script.Parent.Text)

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
	}
end

---------------------------------------------------------------------------
-- Authored quests (catalog + 0.47 district quests)
---------------------------------------------------------------------------

function QuestText.authored(row: any): Info
	local id = if type(row.id) == "string" then row.id else ""
	local def = (Quests047.ById :: any)[id]
	local giver = if not idLike(row.giver)
		then row.giver
		elseif def then def.giverName
		else Text.get("QuestText.Giver.Unknown")
	local place: string? = if not idLike(row.where) then row.where else nil
	if not place and def then
		place = regionName((Regions.ById :: any)[def.region])
	end
	local where = if place then Text.format("QuestText.Where.Giver", { giver = giver, where = place }) else giver
	local active = row.active == true
	local have = if type(row.progress) == "number" then row.progress else 0
	local need = if type(row.required) == "number" then row.required else 0
	local ready = active and need > 0 and have >= need
	-- what to do now: the next step once under way, else the first step / offer
	local objective: string? = nil
	if active and type(row.nextLabel) == "string" and not idLike(row.nextLabel) then
		objective = capital(row.nextLabel)
	elseif def and def.steps[1] then
		objective = capital(def.steps[1].label)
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
