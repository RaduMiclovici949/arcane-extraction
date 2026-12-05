--!strict
-- 0.48 WP03: the latest DiscoverySnapshot on the client (display + intent
-- only; DiscoveryService owns the record). No snapshot = Discovery048 is off,
-- so every 0.48 discovery surface (hint card, knowledge page, map layers,
-- quest copy panels) stays hidden and the 0.47 behaviour is unchanged.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DiscoveryRules = require(Shared.Util.DiscoveryRules)
local Net = require(Shared.Net)

local DiscoveryState = {}

export type Snapshot = {
	rev: number,
	mode: string,
	states: { [string]: number },
	live: { [string]: boolean },
	hint: string?,
	help: string?,
}

local latest: Snapshot? = nil
local listeners: { (Snapshot) -> () } = {}

Net.get("DiscoverySnapshot").OnClientEvent:Connect(function(snapshot: any)
	if type(snapshot) ~= "table" or type(snapshot.states) ~= "table" or type(snapshot.live) ~= "table" then
		return
	end
	latest = snapshot :: Snapshot
	for _, listener in listeners do
		task.spawn(listener, snapshot :: Snapshot)
	end
end)

-- True once the server said Discovery048 is on for this player.
function DiscoveryState.on(): boolean
	return latest ~= nil
end

function DiscoveryState.get(): Snapshot?
	return latest
end

function DiscoveryState.mode(): string
	return if latest then latest.mode else "Full"
end

function DiscoveryState.state(featureId: string): number
	return if latest then DiscoveryRules.state(latest.states, featureId) else 0
end

function DiscoveryState.live(featureId: string): boolean
	return latest ~= nil and (latest :: Snapshot).live[featureId] == true
end

function DiscoveryState.listen(listener: (Snapshot) -> ())
	table.insert(listeners, listener)
	if latest then
		task.spawn(listener, latest :: Snapshot)
	end
end

-- 0.48 WP03 quest copy (server Util/QuestCopy): QuestService sends each
-- quest's copy once per session inside QuestSnapshot.copy; kept here so the
-- quest window, the tracker and the menu read the same text.
local questCopies: { [string]: any } = {}
-- Idempotent; QuestController also calls it before drawing (handler order).
function DiscoveryState.absorbQuestSnapshot(snapshot: any)
	if type(snapshot) == "table" and type(snapshot.copy) == "table" then
		for id, copy in snapshot.copy do
			if type(id) == "string" and type(copy) == "table" then
				questCopies[id] = copy
			end
		end
	end
end
Net.get("QuestSnapshot").OnClientEvent:Connect(DiscoveryState.absorbQuestSnapshot)

function DiscoveryState.questCopy(id: string): any?
	return questCopies[id]
end

function DiscoveryState.request(action: string, arg: string?)
	if latest then
		Net.get("RequestDiscovery"):FireServer(action, arg)
	end
end

return DiscoveryState
