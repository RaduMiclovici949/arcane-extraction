--!strict
-- 0.48 WP10 PX07-34: players you muted this session (client only, never
-- sent anywhere except the existing voice-channel mute). Muting hides their
-- squad cues, magic play and wizard emotes from your screen. Blocking is
-- Roblox's own (StarterGui PromptBlockPlayer) and works everywhere.

local SocialMute = {}

local muted: { [number]: boolean } = {}

function SocialMute.set(userId: number, on: boolean)
	if on then
		muted[userId] = true
	else
		muted[userId] = nil
	end
end

function SocialMute.is(userId: number): boolean
	return muted[userId] == true
end

return SocialMute
