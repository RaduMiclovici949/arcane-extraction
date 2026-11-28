--!strict
-- Owns joining a map from the Tavern (DESIGN §4 power level lock).
--
-- RequestJoinMap(mapId): validate -> server gear score must be inside the
-- map's bracket -> RaidService:StartRun -> TravelService:ToMap. If the
-- teleport can't happen (Studio, place not registered, or it fails) the run
-- is cancelled and nothing is lost.
-- [Later: role pick (Wizard/Police) and squads hook in here.]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Maps = require(Shared.Config.Maps)
local Net = require(Shared.Net)

local QueueService = {}

local RaidService
local TravelService
local InventoryService
local DataService
local lastRequest: { [Player]: number } = {}

local RequestJoinMap = Net.get("RequestJoinMap")
local Notify = Net.get("Notify")

local REQUEST_COOLDOWN = 2

local function onRequestJoinMap(player: Player, mapId: unknown)
	-- types -> range -> rate limit -> state -> rules (CLAUDE.md rule 5)
	if typeof(mapId) ~= "string" or #(mapId :: string) > 32 then
		return
	end
	local map = Maps.ById[mapId :: string]
	if not map then
		return
	end
	local now = os.clock()
	if now - (lastRequest[player] or 0) < REQUEST_COOLDOWN then
		return
	end
	lastRequest[player] = now

	if not DataService:IsLoaded(player) or RaidService:IsInRun(player) or TravelService:IsTraveling(player) then
		return
	end

	local score = InventoryService:GetGearScore(player)
	if score < map.gearScore.min or score > map.gearScore.max then
		Notify:FireClient(
			player,
			`{map.displayName} needs gear score {map.gearScore.min}-{map.gearScore.max}. Yours is {score}.`,
			"bad"
		)
		return
	end

	if not RaidService:StartRun(player, map.id) then
		return
	end
	local started = TravelService:ToMap(player, map.id, function()
		RaidService:CancelRun(player)
		Notify:FireClient(player, "Couldn't reach the map. Please try again.", "bad")
	end)
	if started then
		Notify:FireClient(player, `Travelling to {map.displayName}...`, "info")
	else
		RaidService:CancelRun(player)
		Notify:FireClient(
			player,
			"Teleporting needs the published game. To test a map in Studio, set the Workspace attribute PlaceKind = \"Map\" and press Play.",
			"info"
		)
	end
end

function QueueService:Init(registry)
	RaidService = registry.RaidService
	TravelService = registry.TravelService
	InventoryService = registry.InventoryService
	DataService = registry.DataService
end

function QueueService:Start()
	RequestJoinMap.OnServerEvent:Connect(onRequestJoinMap)
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return QueueService
