--!strict
-- Owns fishing (UPDATE_0.2 §5.1, Config/Fishing). A FishingSpot part
-- (MapTags) has a "Fish" prompt and attribute Pool:
--   Pond  (Neighborhood): needs your own Fishing Pond; fish go to the stash
--   River (maps): Red rules apply (only Red players can take loot, and you
--         can be attacked meanwhile); fish go to the bag
-- Cast with the prompt, wait for the bite ("FishBiteAt" Player attribute,
-- server time), then RequestFishReel within Fishing.reelWindow. The server
-- picks the bite time and checks the reel at its own clock.
-- Every new kind of fish fills the fish index (UnlockService "Fish_<id>");
-- the whole index gives the Angler title.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MovementGuard = require(script.Parent.Parent.Parent.Util.MovementGuard)

local Shared = ReplicatedStorage.Shared
local Fishing = require(Shared.Config.Fishing)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Items = require(Shared.Config.Items)
local Maps = require(Shared.Config.Maps)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Prompts = require(Util.Prompts)
local RateLimit = require(Util.RateLimit)

local FishingService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
FishingService.OptionalDependencies = { "BuildingService", "StateService" }

local InventoryService: any
local UnlockService: any
local BuildingService: any -- Neighborhood
local StateService: any -- Map
local RaidService: any

local Notify = Net.get("Notify")
local canReel = RateLimit.new(0.2)
local rng = Random.new()

type Session = { pool: string, spot: BasePart, biteAt: number }
local sessions: { [Player]: Session } = {}
local caughtCallbacks: { (Player, string) -> () } = {}

local function clear(player: Player)
	sessions[player] = nil
	player:SetAttribute("FishBiteAt", nil)
end

-- Why this player can't fish here (nil = can).
local function blocked(player: Player, pool: string): string?
	if pool == "Pond" then
		if
			PlaceInfo.kind() ~= "Neighborhood"
			or not BuildingService
			or BuildingService:GetLevel(player, "FishingPond") <= 0
		then
			return "Build a Fishing Pond at your house first."
		end
		return nil
	end
	if not RaidService:IsInRun(player) or not StateService or not StateService:CanLoot(player) then
		return "Only Red wizards can fish here (it's someone's river)."
	end
	return nil
end

local function cast(player: Player, spot: BasePart)
	local pool = spot:GetAttribute("Pool")
	if typeof(pool) ~= "string" or not Fishing.Pools[pool] or sessions[player] then
		return
	end
	local reason = blocked(player, pool)
	if reason then
		Notify:FireClient(player, reason, "bad")
		return
	end
	local biteAt = workspace:GetServerTimeNow() + rng:NextNumber(Fishing.waitMin, Fishing.waitMax)
	sessions[player] = { pool = pool, spot = spot, biteAt = biteAt }
	player:SetAttribute("FishBiteAt", biteAt)
	task.delay(biteAt - workspace:GetServerTimeNow() + Fishing.reelWindow + Fishing.latency + 0.5, function()
		local session = sessions[player]
		if session and session.biteAt == biteAt then
			clear(player)
			Notify:FireClient(player, Text.get("Fishing.ItGotAway"), "info")
		end
	end)
end

local function catchOf(pool: string): string
	local catches = Fishing.Pools[pool]
	local total = 0
	for _, entry in catches do
		total += entry.weight
	end
	local pick = rng:NextNumber() * total
	for _, entry in catches do
		pick -= entry.weight
		if pick <= 0 then
			return entry.item
		end
	end
	return catches[1].item
end

local function onReel(player: Player)
	if not canReel(player) then
		return
	end
	local session = sessions[player]
	if not session then
		return
	end
	local now = workspace:GetServerTimeNow()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	clear(player)
	if not root or not MovementGuard.withinRange(player, session.spot.Position, Maps.InteractRange + 12) then
		return
	end
	if now < session.biteAt - Fishing.latency then
		Notify:FireClient(player, Text.get("Fishing.TooEarlyTheFish"), "info")
		return
	end
	if now > session.biteAt + Fishing.reelWindow + Fishing.latency then
		Notify:FireClient(player, Text.get("Fishing.TooLateItGot"), "info")
		return
	end
	local fishId = catchOf(session.pool)
	local fish = Items[fishId]
	local item = if session.pool == "Pond"
		then (InventoryService:HasStashSpace(player) and InventoryService:CreateItem(fishId))
		else InventoryService:CreateIntoBag(player, fishId)
	if session.pool == "Pond" and item then
		InventoryService:AddToStash(player, item)
	end
	if not item then
		Notify:FireClient(
			player,
			if session.pool == "Pond" then Text.get("Fishing.YourStashIsFull") else Text.get("Fishing.YourBagIsFull"),
			"bad"
		)
		return
	end
	Notify:FireClient(player, Text.format("Fishing.YouCaughtA", { displayName = fish.displayName }), "good")
	for _, callback in caughtCallbacks do
		task.spawn(callback, player, fishId)
	end
	-- Fish index (UnlockService): the whole index gives the Angler title
	if UnlockService:Grant(player, fishId, nil) then
		Notify:FireClient(player, Text.format("Fishing.NewFishForYour", { displayName = fish.displayName }), "good")
		local all = true
		for _, pool in Fishing.Pools :: { [string]: { Fishing.Catch } } do
			for _, entry in pool do
				all = all and UnlockService:Has(player, entry.item)
			end
		end
		if all then
			UnlockService:Grant(player, "Cosmetic_TitleAngler", "Fish index complete! Title unlocked: Angler")
		end
	end
end

local function register(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local prompt = Prompts.create(
		instance,
		{ actionText = "Fish", objectText = "Fishing spot", maxDistance = Maps.InteractRange + 6 }
	)
	Prompts.onTriggered(prompt, function(player)
		cast(player, instance)
	end)
end

-- Fires when a player catches a fish (XP, quests).
function FishingService:OnCaught(callback: (Player, string) -> ())
	table.insert(caughtCallbacks, callback)
end

function FishingService:Init(registry)
	InventoryService = registry.InventoryService
	UnlockService = registry.UnlockService
	BuildingService = registry.BuildingService
	StateService = registry.StateService
	RaidService = registry.RaidService
end

function FishingService:Start()
	if FeatureFlags.isEnabled("RetireFishing") then
		return -- 0.3: fishing removed; no spots, no reel handler
	end
	Net.get("RequestFishReel").OnServerEvent:Connect(onReel)
	CollectionService:GetInstanceAddedSignal(MapTags.FishingSpot):Connect(register)
	for _, instance in CollectionService:GetTagged(MapTags.FishingSpot) do
		register(instance)
	end
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
	end)
end

return FishingService
