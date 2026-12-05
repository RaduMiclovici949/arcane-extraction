--!strict
-- Tiny helpers so every screen looks the same. Placeholder art: swap for a
-- proper UI kit later without touching controller logic.

local Text = require(game:GetService("ReplicatedStorage").Shared.Util.Text)
local Ui = {}

local BASE_COLORS = table.freeze({
	Panel = Color3.fromRGB(20, 20, 35),
	PanelLight = Color3.fromRGB(35, 35, 55),
	Text = Color3.fromRGB(240, 240, 250),
	Muted = Color3.fromRGB(160, 160, 185),
	Good = Color3.fromRGB(90, 220, 120),
	Bad = Color3.fromRGB(255, 90, 90),
	Info = Color3.fromRGB(120, 180, 255),
	Gold = Color3.fromRGB(255, 205, 80),
	Ghost = Color3.fromRGB(200, 220, 255),
	Red = Color3.fromRGB(255, 60, 60),
})
-- Mutable so the colorblind setting (Ui.setPalette) changes Ghost / Red /
-- Good / Bad for everything built or recolored afterwards.
Ui.Colors = table.clone(BASE_COLORS)

-- Spell hotbar layout (HudController), shared so other HUD pieces sit next
-- to it instead of under it.
Ui.Hotbar = table.freeze({ slotSize = 64, gap = 8 })

-- Half the width of a hotbar with `slots` slots, in pixels.
function Ui.hotbarHalfWidth(slots: number): number
	return (slots * Ui.Hotbar.slotSize + (slots - 1) * Ui.Hotbar.gap) / 2
end

-- Rarity-style colors by item tier (1..4)
Ui.TierColors = table.freeze({
	Color3.fromRGB(200, 200, 200),
	Color3.fromRGB(90, 200, 110),
	Color3.fromRGB(80, 150, 255),
	Color3.fromRGB(200, 100, 255),
})

-- 0.46 WP16: every screen gets the saved UI / text scale (QOL.47.a) and
-- stays inside the device safe area (notches, rounded corners; QOL.47.b).
local scale = 1
-- Strong table: Instance keys in a weak table can be collected while the
-- ScreenGui still exists (Luau drops the userdata wrapper), which silently
-- stopped some screens from scaling. Entries leave when the gui is destroyed.
local scaled: { [ScreenGui]: UIScale } = {}

function Ui.screen(name: string, displayOrder: number?): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = displayOrder or 0
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local uiScale = Instance.new("UIScale")
	uiScale.Name = "SettingsScale"
	uiScale.Scale = scale
	uiScale.Parent = gui
	scaled[gui] = uiScale
	gui.Destroying:Connect(function()
		scaled[gui] = nil
	end)
	return gui
end

-- Saved text / UI scale (Config/Settings TextScale), applied to every screen.
function Ui.setScale(value: number)
	scale = math.clamp(value, 0.5, 2)
	for _, uiScale in scaled do
		uiScale.Scale = scale
	end
end

function Ui.getScale(): number
	return scale
end

-- Colorblind palette (Shared/Util/SettingsRules.palette); nil = normal colors.
local rarityOverride: { [string]: Color3 }? = nil
function Ui.setPalette(
	palette: { Ghost: Color3, Red: Color3, Good: Color3, Bad: Color3, Rarity: { [string]: Color3 } }?
)
	for key, value in BASE_COLORS do
		Ui.Colors[key] = value
	end
	if palette then
		Ui.Colors.Ghost = palette.Ghost
		Ui.Colors.Red = palette.Red
		Ui.Colors.Good = palette.Good
		Ui.Colors.Bad = palette.Bad
	end
	rarityOverride = if palette then palette.Rarity else nil
end

-- A rarity's display color under the current palette.
function Ui.rarityColor(rarity: string?, fallback: Color3?): Color3
	local Rarity = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.Rarity) :: any
	local id = rarity or "Common"
	return (rarityOverride and rarityOverride[id]) or Rarity.Colors[id] or fallback or Color3.new(1, 1, 1)
end

function Ui.panel(parent: Instance, size: UDim2, position: UDim2, anchor: Vector2?): Frame
	local frame = Instance.new("Frame")
	frame.Size = size
	frame.Position = position
	frame.AnchorPoint = anchor or Vector2.zero
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.BackgroundTransparency = 0.1
	frame.BorderSizePixel = 0
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame
	return frame
end

