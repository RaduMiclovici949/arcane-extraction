--!strict
-- 0.48 player-experience redesign: the reusable building blocks of every
-- menu page (one look, one spacing, touch-sized). A page is a vertical list
-- of these, never a wall of identical rows:
--   kit.heading(text)                  a section heading (groups the page)
--   kit.text(text, muted?)             a wrapped paragraph
--   kit.row(text, button?, onClick?)   a line with an optional action
--   kit.progress(label, have, need)    a labelled bar ("3 / 10")
--   kit.card(spec)                     a boxed item: title, lines, optional
--                                      progress, action buttons, accent
--   kit.go(text, destination, section?) a "take me there" button (Util/Nav)
--   kit.empty(text)                    the empty state of a page
-- Text passed in is already player-facing (Text.get / Text.format); a kit
-- never shows an id of its own.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Text = require(ReplicatedStorage.Shared.Util.Text)
local Ui = require(script.Parent.Ui)
local Nav = require(script.Parent.Nav)

export type CardAction = { text: string, onClick: () -> () }
export type CardSpec = {
	title: string,
	subtitle: string?,
	lines: { string }?,
	progress: { have: number, need: number, label: string? }?,
	actions: { CardAction }?,
	accent: Color3?,
}
export type Kit = {
	heading: (text: string) -> (),
	text: (text: string, muted: boolean?) -> (),
	row: (text: string, buttonText: string?, onClick: (() -> ())?) -> (),
	progress: (label: string, have: number, need: number) -> (),
	card: (spec: CardSpec) -> (),
	go: (text: string, destination: string, section: string?) -> (),
	empty: (text: string) -> (),
	-- founder amendment: a plain frame in the page for spatial layouts
	-- (equipment slots, item grids, viewports, card grids). `height` in px;
	-- nil = grows with its content (AutomaticSize Y). Full page width.
	canvas: (height: number?) -> Frame,
	-- the page's own width in px (for laying out grids)
	width: () -> number,
}

local MenuKit = {}

local function padding(parent: Instance, x: number, y: number)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, x)
	pad.PaddingRight = UDim.new(0, x)
	pad.PaddingTop = UDim.new(0, y)
	pad.PaddingBottom = UDim.new(0, y)
	pad.Parent = parent
end

local function vertical(parent: Instance, gap: number)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = parent
end

local function wrapped(parent: Instance, text: string, size: number, color: Color3?, bold: boolean?): TextLabel
	local label = Ui.label(parent, text, UDim2.fromScale(1, 0), nil, size, color)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextWrapped = true
	label.TextYAlignment = Enum.TextYAlignment.Top
	if bold then
		label.Font = Enum.Font.GothamBold
	end
	return label
end

local function bar(parent: Instance, have: number, need: number, label: string?)
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, 0, 0, 16)
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.BorderSizePixel = 0
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = frame
	local fill = Instance.new("Frame")
	local share = if need > 0 then math.clamp(have / need, 0, 1) else 0
	fill.Size = UDim2.fromScale(share, 1)
	fill.BackgroundColor3 = if share >= 1 then Ui.Colors.Good else Ui.Colors.Gold
	fill.BorderSizePixel = 0
	fill.Parent = frame
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 4)
	fillCorner.Parent = fill
	local text =
		Ui.label(frame, `{label or ""}{if label then "  " else ""}{have} / {need}`, UDim2.fromScale(1, 1), nil, 11)
	text.TextXAlignment = Enum.TextXAlignment.Center
	text.ZIndex = fill.ZIndex + 1
end

