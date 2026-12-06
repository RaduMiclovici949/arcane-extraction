--!strict
-- Builds this server's map from its layout (Config/Maps `layout` ->
-- Config/Layouts/<name>) when the place has no hand-built content yet
-- (nothing tagged "Building"). Everything it makes uses the same tags and
-- attributes as a hand-built map (Shared/Util/MapTags), so every service
-- works the same either way.
--
-- Art: each building looks for a Model named after its `asset` in
-- ServerStorage.MapAssets first. Asset convention: the model's pivot is the
-- center of its floor, the door side faces the model's +Z (front), and it has
-- an open doorway (the Door part and containers still come from the layout).
-- H02: an asset may carry its own BasePart "Door" (art door leaf, optional
-- fitting parts as its children); it is used instead of the layout's box door.
-- An asset with attribute ArtContainers = true furnishes its own dresser /
-- chest, so the layout's container parts stay (prompts, loot) but are hidden.
-- Without an asset it builds greybox walls, so the map is always playable.
--
-- Builds in Init (no yields), before other services look for tags.

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Maps = require(Shared.Config.Maps)
local MapTags = require(Shared.Util.MapTags)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local StableIds = require(Shared.Util.StableIds)
local Build = require(script.Parent.Parent.Parent.Util.Build)
local AuthoredWorld = require(script.Parent.Parent.Parent.Util.AuthoredWorld)
local ExploreWorld = require(script.Parent.Parent.Parent.Util.ExploreWorld)
local ArtAssembly = require(script.Parent.Parent.Parent.Util.ArtAssembly)
local VillageAssembly = require(script.Parent.Parent.Parent.Util.VillageAssembly)
local SpatialBlockout = require(script.Parent.Parent.Parent.Util.SpatialBlockout)
local Regions = require(Shared.Config.Regions)
local Fixtures = require(Shared.Config.Fixtures)
local Text = require(Shared.Util.Text)
local World = require(Shared.Config.World)
local LandscapeBuilder = require(script.Parent.Parent.Parent.Util.LandscapeBuilder)
local RunService = game:GetService("RunService")

local MapBuilderService = {}

local part = Build.part
local Terrain = workspace.Terrain

local DOOR_WIDTH = 6
local DOOR_HEIGHT = 9
local WALL = 1

-- Look per style: walls, wall material, roof, roof shape
type Style = { wall: Color3, wallMaterial: Enum.Material, roof: Color3, pitched: boolean, windows: boolean? }
local STYLES: { [string]: Style } = {
	cottage = {
		windows = true,
		wall = Color3.fromRGB(214, 196, 160),
		wallMaterial = Enum.Material.Plaster,
		roof = Color3.fromRGB(105, 70, 50),
		pitched = true,
	},
	farmhouse = {
		windows = true,
		wall = Color3.fromRGB(170, 130, 90),
		wallMaterial = Enum.Material.WoodPlanks,
		roof = Color3.fromRGB(90, 60, 45),
		pitched = true,
	},
	barn = {
		wall = Color3.fromRGB(150, 55, 45),
		wallMaterial = Enum.Material.WoodPlanks,
		roof = Color3.fromRGB(70, 50, 40),
		pitched = true,
	},
	inn = {
		windows = true,
		wall = Color3.fromRGB(200, 175, 135),
		wallMaterial = Enum.Material.Plaster,
		roof = Color3.fromRGB(95, 55, 45),
		pitched = true,
	},
	manor = {
		wall = Color3.fromRGB(190, 185, 175),
		wallMaterial = Enum.Material.Brick,
		roof = Color3.fromRGB(70, 55, 60),
		pitched = true,
	},
	library = {
		wall = Color3.fromRGB(130, 135, 160),
		wallMaterial = Enum.Material.Brick,
		roof = Color3.fromRGB(60, 65, 90),
		pitched = true,
	},
	chapel = {
		wall = Color3.fromRGB(225, 222, 210),
		wallMaterial = Enum.Material.Limestone,
		roof = Color3.fromRGB(80, 80, 95),
		pitched = true,
	},
	strongroom = {
		wall = Color3.fromRGB(85, 85, 92),
		wallMaterial = Enum.Material.Slate,
		roof = Color3.fromRGB(60, 60, 65),
		pitched = false,
	},
	mill = {
		wall = Color3.fromRGB(150, 115, 80),
		wallMaterial = Enum.Material.WoodPlanks,
		roof = Color3.fromRGB(80, 60, 45),
		pitched = true,
	},
	crypt = {
		wall = Color3.fromRGB(95, 95, 90),
		wallMaterial = Enum.Material.Cobblestone,
		roof = Color3.fromRGB(60, 60, 60),
		pitched = false,
	},
	cellar = {
		wall = Color3.fromRGB(110, 90, 70),
		wallMaterial = Enum.Material.Wood,
		roof = Color3.fromRGB(60, 50, 40),
		pitched = false,
	},
}

-- Container look per loot table: size, color, material
type ContainerLook = { size: Vector3, color: Color3, material: Enum.Material }
local CONTAINER_LOOKS: { [string]: ContainerLook } = {
	Cupboard = { size = Vector3.new(3, 5, 1.6), color = Color3.fromRGB(120, 85, 55), material = Enum.Material.Wood },
	Wardrobe = { size = Vector3.new(4, 6.5, 2), color = Color3.fromRGB(100, 70, 45), material = Enum.Material.Wood },
	HouseChest = { size = Vector3.new(3, 2, 2), color = Color3.fromRGB(150, 100, 40), material = Enum.Material.Wood },
	Bookshelf = { size = Vector3.new(6, 7, 1.6), color = Color3.fromRGB(95, 65, 40), material = Enum.Material.Wood },
	StudyDesk = { size = Vector3.new(5, 3, 2.6), color = Color3.fromRGB(110, 75, 45), material = Enum.Material.Wood },
	Lectern = { size = Vector3.new(2, 4, 2), color = Color3.fromRGB(130, 90, 50), material = Enum.Material.Wood },
	OfferingBox = { size = Vector3.new(2, 2.4, 2), color = Color3.fromRGB(160, 130, 70), material = Enum.Material.Wood },
	ChapelReliquary = {
		size = Vector3.new(3, 3, 2),
		color = Color3.fromRGB(220, 180, 70),
		material = Enum.Material.Metal,
	},
	Lockbox = {
		size = Vector3.new(2.4, 1.6, 1.8),
		color = Color3.fromRGB(90, 90, 100),
		material = Enum.Material.DiamondPlate,
	},
	Safe = { size = Vector3.new(4, 5, 4), color = Color3.fromRGB(55, 60, 70), material = Enum.Material.Metal },
	Sarcophagus = {
		size = Vector3.new(3.5, 2.6, 7),
		color = Color3.fromRGB(150, 145, 130),
		material = Enum.Material.Marble,
	},
	SupplyCrate = {
		size = Vector3.new(3, 3, 3),
		color = Color3.fromRGB(160, 125, 80),
		material = Enum.Material.WoodPlanks,
	},
	GrainSack = {
		size = Vector3.new(2.5, 2.5, 2.5),
		color = Color3.fromRGB(190, 170, 120),
		material = Enum.Material.Fabric,
	},
	SmugglersLockbox = {
		size = Vector3.new(2.6, 2, 2),
		color = Color3.fromRGB(70, 60, 50),
		material = Enum.Material.DiamondPlate,
	},
}

