--!strict
-- 0.48 WP09 touch layout (flag Access048; PX06-11..15, 20, 40, 63, 66, 67).
-- Display + intent only: SettingsService owns Settings.Layout and validates
-- every save (SettingsRules.validateLayout); the rules are pure
-- (Shared/Util/TouchLayoutRules, data Config/TouchLayout).
--   * Places the Cast / Swap buttons (InputController), the TouchActions bar
--     and any detached bar action from the saved layout, inside the safe
--     area, clear of Roblox's thumbstick / jump button, the hotbar and the
--     compass, with no overlap (a bad or misfitting entry falls back to the
--     default; the saved layout itself is never changed by a fallback).
--   * Re-places on every change: layout, hand, screen size / orientation,
--     spell slot count, buttons appearing or hiding.
--   * Left hand (TouchHand = "Left"): our controls are mirrored, and so are
--     Roblox's own thumbstick / jump frames when they can be found (if not,
--     our controls stay clear of them and a friction event is reported).
--   * Edit(): the layout editor. Drag a control, or use the buttons only (no
--     drag needed: arrows, size, next / previous, hand, reset), so it works
--     with touch, mouse, keyboard and gamepad. Save sends the whole layout
--     (pending -> saved / not saved / not confirmed: Shared/Util/TxAck).
-- Flag off: nothing here runs and InputController keeps the 0.46 layout.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.TouchLayout)
local Settings = require(Shared.Config.Settings)
local TouchLayoutRules = require(Shared.Util.TouchLayoutRules)
local AccessRules = require(Shared.Util.AccessRules)
local TxAck = require(Shared.Util.TxAck)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)
local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)

local LocalPlayer = Players.LocalPlayer

local TouchLayoutController = {}
TouchLayoutController.OptionalDependencies = { "AccessController" }

local SettingsController: any
local AccessController: any

local ACK_TIMEOUT = 6 -- [DEFAULT] (0.48 autonomous design) seconds before "not confirmed yet"

local probe: ScreenGui? = nil
local moveSide = "Left"
local lastConflicts = ""
local editing = false
local stopEditing: (() -> ())? = nil
local ackHandler: ((any) -> ())? = nil -- the open editor's answer handler

local function on(): boolean
	return FeatureFlags.isEnabled("Access048")
end

local function friction(kind: string)
	if AccessController then
		AccessController:ReportFriction(kind)
	end
end

local function view(): TouchLayoutRules.View?
	local gui = probe
	if not gui then
		return nil
	end
	local size = gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return nil
	end
	return { w = size.X, h = size.Y }
end

local function hand(): string
	return if SettingsController:Get("TouchHand") == "Left" then "Left" else "Right"
end

local function hotbarSlots(): number
	local count = LocalPlayer:GetAttribute("SpellSlots")
	return if typeof(count) == "number" then count else 2
end

-- Measured base sizes (the bar depends on how many buttons it holds now).
local function sizes(): { [string]: { w: number, h: number } }
	local w, h = TouchActions.barSize()
	if w == 0 and not TouchActions.enabled() then
		w, h = 6 * 48, 2 * 48 -- editor preview on a keyboard device
	end
	return { Bar = { w = w, h = h } }
end

local function present(layout: TouchLayoutRules.Layout, preview: boolean): { string }
	local out = { "Cast", "Swap", "Bar" }
	for _, name in Config.Detachable do
		if layout[name] and (preview or TouchActions.isShown(name) or TouchActions.isDetached(name)) then
			table.insert(out, name)
		end
	end
	return out
end

local function legacy(): TouchLayoutRules.Layout
	local defaults: { [string]: any } = {}
	for key, pref in Settings.Prefs do
		defaults[key] = pref.default
	end
	return TouchLayoutRules.legacy(SettingsController:All(), defaults)
end

local function resolve(layout: TouchLayoutRules.Layout, h: string, preview: boolean): TouchLayoutRules.Resolved?
	local v = view()
	if not v then
		return nil
	end
	return TouchLayoutRules.resolve({
		view = v,
		layout = layout,
		hand = h,
		moveSide = moveSide,
		hotbarSlots = hotbarSlots(),
		present = present(layout, preview),
		sizes = sizes(),
		legacy = legacy(),
	})
end

---------------------------------------------------------------------------
-- Roblox's own touch controls (left-handed preset)
---------------------------------------------------------------------------

