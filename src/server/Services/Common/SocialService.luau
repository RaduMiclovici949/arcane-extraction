--!strict
-- Social basics (0.3 completion, WP7). Inert while the Social flag is off.
--   RequestPing(position, kind?): a ping shown to your squad only (never to
--     strangers; the server checks range, so it can't reveal anything you
--     couldn't see). kind = Config/Comms.PingKinds (default Location).
--     With SquadComms on, CommsService decides the recipients (squad, or the
--     Watch Radio for officers). -> SquadPing(fromPlayer, position, kind)
--   RequestEmote(emoteId): plays a known emote (attribute "Emote" for 3 s).
--   RequestInspect(userId): limited public card of a player in this server:
--     lineage, Path, level, gear score. Never inventory, gold or position.
--     -> InspectCard(card)
--   RequestSetPrivacy(key, value) (0.46 FD42.55): who may send you squad
--     invites, trade requests, duel challenges, inspect you or see your
--     emotes: "Everyone" | "Friends" | "Nobody" (saved: Social.Privacy).
--     SocialService:Allows(actor, target, key) is the one check every
--     feature uses; Roblox blocks (sent to CommsService) refuse both ways.
--   Recent players (0.46 QOL.50): squad mates you ran with, traded or
--     duelled with (Social.Recent, last 20) -> RecentPlayers(list).
-- Voice: Roblox's own proximity voice only (game settings + per-user
-- eligibility by Roblox); no custom voice is built (founder/platform gate).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local CommsRules = require(Util.CommsRules)
local TradeRules = require(Util.TradeRules)
local Friends = require(Util.Friends)

local SocialService = {}

local SquadService: any
local InventoryService: any
local DataService: any
local CommsService: any
local RaidService: any
local SocialSafetyService: any -- 0.48 WP10 Quiet session (inert while Social048 is off)
local SquadPing = Net.get("SquadPing")
local InspectCard = Net.get("InspectCard")

SocialService.PingRange = 300
SocialService.Emotes = table.freeze({ Wave = true, Cheer = true, Bow = true, Point = true })

local canPing = RateLimit.new(1)
local canEmote = RateLimit.new(2)
local canInspect = RateLimit.new(1)
local canPrivacy = RateLimit.new(0.3)
local RECENT_LIMIT = 20

local function enabled(): boolean
	return FeatureFlags.isEnabled("Social")
end

local function finiteVector(v: Vector3): boolean
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e6
end

-- Who sees this player's pings. 0.45 fix (D1): in a map, squads come from
-- the saved Run.SquadId (GetSquadmatesHere); GetMembers is the Tavern squad
-- and was always empty in maps.
function SocialService.pingRecipients(player: Player): { Player }
	if FeatureFlags.isEnabled("SquadComms") and CommsService then
		local _, members = CommsService:GetChannel(player)
		return members
	end
	if PlaceInfo.kind() == "Map" then
		return SquadService:GetSquadmatesHere(player)
	end
	return SquadService:GetMembers(player) or {}
end

local function onPing(player: Player, position: unknown, kind: unknown)
	if typeof(position) ~= "Vector3" or not finiteVector(position :: Vector3) then
		return
	end
	if not canPing(player) or not enabled() then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or ((position :: Vector3) - root.Position).Magnitude > SocialService.PingRange then
		return
	end
	local pingKind = CommsRules.pingKind(kind)
	for _, member in SocialService.pingRecipients(player) do
		if member ~= player then
			SquadPing:FireClient(member, player, position, pingKind)
		end
	end
end

local function onEmote(player: Player, emoteId: unknown)
	if typeof(emoteId) ~= "string" or not SocialService.Emotes[emoteId] or not canEmote(player) or not enabled() then
		return
	end
	player:SetAttribute("Emote", emoteId)
	-- FD42.55.d: each viewer's Emotes setting (and blocks) decides whose emotes they see
	local shown = Net.get("EmoteShown")
	for _, viewer in Players:GetPlayers() do
		if viewer == player or SocialService:Allows(player, viewer, "Emotes") then
			shown:FireClient(viewer, player.UserId, emoteId)
		end
	end
	task.delay(3, function()
		if player:GetAttribute("Emote") == emoteId then
			player:SetAttribute("Emote", nil)
		end
	end)
end

-- Earned achievement ids for the inspect card (public facts only): the same
-- rule as AchievementService.badges (Util/AchievementBadges; 0.47 G seams:
-- it includes the earned collection completion achievements, OB-G-27).
local AchievementBadges = require(script.Parent.Parent.Parent.Util.AchievementBadges).list

-- The public card (exposed for tests).
function SocialService.card(target: Player, data: any, gearScore: number): { [string]: any }
	local identity = data and data.Identity
	return {
		userId = target.UserId,
		name = target.DisplayName,
		level = data and data.Level or 1,
		lineage = identity and identity.Lineage ~= "" and identity.Lineage or nil,
		path = identity and identity.Path ~= "" and identity.Path or nil,
		gearScore = gearScore,
		-- M9.9: one visible title plus achievement badges
		title = data and data.Cosmetics and data.Cosmetics.Title ~= "" and data.Cosmetics.Title or nil,
		badges = AchievementBadges(data),
	}
end

