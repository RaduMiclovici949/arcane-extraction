--!strict
-- 0.48 WP07 action-specific error messages (PX05-56). An existing refusal
-- notice plus its next legitimate action (Config/Recovery048.NextAction ->
-- Strings048/Recovery "Recovery.Next.*"), only while Recovery048 is on.
-- With the flag off both functions return exactly the existing text.
--
--   Refusal.text(key, args?)      Text.format(key, args) [+ " " + next action]
--   Refusal.append(text, nextKey) text [+ " " + Text.get(nextKey)]

local Shared = script.Parent.Parent
local Config = require(Shared.Config.Recovery048)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)

local Refusal = {}

local function on(): boolean
	return FeatureFlags.isEnabled("Recovery048")
end

function Refusal.append(text: string, nextKey: string?): string
	if nextKey == nil or not on() then
		return text
	end
	return `{text} {Text.get(nextKey)}`
end

function Refusal.text(key: string, args: { [string]: any }?): string
	local base = if args then Text.format(key, args) else Text.get(key)
	return Refusal.append(base, Config.NextAction[key])
end

return table.freeze(Refusal)
