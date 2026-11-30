--!strict
-- Owns extraction channels (DESIGN §4): start a channel at a portal, stay
-- close for Maps.ChannelSeconds, don't get hit. Then RaidService:Extract
-- banks everything and MapSessionService sends the player to the Tavern.
--
-- Map setup: BaseParts tagged "Channel". Optional attributes:
--   ChannelName (string)  shown on the prompt and in announcements
--   GateId (string)       verified authored or retained legacy gate identity
--   OpenEvery (number)    temporary channel: opens once per this many seconds
--   OpenFor (number)      ... and stays open this long (announced to everyone)
-- Replicates Player attributes "ExtractEndsAt" (server time) and
-- "ExtractDuration" while channeling, for the client progress bar, and the
-- channel part attribute "Open" (bool).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MovementGuard = require(script.Parent.Parent.Parent.Util.MovementGuard)

local Shared = ReplicatedStorage.Shared
local Maps = require(Shared.Config.Maps)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Prompts = require(script.Parent.Parent.Parent.Util.Prompts)

type Channeling = { channel: BasePart, endsAt: number, gateId: string? }

local ExtractionService = {}

local RaidService
local CombatService
local StatusService
local SpellService: any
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
	if
		channeling[player]
		or not RaidService:IsInRun(player)
		or channel:GetAttribute("Open") == false
		or player:GetAttribute("Downed") -- 0.3: no extracting while downed
	then
		return
	end
	local endsAt = workspace:GetServerTimeNow() + Maps.ChannelSeconds
	local gateId = channel:GetAttribute("GateId")
	channeling[player] = {
		channel = channel,
		endsAt = endsAt,
		gateId = if typeof(gateId) == "string" then gateId else nil,
	}
	player:SetAttribute("ExtractEndsAt", endsAt)
	player:SetAttribute("ExtractDuration", Maps.ChannelSeconds)
	Notify:FireClient(player, "Channeling... stay close and don't get hit!", "info")
end

local function complete(player: Player, entry: Channeling)
	channeling[player] = nil
	clearAttributes(player)
	RaidService:Extract(player, entry.gateId) -- MapSessionService handles the trip home
end

local function notifyAll(text: string, kind: string)
	for _, player in Players:GetPlayers() do
		Notify:FireClient(player, text, kind)
	end
end

-- Temporary channel: closed, then open for OpenFor seconds once per OpenEvery.
local function runSchedule(channel: BasePart, prompt: ProximityPrompt, name: string, every: number, openFor: number)
	local function setOpen(open: boolean)
		channel:SetAttribute("Open", open)
		prompt.Enabled = open
		channel.Transparency = if open then 0.2 else 0.85
		if not open then
			for player, entry in channeling do
				if entry.channel == channel then
					cancel(player, "the channel closed")
				end
			end
		end
	end
	setOpen(false)
	task.spawn(function()
		while channel.Parent do
			task.wait(every - openFor)
			setOpen(true)
			notifyAll(`The {name} is open for {math.floor(openFor / 60 + 0.5)} minutes!`, "info")
			task.wait(openFor)
			setOpen(false)
			notifyAll(`The {name} has closed.`, "info")
		end
	end)
end

local function register(instance: Instance)
	if not instance:IsA("BasePart") or registered[instance] then
		return
	end
	registered[instance] = true
	local name = instance:GetAttribute("ChannelName")
	local channelName = if typeof(name) == "string" then name else "Channel"
	local prompt = Prompts.create(instance, {
		actionText = "Extract",
		objectText = channelName,
		maxDistance = Maps.ChannelRadius,
	})
	Prompts.onTriggered(prompt, function(player)
		begin(player, instance)
	end)
	if instance:GetAttribute("EventGateSignal") then
		instance:SetAttribute("Open", false)
		prompt.Enabled = false
	end
	local every, openFor = instance:GetAttribute("OpenEvery"), instance:GetAttribute("OpenFor")
	if typeof(every) == "number" and typeof(openFor) == "number" and every > openFor then
		runSchedule(instance, prompt, channelName, every, openFor)
	end
end

-- Is this player currently channeling? (for UI/other systems)
function ExtractionService:IsChanneling(player: Player): boolean
	return channeling[player] ~= nil
end

function ExtractionService:Init(registry)
	RaidService = registry.RaidService
	CombatService = registry.CombatService
	StatusService = registry.StatusService
	SpellService = registry.SpellService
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
	-- F07: the player's own accepted spell cast cancels their channel
	SpellService:OnCastAccepted(function(player: Player)
		if channeling[player] then
			cancel(player, "you cast a spell")
		end
	end)
	StatusService:OnInterrupted(function(humanoid)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if player then
			cancel(player, "a spell broke your focus")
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
				elseif not entry.channel:IsDescendantOf(workspace) or entry.channel:GetAttribute("Open") == false then
					cancel(player, "the channel closed")
				elseif not MovementGuard.withinRange(player, entry.channel.Position, Maps.ChannelRadius + 4) then
					cancel(player, "you moved too far from the channel")
				elseif now >= entry.endsAt then
					complete(player, entry)
				end
			end
		end
	end)
end

return ExtractionService
