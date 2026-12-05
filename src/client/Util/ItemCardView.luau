--!strict
-- 0.48 WP06 item card presentation (flag Loot048; docs/audits/0.48/LOOT.md).
-- Display + intent only. Turns Shared/Util/ItemCard projections into text,
-- keeps the owner facts a card needs (FavoriteService marks, the Spellbook's
-- learned spells, the Grimoire entries) and draws the confirmation for
-- irreversible actions (PX02-53, PX04-51 / 56). Every fact comes from the
-- server; this module invents none.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ItemCard = require(Shared.Util.ItemCard)
local Rarity = require(Shared.Config.Rarity)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local GrimoireState = require(script.Parent.GrimoireState)
local Ui = require(script.Parent.Ui)

local ItemCardView = {}

local favorites: { [string]: boolean } = {}
local learned: { [string]: boolean } = {}
local listeners: { () -> () } = {}
local asked = false

function ItemCardView.enabled(): boolean
	return FeatureFlags.isEnabled("Loot048")
end

local function changed()
	for _, listener in listeners do
		task.spawn(listener)
	end
end

Net.get("FavoriteSnapshot").OnClientEvent:Connect(function(snapshot: any)
	if type(snapshot) ~= "table" or type(snapshot.keys) ~= "table" then
		return
	end
	table.clear(favorites)
	for _, key in snapshot.keys do
		if type(key) == "string" then
			favorites[key] = true
		end
	end
	changed()
end)
Net.get("SpellbookSnapshot").OnClientEvent:Connect(function(snapshot: any)
	if type(snapshot) ~= "table" or type(snapshot.learned) ~= "table" then
		return
	end
	table.clear(learned)
	for _, spellId in snapshot.learned do
		if type(spellId) == "string" then
			learned[spellId] = true
		end
	end
end)

-- Runs `callback` when the favorite marks change.
function ItemCardView.onChanged(callback: () -> ())
	table.insert(listeners, callback)
end

function ItemCardView.favorites(): { [string]: boolean }
	if not asked and ItemCardView.enabled() then
		asked = true
		Net.get("RequestFavorite"):FireServer()
	end
	return favorites
end

function ItemCardView.isFavorite(item: any): boolean
	return item.fav == true or favorites[item.uid] == true
end

-- Intent: mark / unmark (the server checks ownership and the limit).
function ItemCardView.setFavorite(item: any, on: boolean)
	Net.get("RequestFavorite"):FireServer(item.uid, on)
end

-- The card context from an InventorySnapshot (what the client already has).
function ItemCardView.ctx(snapshot: any?, location: ItemCard.Location?): ItemCard.Ctx
	local lists: { { any } } = {}
	if snapshot then
		table.insert(lists, snapshot.stash or {})
		table.insert(lists, snapshot.packed or {})
	end
	return {
		location = location,
		inRun = snapshot ~= nil and snapshot.inRun == true,
		favorites = ItemCardView.favorites(),
		learned = learned,
		grimoire = GrimoireState.entries(),
		held = ItemCard.heldCounts(lists),
	}
end

local function line(entry: ItemCard.Line): string
	return Text.format(entry.key, entry.args or {})
end

-- The simple card: identity, rarity, purpose, custody and risk first (PX02-48).
function ItemCardView.basicText(item: any, ctx: ItemCard.Ctx): string
	local card = ItemCard.basic(item, ctx)
	local parts = {
		Text.format("Loot.Card.Header", {
			name = card.name,
			rarity = card.rarity,
			purpose = Text.get(`Loot.Purpose.{card.purpose}`),
		}),
		Text.format("Loot.Card.Custody", {
			where = Text.get(`Loot.Where.{card.location}`),
			risk = Text.get(`Loot.Risk.{card.risk}`),
		}),
	}
	local badges: { string } = {}
	for _, key in card.badges do
		table.insert(badges, Text.get(key))
	end
	if #badges > 0 then
		table.insert(parts, table.concat(badges, " · "))
	end
	if card.unknown then
		table.insert(parts, Text.get("Loot.Card.AppraiseHint"))
	end
	return table.concat(parts, "\n")
end

