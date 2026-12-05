--!strict
-- Owner of the save's `Property` (0.3 completion, WP6): the migrated
-- property (Util/HousingMigration, applied by the v18 save migration), its
-- physical chests (each an item LOCATION, audited like the stash), and
-- visit privacy. Neighborhood only. Inert while the Property flag is off.
--   RequestBuyChest(sizeIndex)      Config/Housing.ChestSizes/ChestPrices, up to the property's spots
--   RequestChest(chestIndex, uid, put)  owner only: stash <-> chest
--   RequestVisitPrivacy("Public"|"Friends"|"Private")   0.46 WP11: + Friends (CAT.nb.2)
--   RequestVisit(ownerUserId)       teleport to an owner's plot in this server when their
--                                   mode lets you in (Util/EstateRules.visitPreview: the
--                                   same rule the Property Row preview shows, QOL.62)
--   -> PropertySnapshot({ property, neighborhood, chests, spots, visits })
-- Visitors can look but never store or take (EconomyRules.propertyAllows).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Housing = require(Shared.Config.Housing)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local EstateRules = require(Shared.Util.EstateRules)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local HousingMigration = require(Util.HousingMigration)
local EconomyRules = require(Util.EconomyRules)
local MovementGuard = require(Util.MovementGuard)
local RateLimit = require(Util.RateLimit)

local PropertyService = {}

local DataService: any
local InventoryService: any
local HouseService: any
local EstateService: any
local Notify = Net.get("Notify")
local Snapshot = Net.get("PropertySnapshot")
local canRequest = RateLimit.new(0.3)

local function enabled(): boolean
	return FeatureFlags.isEnabled("Property")
end

local function spots(property: any): number
	return HousingMigration.chestSpots({ property = property.Id } :: any)
end

local function send(player: Player, property: any)
	Snapshot:FireClient(player, {
		property = property.Id,
		neighborhood = property.Neighborhood,
		chests = property.Chests,
		spots = spots(property),
		visits = property.Visits,
	})
end

local function onBuyChest(player: Player, sizeIndex: unknown)
	if typeof(sizeIndex) ~= "number" or sizeIndex % 1 ~= 0 or not canRequest(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	local size = Housing.ChestSizes[sizeIndex :: number]
	if not data or not data.Property or not size then
		return
	end
	local property = data.Property
	if #property.Chests >= spots(property) then
		Notify:FireClient(player, Text.get("Property.NoFreeChestSpot"), "bad")
		return
	end
	local price = Housing.ChestPrices[sizeIndex :: number]
	if not DataService:TrySpendGold(player, price) then
		Notify:FireClient(player, Text.format("Property.ASlotChestCosts", { size = size, price = price }), "bad")
		return
	end
	table.insert(property.Chests, { Size = size, Items = {} })
	send(player, property)
end

local function onChest(player: Player, chestIndex: unknown, uid: unknown, put: unknown)
	if typeof(chestIndex) ~= "number" or typeof(uid) ~= "string" or typeof(put) ~= "boolean" then
		return
	end
	if not canRequest(player) or not enabled() or not EconomyRules.propertyAllows("Owner", "Deposit") then
		return
	end
	local data = DataService:GetData(player)
	local chest = data and data.Property and data.Property.Chests[chestIndex :: number]
	if not chest or data.Run then
		return
	end
	if put then
		if #chest.Items >= chest.Size then
			Notify:FireClient(player, Text.get("Property.ThatChestIsFull"), "bad")
			return
		end
		local item = InventoryService:TakeFromStash(player, uid :: string)
		if item then
			table.insert(chest.Items, item)
		end
	else
		for index, item in chest.Items do
			if item.uid == uid then
				if InventoryService:AddToStash(player, item) then
					table.remove(chest.Items, index)
				else
					Notify:FireClient(player, Text.get("Property.YourStashIsFull"), "bad")
				end
				break
			end
		end
	end
	send(player, data.Property)
end

local function onPrivacy(player: Player, mode: unknown)
	if not EstateRules.validMode(mode) or not canRequest(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if data and data.Property then
		data.Property.Visits = mode
		send(player, data.Property)
		EstateService.Publish(player) -- the directory shows the visit mode
	end
end

-- 0.48 WP10 (Social048, HomeVisitGuardService): an extra refusal checked after
-- the visit mode, e.g. a Roblox block. fn(visitor, owner) -> refusal text or nil.
local visitGate: ((Player, Player) -> string?)? = nil
function PropertyService:SetVisitGate(fn: (Player, Player) -> string?)
	visitGate = fn
end

-- Walks `player` to `owner`'s plot when the owner's visit mode lets them in
-- (the one visit rule; 0.47 H02 exhibitions use it too). True = moved.
function PropertyService:Visit(player: Player, owner: Player): boolean
	local data = DataService:GetData(owner)
	if not enabled() or owner == player or not data or not data.Property then
		return false
	end
	local mode = if EstateRules.validMode(data.Property.Visits) then data.Property.Visits else "Private"
	local preview = EstateRules.visitPreview(mode, EstateService.RelationOf(player, owner), true)
	if not preview.canEnter then
		Notify:FireClient(player, preview.reason or Text.get("Property.ThatHomeIsntOpen"), "bad")
		return false
	end
	local refusal = visitGate and visitGate(player, owner)
	if refusal then
		Notify:FireClient(player, refusal, "bad")
		return false
	end
	local plot = HouseService:GetPlot(owner)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not plot or not root then
		return false
	end
	local destination = plot.Position + Vector3.new(0, 4, 0)
	MovementGuard.teleported(player, destination)
	root.CFrame = CFrame.new(destination)
	Notify:FireClient(player, Text.format("Property.VisitingSHome", { DisplayName = owner.DisplayName }), "info")
	Notify:FireClient(owner, Text.format("Property.IsVisitingYourEstate", { DisplayName = player.DisplayName }), "info")
	return true
end

local function onVisit(player: Player, ownerId: unknown)
	if typeof(ownerId) ~= "number" or not canRequest(player) or not enabled() then
		return
	end
	local owner = Players:GetPlayerByUserId(ownerId :: number)
	if owner then
		PropertyService:Visit(player, owner)
	end
end

-- 0.46 bulk transfer / View All Storage (BulkService): the owner's chests.
function PropertyService:Containers(player: Player): { any }
	local data = DataService:GetData(player)
	local list = {}
	if not data or not data.Property or data.Run or not enabled() then
		return list
	end
	if not EconomyRules.propertyAllows("Owner", "Deposit") then
		return list
	end
	for index, chest in data.Property.Chests do
		table.insert(list, {
			id = `Chest:{index}`,
			label = `Chest {index}`,
			items = chest.Items,
			capacity = chest.Size,
			accepts = function(_item: any): (boolean, string?)
				return true, nil
			end,
			changed = function()
				send(player, data.Property)
			end,
		})
	end
	return list
end

function PropertyService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	HouseService = registry.HouseService
	EstateService = registry.EstateService
end

function PropertyService:Start()
	Net.get("RequestBuyChest").OnServerEvent:Connect(onBuyChest)
	Net.get("RequestChest").OnServerEvent:Connect(onChest)
	Net.get("RequestVisitPrivacy").OnServerEvent:Connect(onPrivacy)
	Net.get("RequestVisit").OnServerEvent:Connect(onVisit)
	DataService:OnLoaded(function(player: Player, data: any)
		if enabled() and data.Property then
			send(player, data.Property)
		end
	end)
end

return PropertyService
