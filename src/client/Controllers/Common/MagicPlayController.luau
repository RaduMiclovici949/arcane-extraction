--!strict
-- 0.48 WP10 PX03-093 / PX03-094 wizard emotes and harmless magic play
-- (Social048; docs/audits/0.48/SOCIAL.md). Display only: the server sends
-- MagicPlay facts only to viewers whose Emotes privacy allows the actor;
-- this draws a short cosmetic effect over the actor (and the target of a
-- targeted play). Never collides, never touches anyone. Muted players
-- (Util/SocialMute) are not drawn; FeedbackFx applies effect intensity and
-- reduced motion. Started from the Social window's Play tab.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Config = require(Shared.Config.Social048)
local ClientUtil = script.Parent.Parent.Parent.Util
local FeedbackFx = require(ClientUtil.FeedbackFx)
local SocialMute = require(ClientUtil.SocialMute)

local MagicPlayController = {}

-- the Config/Feedback motif each play draws (placeholder art; 0.5 polish)
local MOTIF: { [string]: string } = {
	Flourish = "Sparkle",
	Conjure = "Glow",
	Levitate = "Motes",
	Sparkles = "Sparkle",
	Bubbles = "Bubbles",
	Salute = "Stars",
}

local function rootOf(player: Player?): BasePart?
	local character = player and player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function onPlay(fact: any)
	if type(fact) ~= "table" or typeof(fact.userId) ~= "number" or typeof(fact.play) ~= "string" then
		return
	end
	local play = Config.PlayById[fact.play]
	local actor = Players:GetPlayerByUserId(fact.userId)
	if not play or not actor or SocialMute.is(actor.UserId) then
		return
	end
	local motif = MOTIF[play.id] or "Sparkle"
	local root = rootOf(actor)
	if root then
		FeedbackFx.motif(motif, root.Position + Vector3.new(0, 3.5, 0), play.color, 1, 4, Config.PlaySeconds)
		FeedbackFx.text(
			root.Position + Vector3.new(0, 4, 0),
			`{play.icon} {Text.get(`Social.Play.Name.{play.id}`)}`,
			play.color,
			Config.PlaySeconds,
			15
		)
	end
	local target = if typeof(fact.target) == "number" then Players:GetPlayerByUserId(fact.target) else nil
	local targetRoot = rootOf(target)
	if targetRoot then
		FeedbackFx.motif(motif, targetRoot.Position + Vector3.new(0, 3.5, 0), play.color, 1, 4, Config.PlaySeconds)
	end
end

function MagicPlayController:Init(_registry) end

function MagicPlayController:Start()
	if not FeatureFlags.isEnabled("Social048") then
		return
	end
	Net.get("MagicPlay").OnClientEvent:Connect(onPlay)
end

return MagicPlayController
