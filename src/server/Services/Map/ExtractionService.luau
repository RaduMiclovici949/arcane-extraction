--!strict
-- Owns extraction channels (DESIGN §4): start a channel at a portal, stay
-- close for Maps.ChannelSeconds, don't get hit. Then RaidService:Extract
-- banks everything and MapSessionService sends the player to the Tavern.
--
-- Map setup: BaseParts tagged "Channel".
-- Replicates Player attributes "ExtractEndsAt" (server time) and
-- "ExtractDuration" while channeling, for the client progress bar.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Maps = require(Shared.Config.Maps)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Prompts = require(script.Parent.Parent.Parent.Util.Prompts)

type Channeling = { channel: BasePart, endsAt: number }

local ExtractionService = {}

local RaidService
local CombatService
local channeling: { [Player]: Channeling } = {}
local registered: { [BasePart]: boolean } = {}

local Notify = Net.get("Notify")

local function clearAttributes(player: Player)
	player:SetAttribute("ExtractEndsAt", nil)
	player:SetAttribute("ExtractDuration", nil)
end

local function cancel(player: Player, reason: string?)
	if not channeling[player] then
		return
	end
	channeling[player] = nil
	clearAttributes(player)
	if reason then
		Notify:FireClient(player, `Extraction interrupted: {reason}`, "bad")
	end
end

local function begin(player: Player, channel: BasePart)
	if channeling[player] or not RaidService:IsInRun(player) then
		return
	end
	local endsAt = workspace:GetServerTimeNow() + Maps.ChannelSeconds
	channeling[player] = { channel = channel, endsAt = endsAt }
	player:SetAttribute("ExtractEndsAt", endsAt)
	player:SetAttribute("ExtractDuration", Maps.ChannelSeconds)
	Notify:FireClient(player, "Channeling... stay close and don't get hit!", "info")
end

local function complete(player: Player)
	channeling[player] = nil
	clearAttributes(player)
	RaidService:Extract(player) -- MapSessionService handles the trip home
end

local function register(instance: Instance)
	if not instance:IsA("BasePart") or registered[instance] then
		return
	end
	registered[instance] = true
	local prompt = Prompts.create(instance, {
		actionText = "Extract",
		objectText = "Channel",
		maxDistance = Maps.ChannelRadius,
	})
	Prompts.onTriggered(prompt, function(player)
		begin(player, instance)
	end)
end

-- Is this player currently channeling? (for UI/other systems)
function ExtractionService:IsChanneling(player: Player): boolean
	return channeling[player] ~= nil
end

function ExtractionService:Init(registry)
	RaidService = registry.RaidService
	CombatService = registry.CombatService
end

function ExtractionService:Start()
	CollectionService:GetInstanceAddedSignal(MapTags.Channel):Connect(register)
	for _, instance in CollectionService:GetTagged(MapTags.Channel) do
		register(instance)
	end

	CombatService:OnDamaged(function(humanoid)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if player then
			cancel(player, "you took damage")
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		channeling[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(0.1)
			local now = workspace:GetServerTimeNow()
			for player, entry in channeling do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				if not root or not humanoid or humanoid.Health <= 0 or not RaidService:IsInRun(player) then
					cancel(player, nil)
				elseif (root.Position - entry.channel.Position).Magnitude > Maps.ChannelRadius + 4 then
					cancel(player, "you moved too far from the channel")
				elseif now >= entry.endsAt then
					complete(player)
				end
			end
		end
	end)
end

return ExtractionService
