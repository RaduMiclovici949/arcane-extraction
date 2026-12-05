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
-- 0.48 WP03 map layers (Discovery048; PX02-57..66, Shared/Util/MapLayers):
-- with the flag on (a DiscoverySnapshot arrived) the map adds quest givers
-- and the tracked quest's next place, merchants, service providers (with
-- the region's service directory and work hours, RequestMapDirectory),
-- restricted areas; every category can be switched off on the full map; a
-- secret-route Waygate shows only once its clue is discovered (THE secret
-- predicate, ExploreRules.discovered); "Way out" points at the nearest known
-- Waygate for a minute (a pointer, never travel); entering a district shows
-- a quiet banner (NoticeRules ambient, never a modal). Flag off: unchanged.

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
local MapLayers = require(Shared.Util.MapLayers)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local DiscoveryState = require(script.Parent.Parent.Parent.Util.DiscoveryState)

local LocalPlayer = Players.LocalPlayer

local MapController = {}
MapController.OptionalDependencies = { "DiscoveryController", "NotifyController" }

local SettingsController: any
local DiscoveryController: any
local NotifyController: any
-- 0.48 WP03 layers (used only while DiscoveryState.on())
local hiddenLayers: { [string]: boolean } = {}
local questAnchors: { string } = {}
local directory: { any }? = nil
local directoryAsked = false
local WAY_ARRIVE = 14
local MINI_SIZE = 170
local MINI_RANGE = 160 -- studs from you to the minimap edge
local LANDMARK_SEEN = 60
local mapPanel: Frame? = nil
local seenLandmarks: { [Instance]: boolean } = {}
local atlas: { [string]: any } = {}

type Point = { position: Vector3, kind: string, label: string, closed: boolean? }

local COLORS: { [string]: Color3 } = {
	Waygate = Color3.fromRGB(80, 220, 255),
	Landmark = Color3.fromRGB(240, 220, 140),
	Atlas = Color3.fromRGB(200, 140, 255),
	Ping = Color3.fromRGB(255, 160, 60),
	Marker = Color3.fromRGB(255, 90, 200),
	Quest = Color3.fromRGB(255, 205, 80), -- 0.48 WP03 layers
	Merchant = Color3.fromRGB(120, 230, 140),
	Service = Color3.fromRGB(150, 200, 255),
	Restricted = Color3.fromRGB(255, 70, 70),
}

