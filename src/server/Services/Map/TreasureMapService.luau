--!strict
-- Owns treasure stashes (UPDATE_0.2 §3.6). Finding a Treasure Map hides a
-- stash ("BuriedTreasure" container: 2 rolls starting at Rare) at a random
-- spot on this map for 10 minutes. Only the finder sees the marker (the
-- stash part's "OwnerUserId" attribute; client TreasureController), but
-- anyone who stumbles on it can dig it up. It's gone after one search or
-- when the time runs out.
-- 0.46 M10.17: multi-stage. The map first leads through TreasureHunt.Stages
-- clue sites (randomized valid ground spots); only the finder can read a
-- clue ("Read clue" prompt, tagged TreasureClue, OwnerUserId), which points to
-- the next site. The last clue reveals the one shared physical stash. The
-- finder's map is consumed when the finder claims the stash.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local MapTags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)

local TreasureMapService = {}
local RaidService: any

local STASH_SECONDS = 10 * 60 -- [DEFAULT]
local SEARCH_HALF_SIZE = 380 -- studs from the map center to look for a spot

local Notify = Net.get("Notify")
local rng = Random.new()
local TreasureHunt = require(script.Parent.Parent.Parent.Util.TreasureHunt)
local Prompts = require(script.Parent.Parent.Parent.Util.Prompts)
local InventoryService: any
local LootService: any

-- Ground under a wanted spot (terrain, not water), or nil.
local function groundAt(spot: Vector3): Vector3?
	if math.abs(spot.X) > SEARCH_HALF_SIZE or math.abs(spot.Z) > SEARCH_HALF_SIZE then
		return nil
	end
	local hit = workspace:Raycast(Vector3.new(spot.X, 300, spot.Z), Vector3.new(0, -400, 0), RaycastParams.new())
	if hit and hit.Instance == workspace.Terrain and hit.Material ~= Enum.Material.Water then
		return hit.Position
	end
	return nil
end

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

-- The shared stash at the end of a hunt (one instance; anyone can dig it).
local function placeStash(player: Player, spot: Vector3, expiresAt: number)
	local stash = Instance.new("Part")
	stash.Name = "BuriedTreasure"
	stash.Anchored = true
	stash.Size = Vector3.new(3, 1.2, 3)
	stash.CFrame = CFrame.new(spot + Vector3.new(0, 0.4, 0))
	stash.Color = Color3.fromRGB(110, 85, 55)
	stash.Material = Enum.Material.Ground
	stash:SetAttribute("ContainerType", "BuriedTreasure")
	stash:SetAttribute("OwnerUserId", player.UserId)
	stash:SetAttribute("ExpiresAt", expiresAt)
	stash.Parent = workspace
	CollectionService:AddTag(stash, MapTags.Container)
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
	task.delay(math.max(1, expiresAt - workspace:GetServerTimeNow()), function()
		if stash.Parent then
			stash:Destroy()
		end
	end)
end

-- One clue site; reading it (finder only) leads on.
local function placeClue(
	player: Player,
	site: Vector3,
	nextSite: Vector3,
	last: boolean,
	expiresAt: number,
	onRead: () -> ()
)
	local clue = Instance.new("Part")
	clue.Name = "TreasureClue"
	clue.Anchored = true
	clue.CanCollide = false
	clue.Size = Vector3.new(1.4, 2.4, 0.4)
	clue.CFrame = CFrame.new(site + Vector3.new(0, 1.2, 0))
	clue.Color = Color3.fromRGB(200, 170, 110)
	clue.Material = Enum.Material.Wood
	clue:SetAttribute("OwnerUserId", player.UserId)
	clue:SetAttribute("ExpiresAt", expiresAt)
	clue.Parent = workspace
	CollectionService:AddTag(clue, "TreasureClue")
	local prompt = Prompts.create(
		clue,
		{ actionText = "Read clue", objectText = "Treasure mark", holdDuration = 0.5, maxDistance = 10 }
	)
	local read = false
	Prompts.onTriggered(prompt, function(reader: Player)
		if reader ~= player then
			Notify:FireClient(reader, Text.get("TreasureMap.TheMarksMeanNothing"), "info")
			return
		end
		if read then
			return
		end
		read = true
		Notify:FireClient(player, TreasureHunt.clue(site, nextSite, last), "good")
		onRead()
		clue:Destroy()
	end)
	task.delay(math.max(1, expiresAt - workspace:GetServerTimeNow()), function()
		if clue.Parent then
			clue:Destroy()
		end
	end)
end

function TreasureMapService:MapFound(player: Player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local start = (root and root.Position) or randomSpot()
	if not start then
		return
	end
	local function random(): number
		return rng:NextNumber()
	end
	-- the chain: clue sites, then the stash; fall back to a direct stash
	local sites: { Vector3 } = {}
	local from = start
	for _ = 1, TreasureHunt.Stages + 1 do
		local site = TreasureHunt.nextSite(random, from, groundAt)
		if not site then
			break
		end
		table.insert(sites, site)
		from = site
	end
	local expiresAt = workspace:GetServerTimeNow() + TreasureHunt.Seconds
	if #sites < 2 then
		local spot = randomSpot()
		if spot then
			placeStash(player, spot, workspace:GetServerTimeNow() + STASH_SECONDS)
			Notify:FireClient(player, Text.get("TreasureMap.TheTreasureMapShows"), "good")
		end
		return
	end
	local function stage(index: number)
		if index >= #sites then
			placeStash(player, sites[#sites], expiresAt)
			Notify:FireClient(player, Text.get("TreasureMap.TheLastMarkPoints"), "good")
			return
		end
		placeClue(player, sites[index], sites[index + 1], index + 1 == #sites, expiresAt, function()
			stage(index + 1)
		end)
	end
	Notify:FireClient(
		player,
		Text.format(
			"TreasureMap.Marks15Minutes",
			{ clue = TreasureHunt.clue(start, sites[1], false), value = #sites - 1 }
		),
		"good"
	)
	stage(1)
end

function TreasureMapService:Init(registry)
	RaidService = registry.RaidService
	InventoryService = registry.InventoryService
	LootService = registry.LootService
end

function TreasureMapService:Start()
	-- Studio only: ServerStorage.DebugTreasureMap:Fire(player) starts a hunt as
	-- if the player had found a map (mock saves only).
	if game:GetService("RunService"):IsStudio() then
		local debug = Instance.new("BindableEvent")
		debug.Name = "DebugTreasureMap"
		debug.Event:Connect(function(player: Player)
			TreasureMapService:MapFound(player)
		end)
		debug.Parent = game:GetService("ServerStorage")
	end
	-- M10.17: the finder's map is consumed when the finder claims the stash
	LootService:OnFound(function(player: Player, found: { any }, part: BasePart)
		if
			#found > 0
			and part:GetAttribute("ContainerType") == "BuriedTreasure"
			and TreasureHunt.consumesToken(part:GetAttribute("OwnerUserId") :: number, player.UserId)
		then
			local used = InventoryService:TakeFromBagWhere(player, function(template: any)
				return template.treasureMap == true
			end)
			if used then
				Notify:FireClient(player, Text.get("TreasureMap.YourTreasureMapIs"), "info")
			end
		end
	end)
end

return TreasureMapService
