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
function DeepRoute.abandon(state: State): boolean
	if state.status ~= "Active" and state.status ~= "Choice" then
		return false
	end
	state.status = "Stopped"
	state.progress = 0
	state.carrying = false
	return true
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
