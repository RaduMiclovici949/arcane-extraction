--!strict
-- Native Roblox voice only (0.3 completion, WP7). No custom voice, no
-- recording, no bypass of Roblox eligibility. Inert while the Voice flag is
-- off. Proximity voice itself is Roblox's (enable it in Game Settings);
-- this service only reads each player's eligibility through
-- VoiceChatService and replicates the "VoiceEligible" attribute, so the UI
-- can show voice-only hints, and everything stays playable without voice
-- (pings, emotes, chat). Mute / block / report are Roblox's own controls.

local Players = game:GetService("Players")
local VoiceChatService = game:GetService("VoiceChatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)

local VoiceService = {}

local function check(player: Player)
	if not FeatureFlags.isEnabled("Voice") then
		return
	end
	task.spawn(function()
		local ok, eligible = pcall(function()
			return VoiceChatService:IsVoiceEnabledForUserIdAsync(player.UserId)
		end)
		if player.Parent == Players then
			player:SetAttribute("VoiceEligible", ok and eligible == true)
		end
	end)
end

function VoiceService:Start()
	Players.PlayerAdded:Connect(check)
	for _, player in Players:GetPlayers() do
		check(player)
	end
end

return VoiceService
