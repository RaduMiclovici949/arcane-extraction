--!strict
-- Owns squads (DESIGN §3 squad rule).
--
-- In the Tavern: invite / accept / leave, up to Squads.MaxSize. The first
-- member is the leader; only the leader can take the squad into a map
-- (QueueService). Squads here live in memory for this server.
--
-- In a map: membership comes from each member's saved Run.SquadId (set when
-- the squad's runs start), so it survives the teleport without trusting any
-- client data. GetSquadmatesHere() returns members in this server.
--
-- Replicates Player attributes (Tavern): "SquadLeader" (userId) and
-- "SquadMembers" ("userId:name,userId:name").

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Squads = require(Shared.Config.Squads)
local Text = require(Shared.Util.Text)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

type Squad = { id: string, members: { Player } } -- members[1] is the leader

local SquadService = {}

local RaidService
local SocialService: any
local SocialSafetyService: any -- 0.48 WP10 invite limits (inert while Social048 is off)
local squads: { [string]: Squad } = {}
local squadOf: { [Player]: Squad } = {}
local fillPool: { Player } = {} -- 0.3 auto-fill (see SetAutoFill)
local invites: { [Player]: { [number]: number } } = {} -- target -> fromUserId -> expires (os.clock)

local SquadInvite = Net.get("SquadInvite")
local Notify = Net.get("Notify")
local canInvite = RateLimit.new(1)
local canRespond = RateLimit.new(0.3)

local function replicate(squad: Squad?, players: { Player })
	for _, player in players do
		if squad and squadOf[player] == squad then
			local parts = {}
			for _, member in squad.members do
				table.insert(parts, `{member.UserId}:{member.DisplayName}`)
			end
			player:SetAttribute("SquadLeader", squad.members[1].UserId)
			player:SetAttribute("SquadMembers", table.concat(parts, ","))
		else
			player:SetAttribute("SquadLeader", nil)
			player:SetAttribute("SquadMembers", nil)
		end
	end
end

local function removeMember(player: Player)
	local pooled = table.find(fillPool, player)
	if pooled then
		table.remove(fillPool, pooled)
	end
	local squad = squadOf[player]
	if not squad then
		return
	end
	squadOf[player] = nil
	local index = table.find(squad.members, player)
	if index then
		table.remove(squad.members, index)
	end
	if #squad.members <= 1 then
		-- A squad of one is no squad
		for _, member in squad.members do
			squadOf[member] = nil
		end
		squads[squad.id] = nil
		replicate(nil, squad.members)
	else
		replicate(squad, squad.members)
	end
	replicate(nil, { player })
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

-- Tavern: this player's squad members (leader first), or nil if solo.
function SquadService:GetMembers(player: Player): { Player }?
	local squad = squadOf[player]
	return if squad then table.clone(squad.members) else nil
end

function SquadService:GetSquadId(player: Player): string?
	local squad = squadOf[player]
	return squad and squad.id
end

function SquadService:IsLeader(player: Player): boolean
	local squad = squadOf[player]
	return squad == nil or squad.members[1] == player
end

-- Map: other players in this server whose run belongs to the same squad.
function SquadService:GetSquadmatesHere(player: Player): { Player }
	local run = RaidService:GetRun(player)
	local squadId = run and run.SquadId
	local result: { Player } = {}
	if not squadId then
		return result
	end
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local otherRun = RaidService:GetRun(other)
			if otherRun and otherRun.SquadId == squadId then
				table.insert(result, other)
			end
		end
	end
	return result
end

---------------------------------------------------------------------------
-- Requests (Tavern only)
---------------------------------------------------------------------------

local function inTavern(player: Player): boolean
	return PlaceInfo.kind() == "Tavern" and not RaidService:IsInRun(player)
end

local function onInvite(player: Player, targetUserId: unknown)
	if typeof(targetUserId) ~= "number" or targetUserId ~= targetUserId or targetUserId % 1 ~= 0 then
		return
	end
	if not canInvite(player) or not inTavern(player) then
		return
	end
	local target = Players:GetPlayerByUserId(targetUserId :: number)
	if not target or target == player then
		return
	end
	local squad = squadOf[player]
	if squad and squad.members[1] ~= player then
		Notify:FireClient(player, Text.get("Squad.OnlyTheSquadLeader"), "bad")
		return
	end
	if squad and #squad.members >= Squads.MaxSize then
		Notify:FireClient(player, Text.format("Squad.SquadsAreLimitedTo", { MaxSize = Squads.MaxSize }), "bad")
		return
	end
	if squadOf[target] then
		Notify:FireClient(player, Text.format("Squad.IsAlreadyInA", { DisplayName = target.DisplayName }), "bad")
		return
	end
	-- 0.46 FD42.55.a / QOL.59: the target's invite privacy and blocks
	if SocialService and not SocialService:Allows(player, target, "Invites") then
		Notify:FireClient(
			player,
			Text.format("Squad.IsntTakingSquadInvites", { DisplayName = target.DisplayName }),
			"bad"
		)
		return
	end
	-- 0.48 WP10 PX07-35: repeated or declined invites wait (Social048)
	if SocialSafetyService and not SocialSafetyService:Ask(player, target, "Squad") then
		return
	end
	invites[target] = invites[target] or {}
	invites[target][player.UserId] = os.clock() + Squads.InviteSeconds
	SquadInvite:FireClient(target, player.UserId, player.DisplayName)
	Notify:FireClient(player, Text.format("Squad.Invited", { DisplayName = target.DisplayName }), "info")
