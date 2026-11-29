--!strict
-- Owns House.Buildings (DESIGN §8): building, upgrading, and collecting the
-- passive gold of production buildings (also earned while offline, capped at
-- Buildings.OfflineCapHours). Collected gold is banked straight away.
--
-- Rules [DEFAULT]: building slots come from the house tier; at most one
-- Research building; upgrading collects pending gold first so the new rate
-- only counts from now on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Buildings = require(Shared.Config.Buildings)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Clock = require(Util.Clock)

export type BuildingView = {
	slot: number,
	type: string,
	displayName: string,
	kind: string,
	level: number,
	maxLevel: number,
	goldPerHour: number,
	pending: number, -- gold ready to collect right now
	capped: boolean, -- production has hit the offline cap
	upgradeCost: number?, -- nil at max level
}

local BuildingService = {}

local DataService
local HouseService

local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.4)

local function rateOf(building: any): number
	local def = Buildings.ById[building.Type]
	local level = def and def.levels[building.Level]
	return if level and level.goldPerHour then level.goldPerHour else 0
end

-- Gold produced since LastCollected, capped, rounded down.
local function pendingOf(building: any, now: number): (number, boolean)
	local rate = rateOf(building)
	if rate <= 0 then
		return 0, false
	end
	local capSeconds = Buildings.OfflineCapHours * 3600
	local elapsed = math.clamp(now - building.LastCollected, 0, capSeconds)
	return math.floor(rate * elapsed / 3600), elapsed >= capSeconds
end

function BuildingService:Describe(player: Player): { BuildingView }
	local data: any = DataService:GetData(player)
	local result: { BuildingView } = {}
	if not data then
		return result
	end
	local now = Clock.now()
	for slot, building in data.House.Buildings do
		local def = Buildings.ById[building.Type]
		if def then
			local pending, capped = pendingOf(building, now)
			local nextLevel = def.levels[building.Level + 1]
			local view: BuildingView = {
				slot = slot,
				type = def.id,
				displayName = def.displayName,
				kind = def.kind,
				level = building.Level,
				maxLevel = #def.levels,
				goldPerHour = rateOf(building),
				pending = pending,
				capped = capped,
				upgradeCost = if nextLevel then nextLevel.cost else nil,
			}
			table.insert(result, view)
		end
	end
	return result
end

-- Level of this player's building of this type (0 = not built). Highest if several.
function BuildingService:GetLevel(player: Player, buildingType: string): number
	local data = DataService:GetData(player)
	local level = 0
	for _, building in (if data then data.House.Buildings else {}) :: { any } do
		if building.Type == buildingType then
			level = math.max(level, building.Level)
		end
	end
	return level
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

-- Banks all pending production. Returns the gold collected.
local function collectAll(player: Player, data: any): number
	local now = Clock.now()
	local total = 0
	for _, building in data.House.Buildings do
		local pending = pendingOf(building, now)
		total += pending
		building.LastCollected = now
	end
	if total > 0 then
		DataService:AddGold(player, total)
	end
	return total
end

local function onRequestBuild(player: Player, buildingId: unknown)
	if typeof(buildingId) ~= "string" or #(buildingId :: string) > 32 then
		return
	end
	local def = Buildings.ById[buildingId :: string]
	if not def or not canRequest(player) then
		return
	end
	local data: any = DataService:GetData(player)
	if not data then
		return
	end
	if data.House.Tier < def.minHouseTier or data.House.Tier == 0 then
		Notify:FireClient(player, "Buy a house first (House Office).", "bad")
		return
	end
	if #data.House.Buildings >= HouseService:GetBuildingSlots(player) then
		Notify:FireClient(player, "No free building slots. Upgrade your house for more.", "bad")
		return
	end
	if def.kind == "Research" and BuildingService:HasKind(player, "Research") then
		Notify:FireClient(player, "You already have a research building.", "bad")
		return
	end
	local cost = def.levels[1].cost
	if not DataService:TrySpendGold(player, cost) then
		Notify:FireClient(player, `Not enough gold ({cost} needed).`, "bad")
		return
	end
	table.insert(data.House.Buildings, { Type = def.id, Level = 1, LastCollected = Clock.now() })
	Notify:FireClient(player, `Built your {def.displayName}!`, "good")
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
		Notify:FireClient(player, `Your {def.displayName} is already max level.`, "info")
		return
	end
	if not DataService:TrySpendGold(player, nextLevel.cost) then
		Notify:FireClient(player, `Not enough gold ({nextLevel.cost} needed).`, "bad")
		return
	end
	local collected = collectAll(player, data) -- old rate up to now
	building.Level += 1
	Notify:FireClient(
		player,
		`{def.displayName} upgraded to level {building.Level}!`
			.. (if collected > 0 then ` (+{collected} gold collected)` else ""),
		"good"
	)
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
	local total = collectAll(player, data)
	Notify:FireClient(
		player,
		if total > 0 then `Collected {total} gold!` else "Nothing to collect yet.",
		if total > 0 then "good" else "info"
	)
	HouseService:PushSnapshot(player)
end

function BuildingService:Init(registry)
	DataService = registry.DataService
	HouseService = registry.HouseService
end

function BuildingService:Start()
	Net.get("RequestBuild").OnServerEvent:Connect(onRequestBuild)
	Net.get("RequestUpgradeBuilding").OnServerEvent:Connect(onRequestUpgrade)
	Net.get("RequestCollect").OnServerEvent:Connect(onRequestCollect)
end

return BuildingService