local PLATFORM = { "ThumbstickFrame", "DynamicThumbstickFrame", "JumpButton" }

-- Mirrors (or restores) the platform frames. Returns the side the movement
-- controls end up on, or nil when the frames can't be found.
local function mirrorPlatform(left: boolean): string?
	local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local touchGui = playerGui and playerGui:FindFirstChild("TouchGui")
	local frame = touchGui and touchGui:FindFirstChild("TouchControlFrame")
	if not frame then
		return nil
	end
	local found = false
	for _, name in PLATFORM do
		local element = frame:FindFirstChild(name)
		if element and element:IsA("GuiObject") then
			found = true
			local mirrored = element:GetAttribute("AccessMirroredPos")
			local isMirrored = typeof(mirrored) == "UDim2" and element.Position == mirrored
			if left and not isMirrored then
				local p, s = element.Position, element.Size
				local scale, offset =
					TouchLayoutRules.mirrorX(p.X.Scale, p.X.Offset, s.X.Scale, s.X.Offset, element.AnchorPoint.X)
				local new = UDim2.new(scale, offset, p.Y.Scale, p.Y.Offset)
				element:SetAttribute("AccessOriginalPos", p)
				element:SetAttribute("AccessMirroredPos", new)
				element.Position = new
			elseif not left and isMirrored then
				local original = element:GetAttribute("AccessOriginalPos")
				if typeof(original) == "UDim2" then
					element.Position = original
				end
				element:SetAttribute("AccessOriginalPos", nil)
				element:SetAttribute("AccessMirroredPos", nil)
			end
		end
	end
	if not found then
		return nil
	end
	return if left then "Right" else "Left"
end

---------------------------------------------------------------------------
-- Applying the layout
---------------------------------------------------------------------------

local function ownButton(name: string): GuiObject?
	local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local gui = playerGui and playerGui:FindFirstChild("TouchControls")
	local button = gui and gui:FindFirstChild(`Touch{name}`)
	return if button and button:IsA("GuiObject") then button else nil
end

local function apply()
	if not on() or not TouchActions.enabled() or editing then
		return
	end
	local h = hand()
	local side = mirrorPlatform(h == "Left")
	if side then
		moveSide = side
	else
		moveSide = "Left"
		if h == "Left" then
			friction("PlatformMirrorUnavailable")
		end
	end
	local resolved = resolve(SettingsController:Layout(), h, false)
	if not resolved then
		return
	end
	for _, name in { "Cast", "Swap" } do
		local placed = resolved.placed[name]
		local button = ownButton(name)
		if placed and button then
			local r = placed.rect
			button.AnchorPoint = Vector2.new(0.5, 0.5)
			button.Position = UDim2.fromOffset(r.x + r.w / 2, r.y + r.h / 2)
			button.Size = UDim2.fromOffset(r.w, r.h)
		end
	end
	local barPlaced = resolved.placed.Bar
	TouchActions.placeBar(
		if barPlaced then barPlaced.rect else nil,
		if barPlaced then barPlaced.scale else 1,
		h == "Left"
	)
	for _, name in Config.Detachable do
		local placed = resolved.placed[name]
		TouchActions.detach(name, if placed then placed.rect else nil)
	end
	local conflicts = table.concat(resolved.conflicts, ",")
	if conflicts ~= "" and conflicts ~= lastConflicts then
		friction("LayoutConflict")
	end
	lastConflicts = conflicts
	for _, placed in resolved.placed do
		if placed.source == "fallback" or placed.source == "moved" then
			friction("LayoutFallback")
			break
		end
	end
end

local pendingApply = false
local function schedule()
	if pendingApply then
		return
	end
	pendingApply = true
	task.defer(function()
		pendingApply = false
		apply()
	end)
end

---------------------------------------------------------------------------
-- The editor
---------------------------------------------------------------------------

local function controlLabel(id: string): string
	local control = Config.Controls[id]
	return if control then Text.get(control.label) else id
end

