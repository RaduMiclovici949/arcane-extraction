--!strict
-- NPC directory in the safe hubs (0.4.2 F-14, 0.46). Tavern and
-- neighborhoods only, behind AuthoredWorld (the catalog NPCs).
--   RequestDirectory() -> DirectorySnapshot({ rows }) (Util/NpcDirectory)
-- The menu searches the rows locally (Shared/Util/DirectoryView).
-- 0.46 WP11 FD42.40.b: the property directory of showcased estates, in every
-- safe hub (no flag: only opted-in estates, fixed facts, Util/ShowcaseStore):
--   RequestPropertyDirectory() -> PropertyDirectory({ rows, here = JobId })
-- (searched locally with Shared/Util/EstateRules.filterDirectory).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local NpcDirectory = require(Util.NpcDirectory)
local ShowcaseStore = require(Util.ShowcaseStore)

local DirectoryService = {}

local canRequest = RateLimit.new(1)
local canRequestProperties = RateLimit.new(2)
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
	Net.get("RequestPropertyDirectory").OnServerEvent:Connect(function(player: Player)
		local kind = PlaceInfo.kind()
		if not canRequestProperties(player) or (kind ~= "Tavern" and kind ~= "Neighborhood") then
			return
		end
		Net.get("PropertyDirectory"):FireClient(player, { rows = ShowcaseStore.list(), here = game.JobId })
	end)
end

return DirectoryService
