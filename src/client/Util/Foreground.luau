--!strict
-- 0.48 WP08 (Ui048): one teaching / hint surface in the foreground at a time
-- (tutorial panel, discovery card, next-goal banner, Adventure Guide card;
-- an open menu or window counts as "Modal"). The order is
-- Shared/Util/UiRules.LAYERS. A surface says whether it wants to show
-- (want) and shows only while it is allowed (allowed); onChanged runs when
-- the foreground layer changes, so a hidden card comes back by itself.
-- Flag off: allowed() is always true and nothing changes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FeatureFlags = require(Shared.Util.FeatureFlags)
local UiRules = require(Shared.Util.UiRules)

local Foreground = {}

local wants: { [string]: boolean } = {}
local listeners: { () -> () } = {}
local top: string? = nil

local function recompute()
	local nextTop = UiRules.foreground(wants)
	if nextTop ~= top then
		top = nextTop
		for _, listener in listeners do
			task.defer(listener)
		end
	end
end

function Foreground.enabled(): boolean
	return FeatureFlags.isEnabled("Ui048")
end

-- A surface wants (or no longer wants) to be on screen.
function Foreground.want(layer: string, on: boolean)
	if not Foreground.enabled() or (wants[layer] == true) == on then
		return
	end
	wants[layer] = on
	recompute()
end

-- May this surface show now?
function Foreground.allowed(layer: string): boolean
	if not Foreground.enabled() then
		return true
	end
	return top == nil or top == layer
end

function Foreground.top(): string?
	return top
end

-- Runs `listener` (deferred) whenever the foreground layer changes.
function Foreground.onChanged(listener: () -> ())
	table.insert(listeners, listener)
end

return Foreground
