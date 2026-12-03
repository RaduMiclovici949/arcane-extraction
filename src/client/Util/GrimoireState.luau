--!strict
-- The player's latest GrimoireSnapshot (0.46 M9.7; GrimoireService sends it
-- on load and after every change). One listener for every reader (Menu
-- Grimoire tab, item inspection in StashWindow), so none misses the first
-- snapshot. Display only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)

local GrimoireState = {}

local latest: any = nil
local requested = false
local listeners: { (any) -> () } = {}

Net.get("GrimoireSnapshot").OnClientEvent:Connect(function(snapshot: any)
	if type(snapshot) ~= "table" then
		return
	end
	latest = snapshot
	for _, listener in listeners do
		task.spawn(listener, snapshot)
	end
end)

-- The latest snapshot, or nil before the first one (asks the server once).
function GrimoireState.get(): any
	if latest == nil and not requested then
		requested = true
		Net.get("RequestGrimoire"):FireServer()
	end
	return latest
end

-- Entry states (key -> false Discovered / true Catalogued).
function GrimoireState.entries(): { [string]: boolean }
	local snapshot = GrimoireState.get()
	return if snapshot and type(snapshot.entries) == "table" then snapshot.entries else {}
end

function GrimoireState.refresh()
	Net.get("RequestGrimoire"):FireServer()
end

function GrimoireState.onChanged(listener: (any) -> ())
	table.insert(listeners, listener)
	if latest ~= nil then
		task.spawn(listener, latest)
	end
end

return GrimoireState
