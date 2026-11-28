--!strict
-- Wall-clock time for anything that runs in real time across sessions
-- (production gold, research timers). Always use Clock.now() for those, not
-- os.time() directly, so tests can fast-forward.
--
-- Studio only: a number attribute "DebugTimeOffset" on Workspace (seconds)
-- is added, so a test can skip hours without waiting. Ignored in live games.

local RunService = game:GetService("RunService")

local Clock = {}

local isStudio = RunService:IsStudio()

function Clock.now(): number
	if isStudio then
		local offset = workspace:GetAttribute("DebugTimeOffset")
		if typeof(offset) == "number" then
			return os.time() + offset
		end
	end
	return os.time()
end

return Clock