function TouchLayoutController:Edit()
	if editing or not on() then
		return
	end
	local v0 = view()
	if not v0 then
		return
	end
	editing = true
	local draft: TouchLayoutRules.Layout = table.clone(SettingsController:Layout())
	local draftHand = hand()
	local dirty = false
	local order: { string } = { "Cast", "Swap", "Bar" }
	for _, name in Config.Detachable do
		if not TouchActions.enabled() or table.find(TouchActions.names(), name) then
			table.insert(order, name)
		end
	end
	local selected = 1
	local tx = TxAck.new()
	local discard = AccessRules.newConfirm()
	local connections: { RBXScriptConnection } = {}

	local gui = Ui.screen("TouchLayoutEditor", 30)
	local shade = Instance.new("Frame")
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 0.55
	shade.Size = UDim2.fromScale(1, 1)
	shade.Parent = gui
	local proxies = Instance.new("Frame")
	proxies.BackgroundTransparency = 1
	proxies.Size = UDim2.fromScale(1, 1)
	proxies.Parent = gui

	local panel = Ui.panel(gui, UDim2.fromOffset(360, 0), UDim2.new(0.5, 0, 0, 8), Vector2.new(0.5, 0))
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.ZIndex = 5
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = panel
	local padding = Instance.new("UIPadding")
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	padding.Parent = panel

	local function line(order_: number): TextLabel
		local label = Ui.label(panel, "", UDim2.fromScale(1, 0), nil, 13)
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.LayoutOrder = order_
		label.ZIndex = 6
		return label
	end
	local title = line(1)
	title.Font = Enum.Font.GothamBold
	title.Text = Text.get("Access.Editor.Title")
	local help = line(2)
	help.Text = Text.get("Access.Editor.Help")
	local selectedLine = line(3)
	local status = line(20)

	local function row(order_: number): Frame
		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.fromScale(1, 0)
		frame.AutomaticSize = Enum.AutomaticSize.Y
		frame.LayoutOrder = order_
		frame.ZIndex = 6
		frame.Parent = panel
		local flow = Instance.new("UIGridLayout")
		flow.CellSize = UDim2.fromOffset(66, 34) -- 34 px tall, a comfortable touch target in a dense panel
		flow.CellPadding = UDim2.fromOffset(4, 4)
		flow.SortOrder = Enum.SortOrder.LayoutOrder
		flow.Parent = frame
		return frame
	end

	local redraw: () -> ()

	local function selectedId(): string
		return order[selected]
	end

	local function current(): TouchLayoutRules.Resolved?
		return resolve(draft, draftHand, true)
	end

	-- the selected control's entry, created at its current spot (or the
	-- screen centre for a bar action) when it is first moved / resized
	local function entryOf(id: string): TouchLayoutRules.Entry
		local existing = draft[id]
		if existing then
			return existing
		end
		local resolved = current()
		local placed = resolved and resolved.placed[id]
		local v = view() or v0
		if placed then
			return TouchLayoutRules.entryFor(placed.rect, v, placed.scale, draftHand)
		end
		return { X = 0.5, Y = 0.45 }
	end

	local function setEntry(id: string, entry: TouchLayoutRules.Entry)
		local ok, normalized = TouchLayoutRules.validEntry(id, entry)
		if ok then
			draft[id] = normalized :: TouchLayoutRules.Entry
			dirty = true
		end
		redraw()
	end

	local function nudge(dx: number, dy: number)
		local id = selectedId()
		local entry = table.clone(entryOf(id))
		-- arrows move on screen; saved entries are right-handed
		local sx = if draftHand == "Left" then -dx else dx
		entry.X = math.clamp(entry.X + sx * Config.NudgeStep, 0, 1)
		entry.Y = math.clamp(entry.Y + dy * Config.NudgeStep, 0, 1)
		setEntry(id, entry)
	end

	local function resize(delta: number)
		local id = selectedId()
		local entry = table.clone(entryOf(id))
		entry.S = math.clamp((entry.S or 1) + delta, Config.MinScale, Config.MaxScale)
		setEntry(id, entry)
	end

	local function send(action: string, layout: TouchLayoutRules.Layout?)
		local id = TxAck.send(tx, os.clock())
		Net.get("RequestTouchLayout"):FireServer(action, layout, id)
		if draftHand ~= hand() then
			SettingsController:Set("TouchHand", draftHand)
		end
		redraw()
	end

	local function close()
		if not editing then
			return
		end
		editing = false
		stopEditing = nil
		ackHandler = nil
		for _, connection in connections do
			connection:Disconnect()
		end
		gui:Destroy()
		schedule()
	end
	stopEditing = close

	local buttons: { { key: string, row: number, fn: () -> () } } = {
		{
			key = "Access.Editor.Previous",
			row = 4,
			fn = function()
				selected = (selected - 2) % #order + 1
				redraw()
			end,
		},
		{
			key = "Access.Editor.Next",
			row = 4,
			fn = function()
				selected = selected % #order + 1
				redraw()
			end,
		},
		{
			key = "Access.Editor.Smaller",
			row = 4,
			fn = function()
				resize(-0.1)
			end,
		},
		{
			key = "Access.Editor.Larger",
			row = 4,
			fn = function()
				resize(0.1)
			end,
		},
		{
			key = "Access.Editor.Left",
			row = 5,
			fn = function()
				nudge(-1, 0)
			end,
		},
		{
			key = "Access.Editor.Up",
			row = 5,
			fn = function()
				nudge(0, -1)
			end,
		},
		{
			key = "Access.Editor.Down",
			row = 5,
			fn = function()
				nudge(0, 1)
			end,
		},
		{
			key = "Access.Editor.Right",
			row = 5,
			fn = function()
				nudge(1, 0)
			end,
		},
		{
			key = "Access.Editor.ToBar",
			row = 6,
			fn = function()
				-- a bar action goes back into the bar; Cast / Swap / Bar to their default spot
				draft[selectedId()] = nil
				dirty = true
				redraw()
			end,
		},
		{
			key = "Access.Editor.Hand",
			row = 6,
			fn = function()
				draftHand = if draftHand == "Left" then "Right" else "Left"
				dirty = true
				redraw()
			end,
		},
		{
			key = "Access.Editor.Reset",
			row = 6,
			fn = function()
				table.clear(draft)
				dirty = true
				redraw()
			end,
		},
		{
			key = "Access.Editor.Save",
			row = 7,
			fn = function()
				send("Set", table.clone(draft))
			end,
		},
		{
			key = "Access.Editor.Close",
			row = 7,
			fn = function()
				if dirty and tx.state ~= "Success" and not AccessRules.confirmTap(discard, "close", os.clock()) then
					status.Text = Text.get("Access.Editor.CloseConfirm")
					return
				end
				close()
			end,
		},
	}
	local rows: { [number]: Frame } = {}
	local handButton: TextButton? = nil
	local toBarButton: TextButton? = nil
	for index, spec in buttons do
		rows[spec.row] = rows[spec.row] or row(spec.row)
		local button = Ui.button(rows[spec.row], Text.get(spec.key), UDim2.fromOffset(66, 34), spec.fn)
		button.LayoutOrder = index
		button.TextWrapped = true
		button.ZIndex = 7
		if spec.key == "Access.Editor.Hand" then
			handButton = button
		elseif spec.key == "Access.Editor.ToBar" then
			toBarButton = button
		end
	end

	-- drag a proxy (touch or mouse): it follows the finger; release saves the
	-- spot into the draft (the resolver keeps it inside the safe area)
	local function startDrag(id: string, input: InputObject)
		selected = table.find(order, id) or selected
		local resolved = current()
		local placed = resolved and resolved.placed[id]
		local saved = draft[id]
		local scale: number = if placed then placed.scale elseif saved and saved.S then saved.S else 1
		local moving = UserInputService.InputChanged:Connect(function(change: InputObject)
			if
				change.UserInputType == Enum.UserInputType.Touch
				or change.UserInputType == Enum.UserInputType.MouseMovement
			then
				local v = view()
				local root = gui.AbsolutePosition
				if v then
					local x = (change.Position.X - root.X) / v.w
					local y = (change.Position.Y - root.Y) / v.h
					if draftHand == "Left" then
						x = 1 - x
					end
					local entry: TouchLayoutRules.Entry = { X = math.clamp(x, 0, 1), Y = math.clamp(y, 0, 1) }
					if math.abs(scale - 1) > 1e-6 then
						entry.S = scale
					end
					setEntry(id, entry)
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
		table.insert(connections, moving)
		table.insert(connections, ended)
	end

	redraw = function()
		for _, child in proxies:GetChildren() do
			child:Destroy()
		end
		local resolved = current()
		if not resolved then
			return
		end
		local id = selectedId()
		local selectedPlaced = resolved.placed[id]
		for placedId, placed in resolved.placed do
			local r = placed.rect
			local proxy = Instance.new("TextButton")
			proxy.Name = placedId
			proxy.AutoButtonColor = false
			proxy.Position = UDim2.fromOffset(r.x, r.y)
			proxy.Size = UDim2.fromOffset(r.w, r.h)
			proxy.BackgroundColor3 = if placedId == id then Ui.Colors.Gold else Ui.Colors.PanelLight
			proxy.BackgroundTransparency = 0.25
			proxy.TextColor3 = if placedId == id then Color3.new(0, 0, 0) else Ui.Colors.Text
			proxy.TextScaled = true
			proxy.Font = Enum.Font.GothamBold
			proxy.Text = controlLabel(placedId)
			proxy.ZIndex = 2
			-- shape + text cue for the selected control (not colour alone)
			local stroke = Instance.new("UIStroke")
			stroke.Thickness = if placedId == id then 3 else 1
			stroke.Color = Color3.new(1, 1, 1)
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Parent = proxy
			proxy.Parent = proxies
			proxy.InputBegan:Connect(function(input: InputObject)
				if
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				then
					startDrag(placedId, input)
				end
			end)
		end
		local where: string
		if selectedPlaced == nil then
			where = Text.get("Access.Editor.InBar")
		elseif selectedPlaced.source == "fallback" or selectedPlaced.source == "moved" then
			where = Text.get("Access.Editor.MovedToFit")
		elseif selectedPlaced.source == "conflict" then
			where = Text.get("Access.Editor.NoRoom")
		else
			where = Text.format("Access.Editor.Size", { percent = math.floor(selectedPlaced.scale * 100 + 0.5) })
		end
		selectedLine.Text = Text.format("Access.Editor.Selected", { name = controlLabel(id), where = where })
		if handButton then
			handButton.Text =
				Text.get(if draftHand == "Left" then "Access.Editor.HandLeft" else "Access.Editor.HandRight")
		end
		if toBarButton then
			local isBarAction = Config.Controls[id] ~= nil and Config.Controls[id].default == nil
			toBarButton.Text = Text.get(if isBarAction then "Access.Editor.ToBar" else "Access.Editor.ToDefault")
		end
		status.Text = if tx.state ~= "Idle"
			then Text.get(`Access.Ack.{tx.state}`)
			elseif dirty then Text.get("Access.Editor.Unsaved")
			else ""
	end

	table.insert(
		connections,
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			redraw() -- orientation change: the draft is kept, only redrawn
		end)
	)
	ackHandler = function(ack: any)
		if typeof(ack) == "table" and typeof(ack.seq) == "number" then
			local result = TxAck.answer(tx, ack.seq, ack.ok == true, "Access.Ack.Rejected")
			if result == "Success" then
				dirty = false
			elseif result == "Rejected" then
				friction("LayoutRejected")
			end
			redraw()
		end
	end
	task.spawn(function()
		while editing do
			task.wait(1)
			if editing and TxAck.tick(tx, os.clock(), ACK_TIMEOUT) == "Unknown" then
				redraw()
			end
		end
	end)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	redraw()
