--!strict
-- Loot requests (0.46 FD42.54.a, FD42.53). A player asks their squad for a
-- kind of loot (Config/SquadPlay.LootRequest.Kinds: a category, never an item
-- id). Only eligible teammates receive it: squadmates in this server (the
-- run's squad on a map, the Tavern squad elsewhere), respecting blocks and
-- each recipient's "Invites" privacy (SocialService:Allows). Nothing is moved
-- or granted: it is a message; teammates hand items over by the normal means.
--   RequestLootRequest(kind) -> LootRequest(fromUserId, fromName, kind) to each
--     eligible teammate; the asker is told how many saw it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local SquadPlay = require(Shared.Config.SquadPlay)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local LootRequestService = {}

local SquadService: any
local SocialService: any
local Notify = Net.get("Notify")
local Shown = Net.get("LootRequest")
local canRequest = RateLimit.new(SquadPlay.LootRequest.CooldownSeconds)

-- Eligible recipients for `player` (exposed for tests through the service).
function LootRequestService:Recipients(player: Player): { Player }
	local mates = SquadService:GetSquadmatesHere(player)
	if #mates == 0 then
		for _, member in SquadService:GetMembers(player) or {} do
			if member ~= player and member.Parent == Players then
				table.insert(mates, member)
			end
		end
	end
	local out: { Player } = {}
	for _, mate in mates do
		if not SocialService or SocialService:Allows(player, mate, "Invites") then
			table.insert(out, mate)
		end
	end
	return out
end

-- Validation: types -> rate limit -> flag -> rules
local function onRequest(player: Player, kind: unknown)
	if typeof(kind) ~= "string" or SquadPlay.LootRequest.Kinds[kind :: string] == nil then
		return
	end
	if not canRequest(player) or not FeatureFlags.isEnabled("Social") then
		return
	end
	local recipients = LootRequestService:Recipients(player)
	if #recipients == 0 then
		Notify:FireClient(player, Text.get("LootRequest.NoTeammateHereCan"), "bad")
		return
	end
	for _, mate in recipients do
		Shown:FireClient(mate, player.UserId, player.DisplayName, kind)
	end
	Notify:FireClient(
		player,
		Text.format("LootRequest.AskedTeammateFor", {
			recipientsCount = #recipients,
			value = if #recipients == 1 then "" else "s",
			value2 = SquadPlay.LootRequest.Kinds[kind :: string],
		}),
		"info"
	)
end

function LootRequestService:Init(registry)
	SquadService = registry.SquadService
	SocialService = registry.SocialService
end

function LootRequestService:Start()
	Net.get("RequestLootRequest").OnServerEvent:Connect(onRequest)
end

return LootRequestService
