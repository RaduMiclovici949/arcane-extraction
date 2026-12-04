--!strict
-- Path journeys (0.47 G01, GDE-G06 "a substantial thematic questline for each
-- of the 12 Paths"; Config/Identity047). Pure, unit-tested. Optional: every
-- step reads a fact another owner already records and verifies; nothing here
-- is a new objective, a new save field or a client claim.
--
-- Steps of the journey of Path P, in order:
--   1 path_owned  P is the active Path or an unlocked one (IdentityService)
--   2 research    P's Field Notes research is in Research.Done (F research;
--                 it reveals the Oath in the Grimoire)
--   3 path_level  P's mastery reaches 10 (its own XP, active or stored)
--   4 path_level  P's mastery reaches 25 (the Oath's requirement)
--   5 quest       the Oath's district story prerequisite is in Quests.Done
--   6 quest       GDE.Quest.Path.P, the Grandmaster Oath, is in Quests.Done
-- Reward: the bible title "<P> Grandmaster", paid once by IdentityService
-- (receipt pathjourney:<P> + the permanent marker unlock PathJourney_<P>).
-- Power 0. A quest in Quests.Active never counts; a pruned receipt never
-- re-pays because the marker stays.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Shared.Config
local Paths = require(Config.Paths)
local Research047 = require(Config.Research047)
local Quests047 = require(Config.Quests047)
local Identity047 = require(Config.Identity047)
local ActionXp = require(script.Parent.ActionXp)

local PathJourneys = {}

export type Step = { kind: string, target: string?, level: number? }
export type Journey = { id: string, path: string, title: string, steps: { Step } }

local function fieldNotesOf(pathId: string): string?
	local quest = `GDE.Quest.Path.{pathId}`
	for _, entry in (Research047 :: any).List do
		local unlock = entry.unlock
		if type(unlock) == "table" and unlock.kind == "grimoire_entry" and unlock.target == quest then
			return entry.id
		end
	end
	return nil
end

local list: { Journey } = {}
local byId: { [string]: Journey } = {}
local byPath: { [string]: Journey } = {}
for _, path in Paths.List do
	local oath = `GDE.Quest.Path.{path.id}`
	local quest = (Quests047 :: any).ById[oath]
	local steps: { Step } = { { kind = "path_owned" } }
	table.insert(steps, { kind = "research", target = fieldNotesOf(path.id) })
	for _, level in Identity047.Journeys.Levels do
		table.insert(steps, { kind = "path_level", level = level })
	end
	if quest and quest.prerequisites and quest.prerequisites[1] then
		table.insert(steps, { kind = "quest", target = quest.prerequisites[1] })
	end
	table.insert(steps, { kind = "quest", target = oath })
	local journey: Journey = {
		id = `PathJourney.{path.id}`,
		path = path.id,
		title = `TitlePath{path.id}Grandmaster`,
		steps = steps,
	}
	table.insert(list, journey)
	byId[journey.id] = journey
	byPath[path.id] = journey
end

PathJourneys.List = list
PathJourneys.ById = byId
PathJourneys.ByPath = byPath

function PathJourneys.receipt(journey: Journey): string
	return `pathjourney:{journey.path}`
end

function PathJourneys.marker(journey: Journey): string
	return `PathJourney_{journey.path}`
end

-- Mastery level of an owned Path (0 = not owned).
function PathJourneys.pathLevel(identity: any, pathId: string): number
	if type(identity) ~= "table" then
		return 0
	end
	if identity.Path == pathId and identity.PathChosen then
		return ActionXp.pathLevel(identity.PathXP)
	end
	local stored = type(identity.Paths) == "table" and identity.Paths[pathId] or nil
	return if type(stored) == "number" then ActionXp.pathLevel(stored) else 0
end

function PathJourneys.stepDone(data: any, journey: Journey, step: Step): boolean
	local identity = data.Identity
	if step.kind == "path_owned" then
		return PathJourneys.pathLevel(identity, journey.path) > 0
	elseif step.kind == "path_level" then
		return PathJourneys.pathLevel(identity, journey.path) >= (step.level or math.huge)
	elseif step.kind == "research" then
		local done = type(data.Research) == "table" and data.Research.Done or nil
		return step.target ~= nil and type(done) == "table" and table.find(done, step.target) ~= nil
	elseif step.kind == "quest" then
		local quests = data.Quests
		return step.target ~= nil
			and type(quests) == "table"
			and type(quests.Done) == "table"
			and quests.Done[step.target] ~= nil
	end
	return false
end

function PathJourneys.progress(data: any, journey: Journey): (number, number)
	local done = 0
	for _, step in journey.steps do
		if PathJourneys.stepDone(data, journey, step) then
			done += 1
		end
	end
	return done, #journey.steps
end

function PathJourneys.paid(data: any, journey: Journey): boolean
	return type(data.Unlocks) == "table" and data.Unlocks[PathJourneys.marker(journey)] == true
end

-- Completed journeys whose title isn't paid yet.
function PathJourneys.due(data: any): { Journey }
	local due = {}
	for _, journey in list do
		local done, total = PathJourneys.progress(data, journey)
		if done == total and not PathJourneys.paid(data, journey) then
			table.insert(due, journey)
		end
	end
	return due
end

return PathJourneys
