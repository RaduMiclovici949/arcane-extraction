--!strict
-- 0.48 WP09 accessibility on the client (flag Access048; display only, the
-- server decides every action). Settings live in Config/Settings (block
-- "0.48 Access"); rules in Shared/Util/AccessRules.
--   * Volume groups: Music / Ambience / Combat / UI SoundGroups follow the
--     Volume_* settings (Util/AudioGroups, PX06-49).
--   * High contrast: text gets a solid outline and panels an opaque
--     background (restored when switched off, PX06-44).
--   * Flight context: on a broom the ground-only touch actions give way to
--     Climb / Descend (TouchActions.setContext, PX06-18).
--   * Input kind: LocalPlayer attribute "InputKind" (client only) follows the
--     input in use (Util/InputKind); Hint(action) gives the matching prompt
--     (PX06-62, 64).
--   * Interruptions: focus lost / app backgrounded releases held buttons and
--     a held beam; orientation changes re-place the layout (PX06-67).
--   * Device friction hook for WP12 (PX06-68): OnFriction(fn(kind, category))
--     with a coarse device category only (Phone / Tablet / Desktop /
--     Console). This controller records nothing itself.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Access = require(Shared.Config.Access)
local InputActions = require(Shared.Config.InputActions)
local AccessRules = require(Shared.Util.AccessRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local AudioGroups = require(script.Parent.Parent.Parent.Util.AudioGroups)
local InputKind = require(script.Parent.Parent.Parent.Util.InputKind)
local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)

local LocalPlayer = Players.LocalPlayer

local AccessController = {}
AccessController.OptionalDependencies = { "SpellController" }

local SettingsController: any
local SpellController: any

local FRICTION_COOLDOWN = 60 -- [DEFAULT] (0.48 autonomous design) one report per kind a minute
local frictionCallbacks: { (string, string) -> () } = {}
local lastFriction: { [string]: number } = {}

local contrastOn = false
local contrastConnection: RBXScriptConnection? = nil

local function on(): boolean
	return FeatureFlags.isEnabled("Access048")
end

---------------------------------------------------------------------------
-- Friction hook (WP12)
---------------------------------------------------------------------------

function AccessController:DeviceCategory(): string
	local camera = workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
	return AccessRules.deviceCategory(
		{ w = size.X, h = size.Y },
		UserInputService.TouchEnabled,
		GuiService:IsTenFootInterface()
	)
end

-- kinds: LayoutConflict, LayoutFallback, LayoutRejected,
-- PlatformMirrorUnavailable, InputInterrupted
function AccessController:ReportFriction(kind: string)
	if not on() then
		return
	end
	local now = os.clock()
	if lastFriction[kind] and now - lastFriction[kind] < FRICTION_COOLDOWN then
		return
	end
	lastFriction[kind] = now
	local category = AccessController:DeviceCategory()
	for _, callback in frictionCallbacks do
		task.spawn(callback, kind, category)
	end
end

function AccessController:OnFriction(callback: (string, string) -> ())
	table.insert(frictionCallbacks, callback)
end

---------------------------------------------------------------------------
-- Input hints
---------------------------------------------------------------------------

