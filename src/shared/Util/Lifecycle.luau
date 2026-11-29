--!strict
-- Boot state of this server or client (0.25 WP2). Set only by
-- Shared/Util/Loader; everything else reads it.
--
--   "Booting"  -> modules are being loaded / Init / Start
--   "Ready"    -> every module started; gameplay may begin
--   "Degraded" -> (client only) an optional controller failed; the rest runs
--   "Failed"   -> a critical module failed; no gameplay (see init.server)
--
-- Services that must not act on players until the whole place is up (e.g.
-- DataService loading profiles) use Lifecycle.whenReady.

export type State = "Booting" | "Ready" | "Degraded" | "Failed"
export type Failure = { module: string, phase: string, message: string }

local Lifecycle = {}

local state: State = "Booting"
local failures: { Failure } = {}
local readyCallbacks: { () -> () } = {}
local failedCallbacks: { ({ Failure }) -> () } = {}

function Lifecycle.state(): State
	return state
end

function Lifecycle.isReady(): boolean
	return state == "Ready" or state == "Degraded"
end

-- A copy of the recorded failures.
function Lifecycle.failures(): { Failure }
	return table.clone(failures)
end

-- Runs `callback` once the place is Ready (or Degraded), immediately if it
-- already is. Never runs if boot Failed.
function Lifecycle.whenReady(callback: () -> ())
	if Lifecycle.isReady() then
		task.spawn(callback)
	elseif state == "Booting" then
		table.insert(readyCallbacks, callback)
	end
end

-- Runs `callback(failures)` if boot fails (immediately if it already has).
function Lifecycle.onFailed(callback: ({ Failure }) -> ())
	if state == "Failed" then
		task.spawn(callback, table.clone(failures))
	else
		table.insert(failedCallbacks, callback)
	end
end

-- Loader only.
function Lifecycle._record(failure: Failure)
	table.insert(failures, failure)
end

-- Loader only. Booting -> Ready | Degraded | Failed, once.
function Lifecycle._finish(final: State)
	assert(state == "Booting", `Lifecycle already finished as {state}`)
	state = final
	if final == "Failed" then
		for _, callback in failedCallbacks do
			task.spawn(callback, table.clone(failures))
		end
	else
		for _, callback in readyCallbacks do
			task.spawn(callback)
		end
	end
	table.clear(readyCallbacks)
	table.clear(failedCallbacks)
end

return Lifecycle
