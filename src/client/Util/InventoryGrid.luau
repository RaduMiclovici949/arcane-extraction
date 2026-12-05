--!strict
-- 0.48 founder amendment, Inventory lane: draws an item grid laid out by
-- Shared/Util/InventoryLayout.pack (a two-slot item spans two cells). Each
-- cell is a button: rarity outline, short name, a corner mark for bound /
-- cursed / unidentified / locked, and a bottom strip coloured by what death
-- or arrest would do (the legend explains it; the inspector says it in words).
-- The selected cell gets a thicker outline (never colour alone). Display +
-- intent only: a click calls `onSelect(item)`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InventoryLayout = require(Shared.Util.InventoryLayout)
local ItemRules = require(Shared.Util.ItemRules)
local Ui = require(script.Parent.Ui)
local ItemUi = require(script.Parent.ItemUi)

local InventoryGrid = {}

export type Options = {
	cell: number, -- px
	gap: number, -- px
	selectedUid: string?,
	-- the bottom strip colour of an item (nil = none)
	levelOf: ((item: any) -> string?)?,
	-- a short corner mark ("?" unidentified, ...) or nil
	markOf: ((item: any) -> string?)?,
	onSelect: (item: any) -> (),
	name: string, -- holder name (keeps gamepad re-selection stable)
}

-- Colours of InventoryLayout.fate levels (the legend uses the same table).
InventoryGrid.LevelColors = table.freeze({
	Safe = Color3.fromRGB(90, 200, 120),
	Guarded = Color3.fromRGB(255, 205, 80),
	AtRisk = Color3.fromRGB(255, 90, 90),
	Free = Color3.fromRGB(160, 160, 185),
	Insured = Color3.fromRGB(120, 180, 255),
	Pending = Color3.fromRGB(200, 160, 255),
})

-- Height in px of a grid with `rows` rows.
function InventoryGrid.height(rows: number, options: { cell: number, gap: number }): number
	return math.max(1, rows) * (options.cell + options.gap)
end

-- How many cells of `cell` px (+ gap) fit in `width` px.
function InventoryGrid.columns(width: number, cell: number, gap: number): number
	return math.max(2, math.floor((width + gap) / (cell + gap)))
end

local function short(name: string): string
	if #name <= 22 then
		return name
	end
	return string.sub(name, 1, 20) .. "…"
end

-- Draws `grid` into `parent` (positions from (0, 0)).
function InventoryGrid.draw(parent: GuiObject, grid: InventoryLayout.Grid, options: Options)
	local holder = Instance.new("Frame")
	holder.Name = options.name
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.new(1, 0, 0, InventoryGrid.height(grid.rows, options))
	holder.Parent = parent
	local step = options.cell + options.gap
	for _, cell in grid.cells do
		local x = (cell.col - 1) * step
		local y = (cell.row - 1) * step
		local width = cell.w * options.cell + (cell.w - 1) * options.gap
		if cell.kind == "empty" then
			local empty = Instance.new("Frame")
			empty.Name = "Empty"
			empty.BackgroundColor3 = Ui.Colors.Panel
			empty.BackgroundTransparency = 0.45
			empty.BorderSizePixel = 0
			empty.Size = UDim2.fromOffset(width, options.cell)
			empty.Position = UDim2.fromOffset(x, y)
			empty.Parent = holder
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 6)
			corner.Parent = empty
			continue
		end
		local item = cell.item :: any
		local selected = options.selectedUid ~= nil and item.uid == options.selectedUid
		local button = Ui.button(holder, short(ItemUi.name(item)), UDim2.fromOffset(width, options.cell), function()
			options.onSelect(item)
		end)
		button.Position = UDim2.fromOffset(x, y)
		button.Font = Enum.Font.GothamMedium
		button.TextSize = if options.cell >= 56 then 11 else 10
		button.TextWrapped = true
		button.TextTruncate = Enum.TextTruncate.AtEnd
		button.TextYAlignment = Enum.TextYAlignment.Center
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 3)
		pad.PaddingRight = UDim.new(0, 3)
		pad.PaddingBottom = UDim.new(0, 5)
		pad.Parent = button
		-- the rarity outline lives on an inner frame: the button keeps its own
		-- selection stroke (Ui.clipSelection)
		local outline = Instance.new("Frame")
		outline.Name = "Rarity"
		outline.BackgroundTransparency = 1
		outline.Size = UDim2.new(1, 6, 1, 5)
		outline.Position = UDim2.fromOffset(-3, 0)
		outline.Parent = button
		local outlineCorner = Instance.new("UICorner")
		outlineCorner.CornerRadius = UDim.new(0, 6)
		outlineCorner.Parent = outline
		local stroke = Instance.new("UIStroke")
		stroke.Color = if selected then Ui.Colors.Gold else Ui.rarityColor(ItemRules.rarityOf(item))
		stroke.Thickness = if selected then 3 else 1.5
		stroke.Parent = outline
		local level = options.levelOf and options.levelOf(item)
		if level then
			local strip = Instance.new("Frame")
			strip.Name = "Risk"
			strip.BorderSizePixel = 0
			strip.BackgroundColor3 = InventoryGrid.LevelColors[level] or Ui.Colors.Muted
			strip.Size = UDim2.new(1, 0, 0, 4)
			strip.Position = UDim2.new(0, -3, 1, 1)
			strip.Parent = button
		end
		local mark = options.markOf and options.markOf(item)
		if mark then
			local badge = Ui.label(button, mark, UDim2.fromOffset(14, 14), UDim2.new(1, -11, 0, 0), 11, Ui.Colors.Gold)
			badge.Name = "Mark"
			badge.Font = Enum.Font.GothamBold
			badge.TextXAlignment = Enum.TextXAlignment.Center
		end
	end
end

return InventoryGrid
