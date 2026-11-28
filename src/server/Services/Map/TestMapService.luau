--!strict
-- Builds a small test map at runtime when the place has no map content yet
-- (no instance tagged "Building"). It uses the exact same tags and
-- attributes a hand-built map uses (Shared/Util/MapTags), so every service
-- is tested the same way it will run on real maps.
--
-- To replace it: build a real map in Studio with tagged parts. This module
-- then does nothing.
--
-- Layout (top-down, +Z is "south", all doors face +Z):
--   Library (0, -80)   Vault (90, -90)   Channel B (-120, -60)
--   Merchant (-30, -30)
--   House A (60, 0)    House B (-60, 20)  Spawn (0, 0)
--   Channel A (0, 120)

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapTags = require(ReplicatedStorage.Shared.Util.MapTags)

local TestMapService = {}

local WALL = 1
local HEIGHT = 12
local DOOR_WIDTH = 6
local DOOR_HEIGHT = 9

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

local function label(adornee: BasePart, text: string, color: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 40)
	gui.StudsOffset = Vector3.new(0, adornee.Size.Y / 2 + 3, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 150
	gui.Parent = adornee
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.BackgroundTransparency = 1
	textLabel.Font = Enum.Font.GothamBold
	textLabel.TextScaled = true
	textLabel.TextColor3 = color
	textLabel.TextStrokeTransparency = 0.3
	textLabel.Text = text
	textLabel.Parent = gui
end

-- A box building with a door gap in the +Z wall. Returns the model.
local function building(parent: Instance, name: string, buildingType: string, center: Vector3, width: number, depth: number, wallColor: Color3, containers: { { offset: Vector3, containerType: string } })
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("BuildingType", buildingType)

	local base = CFrame.new(center)
	local half = Vector3.new(width / 2, 0, depth / 2)
	local wallY = HEIGHT / 2

	part(model, "Floor", Vector3.new(width, 0.4, depth), base * CFrame.new(0, 0.2, 0), Color3.fromRGB(90, 70, 55), Enum.Material.WoodPlanks)
	part(model, "Roof", Vector3.new(width + 2, 1, depth + 2), base * CFrame.new(0, HEIGHT + 0.5, 0), Color3.fromRGB(70, 40, 40), Enum.Material.Slate)
	part(model, "BackWall", Vector3.new(width, HEIGHT, WALL), base * CFrame.new(0, wallY, -half.Z), wallColor, Enum.Material.Brick)
	part(model, "LeftWall", Vector3.new(WALL, HEIGHT, depth), base * CFrame.new(-half.X, wallY, 0), wallColor, Enum.Material.Brick)
	part(model, "RightWall", Vector3.new(WALL, HEIGHT, depth), base * CFrame.new(half.X, wallY, 0), wallColor, Enum.Material.Brick)

	-- Front wall in three pieces around the doorway
	local sideWidth = (width - DOOR_WIDTH) / 2
	part(model, "FrontLeft", Vector3.new(sideWidth, HEIGHT, WALL), base * CFrame.new(-(DOOR_WIDTH + sideWidth) / 2, wallY, half.Z), wallColor, Enum.Material.Brick)
	part(model, "FrontRight", Vector3.new(sideWidth, HEIGHT, WALL), base * CFrame.new((DOOR_WIDTH + sideWidth) / 2, wallY, half.Z), wallColor, Enum.Material.Brick)
	part(model, "Lintel", Vector3.new(DOOR_WIDTH, HEIGHT - DOOR_HEIGHT, WALL), base * CFrame.new(0, DOOR_HEIGHT + (HEIGHT - DOOR_HEIGHT) / 2, half.Z), wallColor, Enum.Material.Brick)
	local door = part(model, "Door", Vector3.new(DOOR_WIDTH, DOOR_HEIGHT, WALL * 0.6), base * CFrame.new(0, DOOR_HEIGHT / 2, half.Z), Color3.fromRGB(110, 70, 35), Enum.Material.Wood)
	label(door, name, Color3.fromRGB(255, 230, 180))

	for i, spec in containers do
		local chest = part(model, `Container{i}`, Vector3.new(3, 2, 2), base * CFrame.new(spec.offset + Vector3.new(0, 1.4, 0)), Color3.fromRGB(150, 100, 40), Enum.Material.Wood)
		chest:SetAttribute("ContainerType", spec.containerType)
		CollectionService:AddTag(chest, MapTags.Container)
	end

	-- Tag after the model is complete, parent last: services see a whole building
	CollectionService:AddTag(model, MapTags.Building)
	model.Parent = parent
	return model
end

local function channel(parent: Instance, name: string, position: Vector3)
	local pad = part(parent, name, Vector3.new(1, 14, 14), CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(80, 220, 255), Enum.Material.Neon)
	pad.Shape = Enum.PartType.Cylinder
	pad.CanCollide = false
	label(pad, "EXTRACT", Color3.fromRGB(120, 230, 255))
	CollectionService:AddTag(pad, MapTags.Channel)
end

local function build()
	local root = Instance.new("Folder")
	root.Name = "TestMap"

	if not workspace:FindFirstChild("Baseplate") then
		part(root, "Ground", Vector3.new(400, 2, 400), CFrame.new(0, -1, 0), Color3.fromRGB(70, 110, 60), Enum.Material.Grass)
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "MapSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.CFrame = CFrame.new(0, 0.5, 0)
	spawn.Color = Color3.fromRGB(200, 200, 255)
	spawn.Material = Enum.Material.Neon
	spawn.Transparency = 0.5
	spawn.Duration = 0 -- no spawn forcefield; ghosts are protected anyway
	spawn.Parent = root

	building(root, "House A", "House", Vector3.new(60, 0, 0), 24, 20, Color3.fromRGB(180, 160, 130), {
		{ offset = Vector3.new(-7, 0, -6), containerType = "HouseChest" },
		{ offset = Vector3.new(7, 0, -6), containerType = "HouseChest" },
	})
	building(root, "House B", "House", Vector3.new(-60, 0, 20), 24, 20, Color3.fromRGB(170, 150, 150), {
		{ offset = Vector3.new(0, 0, -6), containerType = "HouseChest" },
	})
	building(root, "Library", "Library", Vector3.new(0, 0, -80), 36, 26, Color3.fromRGB(120, 120, 160), {
		{ offset = Vector3.new(-12, 0, -9), containerType = "LibraryShelf" },
		{ offset = Vector3.new(0, 0, -9), containerType = "LibraryShelf" },
		{ offset = Vector3.new(12, 0, -9), containerType = "LibraryShelf" },
	})
	building(root, "Vault", "Vault", Vector3.new(90, 0, -90), 20, 18, Color3.fromRGB(90, 90, 100), {
		{ offset = Vector3.new(0, 0, -5), containerType = "VaultChest" },
	})

	local merchant = part(root, "Merchant", Vector3.new(4, 7, 4), CFrame.new(-30, 3.5, -30), Color3.fromRGB(150, 80, 200), Enum.Material.SmoothPlastic)
	label(merchant, "MERCHANT", Color3.fromRGB(230, 180, 255))
	CollectionService:AddTag(merchant, MapTags.Merchant)

	channel(root, "Channel A", Vector3.new(0, 0.5, 120))
	channel(root, "Channel B", Vector3.new(-120, 0.5, -60))

	root.Parent = workspace
end

function TestMapService:Init(_registry)
	-- Build during Init so the map exists before other services' Start look for tags.
	-- (They also listen for tags added later, so order isn't required.)
	if #CollectionService:GetTagged(MapTags.Building) == 0 then
		build()
	end
end

return TestMapService