end

local function onRespond(player: Player, fromUserId: unknown, accept: unknown)
	if typeof(fromUserId) ~= "number" or typeof(accept) ~= "boolean" then
		return
	end
	if not canRespond(player) or not inTavern(player) then
		return
	end
	local pending = invites[player]
	local expires = pending and pending[fromUserId :: number]
	if not pending or not expires then
		return
	end
	pending[fromUserId :: number] = nil
	local inviter = Players:GetPlayerByUserId(fromUserId :: number)
	if not accept or not inviter or os.clock() > expires then
		if inviter and accept == false then
			if SocialSafetyService then
				SocialSafetyService:Declined(inviter, player, "Squad")
			end
			Notify:FireClient(
				inviter,
				Text.format("Squad.DeclinedYourInvite", { DisplayName = player.DisplayName }),
				"info"
			)
		end
		return
	end
	if squadOf[player] or not inTavern(inviter) then
		return
	end
	local squad = squadOf[inviter]
	if squad and squad.members[1] ~= inviter then
		-- The inviter joined someone else's squad since inviting: the invite is void
		Notify:FireClient(player, Text.get("Squad.ThatInviteIsNo"), "bad")
		return
	end
	if not squad then
		local new: Squad = { id = HttpService:GenerateGUID(false), members = { inviter } }
		squads[new.id] = new
		squadOf[inviter] = new
		squad = new
	end
	assert(squad, "squad exists here")
	if #squad.members >= Squads.MaxSize then
		Notify:FireClient(player, Text.get("Squad.ThatSquadIsFull"), "bad")
		return
	end
	table.insert(squad.members, player)
	squadOf[player] = squad
	replicate(squad, squad.members)
	for _, member in squad.members do
		Notify:FireClient(member, Text.format("Squad.JoinedTheSquad", { DisplayName = player.DisplayName }), "good")
	end
end

local function onLeave(player: Player)
	if squadOf[player] and canRespond(player) then
		removeMember(player)
		Notify:FireClient(player, Text.get("Squad.YouLeftTheSquad"), "info")
	end
end

-- 0.3 completion: opt-in squad fill (AutoFill flag). Players who opt in
-- while solo in the Tavern are grouped into squads of up to MaxSize, first
-- come first served; opting out or joining a squad removes you from the pool.
function SquadService:SetAutoFill(player: Player, on: boolean)
	local index = table.find(fillPool, player)
	if index then
		table.remove(fillPool, index)
	end
	player:SetAttribute("AutoFill", on or nil)
	if not on or squadOf[player] then
		return
	end
	table.insert(fillPool, player)
	while #fillPool >= 2 do
		local group = {}
		for _ = 1, math.min(Squads.MaxSize, #fillPool) do
			table.insert(group, table.remove(fillPool, 1) :: Player)
		end
		local squad: Squad = { id = HttpService:GenerateGUID(false), members = group }
		squads[squad.id] = squad
		for _, member in group do
			squadOf[member] = squad
			member:SetAttribute("AutoFill", nil)
			Notify:FireClient(member, Text.get("Squad.SquadFoundYourLeader"), "good")
		end
		replicate(squad, group)
	end
end

-- 0.48 WP10 (read only): players waiting in this server's squad-fill pool.
function SquadService:FillPoolSize(): number
	return #fillPool
end

function SquadService:Init(registry)
	RaidService = registry.RaidService
	SocialService = registry.SocialService
	SocialSafetyService = registry.SocialSafetyService
end

local function onAutoFill(player: Player, on: unknown)
	if typeof(on) ~= "boolean" or not canRespond(player) or not inTavern(player) then
		return
	end
	if not FeatureFlags.isEnabled("AutoFill") then
		return
	end
	SquadService:SetAutoFill(player, on :: boolean)
end

function SquadService:Start()
	Net.get("RequestAutoFill").OnServerEvent:Connect(onAutoFill)
	Net.get("RequestSquadInvite").OnServerEvent:Connect(onInvite)
	Net.get("RequestSquadRespond").OnServerEvent:Connect(onRespond)
	Net.get("RequestSquadLeave").OnServerEvent:Connect(onLeave)
	Players.PlayerRemoving:Connect(function(player)
		removeMember(player)
		invites[player] = nil
	end)
end

return SquadService
