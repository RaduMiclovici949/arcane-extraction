--!strict
local CollectionService = game:GetService("CollectionService")
-- Turns raw input (keyboard, mouse, touch) into game actions.
-- No game logic lives here; it just calls other controllers.
--
-- Shooter-style scheme:
--   PC:      Left click = cast selected spell (hold for beams)
--            1-4 = select slot,  scroll wheel / Q = cycle slots
--   Mobile:  on-screen "Cast" button (aims at screen center, hold for
--            beams) + "Swap" button
--   Gamepad: R2 cast (hold for beams), R1 / L1 next / previous spell,
--            D-pad left / up / right / down = slots 1-4, Y menu, L3 map
-- 0.46 WP16 (FD42.42.a, FD42.43.b, QOL.48): keyboard keys come from saved
-- settings (Key_Cast extra cast key, Key_Swap, Key_Slot1-4, Key_Menu,
-- Key_Map) and are rebound when they change; the touch Cast / Swap buttons
-- are this controller's own buttons, placed and sized by saved settings
-- (TouchCast* / TouchSwap*) and movable in EditTouchLayout().
-- The number of usable slots comes from the server ("SpellSlots" attribute:
-- 2 base, 3-4 with Third / Fourth Circle research, 4 for police).
--
-- Owns the "selected slot" state. Other controllers read it with
-- GetSelectedSlot() or listen with OnSlotChanged(). GetAimPoint() is where
-- the player is aiming right now (for held spells).
--
-- 0.48 Targeting (FA-0.48-02, flag Targeting048; off = everything above,
-- unchanged): GetAimPoint() is the raw aim (GetRawAimPoint) passed through
-- TargetingController:Assist, which only bends it toward the selected
-- target's current position; area-placement spells cast on RELEASE at the
-- previewed spot (press = place, release = commit, cancel = no cast);
-- SelectSlot() lets the hotbar be tapped (selecting never casts); nothing
-- casts while furniture placement is open (PX06-09).
--
-- 0.48 Access (WP09, flag Access048): the Cast / Swap buttons are placed by
-- TouchLayoutController from Settings.Layout (placeTouch steps aside) and
-- EditTouchLayout() opens its editor. Off = the 0.46 editor below.

local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local AimAssist = require(script.Parent.Parent.Parent.Util.AimAssist)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Text = require(ReplicatedStorage.Shared.Util.Text)

local PlayerConfig = require(ReplicatedStorage:WaitForChild("Shared").Config.Player)
local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local PlacementMode = require(script.Parent.Parent.Parent.Util.PlacementMode)
local CastGuard = require(script.Parent.Parent.Parent.Util.CastGuard)

local LocalPlayer = Players.LocalPlayer

local InputController = {}
InputController.OptionalDependencies = { "MapController", "TouchLayoutController" }
local SpellController
local SettingsController: any
local MenuController: any
local MapController: any
local TargetingController: any
local TouchLayoutController: any
local NotifyController: any

local AIM_DISTANCE = 500

local selectedSlot = 1
local slotChangedCallbacks: { (number) -> () } = {}

local function slotCount(): number
	local count = LocalPlayer:GetAttribute("SpellSlots")
	return if typeof(count) == "number"
		then math.clamp(count, 1, PlayerConfig.MaxSpellSlots)
		else PlayerConfig.BaseSpellSlots
end

-- 0.48: the screen point the player aims with (touch: the screen centre).
function InputController:GetAimScreenPoint(): Vector2
	local camera = workspace.CurrentCamera
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		return camera.ViewportSize / 2
	end
	return UserInputService:GetMouseLocation()
end

-- 0.48: where the aim ray lands, with no assistance at all (Manual).
function InputController:GetRawAimPoint(): Vector3
	local camera = workspace.CurrentCamera
	local screenPos = InputController:GetAimScreenPoint()
	local ray = camera:ViewportPointToRay(screenPos.X, screenPos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LocalPlayer.Character :: Instance, camera }
	local result = workspace:Raycast(ray.Origin, ray.Direction * AIM_DISTANCE, params)
	return if result then result.Position else ray.Origin + ray.Direction * AIM_DISTANCE
end

local function targetingOn(): boolean
	return TargetingController ~= nil and FeatureFlags.isEnabled("Targeting048")
end

