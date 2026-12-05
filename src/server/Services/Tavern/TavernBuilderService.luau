--!strict
-- Builds a walkable placeholder Wizard's Tavern when the place has no
-- stations yet (nothing tagged "Station"). A hand-built tavern with the
-- same tags replaces it automatically (see Shared/Util/MapTags).
--
-- Stations (players walk up and press the prompt; the client opens the screen):
--   Stash         : stash chest   -> equip gear, pack the bag for the next run
--   Quartermaster : free claims   -> starter kit, Frost Bolt
--   MapBoard      : map board     -> pick a map (gear score brackets)
--   Bounties      : Watch bounty board -> wanted counts by region + district (GC.B.18)
--   Appraiser     : appraiser counter -> value and facts of a stash item for a fee (0.47 C03)
--   Shop          : the bar       -> buy gear with gold
--   DummyStand    : training dummy (tag PracticeDummy, Util/TrainingDummy)
--   LineageService: lineage service altar -> Character > Lineage (0.48 Entry048)
--
-- Layout (top-down, entrance at +Z): hall 96 x 72 centered on the origin,
-- bar along the back wall, fireplace on the left, map board on the right.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapTags = require(ReplicatedStorage.Shared.Util.MapTags)
local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local Text = require(ReplicatedStorage.Shared.Util.Text)
local AuthoredWorld = require(script.Parent.Parent.Parent.Util.AuthoredWorld)
local Build = require(script.Parent.Parent.Parent.Util.Build)
local TrainingDummy = require(script.Parent.Parent.Parent.Util.TrainingDummy)

local TavernBuilderService = {}

local WIDTH = 96
local DEPTH = 72
local HEIGHT = 18
local WALL = 2

local WOOD = Color3.fromRGB(110, 75, 45)
local DARK_WOOD = Color3.fromRGB(70, 45, 28)
local STONE = Color3.fromRGB(120, 110, 100)

local part = Build.part
local sign = Build.sign

local function lamp(parent: Instance, position: Vector3)
	local bulb = part(
		parent,
		"Lantern",
		Vector3.new(1.4, 1.8, 1.4),
		CFrame.new(position),
		Color3.fromRGB(255, 190, 110),
		Enum.Material.Neon
	)
	bulb.CanCollide = false
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 180, 110)
	light.Range = 26
	light.Brightness = 1.6
	light.Shadows = true
	light.Parent = bulb
end

-- Simple block figure standing behind a station (placeholder NPC)
local function figure(parent: Instance, name: string, position: Vector3, robe: Color3, facing: Vector3)
	local model = Instance.new("Model")
	model.Name = name
	local look = CFrame.lookAt(position, position + facing)
	part(model, "Body", Vector3.new(3, 5, 2), look * CFrame.new(0, 2.5, 0), robe, Enum.Material.Fabric)
	part(model, "Head", Vector3.new(2, 2, 2), look * CFrame.new(0, 6, 0), Color3.fromRGB(235, 200, 170))
	local hat = part(model, "Hat", Vector3.new(2.6, 3, 2.6), look * CFrame.new(0, 8.2, 0), robe, Enum.Material.Fabric)
	hat.Shape = Enum.PartType.Block
	model.Parent = parent
end

local function station(part_: BasePart, stationType: string, label: string, color: Color3)
	part_:SetAttribute("Station", stationType)
	sign(part_, label, color)
	CollectionService:AddTag(part_, MapTags.Station)
end

local function table_(parent: Instance, position: Vector3)
	part(
		parent,
		"TableTop",
		Vector3.new(8, 0.6, 5),
		CFrame.new(position + Vector3.new(0, 3, 0)),
		WOOD,
		Enum.Material.Wood
	)
	part(
		parent,
		"TableLeg",
		Vector3.new(1, 3, 1),
		CFrame.new(position + Vector3.new(0, 1.5, 0)),
		DARK_WOOD,
		Enum.Material.Wood
	)
	for _, offset in { Vector3.new(-5.5, 0, 0), Vector3.new(5.5, 0, 0) } do
		part(
			parent,
			"Stool",
			Vector3.new(2, 2, 2),
			CFrame.new(position + offset + Vector3.new(0, 1, 0)),
			DARK_WOOD,
			Enum.Material.Wood
		)
	end
	local candle = part(
		parent,
		"Candle",
		Vector3.new(0.4, 0.8, 0.4),
		CFrame.new(position + Vector3.new(0, 3.7, 0)),
		Color3.fromRGB(255, 220, 150),
		Enum.Material.Neon
	)
	candle.CanCollide = false
