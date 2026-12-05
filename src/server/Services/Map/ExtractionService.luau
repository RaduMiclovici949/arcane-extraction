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
-- 0.47 B01 (ExtractionRoutes flag): gates with a Config/ExtractionRoutes
-- profile follow Util/RouteRules on top of every rule above: conditional
-- gates only during their live window, secret routes also need the route
-- clue, the emergency recovery gate is marked; a closed gate shows its
-- permanent fallback (attributes RouteProfile / RouteId / RouteFallback and a
-- route sign). Same channel, same settlement, no new gate.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MovementGuard = require(script.Parent.Parent.Parent.Util.MovementGuard)

local Shared = ReplicatedStorage.Shared
local Maps = require(Shared.Config.Maps)
local Text = require(Shared.Util.Text)
local Refusal = require(Shared.Util.Refusal) -- 0.48 WP07 next action (Recovery048)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Prompts = require(script.Parent.Parent.Parent.Util.Prompts)
local RouteRules = require(script.Parent.Parent.Parent.Util.RouteRules)
local Build = require(script.Parent.Parent.Parent.Util.Build)
local ExtractionRoutes = require(Shared.Config.ExtractionRoutes)

type Channeling = { channel: BasePart, endsAt: number, gateId: string? }

local FeatureFlags = require(Shared.Util.FeatureFlags)
local Catalog = require(script.Parent.Parent.Parent.Util.AuthoredCatalog)
local Pathfinding = game:GetService("PathfindingService")
local ExtractionService = {}
local windows: { [string]: string? } = {}
local gates: { [string]: BasePart? } = {}
local prompts: { [BasePart]: ProximityPrompt } = {}
local definitions: { [string]: any } = {}
local gateNames: { [string]: string } = {}
for _, region in Catalog.Regions do
	for _, gate in region.gates do
		gateNames[gate.id] = gate.name
		if gate.eventWindow then
			definitions[gate.eventWindow.openSignal] = gate
		end
	end
end
local routesOn = false -- 0.47 B01: ExtractionRoutes flag (read in Start)
local routeSigns: { [BasePart]: TextLabel } = {}

local RaidService
local CombatService
local StatusService
local SpellService: any
local DataService: any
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
		Notify:FireClient(player, Refusal.text("Extraction.ExtractionInterrupted", { reason = reason }), "bad")
	end
end

-- 0.47 B01: the route profile of this channel (nil = flag off / no profile).
local function routeOf(channel: BasePart): any?
	local gateId = channel:GetAttribute("GateId")
	return if routesOn and typeof(gateId) == "string" then ExtractionRoutes.ByGate[gateId] else nil
end

local function updateRouteSign(channel: BasePart)
	local label = routeSigns[channel]
	local profile = routeOf(channel)
	if not label or not profile then
		return
	end
	local state = RouteRules.signState(profile, channel:GetAttribute("Open") :: boolean?)
	local fallback = gateNames[profile.fallback] or profile.fallback
	if state == "recovery" then
		label.Text = Text.get("Extraction.Route.RecoverySign")
	elseif state == "open" then
		label.Text = Text.get(
			if profile.type == "secret_route" then "Extraction.Route.SecretOpenSign" else "Extraction.Route.OpenSign"
		)
	else
		label.Text = Text.format("Extraction.Route.ClosedSign", { name = fallback })
	end
	label.TextColor3 = if state == "closed" then Color3.fromRGB(255, 170, 120) else Color3.fromRGB(170, 255, 200)
end

-- A small marker above the gate carrying the route sign (visible to everyone).
local function markRoute(channel: BasePart)
	local profile = routeOf(channel)
	if not profile or RouteRules.signState(profile, nil) == nil then
		return
	end
	channel:SetAttribute("RouteProfile", profile.type)
	channel:SetAttribute("RouteId", profile.id)
	channel:SetAttribute("RouteFallback", profile.fallback)
	local marker = Build.part(
		channel,
		"RouteSign",
		Vector3.new(1, 1, 1),
		CFrame.new(channel.Position + Vector3.new(0, 4, 0)),
		Color3.new(1, 1, 1)
	)
	marker.Transparency = 1
	marker.CanCollide, marker.CanQuery, marker.CanTouch = false, false, false
	Build.sign(marker, "", Color3.new(1, 1, 1), { width = 260, height = 36, maxDistance = 220, alwaysOnTop = true })
	local gui = marker:FindFirstChildOfClass("BillboardGui")
	local label = gui and gui:FindFirstChildOfClass("TextLabel")
	if label then
		routeSigns[channel] = label
	end
	updateRouteSign(channel)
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
	local gateId = channel:GetAttribute("GateId")
	local profile = routeOf(channel)
	if profile then
		local data = DataService:GetData(player)
		local verdict = RouteRules.canBegin(profile, {
			open = channel:GetAttribute("Open") :: boolean?,
			clue = RouteRules.clueKnown(data and data.Progress, profile.clue),
		})
		local fallback = RouteRules.fallbackFor(profile, verdict)
		if verdict ~= "ok" then
			local name = gateNames[fallback or ""] or fallback or ""
			Notify:FireClient(
				player,
				Text.format(
					if verdict == "noClue" then "Extraction.Route.NeedsClue" else "Extraction.Route.Closed",
					{ name = name }
				),
				"bad"
			)
			return
		end
	end
	local endsAt = workspace:GetServerTimeNow() + Maps.ChannelSeconds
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

-- A route window closed under a channeling player: cancel and, for a
-- profiled route (ExtractionRoutes), name the nearest permanent gate.
local function closedCancel(player: Player, channel: BasePart)
	cancel(player, "the channel closed")
	local profile = routeOf(channel)
	if profile then
		Notify:FireClient(
			player,
			Text.format("Extraction.Route.Closed", { name = gateNames[profile.fallback] or profile.fallback }),
			"info"
		)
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
	updateRouteSign(channel)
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
					closedCancel(player, channel)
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
	markRoute(instance)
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
	DataService = registry.DataService
end

function ExtractionService:Start()
	routesOn = FeatureFlags.isEnabled("ExtractionRoutes")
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
				elseif
					not entry.channel:IsDescendantOf(workspace)
					or RouteRules.shouldCancel(routeOf(entry.channel), entry.channel:GetAttribute("Open") :: boolean?)
				then
					closedCancel(player, entry.channel)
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