function Ui.label(
	parent: Instance,
	text: string,
	size: UDim2,
	position: UDim2?,
	textSize: number?,
	color: Color3?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position or UDim2.new()
	label.Font = Enum.Font.GothamMedium
	label.TextSize = textSize or 14
	label.TextColor3 = color or Ui.Colors.Text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.Text = text
	label.Parent = parent
	return label
end

function Ui.button(parent: Instance, text: string, size: UDim2, onClick: () -> (), color: Color3?): TextButton
	local button = Instance.new("TextButton")
	button.Size = size
	button.BackgroundColor3 = color or Ui.Colors.PanelLight
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = Enum.Font.GothamBold
	button.TextSize = 13
	button.TextColor3 = Ui.Colors.Text
	button.Text = text
	button.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = button
	button.Activated:Connect(onClick)
	return button
end

-- 0.48 final corrections (Ui048): keyboard / gamepad selection inside a
-- scrolling frame. Roblox draws the default selection outline as an overlay
-- that the scrolling frame does not clip, so a selected row scrolled out of
-- view left its outline floating over the window. Each button inside gets an
-- invisible selection image plus its own UIStroke, clipped with the row.
local blankSelection: Frame? = nil

local function clippedSelection(button: GuiButton)
	if button:GetAttribute("ClippedSelection") then
		return
	end
	button:SetAttribute("ClippedSelection", true)
	local blank: Frame = blankSelection or Instance.new("Frame")
	if not blankSelection then
		blank.BackgroundTransparency = 1
		blank.Size = UDim2.fromScale(1, 1)
		blankSelection = blank
	end
	button.SelectionImageObject = blank
	local stroke = Instance.new("UIStroke")
	stroke.Name = "SelectionStroke"
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromRGB(120, 200, 255)
	stroke.Thickness = 2
	stroke.Enabled = false
	stroke.Parent = button
	button.SelectionGained:Connect(function()
		stroke.Enabled = true
	end)
	button.SelectionLost:Connect(function()
		stroke.Enabled = false
	end)
end

function Ui.clipSelection(scroll: ScrollingFrame)
	local FeatureFlags = require(game:GetService("ReplicatedStorage").Shared.Util.FeatureFlags) :: any
	if not FeatureFlags.isEnabled("Ui048") then
		return
	end
	for _, item in scroll:GetDescendants() do
		if item:IsA("GuiButton") then
			clippedSelection(item)
		end
	end
	scroll.DescendantAdded:Connect(function(item)
		if item:IsA("GuiButton") then
			clippedSelection(item)
		end
	end)
end

-- Vertical scrolling list. Returns the scrolling frame; add rows as children.
function Ui.list(parent: Instance, size: UDim2, position: UDim2): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = size
	scroll.Position = position
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	Ui.clipSelection(scroll)
	return scroll
end

-- "m:ss", or "h:mm:ss" from an hour up. Negative counts as 0.
function Ui.formatDuration(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	local h, m = s // 3600, (s % 3600) // 60
	return if h > 0 then string.format("%d:%02d:%02d", h, m, s % 60) else string.format("%d:%02d", m, s % 60)
end

export type ProgressBar = { frame: Frame, text: TextLabel, set: (progress: number) -> () }

-- A panel with a fill (0..1) and centered text on top. Starts hidden.
function Ui.progressBar(
	parent: Instance,
	size: UDim2,
	position: UDim2,
	anchor: Vector2?,
	color: Color3,
	textSize: number?
): ProgressBar
	local back = Ui.panel(parent, size, position, anchor)
	back.Visible = false
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = back
	Instance.new("UICorner").Parent = fill
	local text = Ui.label(back, "", UDim2.fromScale(1, 1), nil, textSize or 14)
	text.TextXAlignment = Enum.TextXAlignment.Center
	text.ZIndex = 2
	return {
		frame = back,
		text = text,
		set = function(progress: number)
			fill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)
		end,
	}
end

-- Shows the server-timed action in attributes `endsAtAttr` (server time) /
-- `durationAttr` on `player` as the bar's fill; hides it when they're unset.
-- Returns true while visible. Call every frame.
function Ui.updateTimedBar(bar: ProgressBar, player: Player, endsAtAttr: string, durationAttr: string): boolean
	local endsAt = player:GetAttribute(endsAtAttr) :: number?
	local duration = player:GetAttribute(durationAttr) :: number?
	local active = endsAt ~= nil and duration ~= nil and duration > 0
	bar.frame.Visible = active
	if active then
		bar.set(1 - ((endsAt :: number) - workspace:GetServerTimeNow()) / (duration :: number))
	end
	return active
end

-- Top-left gold counter (banked gold from the "Gold" attribute), for lobbies.
function Ui.goldPanel(gui: ScreenGui, player: Player)
	local panel = Ui.panel(gui, UDim2.fromOffset(170, 36), UDim2.fromOffset(12, 60))
	local label = Ui.label(panel, "", UDim2.new(1, -20, 1, 0), UDim2.fromOffset(10, 0), 18, Ui.Colors.Gold)
	local function refresh()
		label.Text = Text.format("Ui.Ui.Gold", { value = player:GetAttribute("Gold") or 0 })
	end
	player:GetAttributeChangedSignal("Gold"):Connect(refresh)
	refresh()
end

-- 0.48 WP08 (Ui048, PX06-28 responsive layouts): a fixed-size window keeps
-- its designed size on a large screen and shrinks to the safe area (minus a
-- margin) on a phone, instead of running off the edge. Children laid out
-- relative to the window's edges follow. Flag off: no change.
function Ui.fit(frame: GuiObject, maxSize: Vector2)
	local FeatureFlags = require(game:GetService("ReplicatedStorage").Shared.Util.FeatureFlags) :: any
	if not FeatureFlags.isEnabled("Ui048") then
		return
	end
	frame.Size = UDim2.new(1, -16, 1, -16)
	local limit = (frame:FindFirstChild("Fit") :: UISizeConstraint?) or Instance.new("UISizeConstraint")
	limit.Name = "Fit"
	limit.MaxSize = maxSize
	limit.Parent = frame
end

function Ui.clearRows(list: Instance)
	for _, child in list:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

return Ui
