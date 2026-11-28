--!strict
-- Tiny helpers so every screen looks the same. Placeholder art: swap for a
-- proper UI kit later without touching controller logic.

local Ui = {}

Ui.Colors = table.freeze({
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

-- Rarity-style colors by item tier (1..4)
Ui.TierColors = table.freeze({
	Color3.fromRGB(200, 200, 200),
	Color3.fromRGB(90, 200, 110),
	Color3.fromRGB(80, 150, 255),
	Color3.fromRGB(200, 100, 255),
})

function Ui.screen(name: string, displayOrder: number?): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = displayOrder or 0
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	return gui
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

function Ui.label(parent: Instance, text: string, size: UDim2, position: UDim2?, textSize: number?, color: Color3?): TextLabel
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
	return scroll
end

function Ui.clearRows(list: Instance)
	for _, child in list:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

return Ui
