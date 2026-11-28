--!strict
-- Builds a placeholder Neighborhood when the place has no stations yet
-- (nothing tagged "Station"): a street with house lots (tagged "HomePlot")
-- and a small square with the stations (see Shared/Util/MapTags).
-- A hand-built Neighborhood with the same tags replaces it automatically.
--
-- Layout: square around the origin (spawn + stations), street along -Z with
-- PLOTS lots on both sides.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapTags = require(ReplicatedStorage.Shared.Util.MapTags)

local NeighborhoodBuilderService = {}

local PLOTS = 8
local PLOT_SIZE = Vector3.new(40, 1, 40)

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function sign(adornee: BasePart, text: string, color: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(220, 46)
	gui.StudsOffset = Vector3.new(0, adornee.Size.Y / 2 + 3.5, 0)
	gui.MaxDistance = 90
	gui.Parent = adornee
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = gui
end

local function station(parent: Instance, stationType: string, label: string, position: Vector3, color: Color3)
	local booth = part(parent, stationType, Vector3.new(6, 5, 4), CFrame.new(position + Vector3.new(0, 2.5, 0)), color, Enum.Material.Wood)
	booth:SetAttribute("Station", stationType)
	sign(booth, label, Color3.new(1, 1, 1))
	CollectionService:AddTag(booth, MapTags.Station)
	return booth
end

local function build()
	local root = Instance.new("Folder")
	root.Name = "Neighborhood"

	if not workspace:FindFirstChild("Baseplate") then
		part(root, "Ground", Vector3.new(600, 2, 600), CFrame.new(0, -1, 0), Color3.fromRGB(80, 130, 70), Enum.Material.Grass)
	end

	-- Square with spawn and stations
	part(root, "Square", Vector3.new(70, 0.4, 60), CFrame.new(0, 0.2, 0), Color3.fromRGB(150, 140, 125), Enum.Material.Cobblestone)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "NeighborhoodSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = CFrame.new(0, 0.7, 12)
	spawn.Color = Color3.fromRGB(170, 160, 140)
	spawn.Material = Enum.Material.Cobblestone
	spawn.Duration = 0
	spawn.Parent = root

	station(root, "HouseOffice", "HOUSE OFFICE", Vector3.new(-24, 0, -10), Color3.fromRGB(150, 110, 70))
	station(root, "Builder", "BUILDER", Vector3.new(-12, 0, -18), Color3.fromRGB(120, 120, 120))
	station(root, "Library", "ARCANE LIBRARY", Vector3.new(0, 0, -22), Color3.fromRGB(100, 80, 170))
	station(root, "HomeShop", "HOME SHOP", Vector3.new(12, 0, -18), Color3.fromRGB(170, 130, 50))
	station(root, "Stash", "STASH", Vector3.new(24, 0, -10), Color3.fromRGB(140, 95, 40))
	local portal = station(root, "TravelTavern", "TO THE TAVERN", Vector3.new(0, 0, 26), Color3.fromRGB(120, 255, 170))
	portal.Material = Enum.Material.Neon
	portal.Transparency = 0.3

	-- Street and lots
	local streetLength = (PLOTS / 2) * (PLOT_SIZE.Z + 6)
	part(root, "Street", Vector3.new(16, 0.3, streetLength), CFrame.new(0, 0.15, -30 - streetLength / 2), Color3.fromRGB(90, 85, 80), Enum.Material.Asphalt)
	for i = 1, PLOTS do
		local row = math.ceil(i / 2)
		local side = if i % 2 == 1 then -1 else 1
		local center = Vector3.new(side * (8 + PLOT_SIZE.X / 2 + 2), 0.5, -30 - (row - 0.5) * (PLOT_SIZE.Z + 6))
		-- Each lot's +Z side (where the sign and buildings go) points at the
		-- street, so its LookVector (-Z) points away from it
		local facing = CFrame.lookAt(center, center + Vector3.new(side, 0, 0))
		local lot = part(root, `Lot{i}`, PLOT_SIZE, facing, Color3.fromRGB(95, 145, 80), Enum.Material.Grass)
		lot:SetAttribute("Index", i)
		CollectionService:AddTag(lot, MapTags.HomePlot)
	end

	root.Parent = workspace
end

function NeighborhoodBuilderService:Init(_registry)
	if #CollectionService:GetTagged(MapTags.Station) == 0 then
		build()
	end
end

return NeighborhoodBuilderService
