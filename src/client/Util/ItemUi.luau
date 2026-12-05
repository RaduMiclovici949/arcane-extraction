--!strict
-- Shared item display helpers for every window that lists items.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local PlayerConfig = require(Shared.Config.Player)
local Traits = require(Shared.Config.Traits)
local ItemRules = require(Shared.Util.ItemRules)
local Text = require(Shared.Util.Text)
local Identification = require(Shared.Util.Identification)
local DisplayNames = require(Shared.Util.DisplayNames)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Rarity = require(Shared.Config.Rarity) :: any
local Ui = require(script.Parent.Ui)

local ItemUi = {}

ItemUi.ROW_HEIGHT = 28

export type Action = { text: string, onClick: () -> () }

-- Rarity color of an item (Config/Rarity).
function ItemUi.colorOf(item: any): Color3
	return Ui.rarityColor(ItemRules.rarityOf(item))
end

function ItemUi.name(item: any): string
	if item.u then
		return Identification.name(item) -- 0.47 E OB-E-22: "Unidentified Mythical relic"
	end
	local template = Items[item.id]
	local name = if template then template.displayName else DisplayNames.item(item.id)
	if item.c and template and template.kind == "Valuable" then
		name = `{ItemRules.conditionOf(item)} {name}` -- e.g. "Pristine Pocket Watch"
	end
	if item.bound then
		name ..= " (bound)"
	end
	if item.o == "intro" then -- 0.48 WP01 (ED-0.48-04): the intro bell's origin tag
		name ..= ` · {Text.get("Ui.Prologue.Card.Keepsake")}`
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
		-- 0.47 E closure field kit (Config/FieldKit047)
		if c.effect == "NaturalWard" then
			return Text.format(
				"Ui.ItemUi.Ward",
				{ pct = c.amount, class = c.hazardClass or "", duration = c.duration or 0 }
			)
		elseif c.effect == "NaturalCleanse" then
			return Text.format("Ui.ItemUi.Cleanse", { class = c.hazardClass or "" })
		elseif c.effect == "RouteMark" then
			local duration = if (c.duration or 0) > 0 then `{c.duration}s` else Text.get("Ui.ItemUi.RouteMarkRun")
			return Text.format(
				if c.squad then "Ui.ItemUi.RouteMarkSquad" else "Ui.ItemUi.RouteMark",
				{ duration = duration }
			)
		end
		return if c.effect == "Heal"
			then `heals {c.amount} HP · {c.castTime}s cast`
			else `restores {c.amount} plate · {c.castTime}s cast`
	elseif template.kind == "Tool" and template.siteTool then
		return Text.format("Ui.ItemUi.SiteTool", { name = template.siteTool })
	elseif template.kind == "Spell" then
		return "spell"
	elseif (template.kind == "Wand" or template.kind == "Trinket") and template.trait then
		local trait = Traits[template.trait]
		return if trait then trait.description else ""
	end
	return ""
end

-- 0.48 WP08 / PX06-41 (Ui048): a row coloured by rarity also names the
-- rarity, so rarity never depends on colour alone. Returns nil when the
-- colour is not a rarity colour (tier colours, plain text).
function ItemUi.rarityTag(color: Color3): string?
	for _, id in Rarity.Order do
		if Ui.rarityColor(id) == color then
			return id
		end
	end
	return nil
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
	if typeof(tier) == "Color3" and FeatureFlags.isEnabled("Ui048") then
		local tag = ItemUi.rarityTag(tier)
		if tag and not string.find(text, tag, 1, true) then
			text = `{tag} · {text}`
		end
	end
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
