--!strict
-- 0.48 WP03 quest copy (PX02-27..38, PX02-79; Bible §13 "large quest
-- catalogue: primary tracker, short action summary, optional narrative").
-- Pure and server-side (the authored catalogue is server data). GENERATED
-- from the quest data, never hand-written per quest: the 13 board quests
-- (Config/Quests), the 220 catalogue quests (content/0.4.2 quests.json via
-- Util/AuthoredCatalog) and the 180 district quests (Config/Quests047).
--
-- A Copy is a read-only projection (C-PROJ): it never names a secret's
-- solution (a secret-linked quest shows a spoiler-safe clue only), a hidden
-- stat or another player's data.
--   summary       one plain action sentence, verb first (PX02-27)
--   where         where it happens (district / region / Tavern)
--   tier          Introductory | Regional | Optional | Profession | Advanced (PX02-29)
--   requirements  what it needs before you commit: level, Path, role, lawful play (PX02-31)
--   after         missing-prerequisite navigation: title + how to get it (PX02-32 / 79)
--   steps         the concise objectives in order
--   finish        completion / return / claim step (PX02-35)
--   failure       what happens if you fall, are arrested or leave (PX02-37)
--   clue          a hint that points, never solves (PX02-38)
--   story         { offer, turnIn, lore }: the full dialogue and lore, expandable (PX02-28)
--   lines         { offer, progress, ready, done }: dialogue that recognises progress (PX02-33)
--   auto          how existing actions / possessions count (PX02-36), or nil

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Config.Quests)
local Quests047 = require(Shared.Config.Quests047)
local Items = require(Shared.Config.Items)
local Guards = require(Shared.Config.Guards)
local LootTables = require(Shared.Config.LootTables)
local MapBuildings = require(Shared.Config.MapBuildings)
local Regions = require(Shared.Config.Regions)
local Paths = require(Shared.Config.Paths)
local Text = require(Shared.Util.Text)
local Catalog = require(script.Parent.AuthoredCatalog)

export type After = { id: string, title: string, how: string }
export type Copy = {
	id: string,
	family: string, -- "Board" | "Catalog" | "District"
	title: string,
	summary: string,
	where: string,
	tier: string,
	requirements: { string },
	after: { After },
	steps: { string },
	finish: string,
	failure: string,
	clue: string?,
	story: { offer: string?, turnIn: string?, lore: string? }?,
	lines: { offer: string, progress: string, ready: string, done: string },
	auto: string?,
}

local QuestCopy = {}

QuestCopy.Tiers = table.freeze({ "Introductory", "Regional", "Optional", "Profession", "Advanced" })
QuestCopy.TierRank = table.freeze({ Introductory = 1, Regional = 2, Optional = 3, Profession = 4, Advanced = 5 })

local function sentence(text: string): string
	local trimmed = string.gsub(text, "^%s+", "")
	trimmed = string.gsub(trimmed, "%s+$", "")
	if trimmed == "" then
		return trimmed
	end
	trimmed = string.upper(string.sub(trimmed, 1, 1)) .. string.sub(trimmed, 2)
	if not string.find(trimmed, "[%.!?]$") then
		trimmed ..= "."
	end
	return trimmed
end

-- Readable names --------------------------------------------------------------

local districtNames: { [string]: string } = {}
local regionNames: { [string]: string } = { T = Text.get("QuestCopy.Where.Tavern") }
for id, region in Catalog.Regions do
	regionNames[id] = region.name
	for _, district in region.districts do
		districtNames[district.id] = district.name
	end
end
for _, region in Regions.List do
	regionNames[region.id] = regionNames[region.id] or region.displayName
end

local function whereOf(district: string?, region: string?): string
	if district == "TAVERN" or region == "T" then
		return Text.get("QuestCopy.Where.Tavern")
	end
	local districtName = district and districtNames[district]
	local regionName = region and regionNames[region]
	if districtName and regionName then
		return Text.format("QuestCopy.Where.District", { district = districtName, region = regionName })
	end
	return districtName or regionName or Text.get("QuestCopy.Where.Unknown")
end

local function npcName(id: string?): string
	local npc = id and Catalog.Npcs[id]
	return if npc then npc.name else Text.get("QuestCopy.TheGiver")
end

