--!strict
-- Reconcile static source without assigning runtime or migration identities.
local serde = require("@lune/serde")
local Runtime = require("../../tests/lib/Runtime")
Runtime.init("sourcemap.json")

local config = "ReplicatedStorage/Shared/Config/"
local layout = Runtime.require(config .. "Layouts/Hollowmere")
local loot = Runtime.require(config .. "LootTables")
local buildingTypes = Runtime.require(config .. "MapBuildings")
local quests = Runtime.require(config .. "Quests")

local function coordinates(at: Vector3): { number }
	return { at.X, at.Y, at.Z }
end

local sockets = {}
for buildingIndex, building in layout.buildings do
	assert(buildingTypes[building.type], building.type)
	for socketIndex, socket in building.containers do
		assert(loot.Containers[socket.type], socket.type)
		table.insert(sockets, {
			buildingIndex = buildingIndex,
			building = building.name,
			buildingType = building.type,
			buildingPosition = coordinates(building.at),
			facing = building.facing,
			socketIndex = socketIndex,
			localOffset = coordinates(socket.at),
			lootTable = socket.type,
			generatedPartName = socket.type .. tostring(socketIndex),
		})
	end
end

local gates = {}
for _, gate in layout.channels do
	table.insert(gates, {
		name = gate.name,
		position = coordinates(gate.at),
		hidden = gate.hidden == true,
		openEvery = gate.openEvery,
		openFor = gate.openFor,
	})
end

local questIds = {}
for id in quests.ById do
	table.insert(questIds, id)
end
table.sort(questIds)

print(serde.encode("json", { sockets = sockets, gates = gates, questIds = questIds }))
