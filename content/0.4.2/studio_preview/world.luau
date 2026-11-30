--!strict
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Registry = require("./asset_registry")
local data = serde.decode("json", fs.readFile("world.json"))
local Instance, Vector3, Color3 = roblox.Instance, roblox.Vector3, roblox.Color3
local root = Instance.new("Model")
root.Name = "AetheriaPreview"
root:SetAttribute("AuthoredRegionId", data.id)
root:SetAttribute("PreviewCoordinates", true)

local function vec(row)
	return Vector3.new(row[1], row[2], row[3])
end

local function part(parent, name, id, center, size, color, collide)
	local value = Instance.new("Part")
	value.Name = name
	value.Anchored = true
	value.CanCollide = collide
	value.CanTouch = false
	value.Position = center
	value.Size = size
	value.Color = Color3.fromRGB(color[1], color[2], color[3])
	Registry.assign(id, value)
	value.Parent = parent
	return value
end

local function label(value, text)
	local sign = Instance.new("BillboardGui")
	sign.Size = roblox.UDim2.fromOffset(180, 30)
	sign.StudsOffset = Vector3.new(0, 3, 0)
	sign.MaxDistance = 55
	sign.Parent = value
	local title = Instance.new("TextLabel")
	title.Size = roblox.UDim2.fromScale(1, 1)
	title.BackgroundTransparency = 0.2
	title.Text = text
	title.TextScaled = true
	title.Parent = sign
end

local districts = {}
for _, district in data.map do
	districts[district.id] = district.name
end
for _, row in data.parts do
	local road = row.kind == "publicRoad"
	local bridge = road
		and row.districtIds
		and row.districtIds[1] == data.id .. ".D01"
		and row.districtIds[2] == data.id .. ".D02"
	local value = part(
		root,
		row.districtId or row.kind,
		if bridge then "world.bridge" elseif road then "world.road" else "world.terrain",
		vec(row.center),
		vec(row.size),
		if bridge then { 135, 108, 76 } elseif road then { 134, 126, 113 } else { 105, 124, 96 },
		true
	)
	if row.districtId then
		value:SetAttribute("AuthoredId", row.districtId)
		local sign = part(
			root,
			"District sign",
			"marker.anchor",
			value.Position + Vector3.new(9, 2, 0),
			Vector3.new(1, 2, 1),
			{ 190, 190, 185 },
			false
		)
		label(sign, districts[row.districtId])
	end
end

for _, room in data.interiors do
	local building = Instance.new("Model")
	building.Name = room.label
	building:SetAttribute("AuthoredSiteId", room.districtId)
	building.Parent = root
	local center, size = vec(room.floorCenter), vec(room.floorSize)
	local w, d = size.X, size.Z
	local wall = { 175, 171, 160 }
	local opening = 7
	part(building, "Floor", "building.floor", center - Vector3.new(0, 0.65, 0), size, { 150, 140, 123 }, true)
	-- Entrance faces the south district road. Preserve a wide central opening.
	for _, direction in { -1, 1 } do
		part(
			building,
			"Side",
			"building.wall",
			center + Vector3.new(direction * w / 2, 4, 0),
			Vector3.new(1, 8, d),
			wall,
			true
		)
		local shoulder = (w - opening) / 2
		part(
			building,
			"Front",
			"building.wall",
			center + Vector3.new(direction * (opening + shoulder) / 2, 4, -d / 2),
			Vector3.new(shoulder, 8, 1),
			wall,
			true
		)
	end
	part(building, "Back", "building.wall", center + Vector3.new(0, 4, d / 2), Vector3.new(w, 8, 1), wall, true)
	part(
		building,
		"Roof",
		"building.roof",
		center + Vector3.new(0, 8, 0),
		Vector3.new(w + 2, 1, d + 2),
		{ 125, 115, 106 },
		true
	)
	local entry = part(
		building,
		"Service sign",
		"marker.anchor",
		center + Vector3.new(0, 1, -d / 2 - 1),
		Vector3.new(1, 1, 1),
		wall,
		false
	)
	label(entry, room.label)
end

for i = 1, 4 do
	part(
		root,
		"Preview step " .. i,
		"world.stair",
		Vector3.new(30 + i * 2, i * 0.25, -10),
		Vector3.new(2, i * 0.5, 8),
		{ 160, 155, 142 },
		true
	)
end

local markerVisual = {
	container = "prop.container",
	npc = "actor.npc",
	enemies = "actor.enemy",
	gate = "marker.gate",
	secret = "marker.secret",
}
local colors = {
	container = { 183, 135, 88 },
	npc = { 120, 200, 191 },
	enemies = { 195, 105, 95 },
	gate = { 130, 178, 243 },
	secret = { 195, 164, 230 },
}
for _, row in data.markers do
	local size = if row.kind == "gate"
		then Vector3.new(2, 5, 2)
		elseif row.kind == "npc" then Vector3.new(2, 4, 2)
		elseif row.kind == "secret" then Vector3.new(1, 1, 1)
		else Vector3.new(1.4, 1.4, 1.4)
	local center = vec(row.position) + (if row.kind == "secret" then Vector3.new(0, 2, 0) else Vector3.zero)
	local visual = part(
		root,
		row.id,
		markerVisual[row.kind] or "marker.anchor",
		center,
		size,
		colors[row.kind] or { 225, 219, 172 },
		false
	)
	visual:SetAttribute("AuthoredId", row.id)
	visual:SetAttribute("PreviewKind", row.kind)
	for _, field in { "districtId", "workAnchor", "anchorId", "pool", "access" } do
		if row[field] then
			visual:SetAttribute(field, row[field])
		end
	end
	if row.kind == "gate" or row.kind == "npc" then
		label(visual, row.id)
	end
end

local samples = Instance.new("Folder")
samples.Name = "Visual registration examples"
samples.Parent = root
local wand = Instance.new("Model")
wand.Name = "Practice wand visual"
Registry.assign("equipment.wand", wand)
wand.Parent = samples
local handle =
	part(wand, "Handle", "marker.anchor", Vector3.new(20, 2, -8), Vector3.new(0.4, 0.4, 2), { 170, 128, 86 }, false)
for _, id in { "spell.origin", "spell.impact" } do
	local attachment = Instance.new("Attachment")
	attachment.Name = id
	Registry.assign(id, attachment)
	attachment.Parent = handle
end

local spawn = Instance.new("SpawnLocation")
spawn.Name = "Preview start"
spawn.Position = Vector3.new(0, 1, 0)
spawn.Size = Vector3.new(5, 1, 5)
spawn.Anchored = true
spawn.Neutral = true
spawn.Parent = root
fs.writeFile("world.rbxmx", roblox.serializeModel({ root }, true))
