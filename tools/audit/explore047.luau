--!strict
-- 0.47 D03: writes the obstacles the exploration sites must not overlap to
-- JSON for tools/audit/explore047.py: the retained Hollowmere layout
-- (buildings, props, roads, landmarks, markers) and every part the real
-- Util/AuthoredWorld builds per region (rooms, storehouses, sockets, signs,
-- anchors, roads), as x/z boxes.
--   rojo sourcemap default.project.json -o sourcemap.json
--   lune run tools/audit/explore047 <out.json>   (a scratch path; not committed)
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Roblox = require("@lune/roblox")
local Runtime = require("../../tests/lib/Runtime")
local Services = require("../../tests/lib/Services")
Runtime.init("sourcemap.json")

local function conv(x: any): any
	if typeof(x) == "Vector3" then
		return { x.X, x.Y, x.Z }
	elseif type(x) == "table" then
		local t = {}
		for k, v in x do
			t[tostring(k)] = conv(v)
		end
		return t
	elseif typeof(x) == "Color3" or typeof(x) == "EnumItem" then
		return tostring(x)
	end
	return x
end

local layout = Runtime.require("ReplicatedStorage/Shared/Config/Layouts/Hollowmere")
local hollowmere: { [string]: any } = {}
for key, value in layout do
	if key ~= "buildings" then
		hollowmere[key] = conv(value)
	end
end
hollowmere.buildings = {}
for _, b in layout.buildings do
	table.insert(hollowmere.buildings, conv(b))
end

local regions: { [string]: any } = {}
for _, regionId in { "H", "S", "M", "A" } do
	local tags: { [string]: { any } } = {}
	if regionId == "H" then
		tags.Channel = {}
		for _, id in { "H.G1", "H.G3", "H.G6" } do
			local gate = Roblox.Instance.new("Part")
			gate:SetAttribute("GateId", id)
			table.insert(tags.Channel, gate)
		end
	end
	local env = Services.engine(Runtime, {
		CollectionService = {
			GetTagged = function(_, tag)
				return tags[tag] or {}
			end,
			AddTag = function(_, instance, tag)
				tags[tag] = tags[tag] or {}
				table.insert(tags[tag], instance)
			end,
		},
	})
	env.Instance = Roblox.Instance
	local World = Runtime.loadFresh("ServerScriptService/Server/Util/AuthoredWorld", env)
	local built = World.region(regionId)
	local parts = {}
	for _, p in built.root:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "District" then
			local cf, s = p.CFrame, p.Size
			local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
			for _, dx in { -1, 1 } do
				for _, dy in { -1, 1 } do
					for _, dz in { -1, 1 } do
						local w = cf * Roblox.Vector3.new(dx * s.X / 2, dy * s.Y / 2, dz * s.Z / 2)
						minX, maxX = math.min(minX, w.X), math.max(maxX, w.X)
						minZ, maxZ = math.min(minZ, w.Z), math.max(maxZ, w.Z)
					end
				end
			end
			table.insert(parts, { name = p.Name, minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ })
		end
	end
	local gates = {}
	for _, g in built.gates do
		table.insert(gates, { id = g.id, x = g.at.X, z = g.at.Z })
	end
	local centers = {}
	for _, def in Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog").Regions[regionId].districts do
		local c = World.districtCenter(def.id)
		centers[def.id] = { c.X, c.Z }
	end
	regions[regionId] = { parts = parts, gates = gates, centers = centers }
end

local out = assert(process.args[1], "usage: lune run tools/audit/explore047 <out.json>")
fs.writeFile(out, serde.encode("json", { hollowmere = hollowmere, regions = regions }))
print(`wrote exploration obstacles to {out}`)
