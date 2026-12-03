--!strict
-- Map, minimap and compass (0.46 WP16; M3.4, FD42.37.a-d, FD42.39.a,
-- FDL R9.7). Display + intent only.
--   Minimap (corner, turns with the camera): you, Waygates, landmarks you
--     have found, discovered Atlas sites, squad pings, your markers.
--   Compass (top): heading, N/E/S/W, the nearest Waygate and your markers.
--   Full map (Map key / button, north up): everything known on this map;
--     click / tap empty ground to place a personal marker (max 5, saved per
--     map by SettingsService), or Remove one from the list.
-- What counts as known: Waygates are public (signposted exits), landmarks
-- once you came within LANDMARK_SEEN studs this session, Atlas sites once
-- recorded in your Atlas (HistorySnapshot). Nothing hidden is revealed.
-- HUD settings "Minimap" / "Compass" hide them.

local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapTags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local MapMath = require(Shared.Util.MapMath)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local MapController = {}

local SettingsController: any
local MINI_SIZE = 170
local MINI_RANGE = 160 -- studs from you to the minimap edge
local LANDMARK_SEEN = 60
local mapPanel: Frame? = nil
local seenLandmarks: { [Instance]: boolean } = {}
local atlas: { [string]: any } = {}

type Point = { position: Vector3, kind: string, label: string }

local COLORS: { [string]: Color3 } = {
	Waygate = Color3.fromRGB(80, 220, 255),
	Landmark = Color3.fromRGB(240, 220, 140),
	Atlas = Color3.fromRGB(200, 140, 255),
	Ping = Color3.fromRGB(255, 160, 60),
	Marker = Color3.fromRGB(255, 90, 200),
}

