--!strict
-- Owns treasure stashes (UPDATE_0.2 §3.6). Finding a Treasure Map hides a
-- stash ("BuriedTreasure" container: 2 rolls starting at Rare) at a random
-- spot on this map for 10 minutes. Only the finder sees the marker (the
-- stash part's "OwnerUserId" attribute; client TreasureController), but
-- anyone who stumbles on it can dig it up. It's gone after one search or
-- when the time runs out.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)

local TreasureMapService = {}
local RaidService: any

local STASH_SECONDS = 10 * 60 -- [DEFAULT]
local SEARCH_HALF_SIZE = 380 -- studs from the map center to look for a spot

local Notify = Net.get("Notify")
local rng = Random.new()

-- A random open ground spot, or nil if none was found.
local function randomSpot(): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {}
	for _ = 1, 30 do
		local x = rng:NextNumber(-SEARCH_HALF_SIZE, SEARCH_HALF_SIZE)
		local z = rng:NextNumber(-SEARCH_HALF_SIZE, SEARCH_HALF_SIZE)
		local hit = workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -400, 0), params)
		if hit and hit.Instance == workspace.Terrain and hit.Material ~= Enum.Material.Water then
			return hit.Position
		end
	end
	return nil
end

function TreasureMapService:MapFound(player: Player)
	local spot = randomSpot()
	if not spot then
		return
	end
	local stash = Instance.new("Part")
	stash.Name = "BuriedTreasure"
	stash.Anchored = true
	stash.Size = Vector3.new(3, 1.2, 3)
	stash.CFrame = CFrame.new(spot + Vector3.new(0, 0.4, 0))
	stash.Color = Color3.fromRGB(110, 85, 55)
	stash.Material = Enum.Material.Ground
	stash:SetAttribute("ContainerType", "BuriedTreasure")
	stash:SetAttribute("OwnerUserId", player.UserId)
	stash:SetAttribute("ExpiresAt", workspace:GetServerTimeNow() + STASH_SECONDS)
	stash.Parent = workspace
	CollectionService:AddTag(stash, MapTags.Container)
	Notify:FireClient(player, "The treasure map shows a hidden stash! Follow the marker (10 minutes).", "good")
	-- Gone once someone empties it, or when time runs out
	stash:GetAttributeChangedSignal("Remaining"):Connect(function()
		if stash:GetAttribute("Remaining") == 0 then
			if RaidService and player.Parent then
				RaidService:CountStat(player, "TreasureMaps") -- M9.9 Treasure Hunter
			end
			task.delay(1, function()
				stash:Destroy()
			end)
		end
	end)
	task.delay(STASH_SECONDS, function()
		if stash.Parent then
			stash:Destroy()
		end
	end)
end

function TreasureMapService:Init(registry)
	RaidService = registry.RaidService
end

return TreasureMapService
