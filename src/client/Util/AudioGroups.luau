--!strict
-- 0.48 WP09 separate volume controls (PX06-49, flag Access048). Four client
-- SoundGroups under SoundService.AccessAudio (Music, Ambience, Combat, UI,
-- Config/Access.AudioGroups); AccessController sets their volumes from the
-- `Volume_<group>` settings. A sound joins a group with assign(sound, group)
-- (or assignSlot(sound, feedbackSlot) for a Config/Feedback.Sounds slot).
-- Flag off: assign does nothing and every sound plays as before.

local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Access = require(Shared.Config.Access)
local AccessRules = require(Shared.Util.AccessRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)

local AudioGroups = {}

local groups: { [string]: SoundGroup } = {}

local function folder(): Folder
	local existing = SoundService:FindFirstChild("AccessAudio")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local new = Instance.new("Folder")
	new.Name = "AccessAudio"
	new.Parent = SoundService
	return new
end

-- The SoundGroup for `name` (created on first use), or nil when off / unknown.
function AudioGroups.group(name: string): SoundGroup?
	if not FeatureFlags.isEnabled("Access048") or table.find(Access.AudioGroups, name) == nil then
		return nil
	end
	local group = groups[name]
	if group and group.Parent then
		return group
	end
	local new = Instance.new("SoundGroup")
	new.Name = name
	new.Volume = 1
	new.Parent = folder()
	groups[name] = new
	return new
end

function AudioGroups.assign(sound: Sound, name: string)
	local group = AudioGroups.group(name)
	if group then
		sound.SoundGroup = group
	end
end

function AudioGroups.assignSlot(sound: Sound, slot: string)
	AudioGroups.assign(sound, AccessRules.audioGroup(slot))
end

-- Volumes from resolved prefs (AccessController, on every settings change).
function AudioGroups.apply(prefs: { [string]: any })
	for _, name in Access.AudioGroups do
		local group = AudioGroups.group(name)
		if group then
			group.Volume = AccessRules.volume(prefs, name)
		end
	end
end

return AudioGroups
