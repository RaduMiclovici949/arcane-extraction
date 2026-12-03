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
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Prompts = require(script.Parent.Parent.Parent.Util.Prompts)

type Channeling = { channel: BasePart, endsAt: number, gateId: string? }

local FeatureFlags = require(Shared.Util.FeatureFlags)
local Catalog = require(script.Parent.Parent.Parent.Util.AuthoredCatalog)
local Pathfinding = game:GetService("PathfindingService")
local ExtractionService = {}
local windows: { [string]: string? } = {}
local gates: { [string]: BasePart? } = {}
local prompts: { [BasePart]: ProximityPrompt } = {}
local definitions: { [string]: any } = {}
for _, region in Catalog.Regions do
	for _, gate in region.gates do
		if gate.eventWindow then
			definitions[gate.eventWindow.openSignal] = gate
		end
	end
end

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
		Notify:FireClient(player, Text.format("Extraction.ExtractionInterrupted", { reason = reason }), "bad")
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
	Notify:FireClient(player, Text.get("Extraction.ChannelingStayCloseAnd"), "info")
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

local function refresh(channel: BasePart)
	local prompt = prompts[channel]
	if not prompt then
		return
	end
	local open = channel:GetAttribute("CadenceOpen") == true or channel:GetAttribute("EventLaneOpen") == true
	channel:SetAttribute("Open", open)
	prompt.Enabled = open
	channel.Transparency = if open then 0.2 else 0.85
end

local function laneClear(part: BasePart, site: string): boolean
	for _, anchor in CollectionService:GetTagged(MapTags.Anchor) do
		if anchor:IsA("BasePart") and anchor:GetAttribute("Anchor") == site .. ".route" then
			local path = Pathfinding:CreatePath({ AgentRadius = 2, AgentHeight = 5 })
			local ok = pcall(function()
				path:ComputeAsync(anchor.Position + Vector3.yAxis * 3, part.Position + Vector3.yAxis * 3)
			end)
			if not ok or path.Status ~= Enum.PathStatus.Success then
				return false
			end
			for _, guard in CollectionService:GetTagged(MapTags.Guard) do
				if
					guard:IsA("Model")
					and guard.PrimaryPart
					and (guard.PrimaryPart.Position - part.Position).Magnitude < 10
				then
					return false
				end
			end
			return true
		end
	end
	return false
end

function ExtractionService:EventWindow(variant: any, guid: string, endsAt: number): (boolean) -> ()
	local signals: { string } = {}
	for _, signal in variant.gateSignals or {} do
		local gate = definitions[signal.id]
		if
			gate
			and gate.eventWindow.variantRegion == variant.region
			and gate.eventWindow.variantDistrict == variant.district
		then
			table.insert(signals, signal.id)
		end
	end
	local version = 0
	return function(requestOpen: boolean)
		version += 1
		local token = version
		for _, signal in signals do
			local gate = definitions[signal]
			local part = gates[gate.id]
			if not part then
				continue
			end
			if not requestOpen then
				if windows[signal] == guid then
					windows[signal] = nil
					part:SetAttribute("EventLaneOpen", false)
					refresh(part)
				end
				continue
			end
			windows[signal] = guid
			task.spawn(function()
				while token == version and windows[signal] == guid and part.Parent and os.time() < endsAt do
					local clear = laneClear(part, gate.at)
					if token ~= version or windows[signal] ~= guid or not part.Parent then
						return
					end
					part:SetAttribute("EventLaneOpen", clear and os.time() < endsAt)
					refresh(part)
					task.wait(3)
				end
				if token == version and windows[signal] == guid and part.Parent then
					windows[signal] = nil
					part:SetAttribute("EventLaneOpen", false)
					refresh(part)
				end
			end)
		end
	end
end

-- Temporary channel: closed, then open for OpenFor seconds once per OpenEvery.
local function runSchedule(channel: BasePart, name: string, every: number, openFor: number)
	local function setOpen(open: boolean)
		channel:SetAttribute("CadenceOpen", open)
		refresh(channel)
		if channel:GetAttribute("Open") == false then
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
			notifyAll(
				Text.format("Extraction.TheIsOpenFor", { name = name, value = math.floor(openFor / 60 + 0.5) }),
				"info"
			)
			task.wait(openFor)
			setOpen(false)
			notifyAll(Text.format("Extraction.TheHasClosed", { name = name }), "info")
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
	prompts[instance] = prompt
	local gateId = instance:GetAttribute("GateId")
	if typeof(gateId) == "string" then
		gates[gateId] = instance
		if FeatureFlags.isEnabled("AuthoredWorld") and definitions[gateId .. ".window"] then
			instance:SetAttribute("EventGateSignal", gateId .. ".window")
		end
	end
	if instance:GetAttribute("EventGateSignal") then
		instance:SetAttribute("Open", false)
		prompt.Enabled = false
	end
	local every, openFor = instance:GetAttribute("OpenEvery"), instance:GetAttribute("OpenFor")
	if typeof(every) == "number" and typeof(openFor) == "number" and every > openFor then
		runSchedule(instance, channelName, every, openFor)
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
