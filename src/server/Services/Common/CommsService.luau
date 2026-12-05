--!strict
-- Squad and Arcane Watch communication (Update 0.45; completes 0.3
-- MASTER_DESIGN §11 "private squad channel and Watch Radio"). Owner of
-- channel membership. Pure rules: Util/CommsRules; values: Config/Comms.
--
-- Membership is decided here, on the server, from server state only:
--   squad  Map: the same saved Run.SquadId (RaidService); Tavern: the same
--          Tavern squad (SquadService). Only players in THIS server.
--   watch  on-duty Arcane Watch officers in this server (StateService).
-- It is recomputed whenever something that decides it changes (join,
-- leave, run start/end, RunState / SquadMembers / VoiceEligible attributes),
-- so leaving, disconnecting, reconnecting and role changes take effect at once.
--
-- Text (flag SquadComms): Roblox TextChatService channels "Squad" / "Watch
-- Radio" under TextChatService.ArcaneChannels. Only members get a TextSource
-- (AddUserAsync), and ShouldDeliverCallback re-checks current membership of
-- sender and receiver, so nobody outside can read or post. Roblox applies its
-- own filtering, chat permissions, blocks and reporting to these messages.
-- Quick messages (RequestQuickMessage) and typed pings carry no user text:
-- equal access without voice.
--
-- Voice (flags VoiceChannels + Voice): Roblox's native audio API. Each
-- member who Roblox lets use voice has an AudioDeviceInput; for every
-- listener we keep one AudioDeviceOutput (Player = listener, so only that
-- player hears it) and a Wire from each other member's input. No wire = no
-- listening, so non-members can't hear a channel. Native proximity voice is
-- untouched. Mutes and Roblox blocks (sent by the client from Roblox's own
-- block list) remove wires; a block works both ways. Real eligibility and
-- multi-account voice tests are the 0.6 gate (Features.VoiceChannels).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage.Shared
local Comms = require(Shared.Config.Comms)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local CommsRules = require(Util.CommsRules)
local RateLimit = require(Util.RateLimit)

local CommsService = {}
CommsService.OptionalDependencies = { "StateService" }

local SquadService: any
local RaidService: any
local StateService: any
local SocialSafetyService: any

local CommsMessage = Net.get("CommsMessage")
local canQuick = RateLimit.new(Comms.QuickMessageCooldown)
local canSettings = RateLimit.new(0.5)

local channels: CommsRules.Channels = {}
local textChannels: { [string]: TextChannel } = {}
local links: { [string]: Wire } = {}
local outputs: { [number]: AudioDeviceOutput } = {}
local mutes: { [number]: { [number]: boolean } } = {}
local optOut: { [number]: { [string]: boolean } } = {} -- listener -> { squad, watch } voice off
local textFolder: Folder? = nil
local voiceFolder: Folder? = nil

local function textEnabled(): boolean
	return FeatureFlags.isEnabled("SquadComms")
end

local function voiceEnabled(): boolean
	return textEnabled() and FeatureFlags.isEnabled("VoiceChannels") and FeatureFlags.isEnabled("Voice")
end

local function audioInput(player: Player): AudioDeviceInput?
	return player:FindFirstChildOfClass("AudioDeviceInput")
end

local function roster(): { CommsRules.Member }
	local list: { CommsRules.Member } = {}
	local kind = PlaceInfo.kind()
	for _, player in Players:GetPlayers() do
		local squad: string? = nil
		local watch = false
		if kind == "Map" then
			local run = RaidService:GetRun(player)
			squad = run and run.SquadId
			watch = StateService ~= nil and StateService:IsPolice(player)
		elseif kind == "Tavern" then
			squad = SquadService:GetSquadId(player)
		end
		table.insert(list, {
			userId = player.UserId,
			squad = squad,
			watch = watch,
			voice = voiceEnabled() and player:GetAttribute("VoiceEligible") == true and audioInput(player) ~= nil,
		})
	end
	return list
end

-- Exposed for SocialService pings and for tests.
function CommsService:GetChannel(player: Player): (string?, { Player })
	local key, ids = CommsRules.peersOf(channels, player.UserId)
	local members: { Player } = {}
	for _, userId in ids do
		local member = Players:GetPlayerByUserId(userId)
		if member then
			table.insert(members, member)
		end
	end
	return key, members
end

local function channelName(key: string): string
	return if key == "watch" then Comms.WatchChannelName else Comms.SquadChannelName
end

local function isMember(key: string, userId: number): boolean
	local ids = channels[key]
	return ids ~= nil and table.find(ids, userId) ~= nil
