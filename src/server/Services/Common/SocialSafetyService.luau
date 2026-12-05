--!strict
-- 0.48 WP10 social safety (Social048; docs/audits/0.48/SOCIAL.md). Owns only
-- session state (nothing saved):
--   * PX07-35 invitation controls. Squad invites, duel challenges and trade
--     requests call :Ask(actor, target, kind) at the moment they would be sent
--     (after the target's own privacy and blocks, SocialService:Allows). A pair
--     that asks too often, or is declined, waits (Util SocialRules048
--     inviteCheck / inviteRecord); a player swamped by asks is "busy" for a
--     minute. :Declined(inviter, decliner, kind) counts a refusal.
--   * PX07-19 / PX07-35 Quiet session: RequestSocialSafety("Quiet", on) turns
--     Invites / Duels / Trades off for this session without touching the saved
--     Social.Privacy (SocialService:Allows asks :Quiet).
--   * PX07-31 / PX07-32 preset words only for players Roblox lets chat:
--     :CanUsePresetWords(player) = TextChatService:CanUserChatAsync (cached;
--     an error counts as "no", fail closed). Game-state cues (downed,
--     extracting, roles) never need chat (PX07-07).
-- With Social048 off every method answers as if this service did not exist.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Config = require(Shared.Config.Social048)
local SocialRules = require(Shared.Util.SocialRules048)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local SocialSafetyService = {}

-- injectable for tests: fn(userId) -> boolean (may yield)
SocialSafetyService.chatCheck = nil :: ((number) -> boolean)?
SocialSafetyService.now = os.clock

local Notify = Net.get("Notify")
local State = Net.get("SocialSafety")
local canRequest = RateLimit.new(0.5)

local invites = SocialRules.newInviteState()
local quiet: { [Player]: boolean } = {}
local chat: { [number]: boolean } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Social048")
end

local function chatAllowed(userId: number): boolean
	local cached = chat[userId]
	if cached ~= nil then
		return cached
	end
	local check = SocialSafetyService.chatCheck
	local ok, result = pcall(function()
		if check then
			return check(userId)
		end
		return game:GetService("TextChatService"):CanUserChatAsync(userId)
	end)
	local allowed = ok and result == true
	chat[userId] = allowed
	return allowed
end

function SocialSafetyService:CanUsePresetWords(player: Player): boolean
	if not enabled() then
		return true -- 0.47 behaviour: the SquadComms quick messages as they were
	end
	return chatAllowed(player.UserId)
end

function SocialSafetyService:IsQuiet(player: Player): boolean
	return enabled() and quiet[player] == true
end

-- SocialService:Allows asks this for the target of an ask.
function SocialSafetyService:Quiet(target: Player, key: string): boolean
	return enabled() and quiet[target] == true and Config.QuietKeys[key] == true
end

-- Called where an ask is about to be sent. False = refused (the actor is told why).
function SocialSafetyService:Ask(actor: Player, target: Player, kind: string): boolean
	if not enabled() or actor == target or not Config.InviteKinds[kind] then
		return true
	end
	local now = SocialSafetyService.now()
	local ok, reason = SocialRules.inviteCheck(invites, actor.UserId, target.UserId, kind, now, Config.Invites)
	if not ok then
		Notify:FireClient(
			actor,
			Text.format(`Social.Invite.{reason}`, { DisplayName = target.DisplayName }),
			"info",
			{ priority = "action", key = "social:invite" }
		)
		return false
	end
	SocialRules.inviteRecord(invites, actor.UserId, target.UserId, kind, now, Config.Invites)
	return true
end

function SocialSafetyService:Declined(inviter: Player, decliner: Player, kind: string)
	if not enabled() or inviter == decliner or not Config.InviteKinds[kind] then
		return
	end
	SocialRules.inviteRecord(
		invites,
		inviter.UserId,
		decliner.UserId,
		kind,
		SocialSafetyService.now(),
		Config.Invites,
		true
	)
end

local function send(player: Player)
	State:FireClient(player, {
		quiet = quiet[player] == true,
		presetWords = chatAllowed(player.UserId),
	})
end

local function onRequest(player: Player, action: unknown, on: unknown)
	if action ~= "View" and action ~= "Quiet" then
		return
	end
	if action == "Quiet" and typeof(on) ~= "boolean" then
		return
	end
	if not canRequest(player) or not enabled() then
		return
	end
	if action == "Quiet" then
		if on then
			quiet[player] = true
		else
			quiet[player] = nil
		end
		Notify:FireClient(
			player,
			Text.get(if on then "Social.Quiet.On" else "Social.Quiet.Off"),
			"info",
			{ priority = "action", key = "social:quiet" }
		)
	end
	send(player)
end

function SocialSafetyService:Init(_registry) end

function SocialSafetyService:Start()
	Net.get("RequestSocialSafety").OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player)
		quiet[player] = nil
		chat[player.UserId] = nil
		SocialRules.inviteForget(invites, player.UserId)
	end)
end

return SocialSafetyService
