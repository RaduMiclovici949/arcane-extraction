--!strict
-- Owns House.Buildings (DESIGN §8, UPDATE_0.2 WP5): building, upgrading,
-- demolishing (refunds Buildings.DemolishRefund of what was paid), and
-- collecting what buildings make while you're away:
--   Production (Alchemy Lab, retired in 0.46: FB.25 moved it to the Potion
--   Distillery business, BusinessService): gold, capped at 8h (16h with a Treasury)
--   Garden (Healing Herb Bed): scrolls into the stash, each kind capped at `holds`
-- RequestCollect is the collect-all: buildings and the businesses' till.
-- Building effects that other owners use are pure functions over the saved
-- list (Util/HouseBonuses: stash slots, production cap) or GetLevel().
--
-- Rules [DEFAULT]: slots come from the house tier; one building of each
-- type; some levels need a bigger house; disabled types can't be built
-- yet; upgrading collects pending gold first so the new rate counts from now.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Buildings = require(Shared.Config.Buildings)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local HouseBonuses = require(Shared.Util.HouseBonuses)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Relocation = require(Shared.Util.Relocation)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Clock = require(Util.Clock)

export type BuildingView = {
	slot: number,
	type: string,
	displayName: string,
	description: string,
	kind: string,
	level: number,
	maxLevel: number,
	goldPerHour: number,
	pending: number, -- gold ready to collect right now
	pendingItems: { [string]: number }?, -- Garden: scrolls ready (template id -> count)
	capped: boolean, -- production has hit its cap
	upgradeCost: number?, -- nil at max level
	refund: number, -- gold back if demolished
}

local BuildingService = {}

local DataService: any
local HouseService: any
local InventoryService: any
local BusinessService: any

local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.4)

local function levelOf(building: any): Buildings.Level?
	local def = Buildings.ById[building.Type]
	return def and def.levels[building.Level]
end

local function rateOf(building: any): number
	local level = levelOf(building)
	return if level and level.goldPerHour then level.goldPerHour else 0
end

-- Gold produced since LastCollected, capped, rounded down.
local function pendingOf(building: any, now: number, capHours: number): (number, boolean)
	local rate = rateOf(building)
	if rate <= 0 then
		return 0, false
	end
	local capSeconds = capHours * 3600
	local elapsed = math.clamp(now - building.LastCollected, 0, capSeconds)
	return math.floor(rate * elapsed / 3600), elapsed >= capSeconds
end

-- Garden: items grown since LastCollected, each kind capped at `holds`.
local function grownOf(building: any, now: number): { [string]: number }
	local level = levelOf(building)
	local result: { [string]: number } = {}
	for _, grow in (if level and level.grows then level.grows else {}) :: { Buildings.Grow } do
		local count = math.min(grow.holds, math.floor((now - building.LastCollected) / (grow.hours * 3600)))
		if count > 0 then
			result[grow.item] = count
		end
	end
	return result
end

function BuildingService:Describe(player: Player): { BuildingView }
	local data: any = DataService:GetData(player)
	local result: { BuildingView } = {}
	if not data then
		return result
	end
	local now = Clock.now()
	local capHours = HouseBonuses.productionCapHours(data.House.Buildings)
	for slot, building in data.House.Buildings do
		local def = Buildings.ById[building.Type]
		if def then
			local pending, capped = pendingOf(building, now, capHours)
			local nextLevel = def.levels[building.Level + 1]
			local view: BuildingView = {
				slot = slot,
				type = def.id,
				displayName = def.displayName,
				description = def.description,
				kind = def.kind,
				level = building.Level,
				maxLevel = #def.levels,
				goldPerHour = rateOf(building),
				pending = pending,
				pendingItems = if def.kind == "Garden" then grownOf(building, now) else nil,
				capped = capped,
				upgradeCost = if nextLevel then nextLevel.cost else nil,
				refund = HouseBonuses.demolishRefund(def.id, building.Level),
			}
			table.insert(result, view)
		end
	end
	return result
end

-- Level of this player's building of this type (0 = not built).
function BuildingService:GetLevel(player: Player, buildingType: string): number
	local data: any = DataService:GetData(player)
	return HouseBonuses.level(if data then data.House.Buildings else nil, buildingType)
end

function BuildingService:HasKind(player: Player, kind: string): boolean
	local data: any = DataService:GetData(player)
	if not data then
		return false
	end
	for _, building in data.House.Buildings do
		local def = Buildings.ById[building.Type]
		if def and def.kind == kind then
			return true
		end
	end
	return false
end

-- Banks all pending gold and garden items. Returns gold and item names.
-- Garden items that don't fit in the stash stay growing (capped).
local function collectAll(player: Player, data: any): (number, { string })
	local now = Clock.now()
	local capHours = HouseBonuses.productionCapHours(data.House.Buildings)
	local total = 0
	local collected: { string } = {}
	for _, building in data.House.Buildings do
		local def = Buildings.ById[building.Type]
		if def and def.kind == "Garden" then
			local grown = grownOf(building, now)
			local allFit = true
			for templateId, count in grown do
				for _ = 1, count do
					local item = InventoryService:HasStashSpace(player) and InventoryService:CreateItem(templateId)
					if item and InventoryService:AddToStash(player, item) then
						table.insert(collected, Items[templateId].displayName)
					else
						allFit = false
					end
				end
			end
			if allFit then
				building.LastCollected = now
			end
		else
			total += pendingOf(building, now, capHours)
			building.LastCollected = now
		end
	end
	if total > 0 then
		DataService:AddGold(player, total)
	end
	return total, collected
end