local function positionOf(inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		return inst:GetPivot().Position
	end
	return nil
end

local function anchorPosition(anchorId: string): Vector3?
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		if part:IsA("BasePart") and part:GetAttribute("Anchor") == anchorId then
			return part.Position
		end
	end
	return nil
end

-- 0.48 WP03: the extra public layers (quest, merchant, service, restricted).
local function layerPoints(out: { Point })
	for _, giver in CollectionService:GetTagged(MapTags.QuestGiver) do
		local at = positionOf(giver)
		if at then
			table.insert(out, { position = at, kind = "Quest", label = Text.get("Ui.MapLayers.Kind.Quest") })
		end
	end
	for _, anchorId in questAnchors do
		local at = anchorPosition(anchorId)
		if at then
			table.insert(out, { position = at, kind = "Quest", label = Text.get("Ui.MapLayers.QuestNext") })
		end
	end
	for _, merchant in CollectionService:GetTagged(MapTags.Merchant) do
		local at = positionOf(merchant)
		if at then
			table.insert(out, { position = at, kind = "Merchant", label = Text.get("Ui.MapLayers.Kind.Merchant") })
		end
	end
	if directory then
		local byId: { [string]: any } = {}
		for _, row in directory :: { any } do
			byId[row.id] = row
		end
		for _, model in CollectionService:GetTagged(MapTags.Npc) do
			local id = model:GetAttribute("NpcId")
			local row = typeof(id) == "string" and byId[id]
			local at = row and positionOf(model)
			if at then
				table.insert(out, { position = at, kind = "Service", label = row.name })
			end
		end
	end
	for _, zone in CollectionService:GetTagged(MapTags.HostileZone) do
		local at = positionOf(zone)
		if at then
			local name = zone:GetAttribute("ZoneName")
			table.insert(out, {
				position = at,
				kind = "Restricted",
				label = if typeof(name) == "string" then name else Text.get("Ui.MapLayers.Kind.Restricted"),
			})
		end
	end
end

-- Everything this player may see on the map right now (`all` = ignore the
-- player's layer switches, for the compass and Way out).
local function points(all: boolean?): { Point }
	local out: { Point } = {}
	local layered = DiscoveryState.on()
	for _, channel in CollectionService:GetTagged(MapTags.Channel) do
		local at = positionOf(channel)
		if
			at
			and (
				not layered
				or MapLayers.gateKnown(channel:GetAttribute("RouteProfile"), channel:GetAttribute("RouteId"), atlas)
			)
		then
			-- 0.49 CH01 D49-19: its name and whether it is open right now
			local name = channel:GetAttribute("ChannelName")
			table.insert(out, {
				position = at,
				kind = "Waygate",
				label = if typeof(name) == "string" then name else channel.Name,
				closed = channel:GetAttribute("Open") == false,
			})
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
		if at and typeof(id) == "string" and atlas[id] and (not layered or MapLayers.siteKnown(id, atlas)) then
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
	if layered then
		layerPoints(out)
		if not all then
			return MapLayers.filter(out, hiddenLayers)
		end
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

-- 0.49 CH01 D49-18 / 19: a Waygate on the full map is a diamond with its
-- name; a closed one is hollow and says so.
local function waygateMark(canvas: Instance, marker: Frame, point: Point)
	local corner = marker:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Destroy()
	end
	marker.Size = UDim2.fromOffset(11, 11)
	marker.Rotation = 45
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.Waygate
	stroke.Thickness = 2
	stroke.Parent = marker
	if point.closed then
		marker.BackgroundTransparency = 1
	end
	local label = Ui.label(
		canvas,
		if point.closed then Text.format("Ui.Map.GateClosed", { name = point.label }) else point.label,
		UDim2.fromOffset(120, 14),
		nil,
		10,
		if point.closed then Ui.Colors.Muted else COLORS.Waygate
	)
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = marker.Position + UDim2.fromOffset(0, 8)
	label.TextXAlignment = Enum.TextXAlignment.Center
end

function MapController:ToggleMap()
	local panel = mapPanel
	if panel then
		panel.Visible = not panel.Visible
		if panel.Visible and DiscoveryController then
			DiscoveryController:Trigger("MapOpen") -- 0.48 WP03 first-use hint
		end
	end
end

-- 0.48 WP03 (PX02-66): point at the nearest known Waygate for a minute.
local wayOutImpl: (() -> ())? = nil
function MapController:WayOut()
	if wayOutImpl then
		wayOutImpl()
	end
end

function MapController:Init(registry)
	SettingsController = registry.SettingsController
	DiscoveryController = registry.DiscoveryController
	NotifyController = registry.NotifyController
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
			if point.kind == "Waygate" then
				-- 0.49 CH01 D49-18 / 19: a named diamond (not colour alone);
				-- hollow and marked when its route is closed now
				waygateMark(canvas, marker, point)
			end
		end
		if me then
			-- 0.49 CH01 D49-18: "you" is a white ring with a label, not a
			-- green dot that matched the merchants
			local u, v = MapMath.toMap(b, me)
			local you = dot(canvas, Color3.new(1, 1, 1), 14)
			you.Name = "You"
			you.Position = UDim2.fromScale(u, v)
			you.ZIndex = 4
			local ring = Instance.new("UIStroke")
			ring.Color = Color3.new(0, 0, 0)
			ring.Thickness = 3
			ring.Parent = you
			local youLabel =
				Ui.label(canvas, Text.get("Ui.Map.You"), UDim2.fromOffset(60, 16), nil, 12, Color3.new(1, 1, 1))
			youLabel.AnchorPoint = Vector2.new(0.5, 0)
			youLabel.Position = UDim2.new(u, 0, v, 9)
			youLabel.TextXAlignment = Enum.TextXAlignment.Center
			youLabel.ZIndex = 4
		end
		local order = 0
		local function sideLine(text: string, color: Color3?)
			order += 1
			Ui.label(side, text, UDim2.new(1, -6, 0, 18), nil, 12, color).LayoutOrder = order
		end
		sideLine(Text.get("Ui.Map.Legend"), Ui.Colors.Gold)
		if DiscoveryState.on() then
			-- 0.48 WP03: every category can be switched off (PX02-57)
			for _, kind in MapLayers.Categories do
				order += 1
				local row = Instance.new("Frame")
				row.BackgroundTransparency = 1
				row.Size = UDim2.new(1, -6, 0, 22)
				row.LayoutOrder = order
				row.Parent = side
				local shown = MapLayers.shown(hiddenLayers, kind)
				Ui.label(
					row,
					Text.format("Ui.MapLayers.LegendRow", { name = Text.get(`Ui.MapLayers.Kind.{kind}`) }),
					UDim2.new(1, -64, 1, 0),
					UDim2.new(),
					12,
					if shown then COLORS[kind] else Ui.Colors.Muted
				)
				local toggle = Ui.button(
					row,
					Text.get(if shown then "Ui.MapLayers.Hide" else "Ui.MapLayers.Show"),
					UDim2.fromOffset(60, 20),
					function()
						hiddenLayers[kind] = shown
						refreshFull()
					end
				)
				toggle.Position = UDim2.new(1, -60, 0, 1)
			end
			order += 1
			local way = Ui.button(side, Text.get("Ui.MapLayers.WayOut"), UDim2.new(1, -6, 0, 36), function()
				MapController:WayOut()
			end)
			way.TextWrapped = true -- 0.49 CH01 D49-18: the label was clipped
			way.LayoutOrder = order
			if directory and #(directory :: { any }) > 0 then
				sideLine(Text.get("Ui.MapLayers.Services"), Ui.Colors.Gold)
				for _, row in directory :: { any } do
					order += 1
					local line = Ui.label(
						side,
						Text.format("Ui.MapLayers.ServiceRow", {
							name = row.name,
							role = row.role,
							site = row.site,
							hours = row.hours,
						}),
						UDim2.new(1, -6, 0, 30),
						nil,
						11,
						COLORS.Service
					)
					line.LayoutOrder = order
				end
			end
		else
			for _, kind in { "Waygate", "Landmark", "Atlas", "Ping", "Marker" } do
				sideLine(`● {kind}`, COLORS[kind])
			end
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
			if DiscoveryState.on() and not directoryAsked then
				directoryAsked = true
				Net.get("RequestMapDirectory"):FireServer()
			end
			refreshFull()
		end
	end)
	-- 0.48 WP03 layer data: the service directory and the tracked quest's next place
	Net.get("MapDirectory").OnClientEvent:Connect(function(payload: any)
		if typeof(payload) == "table" and typeof(payload.rows) == "table" then
			directory = payload.rows
			if panel.Visible then
				refreshFull()
			end
		end
	end)
	Net.get("QuestSnapshot").OnClientEvent:Connect(function(snapshot: any)
		table.clear(questAnchors)
		if typeof(snapshot) == "table" and typeof(snapshot.authored) == "table" then
			for _, entry in snapshot.authored do
				if entry.active and typeof(entry.nextAnchor) == "string" then
					table.insert(questAnchors, entry.nextAnchor)
				end
			end
		end
	end)
	-- 0.48 WP03 Way out (PX02-66): a marker on the nearest KNOWN Waygate
	local wayPin = Instance.new("Part")
	wayPin.Name = "WayOutPin"
	wayPin.Size = Vector3.one
	wayPin.Anchored = true
	wayPin.CanCollide, wayPin.CanTouch, wayPin.CanQuery = false, false, false
	wayPin.Transparency = 1
	local wayMarker = Instance.new("BillboardGui")
	wayMarker.Name = "WayOutMarker"
	wayMarker.Size = UDim2.fromOffset(170, 30)
	wayMarker.AlwaysOnTop = true
	wayMarker.StudsOffset = Vector3.new(0, 6, 0)
	local wayLabel = Ui.label(wayMarker, "", UDim2.fromScale(1, 1), nil, 14, COLORS.Waygate)
	wayLabel.TextXAlignment = Enum.TextXAlignment.Center
	wayLabel.TextStrokeTransparency = 0.3
	local wayUntil = 0
	wayOutImpl = function()
		local character = LocalPlayer.Character
		local me = character and character:GetPivot().Position
		local gate = me and MapLayers.nearest(me, points(true), "Waygate")
		if not gate then
			if NotifyController then
				NotifyController:Show(Text.get("Ui.MapLayers.NoWay"), "info", { priority = "info", key = "map:wayout" })
			end
			return
		end
		wayPin.Position = gate.position + Vector3.yAxis * 4
		wayPin.Parent = workspace
		wayMarker.Adornee = wayPin
		wayMarker.Parent = gui
		wayUntil = os.clock() + MapLayers.WayOutSeconds
		panel.Visible = false
	end
	local function updateWay(me: Vector3)
		if wayMarker.Parent == nil then
			return
		end
		local distance = (wayPin.Position - me).Magnitude
		if os.clock() > wayUntil or distance <= WAY_ARRIVE then
			wayMarker.Parent = nil
			wayPin.Parent = nil
			return
		end
		wayLabel.Text = Text.format("Ui.MapLayers.WayMarker", { distance = math.floor(distance) })
	end
	-- 0.48 WP03 district banner (PX02-60): quiet, once per district change
	local currentDistrict: string? = nil
	local districtTick = 0
	local function updateDistrict(me: Vector3)
		local signs: { MapLayers.Sign } = {}
		for _, site in CollectionService:GetTagged(MapTags.AtlasSite) do
			local parent = site.Parent
			local name = parent and parent:GetAttribute("DistrictName")
			local id = site:GetAttribute("AtlasId")
			if site:IsA("BasePart") and typeof(name) == "string" and typeof(id) == "string" then
				table.insert(signs, { id = id, name = name, position = site.Position })
			end
		end
		local here = MapLayers.district(me, signs)
		if here and here.id ~= currentDistrict then
			currentDistrict = here.id
			if NotifyController then
				NotifyController:Show(
					Text.format("Ui.MapLayers.District", { name = here.name }),
					"info",
					{ priority = "ambient", key = "map:district", ttl = 4 }
				)
			end
		end
	end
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
		if DiscoveryState.on() then
			updateWay(me)
			districtTick += 1
			if districtTick >= 10 then -- once a second
				districtTick = 0
				updateDistrict(me)
			end
		end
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
		-- 0.48 WP03: the compass always knows the nearest KNOWN gate, whatever the layer switches
		for _, point in if DiscoveryState.on() then points(true) else all do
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