-- Advanced details on demand (PX02-49..52, PX04-03..10 / 28 / 44).
function ItemCardView.advancedText(item: any, ctx: ItemCard.Ctx): string
	local details = ItemCard.advanced(item, ctx)
	if details.hidden then
		return Text.get("Loot.Card.Hidden")
	end
	local parts: { string } = {}
	for _, entry in details.stats do
		table.insert(parts, line(entry))
	end
	for _, entry in details.modifiers do
		table.insert(parts, line(entry))
	end
	if details.condition then
		table.insert(parts, Text.format("Loot.Card.Condition", { condition = details.condition }))
	end
	if details.origin then
		table.insert(parts, Text.format("Loot.Card.Origin", { origin = details.origin }))
	end
	if #details.uses > 0 then
		table.insert(parts, Text.format("Loot.Card.Uses", { uses = table.concat(details.uses, ", ") }))
	end
	for _, collection in details.collections do
		table.insert(
			parts,
			Text.format(
				if collection.recorded then "Loot.Card.CollectionRecorded" else "Loot.Card.CollectionNew",
				{ name = collection.name }
			)
		)
	end
	if details.duplicates > 0 then
		table.insert(parts, Text.format("Loot.Card.Duplicates", { count = details.duplicates }))
	end
	local reasons: { string } = {}
	for _, key in details.reasons do
		table.insert(reasons, Text.get(key))
	end
	if #reasons > 0 then
		table.insert(parts, Text.format("Loot.Card.Reasons", { reasons = table.concat(reasons, ", ") }))
	end
	for _, entry in details.provenance do
		table.insert(parts, entry)
	end
	return table.concat(parts, "\n")
end

-- Equipment trade-offs beyond gear score (PX02-50).
function ItemCardView.compareLines(current: any?, candidate: any): { string }
	local out: { string } = {}
	for _, entry in ItemCard.compare(current, candidate) do
		table.insert(out, line(entry))
	end
	return out
end

-- The secondary filter cycle (PX02-54): purposes, rarities, tiers, collections.
export type FilterOption = { label: string, filter: ItemCard.Filter? }
function ItemCardView.filterOptions(): { FilterOption }
	local options: { FilterOption } = { { label = Text.get("Loot.Filter.Any"), filter = nil } }
	for _, purpose in ItemCard.Purposes do
		table.insert(options, { label = Text.get(`Loot.Purpose.{purpose}`), filter = { purpose = purpose } })
	end
	for _, rarity in Rarity.Order do
		table.insert(options, { label = rarity, filter = { rarity = rarity } })
	end
	for tier = 1, 4 do
		table.insert(options, { label = Text.format("Loot.Filter.Tier", { tier = tier }), filter = { tier = tier } })
	end
	table.insert(options, { label = Text.get("Loot.Filter.InCollection"), filter = { collection = "Member" } })
	table.insert(options, { label = Text.get("Loot.Filter.NewForCollection"), filter = { collection = "Missing" } })
	return options
end

-- Confirms an irreversible action when the card has warnings (PX02-53,
-- PX04-51 / 56); runs `proceed` at once when it has none (no redundant
-- confirmation, §19). The preview lists the action, the warnings and that
-- it can't be undone.
function ItemCardView.confirm(parent: Instance, item: any, action: string, ctx: ItemCard.Ctx, proceed: () -> ())
	local warnings: { string } = if ItemCardView.enabled() then ItemCard.warnings(item, action, ctx) else {}
	if #warnings == 0 then
		proceed()
		return
	end
	local panel = Ui.panel(parent, UDim2.fromOffset(320, 190), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	panel.ZIndex = 40
	local lines = {
		Text.format(
			"Loot.Confirm.Title",
			{ action = Text.get(`Loot.Action.{action}`), name = ItemCard.basic(item, ctx).name }
		),
	}
	for _, key in warnings do
		table.insert(lines, "• " .. Text.get(key))
	end
	table.insert(lines, Text.get("Loot.Confirm.Irreversible"))
	local label = Ui.label(panel, table.concat(lines, "\n"), UDim2.new(1, -16, 1, -54), UDim2.fromOffset(8, 6), 13)
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.ZIndex = 41
	local yes = Ui.button(panel, Text.get("Loot.Confirm.Yes"), UDim2.fromOffset(140, 30), function()
		panel:Destroy()
		proceed()
	end, Ui.Colors.Bad)
	yes.Position = UDim2.new(0, 8, 1, -38)
	yes.ZIndex = 41
	local no = Ui.button(panel, Text.get("Loot.Confirm.No"), UDim2.fromOffset(140, 30), function()
		panel:Destroy()
	end)
	no.Position = UDim2.new(1, -148, 1, -38)
	no.ZIndex = 41
end

return ItemCardView