local FACING_YAW: { [string]: number } = { S = 0, E = 90, N = 180, W = -90 }

local rng = Random.new(1337) -- fixed seed: the same layout builds the same scenery

---------------------------------------------------------------------------
-- Terrain and scenery
---------------------------------------------------------------------------

local function terrain(layout: any)
	local g = layout.groundSize
	-- 0.49 CH05 F16: no grass blades where anyone plays (Config/World
	-- Readability.Ground); the forest ring past the playable edge keeps them
	local ground: Enum.Material = (Enum.Material :: any)[World.Readability.Ground]
	Terrain:FillBlock(CFrame.new(0, -8, 0), Vector3.new(g, 16, g), ground)
	local inner = layout.playableHalf + 4
	local ring = g / 2 - inner
	if ring > 0 then
		local border: Enum.Material = (Enum.Material :: any)[World.Readability.BorderGround]
		for _, side in { -1, 1 } do
			local offset = side * (inner + ring / 2)
			Terrain:FillBlock(CFrame.new(0, -2, offset), Vector3.new(g, 4, ring), border)
			Terrain:FillBlock(CFrame.new(offset, -2, 0), Vector3.new(ring, 4, g), border)
		end
	end

	-- Roads and the square: repaint the top layer of the ground. Terrain is
	-- stored in 4-stud voxels, so the repaint must cover a whole voxel layer
	-- (y -4..0) or the material change doesn't show.
	for _, road in layout.roads do
		local from: Vector3, to: Vector3 = road.from, road.to
		local mid = (from + to) / 2
		local length = (to - from).Magnitude
		local cf = CFrame.lookAt(Vector3.new(mid.X, -2, mid.Z), Vector3.new(to.X, -2, to.Z))
		Terrain:FillBlock(cf, Vector3.new(road.width, 4, length + road.width), Enum.Material.Ground)
	end
	local square = layout.square
	Terrain:FillBlock(
		CFrame.new(square.at.X, -2, square.at.Z),
		Vector3.new(square.size, 4, square.size),
		Enum.Material.Cobblestone
	)

	-- Watchtower Hill
	local hill = layout.hill
	Terrain:FillBall(Vector3.new(hill.at.X, hill.height - hill.radius, hill.at.Z), hill.radius, ground)

	-- Swamp: shallow water with a dry island in the middle (the witch's hut)
	local swamp = layout.swamp
	if swamp then
		Terrain:FillBlock(
			CFrame.new(swamp.at.X, -2, swamp.at.Z),
			Vector3.new(swamp.size, 4, swamp.size),
			Enum.Material.Mud
		)
		Terrain:FillBlock(
			CFrame.new(swamp.at.X, -1, swamp.at.Z),
			Vector3.new(swamp.size, 2, swamp.size),
			Enum.Material.Water
		)
		Terrain:FillBlock(CFrame.new(swamp.at.X, -2, swamp.at.Z), Vector3.new(swamp.island, 4, swamp.island), ground)
	end

	-- River along the east
	local river = layout.river
	local width = river.x2 - river.x1
	local center = Vector3.new((river.x1 + river.x2) / 2, 0, 0)
	Terrain:FillBlock(CFrame.new(center.X, -river.depth / 2, 0), Vector3.new(width, river.depth, g), Enum.Material.Air)
	Terrain:FillBlock(
		CFrame.new(center.X, -river.depth / 2 - 1, 0),
		Vector3.new(width, river.depth - 2, g),
		Enum.Material.Water
	)
	Terrain:FillBlock(CFrame.new(center.X, -river.depth - 1, 0), Vector3.new(width, 2, g), Enum.Material.Sand)
end

local function tree(parent: Instance, position: Vector3, scale: number)
	local trunkHeight = 10 * scale
	local trunk = part(
		parent,
		"Trunk",
		Vector3.new(trunkHeight, 2 * scale, 2 * scale),
		CFrame.new(position + Vector3.new(0, trunkHeight / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(95, 70, 45),
		Enum.Material.Wood
	)
	trunk.Shape = Enum.PartType.Cylinder
	local leaves = part(
		parent,
		"Leaves",
		Vector3.one * (9 * scale),
		CFrame.new(position + Vector3.new(0, trunkHeight + 2 * scale, 0)),
		Color3.fromHSV(0.27 + rng:NextNumber() * 0.06, 0.55, 0.45 + rng:NextNumber() * 0.15),
		Enum.Material.Grass
	)
	leaves.Shape = Enum.PartType.Ball
end

-- Forest ring outside the playable area + rock walls at the very edge
local function border(parent: Instance, layout: any)
	local inner, outer = layout.playableHalf + 4, layout.groundSize / 2 - 4
	local placed = 0
	while placed < layout.treeCount do
		local x = rng:NextNumber(-outer, outer)
		local z = rng:NextNumber(-outer, outer)
		local outside = math.max(math.abs(x), math.abs(z)) > inner
		local inRiver = x > layout.river.x1 - 4 and x < layout.river.x2 + 4
		if outside and not inRiver then
			tree(parent, Vector3.new(x, 0, z), rng:NextNumber(0.9, 1.6))
			placed += 1
		end
	end
	-- Cliffs around the edge so nobody walks (or flies low) off the map
	local half = layout.groundSize / 2
	local long = layout.groundSize + 24
	local rock = Color3.fromRGB(110, 105, 95)
	part(parent, "CliffNorth", Vector3.new(long, 60, 12), CFrame.new(0, 25, -(half + 6)), rock, Enum.Material.Rock)
	part(parent, "CliffSouth", Vector3.new(long, 60, 12), CFrame.new(0, 25, half + 6), rock, Enum.Material.Rock)
	part(parent, "CliffWest", Vector3.new(12, 60, long), CFrame.new(-(half + 6), 25, 0), rock, Enum.Material.Rock)
	part(parent, "CliffEast", Vector3.new(12, 60, long), CFrame.new(half + 6, 25, 0), rock, Enum.Material.Rock)
end

---------------------------------------------------------------------------
-- Buildings
---------------------------------------------------------------------------

local function containerPart(parent: Instance, base: CFrame, spec: any, index: number, hidden: boolean?)
	local look = CONTAINER_LOOKS[spec.type] or CONTAINER_LOOKS.HouseChest
	local chest = part(
		parent,
		`{spec.type}{index}`,
		look.size,
		base * CFrame.new(spec.at + Vector3.new(0, look.size.Y / 2 + 0.4, 0)),
		look.color,
		look.material
	)
	if hidden then -- the art asset's own furniture shows the container
		chest.Transparency = 1
		chest.CanCollide = false
		chest.CastShadow = false
	end
	chest:SetAttribute("ContainerType", spec.type)
	chest:SetAttribute("SocketId", spec.socketId)
	-- 0.45: the catalog alias of a retained legacy container (identity only;
	-- loot table, permissions and position stay the legacy container's).
	if spec.socketId then
		local alias = StableIds.socketAlias(spec.socketId)
		if alias then
			chest:SetAttribute("SocketAlias", alias)
		end
	end
	CollectionService:AddTag(chest, MapTags.Container)
end

local function guardPost(parent: Instance, base: CFrame, at: Vector3)
	local post = part(parent, "GuardPost", Vector3.new(1, 1, 1), base * CFrame.new(at), Color3.new(1, 0, 0))
	post.Transparency = 1
	post.CanCollide = false
	post.CanQuery = false
	post.CanTouch = false
end

-- Greybox walls with a doorway in the +Z wall, a floor and a roof.
local function houseShell(model: Model, base: CFrame, size: Vector3, style: Style, withFloor: boolean)
	local w, h, d = size.X, size.Y, size.Z
	if withFloor then
		part(
			model,
			"Floor",
			Vector3.new(w, 0.4, d),
			base * CFrame.new(0, 0.2, 0),
			Color3.fromRGB(110, 85, 60),
			Enum.Material.WoodPlanks
		)
	end
	part(
		model,
		"BackWall",
		Vector3.new(w, h, WALL),
		base * CFrame.new(0, h / 2, -d / 2),
		style.wall,
		style.wallMaterial
	)
	part(
		model,
		"LeftWall",
		Vector3.new(WALL, h, d),
		base * CFrame.new(-w / 2, h / 2, 0),
		style.wall,
		style.wallMaterial
	)
	part(
		model,
		"RightWall",
		Vector3.new(WALL, h, d),
		base * CFrame.new(w / 2, h / 2, 0),
		style.wall,
		style.wallMaterial
	)
	if style.windows then
		-- A window on the left wall: quiet way in (EntryService, hold 4s)
		local window = part(
			model,
			"Window",
			Vector3.new(0.4, 3, 3.5),
			base * CFrame.new(-w / 2 - WALL / 2 - 0.1, 5, 0),
			Color3.fromRGB(170, 210, 230),
			Enum.Material.Glass
		)
		window.Transparency = 0.3
	end
	local side = (w - DOOR_WIDTH) / 2
	part(
		model,
		"FrontLeft",
		Vector3.new(side, h, WALL),
		base * CFrame.new(-(DOOR_WIDTH + side) / 2, h / 2, d / 2),
		style.wall,
		style.wallMaterial
	)
	part(
		model,
		"FrontRight",
		Vector3.new(side, h, WALL),
		base * CFrame.new((DOOR_WIDTH + side) / 2, h / 2, d / 2),
		style.wall,
		style.wallMaterial
	)
	part(
		model,
		"Lintel",
		Vector3.new(DOOR_WIDTH, h - DOOR_HEIGHT, WALL),
		base * CFrame.new(0, DOOR_HEIGHT + (h - DOOR_HEIGHT) / 2, d / 2),
		style.wall,
		style.wallMaterial
	)

	if style.pitched then
		local rise = math.max(4, w / 4)
		local half = d / 2 + 1
		local front = Instance.new("WedgePart")
		front.Name = "RoofFront"
		front.Anchored = true
		front.Size = Vector3.new(w + 2, rise, half)
		-- A WedgePart is tallest at its local +Z, so the front half turns
		-- around to put its tall edge on the ridge in the middle
		front.CFrame = base * CFrame.new(0, h + rise / 2, half / 2) * CFrame.Angles(0, math.rad(180), 0)
		front.Color = style.roof
		front.Material = Enum.Material.Slate
		front.Parent = model
		local back = front:Clone()
		back.Name = "RoofBack"
		back.CFrame = base * CFrame.new(0, h + rise / 2, -half / 2)
		back.Parent = model
	else
		part(
			model,
			"Roof",
			Vector3.new(w + 2, 1, d + 2),
			base * CFrame.new(0, h + 0.5, 0),
			style.roof,
			Enum.Material.Slate
		)
	end
end

-- A room carved below ground, entered through a trapdoor shaft with a ladder.
local function undergroundShell(model: Model, spec: any, style: Style): BasePart
	local size: Vector3 = spec.size
	local floorY = spec.at.Y
	local roomCenter = Vector3.new(spec.at.X, floorY + size.Y / 2, spec.at.Z)
	Terrain:FillBlock(CFrame.new(roomCenter), size, Enum.Material.Air)
	local hatch: Vector3 = spec.hatch
	local shaftHeight = -floorY
	Terrain:FillBlock(
		CFrame.new(hatch.X, floorY + shaftHeight / 2, hatch.Z),
		Vector3.new(8, shaftHeight + 2, 8),
		Enum.Material.Air
	)

	local base = CFrame.new(spec.at.X, floorY, spec.at.Z)
	part(model, "Floor", Vector3.new(size.X, 1, size.Z), base * CFrame.new(0, -0.5, 0), style.wall, style.wallMaterial)
	for _, wall in
		{
			{ Vector3.new(size.X, size.Y, WALL), Vector3.new(0, size.Y / 2, -size.Z / 2) },
			{ Vector3.new(size.X, size.Y, WALL), Vector3.new(0, size.Y / 2, size.Z / 2) },
			{ Vector3.new(WALL, size.Y, size.Z), Vector3.new(-size.X / 2, size.Y / 2, 0) },
			{ Vector3.new(WALL, size.Y, size.Z), Vector3.new(size.X / 2, size.Y / 2, 0) },
		}
	do
		part(model, "Wall", wall[1], base * CFrame.new(wall[2]), style.wall, style.wallMaterial)
	end
	-- Ladder up the shaft (TrussParts are climbable)
	local ladder = Instance.new("TrussPart")
	ladder.Name = "Ladder"
	ladder.Anchored = true
	ladder.Size = Vector3.new(2, shaftHeight, 2)
	ladder.CFrame = CFrame.new(hatch.X + 2.5, floorY + shaftHeight / 2, hatch.Z)
	ladder.Color = Color3.fromRGB(110, 80, 50)
	ladder.Parent = model
	for _, shaft: Vector3 in spec.shafts or {} do
		Terrain:FillBlock(
			CFrame.new(shaft.X, floorY + shaftHeight / 2, shaft.Z),
			Vector3.new(8, shaftHeight + 2, 8),
			Enum.Material.Air
		)
		local shaftLadder = ladder:Clone()
		shaftLadder.CFrame = CFrame.new(shaft.X + 2.5, floorY + shaftHeight / 2, shaft.Z)
		shaftLadder.Parent = model
	end
	-- The trapdoor is this building's Door
	local trapdoor = part(
		model,
		"Door",
		Vector3.new(7, 0.6, 7),
		CFrame.new(hatch.X, -0.3, hatch.Z),
		Color3.fromRGB(100, 70, 40),
		Enum.Material.WoodPlanks
	)
	local light = Instance.new("PointLight")
	light.Range = 18
	light.Brightness = 0.8
	light.Color = Color3.fromRGB(255, 170, 110)
	light.Parent = part(
		model,
		"Torch",
		Vector3.new(0.6, 1.5, 0.6),
		base * CFrame.new(0, size.Y - 2, -size.Z / 2 + 1),
		Color3.fromRGB(255, 160, 80),
		Enum.Material.Neon
	)
	return trapdoor
end

local function lever(model: Model, spec: any)
	local position: Vector3 = spec.lever
	if spec.type == "Crypt" then
		-- the altar candle
		part(
			model,
			"CandleStand",
			Vector3.new(1.2, 3, 1.2),
			CFrame.new(position + Vector3.new(0, 1.5, 0)),
			Color3.fromRGB(160, 140, 90),
			Enum.Material.Metal
		)
		local candle = part(
			model,
			"Lever",
			Vector3.new(0.6, 1.4, 0.6),
			CFrame.new(position + Vector3.new(0, 3.7, 0)),
			Color3.fromRGB(255, 240, 200),
			Enum.Material.SmoothPlastic
		)
		local flame = Instance.new("PointLight")
		flame.Range = 8
		flame.Color = Color3.fromRGB(255, 200, 120)
		flame.Parent = candle
	else
		-- a loose floor plank
		part(
			model,
			"Lever",
			Vector3.new(5, 0.3, 1.2),
			CFrame.new(position + Vector3.new(0, 0.5, 0)),
			Color3.fromRGB(125, 95, 65),
			Enum.Material.WoodPlanks
		)
	end
end

-- Does any underground room's hatch sit inside this building? Then it has no
-- floor part (the trapdoor in the ground is the way down).
local function hasHatchInside(spec: any, all: { any }): boolean
	for _, other in all do
		local hatch = other.hatch
		if hatch then
			local offset = hatch - spec.at
			if math.abs(offset.X) < spec.size.X / 2 and math.abs(offset.Z) < spec.size.Z / 2 and other ~= spec then
				return true
			end
		end
	end
	return false
end

local function buildBuilding(parent: Instance, spec: any, all: { any })
	local style = STYLES[spec.style or "cottage"] or STYLES.cottage
	local model = Instance.new("Model")
	model.Name = spec.name
	model:SetAttribute("BuildingType", spec.type)
	model:SetAttribute("SwitchDiscovery", spec.switchDiscovery)

	local base: CFrame
	local artContainers = false
	if spec.shape == "underground" then
		undergroundShell(model, spec, style)
		base = CFrame.new(spec.at.X, spec.at.Y, spec.at.Z)
	else
		local floorY = spec.floorY or spec.at.Y
		local yaw = if typeof(spec.yaw) == "number" then spec.yaw else FACING_YAW[spec.facing] or 0 -- degrees
		base = CFrame.new(spec.at.X, floorY, spec.at.Z) * CFrame.Angles(0, math.rad(yaw), 0)
		local assets = ServerStorage:FindFirstChild("MapAssets")
		local asset = assets and spec.asset and assets:FindFirstChild(spec.asset)
		local artDoor: Instance? = nil
		if asset and asset:IsA("Model") then
			local shell = asset:Clone()
			shell.Name = "Shell"
			shell:PivotTo(base)
			artDoor = shell:FindFirstChild("Door", true)
			artContainers = shell:GetAttribute("ArtContainers") == true
			shell.Parent = model
		else
			houseShell(model, base, spec.size, style, not hasHatchInside(spec, all))
		end
		if artDoor and artDoor:IsA("BasePart") then
			artDoor.Parent = model -- BreakInService expects the Door as a direct child
		else
			part(
				model,
				"Door",
				Vector3.new(DOOR_WIDTH, DOOR_HEIGHT, WALL * 0.6),
				base * CFrame.new(0, DOOR_HEIGHT / 2, spec.size.Z / 2),
				Color3.fromRGB(110, 70, 35),
				Enum.Material.Wood
			)
		end
	end

	if spec.lever then
		lever(model, spec)
	end
	for i, container in spec.containers do
		containerPart(model, base, container, i, artContainers)
	end
	for _, at in spec.guardPosts or {} do
		guardPost(model, base, at)
	end

	-- Tag last and parent last: services see a complete building
	CollectionService:AddTag(model, MapTags.Building)
	model.Parent = parent
end

---------------------------------------------------------------------------
-- Landmarks
---------------------------------------------------------------------------

local function inn(parent: Instance, spec: any)
	local style = STYLES.inn
	local model = Instance.new("Model")
	model.Name = "The Crooked Inn"
	local base = CFrame.new(spec.at) * CFrame.Angles(0, math.rad(FACING_YAW[spec.facing] or 0), 0)
	local size: Vector3 = spec.size
	-- Taproom: open doorway, flat roof that is the terrace for the rooms upstairs
	local shellStyle =
		{ wall = style.wall, wallMaterial = style.wallMaterial, roof = Color3.fromRGB(120, 95, 70), pitched = false }
	houseShell(model, base, size, shellStyle, true)
	-- Outside stairs along the left wall (in the inn's own space), rising from
	-- the front to the back and ending level with the terrace (roof top = h + 1).
	-- Turned 180 degrees so the wedge's tall end (its local +Z) is at the back.
	local terraceTop = size.Y + 1
	local ramp = Instance.new("WedgePart")
	ramp.Name = "Stairs"
	ramp.Anchored = true
	ramp.Size = Vector3.new(6, terraceTop, size.Z)
	ramp.CFrame = base * CFrame.new(-(size.X / 2 + 4), terraceTop / 2, 0) * CFrame.Angles(0, math.rad(180), 0)
	ramp.Color = Color3.fromRGB(110, 80, 55)
	ramp.Material = Enum.Material.WoodPlanks
	ramp.Parent = model
	local signPart = part(
		model,
		"InnSign",
		Vector3.new(6, 3, 0.4),
		base * CFrame.new(0, size.Y + 3, size.Z / 2),
		Color3.fromRGB(90, 60, 40),
		Enum.Material.Wood
	)
	Build.sign(signPart, Text.get("World.Sign.Inn"), Color3.fromRGB(255, 220, 150), { maxDistance = 60 })
	model.Parent = parent
end

-- A sight for the Village Watch quest (QuestService GhostTour).
local function tagLandmark(target: BasePart, name: string)
	target:SetAttribute("LandmarkName", name)
	CollectionService:AddTag(target, MapTags.Landmark)
end

local function landmarks(parent: Instance, layout: any)
	-- Well on the square
	local well = part(
		parent,
		"Well",
		Vector3.new(4, 7, 7),
		CFrame.new(layout.well + Vector3.new(0, 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(140, 135, 125),
		Enum.Material.Cobblestone
	)
	well.Shape = Enum.PartType.Cylinder
	part(
		parent,
		"WellRoof",
		Vector3.new(8, 0.6, 8),
		CFrame.new(layout.well + Vector3.new(0, 9, 0)),
		Color3.fromRGB(100, 60, 45),
		Enum.Material.WoodPlanks
	)

	local board = part(
		parent,
		"NoticeBoard",
		Vector3.new(8, 6, 0.6),
		CFrame.new(layout.noticeBoard + Vector3.new(0, 4, 0)),
		Color3.fromRGB(110, 80, 50),
		Enum.Material.Wood
	)
	Build.sign(board, Text.get("World.Sign.NoticeBoard"), Color3.fromRGB(240, 230, 200), { maxDistance = 35 })
	tagLandmark(board, "Notice Board")
	tagLandmark(well, "The Well")

	local post = part(
		parent,
		"ConstablePost",
		Vector3.new(16, 10, 14),
		CFrame.new(layout.constablePost + Vector3.new(0, 5, 0)),
		Color3.fromRGB(70, 90, 140),
		Enum.Material.Brick
	)
	Build.sign(post, Text.get("World.Sign.ConstablePost"), Color3.fromRGB(150, 190, 255), { maxDistance = 60 })
	CollectionService:AddTag(post, MapTags.ConstablePost)

	-- Watchtower on the hill: a climbable tower with a lookout platform
	local hill = layout.hill
	local top = Vector3.new(layout.tower.X, hill.height, layout.tower.Z)
	local towerHeight = 26
	local tower = Instance.new("TrussPart")
	tower.Name = "Watchtower"
	tower.Anchored = true
	tower.Size = Vector3.new(4, towerHeight, 4)
	tower.CFrame = CFrame.new(top + Vector3.new(0, towerHeight / 2 - 2, 0))
	tower.Color = Color3.fromRGB(110, 80, 50)
	tower.Parent = parent
	local lookout = part(
		parent,
		"Lookout",
		Vector3.new(12, 1, 12),
		CFrame.new(top + Vector3.new(0, towerHeight - 1.5, 0)),
		Color3.fromRGB(120, 90, 60),
		Enum.Material.WoodPlanks
	)
	tagLandmark(lookout, "Watchtower")
	part(
		parent,
		"LookoutRoof",
		Vector3.new(13, 1, 13),
		CFrame.new(top + Vector3.new(0, towerHeight + 7, 0)),
		Color3.fromRGB(90, 55, 45),
		Enum.Material.Slate
	)

	-- Old Oak around the shrine channel
	local oakTrunk = part(
		parent,
		"OldOak",
		Vector3.new(24, 7, 7),
		CFrame.new(layout.oak + Vector3.new(-12, 12, -12)) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(85, 60, 40),
		Enum.Material.Wood
	)
	oakTrunk.Shape = Enum.PartType.Cylinder
	local canopy = part(
		parent,
		"OldOakCanopy",
		Vector3.one * 34,
		CFrame.new(layout.oak + Vector3.new(-12, 32, -12)),
		Color3.fromRGB(70, 110, 55),
		Enum.Material.Grass
	)
	canopy.Shape = Enum.PartType.Ball
	tagLandmark(oakTrunk, "Old Oak")

	-- Waterwheel by the mill
	local wheel = part(
		parent,
		"Waterwheel",
		Vector3.new(3, 16, 16),
		CFrame.new(layout.waterwheel + Vector3.new(0, 7, 0)),
		Color3.fromRGB(110, 80, 50),
		Enum.Material.WoodPlanks
	)
	wheel.Shape = Enum.PartType.Cylinder
	tagLandmark(wheel, "Waterwheel")

	inn(parent, layout.inn)
end

local function channels(parent: Instance, list: { any })
	for _, spec in list do
		local pad = part(
			parent,
			spec.name,
			Vector3.new(1, 14, 14),
			CFrame.new(spec.at + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(80, 220, 255),
			Enum.Material.Neon
		)
		pad.Shape = Enum.PartType.Cylinder
		pad.CanCollide = false
		pad:SetAttribute("ChannelName", spec.name)
		pad:SetAttribute("GateId", spec.id)
		pad:SetAttribute("EventGateSignal", spec.eventSignal)
		if spec.openEvery then
			pad:SetAttribute("OpenEvery", spec.openEvery)
			pad:SetAttribute("OpenFor", spec.openFor)
		end
		if not spec.hidden then
			-- a far marker: the way out stays findable (the map shows open ones too)
			Build.sign(
				pad,
				spec.name,
				Color3.fromRGB(120, 230, 255),
				{ width = 180, height = 32, maxDistance = 160, alwaysOnTop = true }
			)
		end
		CollectionService:AddTag(pad, MapTags.Channel)
	end
end

local function merchants(parent: Instance, layout: any)
	for _, spec in layout.merchants do
		part(
			parent,
			"Stall",
			Vector3.new(10, 0.6, 6),
			CFrame.new(spec.at + Vector3.new(0, 7, 0)),
			Color3.fromRGB(150, 60, 60),
			Enum.Material.Fabric
		)
		part(
			parent,
			"Counter",
			Vector3.new(8, 3, 2),
			CFrame.new(spec.at + Vector3.new(0, 1.5, 2)),
			Color3.fromRGB(110, 80, 50),
			Enum.Material.Wood
		)
		local fence = part(
			parent,
			spec.name,
			Vector3.new(3, 6, 2),
			CFrame.new(spec.at + Vector3.new(0, 3, -1)),
			Color3.fromRGB(110, 60, 140),
			Enum.Material.Fabric
		)
		Build.sign(fence, spec.name, Color3.fromRGB(230, 180, 255), { maxDistance = 60 })
		CollectionService:AddTag(fence, MapTags.Merchant)
	end
end

local function spawns(parent: Instance, layout: any)
	for i, at in layout.spawns do
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = `MapSpawn{i}`
		spawn.Anchored = true
		spawn.Size = Vector3.new(10, 1, 10)
		spawn.CFrame = CFrame.new(at + Vector3.new(0, 0.5, 0))
		spawn.Transparency = 1
		spawn.CanCollide = false
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Parent = parent
	end
end

-- A generated map replaces the empty test place: hide the Studio baseplate
-- and default spawn so players only arrive at the map's spawn points.
local function clearPlaceholder()
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end
	for _, child in workspace:GetChildren() do
		if child:IsA("SpawnLocation") then
			child.Enabled = false
		end
	end
end

-- Fishing spots on the river's west bank (UPDATE_0.2 §5.1, Pool "River")
local function fishingSpots(parent: Instance, layout: any)
	local river = layout.river
	for i, z in { -120, 0, 120 } do
		local dock = part(
			parent,
			`FishingDock{i}`,
			Vector3.new(6, 0.6, 4),
			CFrame.new(river.x1 - 1, 0.5, z),
			Color3.fromRGB(120, 90, 60),
			Enum.Material.WoodPlanks
		)
		dock:SetAttribute("Pool", "River")
		CollectionService:AddTag(dock, MapTags.FishingSpot)
	end
end

---------------------------------------------------------------------------
-- Hollowmere v2 extras (UPDATE_0.2 WP8): all optional layout fields
---------------------------------------------------------------------------

-- Generic parts: kind "block" (anchored part) or "truss" (climbable).
local function props(parent: Instance, layout: any)
	for _, spec in layout.props or {} do
		local made: BasePart
		if spec.kind == "truss" then
			local truss = Instance.new("TrussPart")
			truss.Name = spec.name
			truss.Anchored = true
			truss.Size = spec.size
			truss.CFrame = CFrame.new(spec.at)
			truss.Color = Color3.fromRGB(110, 80, 50)
			truss.Parent = parent
			made = truss
		else
			made = part(parent, spec.name, spec.size, CFrame.new(spec.at), spec.color, spec.material)
		end
		if spec.landmark then
			tagLandmark(made, spec.landmark)
		end
	end
end

-- Invisible marker parts that services find by tag.
local function marker(parent: Instance, name: string, at: Vector3, size: Vector3, tag: string): BasePart
	local mark = part(
		parent,
		name,
		size,
		CFrame.new(at + Vector3.new(0, size.Y / 2, 0)),
		Color3.new(1, 1, 1),
		Enum.Material.SmoothPlastic
	)
	mark.Transparency = 1
	mark.CanCollide = false
	mark.CanQuery = false
	mark.CanTouch = false
	CollectionService:AddTag(mark, tag)
	return mark
end

local function markers(parent: Instance, layout: any)
	for i, spec in layout.enemySpawns or {} do
		local mark = marker(parent, `EnemySpawn{i}`, spec.at, Vector3.new(2, 1, 2), MapTags.EnemySpawn)
		mark:SetAttribute("EnemyType", spec.type)
		mark:SetAttribute("Count", spec.count or 1)
		mark:SetAttribute("RespawnSeconds", spec.respawn or 600)
	end
	for i, spec in layout.hostileZones or {} do
		local zone = marker(parent, `HostileZone{i}`, spec.at, spec.size, MapTags.HostileZone)
		zone:SetAttribute("ZoneName", spec.name)
	end
	for i, at in layout.waypoints or {} do
		marker(parent, `Waypoint{i}`, at, Vector3.new(2, 1, 2), MapTags.Waypoint)
	end
	for _, spec in layout.questGivers or {} do
		local spot = marker(parent, `QuestGiver{spec.giver}`, spec.at, Vector3.new(2, 1, 2), MapTags.QuestGiver)
		spot:SetAttribute("Giver", spec.giver)
	end
end

-- Extra forest clumps (bandit woods, swamp), keeping a clearing open.
local function woods(parent: Instance, layout: any)
	local woodsRng = Random.new(7)
	for _, clump in layout.woods or {} do
		for _ = 1, clump.count do
			local angle = woodsRng:NextNumber(0, math.pi * 2)
			local distance = woodsRng:NextNumber(clump.clear, clump.radius)
			tree(
				parent,
				clump.at + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance),
				woodsRng:NextNumber(0.8, 1.3)
			)
		end
	end
end

---------------------------------------------------------------------------
-- 0.47A GDE-G02 noncombat utility fixtures (Config/Fixtures, FixtureService)
---------------------------------------------------------------------------

type FixtureLook = { size: Vector3, color: Color3, material: Enum.Material }
local FIXTURE_LOOKS: { [string]: FixtureLook } = {
	Illuminate = { size = Vector3.new(1, 9, 1), color = Color3.fromRGB(60, 55, 50), material = Enum.Material.Metal },
	Levitate = { size = Vector3.new(3, 3, 3), color = Color3.fromRGB(140, 135, 125), material = Enum.Material.Slate },
	Detect = { size = Vector3.new(3, 4, 2), color = Color3.fromRGB(120, 105, 160), material = Enum.Material.Rock },
	Restore = { size = Vector3.new(2, 5, 2), color = Color3.fromRGB(120, 90, 60), material = Enum.Material.Wood },
	RuneRead = { size = Vector3.new(2, 5, 1), color = Color3.fromRGB(160, 150, 130), material = Enum.Material.Granite },
	Ground = { size = Vector3.new(1.5, 8, 1.5), color = Color3.fromRGB(90, 110, 140), material = Enum.Material.Metal },
}
local FIXTURE_SIGN = Color3.fromRGB(200, 180, 255)
local PLANKS = Color3.fromRGB(120, 90, 60)

-- Hidden for now: FixtureService shows it later at `transparency`.
local function hideForNow(target: BasePart, transparency: number)
	target:SetAttribute("ShownTransparency", transparency)
	target.Transparency = 1
	target.CanCollide = false
	target.CanQuery = false
	target.CanTouch = false
end

-- A public container beside a fixture; hidden ones get their tag when revealed.
local function fixtureCache(model: Model, spec: any, hiddenUntilSolved: boolean)
	local look = CONTAINER_LOOKS[spec.type] or CONTAINER_LOOKS.HouseChest
	local chest = part(
		model,
		`{spec.type}Cache`,
		look.size,
		CFrame.new(spec.at + Vector3.new(0, look.size.Y / 2, 0)),
		look.color,
		look.material
	)
	chest:SetAttribute("ContainerType", spec.type)
	chest:SetAttribute("AuthoredLootAccess", "public")
	if hiddenUntilSolved then
		hideForNow(chest, 0)
		chest:SetAttribute("HiddenUntilSolved", true)
		chest:SetAttribute("PendingTag", MapTags.Container)
	else
		CollectionService:AddTag(chest, MapTags.Container)
	end
end

-- Restore: the deck appears when mended; until then a broken stub stands at each end.
local function footbridge(model: Model, span: any)
	local size: Vector3 = span.size
	local alongX = size.X >= size.Z
	local long = if alongX then size.X else size.Z
	local stub = math.min(10, long / 4)
	for _, sign in { -1, 1 } do
		local offset = (long / 2 - stub / 2) * sign
		part(
			model,
			"Broken",
			if alongX then Vector3.new(stub, size.Y, size.Z) else Vector3.new(size.X, size.Y, stub),
			CFrame.new(span.at + if alongX then Vector3.new(offset, 0, 0) else Vector3.new(0, 0, offset)),
			PLANKS,
			Enum.Material.WoodPlanks
		)
	end
	hideForNow(part(model, "Mended", size, CFrame.new(span.at), PLANKS, Enum.Material.WoodPlanks), 0)
end

local function fixtures(parent: Instance, layout: any)
	local folder = Instance.new("Folder")
	folder.Name = "Fixtures"
	folder.Parent = parent
	for _, spec in layout.fixtures or {} do
		local kind = Fixtures.Kinds[spec.kind]
		local look = FIXTURE_LOOKS[spec.kind]
		if not kind or not look then
			warn(`[MapBuilderService] fixture {spec.name} has unknown kind {spec.kind}`)
			continue
		end
		local model = Instance.new("Model")
		model.Name = spec.name
		model.Parent = folder
		local lift = 0
		local socketNames: { string } = {}
		if spec.kind == "Levitate" then
			for _, socket in spec.sockets do
				local pad = part(
					model,
					socket.name,
					Vector3.new(4, 0.4, 4),
					CFrame.new(socket.at + Vector3.new(0, 0.2, 0)),
					Color3.fromRGB(110, 100, 90),
					Enum.Material.Cobblestone
				)
				pad.CanQuery = false
				table.insert(socketNames, socket.name)
			end
			lift = 0.4
			model:SetAttribute("Solution", spec.solution)
			model:SetAttribute("Solved", false)
		end
		local at: Vector3 = if spec.kind == "Levitate" then spec.sockets[1].at else spec.at
		local fixture = part(
			model,
			spec.name,
			look.size,
			CFrame.new(at + Vector3.new(0, lift + look.size.Y / 2, 0)),
			look.color,
			look.material
		)
		fixture:SetAttribute("Fixture", spec.kind)
		fixture:SetAttribute("Access", spec.access or "public")
		if spec.kind == "Illuminate" then
			part(
				fixture,
				"Lamp",
				Vector3.new(1.6, 1.6, 1.6),
				fixture.CFrame * CFrame.new(0, look.size.Y / 2 + 0.8, 0),
				Color3.fromRGB(255, 210, 140),
				Enum.Material.Glass
			)
		elseif spec.kind == "Levitate" then
			fixture:SetAttribute("Sockets", table.concat(socketNames, ","))
			fixture:SetAttribute("Socket", 1)
			if spec.cache then
				fixtureCache(model, spec.cache, true)
			end
		elseif spec.kind == "Detect" then
			fixture:SetAttribute("Clue", spec.clue)
		elseif spec.kind == "Restore" then
			fixture:SetAttribute("RepairSteps", spec.steps or Fixtures.DefaultRepairSteps)
			fixture:SetAttribute("Repaired", 0)
			fixture:SetAttribute("Broken", true)
			if spec.span then
				footbridge(model, spec.span)
			end
		elseif spec.kind == "RuneRead" then
			fixture:SetAttribute("Rune", spec.rune)
		elseif spec.kind == "Ground" then
			fixture:SetAttribute("Steps", spec.steps or Fixtures.DefaultGroundSteps)
			fixture:SetAttribute("Charged", false)
			fixture:SetAttribute("Grounded", 0)
			if spec.span then
				local barrier = part(
					model,
					"Barrier",
					spec.span.size,
					CFrame.new(spec.span.at),
					Color3.fromRGB(120, 200, 255),
					Enum.Material.ForceField
				)
				hideForNow(barrier, 0.3)
			end
			for _, wall in spec.walls or {} do
				part(
					model,
					"AlcoveWall",
					wall.size,
					CFrame.new(wall.at),
					Color3.fromRGB(90, 80, 70),
					Enum.Material.Slate
				)
			end
			if spec.cache then
				fixtureCache(model, spec.cache, false)
			end
		end
		Build.sign(fixture, Text.get(kind.sign), FIXTURE_SIGN, { maxDistance = 30 })
		CollectionService:AddTag(fixture, MapTags.MagicFixture)
	end
end

local function build(layout: any)
	clearPlaceholder()
	terrain(layout)
	local root = Instance.new("Folder")
	root.Name = layout.displayName
	local scenery = Instance.new("Folder")
	scenery.Name = "Scenery"
	scenery.Parent = root
	border(scenery, layout)
	landmarks(scenery, layout)
	spawns(root, layout)
	channels(root, layout.channels)
	if layout.additionalChannels and FeatureFlags.isEnabled("HollowmereAdditionalGates") then
		channels(root, layout.additionalChannels)
	end
	merchants(root, layout)
	if not FeatureFlags.isEnabled("RetireFishing") then
		fishingSpots(root, layout)
	end
	props(scenery, layout)
	markers(root, layout)
	-- 0.47 H release: the layout's utility-magic fixtures (and their hidden
	-- caches) exist only with the Chapter A spells that work them
	if FeatureFlags.isEnabled("Spells047") then
		fixtures(root, layout)
	end
	woods(scenery, layout)
	local buildingsFolder = Instance.new("Folder")
	buildingsFolder.Name = "Buildings"
	buildingsFolder.Parent = root
	root.Parent = workspace
	for _, spec in layout.buildings do
		buildBuilding(buildingsFolder, spec, layout.buildings)
	end
end

-- Hollowmere production H02 (Studio preview only): the golden-sample cottage
-- (ServerStorage.MapAssets.Cottage, H02 art) stands on a levelled pad east of
-- the Village Square, facing it, as a full gameplay building (door break-in,
-- window climb, the layout's two containers). The H01 massing blocks under
-- it are hidden. Nothing happens until that asset exists.
local PREVIEW_COTTAGE = { x = 70, z = -182, floorY = 36, faceTo = Vector3.new(40, 0, -192) }
-- floorY - PAD_DROP is a terrain voxel boundary (4 studs). A filled voxel's
-- surface renders ~2 studs above it, so the ground settles ~2 below the boards,
-- inside the plinth's 3-stud skirt, instead of rounding up through the floor.
local PAD_DROP = 4

local function previewCottage(root: Instance, buildings: { any })
	ArtAssembly.ensure("Cottage") -- from the uploaded asset when this place doesn't hold it yet
	local assets = ServerStorage:FindFirstChild("MapAssets")
	if not (assets and assets:FindFirstChild("Cottage")) then
		return
	end
	local template: any = nil
	for _, spec in buildings do
		if spec.type == "Cottage" and spec.asset == "Cottage" then
			template = spec
			break
		end
	end
	if not template then
		return
	end
	local c = PREVIEW_COTTAGE
	local dir = (c.faceTo - Vector3.new(c.x, 0, c.z)).Unit
	local yaw = math.deg(math.atan2(dir.X, dir.Z))
	local base = CFrame.new(c.x, c.floorY, c.z) * CFrame.Angles(0, math.rad(yaw), 0)
	local size = template.size
	local ground = workspace.Terrain
	-- pad cut on a voxel boundary PAD_DROP below the floor (the plinth hides the
	-- step): clear above, solid ground below, a cobbled apron at the door
	local d = PAD_DROP
	ground:FillBlock(base * CFrame.new(-1, 20 - d, 0.5), Vector3.new(size.X + 10, 40, size.Z + 8), Enum.Material.Air)
	ground:FillBlock(base * CFrame.new(-1, -6 - d, 0.5), Vector3.new(size.X + 10, 12, size.Z + 8), Enum.Material.Ground)
	ground:FillBlock(
		base * CFrame.new(0, -1.25 - d, size.Z / 2 + 4.5),
		Vector3.new(12, 5.5, 7),
		Enum.Material.Cobblestone
	)
	local massing = root:FindFirstChild("H01Massing")
	local blocks: { Instance } = if massing then massing:GetChildren() else {}
	for _, p in blocks do
		if p:IsA("BasePart") then
			local l = base:PointToObjectSpace(p.Position)
			if math.abs(l.X) < size.X / 2 + 9 and math.abs(l.Z) < size.Z / 2 + 8 then
				p.Transparency = 1
				p.CanCollide = false
				p.CanQuery = false
			end
		end
	end
	local spec = table.clone(template)
	spec.name = "Cottage H02 (preview)"
	spec.at = Vector3.new(c.x, c.floorY, c.z)
	spec.floorY = c.floorY
	spec.yaw = yaw
	buildBuilding(root, spec, {})
end

-- Hollowmere production H01 (Studio only): Workspace LandscapePreview =
-- "Hollowmere" builds just the generated landscape (no buildings, NPCs or
-- enemies) so the founder can walk and fly the terrain before architecture.
-- H02 (A8): LandscapePreview = "HollowmereVillage" adds the village core: the
-- graded terrain layer, the two uploaded village-core models with their
-- colliders, glass, lights, doors (standing open for the review walk) and
-- gameplay sockets, and the interiors, cellar and sewer carved out of the
-- terrain. Review only: nothing here is saved into the place.
-- A9: LandscapePreview = "HollowmereBlockout" builds the expanded village-core
-- blockout r6 instead (its own grading layer, plain parts, the same carving),
-- for the founder's spatial review before the architecture is adapted.
local VILLAGE_SPAWN = Vector3.new(84, 0, -212) -- the upper square, facing up Market Street
local function landscapePreview(mode: string): boolean
	local village = mode == "HollowmereVillage"
	local blockout = mode == "HollowmereBlockout"
	local config = (script.Parent.Parent.Parent :: any).Config.Landscape
	local field = LandscapeBuilder.decode(
		require(config.HollowmereLandscape) :: any,
		{ require(config.HollowmereHeightsA) :: any, require(config.HollowmereHeightsB) :: any },
		require(config.HollowmereSurface) :: any
	)
	local layer = if village
		then require(config.HollowmereVillageCore) :: any
		elseif blockout then require(config.HollowmereBlockoutR6) :: any
		else nil
	local graded = if layer then VillageAssembly.grade(field, layer) else 0
	local skip = if village
		then VillageAssembly.clearance(layer, 6)
		elseif blockout then SpatialBlockout.clearance(layer, 6)
		else nil
	-- H01 placeholder massing gives way across the whole village-core window,
	-- except the river bridges (placeholders standing over water)
	local massSkip = if layer
		then function(x: number, z: number): boolean
			if not VillageAssembly.inWindow(layer, x, z) then
				return false
			end
			local d = field.data
			local i = math.clamp(math.round((z + d.extent) / d.cell) + 1, 1, d.size)
			local j = math.clamp(math.round((x + d.extent) / d.cell) + 1, 1, d.size)
			return field.w[i][j] < -500
		end
		else nil
	clearPlaceholder()
	local root = Instance.new("Folder")
	root.Name = "Hollowmere Landscape Preview"
	root:SetAttribute("Revision", field.data.revision)
	local spawnRoles = { square = 1, ["H.D06"] = 2, ["H.D02"] = 3 }
	for _, site in field.data.sites do
		local i = spawnRoles[site.role]
		if i and blockout and i > 1 then
			i = nil -- the r6 layout builds over the H01 building sites: only the square spawn
		end
		if i then
			local spawn = Instance.new("SpawnLocation")
			spawn.Name = `PreviewSpawn{i}`
			spawn.Anchored = true
			spawn.Size = Vector3.new(8, 1, 8)
			local at = if blockout and i == 1
				then SpatialBlockout.spawn
				elseif village and i == 1 then VILLAGE_SPAWN
				else site.at + if i == 1 then Vector3.zero else Vector3.new(0, 0, 18) -- in front of the building
			spawn.CFrame = CFrame.new(at.X, LandscapeBuilder.heightAt(field, at.X, at.Z) + 0.6, at.Z)
			spawn.Transparency = 1
			spawn.Neutral = true
			spawn.Duration = 0
			spawn.Parent = root
		end
	end
	LandscapeBuilder.blocks(field, root, massSkip)
	LandscapeBuilder.falls(field, root)
	root.Parent = workspace
	task.spawn(function()
		local t = os.clock()
		LandscapeBuilder.write(field)
		if village then
			local carved = VillageAssembly.carve(function(x: number, z: number): number
				return LandscapeBuilder.heightAt(field, x, z)
			end)
			local core = VillageAssembly.place(root, true)
			local checked, findings = 0, {} :: { VillageAssembly.Finding }
			if core then
				checked, findings = VillageAssembly.validate(core)
			end
			for _, f in findings do
				warn(`[MapBuilderService] village socket {f.id} ({f.kind}, {f.target}): {f.problem}`)
			end
			print(
				`[MapBuilderService] H02 village core: {graded} graded samples, {carved} air volumes, {if core
					then "placed"
					else "NOT placed"}, sockets {checked - #findings}/{checked} valid`
			)
		elseif blockout then
			local carved = SpatialBlockout.carve(function(x: number, z: number): number
				return LandscapeBuilder.heightAt(field, x, z)
			end)
			local _, parts = SpatialBlockout.build(root)
			print(
				`[MapBuilderService] A9 village-core blockout r6: {graded} graded samples, {carved} air volumes, {parts} parts`
			)
		else
			previewCottage(root, (require(Shared.Config.Layouts.Hollowmere) :: any).buildings)
		end
		local trees = LandscapeBuilder.trees(field, root, skip)
		print(
			`[MapBuilderService] H01 landscape {field.data.revision}: terrain + {trees} trees in {math.round(
				(os.clock() - t) * 10
			) / 10}s`
		)
	end)
	return true
end

function MapBuilderService:Init(_registry)
	local preview = workspace:GetAttribute("LandscapePreview")
	if
		RunService:IsStudio()
		and (preview == "Hollowmere" or preview == "HollowmereVillage" or preview == "HollowmereBlockout")
	then
		landscapePreview(preview :: string)
		return
	end
	if #CollectionService:GetTagged(MapTags.Building) > 0 then
		return -- a hand-built map is already here
	end
	local mapId = PlaceInfo.mapId() or Maps.Order[1]
	local map = Maps.ById[mapId]
	local layoutModule = map and map.layout and Shared.Config.Layouts:FindFirstChild(map.layout)
	local region = Regions.ByMapId[mapId]
	local flag = region and region.flag
	local authored = region ~= nil
		and FeatureFlags.isEnabled("AuthoredWorld")
		and (flag == nil or FeatureFlags.isEnabled(flag))
	if not layoutModule and not authored then
		warn(`[MapBuilderService] No layout for map {mapId}; nothing built`)
		return
	end
	if layoutModule then
		build(require(layoutModule :: ModuleScript) :: any)
	end
	if authored and region then
		local layout = AuthoredWorld.region(region.id)
		if not layoutModule then
			clearPlaceholder()
			spawns(layout.root, layout)
		end
		channels(layout.root, layout.gates)
		layout.root.Parent = workspace
		-- 0.47 D03: the exploration batch (sites, sockets, secret steps, rites,
		-- lineage inscriptions) after the retained buildings that host sockets
		if FeatureFlags.isEnabled("Exploration047") then
			for _, cut in ExploreWorld.terrainCuts(region.id) do -- basement sites on terrain ground
				Terrain:FillBlock(cut.cframe, cut.size, Enum.Material.Air)
			end
			local explore = ExploreWorld.region(region.id, workspace) -- quest anchors keep clear of it
			fixtures(explore, { fixtures = ExploreWorld.fixtureSpecs(region.id) })
			explore.Parent = workspace
		end
	end
end

return MapBuilderService