local function titleOf(id: string): string
	local board = Quests.ById[id]
	if board then
		return board.displayName
	end
	local catalog = Catalog.Quests[id]
	if catalog then
		return catalog.title
	end
	local district = Quests047.ById[id]
	return if district then district.title else id
end

-- How to get a missing prerequisite: who offers it and where (PX02-32).
local function afterOf(id: string): After
	local catalog = Catalog.Quests[id]
	local district = Quests047.ById[id]
	local how
	if catalog and not catalog.secret then
		how = Text.format("QuestCopy.After.From", {
			title = catalog.title,
			giver = npcName(catalog.giver),
			where = whereOf(catalog.location, catalog.region),
		})
	elseif district then
		how = Text.format("QuestCopy.After.From", {
			title = district.title,
			giver = district.giverName,
			where = whereOf(district.district, district.region),
		})
	elseif Quests.ById[id] then
		how = Text.format("QuestCopy.After.Board", { title = Quests.ById[id].displayName })
	else
		-- a hidden prerequisite: point, never reveal (PX02-38)
		how = Text.get("QuestCopy.After.Hidden")
	end
	return {
		id = id,
		title = if catalog and catalog.secret then Text.get("QuestCopy.HiddenTitle") else titleOf(id),
		how = how,
	}
end

local function lines(offer: string, done: string): { offer: string, progress: string, ready: string, done: string }
	return {
		offer = offer,
		progress = Text.get("QuestCopy.Line.Progress"),
		ready = Text.get("QuestCopy.Line.Ready"),
		done = done,
	}
end

-- 0.46 board quests ---------------------------------------------------------

local function containerName(id: string?): string
	local container = id and (LootTables.Containers :: any)[id]
	return if container and container.displayName then container.displayName else (id or "")
end

local BOARD_TASK: { [string]: string } = {
	ExtractItem = "QuestCopy.Board.ExtractItem",
	ExtractFrom = "QuestCopy.Board.ExtractFrom",
	Survive = "QuestCopy.Board.Survive",
	ExtractCondition = "QuestCopy.Board.ExtractCondition",
	TurnIn = "QuestCopy.Board.TurnIn",
	Kill = "QuestCopy.Board.Kill",
	FindInRun = "QuestCopy.Board.FindInRun",
	GhostTour = "QuestCopy.Board.GhostTour",
	Arrest = "QuestCopy.Board.Arrest",
	Alarm = "QuestCopy.Board.Alarm",
}
local BOARD_FAIL: { [string]: string } = {
	ExtractItem = "QuestCopy.Fail.LostItem",
	ExtractFrom = "QuestCopy.Fail.ThisRun",
	Survive = "QuestCopy.Fail.ThisRun",
	ExtractCondition = "QuestCopy.Fail.ExtractOnly",
	FindInRun = "QuestCopy.Fail.ThisRun",
	GhostTour = "QuestCopy.Fail.GhostTour",
}

local function boardCopy(def: Quests.QuestDef): Copy
	local task = def.task
	local item = task.item and Items[task.item]
	local enemy = task.enemy and (Guards :: any)[task.enemy]
	local building = task.building and (MapBuildings :: any)[task.building]
	local giver = Quests.Givers[def.giver]
	local values = {
		item = if item then item.displayName else (task.item or ""),
		container = containerName(task.lootIn or task.container),
		count = task.count or 1,
		seconds = task.seconds or 60,
		building = if building then building.displayName else (task.building or ""),
		condition = task.condition or "",
		enemy = if enemy then enemy.displayName else (task.enemy or ""),
		pool = string.lower(task.pool or ""),
		giver = if giver then giver.displayName else def.giver,
	}
	local summaryKey = BOARD_TASK[task.kind]
	local summary = if def.retiredBy
		then Text.get("QuestCopy.Retired")
		elseif summaryKey then Text.format(summaryKey, values)
		else sentence(def.description)
	local requirements: { string } = {}
	if def.police then
		table.insert(requirements, Text.get("QuestCopy.Req.Police"))
	end
	if def.remediation then
		table.insert(requirements, Text.get("QuestCopy.Req.Remediation"))
	end
	if task.kind == "GhostTour" then
		table.insert(requirements, Text.get("QuestCopy.Req.Lawful"))
	end
	local finish = if task.kind == "TurnIn"
		then Text.format("QuestCopy.Finish.HandIn", { giver = values.giver })
		else Text.get("QuestCopy.Finish.Automatic")
	return {
		id = def.id,
		family = "Board",
		title = def.displayName,
		summary = summary,
		where = if task.kind == "TurnIn"
			then Text.get("QuestCopy.Where.Tavern")
			else regionNames.H or Text.get("QuestCopy.Where.Unknown"),
		tier = if def.police or def.remediation then "Advanced" else "Introductory",
		requirements = requirements,
		after = {},
		steps = { summary },
		finish = finish,
		failure = Text.format(BOARD_FAIL[task.kind] or "QuestCopy.Fail.Kept", values),
		clue = nil,
		story = { offer = def.description },
		lines = lines(def.description, Text.get("QuestCopy.Line.Thanks")),
		auto = if task.kind == "TurnIn"
			then Text.format("QuestCopy.Auto.Stash", values)
			else Text.get("QuestCopy.Auto.AfterAccept"),
	}
