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

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Houses = require(Shared.Config.Houses)
local Items = require(Shared.Config.Items)
local Lore = require(Shared.Config.Lore)
local Furniture = require(Shared.Config.Furniture)
local MapTags = require(Shared.Util.MapTags)
local Relocation = require(Shared.Util.Relocation)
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

	if tier > 0 then
		local size = Vector3.new(14 + tier * 4, 8 + tier * 4, 12 + tier * 3)
		local houseCFrame = plot.CFrame * CFrame.new(0, plot.Size.Y / 2 + size.Y / 2, -4)
		Build.part(
			model,
			"House",
			size,
			houseCFrame,
			Color3.fromHSV(0.08 + tier * 0.12, 0.35, 0.85),
			Enum.Material.Brick
		)
		local roof = Instance.new("WedgePart")
		roof.Name = "Roof"
		roof.Anchored = true
		roof.Size = Vector3.new(size.X + 2, 4 + tier, size.Z + 2)
		roof.CFrame = houseCFrame * CFrame.new(0, size.Y / 2 + roof.Size.Y / 2, 0)
		roof.Color = Color3.fromRGB(110, 45, 40)
		roof.Material = Enum.Material.Slate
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

	local data = DataService:GetData(player)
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
		-- Furniture on its spots (blueprints, Config/Furniture)
		for index, spot in Furniture.Spots do
			local def = Furniture.ById[data.House.Furniture and data.House.Furniture[spot] or ""]
			if def then
				Build.part(
					model,
					def.displayName,
					def.size,
					plot.CFrame * CFrame.new(-8 + (index - 1) * 5.5, plot.Size.Y / 2 + def.size.Y / 2, 6),
					def.color,
					Enum.Material.Fabric
				)
			end
		end
	end

	model.Parent = plot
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
		ownedFurniture = UnlockService:List(player, "Furniture_"),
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
		Notify:FireClient(player, "Your house is already the highest tier.", "info")
		return
	end
	if not DataService:TrySpendGold(player, def.price) then
		Notify:FireClient(player, `Not enough gold ({def.price} needed).`, "bad")
		return
	end
	data.House.Tier = nextTier
	Notify:FireClient(
		player,
		if nextTier == 1 then `You bought a {def.displayName}!` else `Upgraded to a {def.displayName}!`,
		"good"
	)
	HouseService:PushSnapshot(player)
end

function HouseService:Init(registry)
	DataService = registry.DataService
	BuildingService = registry.BuildingService
	ResearchService = registry.ResearchService
	UnlockService = registry.UnlockService
end

function HouseService:Start()
	Net.get("RequestHouseUpgrade").OnServerEvent:Connect(onRequestUpgrade)
	Net.get("RequestPlaceFurniture").OnServerEvent:Connect(onRequestPlaceFurniture)

	DataService:OnLoaded(function(player)
		local plot = freePlot()
		if plot then
			plots[player] = plot
		end
		HouseService:PushSnapshot(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local plot = plots[player]
		plots[player] = nil
		local model = plot and plot:FindFirstChild(HOUSE_MODEL)
		if model then
			model:Destroy()
		end
	end)
end

return HouseService