function InputController:GetAimPoint(): Vector3
	if targetingOn() then
		return TargetingController:Assist(InputController:GetRawAimPoint())
	end
	local camera = workspace.CurrentCamera
	local screenPos: Vector2
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		screenPos = camera.ViewportSize / 2
	else
		screenPos = UserInputService:GetMouseLocation()
	end
	local ray = camera:ViewportPointToRay(screenPos.X, screenPos.Y)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LocalPlayer.Character :: Instance }

	-- 0.3 touch aim assist (setting "AimAssist", default on for touch): snap to
	-- the on-screen target nearest the aim point; the server still validates
	if UserInputService.TouchEnabled and LocalPlayer:GetAttribute("AimAssist") ~= false then
		local candidates: { AimAssist.Candidate } = {}
		local function consider(model: Instance?)
			local root = model and model:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = model and model:FindFirstChildOfClass("Humanoid")
			if root and humanoid and humanoid.Health > 0 then
				local point, visible = camera:WorldToViewportPoint(root.Position)
				table.insert(
					candidates,
					{ screen = Vector2.new(point.X, point.Y), world = root.Position, onScreen = visible }
				)
			end
		end
		for _, other in Players:GetPlayers() do
			if other ~= LocalPlayer then
				consider(other.Character)
			end
		end
		for _, guard in CollectionService:GetTagged("Guard") do
			consider(guard)
		end
		local snapped = AimAssist.pick(candidates, screenPos)
		if snapped then
			return snapped
		end
	end
	local result = workspace:Raycast(ray.Origin, ray.Direction * AIM_DISTANCE, params)
	return if result then result.Position else ray.Origin + ray.Direction * AIM_DISTANCE
end

local function selectSlot(slot: number)
	-- wrap around so scrolling past the last slot goes back to the first
	local count = slotCount()
	slot = ((slot - 1) % count) + 1
	if slot == selectedSlot then
		return
	end
	selectedSlot = slot
	for _, callback in slotChangedCallbacks do
		task.spawn(callback, slot)
	end
end

function InputController:GetSelectedSlot(): number
	return selectedSlot
end

-- 0.48 (PX06-05): select a slot directly (hotbar tap). Never casts.
function InputController:SelectSlot(slot: number)
	if slot >= 1 and slot <= slotCount() then
		selectSlot(slot)
	end
end

function InputController:OnSlotChanged(callback: (number) -> ())
	table.insert(slotChangedCallbacks, callback)
end

function InputController:Init(registry)
	SpellController = registry.SpellController
	SettingsController = registry.SettingsController
	MenuController = registry.MenuController
	MapController = registry.MapController
	TargetingController = registry.TargetingController
	TouchLayoutController = registry.TouchLayoutController
	NotifyController = registry.NotifyController
end

local function keyCode(name: any): Enum.KeyCode?
	if typeof(name) ~= "string" or name == "None" then
		return nil
	end
	local ok, code = pcall(function()
		return (Enum.KeyCode :: any)[name]
	end)
	return if ok then code else nil
end

local function bind(name: string, handler: (Enum.UserInputState, InputObject?) -> (), inputs: { any })
	ContextActionService:UnbindAction(name)
	local list = {}
	for _, input in inputs do
		if input then
			table.insert(list, input)
		end
	end
	if #list == 0 then
		return
	end
	ContextActionService:BindAction(name, function(_, state, input)
		handler(state, input)
		return Enum.ContextActionResult.Pass
	end, false, table.unpack(list))
end

local placing = false -- 0.48: an area spell is being placed (press .. release)

local function castState(state: Enum.UserInputState, input: InputObject?)
	-- 0.48 final acceptance: a press on the interface (or with a menu open)
	-- never casts, and a cast inside the Tavern hall is never predicted.
	if state == Enum.UserInputState.Begin and not CastGuard.allows(input) then
		return
	end
	if targetingOn() then
		if state == Enum.UserInputState.Begin then
			if PlacementMode.isActive() then
				return -- PX06-09: a click while placing furniture never casts
			end
			if TargetingController:BeginPlacement(selectedSlot) then
				placing = true
				return
			end
		elseif placing and (state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel) then
			placing = false
			local point = if state == Enum.UserInputState.End then TargetingController:CommitPlacement() else nil
			if state ~= Enum.UserInputState.End then
				TargetingController:CancelPlacement()
			end
			if point then
				SpellController:TryCast(selectedSlot, point)
			end
			SpellController:Release()
			return
		end
	end
	if state == Enum.UserInputState.Begin then
		SpellController:TryCast(selectedSlot, InputController:GetAimPoint())
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		SpellController:Release()
	end
end