end

-- 0.4.2 catalogue quests ----------------------------------------------------

local CATALOG_TIER: { [string]: string } = {
	tutorial = "Introductory",
	main = "Regional",
	side = "Optional",
	merchant = "Optional",
	contract = "Optional",
	hidden = "Optional",
	watch = "Advanced",
	hand = "Advanced",
}
local PROFESSION_KINDS: { [string]: boolean } = { craft = true, gather = true, repair = true, restore = true }
-- kinds whose authored playerText doubles the verb ("Discover follow ..."): use the target
local TARGET_KINDS: { [string]: boolean } =
	{ practice = true, transfer = true, extract = true, restore = true, discover = true, solve = true, assist = true }

local function recoveryKey(text: string?): string
	local t = string.lower(text or "")
	if string.find(t, "reissue", 1, true) then
		return "QuestCopy.Fail.Reissue"
	elseif string.find(t, "spawn", 1, true) then
		return "QuestCopy.Fail.Respawn"
	elseif string.find(t, "checkpoint", 1, true) then
		return "QuestCopy.Fail.Checkpoint"
	elseif string.find(t, "window", 1, true) then
		return "QuestCopy.Fail.Window"
	end
	return "QuestCopy.Fail.Kept"
end

local function catalogCopy(def: any): Copy
	local objective = def.objective or {}
	local where = whereOf(def.location, def.region)
	local summary = if TARGET_KINDS[objective.kind] and type(objective.target) == "string"
		then sentence(objective.target)
		else sentence(def.playerText or def.title)
	local steps: { string } = {}
	for _, requirement in objective.requirements or {} do
		if type(requirement.label) == "string" then
			table.insert(steps, sentence(requirement.label))
		end
	end
	if #steps == 0 then
		steps = { summary }
	end
	local requirements: { string } = {}
	local activation = def.activation or {}
	if type(activation.minimumWizardLevel) == "number" then
		table.insert(requirements, Text.format("QuestCopy.Req.Level", { level = activation.minimumWizardLevel }))
	end
	if type(activation.minimumAscensionRank) == "number" then
		table.insert(requirements, Text.format("QuestCopy.Req.Ascension", { rank = activation.minimumAscensionRank }))
	end
	local region = Regions.ById[def.region]
	if region and region.minLevel > 1 then
		table.insert(
			requirements,
			Text.format("QuestCopy.Req.Region", { region = region.displayName, level = region.minLevel })
		)
	end
	if def.category == "watch" then
		table.insert(requirements, Text.get("QuestCopy.Req.Police"))
	end
	local after: { After } = {}
	for _, id in def.prerequisites or {} do
		table.insert(after, afterOf(id))
	end
	local giver = npcName(def.giver)
	local clue: string? = nil
	if def.secret or def.category == "hidden" then
		clue = Text.get("QuestCopy.Clue.Secret") -- never the solution (PX02-38)
	elseif type(def.hint) == "string" and def.hint ~= "" then
		clue = sentence((string.gsub(def.hint, "Check TAVERN", Text.get("QuestCopy.CheckTavern"))))
	end
	local dialogue = def.dialogue or {}
	local tier = if PROFESSION_KINDS[objective.kind] and def.category == "side"
		then "Profession"
		else CATALOG_TIER[def.category] or "Optional"
	return {
		id = def.id,
		family = "Catalog",
		title = def.title,
		summary = summary,
		where = where,
		tier = tier,
		requirements = requirements,
		after = after,
		steps = steps,
		finish = Text.format("QuestCopy.Finish.Return", { giver = giver, where = where }),
		failure = Text.format(recoveryKey(def.recovery), { giver = giver }),
		clue = clue,
		story = { offer = dialogue.offer, turnIn = dialogue.turnIn, lore = (Catalog.Regions[def.region] or {}).lore },
		lines = lines(dialogue.offer or summary, dialogue.turnIn or Text.get("QuestCopy.Line.Thanks")),
		auto = nil,
	}