end

local function authoredAnchors(parent: Instance)
	local function anchor(id: string, x: number, z: number)
		local marker = Instance.new("Part")
		marker.Name = id
		marker.Size = Vector3.one
		marker.Position = Vector3.new(x, 1, z)
		marker.Anchored = true
		marker.Transparency = 1
		marker.CanCollide = false
		marker.CanTouch = false
		marker.CanQuery = false
		marker:SetAttribute("Anchor", id)
		marker.Parent = parent
		CollectionService:AddTag(marker, MapTags.Anchor)
	end

	anchor("TAVERN.route", 12, -11)
	anchor("TAVERN.shelter", 11, -20)
	-- Work points are on the accessible side of the bar, forge and map board.
	anchor("T.N1.work", 0, -21)
	anchor("T.N3.work", 32, 4)
	anchor("T.N4.work", 10, -21)
	anchor("T.N7.work", 42, 17)
	-- Give actors distinct destinations so they can clear the common waypoint.
	for index, id in { "T.N1", "T.N3", "T.N4", "T.N7" } do
		anchor(id .. ".home", 4 + index * 3, 31)
		anchor(id .. ".leisure", 5 + index * 3, 10)
	end
end

local function build()
	local root = Instance.new("Folder")
	root.Name = "Tavern"

	local hx, hz = WIDTH / 2, DEPTH / 2
	-- Floor, ceiling, walls (entrance gap in the front wall)
	part(root, "Floor", Vector3.new(WIDTH, 1, DEPTH), CFrame.new(0, 0.5, 0), WOOD, Enum.Material.WoodPlanks)
	part(
		root,
		"Ceiling",
		Vector3.new(WIDTH + 4, 1, DEPTH + 4),
		CFrame.new(0, HEIGHT + 0.5, 0),
		DARK_WOOD,
		Enum.Material.Wood
	)
	part(
		root,
		"BackWall",
		Vector3.new(WIDTH, HEIGHT, WALL),
		CFrame.new(0, HEIGHT / 2, -hz),
		STONE,
		Enum.Material.Cobblestone
	)
	part(
		root,
		"LeftWall",
		Vector3.new(WALL, HEIGHT, DEPTH),
		CFrame.new(-hx, HEIGHT / 2, 0),
		STONE,
		Enum.Material.Cobblestone
	)
	part(
		root,
		"RightWall",
		Vector3.new(WALL, HEIGHT, DEPTH),
		CFrame.new(hx, HEIGHT / 2, 0),
		STONE,
		Enum.Material.Cobblestone
	)
	local doorWidth = 12
	local side = (WIDTH - doorWidth) / 2
	part(
		root,
		"FrontLeft",
		Vector3.new(side, HEIGHT, WALL),
		CFrame.new(-(doorWidth + side) / 2, HEIGHT / 2, hz),
		STONE,
		Enum.Material.Cobblestone
	)
	part(
		root,
		"FrontRight",
		Vector3.new(side, HEIGHT, WALL),
		CFrame.new((doorWidth + side) / 2, HEIGHT / 2, hz),
		STONE,
		Enum.Material.Cobblestone
	)
	part(
		root,
		"Lintel",
		Vector3.new(doorWidth, HEIGHT - 12, WALL),
		CFrame.new(0, 12 + (HEIGHT - 12) / 2, hz),
		STONE,
		Enum.Material.Cobblestone
	)
	-- Ceiling beams
	for x = -36, 36, 18 do
		part(root, "Beam", Vector3.new(2, 2, DEPTH), CFrame.new(x, HEIGHT - 1, 0), DARK_WOOD, Enum.Material.Wood)
	end

	-- Spawn in the middle of the hall
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "TavernSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = CFrame.new(0, 1.1, 14)
	spawn.Color = Color3.fromRGB(130, 90, 55)
	spawn.Material = Enum.Material.Fabric -- looks like a rug
	spawn.Duration = 0
	spawn.Parent = root

	-- Bar along the back wall = SHOP
	local bar = part(root, "Bar", Vector3.new(36, 4, 4), CFrame.new(0, 3, -hz + 10), DARK_WOOD, Enum.Material.Wood)
	part(root, "BarTop", Vector3.new(37, 0.5, 5), CFrame.new(0, 5.25, -hz + 10), WOOD, Enum.Material.Wood)
	part(root, "Shelves", Vector3.new(30, 10, 1.5), CFrame.new(0, 7, -hz + 2), DARK_WOOD, Enum.Material.Wood)
	for x = -12, 12, 4 do
		local bottle = part(
			root,
			"Bottle",
			Vector3.new(0.8, 1.6, 0.8),
			CFrame.new(x, 9, -hz + 2.6),
			Color3.fromHSV(((x + 12) / 24) * 0.8, 0.6, 0.9),
			Enum.Material.Glass
		)
		bottle.CanCollide = false
	end
	figure(root, "Shopkeeper", Vector3.new(0, 1, -hz + 6), Color3.fromRGB(120, 40, 40), Vector3.new(0, 0, 1))
	station(bar, "Shop", "SHOP", Color3.fromRGB(255, 210, 90))

	-- Stash chest, left side near the fireplace
	local chest = part(
		root,
		"StashChest",
		Vector3.new(6, 3.5, 4),
		CFrame.new(-hx + 8, 2.75, -6),
		Color3.fromRGB(140, 95, 40),
		Enum.Material.Wood
	)
	part(
		root,
		"ChestBand",
		Vector3.new(6.2, 0.6, 4.2),
		CFrame.new(-hx + 8, 3.6, -6),
		Color3.fromRGB(200, 170, 80),
		Enum.Material.Metal
	)
	station(chest, "Stash", "STASH", Color3.fromRGB(255, 230, 160))

	-- Fireplace on the left wall
	part(root, "Hearth", Vector3.new(4, 10, 14), CFrame.new(-hx + 3, 6, 14), STONE, Enum.Material.Slate)
	local fire = part(
		root,
		"FireGlow",
		Vector3.new(2, 2, 6),
		CFrame.new(-hx + 5, 2, 14),
		Color3.fromRGB(255, 120, 40),
		Enum.Material.Neon
	)
	fire.CanCollide = false
	local flames = Instance.new("Fire")
	flames.Size = 6
	flames.Heat = 8
	flames.Parent = fire
	local fireLight = Instance.new("PointLight")
	fireLight.Color = Color3.fromRGB(255, 140, 60)
	fireLight.Range = 30
	fireLight.Brightness = 2
	fireLight.Parent = fire

	-- Quartermaster (free claims), right side
	local desk = part(
		root,
		"QuartermasterDesk",
		Vector3.new(4, 4, 12),
		CFrame.new(hx - 10, 3, -10),
		DARK_WOOD,
		Enum.Material.Wood
	)
	figure(root, "Quartermaster", Vector3.new(hx - 6, 1, -10), Color3.fromRGB(40, 70, 130), Vector3.new(-1, 0, 0))
	station(desk, "Quartermaster", "FREE GEAR", Color3.fromRGB(140, 200, 255))

	-- Map board on the right wall, near the entrance
	local board = part(
		root,
		"MapBoard",
		Vector3.new(1, 10, 16),
		CFrame.new(hx - 1.5, 7, 18),
		Color3.fromRGB(80, 60, 40),
		Enum.Material.Wood
	)
	part(
		root,
		"MapParchment",
		Vector3.new(0.4, 8, 14),
		CFrame.new(hx - 2.2, 7, 18),
		Color3.fromRGB(230, 215, 170),
		Enum.Material.Fabric
	)
	station(board, "MapBoard", "MAPS", Color3.fromRGB(160, 255, 170))

	-- 0.46 A11 / M6.S1: Restoration Sigil shrine beside the map board
	local shrine = part(
		root,
		"SigilShrine",
		Vector3.new(3, 4, 3),
		CFrame.new(hx - 5, 2.5, 8),
		Color3.fromRGB(120, 100, 170),
		Enum.Material.Marble
	)
	station(shrine, "SigilShrine", "SIGILS", Color3.fromRGB(200, 170, 255))

	-- 0.46 GC.B.18: Watch bounty board (districts only, every server: HubBountyService)
	local bounties = part(
		root,
		"BountyBoard",
		Vector3.new(1, 8, 8),
		CFrame.new(hx - 1.5, 6, -24),
		Color3.fromRGB(60, 70, 110),
		Enum.Material.Wood
	)
	station(bounties, "Bounties", "WATCH BOUNTIES", Color3.fromRGB(150, 190, 255))

	-- 0.47 C03: the appraiser's counter (AppraisalService, RareProvenance flag;
	-- 0.47 H release: built only while that flag is on)
	if FeatureFlags.isEnabled("RareProvenance") then
		local appraiser = part(
			root,
			"AppraiserCounter",
			Vector3.new(3, 3.5, 4),
			CFrame.new(hx - 5, 2.25, -19),
			DARK_WOOD,
			Enum.Material.Wood
		)
		station(appraiser, "Appraiser", "APPRAISER", Color3.fromRGB(240, 228, 66))
	end

	-- Lore book on a stand by the fireplace (UPDATE_0.2 §3.6)
	local stand =
		part(root, "LoreBook", Vector3.new(3, 3.5, 2), CFrame.new(-hx + 8, 2.25, 26), DARK_WOOD, Enum.Material.Wood)
	station(stand, "LoreBook", "LORE BOOK", Color3.fromRGB(230, 200, 140))

	-- 0.47A School Archive: choose your school once, study Research spells
	-- without a house (SchoolStudyService); shelves behind the lectern.
	-- FA-0.47-16: only while SpellLearning047 is on.
	if FeatureFlags.isEnabled("SpellLearning047") then
		part(root, "ArchiveShelves", Vector3.new(12, 10, 1.5), CFrame.new(-30, 6, -35), DARK_WOOD, Enum.Material.Wood)
		local archive = part(
			root,
			"SchoolArchive",
			Vector3.new(4, 3.5, 2.5),
			CFrame.new(-30, 2.25, -31),
			DARK_WOOD,
			Enum.Material.Wood
		)
		station(archive, "SchoolArchive", "SCHOOL ARCHIVE", Color3.fromRGB(190, 170, 255))
	end

	-- 0.48 founder amendment (Entry048): the lineage service across from the
	-- School Archive. After the prologue, more lineages are acquired here
	-- (tickets, the premium roll, guaranteed purchases, Aether Shards); the
	-- prompt opens Character > Lineage (MainMenuController).
	if FeatureFlags.isEnabled("Entry048") and FeatureFlags.isEnabled("Identities") then
		local altar = part(
			root,
			"LineageService",
			Vector3.new(4, 3.5, 2.5),
			CFrame.new(30, 2.25, -31),
			DARK_WOOD,
			Enum.Material.Wood
		)
		local crystal = part(
			root,
			"LineageCrystal",
			Vector3.new(1.4, 2.6, 1.4),
			CFrame.new(30, 5.3, -31) * CFrame.Angles(0, math.rad(45), 0),
			Color3.fromRGB(150, 220, 255),
			Enum.Material.Neon
		)
		crystal.CanCollide = false
		station(altar, "LineageService", Text.get("Entry.StationSign"), Color3.fromRGB(150, 220, 255))
	end

	-- Wardrobe: wear unlocked hats, robe dyes, titles, auras
	local wardrobe =
		part(root, "Wardrobe", Vector3.new(4, 8, 2), CFrame.new(-hx + 3, 5, -22), DARK_WOOD, Enum.Material.Wood)
	station(wardrobe, "Wardrobe", "WARDROBE", Color3.fromRGB(240, 170, 200))

	-- Quest board (every quest) + Pip the Fence (UPDATE_0.2 WP7)
	local questBoard =
		part(root, "QuestBoard", Vector3.new(0.5, 5, 6), CFrame.new(-hx + 1, 4.5, -12), DARK_WOOD, Enum.Material.Wood)
	station(questBoard, "Quests", "QUESTS", Color3.fromRGB(255, 190, 120))
	local pip =
		part(root, "PipSpot", Vector3.new(2, 0.2, 2), CFrame.new(-hx + 6, 1.1, -8), DARK_WOOD, Enum.Material.Wood)
	pip.Transparency = 1
	pip.CanCollide = false
	pip:SetAttribute("Giver", "Pip")
	CollectionService:AddTag(pip, MapTags.QuestGiver)

	-- Workbench: salvage valuables, craft lockpicks / charges / heal scrolls (UPDATE_0.2 WP4)
	local bench =
		part(root, "Workbench", Vector3.new(8, 3.5, 4), CFrame.new(hx - 10, 2.25, 6), WOOD, Enum.Material.WoodPlanks)
	station(bench, "Workbench", "WORKBENCH", Color3.fromRGB(255, 200, 140))

	-- Portal to the Neighborhood, left of the entrance
	local portal = part(
		root,
		"NeighborhoodPortal",
		Vector3.new(1, 10, 7),
		CFrame.new(-hx + 1.6, 6, 26),
		Color3.fromRGB(120, 255, 170),
		Enum.Material.Neon
	)
	portal.Transparency = 0.3
	station(portal, "TravelNeighborhood", "TO YOUR HOUSE", Color3.fromRGB(150, 255, 190))

	-- 0.46 RB.3: training corner (the tutorial's Attack step; also free practice)
	local dummyStand = part(
		root,
		"DummyStand",
		Vector3.new(3, 0.4, 3),
		CFrame.new(-36, 1.2, 8),
		Color3.fromRGB(110, 90, 60),
		Enum.Material.Wood
	)
	CollectionService:AddTag(dummyStand, MapTags.PracticeDummy)

	-- 0.48 final acceptance (IndoorMagic048): the hall is a non-casting
	-- social space; the training corner around the stand stays a practice
	-- zone (Shared/Util/CastZones). Invisible, never collides or blocks rays.
	local noCast = Instance.new("Part")
	noCast.Name = "NoCastHall"
	noCast.Anchored = true
	noCast.CanCollide = false
	noCast.CanQuery = false
	noCast.CanTouch = false
	noCast.Transparency = 1
	noCast.Size = Vector3.new(WIDTH, HEIGHT + 2, DEPTH)
	noCast.CFrame = CFrame.new(0, HEIGHT / 2, 0)
	noCast.Parent = root
	CollectionService:AddTag(noCast, MapTags.NoCastZone)

	-- Tables and lanterns for atmosphere
	for _, position in
		{
			Vector3.new(-20, 1, 0),
			Vector3.new(20, 1, 0),
			Vector3.new(-20, 1, 22),
			Vector3.new(20, 1, 22),
			Vector3.new(0, 1, -2),
		}
	do
		table_(root, position)
	end
	for x = -36, 36, 24 do
		for z = -20, 20, 20 do
			lamp(root, Vector3.new(x, HEIGHT - 3, z))
		end
	end

	authoredAnchors(root)
	if FeatureFlags.isEnabled("AuthoredWorld") then
		AuthoredWorld.anchors(root, "TAVERN", Vector3.new(10, 1, 28))
	end
	root.Parent = workspace
end

function TavernBuilderService:Init(_registry)
	if #CollectionService:GetTagged(MapTags.Station) == 0 then
		build()
	end
end

-- Dummies on every "PracticeDummy" stand (built or hand-placed): the
-- tutorial's Attack step needs one in the hub (RB.3).
function TavernBuilderService:Start()
	TrainingDummy.spawnAll()
end

return TavernBuilderService
