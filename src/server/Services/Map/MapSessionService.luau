--!strict
-- Owns this map server's session: sending players home when their run ends,
-- and closing the server when it stays nearly empty (DESIGN §4).
--
-- Run ended (extracted or died) -> TravelService:ToTavern with the summary.
-- In Studio there is no Tavern to teleport to, so the summary is shown with
-- the RunEnded remote and a fresh run starts after a short delay. That makes
-- the whole loop testable with one Play press.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Maps = require(Shared.Config.Maps)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)

local MapSessionService = {}

local RaidService
local TravelService
local closing = false

local RunEnded = Net.get("RunEnded")
local Notify = Net.get("Notify")

local function mapId(): string
	return PlaceInfo.mapId() or Maps.Order[1]
end

local function sendHome(player: Player, summary: any)
	if TravelService:ToTavern(player, summary) then
		return
	end
	-- Studio / unpublished: simulate going home and coming back
	RunEnded:FireClient(player, summary)
	task.delay(Maps.StudioRestartDelay, function()
		if player.Parent ~= Players or closing then
			return
		end
		player:LoadCharacterAsync()
		RaidService:StartRun(player, mapId(), nil, RaidService:GetStudioRole())
	end)
end

local function closeServer()
	closing = true
	for _, player in Players:GetPlayers() do
		Notify:FireClient(player, "This map is closing. You were extracted with everything you carried.", "info")
		if RaidService:IsInRun(player) then
			RaidService:Extract(player) -- OnRunEnded sends them home
		end
	end
end

function MapSessionService:IsClosing(): boolean
	return closing
end

function MapSessionService:Init(registry)
	RaidService = registry.RaidService
	TravelService = registry.TravelService
end

function MapSessionService:Start()
	RaidService:OnRunEnded(sendHome)

	-- New arrivals while closing are sent straight back, nothing lost.
	RaidService:OnRunStarted(function(player)
		if closing then
			-- Deferred so every OnRunStarted listener sees the start before the end
			task.defer(function()
				-- A reconnecting Red player still extracts with what they carry
				if not RaidService:ReturnSafely(player, "Map closing") then
					RaidService:Extract(player)
				end
			end)
		end
	end)

	task.spawn(function()
		local reachedThreshold = false
		local belowSince: number? = nil
		while not closing do
			task.wait(10)
			local count = #Players:GetPlayers()
			if count >= Maps.CloseBelowPlayers then
				reachedThreshold = true
				belowSince = nil
			elseif reachedThreshold then
				belowSince = belowSince or os.clock()
				if os.clock() - (belowSince :: number) >= Maps.CloseAfterSeconds then
					closeServer()
				end
			end
		end
	end)
end

return MapSessionService
