--!strict
-- On-screen buttons for context actions on touch devices (0.46 QA.Q54).
-- Roblox only creates a handful of ContextActionService touch buttons, so
-- actions bound later (Dodge, Surrender, Bribe, Stat sheet...) had no button
-- on phones. bind() binds the keys with ContextActionService (no CAS touch
-- button) and, on touch devices, adds a 48 px button to one bar in the top
-- right, under the compass and above the Cast / Swap buttons (two rows of
-- six 44 px buttons). Press = Begin, release = End, so held actions (Sprint)
-- work. Lower `order` = nearer the right edge (combat actions first).
-- On touch screens the minimap gives way to a "Map" button and the
-- consumable counters move onto the Heal / Mend buttons (setTitle), so
-- nothing covers Cast (Studio iPhone run, 0.46).
--
-- 0.48 Access (WP09, flag Access048; TouchLayoutController places things):
--   * hidden buttons leave the bar flow (no gaps), and a context (Ground /
--     Flight, Config/TouchLayout.Contexts) hides actions that don't apply;
--   * the bar can be moved / scaled (placeBar) and mirrored for the left
--     hand (first button nearest the LEFT edge);
--   * a Config/TouchLayout.Detachable action can be detached and placed on
--     its own (detach); nil puts it back in the bar;
--   * releaseAll() ends every held button (focus lost, orientation change);
--   * onChanged(fn) tells the layout when buttons appear / hide.
-- Flag off: everything above is skipped and the bar is the 0.46 bar.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FeatureFlags = require(ReplicatedStorage:WaitForChild("Shared").Util.FeatureFlags)
local AccessRules = require(ReplicatedStorage.Shared.Util.AccessRules)
local Ui = require(script.Parent.Ui)

local TouchActions = {}

type Handler = (string, Enum.UserInputState, InputObject) -> Enum.ContextActionResult?
type Entry = {
	button: TextButton,
	order: number,
	handler: Handler,
	ownerVisible: boolean,
	detached: boolean,
}
export type Rect = { x: number, y: number, w: number, h: number }

local SIZE = 44
local GAP = 4
local PER_ROW = 6
local TOP = 40 -- below the compass (8 + 26 + gap)

local bar: Frame? = nil
local free: Frame? = nil
local buttons: { [string]: Entry } = {}
local pressed: { [string]: boolean } = {}
local context = "Ground"
local leftHand = false
local barScale = 1
local changedCallbacks: { () -> () } = {}
local aliases: { [string]: string? } = {} -- 0.48 Access: old action name -> the button now doing it

local function accessOn(): boolean
	return FeatureFlags.isEnabled("Access048")
end

local function container(): Frame
	if bar then
		return bar
	end
	local gui = Ui.screen("TouchActions", 6)
	local frame = Instance.new("Frame")
	frame.Name = "Bar"
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(1, 0)
	frame.Position = UDim2.new(1, -8, 0, TOP)
	frame.Size = UDim2.fromOffset(PER_ROW * (SIZE + GAP), 2 * (SIZE + GAP))
	frame.Parent = gui
	local loose = Instance.new("Frame")
	loose.Name = "Detached"
	loose.BackgroundTransparency = 1
	loose.Size = UDim2.fromScale(1, 1)
	loose.Parent = gui
	free = loose
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	bar = frame
	return frame
end

local function changed()
	for _, callback in changedCallbacks do
		task.spawn(callback)
	end
end

-- The buttons that flow in the bar, in bar order.
local function inBar(): { { name: string, entry: Entry } }
	local list = {}
	local access = accessOn()
	for name, entry in buttons do
		if not access or (entry.button.Visible and not entry.detached) then
			table.insert(list, { name = name, entry = entry })
		end
	end
	table.sort(list, function(a, b)
		if a.entry.order ~= b.entry.order then
			return a.entry.order < b.entry.order
		end
		return a.name < b.name
	end)
	return list
end

local function relayout()
	local list = inBar()
	local access = accessOn()
	local cell = if access then (SIZE + GAP) * barScale else SIZE + GAP
	for index, row in list do
		local column = (index - 1) % PER_ROW
		local line = (index - 1) // PER_ROW
		if access then
			row.entry.button.Size = UDim2.fromOffset(SIZE * barScale, SIZE * barScale)
		end
		if access and leftHand then
			-- mirrored: the first button sits nearest the left edge
			row.entry.button.Position = UDim2.fromOffset(column * cell, line * cell)
		else
			-- right-aligned: the first button sits nearest the right edge
			row.entry.button.Position = UDim2.new(1, -(column + 1) * cell, 0, line * cell)
		end
	end
end

local function applyVisible(name: string)
	local entry = buttons[name]
	if not entry then
		return
	end
	local visible = entry.ownerVisible and AccessRules.contextVisible(name, context)
	if entry.button.Visible ~= visible then
		entry.button.Visible = visible
		relayout()
		changed()
	end
end