-- `list` is the page's ScrollingFrame (Ui.list). `touch` = bigger targets.
function MenuKit.new(list: ScrollingFrame, touch: boolean): Kit
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	local buttonHeight = if touch then 36 else 30
	local kit = {} :: Kit

	kit.heading = function(text: string)
		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.new(1, -8, 0, 0)
		frame.AutomaticSize = Enum.AutomaticSize.Y
		frame.LayoutOrder = nextOrder()
		frame.Parent = list
		padding(frame, 0, 6)
		local label = wrapped(frame, text, 15, Ui.Colors.Gold, true)
		label.Name = "Heading"
	end

	kit.text = function(text: string, muted: boolean?)
		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.new(1, -8, 0, 0)
		frame.AutomaticSize = Enum.AutomaticSize.Y
		frame.LayoutOrder = nextOrder()
		frame.Parent = list
		wrapped(frame, text, 13, if muted then Ui.Colors.Muted else nil)
	end

	kit.row = function(text: string, buttonText: string?, onClick: (() -> ())?)
		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.new(1, -8, 0, buttonHeight)
		frame.AutomaticSize = Enum.AutomaticSize.Y
		frame.LayoutOrder = nextOrder()
		frame.Parent = list
		local hasButton = buttonText ~= nil and onClick ~= nil
		local label = Ui.label(
			frame,
			text,
			UDim2.new(1, if hasButton then -124 else -4, 0, buttonHeight),
			UDim2.fromOffset(0, 0),
			13
		)
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.TextWrapped = true
		label.TextYAlignment = Enum.TextYAlignment.Center
		if hasButton then
			local button =
				Ui.button(frame, buttonText :: string, UDim2.fromOffset(116, buttonHeight - 2), onClick :: () -> ())
			button.Position = UDim2.new(1, -116, 0, 1)
			button.TextWrapped = true
		end
	end

	kit.progress = function(label: string, have: number, need: number)
		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.new(1, -8, 0, 0)
		frame.AutomaticSize = Enum.AutomaticSize.Y
		frame.LayoutOrder = nextOrder()
		frame.Parent = list
		vertical(frame, 2)
		wrapped(frame, label, 12, Ui.Colors.Muted)
		bar(frame, have, need)
	end

	kit.card = function(spec: CardSpec)
		local card = Instance.new("Frame")
		card.Name = "Card"
		card.BackgroundColor3 = Ui.Colors.PanelLight
		card.BackgroundTransparency = 0.2
		card.BorderSizePixel = 0
		card.Size = UDim2.new(1, -8, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.LayoutOrder = nextOrder()
		card.Parent = list
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = card
		if spec.accent then
			local stroke = Instance.new("UIStroke")
			stroke.Color = spec.accent
			stroke.Thickness = 1.5
			stroke.Parent = card
		end
		padding(card, 10, 8)
		vertical(card, 4)
		wrapped(card, spec.title, 14, spec.accent, true).LayoutOrder = 1
		if spec.subtitle then
			wrapped(card, spec.subtitle, 12, Ui.Colors.Muted).LayoutOrder = 2
		end
		local lines: { string } = spec.lines or {}
		for index, line in lines do
			wrapped(card, line, 13).LayoutOrder = 2 + index
		end
		if spec.progress then
			local holder = Instance.new("Frame")
			holder.BackgroundTransparency = 1
			holder.Size = UDim2.new(1, 0, 0, 16)
			holder.LayoutOrder = 100
			holder.Parent = card
			bar(holder, spec.progress.have, spec.progress.need, spec.progress.label)
		end
		if spec.actions and #spec.actions > 0 then
			local actions = Instance.new("Frame")
			actions.BackgroundTransparency = 1
			actions.Size = UDim2.new(1, 0, 0, buttonHeight)
			actions.AutomaticSize = Enum.AutomaticSize.Y
			actions.LayoutOrder = 200
			actions.Parent = card
			local layout = Instance.new("UIGridLayout")
			layout.CellSize = UDim2.fromOffset(150, buttonHeight)
			layout.CellPadding = UDim2.fromOffset(6, 6)
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Parent = actions
			for index, action in spec.actions do
				local button = Ui.button(actions, action.text, UDim2.new(), action.onClick)
				button.LayoutOrder = index
				button.TextWrapped = true
				-- a card is PanelLight, like a button: give the button its own
				-- darker face and an outline so it reads as pressable
				button.BackgroundColor3 = Ui.Colors.Panel
				button.BackgroundTransparency = 0
				local outline = Instance.new("UIStroke")
				outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				outline.Color = spec.accent or Ui.Colors.Muted
				outline.Thickness = 1
				outline.Parent = button
			end
		end
	end

	kit.go = function(text: string, destination: string, section: string?)
		kit.row(text, Text.get("Ui.MenuKit.Go"), function()
			Nav.open(destination, section)
		end)
	end

	kit.empty = function(text: string)
		kit.text(text, true)
	end

	kit.canvas = function(height: number?): Frame
		local frame = Instance.new("Frame")
		frame.Name = "Canvas"
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.new(1, -8, 0, height or 0)
		if height == nil then
			frame.AutomaticSize = Enum.AutomaticSize.Y
		end
		frame.LayoutOrder = nextOrder()
		frame.Parent = list
		return frame
	end

	kit.width = function(): number
		return math.max(200, list.AbsoluteSize.X - 20)
	end

	return kit
end

return MenuKit
