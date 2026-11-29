--!strict
-- Shared item display helpers for every window that lists items.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local PlayerConfig = require(Shared.Config.Player)
local Traits = require(Shared.Config.Traits)
local Rarity = require(Shared.Config.Rarity)
local ItemRules = require(Shared.Util.ItemRules)
local Ui = require(script.Parent.Ui)

local ItemUi = {}

ItemUi.ROW_HEIGHT = 28

export type Action = { text: string, onClick: () -> () }

-- Rarity color of an item (Config/Rarity).
function ItemUi.colorOf(item: any): Color3
	return Rarity.Colors[ItemRules.rarityOf(item)] or Color3.new(1, 1, 1)
end

function ItemUi.name(item: any): string
	local template = Items[item.id]
	local name = if template then template.displayName else item.id
	if item.c and template and template.kind == "Valuable" then
		name = `{ItemRules.conditionOf(item)} {name}` -- e.g. "Pristine Pocket Watch"
	end
	if item.bound then
		name ..= " (bound)"
	end
	return name
end

-- One-line stat summary for a template ("2 plate(s) · 50 HP", ...).
function ItemUi.detail(templateId: string): string
	local template = Items[templateId]
	if not template then
		return ""
	end
	if template.kind == "Armor" and template.plates then
		local trait = template.trait and Traits[template.trait]
		local text = `{template.plates} plate(s) · {template.plates * PlayerConfig.PlateHealth} HP`
		return if trait then `{text} · {trait.description}` else text
	elseif template.kind == "Bag" and template.bagSlots then
		return `+{template.bagSlots} carry slots`
	elseif template.kind == "Consumable" and template.consumable then
		local c = template.consumable
		return if c.effect == "Heal"
			then `heals {c.amount} HP · {c.castTime}s cast`
			else `restores {c.amount} plate · {c.castTime}s cast`
	elseif template.kind == "Spell" then
		return "spell"
	elseif (template.kind == "Wand" or template.kind == "Trinket") and template.trait then
		local trait = Traits[template.trait]
		return if trait then trait.description else ""
	end
	return ""
end

-- A row: colored text on the left, action buttons on the right.
function ItemUi.row(
	list: Instance,
	order: number,
	text: string,
	tier: number | Color3, -- tier number (tier colors) or a color (rarity)
	actions: { Action },
	buttonWidth: number?
): Frame
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, ItemUi.ROW_HEIGHT)
	row.BackgroundColor3 = Ui.Colors.PanelLight
	row.BorderSizePixel = 0
	row.LayoutOrder = order
	row.Parent = list
	Instance.new("UICorner").Parent = row

	local width = buttonWidth or 58
	local nameLabel = Ui.label(
		row,
		text,
		UDim2.new(1, -(#actions * (width + 4)) - 12, 1, 0),
		UDim2.fromOffset(8, 0),
		13,
		if typeof(tier) == "Color3" then tier else Ui.TierColors[tier :: number] or Ui.Colors.Text
	)
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.TextWrapped = false
	for i, action in actions do
		local button = Ui.button(row, action.text, UDim2.fromOffset(width, ItemUi.ROW_HEIGHT - 6), action.onClick)
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -4 - (i - 1) * (width + 4), 0.5, 0)
		button.TextSize = 11
	end
	return row
end

function ItemUi.header(parent: Instance, text: string, x: number, y: number, width: number): TextLabel
	local label = Ui.label(parent, text, UDim2.fromOffset(width, 22), UDim2.fromOffset(x, y), 16)
	label.Font = Enum.Font.GothamBold
	return label
end

return ItemUi
