--!strict
-- 0.48 founder amendment (Home lane): a responsive grid of cards for book
-- pages and station windows (recipes, research, rooms, professions, the
-- handbook). A card answers "what is it, what does it need, what do I get,
-- what can I do now" at a glance: title, state badge, have / need chips
-- (green = met, red = missing, plain = information), wrapped lines, an
-- optional bar (time or progress) and its own action buttons, so actions sit
-- with the thing they act on instead of in a column of identical buttons.
--   CardGrid.render(parent, cards, { minWidth = 250 }) -> Frame
--   CardGrid.tabs(parent, options, selected, onSelect) -> Frame (filter chips)
-- Text passed in is already player-facing (Text.get / Text.format). Display
-- only: every onClick is the caller's server request.

local Ui = require(script.Parent.Ui)
local InputKind = require(script.Parent.InputKind)

export type Chip = { text: string, good: boolean? } -- true met, false missing, nil information
export type Action = { text: string, onClick: () -> (), primary: boolean? }
export type Bar = { share: number, text: string }
export type Card = {
	title: string,
	subtitle: string?,
	badge: string?, -- the card's state ("Ready", "Locked", "Growing"), top right
	accent: Color3?,
	muted: boolean?, -- a locked / done card reads quieter
	chips: { Chip }?,
	lines: { string }?,
	bar: Bar?,
	actions: { Action }?,
}
export type Options = { minWidth: number?, order: number? }

local CardGrid = {}

local GAP = 8
local GOOD = Color3.fromRGB(40, 90, 55)
local BAD = Color3.fromRGB(110, 40, 40)
local INFO = Color3.fromRGB(45, 50, 80)
local PRIMARY = Color3.fromRGB(60, 110, 70)

local function touch(): boolean
	return InputKind.current() == "Touch"
end

local function padding(parent: Instance, x: number, y: number)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, x)
	pad.PaddingRight = UDim.new(0, x)
	pad.PaddingTop = UDim.new(0, y)
	pad.PaddingBottom = UDim.new(0, y)
	pad.Parent = parent
end

local function list(parent: Instance, direction: Enum.FillDirection, gap: number, wraps: boolean?): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	if wraps then
		layout.Wraps = true
	end
	layout.Parent = parent
	return layout
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function flow(parent: Instance, order: number): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.LayoutOrder = order
	frame.Parent = parent
	list(frame, Enum.FillDirection.Horizontal, 4, true)
	return frame
end

local function chip(parent: Instance, spec: Chip, index: number)
	local label = Ui.label(parent, spec.text, UDim2.new(), nil, 13)
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.TextWrapped = false
	label.BackgroundTransparency = 0
	label.BackgroundColor3 = if spec.good == true then GOOD elseif spec.good == false then BAD else INFO
	label.LayoutOrder = index
	corner(label, 4)
	padding(label, 6, 2)
end

local function wrapped(parent: Instance, text: string, size: number, color: Color3?, order: number): TextLabel
	local label = Ui.label(parent, text, UDim2.new(1, 0, 0, 0), nil, size, color)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextWrapped = true
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.LayoutOrder = order
	return label
end

local function bar(parent: Instance, spec: Bar, order: number)
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, 0, 0, 18)
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.BorderSizePixel = 0
	frame.LayoutOrder = order
	frame.Parent = parent
	corner(frame, 4)
	local share = math.clamp(spec.share, 0, 1)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(share, 1)
	fill.BackgroundColor3 = if share >= 1 then Ui.Colors.Good else Ui.Colors.Gold
	fill.BorderSizePixel = 0
	fill.Parent = frame
	corner(fill, 4)
	local text = Ui.label(frame, spec.text, UDim2.fromScale(1, 1), nil, 12)
	text.TextXAlignment = Enum.TextXAlignment.Center
	text.ZIndex = fill.ZIndex + 1
end