-- The prompt for `action` on the input in use ("Press X", "Press ButtonX on
-- the controller", "Tap Dodge"), or nil when the action has no such input.
function AccessController:Hint(action: string): string?
	local def = InputActions[action]
	if not def then
		return nil
	end
	local kind = InputKind.current()
	if kind == "Gamepad" and def.pad then
		return Text.format("Access.Hint.Pad", { key = def.pad })
	elseif kind == "Touch" and def.touch then
		return Text.format("Access.Hint.Touch", { name = Text.get(`Access.Control.{action}`) })
	end
	local key = def.key
	if def.keyPref and SettingsController then
		local bound = SettingsController:Get(def.keyPref)
		if typeof(bound) == "string" and bound ~= "None" then
			key = bound
		end
	end
	return if key then Text.format("Access.Hint.Key", { key = key }) else nil
end

---------------------------------------------------------------------------
-- High contrast
---------------------------------------------------------------------------

local function contrast(object: Instance)
	if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
		local text = object :: any
		if object:GetAttribute("AccessStroke") == nil then
			object:SetAttribute("AccessStroke", text.TextStrokeTransparency)
			object:SetAttribute("AccessStrokeColor", text.TextStrokeColor3)
		end
		text.TextStrokeTransparency = math.min(text.TextStrokeTransparency, Access.Contrast.textStroke)
		text.TextStrokeColor3 = Color3.new(0, 0, 0)
	elseif object:IsA("Frame") and object.BackgroundTransparency < 1 then
		if object:GetAttribute("AccessBg") == nil then
			object:SetAttribute("AccessBg", object.BackgroundTransparency)
		end
		object.BackgroundTransparency = math.min(object.BackgroundTransparency, Access.Contrast.panelTransparency)
	end
end

local function restore(object: Instance)
	local stroke = object:GetAttribute("AccessStroke")
	if
		typeof(stroke) == "number" and (object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox"))
	then
		local text = object :: any
		text.TextStrokeTransparency = stroke
		local color = object:GetAttribute("AccessStrokeColor")
		if typeof(color) == "Color3" then
			text.TextStrokeColor3 = color
		end
		object:SetAttribute("AccessStroke", nil)
		object:SetAttribute("AccessStrokeColor", nil)
	end
	local bg = object:GetAttribute("AccessBg")
	if typeof(bg) == "number" and object:IsA("GuiObject") then
		object.BackgroundTransparency = bg
		object:SetAttribute("AccessBg", nil)
	end
end

local function setContrast(enabled: boolean)
	if enabled == contrastOn then
		return
	end
	contrastOn = enabled
	local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	if contrastConnection then
		contrastConnection:Disconnect()
		contrastConnection = nil
	end
	for _, object in playerGui:GetDescendants() do
		if enabled then
			contrast(object)
		else
			restore(object)
		end
	end
	if enabled then
		contrastConnection = playerGui.DescendantAdded:Connect(function(object)
			task.defer(contrast, object) -- after its builder set its own look
		end)
	end
end

---------------------------------------------------------------------------

function AccessController:Init(registry)
	SettingsController = registry.SettingsController
	SpellController = registry.SpellController
end

function AccessController:Start()
	if not on() then
		return
	end
	SettingsController:Watch(function(prefs)
		AudioGroups.apply(prefs)
		setContrast(prefs.HighContrast == true)
	end)

	-- PX06-18: the flight context follows the server's "Flying" fact
	local function flightContext()
		TouchActions.setContext(if LocalPlayer:GetAttribute("Flying") then "Flight" else "Ground")
	end
	LocalPlayer:GetAttributeChangedSignal("Flying"):Connect(flightContext)
	flightContext()

	-- PX06-62: the input in use, for any controller that shows prompts
	LocalPlayer:SetAttribute("InputKind", InputKind.current())
	InputKind.onChanged(function(kind)
		LocalPlayer:SetAttribute("InputKind", kind)
	end)

	-- PX06-67: backgrounding / a call / focus lost ends held inputs
	UserInputService.WindowFocusReleased:Connect(function()
		TouchActions.releaseAll()
		if SpellController and SpellController.Release then
			SpellController:Release()
		end
		AccessController:ReportFriction("InputInterrupted")
	end)
	local camera = workspace.CurrentCamera
	if camera then
		local wasPortrait = camera.ViewportSize.Y > camera.ViewportSize.X
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			local portrait = camera.ViewportSize.Y > camera.ViewportSize.X
			if portrait ~= wasPortrait then
				wasPortrait = portrait
				TouchActions.releaseAll() -- an orientation flip mid-press never sticks
			end
		end)
	end
end

return AccessController
