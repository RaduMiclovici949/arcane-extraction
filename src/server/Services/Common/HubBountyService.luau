--!strict
-- 0.46 WP16 GC.B.18: bounties posted at the Tavern and at every map's
-- Constable Post (the Watch station), by district only, never names.
--   * Map servers post this server's rows (WantedService:Board, CrimePolicy
--     flag) every PUBLISH_EVERY seconds to the MemoryStore sorted map
--     "AE_BountyBoard" (key = JobId, expires after EXPIRES).
--   * Any server reads every entry and merges them (Util/HubBounties:
--     region + district + count + highest level).
--   * Studio (no published universe) and any MemoryStore failure fall back
--     quietly to this server's own rows.
-- RequestHubBounties() -> HubBounties(rows, crossServer). Owns no save data.
-- Board placement: TavernBuilderService "Bounties" station; in maps the
-- Constable Post is tagged as a "Bounties" station here.

local CollectionService = game:GetService("CollectionService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Regions = require(Shared.Config.Regions)
local Maps = require(Shared.Config.Maps)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local HubBounties = require(Util.HubBounties)

local HubBountyService = {}
HubBountyService.OptionalDependencies = { "WantedService" }

local MAP_NAME = "AE_BountyBoard"
local PUBLISH_EVERY = 20
local EXPIRES = 90
local READ_LIMIT = 200

local WantedService: any
local Board = Net.get("HubBounties")
local canAsk = RateLimit.new(2)

local cache: { HubBounties.HubRow } = {}
local crossServer = false

local function live(): boolean
	return not RunService:IsStudio()
end

-- This server's own entry (map servers with the law flag on only).
local function localEntry(): HubBounties.Entry?
	if not WantedService or not FeatureFlags.isEnabled("CrimePolicy") then
		return nil
	end
	local region = Regions.ByMapId[PlaceInfo.mapId() or Maps.Order[1]]
	return HubBounties.encode(if region then region.displayName else "", WantedService:Board(), os.time())
end

local function sortedMap(): MemoryStoreSortedMap?
	local ok, map = pcall(function()
		return MemoryStoreService:GetSortedMap(MAP_NAME)
	end)
	return if ok then map else nil
end

local function publish()
	if not live() then
		return
	end
	local map = sortedMap()
	if not map then
		return
	end
	local entry = localEntry()
	pcall(function()
		if entry then
			map:SetAsync(game.JobId, entry, EXPIRES)
		else
			map:RemoveAsync(game.JobId)
		end
	end)
end

local function refresh()
	local own = localEntry()
	local entries: { any } = {}
	local fromStore = false
	local map = if live() then sortedMap() else nil
	if map then
		local ok, items = pcall(function()
			return map:GetRangeAsync(Enum.SortDirection.Ascending, READ_LIMIT)
		end)
		if ok and type(items) == "table" then
			fromStore = true
			for _, item in items do
				if type(item) == "table" and item.key ~= game.JobId then
					table.insert(entries, item.value)
				end
			end
		end
	end
	if own then
		table.insert(entries, own) -- always fresh for this server's own districts
	end
	cache = HubBounties.aggregate(entries, os.time())
	crossServer = fromStore
end

-- Rows the board shows right now (tests, Studio inspection).
function HubBountyService:Rows(): { HubBounties.HubRow }
	return cache
end

function HubBountyService:Init(registry)
	WantedService = registry.WantedService
end

function HubBountyService:Start()
	Net.get("RequestHubBounties").OnServerEvent:Connect(function(player: Player)
		if not canAsk(player) then
			return
		end
		if not live() then
			refresh() -- Studio: this server's rows right now
		end
		Board:FireClient(player, cache, crossServer)
	end)
	if PlaceInfo.kind() == "Map" then
		-- the Watch station: each Constable Post carries the board too
		local function post(instance: Instance)
			if instance:IsA("BasePart") and instance:GetAttribute("Station") == nil then
				instance:SetAttribute("Station", "Bounties")
				CollectionService:AddTag(instance, MapTags.Station)
			end
		end
		CollectionService:GetInstanceAddedSignal(MapTags.ConstablePost):Connect(post)
		for _, instance in CollectionService:GetTagged(MapTags.ConstablePost) do
			post(instance)
		end
	end
	task.spawn(function()
		while true do
			if PlaceInfo.kind() == "Map" then
				publish()
			end
			refresh()
			task.wait(PUBLISH_EVERY)
		end
	end)
end

return HubBountyService
