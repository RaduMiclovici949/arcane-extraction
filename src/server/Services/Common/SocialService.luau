--!strict
-- Social basics (0.3 completion, WP7). Inert while the Social flag is off.
--   RequestPing(position): a map ping shown to your squad only (never to
--     strangers; the server checks range, so it can't reveal anything you
--     couldn't see). -> SquadPing(fromPlayer, position)
--   RequestEmote(emoteId): plays a known emote (attribute "Emote" for 3 s).
--   RequestInspect(userId): limited public card of a player in this server:
--     lineage, Path, level, gear score. Never inventory, gold or position.
--     -> InspectCard(card)
-- Voice: Roblox's own proximity voice only (game settings + per-user
-- eligibility by Roblox); no custom voice is built (founder/platform gate).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)

local SocialService = {}

local SquadService: any
local InventoryService: any
local DataService: any
local SquadPing = Net.get("SquadPing")
local InspectCard = Net.get("InspectCard")

SocialService.PingRange = 300
SocialService.Emotes = table.freeze({ Wave = true, Cheer = true, Bow = true, Point = true })

local canPing = RateLimit.new(1)
local canEmote = RateLimit.new(2)
local canInspect = RateLimit.new(1)

local function enabled(): boolean
	return FeatureFlags.isEnabled("Social")
end

local function finiteVector(v: Vector3): boolean
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e6
end

local function onPing(player: Player, position: unknown)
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
	for _, member in SquadService:GetMembers(player) or {} do
		if member ~= player then
			SquadPing:FireClient(member, player, position)
		end
	end
end

local function onEmote(player: Player, emoteId: unknown)
	if typeof(emoteId) ~= "string" or not SocialService.Emotes[emoteId] or not canEmote(player) or not enabled() then
		return
	end
	player:SetAttribute("Emote", emoteId)
	task.delay(3, function()
		if player:GetAttribute("Emote") == emoteId then
			player:SetAttribute("Emote", nil)
		end
	end)
end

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
	}
end

local function onInspect(player: Player, userId: unknown)
	if typeof(userId) ~= "number" or userId ~= userId or not canInspect(player) or not enabled() then
		return
	end
	local target = Players:GetPlayerByUserId(userId :: number)
	if not target then
		return
	end
	InspectCard:FireClient(
		player,
		SocialService.card(target, DataService:GetData(target), InventoryService:GetGearScore(target))
	)
end

function SocialService:Init(registry)
	SquadService = registry.SquadService
	InventoryService = registry.InventoryService
	DataService = registry.DataService
end

function SocialService:Start()
	Net.get("RequestPing").OnServerEvent:Connect(onPing)
	Net.get("RequestEmote").OnServerEvent:Connect(onEmote)
	Net.get("RequestInspect").OnServerEvent:Connect(onInspect)
end

return SocialService
