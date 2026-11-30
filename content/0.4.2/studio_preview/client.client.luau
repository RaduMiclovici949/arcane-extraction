--!strict
local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end

local player = game:GetService("Players").LocalPlayer
local Views = require(script:WaitForChild("Views"))
local map = require(script:WaitForChild("MapData"))
local gui = Instance.new("ScreenGui")
gui.Name = "AetheriaLocalPreview"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local ink = Color3.fromRGB(236, 232, 222)
local panel = Color3.fromRGB(34, 40, 46)
local button = Color3.fromRGB(53, 64, 72)
local sections = {
	"Main",
	"Character",
	"Inventory",
	"Equipment",
	"Spellbook",
	"Journal",
	"Map",
	"Expedition",
	"Housing",
	"Grimoire",
	"Atlas",
	"HUD",
	"Settings",
	"Developer",
}
local page, search, sort = "Main", "", "name"
local locked, equipped, tracked, destination = false, false, false, map.districts[1].name
local compass, minimap, objectives, touchScale = true, true, true, 1
local minimized, useNarrow = false, false
local pending: (() -> ())? = nil
local promptText = ""
local render: () -> ()

local function text(parent, name, value, isButton)
	local node = if isButton then Instance.new("TextButton") else Instance.new("TextLabel")
	node.Name = name
	node.Text = value
	node.TextColor3 = ink
	node.TextSize = 16
	node.TextWrapped = true
	node.BackgroundColor3 = if isButton then button else panel
	node.Size = UDim2.new(1, -8, 0, if isButton then math.round(42 * touchScale) else 40)
	node.Parent = parent
	return node
end

local function action(parent, value, callback)
	local control = text(parent, value, value, true) :: TextButton
	control.Activated:Connect(callback)
end

local function confirm(message, callback)
	promptText, pending = message, callback
	render()
end

local function mapGrid(parent, interactive)
	local holder = Instance.new("Frame")
	holder.BackgroundColor3 = panel
	holder.Size = UDim2.new(1, -12, 0, 152)
	holder.Parent = parent
	for _, district in map.districts do
		local node = text(holder, district.id, district.name, interactive)
		node.Size = UDim2.new(0.19, 0, 0, 54)
		node.Position = UDim2.new(district.grid[1] / 5, 3, 0, 7 + district.grid[2] * 60)
		if interactive then
			(node :: TextButton).Activated:Connect(function()
				destination = district.name
				render()
			end)
		end
	end
end

local developer = {
	{ "Item and equipment grants", "Requires a Studio-only inventory owner grant adapter" },
	{ "Wizard level and Ascension", "Requires progression test setter and isolated profile reset owner" },
	{ "Lineage and Path", "Requires identity owner test adapter" },
	{ "Quest activation and progress", "Requires quest evidence and admission owner" },
	{ "Enemy and boss spawning", "Requires spawn and encounter owner" },
	{ "Event trigger", "Requires authorized event scheduler test adapter" },
	{ "Time and weather", "Requires world clock test adapter" },
	{ "Region and location travel", "Requires test-place travel adapter" },
	{ "Inventory conditions", "Requires inventory test adapter" },
	{ "Rewards and settlements", "Requires a read-only authorized receipt view" },
	{ "Initialize test profile", "Requires isolated synthetic profile owner" },
}
local selectedDev = 1

