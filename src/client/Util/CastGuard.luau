--!strict
-- 0.48 final acceptance (founder, 2026-12-05): a press meant for the interface
-- never casts, and a cast the server would refuse indoors is never predicted.
-- InputController asks CastGuard.allows(input) before SpellController:TryCast.
--   * interface (Ui048): an open modal surface (the book, a station window, a
--     sheet), the entry screens (main menu, Characters, Awakening Chamber,
--     school selection: ScreenGuis ENTRY_SCREENS, Entry048) or a press on a
--     button / text box / solid panel (Shared/Util/CastGuardRules);
--   * indoors (IndoorMagic048): inside the Tavern hall outside the training
--     corner (Shared/Util/CastZones). The Tavern keeper's line shows here,
--     at most once per Config/CastZones048.KeeperEvery seconds; the server
--     refuses the same cast with the same line if a client skips this check.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FeatureFlags = require(Shared.Util.FeatureFlags)
local CastGuardRules = require(Shared.Util.CastGuardRules)
local CastZones = require(Shared.Util.CastZones)
local CastZoneConfig = require(Shared.Config.CastZones048)
local Text = require(Shared.Util.Text)
local Modal = require(script.Parent.Modal)

local CastGuard = {}

-- MainMenuController draws every entry screen in EntryMenu; EntryBack is the
-- "Back to the main menu" bar shown while Settings is open from the menu.
local ENTRY_SCREENS = { "EntryMenu", "EntryBack" }

local lastKeeper = -math.huge
local notify: ((string, string?) -> ())? = nil

-- InputController passes NotifyController's Show (no registry here).
function CastGuard.setNotifier(fn: (string, string?) -> ())
	notify = fn
end

local function visible(object: GuiObject): boolean
	local node: Instance? = object
	while node do
		if node:IsA("GuiObject") and not node.Visible then
			return false
		elseif node:IsA("LayerCollector") then
			return (node :: any).Enabled
		end
		node = node.Parent
	end
	return false
end

local function entryScreenUp(): boolean
	local gui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	for _, name in ENTRY_SCREENS do
		local screen = gui and gui:FindFirstChild(name)
		if screen and screen:IsA("ScreenGui") and screen.Enabled then
			return true
		end
	end
	return false
end

local function overInterface(input: InputObject?): boolean
	if
		not input
		or (input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch)
	then
		return false
	end
	local gui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local camera = workspace.CurrentCamera
	if not gui or not camera then
		return false
	end
	local hits: { CastGuardRules.Hit } = {}
	for _, object in gui:GetGuiObjectsAtPosition(input.Position.X, input.Position.Y) do
		if visible(object) then
			table.insert(hits, {
				className = object.ClassName,
				backgroundTransparency = object.BackgroundTransparency,
				sizeX = object.AbsoluteSize.X,
				sizeY = object.AbsoluteSize.Y,
			})
		end
	end
	local view = camera.ViewportSize
	return CastGuardRules.blocked(false, false, hits, view.X, view.Y)
end

function CastGuard.allows(input: InputObject?): boolean
	if entryScreenUp() then
		return false -- before entry nothing casts (Entry048)
	end
	if FeatureFlags.isEnabled("Ui048") then
		local locked = UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
		if Modal.current() ~= nil or (not locked and overInterface(input)) then
			return false
		end
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and CastZones.blockedInWorld(root.Position) then
		local now = os.clock()
		if notify and now - lastKeeper >= CastZoneConfig.KeeperEvery then
			lastKeeper = now
			notify(Text.get("SpellService.TavernNoCast"), "info")
		end
		return false
	end
	return true
end

return CastGuard