end

-- 0.47 district quests --------------------------------------------------------

local function districtCopy(def: any): Copy
	local where = whereOf(def.district, def.region)
	local steps: { string } = {}
	for _, step in def.steps do
		table.insert(steps, sentence(step.label))
	end
	local summary = steps[1] or sentence(def.title)
	if #steps > 1 then
		summary = Text.format("QuestCopy.District.Steps", { first = summary, more = #steps - 1 })
	end
	local requirements: { string } = {}
	if def.path then
		local path = (Paths :: any).ById and (Paths :: any).ById[def.path]
		table.insert(
			requirements,
			Text.format("QuestCopy.Req.Path", {
				path = if path and path.displayName then path.displayName else def.path,
				level = def.pathLevel or 1,
			})
		)
	end
	if def.legalOnly then
		table.insert(requirements, Text.get("QuestCopy.Req.Lawful"))
	end
	if def.cooperative then
		table.insert(requirements, Text.get("QuestCopy.Req.Together"))
	end
	local region = Regions.ById[def.region]
	if region and region.minLevel > 1 then
		table.insert(
			requirements,
			Text.format("QuestCopy.Req.Region", { region = region.displayName, level = region.minLevel })
		)
	end
	local after: { After } = {}
	for _, id in def.prerequisites or {} do
		table.insert(after, afterOf(id))
	end
	local tier = if def.kind == "Path"
		then "Advanced"
		elseif def.kind == "Region" or def.kind == "Finale" then "Regional"
		else "Optional"
	return {
		id = def.id,
		family = "District",
		title = def.title,
		summary = summary,
		where = where,
		tier = tier,
		requirements = requirements,
		after = after,
		steps = steps,
		finish = Text.format("QuestCopy.Finish.Desk", { giver = def.giverName, where = where }),
		failure = Text.get("QuestCopy.Fail.Steps"),
		clue = if def.secrets and #def.secrets > 0 then Text.get("QuestCopy.Clue.Secret") else nil,
		story = { offer = def.offer, turnIn = def.turnIn, lore = def.lore },
		lines = lines(def.offer, def.turnIn),
		auto = nil,
	}
end

-- Public --------------------------------------------------------------------

local cache: { [string]: Copy } = {}

-- The copy of one quest id (any family), or nil for an unknown id.
function QuestCopy.of(id: string): Copy?
	local cached = cache[id]
	if cached then
		return cached
	end
	local copy: Copy? = nil
	local board = Quests.ById[id]
	if board then
		copy = boardCopy(board)
	elseif Catalog.Quests[id] then
		copy = catalogCopy(Catalog.Quests[id])
	elseif Quests047.ById[id] then
		copy = districtCopy(Quests047.ById[id])
	end
	if copy then
		cache[id] = copy
	end
	return copy
end

-- Every quest id the copy covers (tests: "every quest id has a summary").
function QuestCopy.ids(): { string }
	local out: { string } = {}
	for _, def in Quests.List do
		table.insert(out, def.id)
	end
	for id in Catalog.Quests do
		table.insert(out, id)
	end
	for _, def in Quests047.List do
		table.insert(out, def.id)
	end
	table.sort(out)
	return out
end

-- The dialogue line that fits the player's state (PX02-33): an offer before
-- accepting, progress while active, ready when every step is done, thanks after.
function QuestCopy.line(copy: Copy, state: string, done: number?, total: number?, nextStep: string?): string
	if state == "done" then
		return copy.lines.done
	elseif state == "ready" then
		return copy.lines.ready
	elseif state == "active" then
		return Text.format("QuestCopy.Line.ProgressOf", {
			done = done or 0,
			total = total or #copy.steps,
			next = nextStep or copy.steps[math.min(#copy.steps, (done or 0) + 1)] or copy.summary,
		})
	end
	return copy.lines.offer
end

return table.freeze(QuestCopy)
