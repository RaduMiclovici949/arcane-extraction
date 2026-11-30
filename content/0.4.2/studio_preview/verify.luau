--!strict
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local Registry = require("./asset_registry")

local expected = {
	Hollowmere = 135,
	Silverport = 150,
	Moonspire = 165,
	["Astral Dominion"] = 180,
	Willowbrook = 0,
	Silvergrove = 0,
	Mooncrest = 0,
	Aetherhaven = 0,
}
local totals = { container = 0, gate = 0, npc = 0, enemies = 0, secret = 0 }
local directory = assert(process.args[1], "Pass the generated place directory")
for name, containerCount in expected do
	local place = roblox.deserializePlace(fs.readFile(directory .. "/" .. name .. ".rbxlx"))
	local containers, gates, spawns, clients = 0, 0, 0, 0
	local ids = {}
	for _, root in place:GetChildren() do
		local nodes = root:GetDescendants()
		table.insert(nodes, root)
		for _, object in nodes do
			local asset = object:GetAttribute("VisualAssetId")
			if type(asset) == "string" then
				Registry.validate(asset, object)
			end
			local id = object:GetAttribute("AuthoredId")
			if type(id) == "string" then
				assert(not ids[id], name .. ": duplicate authored ID " .. id)
				ids[id] = true
			end
			local kind = object:GetAttribute("PreviewKind")
			if type(kind) == "string" and totals[kind] ~= nil then
				totals[kind] += 1
				containers += if kind == "container" then 1 else 0
				gates += if kind == "gate" then 1 else 0
			end
			if object:IsA("SpawnLocation") then
				spawns += 1
			elseif object:IsA("LocalScript") then
				clients += 1
				assert(string.find(object.Source, "if not RunService:IsStudio()", 1, true))
				assert(not string.find(object.Source, "FireServer", 1, true))
				luau.compile(object.Source)
			elseif object:IsA("ModuleScript") then
				luau.compile(object.Source)
			else
				assert(not object:IsA("Script") and not object:IsA("RemoteEvent") and not object:IsA("RemoteFunction"))
			end
		end
	end
	assert(containers == containerCount and gates == (if containers > 0 then 7 else 0), name)
	assert(spawns == 1 and clients == 1, name)
	print(name .. ": serialized place, IDs, visual classes and scripts verified")
end
assert(totals.container == 630 and totals.gate == 28 and totals.enemies == 32 and totals.secret == 20)
print(
	string.format(
		"Totals: %d containers, %d gates, %d NPC work markers, %d enemies, %d secrets",
		totals.container,
		totals.gate,
		totals.npc,
		totals.enemies,
		totals.secret
	)
)

local source = roblox.Instance.new("Model")
local solid = roblox.Instance.new("Part")
solid.CanCollide = true
solid.Parent = source
local clone = Registry.cloneVisual("equipment.wand", source)
assert((clone:GetChildren()[1] :: BasePart).CanCollide == false and solid.CanCollide)
local scriptObject = roblox.Instance.new("Script")
scriptObject.Parent = source
assert(not pcall(Registry.cloneVisual, "equipment.wand", source))
assert(not pcall(Registry.validate, "missing.asset", solid))
assert(not pcall(Registry.validate, "spell.origin", solid))
print("Visual clone isolation and broken reference checks passed")