local function onRequestBuild(player: Player, buildingId: unknown)
	if typeof(buildingId) ~= "string" or #(buildingId :: string) > 32 then
		return
	end
	local def = Buildings.ById[buildingId :: string]
	if not def or def.disabled or FeatureFlags.retired(def) or not canRequest(player) then
		return
	end
	local data: any = DataService:GetData(player)
	if not data then
		return
	end
	if data.House.Tier == 0 then
		Notify:FireClient(player, Text.get("Building.BuyAHouseFirst"), "bad")
		return
	end
	if Relocation.facilityTier(data) < def.minHouseTier then
		Notify:FireClient(
			player,
			Text.format("Building.NeedsFacilityTierHouse", { minHouseTier = def.minHouseTier }),
			"bad"
		)
		return
	end
	if #data.House.Buildings >= HouseService:GetBuildingSlots(player) then
		Notify:FireClient(player, Text.get("Building.NoFreeBuildingSlots"), "bad")
		return
	end
	if BuildingService:GetLevel(player, def.id) > 0 then
		Notify:FireClient(player, Text.format("Building.YouAlreadyHaveA", { displayName = def.displayName }), "bad")
		return
	end
	local cost = def.levels[1].cost
	if not DataService:TrySpendGold(player, cost) then
		Notify:FireClient(player, Text.format("Building.NotEnoughGoldNeeded", { cost = cost }), "bad")
		return
	end
	table.insert(data.House.Buildings, { Type = def.id, Level = 1, LastCollected = Clock.now() })
	Notify:FireClient(player, Text.format("Building.BuiltYour", { displayName = def.displayName }), "good")
	InventoryService:Refresh(player) -- stash size (Storage Cellar)
	HouseService:PushSnapshot(player)
end

local function onRequestUpgrade(player: Player, slot: unknown)
	if typeof(slot) ~= "number" or slot ~= slot or slot % 1 ~= 0 or not canRequest(player) then
		return
	end
	local data: any = DataService:GetData(player)
	local building = data and data.House.Buildings[slot :: number]
	local def = building and Buildings.ById[building.Type]
	if not data or not building or not def then
		return
	end
	local nextLevel = def.levels[building.Level + 1]
	if not nextLevel then
		Notify:FireClient(player, Text.format("Building.YourIsAlreadyMax", { displayName = def.displayName }), "info")
		return
	end
	local needTier = def.minHouseTierPerLevel and def.minHouseTierPerLevel[building.Level + 1]
	if needTier and Relocation.facilityTier(data) < needTier then
		Notify:FireClient(
			player,
			Text.format("Building.LevelNeedsATier", { value = building.Level + 1, needTier = needTier }),
			"bad"
		)
		return
	end
	if not DataService:TrySpendGold(player, nextLevel.cost) then
		Notify:FireClient(player, Text.format("Building.NotEnoughGoldNeeded", { cost = nextLevel.cost }), "bad")
		return
	end
	local collected = collectAll(player, data) -- old rate up to now
	building.Level += 1
	Notify:FireClient(
		player,
		Text.format("Building.UpgradedToLevel", {
			displayName = def.displayName,
			Level = building.Level,
			value = if collected > 0 then ` (+{collected} gold collected)` else "",
		}),
		"good"
	)
	InventoryService:Refresh(player)
	HouseService:PushSnapshot(player)
end

local function onRequestDemolish(player: Player, slot: unknown)
	if typeof(slot) ~= "number" or slot ~= slot or slot % 1 ~= 0 or not canRequest(player) then
		return
	end
	local data: any = DataService:GetData(player)
	local building = data and data.House.Buildings[slot :: number]
	local def = building and Buildings.ById[building.Type]
	if not data or not building or not def then
		return
	end
	if def.kind == "Research" and (data.Research.Active or #(data.Research.Queue or {}) > 0) then
		Notify:FireClient(player, Text.get("Building.FinishTheRunningAnd"), "bad")
		return
	end
	collectAll(player, data)
	local refund = HouseBonuses.demolishRefund(def.id, building.Level)
	table.remove(data.House.Buildings, slot :: number)
	if refund > 0 then
		DataService:AddGold(player, refund)
	end
	Notify:FireClient(
		player,
		Text.format("Building.DemolishedYourGoldBack", { displayName = def.displayName, refund = refund }),
		"info"
	)
	InventoryService:Refresh(player) -- stash size may have changed (Storage Cellar)
	HouseService:PushSnapshot(player)
end

local function onRequestCollect(player: Player)
	if not canRequest(player) then
		return
	end
	local data: any = DataService:GetData(player)
	if not data then
		return
	end
	local total, items = collectAll(player, data)
	-- 0.46 FD42.57 / M8.28: collect-all includes the businesses' till
	total += BusinessService:Collect(player)
	local parts: { string } = {}
	if total > 0 then
		table.insert(parts, `{total} gold`)
	end
	if #items > 0 then
		table.insert(parts, `{#items} scroll(s)`)
	end
	Notify:FireClient(
		player,
		if #parts > 0
			then Text.format("Building.Collected", { concat = table.concat(parts, " and ") })
			else Text.get("Building.NothingToCollectYet"),
		if #parts > 0 then "good" else "info"
	)
	HouseService:PushSnapshot(player)
end

function BuildingService:Init(registry)
	DataService = registry.DataService
	HouseService = registry.HouseService
	InventoryService = registry.InventoryService
	BusinessService = registry.BusinessService
end

function BuildingService:Start()
	Net.get("RequestBuild").OnServerEvent:Connect(onRequestBuild)
	Net.get("RequestUpgradeBuilding").OnServerEvent:Connect(onRequestUpgrade)
	Net.get("RequestDemolish").OnServerEvent:Connect(onRequestDemolish)
	Net.get("RequestCollect").OnServerEvent:Connect(function(player)
		onRequestCollect(player)
		InventoryService:Refresh(player)
	end)
end

return BuildingService