-- Binds `name` to `keys` and, on touch devices, a button titled `title`.
function TouchActions.bind(name: string, title: string, order: number, handler: Handler, ...: Enum.KeyCode)
	if select("#", ...) > 0 then -- 0.48: a touch-only action (BroomUp) binds no keys
		ContextActionService:BindAction(name, handler, false, ...)
	end
	if not UserInputService.TouchEnabled or buttons[name] then
		return
	end
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = title
	button.TextScaled = true
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = Color3.new(1, 1, 1)
	button.BackgroundColor3 = Color3.fromRGB(40, 32, 70)
	button.BackgroundTransparency = 0.25
	button.AnchorPoint = Vector2.new(0, 0)
	button.Size = UDim2.fromOffset(SIZE, SIZE)
	button.AutoButtonColor = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 4)
	padding.PaddingRight = UDim.new(0, 4)
	padding.Parent = button
	local fake = (nil :: any) :: InputObject
	button.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			pressed[name] = true
			handler(name, Enum.UserInputState.Begin, fake)
		end
	end)
	button.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			pressed[name] = nil
			handler(name, Enum.UserInputState.End, fake)
		end
	end)
	button.Parent = container()
	buttons[name] = { button = button, order = order, handler = handler, ownerVisible = true, detached = false }
	if accessOn() then
		applyVisible(name)
		changed()
	end
	relayout()
end

-- Changes an action's button text (e.g. "Heal 2").
function TouchActions.setTitle(name: string, title: string)
	local entry = buttons[name]
	if entry then
		entry.button.Text = title
	end
end

-- Outlines an action's button (0.46 WP16 tutorial: "press this one").
function TouchActions.highlight(name: string, on: boolean)
	local target: string = aliases[name] or ""
	local entry = buttons[name] or buttons[target]
	if not entry then
		return
	end
	local stroke = entry.button:FindFirstChild("TutorialStroke") :: UIStroke?
	if on and not stroke then
		local new = Instance.new("UIStroke")
		new.Name = "TutorialStroke"
		new.Color = Color3.fromRGB(255, 215, 90)
		new.Thickness = 3
		new.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		new.Parent = entry.button
	elseif not on and stroke then
		stroke:Destroy()
	end
end

-- The touch bar's screen area (absolute pixels), or nil without one.
function TouchActions.area(): (Vector2?, Vector2?)
	if not bar then
		return nil, nil
	end
	return bar.AbsolutePosition, bar.AbsoluteSize
end

-- Whether this device uses the touch bar.
function TouchActions.enabled(): boolean
	return UserInputService.TouchEnabled
end

-- Shows or hides an action's button (e.g. Surrender only while Red).
function TouchActions.setVisible(name: string, visible: boolean)
	local entry = buttons[name]
	if not entry then
		return
	end
	if not accessOn() then
		entry.button.Visible = visible
		return
	end
	entry.ownerVisible = visible
	applyVisible(name)
end

---------------------------------------------------------------------------
-- 0.48 Access (Access048): context, placement, interruption
---------------------------------------------------------------------------

-- "Ground" | "Flight" (Config/TouchLayout.Contexts).
function TouchActions.setContext(name: string)
	if context == name then
		return
	end
	context = name
	for action in buttons do
		applyVisible(action)
	end
end

function TouchActions.getContext(): string
	return context
end

-- Bound action names (sorted).
function TouchActions.names(): { string }
	local out: { string } = {}
	for name in buttons do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

function TouchActions.title(name: string): string?
	local entry = buttons[name]
	return if entry then entry.button.Text else nil
end

function TouchActions.isShown(name: string): boolean
	local entry = buttons[name]
	return entry ~= nil and entry.button.Visible
end

-- The bar's size in px at scale 1 for the buttons flowing in it now.
function TouchActions.barSize(): (number, number)
	local count = #inBar()
	if count == 0 then
		return 0, 0
	end
	local columns = math.min(count, PER_ROW)
	local rows = math.ceil(count / PER_ROW)
	return columns * (SIZE + GAP), rows * (SIZE + GAP)
end

-- Places the bar (safe-area px rect, top-left) at `scale`; nil = the 0.46 spot.
function TouchActions.placeBar(rect: Rect?, scale: number, left: boolean)
	local frame = container()
	barScale = math.clamp(scale, 0.5, 2)
	leftHand = left
	if rect then
		frame.AnchorPoint = Vector2.new(0, 0)
		frame.Position = UDim2.fromOffset(rect.x, rect.y)
		frame.Size = UDim2.fromOffset(rect.w, rect.h)
	else
		frame.AnchorPoint = Vector2.new(1, 0)
		frame.Position = UDim2.new(1, -8, 0, TOP)
		frame.Size = UDim2.fromOffset(PER_ROW * (SIZE + GAP), 2 * (SIZE + GAP))
	end
	relayout()
end

-- Detaches an action to its own rect (safe-area px), or (nil) back to the bar.
function TouchActions.detach(name: string, rect: Rect?)
	local entry = buttons[name]
	if not entry then
		return
	end
	local home = container()
	if rect then
		entry.detached = true
		entry.button.Parent = free
		entry.button.Position = UDim2.fromOffset(rect.x, rect.y)
		entry.button.Size = UDim2.fromOffset(rect.w, rect.h)
	elseif entry.detached then
		entry.detached = false
		entry.button.Parent = home
	end
	relayout()
end

function TouchActions.isDetached(name: string): boolean
	local entry = buttons[name]
	return entry ~= nil and entry.detached
end

-- Ends every held button (focus lost, orientation change): a held Sprint or
-- climb never sticks. Sent as Cancel.
function TouchActions.releaseAll()
	local fake = (nil :: any) :: InputObject
	for name in table.clone(pressed) do
		pressed[name] = nil
		local entry = buttons[name]
		if entry then
			task.spawn(entry.handler, name, Enum.UserInputState.Cancel, fake)
		end
	end
end

-- An old action name (e.g. the tutorial's "UseHeal") now done by another
-- button (the quick slot holding Heal); nil removes the alias.
function TouchActions.alias(name: string, target: string?)
	aliases[name] = target
end

function TouchActions.onChanged(callback: () -> ())
	table.insert(changedCallbacks, callback)
end

return TouchActions
