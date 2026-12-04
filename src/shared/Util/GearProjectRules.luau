--!strict
-- 0.47 C02: masterwork project rules (Config/GearProjects). Pure, shared by
-- GearProjectService and the client window. Every step is read from facts
-- the game already keeps (finished quests, stash, materials, gold, the
-- Workshop level), so a project needs no saved progress of its own.

local Config = script.Parent.Parent.Config
local Items = require(Config.Items)
local GearProjects = require(Config.GearProjects)

export type Facts = {
	questsDone: { [string]: any },
	stash: { any },
	materials: { [string]: number },
	gold: number,
	workshopLevel: number,
}
export type Step = { kind: string, done: boolean, have: number?, need: number? }
export type Status = {
	id: string,
	steps: { Step },
	base: string?, -- uid of the base item the craft would upgrade
	ready: boolean,
	blocked: string?, -- Config/Strings key: why the craft can't run now
}

local GearProjectRules = {}

-- Is this stash item a usable base for the project?
function GearProjectRules.isBase(project: GearProjects.Project, item: any): boolean
	return type(item) == "table" and item.id == project.base and not item.bound
end

-- The base item: the given uid if it qualifies, else the most enhanced one.
function GearProjectRules.baseOf(project: GearProjects.Project, stash: { any }, uid: string?): any?
	local best: any = nil
	for _, item in stash do
		if GearProjectRules.isBase(project, item) then
			if uid ~= nil then
				if item.uid == uid then
					return item
				end
			elseif not best or (item.e or 0) > (best.e or 0) then
				best = item
			end
		end
	end
	return best
end

-- Unbound trophies of the project's kind in the stash (what a craft can take).
function GearProjectRules.trophies(project: GearProjects.Project, stash: { any }): number
	local count = 0
	for _, item in stash do
		if item.id == project.trophy and not item.bound then
			count += 1
		end
	end
	return count
end

function GearProjectRules.status(project: GearProjects.Project, facts: Facts, baseUid: string?): Status
	local base = GearProjectRules.baseOf(project, facts.stash, baseUid)
	local trophies = GearProjectRules.trophies(project, facts.stash)
	local level = if base then base.e or 0 else 0
	local steps: { Step } = {
		{ kind = "Quest", done = facts.questsDone[project.quest] ~= nil },
		{ kind = "Trophy", done = trophies >= project.trophyCount, have = trophies, need = project.trophyCount },
		{ kind = "Enhance", done = base ~= nil and level >= project.level, have = level, need = project.level },
	}
	local blocked: string? = nil
	if not base then
		blocked = "GearProject.NeedsBase"
	elseif base.rs ~= nil then
		blocked = "GearProject.RemoveRunestone"
	elseif not steps[1].done then
		blocked = "GearProject.NeedsQuest"
	elseif not steps[2].done then
		blocked = "GearProject.NeedsTrophies"
	elseif not steps[3].done then
		blocked = "GearProject.NeedsEnhance"
	elseif facts.workshopLevel < project.workshopLevel then
		blocked = "GearProject.NeedsWorkshop"
	elseif facts.gold < project.gold then
		blocked = "GearProject.NeedsGold"
	else
		for name, count in project.materials do
			if (facts.materials[name] or 0) < count then
				blocked = "GearProject.NeedsMaterials"
			end
		end
	end
	table.insert(steps, { kind = "Craft", done = false })
	return {
		id = project.id,
		steps = steps,
		base = if base then base.uid else nil,
		ready = blocked == nil,
		blocked = blocked,
	}
end

-- The one InventoryService transaction of the craft step (pure: the
-- service checks `status` first; Transact re-checks everything it owns).
function GearProjectRules.transaction(project: GearProjects.Project, baseUid: string): any
	local output = Items[project.output]
	return {
		reason = `Masterwork:{project.id}`,
		spendGold = project.gold,
		takeMaterials = table.clone(project.materials),
		takeFromStash = { { templateId = project.trophy, count = project.trophyCount } },
		setFields = {
			uid = baseUid,
			fields = { id = project.output, tier = output.tier },
			clear = { "trait" },
		},
	}
end

return table.freeze(GearProjectRules)