local function onBegin(fn: () -> ()): (Enum.UserInputState) -> ()
	return function(state)
		if state == Enum.UserInputState.Begin then
			fn()
		end
	end
end

local DPAD = { Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadUp, Enum.KeyCode.DPadRight, Enum.KeyCode.DPadDown }

local function bindAll(prefs: { [string]: any })
	bind("Cast", castState, { Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2, keyCode(prefs.Key_Cast) })
	for slot = 1, PlayerConfig.MaxSpellSlots do
		bind(
			`SelectSlot{slot}`,
			onBegin(function()
				if slot <= slotCount() then
					selectSlot(slot)
				end
			end),
			{ keyCode(prefs[`Key_Slot{slot}`]), DPAD[slot] }
		)
	end
	bind(
		"SwapSpell",
		onBegin(function()
			selectSlot(selectedSlot + 1)
		end),
		{ keyCode(prefs.Key_Swap), Enum.KeyCode.ButtonR1 }
	)
	bind(
		"SwapSpellBack",
		onBegin(function()
			selectSlot(selectedSlot - 1)
		end),
		{ Enum.KeyCode.ButtonL1 }
	)
	bind(
		"OpenMenu",
		onBegin(function()
			if MenuController and MenuController.Toggle then
				MenuController:Toggle()
			end
		end),
		{ keyCode(prefs.Key_Menu), Enum.KeyCode.ButtonY }
	)
	bind(
		"OpenMap",
		onBegin(function()
			if MapController then
				MapController:ToggleMap()
			end
		end),
		{ keyCode(prefs.Key_Map), Enum.KeyCode.ButtonL3 }
	)
end

---------------------------------------------------------------------------
-- Touch buttons (own buttons so they can be placed; FD42.43.b)
---------------------------------------------------------------------------

local touchGui: ScreenGui? = nil
local touchButtons: { [string]: TextButton } = {}
local editing = false

local function placeTouch(prefs: { [string]: any })
	if TouchLayoutController and FeatureFlags.isEnabled("Access048") then
		return -- 0.48 Access: TouchLayoutController places them (Settings.Layout)
	end
	for name, button in touchButtons do
		local size = prefs[`Touch{name}Size`]
		button.Size = UDim2.fromOffset(size, size)
		button.Position = UDim2.fromScale(prefs[`Touch{name}X`], prefs[`Touch{name}Y`])
	end
end

local function touchButton(gui: ScreenGui, name: string, text: string, onDown: () -> (), onUp: (() -> ())?)
	local button = Instance.new("TextButton")
	button.Name = `Touch{name}`
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Text = text
	button.TextScaled = true
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = Color3.new(1, 1, 1)
	button.BackgroundColor3 = Color3.fromRGB(40, 40, 70)
	button.BackgroundTransparency = 0.25
	button.AutoButtonColor = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button
	button.Parent = gui
	button.InputBegan:Connect(function(input)
		if editing then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			onDown()
		end
	end)
	button.InputEnded:Connect(function(input)
		if editing then
			return
		end
		if
			onUp
			and (
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			)
		then
			onUp()
		end
	end)
	touchButtons[name] = button
	return button
end

local function buildTouch()
	if touchGui or not UserInputService.TouchEnabled then
		return
	end
	local Ui = require(script.Parent.Parent.Parent.Util.Ui)
	local gui = Ui.screen("TouchControls", 4)
	touchButton(gui, "Cast", Text.get("Ui.Input.Cast"), function()
		castState(Enum.UserInputState.Begin)
	end, function()
		castState(Enum.UserInputState.End)
	end)
	touchButton(gui, "Swap", Text.get("Ui.Input.Swap"), function()
		selectSlot(selectedSlot + 1)
	end)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	touchGui = gui
end

