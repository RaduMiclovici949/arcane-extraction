--!strict
-- Builds a placeholder Neighborhood when the place has no stations yet
-- (nothing tagged "Station"): a street with house lots (tagged "HomePlot")
-- and a small square with the stations (see Shared/Util/MapTags).
-- A hand-built Neighborhood with the same tags replaces it automatically.
--
-- Layout: square around the origin (spawn + stations), street along -Z with
-- PLOTS lots on both sides.
-- 0.47 F housing: the home appraisal desk (OB-F-06: the "Appraiser" station,
-- AppraisalService's same rules as the Tavern) and the hub's neighborhood
-- site briefs (OB-F-02, Util/HomeSites: site row south of the square; founder
-- FA-0.47-11 removed its public crafting / research / garden / restoration
-- facilities: those run at the player's own home stations).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapTags = require(ReplicatedStorage.Shared.Util.MapTags)
local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local Build = require(script.Parent.Parent.Parent.Util.Build)
local AuthoredWorld = require(script.Parent.Parent.Parent.Util.AuthoredWorld)
local HomeSites = require(script.Parent.Parent.Parent.Util.HomeSites)
local Text = require(ReplicatedStorage.Shared.Util.Text)
local PlaceInfo = require(ReplicatedStorage.Shared.Util.PlaceInfo)
local Crafting = require(ReplicatedStorage.Shared.Config.Crafting)

local NeighborhoodBuilderService = {}

local PLOTS = 8
local PLOT_SIZE = Vector3.new(40, 1, 40)

local part = Build.part
local sign = Build.sign

local function station(parent: Instance, stationType: string, label: string, position: Vector3, color: Color3)
	local booth = part(
		parent,
		stationType,
		Vector3.new(6, 5, 4),
		CFrame.new(position + Vector3.new(0, 2.5, 0)),
		color,
		Enum.Material.Wood
	)
	booth:SetAttribute("Station", stationType)
	sign(booth, label, Color3.new(1, 1, 1))
	CollectionService:AddTag(booth, MapTags.Station)
	return booth
end

local function build()
	local root = Instance.new("Folder")
	root.Name = "Neighborhood"

	if not workspace:FindFirstChild("Baseplate") then
		part(
			root,
			"Ground",
			Vector3.new(600, 2, 600),
			CFrame.new(0, -1, 0),
			Color3.fromRGB(80, 130, 70),
			Enum.Material.Grass
		)
	end

	-- Square with spawn and stations
	part(
		root,
		"Square",
		Vector3.new(70, 0.4, 60),
		CFrame.new(0, 0.2, 0),
		Color3.fromRGB(150, 140, 125),
		Enum.Material.Cobblestone
	)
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
	-- Building stations (UPDATE_0.2 §5): usable once you own that building
	station(root, "Furniture", "FURNITURE", Vector3.new(-34, 0, -8), Color3.fromRGB(160, 100, 80))
	station(root, "Workshop", "WAND WORKSHOP", Vector3.new(-34, 0, 2), Color3.fromRGB(150, 110, 70))
	station(root, "Cauldron", "CAULDRON HUT", Vector3.new(-34, 0, 12), Color3.fromRGB(90, 140, 80))
	station(root, "Enchanting", "ENCHANTING TABLE", Vector3.new(-34, 0, 22), Color3.fromRGB(140, 90, 200))
	station(root, "BroomShed", "BROOM SHED", Vector3.new(34, 0, 2), Color3.fromRGB(150, 120, 60))
	station(root, "Observatory", "OBSERVATORY", Vector3.new(34, 0, 12), Color3.fromRGB(70, 90, 160))
	station(root, "Wardrobe", "WARDROBE", Vector3.new(34, 0, 22), Color3.fromRGB(170, 90, 120))
	-- 0.47 F OB-F-06: home appraisal desk (same AppraisalService rules as the Tavern;
	-- 0.47 H release: built only with RareProvenance, which runs the appraiser)
	if FeatureFlags.isEnabled("RareProvenance") then
		station(
			root,
			"Appraiser",
			Text.get("Ui.HomeSites.BoothAppraiser"),
			Vector3.new(34, 0, -8),
			Color3.fromRGB(200, 170, 90)
		)
	end
	-- 0.47 F professions: the home Greenhouse (usable with your Greenhouse room;
	-- 0.47 H release: built only with Professions047, which runs it)
	if FeatureFlags.isEnabled("Professions047") then
		station(
			root,
			"Greenhouse",
			Text.get("Ui.HomeSites.BoothGreenhouse"),
			Vector3.new(-34, 0, 32),
			Color3.fromRGB(90, 150, 90)
		)
	end
	station(root, "PracticeYard", "PRACTICE YARD", Vector3.new(-16, 0, 30), Color3.fromRGB(170, 140, 90))
	for i = 1, 3 do
		local stand = part(
			root,
			"DummyStand",
			Vector3.new(3, 0.4, 3),
			CFrame.new(-26 + i * 5, 0.2, 40),
			Color3.fromRGB(110, 90, 60),
			Enum.Material.Wood
		)
		CollectionService:AddTag(stand, MapTags.PracticeDummy)
	end
	local circle =
		station(root, "TeleportCircle", "TELEPORT CIRCLE", Vector3.new(16, 0, 30), Color3.fromRGB(120, 200, 255))
	circle.Material = Enum.Material.Neon
	circle.Transparency = 0.4
	-- Fishing pond (needs your own Fishing Pond building). 0.3: fishing removed.
	if not FeatureFlags.isEnabled("RetireFishing") then
		local pond = part(
			root,
			"Pond",
			Vector3.new(14, 0.6, 10),
			CFrame.new(0, 0.3, 44),
			Color3.fromRGB(60, 120, 170),
			Enum.Material.Glass
		)
		pond.Transparency = 0.2
		pond:SetAttribute("Pool", "Pond")
		CollectionService:AddTag(pond, MapTags.FishingSpot)
	end

	local portal = station(root, "TravelTavern", "TO THE TAVERN", Vector3.new(0, 0, 26), Color3.fromRGB(120, 255, 170))
	portal.Material = Enum.Material.Neon
	portal.Transparency = 0.3

	-- Street and lots
	local streetLength = (PLOTS / 2) * (PLOT_SIZE.Z + 6)
	part(
		root,
		"Street",
		Vector3.new(16, 0.3, streetLength),
		CFrame.new(0, 0.15, -30 - streetLength / 2),
		Color3.fromRGB(90, 85, 80),
		Enum.Material.Asphalt
	)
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

	if FeatureFlags.isEnabled("AuthoredWorld") then
		AuthoredWorld.neighborhood(root, PlaceInfo.neighborhoodId() or "H.HOME")
	else
		-- 0.46 WP11: Property Row + Community Hall stations on the placeholder square
		-- (the authored hub builds them inside its Property Row and Community Hall)
		local site = PlaceInfo.neighborhoodId() or "H.HOME"
		station(root, "PropertyRow", "PROPERTY DESK", Vector3.new(-24, 0, 44), Color3.fromRGB(120, 100, 160))
		station(root, "Decor", "DECOR & THEMES", Vector3.new(-12, 0, 52), Color3.fromRGB(170, 110, 140))
		station(root, "Noticeboard", "NOTICEBOARD", Vector3.new(24, 0, 44), Color3.fromRGB(140, 110, 70))
		station(root, "Businesses", "BUSINESS DESK", Vector3.new(12, 0, 52), Color3.fromRGB(170, 140, 60))
		station(root, "Jobs", "CRAFTING & RESEARCH", Vector3.new(0, 0, 56), Color3.fromRGB(90, 120, 170))
		for facility, facilitySite in Crafting.RegionalFacilities do
			if facilitySite == site then
				station(
					root,
					facility,
					string.upper(Crafting.FacilityNames[facility]),
					Vector3.new(34, 0, 32),
					Color3.fromRGB(110, 150, 140)
				)
			end
		end
	end
	-- 0.47 F OB-F-02: the hub's site briefs (both layouts; 0.47 H release: Housing047)
	if FeatureFlags.isEnabled("Housing047") then
		HomeSites.build(root, PlaceInfo.neighborhoodId() or "H.HOME")
	end
	root.Parent = workspace
end

function NeighborhoodBuilderService:Init(_registry)
	if #CollectionService:GetTagged(MapTags.Station) == 0 then
		build()
	end
end

return NeighborhoodBuilderService
