--!strict
-- 0.47 B02: writes the live loot sockets (tests/lib/Sockets: retained
-- Hollowmere layout + authored districts, as the runtime builds them), the
-- district pools, socket archetypes and acquisition sources to JSON for
-- tools/audit/sockets047.py.
--   rojo sourcemap default.project.json -o sourcemap.json
--   lune run tools/audit/sockets047 <out.json>   (a scratch path; not committed)
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Runtime = require("../../tests/lib/Runtime")
local Sockets = require("../../tests/lib/Sockets")
Runtime.init("sourcemap.json")

local LootTables = Runtime.require("ReplicatedStorage/Shared/Config/LootTables")
local Sources = Runtime.require("ReplicatedStorage/Shared/Config/AcquisitionSources")
local sockets = Sockets.enumerate(Runtime)
local types = {}
for id in LootTables.Containers do
	table.insert(types, id)
end
table.sort(types)
local pools = {}
for id, pool in LootTables.DistrictPools do
	pools[id] = { kind = pool.kind, themes = pool.themes, empty = pool.empty }
end
local sources = {}
for _, source in Sources.Sources do
	table.insert(sources, {
		id = source.id,
		family = source.family,
		trigger = source.trigger,
		socket = source.socket,
		status = source.status,
		owner = source.owner,
		chance = source.chance,
	})
end
local out = assert(process.args[1], "usage: lune run tools/audit/sockets047 <out.json>")
fs.writeFile(
	out,
	serde.encode("json", {
		sockets = sockets,
		containerTypes = types,
		districtPools = pools,
		socketArchetypes = LootTables.SocketArchetypes,
		acquisitionSources = sources,
	})
)
print(`wrote {#sockets} live sockets to {out}`)
