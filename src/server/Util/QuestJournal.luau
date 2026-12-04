--!strict
-- Quest journal (0.4.2 FD42.24 + catalog `replay` field + QOL.37). Pure:
-- QuestJournalService serves it, Lune tests pin it.
--   * every finished authored quest can be reviewed: title, category, story
--     section, what it asked, its explicit prerequisites;
--   * the 40 main-story quests ("Review journal; replay flagged scenes for
--     zero economy rewards") replay their scene: the giver's offer line, the
--     task and the turn-in line, as text. A replay is read-only: it returns
--     lines and never touches the save, so no gold, item, XP or unique
--     reward can come from it (IC.13, WS.43, CAT.q.12).

local Catalog = require(script.Parent.AuthoredCatalog)
local Shared = game:GetService("ReplicatedStorage").Shared
local Quests047 = require(Shared.Config.Quests047)
local Text = require(Shared.Util.Text)

local QuestJournal = {}

QuestJournal.REPLAY_FLAG = "replay flagged scenes"

export type Entry = {
	id: string,
	title: string,
	category: string,
	section: string?,
	text: string,
	prerequisites: { string },
	replayable: boolean,
	completedAt: number,
}

function QuestJournal.prerequisiteTitles(def: any): { string }
	local out: { string } = {}
	for _, id in def.prerequisites or {} do
		local p = Catalog.Quests[id]
		table.insert(out, if p then p.title else id)
	end
	return out
end

function QuestJournal.replayable(def: any): boolean
	return type(def.replay) == "string" and string.find(def.replay, QuestJournal.REPLAY_FLAG, 1, true) ~= nil
end

-- Who gives a quest and where they work (0.46 WP16, QOL.36 journal
-- "Available" tab): the giver's name and "district (region)" or the hub.
local sites: { [string]: string } = { TAVERN = "The Tavern" }
for _, region in Catalog.Regions do
	for _, district in region.districts do
		sites[district.id] = `{district.name} ({region.name})`
	end
end
for id, hood in Catalog.Neighborhoods do
	sites[id] = `{hood.name} (neighborhood)`
end

function QuestJournal.giverOf(def: any): (string, string)
	local npc = Catalog.Npcs[def.giver]
	if not npc then
		return "Unknown", "Unknown"
	end
	return npc.name, sites[npc.work] or npc.work or "Unknown"
end

-- 0.47 D02: a finished new quest's entry; `method` = the branch it was
-- resolved by (QuestJournalService reads the reward-free method receipt).
local function entry047(def: any, at: any, method: string?): Entry
	local labels: { string } = {}
	for _, step in def.steps do
		table.insert(labels, step.label)
	end
	local text = table.concat(labels, "; ")
	if method then
		text = Text.format("Quest.Quest047Method", { text = text, method = method })
	end
	local prerequisites: { string } = {}
	for _, id in def.prerequisites do
		local p = Quests047.ById[id]
		table.insert(prerequisites, if p then p.title else id)
	end
	return {
		id = def.id,
		title = def.title,
		category = string.lower(def.kind),
		section = sites[def.district] or def.district,
		text = text,
		prerequisites = prerequisites,
		replayable = false,
		completedAt = if type(at) == "number" then at else 0,
	}
end

-- Finished authored quests, most recent first. `done` is Quests.Done;
-- `methodOf(id)` (optional) names the branch a 0.47 quest was resolved by.
function QuestJournal.entries(done: { [string]: any }, methodOf: ((string) -> string?)?): { Entry }
	local out: { Entry } = {}
	for id, at in done do
		local def = Catalog.Quests[id]
		local new = Quests047.ById[id]
		if new then
			table.insert(out, entry047(new, at, if methodOf then methodOf(id) else nil))
		elseif def then
			table.insert(out, {
				id = id,
				title = def.title,
				category = def.category,
				section = def.storySection,
				text = def.playerText,
				prerequisites = QuestJournal.prerequisiteTitles(def),
				replayable = QuestJournal.replayable(def),
				completedAt = if type(at) == "number" then at else 0,
			})
		end
	end
	table.sort(out, function(a, b)
		if a.completedAt == b.completedAt then
			return a.id < b.id
		end
		return a.completedAt > b.completedAt
	end)
	return out
end

-- The scene of a finished, flagged quest (nil when not allowed).
function QuestJournal.scene(done: { [string]: any }, id: string): { string }?
	local def = Catalog.Quests[id]
	if not def or not done[id] or not QuestJournal.replayable(def) then
		return nil
	end
	local giver = Catalog.Npcs[def.giver]
	local who = if giver then giver.name else "The giver"
	local lines: { string } = {}
	local dialogue = def.dialogue or {}
	if type(dialogue.offer) == "string" then
		table.insert(lines, `{who}: {dialogue.offer}`)
	end
	table.insert(lines, def.playerText)
	if type(dialogue.turnIn) == "string" then
		table.insert(lines, `{who}: {dialogue.turnIn}`)
	end
	return lines
end

return table.freeze(QuestJournal)
