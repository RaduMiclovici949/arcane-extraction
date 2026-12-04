--!strict
-- Owns House.Tier (DESIGN §8): buying the house and upgrading it, and the
-- player's plot in this Neighborhood server (assigned per session, not saved).
--
-- Also owns House.Furniture (v5: what stands on each furniture spot, from
-- unlocked blueprints) and draws your plot: house, building markers, trophy
-- wall (RaidService's Trophies), lore shelf, furniture.
--
-- Also sends the HomeSnapshot (house tier + buildings + research) that the
-- Neighborhood UI shows. BuildingService and ResearchService call PushSnapshot
-- after they change their own fields; they report their parts through
-- Describe(), so each field still has exactly one writer.
--
-- 0.46 WP11 (M8.6): the house is a fixed, walk-in architecture per tier
-- (floor, walls with a door, roof; Util/Placement.houseSize) dressed in the
-- chosen Interior / Exterior themes (DecorService owns House.Theme and the
-- placed furniture, drawn by DecorService:Draw). The plot part carries the
-- attribute OwnerUserId so the owner's client can preview placements on it.
-- The snapshot also carries decor, businesses and estate (their owners' Describe).
-- 0.47 F housing: and the property rooms (Shared/Util/PropertyRooms, derived
-- from the house + facility buildings; no save field).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Houses = require(Shared.Config.Houses)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local Lore = require(Shared.Config.Lore)
local Furniture = require(Shared.Config.Furniture)
local MapTags = require(Shared.Util.MapTags)
local Relocation = require(Shared.Util.Relocation)
local Placement = require(Shared.Util.Placement)
local EstateRules = require(Shared.Util.EstateRules)
local PropertyRooms = require(Shared.Util.PropertyRooms)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local CollectionRules = require(Shared.Util.CollectionRules)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Clock = require(Util.Clock)
local Build = require(Util.Build)

local HouseService = {}

local DataService
local BuildingService
local ResearchService
local UnlockService: any
local DecorService: any
local BusinessService: any
local EstateService: any
local plots: { [Player]: BasePart } = {}

local HomeSnapshot = Net.get("HomeSnapshot")
local Notify = Net.get("Notify")
local canRequestUpgrade = RateLimit.new(0.5)

local HOUSE_MODEL = "HouseModel"

-- 0.3: this player's plot part in this server (house visits), or nil.
function HouseService:GetPlot(player: Player): BasePart?
	return plots[player]
end

function HouseService:GetTier(player: Player): number
	local data = DataService:GetData(player)
	return if data then data.House.Tier else 0
end

function HouseService:GetBuildingSlots(player: Player): number
	local tier = self:GetTier(player)
	return if tier > 0 then Houses.Tiers[tier].buildingSlots else 0
end

---------------------------------------------------------------------------
-- Plot visuals (placeholder: a box that grows with the tier)
---------------------------------------------------------------------------

local function freePlot(): BasePart?
	local taken: { [BasePart]: boolean } = {}
	for _, plot in plots do
		taken[plot] = true
	end
	local candidates = CollectionService:GetTagged(MapTags.HomePlot)
	table.sort(candidates, function(a, b)
		return ((a:GetAttribute("Index") :: number?) or 0) < ((b:GetAttribute("Index") :: number?) or 0)
	end)
	for _, plot in candidates do
		if plot:IsA("BasePart") and not taken[plot] then
			return plot
		end
	end
	return nil
end

local function refreshPlot(player: Player)
	local plot = plots[player]
	if not plot then
		return
	end
	local old = plot:FindFirstChild(HOUSE_MODEL)
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = HOUSE_MODEL
	local tier = HouseService:GetTier(player)

	local signPart = Build.part(
		model,
		"Sign",
		Vector3.new(4, 3, 0.4),
		plot.CFrame * CFrame.new(0, plot.Size.Y / 2 + 2, plot.Size.Z / 2 - 2),
		Color3.fromRGB(110, 75, 45)
	)
	Build.sign(
		signPart,
		if tier > 0
			then `{player.DisplayName}'s {Houses.Tiers[tier].displayName}`
			else `{player.DisplayName}'s empty lot`,
		Color3.new(1, 1, 1),
		{ width = 200, height = 40 }
	)

	local data = DataService:GetData(player)
	if tier > 0 then
		-- Fixed architecture (M8.6): floor, four walls with a front door, roof
		local size, centerZ = Placement.houseSize(tier)
		local theme = data and data.House.Theme
		local inside = EstateRules.themeOf(theme, "Interior")
		local outside = EstateRules.themeOf(theme, "Exterior")
		local function material(name: string, fallback: Enum.Material): Enum.Material
			local ok, value = pcall(function()
				return (Enum.Material :: any)[name]
			end)
			return if ok and value then value else fallback
		end
		local wallMaterial = material(outside.material, Enum.Material.Brick)
		local base = plot.CFrame * CFrame.new(0, plot.Size.Y / 2, centerZ)
		local floor = Build.part(
			model,
			"Floor",
			Vector3.new(size.X, 0.4, size.Z),
			base * CFrame.new(0, 0.2, 0),
			inside.color,
			material(inside.material, Enum.Material.WoodPlanks)
		)
		floor:SetAttribute("ThemeInterior", inside.id)
		local wallY = size.Y / 2 + 0.4
		local door = 5
		local sideLength = (size.X - door) / 2
		local walls: { { name: string, size: Vector3, at: CFrame } } = {
			{ name = "BackWall", size = Vector3.new(size.X, size.Y, 1), at = CFrame.new(0, wallY, -size.Z / 2 + 0.5) },
			{ name = "LeftWall", size = Vector3.new(1, size.Y, size.Z), at = CFrame.new(-size.X / 2 + 0.5, wallY, 0) },
			{ name = "RightWall", size = Vector3.new(1, size.Y, size.Z), at = CFrame.new(size.X / 2 - 0.5, wallY, 0) },
			{
				name = "FrontLeft",
				size = Vector3.new(sideLength, size.Y, 1),
				at = CFrame.new(-(door + sideLength) / 2, wallY, size.Z / 2 - 0.5),
			},
			{
				name = "FrontRight",
				size = Vector3.new(sideLength, size.Y, 1),
				at = CFrame.new((door + sideLength) / 2, wallY, size.Z / 2 - 0.5),
			},
			{
				name = "Lintel",
				size = Vector3.new(door, size.Y - 7, 1),
				at = CFrame.new(0, 0.4 + 7 + (size.Y - 7) / 2, size.Z / 2 - 0.5),
			},
		}
		for _, wall in walls do
			local part = Build.part(model, wall.name, wall.size, base * wall.at, outside.color, wallMaterial)
			part:SetAttribute("ThemeExterior", outside.id)
		end
		-- Interior trim along the floor edge (the interior theme's accent)
		Build.part(
			model,
			"Trim",
			Vector3.new(size.X - 2, 0.6, 0.3),
			base * CFrame.new(0, 0.7, -size.Z / 2 + 1.15),
			inside.accent,
			Enum.Material.Wood
		)
		local roof = Instance.new("WedgePart")
		roof.Name = "Roof"
		roof.Anchored = true
		roof.Size = Vector3.new(size.X + 2, 4 + tier, size.Z + 2)
		roof.CFrame = base * CFrame.new(0, size.Y + 0.4 + roof.Size.Y / 2, 0)
		roof.Color = outside.accent
		roof.Material = material("Slate", Enum.Material.Slate)
		roof.Parent = model
	end

	-- Building markers along the front of the lot
	for i, building in BuildingService:Describe(player) do
		local markerSize = Vector3.new(5, 3 + building.level * 1.5, 5)
		local at = plot.CFrame
			* CFrame.new(-plot.Size.X / 2 + 4 + (i - 1) * 7, plot.Size.Y / 2 + markerSize.Y / 2, plot.Size.Z / 2 - 7)
		local color = if building.kind == "Research" then Color3.fromRGB(110, 90, 200) else Color3.fromRGB(90, 180, 110)
		local marker = Build.part(model, building.displayName, markerSize, at, color)
		Build.sign(
			marker,
			`{building.displayName} L{building.level}`,
			Color3.new(1, 1, 1),
			{ width = 140, height = 28, maxDistance = 60 }
		)
	end

	if data and tier > 0 then
		-- Trophy wall: your 5 most valuable extracted items (UPDATE_0.2 §5)
		local wall = Build.part(
			model,
			"TrophyWall",
			Vector3.new(10, 6, 0.6),
			plot.CFrame * CFrame.new(plot.Size.X / 2 - 7, plot.Size.Y / 2 + 3, -plot.Size.Z / 2 + 3),
			Color3.fromRGB(70, 50, 35),
			Enum.Material.Wood
		)
		local lines: { string } = { "TROPHIES" }
		for i, trophy in (data.Trophies or {}) :: { any } do
			local template = Items[trophy.id]
			table.insert(lines, `{i}. {if template then template.displayName else trophy.id} ({trophy.value}g)`)
		end
		Build.sign(
			wall,
			table.concat(lines, "\n"),
			Color3.fromRGB(255, 220, 130),
			{ width = 220, height = 110, maxDistance = 60 }
		)
		-- 0.47 G seams (OB-G-25): the earned display plaques (collection
		-- Plaque_<collection>, Grimoire Trophy_Grimoire<chapter>) beside the
		-- trophy wall: one greybox tile per plaque (gold = collection, violet =
		-- Grimoire) on a board, labelled by one sign. Recognition from the
		-- permanent unlocks only (Shared/Util/CollectionRules.displayPlaques),
		-- never an item; nothing is drawn before the first plaque.
		local plaques = CollectionRules.displayPlaques(data)
		if #plaques > 0 then
			local columns = 6
			local rows = math.ceil(#plaques / columns)
			local board = Build.part(
				model,
				"PlaqueWall",
				Vector3.new(10, 1.2 + rows * 1.1, 0.6),
				-- along the lot's side edge next to the trophy wall, facing in
				plot.CFrame
					* CFrame.new(plot.Size.X / 2 - 1.5, plot.Size.Y / 2 + 1 + (rows * 1.1) / 2, -plot.Size.Z / 2 + 11)
					* CFrame.Angles(0, math.pi / 2, 0),
				Color3.fromRGB(60, 45, 32),
				Enum.Material.Wood
			)
			local names: { string } = { Text.format("House.PlaqueHeader", { count = #plaques }) }
			for index, plaque in plaques do
				local column = (index - 1) % columns
				local row = math.floor((index - 1) / columns)
				local tile = Build.part(
					model,
					`Plaque:{plaque.id}`,
					Vector3.new(1.3, 0.8, 0.2),
					board.CFrame
						* CFrame.new(-4.1 + column * 1.6, board.Size.Y / 2 - 0.85 - row * 1.1, -board.Size.Z / 2 - 0.1),
					if plaque.kind == "Grimoire" then Color3.fromRGB(150, 110, 210) else Color3.fromRGB(230, 190, 90),
					Enum.Material.Metal
				)
				tile:SetAttribute("Plaque", plaque.id)
				tile:SetAttribute("PlaqueLabel", plaque.label)
				if index <= 8 then
					table.insert(names, plaque.label)
				end
			end
			if #plaques > 8 then
				table.insert(names, Text.format("House.PlaqueMore", { count = #plaques - 8 }))
			end
			Build.sign(
				board,
				table.concat(names, "\n"),
				Color3.fromRGB(240, 215, 150),
				{ width = 220, height = 120, maxDistance = 60 }
			)
		end
		-- Lore shelf: lore pages found
		local pages = 0
		for id in data.Unlocks do
			if string.sub(id, 1, 5) == "Lore_" then
				pages += 1
			end
		end
		local shelf = Build.part(
			model,
			"LoreShelf",
			Vector3.new(4, 5, 1.5),
			plot.CFrame * CFrame.new(-plot.Size.X / 2 + 4, plot.Size.Y / 2 + 2.5, -plot.Size.Z / 2 + 3),
			Color3.fromRGB(95, 65, 40),
			Enum.Material.Wood
		)
		Build.sign(
			shelf,
			`Lore {pages}/{#Lore}`,
			Color3.fromRGB(230, 200, 140),
			{ width = 120, height = 30, maxDistance = 50 }
		)
		-- Furniture on its legacy spots, along the inside of the back wall
		for index, spot in Furniture.Spots do
			local def = Furniture.ById[data.House.Furniture and data.House.Furniture[spot] or ""]
			if def then
				local area = Placement.spotRect(tier, index)
				Build.part(
					model,
					def.displayName,
					def.size,
					plot.CFrame
						* CFrame.new(
							(area.minX + area.maxX) / 2,
							plot.Size.Y / 2 + 0.4 + def.size.Y / 2,
							(area.minZ + area.maxZ) / 2
						),
					def.color,
					Enum.Material.Fabric
				)
			end
		end
	end

	model.Parent = plot
	DecorService:Draw(player)
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

-- Sends the full Neighborhood state to the client and refreshes the plot.
function HouseService:PushSnapshot(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	HomeSnapshot:FireClient(player, {
		houseTier = data.House.Tier,
		facilityTier = Relocation.facilityTier(data),
		neighborhood = Relocation.current(data).id,
		buildingSlots = self:GetBuildingSlots(player),
		buildings = BuildingService:Describe(player),
		research = ResearchService:Describe(player),
		furniture = data.House.Furniture,
		-- 0.47 F housing: unlocks + quest / chronicle rights + displayable items
		ownedFurniture = DecorService:OwnedFurniture(player),
		-- 0.47 F: the six property rooms (0.47 H release: Housing047; off = none shown)
		rooms = if FeatureFlags.isEnabled("Housing047") then PropertyRooms.describe(data) else {},
		decor = DecorService:Describe(player),
		businesses = BusinessService:Describe(player),
		estate = EstateService:Describe(player),
		level = data.Level or 1,
		gold = DataService:GetGold(player),
		now = Clock.now(),
	})
	refreshPlot(player)
end

-- RequestPlaceFurniture(spot, furnitureId | ""): put an unlocked piece on a spot.
local function onRequestPlaceFurniture(player: Player, spot: unknown, furnitureId: unknown)
	if typeof(spot) ~= "string" or typeof(furnitureId) ~= "string" or #(furnitureId :: string) > 40 then
		return
	end
	if not table.find(Furniture.Spots, spot) or not canRequestUpgrade(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data or data.House.Tier == 0 then
		return
	end
	if furnitureId ~= "" then
		local def = Furniture.ById[furnitureId :: string]
		if not def or def.spot ~= spot or not UnlockService:Has(player, `Furniture_{furnitureId}`) then
			return
		end
	end
	data.House.Furniture[spot :: string] = furnitureId
	HouseService:PushSnapshot(player)
end

local function onRequestUpgrade(player: Player)
	if not canRequestUpgrade(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local nextTier = data.House.Tier + 1
	local def = Houses.Tiers[nextTier]
	if not def then
		Notify:FireClient(player, Text.get("House.YourHouseIsAlready"), "info")
		return
	end
	if not DataService:TrySpendGold(player, def.price) then
		Notify:FireClient(player, Text.format("House.NotEnoughGoldNeeded", { price = def.price }), "bad")
		return
	end
	data.House.Tier = nextTier
	DecorService:Revalidate(player) -- the bigger house may cover garden furniture
	Notify:FireClient(
		player,
		if nextTier == 1
			then Text.format("House.YouBoughtA", { displayName = def.displayName })
			else Text.format("House.UpgradedToA", { displayName = def.displayName }),
		"good"
	)
	HouseService:PushSnapshot(player)
end

function HouseService:Init(registry)
	DataService = registry.DataService
	BuildingService = registry.BuildingService
	ResearchService = registry.ResearchService
	UnlockService = registry.UnlockService
	DecorService = registry.DecorService
	BusinessService = registry.BusinessService
	EstateService = registry.EstateService
end

function HouseService:Start()
	Net.get("RequestHouseUpgrade").OnServerEvent:Connect(onRequestUpgrade)
	Net.get("RequestPlaceFurniture").OnServerEvent:Connect(onRequestPlaceFurniture)

	DataService:OnLoaded(function(player)
		local plot = freePlot()
		if plot then
			plots[player] = plot
			plot:SetAttribute("OwnerUserId", player.UserId)
		end
		HouseService:PushSnapshot(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local plot = plots[player]
		plots[player] = nil
		if plot then
			plot:SetAttribute("OwnerUserId", nil)
			for _, name in { HOUSE_MODEL, "DecorModel" } do
				local model = plot:FindFirstChild(name)
				if model then
					model:Destroy()
				end
			end
		end
	end)
end

return HouseService
