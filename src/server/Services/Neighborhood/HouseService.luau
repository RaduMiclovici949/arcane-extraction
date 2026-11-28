--!strict
-- Owns House.Tier (DESIGN §8): buying the house and upgrading it, and the
-- player's plot in this Neighborhood server (assigned per session, not saved).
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
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Clock = require(Util.Clock)

local HouseService = {}

local DataService
local BuildingService
local ResearchService
local plots: { [Player]: BasePart } = {}

local HomeSnapshot = Net.get("HomeSnapshot")
local Notify = Net.get("Notify")
local canRequestUpgrade = RateLimit.new(0.5)

local HOUSE_MODEL = "HouseModel"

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

	local signPart = Instance.new("Part")
	signPart.Name = "Sign"
	signPart.Anchored = true
	signPart.Size = Vector3.new(4, 3, 0.4)
	signPart.CFrame = plot.CFrame * CFrame.new(0, plot.Size.Y / 2 + 2, plot.Size.Z / 2 - 2)
	signPart.Color = Color3.fromRGB(110, 75, 45)
	signPart.Parent = model
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(200, 40)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = 90
	gui.Parent = signPart
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Text = if tier > 0 then `{player.DisplayName}'s {Houses.Tiers[tier].displayName}` else `{player.DisplayName}'s empty lot`
	label.Parent = gui

	if tier > 0 then
		local size = Vector3.new(14 + tier * 4, 8 + tier * 4, 12 + tier * 3)
		local house = Instance.new("Part")
		house.Name = "House"
		house.Anchored = true
		house.Size = size
		house.CFrame = plot.CFrame * CFrame.new(0, plot.Size.Y / 2 + size.Y / 2, -4)
		house.Color = Color3.fromHSV(0.08 + tier * 0.12, 0.35, 0.85)
		house.Material = Enum.Material.Brick
		house.Parent = model
		local roof = Instance.new("WedgePart")
		roof.Name = "Roof"
		roof.Anchored = true
		roof.Size = Vector3.new(size.X + 2, 4 + tier, size.Z + 2)
		roof.CFrame = house.CFrame * CFrame.new(0, size.Y / 2 + roof.Size.Y / 2, 0)
		roof.Color = Color3.fromRGB(110, 45, 40)
		roof.Material = Enum.Material.Slate
		roof.Parent = model
	end

	-- Building markers along the front of the lot
	for i, building in BuildingService:Describe(player) do
		local marker = Instance.new("Part")
		marker.Name = building.displayName
		marker.Anchored = true
		marker.Size = Vector3.new(5, 3 + building.level * 1.5, 5)
		marker.CFrame = plot.CFrame * CFrame.new(-plot.Size.X / 2 + 4 + (i - 1) * 7, plot.Size.Y / 2 + marker.Size.Y / 2, plot.Size.Z / 2 - 7)
		marker.Color = if building.kind == "Research" then Color3.fromRGB(110, 90, 200) else Color3.fromRGB(90, 180, 110)
		marker.Material = Enum.Material.SmoothPlastic
		marker.Parent = model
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
		buildingSlots = self:GetBuildingSlots(player),
		buildings = BuildingService:Describe(player),
		research = ResearchService:Describe(player),
		now = Clock.now(),
	})
	refreshPlot(player)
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
	Notify:FireClient(player, if nextTier == 1 then `You bought a {def.displayName}!` else `Upgraded to a {def.displayName}!`, "good")
	HouseService:PushSnapshot(player)
end

function HouseService:Init(registry)
	DataService = registry.DataService
	BuildingService = registry.BuildingService
	ResearchService = registry.ResearchService
end

function HouseService:Start()
	Net.get("RequestHouseUpgrade").OnServerEvent:Connect(onRequestUpgrade)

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