end

local function ensureTextChannel(key: string): TextChannel?
	local existing = textChannels[key]
	if existing then
		return existing
	end
	if TextChatService.ChatVersion ~= Enum.ChatVersion.TextChatService then
		return nil -- legacy chat: quick messages and pings still work
	end
	if not textFolder then
		local folder = Instance.new("Folder")
		folder.Name = "ArcaneChannels"
		folder.Parent = TextChatService
		textFolder = folder
	end
	local channel = Instance.new("TextChannel")
	channel.Name = channelName(key)
	channel:SetAttribute("CommsChannel", key)
	channel.ShouldDeliverCallback = function(message: TextChatMessage, target: TextSource): boolean
		local sender: TextSource? = message.TextSource
		if not sender then
			return false
		end
		return isMember(key, sender.UserId) and isMember(key, target.UserId)
	end
	channel.Parent = textFolder
	textChannels[key] = channel
	return channel
end

local function syncText(key: string, ids: { number }?)
	local channel = if ids then ensureTextChannel(key) else textChannels[key]
	if not channel then
		return
	end
	local present: { [number]: TextSource } = {}
	for _, child in channel:GetChildren() do
		if child:IsA("TextSource") then
			if ids and table.find(ids, child.UserId) then
				present[child.UserId] = child
			else
				child:Destroy() -- left the channel: can't read or post any more
			end
		end
	end
	if not ids then
		channel:Destroy()
		textChannels[key] = nil
		return
	end
	for _, userId in ids do
		if not present[userId] then
			local ok, result = pcall(function()
				return channel:AddUserAsync(userId)
			end)
			if not ok then
				warn(`[CommsService] AddUserAsync failed for {userId}: {result}`)
			end
		end
	end
end

local function outputFor(listener: Player): AudioDeviceOutput
	local existing = outputs[listener.UserId]
	if existing and existing.Parent then
		return existing
	end
	if not voiceFolder then
		local folder = Instance.new("Folder")
		folder.Name = "ArcaneVoice"
		folder.Parent = SoundService
		voiceFolder = folder
	end
	local output = Instance.new("AudioDeviceOutput")
	output.Name = `Listener{listener.UserId}`
	output.Player = listener -- only this player hears what is wired here
	output.Parent = voiceFolder
	outputs[listener.UserId] = output
	return output
end

local function syncVoice(list: { CommsRules.Member })
	-- a listener who turned a channel's voice off hears nobody on it
	local filtered: CommsRules.Channels = {}
	for key, ids in channels do
		local kind = if key == "watch" then "watch" else "squad"
		local keep = {}
		for _, userId in ids do
			if not (optOut[userId] and optOut[userId][kind]) then
				table.insert(keep, userId)
			end
		end
		filtered[key] = keep
	end
	local desired = if voiceEnabled() then CommsRules.voiceLinks(filtered, list, mutes) else {}
	local added, removed = CommsRules.diff(links, desired)
	for _, link in removed do
		local wire = links[link]
		links[link] = nil
		if wire then
			wire:Destroy()
		end
	end
	for _, link in added do
		local speakerId, listenerId = CommsRules.parseLink(link)
		local speaker = speakerId and Players:GetPlayerByUserId(speakerId)
		local listener = listenerId and Players:GetPlayerByUserId(listenerId)
		local input = speaker and audioInput(speaker)
		if input and listener then
			local wire = Instance.new("Wire")
			wire.Name = link
			wire.SourceInstance = input
			wire.TargetInstance = outputFor(listener)
			wire.Parent = outputFor(listener)
			links[link] = wire
		end
	end
	-- drop outputs nobody is wired to any more
	for userId, output in outputs do
		if #output:GetConnectedWires("Input") == 0 then
			output:Destroy()
			outputs[userId] = nil
		end
	end
end

local function publish(list: { CommsRules.Member })
	for _, member in list do
		local player = Players:GetPlayerByUserId(member.userId)
		if player then
			local key = CommsRules.peersOf(channels, member.userId)
			player:SetAttribute("CommsChannel", key and channelName(key) or nil)
			player:SetAttribute("CommsWatch", if key == "watch" then true else nil)
			player:SetAttribute("CommsVoice", if key and member.voice then true else nil)
		end
	end
end