render = function()
	gui:ClearAllChildren()
	local main = Instance.new("Frame")
	main.Size = UDim2.fromScale(1, 1)
	main.BackgroundColor3 = panel
	main.Parent = gui
	if minimized then
		main.Size = UDim2.fromOffset(225, if minimap then 285 else 126)
		action(main, "Open preview menu", function()
			minimized = false
			render()
		end)
		if compass then
			local heading = text(main, "Compass", "North (preview grid)", false)
			heading.Position = UDim2.fromOffset(0, 44)
		end
		if objectives and tracked then
			local objective = text(main, "Tracked objective", "Survey the district | 0 / 1", false)
			objective.Position = UDim2.fromOffset(0, 81)
		end
		if minimap then
			local mini = Instance.new("Frame")
			mini.Position = UDim2.fromOffset(0, 124)
			mini.Size = UDim2.fromScale(1, 0.8)
			mini.Parent = main
			mapGrid(mini, false)
		end
		return
	end
	local camera = workspace.CurrentCamera
	local narrow = useNarrow or (camera ~= nil and camera.ViewportSize.X < 680)
	local nav = Instance.new("ScrollingFrame")
	nav.Size = if narrow then UDim2.new(1, 0, 0, 52) else UDim2.new(0, 180, 1, 0)
	nav.CanvasSize = if narrow then UDim2.fromOffset(#sections * 106, 0) else UDim2.fromOffset(0, #sections * 43)
	nav.BackgroundColor3 = panel
	nav.Parent = main
	for i, name in sections do
		local tab = text(nav, name, name, true) :: TextButton
		tab.Position = if narrow then UDim2.fromOffset((i - 1) * 106, 0) else UDim2.fromOffset(4, (i - 1) * 43)
		tab.Size = if narrow then UDim2.fromOffset(103, 44) else UDim2.fromOffset(166, 40)
		tab.Activated:Connect(function()
			page = name
			render()
		end)
	end
	local body = Instance.new("ScrollingFrame")
	body.Position = if narrow then UDim2.fromOffset(0, 52) else UDim2.fromOffset(183, 0)
	body.Size = if narrow then UDim2.new(1, 0, 1, -52) else UDim2.new(1, -183, 1, 0)
	body.AutomaticCanvasSize = Enum.AutomaticSize.Y
	body.CanvasSize = UDim2.fromOffset(0, 0)
	body.BackgroundColor3 = panel
	body.Parent = main
	local flow = Instance.new("UIListLayout")
	flow.SortOrder = Enum.SortOrder.LayoutOrder
	flow.Padding = UDim.new(0, 4)
	flow.Parent = body
	text(body, "Heading", page .. " / " .. map.name, false)
	if page == "Main" then
		action(body, "Explore the preview", function()
			minimized = true
			render()
		end)
		action(body, "Open settings", function()
			page = "Settings"
			render()
		end)
	elseif page == "Character" then
		text(body, "Stats", "Preview adept | Level 12 | Health 100 | Mana 100", false)
	elseif page == "Inventory" or page == "Equipment" then
		local field = Instance.new("TextBox")
		field.PlaceholderText = "Filter by name or type"
		field.Text = search
		field.TextColor3 = ink
		field.BackgroundColor3 = button
		field.Size = UDim2.new(1, -8, 0, 42)
		field.ClearTextOnFocus = false
		field.Parent = body
		field.FocusLost:Connect(function()
			search = field.Text
			render()
		end)
		action(body, "Sort: " .. sort, function()
			sort = if sort == "name" then "value" else "name"
			render()
		end)
		local sample = {
			{
				uid = "wand",
				name = "Practice wand",
				kind = "Equipment",
				rarityRank = 1,
				tier = 1,
				value = 30,
				acquiredAt = 0,
				favorite = false,
				locked = locked,
			},
			{
				uid = "token",
				name = "Survey token",
				kind = "Material",
				rarityRank = 1,
				tier = 1,
				value = 10,
				acquiredAt = 0,
				favorite = false,
				locked = false,
			},
		}
		for _, item in Views.inventory(sample, { query = search, sort = sort }) do
			action(body, item.name .. (if item.locked then " (locked)" else ""), function()
				confirm(item.name .. " | " .. item.kind .. " | value " .. item.value, function() end)
			end)
		end
		action(body, if locked then "Unlock practice wand" else "Lock practice wand", function()
			locked = not locked
			render()
		end)
		action(body, if equipped then "Unequip wand" else "Equip wand", function()
			confirm("Change preview equipment?", function()
				equipped = not equipped
			end)
		end)
	elseif page == "Spellbook" then
		action(body, "Practice bolt", function()
			confirm("Fixture spell | Projectile | Practice slot", function() end)
		end)
	elseif page == "Journal" then
		text(body, "Objective", "Survey the district | 0 / 1" .. (if tracked then " | Tracked" else ""), false)
		action(body, if tracked then "Untrack objective" else "Track objective", function()
			tracked = not tracked
			render()
		end)
	elseif page == "Map" or page == "Atlas" then
		mapGrid(body, true)
		text(body, "Destination", "Selected: " .. destination, false)
	elseif page == "Expedition" then
		text(
			body,
			"Destination",
			destination .. (if equipped then " | Loadout ready" else " | No equipment selected"),
			false
		)
		action(body, "Review departure", function()
			confirm("Preview departure for " .. destination .. ". No travel is requested.", function() end)
		end)
	elseif page == "Housing" then
		text(body, "Property", "Preview property | Visitor access: owner only", false)
		action(body, "Review research workbench", function()
			confirm("Research workbench | fixture view only", function() end)
		end)
	elseif page == "Grimoire" then
		text(body, "Discovery", "Survey token | Discovered in this fixture", false)
		action(body, "Open Atlas", function()
			page = "Atlas"
			render()
		end)
	elseif page == "HUD" or page == "Settings" then
		action(body, "Compass: " .. tostring(compass), function()
			compass = not compass
			render()
		end)
		action(body, "Minimap: " .. tostring(minimap), function()
			minimap = not minimap
			render()
		end)
		action(body, "Objectives: " .. tostring(objectives), function()
			objectives = not objectives
			render()
		end)
		action(body, "Touch target scale: " .. touchScale, function()
			touchScale = if touchScale >= 1.5 then 1 else touchScale + 0.25
			render()
		end)
		action(body, "Simulate narrow layout", function()
			useNarrow = not useNarrow
			render()
		end)
		action(body, "Preview HUD", function()
			minimized = true
			render()
		end)
	elseif page == "Developer" then
		for i, row in developer do
			action(body, row[1], function()
				selectedDev = i
				render()
			end)
		end
		text(body, "Dependency", developer[selectedDev][2] .. " | No action wired", false)
	end
	if pending then
		local overlay = Instance.new("Frame")
		overlay.Size = UDim2.fromScale(1, 1)
		overlay.BackgroundColor3 = panel
		overlay.Parent = main
		local layout = Instance.new("UIListLayout")
		layout.Parent = overlay
		text(overlay, "Dialog", promptText, false)
		action(overlay, "Confirm", function()
			local callback = pending
			pending = nil
			if callback then
				callback()
			end
			render()
		end)
		action(overlay, "Cancel", function()
			pending = nil
			render()
		end)
	end
end
render()