end

-- Settings > Touch "Reset touch layout": the tested default at once.
function TouchLayoutController:ResetNow()
	if on() then
		Net.get("RequestTouchLayout"):FireServer("Reset", nil, 0)
	end
end

function TouchLayoutController:IsEditing(): boolean
	return editing
end

-- Interruption (focus lost / app backgrounded): held buttons end; an open
-- editor keeps its draft (nothing is saved or lost).
function TouchLayoutController:Interrupted()
	TouchActions.releaseAll()
end

function TouchLayoutController:Init(registry)
	SettingsController = registry.SettingsController
	AccessController = registry.AccessController
end

function TouchLayoutController:Start()
	if not on() then
		return
	end
	local gui = Ui.screen("TouchLayoutProbe", 0)
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	probe = gui
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(schedule)
	SettingsController:Watch(function()
		schedule()
	end)
	SettingsController:OnLayout(function(_layout: any, ack: any)
		if ack and ackHandler then
			ackHandler(ack)
		end
		schedule()
	end)
	TouchActions.onChanged(schedule)
	LocalPlayer:GetAttributeChangedSignal("SpellSlots"):Connect(schedule)
	-- Roblox rebuilds its touch frames on some changes: mirror them again
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	playerGui.DescendantAdded:Connect(function(added: Instance)
		if table.find(PLATFORM, added.Name) then
			schedule()
		end
	end)
	schedule()
end

-- (editor close hook for AccessController's interruption handling)
function TouchLayoutController:CloseEditor()
	if stopEditing then
		stopEditing()
	end
end

return TouchLayoutController
