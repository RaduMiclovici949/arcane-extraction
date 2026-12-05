--!strict
-- Unstuck (0.46 WP16, FD42.41, QOL.33-35). A stuck player in an expedition
-- asks RequestUnstuck(); after a 10 s channel (stand still, don't get hit)
-- they are moved to the nearest safe point: a map spawn or road waypoint
-- outside every hostile zone (Util/Unstuck). Refused when downed, in
-- combat, right after a crime, or on cooldown, so it is never an escape
-- tool. Replicates UnstuckEndsAt / UnstuckDuration for the HUD bar.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Unstuck)
local Text = require(Shared.Util.Text)
local Refusal = require(Shared.Util.Refusal) -- 0.48 WP07 next action (Recovery048)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local MovementGuard = require(Util.MovementGuard)
local RateLimit = require(Util.RateLimit)
local Unstuck = require(Util.Unstuck)

local UnstuckService = {}
UnstuckService.OptionalDependencies = { "DownedService" }

local RaidService: any
local CombatService: any
local StateService: any
local DownedService: any

local Notify = Net.get("Notify")
local canRequest = RateLimit.new(1)
local cooldownUntil: { [Player]: number } = {}
local lastCrimeAt: { [Player]: number } = {}
local channeling: { [Player]: boolean } = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function candidates(): { Vector3 }
	local out: { Vector3 } = {}
	for _, inst in workspace:GetDescendants() do
		if inst:IsA("SpawnLocation") and string.sub(inst.Name, 1, 8) == "MapSpawn" then
			table.insert(out, inst.Position + Vector3.new(0, 3, 0))
		end
	end
	for _, part in CollectionService:GetTagged(MapTags.Waypoint) do
		if part:IsA("BasePart") then
			table.insert(out, part.Position + Vector3.new(0, 3, 0))
		end
	end
	return out
end

local function zones(): { Unstuck.Zone }
	local out: { Unstuck.Zone } = {}
	for _, part in CollectionService:GetTagged(MapTags.HostileZone) do
		if part:IsA("BasePart") then
			table.insert(out, { cframe = part.CFrame, size = part.Size })
		end
	end
	return out
end

local function clear(player: Player)
	channeling[player] = nil
	player:SetAttribute("UnstuckEndsAt", nil)
	player:SetAttribute("UnstuckDuration", nil)
end

-- Validation order: rate limit -> state (Util/Unstuck.refusal) -> rules
local function onRequest(player: Player)
	if not canRequest(player) then
		return
	end
	local root = rootOf(player)
	local reason = Unstuck.refusal({
		inRun = RaidService:IsInRun(player) and root ~= nil,
		downed = DownedService ~= nil and DownedService:IsDowned(player),
		channeling = channeling[player] == true,
		now = os.clock(),
		lastDamagedAt = CombatService:GetLastDamagedAt(player),
		lastCrimeAt = lastCrimeAt[player] or -math.huge,
		cooldownUntil = cooldownUntil[player] or 0,
	})
	if reason or not root then
		Notify:FireClient(
			player,
			Refusal.append(reason or Text.get("Unstuck.YouCantDoThat"), "Recovery.Next.Unstuck"),
			"bad"
		)
		return
	end
	channeling[player] = true
	local start = root.Position
	local startedAt = os.clock()
	player:SetAttribute("UnstuckEndsAt", workspace:GetServerTimeNow() + Config.ChannelSeconds)
	player:SetAttribute("UnstuckDuration", Config.ChannelSeconds)
	Notify:FireClient(player, Text.get("Unstuck.GettingUnstuckStandStill"), "info")
	task.spawn(function()
		while os.clock() - startedAt < Config.ChannelSeconds do
			task.wait(0.25)
			local now = rootOf(player)
			if
				player.Parent ~= Players
				or not now
				or not RaidService:IsInRun(player)
				or Unstuck.broken(start, now.Position, startedAt, CombatService:GetLastDamagedAt(player))
			then
				clear(player)
				if player.Parent == Players then
					Notify:FireClient(player, Text.get("Unstuck.UnstuckCancelledYouMoved"), "bad")
				end
				return
			end
		end
		clear(player)
		local current = rootOf(player)
		local destination = current and Unstuck.pick(current.Position, candidates(), zones())
		if not current or not destination then
			Notify:FireClient(player, Text.get("Unstuck.NoSafeSpotNearby"), "bad")
			return
		end
		cooldownUntil[player] = os.clock() + Config.CooldownSeconds
		MovementGuard.teleported(player, destination)
		current.CFrame = CFrame.new(destination)
		Notify:FireClient(player, Text.get("Unstuck.YoureFree"), "good")
	end)
end

function UnstuckService:Init(registry)
	RaidService = registry.RaidService
	CombatService = registry.CombatService
	StateService = registry.StateService
	DownedService = registry.DownedService
end

function UnstuckService:Start()
	Net.get("RequestUnstuck").OnServerEvent:Connect(onRequest)
	StateService:OnTurnedRed(function(player: Player)
		lastCrimeAt[player] = os.clock()
	end)
	local function watch(player: Player)
		player:GetAttributeChangedSignal("Wanted"):Connect(function()
			lastCrimeAt[player] = os.clock() -- every reported crime (WantedService)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		cooldownUntil[player], lastCrimeAt[player], channeling[player] = nil, nil, nil
	end)
end

return UnstuckService