-- 0.48 WP10 PX03-099: display names of the equipped wand, robe, trinket and
-- bag (what others can already see on the character); spells stay private.
local Items = require(Shared.Config.Items)
function SocialService.gearNames(equipped: any): { string }
	local out: { string } = {}
	if type(equipped) ~= "table" then
		return out
	end
	for _, kind in { "Wand", "Armor", "Trinket", "Bag" } do
		local item = equipped[kind]
		local template: any = if type(item) == "table" then Items[item.id] else nil
		if template and type(template.displayName) == "string" then
			table.insert(out, template.displayName)
		end
	end
	return out
end

-- 0.46: may `actor` do `key` ("Invites" | "Trades" | "Duels" | "Inspect" |
-- "Emotes") to `target`? Blocks (either way) refuse; then target's setting.
-- May yield (Roblox friendship check) when the setting is "Friends".
function SocialService:Allows(actor: Player, target: Player, key: string): boolean
	if actor == target then
		return true
	end
	if CommsService and CommsService:Blocks(actor.UserId, target.UserId) then
		return false
	end
	-- 0.48 WP10 PX07-35: the target's Quiet session turns asks off for now
	if SocialSafetyService and SocialSafetyService:Quiet(target, key) then
		return false
	end
	local data = DataService:GetData(target)
	local privacy = data and data.Social and data.Social.Privacy
	local setting = privacy and privacy[key] or "Everyone"
	if setting == "Everyone" then
		return true
	elseif setting == "Nobody" then
		return false
	end
	return TradeRules.allows(setting, Friends.are(target, actor.UserId))
end

local function sendRecent(player: Player)
	local data = DataService:GetData(player)
	local recent = data and data.Social and data.Social.Recent
	if not recent then
		return
	end
	local list = {}
	for userId, entry in recent do
		local id = tonumber(userId)
		if id then
			table.insert(list, {
				userId = id,
				name = entry.Name,
				at = entry.At,
				how = entry.How,
				here = Players:GetPlayerByUserId(id) ~= nil,
			})
		end
	end
	table.sort(list, function(a, b)
		return a.at > b.at
	end)
	Net.get("RecentPlayers"):FireClient(player, list)
end

-- Records that two players met (ran together, traded, duelled). Keeps the
-- newest RECENT_LIMIT per player.
function SocialService:RecordMet(a: Player, b: Player, how: string)
	if a == b then
		return
	end
	for _, pair in { { a, b }, { b, a } } do
		local data = DataService:GetData(pair[1])
		local recent = data and data.Social and data.Social.Recent
		if recent then
			recent[tostring(pair[2].UserId)] = { Name = pair[2].DisplayName, At = os.time(), How = how }
			local count, oldestKey, oldestAt = 0, nil, math.huge
			for key, entry in recent do
				count += 1
				if entry.At < oldestAt then
					oldestKey, oldestAt = key, entry.At
				end
			end
			if count > RECENT_LIMIT and oldestKey then
				recent[oldestKey] = nil
			end
		end
	end
end

local function onSetPrivacy(player: Player, key: unknown, value: unknown)
	if typeof(key) ~= "string" or typeof(value) ~= "string" then
		return
	end
	if not TradeRules.PrivacyKeys[key :: string] or not TradeRules.Privacy[value :: string] then
		return
	end
	if not canPrivacy(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Social or not data.Social.Privacy then
		return
	end
	data.Social.Privacy[key :: string] = value
	player:SetAttribute(`Privacy{key}`, value)
end

local function onInspect(player: Player, userId: unknown)
	if typeof(userId) ~= "number" or userId ~= userId or not canInspect(player) or not enabled() then
		return
	end
	local target = Players:GetPlayerByUserId(userId :: number)
	if not target then
		return
	end
	if not SocialService:Allows(player, target, "Inspect") then
		Net.get("Notify"):FireClient(player, `{target.DisplayName} keeps their card private.`, "info")
		return
	end
	local card = SocialService.card(target, DataService:GetData(target), InventoryService:GetGearScore(target))
	if FeatureFlags.isEnabled("Social048") then
		-- 0.48 WP10 PX03-099: names of what the player visibly wears (public)
		card.gear = SocialService.gearNames(InventoryService:GetEquipped(target))
	end
	InspectCard:FireClient(player, card)
end

function SocialService:Init(registry)
	SquadService = registry.SquadService
	InventoryService = registry.InventoryService
	DataService = registry.DataService
	CommsService = registry.CommsService
	RaidService = registry.RaidService
	SocialSafetyService = registry.SocialSafetyService
end

function SocialService:Start()
	Net.get("RequestPing").OnServerEvent:Connect(onPing)
	Net.get("RequestEmote").OnServerEvent:Connect(onEmote)
	Net.get("RequestInspect").OnServerEvent:Connect(onInspect)
	Net.get("RequestSetPrivacy").OnServerEvent:Connect(onSetPrivacy)
	Net.get("RequestRecentPlayers").OnServerEvent:Connect(function(player: Player)
		if canPrivacy(player) then
			sendRecent(player)
		end
	end)
	-- squad mates who start an expedition together become recent players
	RaidService:OnRunStarted(function(player: Player)
		for _, mate in SquadService:GetSquadmatesHere(player) do
			SocialService:RecordMet(player, mate, "Squad")
		end
	end)
	DataService:OnLoaded(function(player: Player, data: any)
		for key, value in data.Social and data.Social.Privacy or {} do
			player:SetAttribute(`Privacy{key}`, value)
		end
	end)
end

return SocialService
