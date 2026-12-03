--!strict
-- NPC directory in the safe hubs (0.4.2 F-14, 0.46). Tavern and
-- neighborhoods only, behind AuthoredWorld (the catalog NPCs).
--   RequestDirectory() -> DirectorySnapshot({ rows }) (Util/NpcDirectory)
-- The menu searches the rows locally (Shared/Util/DirectoryView).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local NpcDirectory = require(Util.NpcDirectory)

local DirectoryService = {}

local canRequest = RateLimit.new(1)
local rows: { any }? = nil

function DirectoryService:IsAvailable(): boolean
	local kind = PlaceInfo.kind()
	return FeatureFlags.isEnabled("AuthoredWorld") and (kind == "Tavern" or kind == "Neighborhood")
end

function DirectoryService:Init(_registry) end

function DirectoryService:Start()
	Net.get("RequestDirectory").OnServerEvent:Connect(function(player: Player)
		if not canRequest(player) or not DirectoryService:IsAvailable() then
			return
		end
		rows = rows or NpcDirectory.rows()
		Net.get("DirectorySnapshot"):FireClient(player, { rows = rows })
	end)
end

return DirectoryService
