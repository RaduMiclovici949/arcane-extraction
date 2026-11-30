--!strict
-- Runs the required steps of a run's settlement (0.25 WP4). Pure (tested).
-- RaidService calls it once per run end, synchronously, right after the core
-- settlement (items, gold, stats, trophies) and before any observer or travel.
--
-- Each step must not yield (it is changing the same save in the same frame).
-- A step that errors or yields is reported; the other steps still run, so one
-- broken step can't block the rest. Returns the problems for logging.

export type Step = { name: string, fn: (...any) -> (), refresh: ((Player) -> ())? }
export type Problem = { step: string, problem: string }

local Settlement = {}

function Settlement.run(steps: { Step }, ...: any): { Problem }
	local problems: { Problem } = {}
	for _, step in steps do
		local thread = coroutine.create(step.fn)
		local ok, err = coroutine.resume(thread, ...)
		if not ok then
			table.insert(problems, { step = step.name, problem = tostring(err) })
		elseif coroutine.status(thread) ~= "dead" then
			if task then
				pcall(task.cancel, thread) -- it must never resume and change data later
			end
			table.insert(problems, { step = step.name, problem = "yielded (settlement steps must not yield)" })
		end
	end
	return problems
end

return Settlement
