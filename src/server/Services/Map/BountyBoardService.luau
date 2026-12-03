--!strict
-- 0.46 WP16 GC.B.18: the posted bounty board of this map. RequestBountyBoard()
-- -> BountyBoard(rows): one row per district with a fresh sighting (count +
-- highest wanted level; WantedService:Board). Districts only: never names or
-- exact positions. Anyone in the run may read the board (it is posted).
-- Inert while the CrimePolicy flag is off. Owns no data.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Net)
local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local BountyBoardService = {}
BountyBoardService.OptionalDependencies = { "WantedService" }

local WantedService: any
local RaidService: any
local Board = Net.get("BountyBoard")
local canAsk = RateLimit.new(1)

function BountyBoardService:Init(registry)
	WantedService = registry.WantedService
	RaidService = registry.RaidService
end

function BountyBoardService:Start()
	Net.get("RequestBountyBoard").OnServerEvent:Connect(function(player: Player)
		if not canAsk(player) or not RaidService:IsInRun(player) then
			return
		end
		local rows = if WantedService and FeatureFlags.isEnabled("CrimePolicy") then WantedService:Board() else {}
		Board:FireClient(player, rows)
	end)
end

return BountyBoardService
