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

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)

local TouchActions = {}

type Handler = (string, Enum.UserInputState, InputObject) -> Enum.ContextActionResult?

local SIZE = 44
local GAP = 4
local PER_ROW = 6
local TOP = 40 -- below the compass (8 + 26 + gap)

local bar: Frame? = nil
local buttons: { [string]: { button: TextButton, order: number } } = {}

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
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	bar = frame
	return frame
end

local function relayout()
	local list = {}
	for name, entry in buttons do
		table.insert(list, { name = name, entry = entry })
	end
	table.sort(list, function(a, b)
		if a.entry.order ~= b.entry.order then
			return a.entry.order < b.entry.order
		end
		return a.name < b.name
	end)
	for index, row in list do
		local column = (index - 1) % PER_ROW
		local line = (index - 1) // PER_ROW
		-- right-aligned: the first button sits nearest the right edge
		row.entry.button.Position = UDim2.new(1, -(column + 1) * (SIZE + GAP), 0, line * (SIZE + GAP))
	end
end

-- Binds `name` to `keys` and, on touch devices, a button titled `title`.
function TouchActions.bind(name: string, title: string, order: number, handler: Handler, ...: Enum.KeyCode)
	ContextActionService:BindAction(name, handler, false, ...)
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
			handler(name, Enum.UserInputState.Begin, fake)
		end
	end)
	button.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			handler(name, Enum.UserInputState.End, fake)
		end
	end)
	button.Parent = container()
	buttons[name] = { button = button, order = order }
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
	local entry = buttons[name]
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
	if entry then
		entry.button.Visible = visible
	end
end

return TouchActions