-- Recompute everything; serialized (AddUserAsync yields) and coalesced.
local dirty = false
local running = false
local function reconcile()
	dirty = true
	if running then
		return
	end
	running = true
	task.spawn(function()
		while dirty do
			dirty = false
			if not textEnabled() then
				break
			end
			-- one failing pass (a service error, a player leaving mid-yield) must
			-- not leave `running` stuck: comms would never update again (D6)
			local ok, err = pcall(function()
				local list = roster()
				local desired = CommsRules.channels(list)
				local previous = channels
				channels = desired
				for key in previous do
					if not desired[key] then
						syncText(key, nil)
					end
				end
				for key, ids in desired do
					syncText(key, ids)
				end
				syncVoice(list)
				publish(list)
			end)
			if not ok then
				warn(`[CommsService] reconcile failed: {err}`)
			end
		end
		running = false
	end)
end
CommsService.Reconcile = reconcile

local function onQuickMessage(player: Player, key: unknown)
	if typeof(key) ~= "string" or #(key :: string) > 32 then
		return
	end
	if not canQuick(player) or not textEnabled() then
		return
	end
	local channelKey, members = CommsService:GetChannel(player)
	local message = CommsRules.quickMessage(key, channelKey)
	if not message or not channelKey then
		return
	end
	-- 0.48 WP10 PX07-32: preset words only between players Roblox lets chat
	-- (SocialSafetyService:CanUsePresetWords; always true while Social048 is off)
	local safety = SocialSafetyService
	if safety and not safety:CanUsePresetWords(player) then
		return
	end
	for _, member in members do
		if not safety or safety:CanUsePresetWords(member) then
			CommsMessage:FireClient(member, player, message.key, channelName(channelKey))
		end
	end
end

-- (settings: { squadVoice: boolean?, watchVoice: boolean?, blocked: { number }?, mute: number?, unmute: number? })
local function onSettings(player: Player, settings: unknown)
	-- 0.46: the block list is kept even with text comms off (privacy checks use it)
	if typeof(settings) ~= "table" or not canSettings(player) then
		return
	end
	local s = settings :: { [string]: any }
	local me = player.UserId
	optOut[me] = optOut[me] or {}
	if typeof(s.squadVoice) == "boolean" then
		optOut[me].squad = not s.squadVoice
	end
	if typeof(s.watchVoice) == "boolean" then
		optOut[me].watch = not s.watchVoice
	end
	local mine: { [number]: boolean } = mutes[me] or {}
	local count = 0
	for _ in mine do
		count += 1
	end
	local function add(userId: any)
		if typeof(userId) == "number" and userId == userId and userId % 1 == 0 and userId > 0 and userId ~= me then
			if not mine[userId] and count < Comms.MaxMutes then
				mine[userId] = true
				count += 1
			end
		end
	end
	if typeof(s.blocked) == "table" then
		for index, userId in s.blocked do
			if typeof(index) ~= "number" or index > Comms.MaxMutes then
				break
			end
			add(userId)
		end
	end
	add(s.mute)
	if typeof(s.unmute) == "number" then
		mine[s.unmute] = nil
	end
	mutes[me] = mine
	if textEnabled() then
		reconcile()
	end
end

-- 0.46 QOL.59: has either player blocked or muted the other? (Roblox blocks
-- arrive from the client's own block list; a block works both ways.)
function CommsService:Blocks(aUserId: number, bUserId: number): boolean
	local a, b = mutes[aUserId], mutes[bUserId]
	return (a ~= nil and a[bUserId] == true) or (b ~= nil and b[aUserId] == true)
end

function CommsService:Init(registry)
	SquadService = registry.SquadService
	RaidService = registry.RaidService
	StateService = registry.StateService
	SocialSafetyService = registry.SocialSafetyService
end

function CommsService:Start()
	Net.get("RequestQuickMessage").OnServerEvent:Connect(onQuickMessage)
	Net.get("RequestCommsSettings").OnServerEvent:Connect(onSettings)
	if not textEnabled() then
		return -- inert: nothing is created, no channel exists
	end
	local function watch(player: Player)
		for _, attribute in { "RunState", "SquadMembers", "VoiceEligible", "InRun" } do
			player:GetAttributeChangedSignal(attribute):Connect(reconcile)
		end
		player.ChildAdded:Connect(function(child)
			if child:IsA("AudioDeviceInput") then
				reconcile()
			end
		end)
		reconcile()
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		mutes[player.UserId] = nil
		optOut[player.UserId] = nil
		for _, muted in mutes do
			muted[player.UserId] = nil
		end
		task.defer(reconcile) -- after the player is gone from GetPlayers()
	end)
	RaidService:OnRunStarted(function()
		reconcile()
	end)
	RaidService:OnRunEnded(function()
		reconcile()
	end)
end

return CommsService
