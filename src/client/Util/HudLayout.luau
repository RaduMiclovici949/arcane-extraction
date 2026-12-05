--!strict
-- 0.48 WP08 (Ui048): the run HUD's left column, shared by RunHudController
-- (the state / bag panel and the district line) and RecoveryController (the
-- session line), so they never overlap on any screen. The numbers are
-- Shared/Util/UiRules.runLayout; this module only knows whether the bag list
-- is shown (detailed HUD or opened by the player) and the viewport.
-- Flag off: nobody calls it (the 0.46 / 0.48 WP07 positions stay).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UiRules = require(ReplicatedStorage:WaitForChild("Shared").Util.UiRules)

local HudLayout = {}

local showBag = true
local listeners: { () -> () } = {}
local watching = false

local function fire()
	for _, listener in listeners do
		task.defer(listener)
	end
end

function HudLayout.setShowBag(on: boolean)
	if on ~= showBag then
		showBag = on
		fire()
	end
end

function HudLayout.layout(): UiRules.RunLayout
	local camera = workspace.CurrentCamera
	local height = if camera then camera.ViewportSize.Y else 720
	return UiRules.runLayout(showBag, height, UserInputService.TouchEnabled)
end

-- Runs `listener` (deferred) when the layout may have changed (bag shown /
-- hidden, viewport resized or rotated).
function HudLayout.onChanged(listener: () -> ())
	table.insert(listeners, listener)
	if not watching then
		watching = true
		local camera = workspace.CurrentCamera
		if camera then
			camera:GetPropertyChangedSignal("ViewportSize"):Connect(fire)
		end
	end
end

return HudLayout
