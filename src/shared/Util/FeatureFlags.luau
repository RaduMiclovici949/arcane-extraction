--!strict
-- Reads Config/Features (Update 0.3 WP1). Same answer on server and client.
--
--   FeatureFlags.isEnabled("RetireFishing") -> boolean
--
-- An unknown name errors (fail closed: a typo must not read as "off" for a
-- guard or "on" for a feature). In Studio, a boolean Workspace attribute
-- "Feature_<Name>" overrides the default so playtests can try either side.
-- Client code should gate on the server's facts (attributes, snapshots) rather
-- than read a flag at startup: in Studio the client can start before the
-- override attribute is readable, so its answer may differ from the server's.

local RunService = game:GetService("RunService")

local Features = require(script.Parent.Parent.Config.Features)

local FeatureFlags = {}

-- Tests (Lune) can force values without touching config.
local overrides: { [string]: boolean? } = {}

function FeatureFlags.isEnabled(name: string): boolean
	local flag = Features.Flags[name]
	if not flag then
		error(`Unknown feature flag "{name}" (Config/Features)`, 2)
	end
	local forced = overrides[name]
	if forced ~= nil then
		return forced
	end
	if RunService:IsStudio() then
		local attribute = workspace:GetAttribute(`Feature_{name}`)
		if typeof(attribute) == "boolean" then
			return attribute
		end
		-- 0.46: a whole named configuration (Config/Features.Profiles)
		local profileName = workspace:GetAttribute("FeatureProfile")
		local profile = if typeof(profileName) == "string" then Features.Profiles[profileName] else nil
		if profile and profile[name] ~= nil then
			return profile[name]
		end
	end
	return flag.default
end

-- Tests only. nil clears the override.
function FeatureFlags._set(name: string, value: boolean?)
	assert(Features.Flags[name], `Unknown feature flag "{name}"`)
	overrides[name] = value
end

-- A config entry (quest, building...) with `retiredBy = "<Flag>"` is retired
-- while that flag is on: not offered or buildable, but kept in saves.
function FeatureFlags.retired(def: { retiredBy: string? }): boolean
	return def.retiredBy ~= nil and FeatureFlags.isEnabled(def.retiredBy)
end

function FeatureFlags.version(): number
	return Features.Version
end

return FeatureFlags
