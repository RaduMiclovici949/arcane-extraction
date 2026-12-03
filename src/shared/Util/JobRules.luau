--!strict
-- Timed crafting, research queues and the unified jobs overview (0.46 WP11:
-- M8.22, M8.27, FD42.58). Pure: CraftingService / ResearchService decide
-- with it, the Community Hall overview and the station windows show it.
--
-- Crafting: a recipe is ADVANCED (a timed job) when it's made at a home or
-- Community Hall facility and its tier has a TimedSeconds entry (T2/3/4 =
-- 1/5/15 min); everything else is instant. One job per facility.
-- Research: one runs; up to `researchQueues` lined up (the running one
-- included). When the running one ends the next queued one starts at that
-- moment, so a chain keeps going while the player is offline.

local Crafting = require(script.Parent.Parent.Config.Crafting)
local Research = require(script.Parent.Parent.Config.Research)
local Items = require(script.Parent.Parent.Config.Items)

export type CraftJob = { Recipe: string, EndsAt: number }
export type QueuedResearch = { Id: string, Seconds: number }
export type ResearchState = { Done: { string }, Active: { Id: string, EndsAt: number }?, Queue: { QueuedResearch }? }
export type Row = {
	kind: "Craft" | "Research",
	id: string, -- recipe id / research id
	label: string,
	place: string, -- facility name / "Arcane Library"
	facility: string?, -- crafting facility key (claim target)
	endsAt: number,
	state: "Ready" | "Running" | "Queued",
}

local JobRules = {}

function JobRules.recipeTier(recipe: Crafting.Recipe): number
	if recipe.tier then
		return recipe.tier
	end
	local output = Items[recipe.output]
	return if output and output.tier then output.tier else 1
end

-- Seconds an advanced craft takes (0 = instant).
function JobRules.craftSeconds(recipe: Crafting.Recipe): number
	if recipe.where == "Tavern" then
		return 0
	end
	return Crafting.TimedSeconds[JobRules.recipeTier(recipe)] or 0
end

function JobRules.isTimed(recipe: Crafting.Recipe): boolean
	return JobRules.craftSeconds(recipe) > 0
end

-- Why a new job can't start at this facility (nil = free).
function JobRules.facilityBusy(jobs: { [string]: CraftJob }, facility: string): string?
	return if jobs[facility]
		then `Your {Crafting.FacilityNames[facility] or facility} is busy. Claim its job first.`
		else nil
end

function JobRules.claimable(job: CraftJob?, now: number): boolean
	return job ~= nil and now >= job.EndsAt
end

-- Research queues this player has (1 free, +1 earned at QueueLevel, +1 bought).
function JobRules.researchQueues(level: number, ownedQueueEntitlements: number): number
	local queues = 1 + (if level >= Research.QueueLevel then 1 else 0) + (if ownedQueueEntitlements > 0 then 1 else 0)
	return math.min(queues, Research.MaxQueues)
end

-- Research jobs lined up now (the running one included).
function JobRules.researchLined(state: ResearchState): number
	return (if state.Active then 1 else 0) + #(state.Queue or {})
end

-- Why `id` can't be started or queued now (nil = it can).
function JobRules.researchBlocked(state: ResearchState, id: string, queues: number): string?
	if table.find(state.Done, id) then
		return "Already researched."
	end
	if state.Active and state.Active.Id == id then
		return "That's already being researched."
	end
	for _, queued in (state.Queue or {}) :: { QueuedResearch } do
		if queued.Id == id then
			return "That's already queued."
		end
	end
	if JobRules.researchLined(state) >= queues then
		return if queues >= Research.MaxQueues
			then "All research queues are full."
			else `All {queues} research queue(s) are full. More unlock at level {Research.QueueLevel} or in the shop.`
	end
	return nil
end

-- Finishes every research whose time is up and starts the next queued one
-- at the moment the previous ended (offline chains). Mutates; returns the
-- finished ids in order.
function JobRules.advanceResearch(state: ResearchState, now: number): { string }
	local finished: { string } = {}
	local queue = state.Queue or {}
	while state.Active and now >= state.Active.EndsAt do
		local active = state.Active :: { Id: string, EndsAt: number }
		if not table.find(state.Done, active.Id) then
			table.insert(state.Done, active.Id)
		end
		table.insert(finished, active.Id)
		local nextJob = table.remove(queue, 1)
		state.Active = if nextJob then { Id = nextJob.Id, EndsAt = active.EndsAt + nextJob.Seconds } else nil
	end
	return finished
end

local function recipeLabel(recipeId: string): string
	local recipe = Crafting.Recipes[recipeId]
	local output = recipe and Items[recipe.output]
	if not recipe or not output then
		return recipeId
	end
	return (if recipe.count > 1 then `{recipe.count}x ` else "") .. output.displayName
end
JobRules.recipeLabel = recipeLabel

-- FD42.58: every crafting job and research job in one list, ready first,
-- then by end time. `crafts` / `research` are the client views
-- (CraftJobs.jobs, HomeSnapshot.research).
function JobRules.overview(
	crafts: { [string]: { recipe: string, endsAt: number } },
	research: { active: { id: string, endsAt: number }?, queue: { { id: string, seconds: number } }? }?,
	now: number
): { Row }
	local rows: { Row } = {}
	for facility, job in crafts do
		table.insert(rows, {
			kind = "Craft",
			id = job.recipe,
			label = recipeLabel(job.recipe),
			place = Crafting.FacilityNames[facility] or facility,
			facility = facility,
			endsAt = job.endsAt,
			state = if now >= job.endsAt then "Ready" else "Running",
		})
	end
	if research and research.active then
		local at = research.active.endsAt
		local def = Research.ById[research.active.id]
		table.insert(rows, {
			kind = "Research",
			id = research.active.id,
			label = if def then def.displayName else research.active.id,
			place = "Arcane Library",
			endsAt = at,
			state = if now >= at then "Ready" else "Running",
		})
		for _, queued in (research.queue or {}) :: { { id: string, seconds: number } } do
			at += queued.seconds
			local qdef = Research.ById[queued.id]
			table.insert(rows, {
				kind = "Research",
				id = queued.id,
				label = if qdef then qdef.displayName else queued.id,
				place = "Arcane Library (queued)",
				endsAt = at,
				state = "Queued",
			})
		end
	end
	local rank = { Ready = 0, Running = 1, Queued = 2 }
	table.sort(rows, function(a, b)
		if rank[a.state] ~= rank[b.state] then
			return rank[a.state] < rank[b.state]
		end
		if a.endsAt ~= b.endsAt then
			return a.endsAt < b.endsAt
		end
		return a.id < b.id
	end)
	return rows
end

return JobRules