-- One card (full width of its cell).
function CardGrid.card(parent: Instance, spec: Card, order: number?): Frame
	local card = Instance.new("Frame")
	card.Name = "Card"
	card.BackgroundColor3 = Ui.Colors.PanelLight
	card.BackgroundTransparency = if spec.muted then 0.45 else 0.15
	card.BorderSizePixel = 0
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.LayoutOrder = order or 0
	card.Parent = parent
	corner(card, 8)
	if spec.accent then
		local stroke = Instance.new("UIStroke")
		stroke.Color = spec.accent
		stroke.Thickness = 1.5
		stroke.Transparency = if spec.muted then 0.5 else 0
		stroke.Parent = card
	end
	padding(card, 10, 8)
	list(card, Enum.FillDirection.Vertical, 5)
	-- title row: name on the left, state badge on the right
	local head = Instance.new("Frame")
	head.BackgroundTransparency = 1
	head.Size = UDim2.new(1, 0, 0, 0)
	head.AutomaticSize = Enum.AutomaticSize.Y
	head.LayoutOrder = 1
	head.Parent = card
	local badgeWidth = if spec.badge then 96 else 0
	local title = Ui.label(head, spec.title, UDim2.new(1, -badgeWidth, 0, 0), nil, 15, spec.accent)
	title.AutomaticSize = Enum.AutomaticSize.Y
	title.Font = Enum.Font.GothamBold
	title.TextYAlignment = Enum.TextYAlignment.Top
	if spec.badge then
		local badge =
			Ui.label(head, spec.badge, UDim2.fromOffset(badgeWidth - 4, 20), UDim2.new(1, -badgeWidth + 4, 0, 0), 12)
		badge.TextXAlignment = Enum.TextXAlignment.Center
		badge.BackgroundTransparency = 0
		badge.BackgroundColor3 = Ui.Colors.Panel
		badge.TextColor3 = spec.accent or Ui.Colors.Muted
		corner(badge, 10)
	end
	if spec.subtitle then
		wrapped(card, spec.subtitle, 13, Ui.Colors.Muted, 2)
	end
	if spec.chips and #spec.chips > 0 then
		local chips = flow(card, 3)
		for index, entry in spec.chips do
			chip(chips, entry, index)
		end
	end
	local lines: { string } = spec.lines or {}
	for index, line in lines do
		wrapped(card, line, 13, nil, 10 + index)
	end
	if spec.bar then
		bar(card, spec.bar, 100)
	end
	if spec.actions and #spec.actions > 0 then
		local height = if touch() then 36 else 30
		local actions = flow(card, 200)
		for index, action in spec.actions do
			local button = Ui.button(
				actions,
				action.text,
				UDim2.fromOffset(0, height),
				action.onClick,
				if action.primary then PRIMARY else Ui.Colors.Panel
			)
			button.AutomaticSize = Enum.AutomaticSize.X
			button.TextWrapped = false
			button.LayoutOrder = index
			padding(button, 10, 0)
			local outline = Instance.new("UIStroke")
			outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			outline.Color = spec.accent or Ui.Colors.Muted
			outline.Thickness = 1
			outline.Parent = button
		end
	end
	return card
end

-- Cards in rows of as many columns as fit (`minWidth` px each, default 250).
-- The frame grows with its content; rows are as tall as their tallest card.
function CardGrid.render(parent: Instance, cards: { Card }, options: Options?): Frame
	local opts: Options = options or {}
	local holder = Instance.new("Frame")
	holder.Name = "CardGrid"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.new(1, 0, 0, 0)
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.LayoutOrder = opts.order or 0
	holder.Parent = parent
	list(holder, Enum.FillDirection.Vertical, GAP)
	local width = if parent:IsA("GuiObject") then (parent :: GuiObject).AbsoluteSize.X else 0
	if width <= 0 then
		width = 600
	end
	local minWidth = opts.minWidth or 250
	local columns = math.max(1, math.floor((width + GAP) / (minWidth + GAP)))
	if touch() then
		columns = math.min(columns, 2)
	end
	local row: Frame? = nil
	for index, spec in cards do
		local column = (index - 1) % columns
		if column == 0 then
			local newRow = Instance.new("Frame")
			newRow.BackgroundTransparency = 1
			newRow.Size = UDim2.new(1, 0, 0, 0)
			newRow.AutomaticSize = Enum.AutomaticSize.Y
			newRow.LayoutOrder = index
			newRow.Parent = holder
			list(newRow, Enum.FillDirection.Horizontal, GAP)
			row = newRow
		end
		local cell = Instance.new("Frame")
		cell.BackgroundTransparency = 1
		cell.Size = UDim2.new(1 / columns, -GAP * (columns - 1) / columns, 0, 0)
		cell.AutomaticSize = Enum.AutomaticSize.Y
		cell.LayoutOrder = column
		cell.Parent = row
		CardGrid.card(cell, spec, 1)
	end
	return holder
end

-- A row of filter chips (one selected). `options` = { { id, text } }.
function CardGrid.tabs(
	parent: Instance,
	options: { { id: string, text: string } },
	selected: string,
	onSelect: (id: string) -> (),
	order: number?
): Frame
	local frame = flow(parent, order or 0)
	local height = if touch() then 34 else 28
	for index, option in options do
		local on = option.id == selected
		local button = Ui.button(frame, option.text, UDim2.fromOffset(0, height), function()
			onSelect(option.id)
		end, if on then Ui.Colors.Info else Ui.Colors.PanelLight)
		button.AutomaticSize = Enum.AutomaticSize.X
		button.TextWrapped = false
		button.LayoutOrder = index
		if on then
			button.TextColor3 = Ui.Colors.Panel
		end
		padding(button, 10, 0)
	end
	return frame
end

return CardGrid