-- Touch layout editor (Settings tab): drag the buttons, resize them, then
-- Save (saved settings) or Cancel. Works with a mouse too for testing.
function InputController:EditTouchLayout()
	if TouchLayoutController and FeatureFlags.isEnabled("Access048") then
		TouchLayoutController:Edit()
		return
	end
	if editing then
		return
	end
	if not touchGui then
		-- a keyboard player can still prepare a layout: show the buttons
		local Ui = require(script.Parent.Parent.Parent.Util.Ui)
		local gui = Ui.screen("TouchControls", 4)
		touchButton(gui, "Cast", Text.get("Ui.Input.Cast"), function() end)
		touchButton(gui, "Swap", Text.get("Ui.Input.Swap"), function() end)
		gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
		touchGui = gui
	end
	local gui = touchGui :: ScreenGui
	gui.Enabled = true
	editing = true
	local Ui = require(script.Parent.Parent.Parent.Util.Ui)
	local draft = table.clone(SettingsController:All())
	placeTouch(draft)
	local bar = Ui.panel(gui, UDim2.fromOffset(360, 84), UDim2.new(0.5, 0, 0, 60), Vector2.new(0.5, 0))
	bar.Name = "TouchLayoutEditor"
	local note =
		Ui.label(bar, Text.get("Ui.Input.DragTheButtonsSize"), UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 4), 14)
	note.TextXAlignment = Enum.TextXAlignment.Left
	local connections: { RBXScriptConnection } = {}
	local selected = "Cast"
	local function resize(delta: number)
		local key = `Touch{selected}Size`
		local pref = require(ReplicatedStorage.Shared.Config.Settings).Prefs[key]
		draft[key] = math.clamp(draft[key] + delta, pref.min :: number, pref.max :: number)
		placeTouch(draft)
	end
	local controls: { { text: string, fn: () -> () } } = {
		{
			text = "-",
			fn = function()
				resize(-10)
			end,
		},
		{
			text = "+",
			fn = function()
				resize(10)
			end,
		},
		{
			text = "Save",
			fn = function()
				for _, name in { "Cast", "Swap" } do
					for _, part in { "X", "Y", "Size" } do
						local key = `Touch{name}{part}`
						SettingsController:Set(key, draft[key])
					end
				end
				editing = false
			end,
		},
		{
			text = "Cancel",
			fn = function()
				editing = false
			end,
		},
	}
	for i, control in controls do
		local button = Ui.button(bar, control.text, UDim2.fromOffset(78, 32), control.fn)
		button.Position = UDim2.fromOffset(8 + (i - 1) * 86, 44)
	end
	for name, button in touchButtons do
		table.insert(
			connections,
			button.InputBegan:Connect(function(input)
				if
					not editing
					or (
						input.UserInputType ~= Enum.UserInputType.Touch
						and input.UserInputType ~= Enum.UserInputType.MouseButton1
					)
				then
					return
				end
				selected = name
				note.Text = Text.format("Ui.Input.DragTheButtonsSize2", { name = name })
				local moving = UserInputService.InputChanged:Connect(function(change: InputObject)
					if
						change.UserInputType == Enum.UserInputType.Touch
						or change.UserInputType == Enum.UserInputType.MouseMovement
					then
						local view = gui.AbsoluteSize
						if view.X > 0 and view.Y > 0 then
							draft[`Touch{name}X`] = math.clamp(change.Position.X / view.X, 0.05, 0.95)
							draft[`Touch{name}Y`] = math.clamp(change.Position.Y / view.Y, 0.1, 0.95)
							placeTouch(draft)
						end
					end
				end)
				local ended
				ended = UserInputService.InputEnded:Connect(function(done: InputObject)
					if done.UserInputType == input.UserInputType then
						moving:Disconnect()
						ended:Disconnect()
					end
				end)
			end)
		)
	end
	task.spawn(function()
		while editing do
			task.wait(0.1)
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		bar:Destroy()
		placeTouch(SettingsController:All())
		if not UserInputService.TouchEnabled then
			gui:Destroy()
			touchGui = nil
			table.clear(touchButtons)
		end
	end)
end

function InputController:Start()
	CastGuard.setNotifier(function(text, kind)
		NotifyController:Show(text, kind)
	end)
	buildTouch()
	SettingsController:Watch(function(prefs)
		bindAll(prefs)
		if not editing then
			placeTouch(prefs)
		end
		local visible = prefs.Hud_Hotbar ~= false
		if touchGui and not editing then
			(touchGui :: ScreenGui).Enabled = visible or UserInputService.TouchEnabled
		end
	end)

	-- Scroll wheel cycles slots
	UserInputService.InputChanged:Connect(function(input, gameProcessed)
		if gameProcessed or input.UserInputType ~= Enum.UserInputType.MouseWheel then
			return
		end
		if input.Position.Z > 0 then
			selectSlot(selectedSlot - 1)
		elseif input.Position.Z < 0 then
			selectSlot(selectedSlot + 1)
		end
	end)

	-- Losing a slot (e.g. police loadout ends) moves the selection back in range
	LocalPlayer:GetAttributeChangedSignal("SpellSlots"):Connect(function()
		if selectedSlot > slotCount() then
			selectSlot(1)
		end
	end)
end

return InputController
