--!strict
-- 0.47 B01 deep expeditions: the pure stage machine (DeepExpeditionService
-- owns the live state; Config/DeepExpeditions holds the 12 routes).
--
--   start   (at the first stage site, in a run, one route per run)
--     -> Active(stage 1)
--   act     (search / repair x N / take + deliver / defeat) completes the stage
--     -> Choice (more stages) | Done (last stage)
--   advance (Choice -> Active(next stage): "go deeper for more route credit")
--   abandon (Active/Choice -> Stopped; cleared stages stay as credit)
--   settle  (run end) -> the stage receipts to pay, ONLY when the outcome is
--           "Extracted"; any other outcome (death, arrest, safe return)
--           loses the uncashed credit.
--
-- Normal extraction is always available: extracting at any status simply
-- settles the cleared stages. Nothing here grants anything; the service pays
-- each cleared stage once through ReceiptService (key = DeepRoute.receiptKey).

local DeepExpeditions = require(game:GetService("ReplicatedStorage").Shared.Config.DeepExpeditions)

local DeepRoute = {}

export type Status = "Active" | "Choice" | "Done" | "Stopped" | "Lost" | "Settled"
export type State = {
	routeId: string,
	stage: number, -- the stage being worked on (or just cleared, in Choice/Done)
	cleared: number, -- stages completed (= uncashed route credit)
	status: Status,
	progress: number, -- repair holds done on the current stage
	carrying: boolean, -- deliver: the piece has been picked up
	startedAt: number,
	-- 0.49 (F10): the status a paused route returns to ("Active" | "Choice")
	resumeTo: Status?,
}
-- Config/DeepExpeditions routes (only these fields are read here).
export type RouteDef = { id: string, region: string, stages: { any } }

-- What a stage action can be (the service maps prompts / kills to these).
export type Action = "search" | "repair" | "take" | "deliver" | "kill"

-- Can `player` opt into `route` now? `ctx` comes from live services.
function DeepRoute.canStart(
	route: RouteDef?,
	ctx: {
		enabled: boolean,
		inRun: boolean,
		police: boolean,
		regionId: string?,
		startedThisRun: number,
		perRun: number,
	}
): (boolean, string?)
	if not ctx.enabled then
		return false, "disabled"
	elseif not route then
		return false, "unknown route"
	elseif not ctx.inRun then
		return false, "not in a run"
	elseif ctx.police then
		return false, "on duty"
	elseif ctx.regionId ~= route.region then
		return false, "wrong region"
	elseif ctx.startedThisRun >= ctx.perRun then
		return false, "already this run"
	end
	return true, nil
end

function DeepRoute.new(routeId: string, now: number): State
	return {
		routeId = routeId,
		stage = 1,
		cleared = 0,
		status = "Active",
		progress = 0,
		carrying = false,
		startedAt = now,
	}
end

-- Applies one stage action. Returns true when it completed the stage (the
-- state moves to Choice or Done). Wrong actions change nothing.
function DeepRoute.act(state: State, route: RouteDef, action: Action, repairHolds: number): boolean
	if state.status ~= "Active" then
		return false
	end
	local def = route.stages[state.stage]
	if not def then
		return false
	end
	local kind = def.interaction
	-- the action that finishes each kind of stage (deliver also needs "take")
	local finishing: { [string]: Action } =
		{ search = "search", repair = "repair", deliver = "deliver", defeat = "kill" }
	local complete = false
	if kind == "deliver" and action == "take" then
		state.carrying = true
	elseif finishing[kind] == action then
		if kind == "repair" then
			state.progress += 1
			complete = state.progress >= repairHolds
		else
			complete = kind ~= "deliver" or state.carrying
		end
	end
	if complete then
		state.cleared = state.stage
		state.progress = 0
		state.carrying = false
		state.status = if state.stage >= #route.stages then "Done" else "Choice"
	end
	return complete
end

-- "Continue deeper": only from Choice. Returns true if it moved on.
function DeepRoute.advance(state: State, route: RouteDef): boolean
	if state.status ~= "Choice" or state.stage >= #route.stages then
		return false
	end
	state.stage += 1
	state.status = "Active"
	state.progress = 0
	state.carrying = false
	return true
end

-- Stop going deeper. The current stage's partial progress is dropped; cleared
-- stages stay as credit that a successful extraction pays.
-- 0.49 (F10): a stop is a pause: `resume` takes the route back up where it
-- stood (the stage's partial progress stays dropped). Still one route per run.
function DeepRoute.abandon(state: State): boolean
	if state.status ~= "Active" and state.status ~= "Choice" then
		return false
	end
	state.resumeTo = state.status
	state.status = "Stopped"
	state.progress = 0
	state.carrying = false
	return true
end

-- 0.49 (F10): Stopped -> the status it was paused from. Returns true if it resumed.
function DeepRoute.resume(state: State): boolean
	if state.status ~= "Stopped" then
		return false
	end
	state.status = state.resumeTo or "Active"
	state.resumeTo = nil
	return true
end

-- 0.49 (F9): what the player does next on this route, for the panel and the
-- pointer. kind = "repair" | "search" | "take" | "deliver" | "defeat" |
-- "next" (go deeper: the next stage's site) | nil (nothing to do: done /
-- stopped / settled). `anchor` = the catalog anchor of that site.
function DeepRoute.nextAction(state: State, route: { stages: { any } }): (string?, string?, number)
	local stage = route.stages[state.stage]
	if not stage then
		return nil, nil, state.stage
	end
	if state.status == "Choice" then
		local nextStage = route.stages[state.stage + 1]
		return if nextStage then "next" else nil, if nextStage then nextStage.anchor else nil, state.stage + 1
	elseif state.status ~= "Active" then
		return nil, nil, state.stage
	end
	local kind = stage.interaction
	if kind == "deliver" then
		if state.carrying then
			return "deliver", stage.deliverTo, state.stage
		end
		return "take", stage.anchor, state.stage
	end
	return kind, if kind == "defeat" then nil else stage.anchor, state.stage
end

-- The receipt that pays one cleared stage of one run. Unique per run (the run
-- id is a server GUID) and per stage (the bible stage receipt id).
function DeepRoute.receiptKey(runId: string, stageReceipt: string): string
	return `{DeepExpeditions.ReceiptPrefix}{runId}:{stageReceipt}`
end

-- Run end. Returns the stage indexes to pay (cleared stages, in order) for an
-- "Extracted" outcome; anything else loses the credit. The state is finished
-- either way (Settled / Lost) so it can never pay twice.
function DeepRoute.settle(state: State, outcome: string): { number }
	if state.status == "Settled" or state.status == "Lost" then
		return {}
	end
	if outcome ~= "Extracted" then
		state.status = "Lost"
		return {}
	end
	local pay: { number } = {}
	for index = 1, state.cleared do
		table.insert(pay, index)
	end
	state.status = "Settled"
	return pay
end

-- The local hazard of a stage escalates with the stage index.
function DeepRoute.hazard(
	config: { damage: { number }, period: { number }, radius: { number } },
	stage: number
): { damage: number, period: number, radius: number }
	local function at(list: { number }): number
		return list[math.clamp(stage, 1, #list)]
	end
	return { damage = at(config.damage), period = at(config.period), radius = at(config.radius) }
end

return DeepRoute