local function positionOf(inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		return inst:GetPivot().Position
	end
	return nil
end

-- Everything this player may see on the map right now.
local function points(): { Point }
	local out: { Point } = {}
	for _, channel in CollectionService:GetTagged(MapTags.Channel) do
		local at = positionOf(channel)
		if at then
			table.insert(out, { position = at, kind = "Waygate", label = "Waygate" })
		end
	end
	for _, landmark in CollectionService:GetTagged(MapTags.Landmark) do
		local at = positionOf(landmark)
		if at and seenLandmarks[landmark] then
			local name = landmark:GetAttribute("LandmarkName")
			table.insert(
				out,
				{ position = at, kind = "Landmark", label = if typeof(name) == "string" then name else "Landmark" }
			)
		end
	end
	for _, site in CollectionService:GetTagged(MapTags.AtlasSite) do
		local id = site:GetAttribute("AtlasId")
		local at = positionOf(site)
		if at and typeof(id) == "string" and atlas[id] then
			table.insert(out, { position = at, kind = "Atlas", label = "Atlas site" })
		end
	end
	for _, ping in workspace:GetChildren() do
		if ping.Name == "CommsPing" and ping:IsA("BasePart") then
			table.insert(out, { position = ping.Position, kind = "Ping", label = "Ping" })
		end
	end
	for index, marker in SettingsController:Markers() do
		table.insert(out, { position = Vector3.new(marker.x, 0, marker.z), kind = "Marker", label = `Marker {index}` })
	end
	return out
end

local function dot(parent: Instance, color: Color3, size: number): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromOffset(size, size)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	frame.Parent = parent
	return frame
end

function MapController:ToggleMap()
	local panel = mapPanel
	if panel then
		panel.Visible = not panel.Visible
	end
end

function MapController:Init(registry)
	SettingsController = registry.SettingsController
end

function MapController:Start()
	local gui = Ui.screen("MapHud", 4)
	-- Minimap
	local mini = Ui.panel(gui, UDim2.fromOffset(MINI_SIZE, MINI_SIZE), UDim2.new(1, -12, 1, -12), Vector2.new(1, 1))
	mini.Name = "Minimap"
	mini.ClipsDescendants = true
	local miniDots = Instance.new("Folder")
	miniDots.Parent = mini
	local arrow = Ui.label(mini, "▲", UDim2.fromOffset(16, 16), UDim2.fromScale(0.5, 0.5), 16, Ui.Colors.Text)
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.TextXAlignment = Enum.TextXAlignment.Center
	arrow.ZIndex = 3
	local mapButton = Ui.button(mini, Text.get("Ui.Map.Map"), UDim2.fromOffset(44, 20), function()
		MapController:ToggleMap()
	end)
	mapButton.Position = UDim2.fromOffset(4, 4)
	mapButton.ZIndex = 4
	-- touch: a Map button on the action bar (TouchActions)
	TouchActions.bind("TouchMap", "Map", 25, function(_, state)
		if state == Enum.UserInputState.Begin then
			MapController:ToggleMap()
		end
		return Enum.ContextActionResult.Pass
	end)
	-- Compass
	local compass = Ui.panel(gui, UDim2.fromOffset(360, 26), UDim2.new(0.5, 0, 0, 8), Vector2.new(0.5, 0))
	compass.Name = "Compass"
	compass.ClipsDescendants = true
	local compassMarks = Instance.new("Folder")
	compassMarks.Parent = compass
	local tick = Instance.new("Frame")
	tick.Size = UDim2.fromOffset(2, 26)
	tick.Position = UDim2.fromScale(0.5, 0)
	tick.BackgroundColor3 = Ui.Colors.Gold
	tick.BorderSizePixel = 0
	tick.ZIndex = 3
	tick.Parent = compass
	-- Full map
	local panel = Ui.panel(gui, UDim2.fromOffset(620, 470), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	panel.Name = "FullMap"
	panel.Visible = false
	panel.ZIndex = 6
	mapPanel = panel
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(620, 470)
	limit.Parent = panel
	local canvas = Instance.new("TextButton")
	canvas.Name = "Canvas"
	canvas.Text = ""
	canvas.AutoButtonColor = false
	canvas.BackgroundColor3 = Color3.fromRGB(30, 40, 30)
	canvas.Size = UDim2.fromOffset(440, 440)
	canvas.Position = UDim2.fromOffset(10, 20)
	canvas.ClipsDescendants = true
	canvas.Parent = panel
	local side = Ui.list(panel, UDim2.fromOffset(150, 380), UDim2.fromOffset(460, 20))
	local hint = Ui.label(
		panel,
		Text.get("Ui.Map.ClickTapTheMap"),
		UDim2.fromOffset(150, 40),
		UDim2.fromOffset(460, 404),
		11,
		Ui.Colors.Muted
	)
	hint.TextWrapped = true
	local close = Ui.button(panel, Text.get("Ui.Map.Close"), UDim2.fromOffset(60, 22), function()
		panel.Visible = false
	end)
	close.Position = UDim2.new(1, -66, 0, 2)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	local bounds: MapMath.Bounds? = nil
	local function refreshFull()
		for _, child in canvas:GetChildren() do
			child:Destroy()
		end
		Ui.clearRows(side)
		local all = points()
		local character = LocalPlayer.Character
		local me = character and character:GetPivot().Position
		local positions: { Vector3 } = {}
		for _, point in all do
			table.insert(positions, point.position)
		end
		if me then
			table.insert(positions, me)
		end
		bounds = MapMath.bounds(positions, 60)
		local b = bounds :: MapMath.Bounds
		for _, point in all do
			local u, v = MapMath.toMap(b, point.position)
			local marker = dot(canvas, COLORS[point.kind] or Ui.Colors.Text, if point.kind == "Marker" then 12 else 9)
			marker.Position = UDim2.fromScale(u, v)
			marker.Name = point.kind
		end
		if me then
			local u, v = MapMath.toMap(b, me)
			local you = dot(canvas, Ui.Colors.Good, 12)
			you.Name = "You"
			you.Position = UDim2.fromScale(u, v)
		end
		local order = 0
		local function sideLine(text: string, color: Color3?)
			order += 1
			Ui.label(side, text, UDim2.new(1, -6, 0, 18), nil, 12, color).LayoutOrder = order
		end
		sideLine(Text.get("Ui.Map.Legend"), Ui.Colors.Gold)
		for _, kind in { "Waygate", "Landmark", "Atlas", "Ping", "Marker" } do
			sideLine(`● {kind}`, COLORS[kind])
		end
		sideLine(Text.get("Ui.Map.YourMarkers"), Ui.Colors.Gold)
		for index, marker in SettingsController:Markers() do
			order += 1
			local row = Instance.new("Frame")
			row.BackgroundTransparency = 1
			row.Size = UDim2.new(1, -6, 0, 22)
			row.LayoutOrder = order
			row.Parent = side
			Ui.label(row, `{index}: {marker.x}, {marker.z}`, UDim2.new(1, -64, 1, 0), UDim2.new(), 12)
			local remove = Ui.button(row, Text.get("Ui.Map.Remove"), UDim2.fromOffset(60, 20), function()
				SettingsController:RemoveMarker(index)
			end)
			remove.Position = UDim2.new(1, -60, 0, 1)
		end
	end
	canvas.InputBegan:Connect(function(input)
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		local b = bounds
		if not b then
			return
		end
		local size = canvas.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local u = (input.Position.X - canvas.AbsolutePosition.X) / size.X
		local v = (input.Position.Y - canvas.AbsolutePosition.Y) / size.Y
		local world = MapMath.fromMap(b, u, v)
		SettingsController:AddMarker(world.X, world.Z)
	end)
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		if panel.Visible then
			refreshFull()
		end
	end)
	Net.get("SettingsSnapshot").OnClientEvent:Connect(function()
		task.defer(function()
			if panel.Visible then
				refreshFull()
			end
		end)
	end)
	Net.get("HistorySnapshot").OnClientEvent:Connect(function(snapshot: any)
		if typeof(snapshot) == "table" and typeof(snapshot.atlas) == "table" then
			atlas = snapshot.atlas
		end
	end)
	task.delay(3, function()
		Net.get("RequestHistory"):FireServer() -- Atlas discoveries for the map
	end)

	local elapsed = 0
	RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.1 then
			return
		end
		elapsed = 0
		-- touch: the minimap would cover Cast; the bar's Map button opens the full map
		mini.Visible = SettingsController:Get("Hud_Minimap") ~= false and not TouchActions.enabled()
		compass.Visible = SettingsController:Get("Hud_Compass") ~= false
		local character = LocalPlayer.Character
		local camera = workspace.CurrentCamera
		if not character or not camera then
			return
		end
		local me = character:GetPivot().Position
		for _, landmark in CollectionService:GetTagged(MapTags.Landmark) do
			local at = positionOf(landmark)
			if at and not seenLandmarks[landmark] and (at - me).Magnitude <= LANDMARK_SEEN then
				seenLandmarks[landmark] = true
			end
		end
		local look = camera.CFrame.LookVector
		local heading = MapMath.heading(look)
		local all = points()
		-- minimap
		miniDots:ClearAllChildren()
		for _, point in all do
			local x, y = MapMath.toMinimap(me, point.position, heading, MINI_RANGE)
			if x then
				local marker =
					dot(miniDots, COLORS[point.kind] or Ui.Colors.Text, if point.kind == "Marker" then 9 else 7)
				marker.Position = UDim2.fromScale(0.5 + x / 2, 0.5 + (y :: number) / 2)
			end
		end
		-- compass
		compassMarks:ClearAllChildren()
		for _, cardinal in
			{
				{ name = "N", angle = 0 },
				{ name = "E", angle = 90 },
				{ name = "S", angle = 180 },
				{ name = "W", angle = 270 },
			}
		do
			local offset = MapMath.relativeAngle(heading, cardinal.angle)
			if math.abs(offset) <= 90 then
				local label = Ui.label(
					compassMarks,
					cardinal.name,
					UDim2.fromOffset(20, 26),
					UDim2.fromScale(0.5 + offset / 180, 0),
					14,
					Ui.Colors.Text
				)
				label.AnchorPoint = Vector2.new(0.5, 0)
				label.TextXAlignment = Enum.TextXAlignment.Center
			end
		end
		local nearestGate: Point? = nil
		for _, point in all do
			if
				point.kind == "Waygate"
				and (
					not nearestGate
					or (point.position - me).Magnitude < ((nearestGate :: Point).position - me).Magnitude
				)
			then
				nearestGate = point
			end
		end
		for _, point in all do
			if point == nearestGate or point.kind == "Marker" then
				local offset = MapMath.relativeAngle(heading, MapMath.bearing(me, point.position))
				if math.abs(offset) <= 90 then
					local marker = dot(compassMarks, COLORS[point.kind], 8)
					marker.Position = UDim2.new(0.5 + offset / 180, 0, 1, -6)
				end
			end
		end
	end)
	-- keyboard / gamepad open the map through InputController (Key_Map, L3)
end

return MapController
