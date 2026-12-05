--!strict
-- 0.48 founder amendment, Inventory lane (docs/audits/0.48/INVENTORY.md):
-- Spells › Spellbook. Shows, spatially, what you can cast and what you could:
--   * the hotbar: every spell slot (equipped, empty, locked with why)
--   * the inspector: the selected slot or spell (element, tier, cost,
--     cooldown, what it does, mastery rank, how to get it) and its actions
--   * tomes you can study now and replacement tomes (SpellbookSnapshot;
--     RequestStudyTome / RequestReplacementTome, unchanged)
--   * learned spells (with the hotbar and mastery marks) and the spells not
--     learned yet, grouped by how you get them (Config/Spells `source`)
-- On an expedition the Spellbook itself is not loaded (SpellbookService is
-- hub-only): the hotbar and mastery still show, the rest says where it is.
-- Display + intent only. Rules: Shared/Util/InventoryLayout.spellState.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local Spells = require(Shared.Config.Spells)
local SpellTiming = require(Shared.Util.SpellTiming)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlayerConfig = require(Shared.Config.Player)
local Progression03 = require(Shared.Config.Progression03)
local InventoryLayout = require(Shared.Util.InventoryLayout)
local ReleaseGates = require(Shared.Util.ReleaseGates)
local DisplayNames = require(Shared.Util.DisplayNames)
local MenuKit = require(script.Parent.MenuKit)
local Ui = require(script.Parent.Ui)
local Nav = require(script.Parent.Nav)

local SpellScreen = {}

export type State = {
	inventory: any?,
	spellbook: any?,
	mastery: any?,
	selected: string?, -- a spell id, or "slot:<n>" for an empty / locked slot
	changed: () -> (),
	focusItem: (uid: string) -> (), -- open the inventory on this item
}

-- [DEFAULT] (0.48 autonomous design) element colours (display only)
SpellScreen.ElementColors = table.freeze({
	Fire = Color3.fromRGB(255, 130, 70),
	Frost = Color3.fromRGB(120, 200, 255),
	Storm = Color3.fromRGB(190, 170, 255),
	Arcane = Color3.fromRGB(220, 120, 255),
	Shadow = Color3.fromRGB(170, 140, 200),
	Earth = Color3.fromRGB(170, 200, 110),
	Light = Color3.fromRGB(255, 225, 120),
})
local SOURCES = { "Buy", "Research", "Loot" }

local function isTouch(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function elementName(spell: any): string
	return if spell.element then DisplayNames.words(spell.element) else Text.get("Ui.Inventory.Spells.NoElement")
end

local function colorOf(spell: any): Color3
	return (spell and spell.element and SpellScreen.ElementColors[spell.element]) or Ui.Colors.Text
end

local function spellOfItem(item: any): string?
	local template = type(item) == "table" and Items[item.id] or nil
	return template and template.spellId
end

-- Spell id -> equipped slot index, tome held (uid), studyable, learned.
type Facts = {
	slotOf: { [string]: number },
	equipped: { [string]: boolean },
	held: { [string]: string }, -- spell id -> a tome uid you hold (stash first)
	studyable: { [string]: { uid: string, name: string } },
	learned: { [string]: boolean }?,
	offers: { [string]: any },
	mastery: { [string]: number }?,
}

local function facts(state: State): Facts
	local inv = state.inventory or {}
	local out: Facts = { slotOf = {}, equipped = {}, held = {}, studyable = {}, learned = nil, offers = {} }
	for index, item in (inv.equipped and inv.equipped.Spells) or {} do
		local spellId = spellOfItem(item)
		if spellId then
			out.slotOf[spellId] = out.slotOf[spellId] or index
			out.equipped[spellId] = true
		end
	end
	for _, list in { inv.stash or {}, inv.packed or {}, inv.carried or {} } do
		for _, item in list do
			local spellId = spellOfItem(item)
			if spellId and not out.held[spellId] then
				out.held[spellId] = item.uid
			end
		end
	end
	local book = state.spellbook
	if book then
		local learned: { [string]: boolean } = {}
		for _, spellId in book.learned or {} do
			learned[spellId] = true
		end
		out.learned = learned
		for _, tome in book.studyable or {} do
			out.studyable[tome.spellId] = tome
		end
		for _, offer in book.offers or {} do
			out.offers[offer.spellId] = offer
		end
	end
	local mastery = state.mastery
	if mastery and mastery.enabled then
		out.mastery = mastery.xp or {}
	end
	return out
end

local function stateOf(spellId: string, f: Facts): InventoryLayout.SpellState
	local studyable: { [string]: boolean } = {}
	for id in f.studyable do
		studyable[id] = true
	end
	local held: { [string]: boolean } = {}
	for id in f.held do
		held[id] = true
	end
	return InventoryLayout.spellState(spellId, {
		equipped = f.equipped,
		learned = f.learned,
		held = held,
		studyable = studyable,
		mastery = f.mastery,
	})
end

local function choose(state: State, key: string)
	state.selected = if state.selected == key then nil else key
	state.changed()
end

---------------------------------------------------------------------------
-- Tiles
---------------------------------------------------------------------------

local function tile(
	parent: Instance,
	order: number,
	title: string,
	subtitle: string,
	accent: Color3,
	selected: boolean,
	dim: boolean,
	onClick: () -> ()
): TextButton
	local button = Ui.button(parent, "", UDim2.new(), onClick)
	button.LayoutOrder = order
	button.BackgroundColor3 = if dim then Ui.Colors.Panel else Ui.Colors.PanelLight
	button.Name = title
	local name = Ui.label(button, title, UDim2.new(1, -12, 0, 18), UDim2.fromOffset(6, 4), 13, accent)
	name.Font = Enum.Font.GothamBold
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.TextTransparency = if dim then 0.35 else 0
	local sub = Ui.label(button, subtitle, UDim2.new(1, -12, 1, -26), UDim2.fromOffset(6, 22), 11, Ui.Colors.Muted)
	sub.TextYAlignment = Enum.TextYAlignment.Top
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	local outline = Instance.new("Frame")
	outline.Name = "Outline"
	outline.BackgroundTransparency = 1
	outline.Size = UDim2.fromScale(1, 1)
	outline.Parent = button
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = outline
	local stroke = Instance.new("UIStroke")
	stroke.Color = if selected then Ui.Colors.Gold else accent
	stroke.Thickness = if selected then 3 else 1
	stroke.Transparency = if selected then 0 else 0.4
	stroke.Parent = outline
	return button
end

local function tileGrid(kit: MenuKit.Kit, touch: boolean): Frame
	local canvas = kit.canvas(nil)
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(if touch then 170 else 156, if touch then 62 else 56)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = canvas
	return canvas
end

local function rankName(rank: number): string
	return Progression03.MasteryNames[rank] or ""
end

local function spellSubtitle(spell: any, s: InventoryLayout.SpellState, f: Facts, spellId: string): string
	local parts: { string } = {}
	if f.slotOf[spellId] then
		table.insert(parts, Text.format("Ui.Inventory.Spells.OnSlot", { index = f.slotOf[spellId] }))
	elseif s.state == "Studyable" then
		table.insert(parts, Text.get("Ui.Inventory.Spells.CanStudy"))
	elseif s.state == "Held" then
		table.insert(parts, Text.get("Ui.Inventory.Spells.TomeHeld"))
	else
		table.insert(
			parts,
			Text.format("Ui.Inventory.Spells.ElementTier", {
				element = elementName(spell),
				tier = spell.tier,
			})
		)
	end
	if f.mastery and s.mastered then
		table.insert(parts, rankName(s.rank))
	end
	return table.concat(parts, " · ")
end

---------------------------------------------------------------------------
-- Hotbar
---------------------------------------------------------------------------

local function hotbar(kit: MenuKit.Kit, state: State, f: Facts, touch: boolean)
	local inv = state.inventory or {}
	local unlocked = inv.spellSlots or PlayerConfig.BaseSpellSlots
	local slots = InventoryLayout.spellSlots(inv.equipped, unlocked)
	kit.heading(Text.format("Ui.Inventory.Spells.Hotbar", { open = unlocked, max = #slots }))
	local canvas = tileGrid(kit, touch)
	for index, slot in slots do
		local spellId = spellOfItem(slot.item)
		local spell = spellId and (Spells :: any)[spellId]
		local key = if spellId then spellId else `slot:{index}`
		local title = Text.format("Ui.Inventory.SpellSlot", { index = index })
		local subtitle
		if spell then
			title = `{index}  {DisplayNames.spell(spellId)}`
			subtitle = spellSubtitle(spell, stateOf(spellId :: string, f), f, spellId :: string)
		elseif slot.state == "Locked" then
			subtitle = Text.get(
				if slot.lock == "Research"
					then "Ui.Inventory.Spells.LockedResearch"
					else "Ui.Inventory.Spells.LockedPaid"
			)
		else
			subtitle = Text.get("Ui.Inventory.Spells.EmptySlot")
		end
		tile(
			canvas,
			index,
			title,
			subtitle,
			if spell then colorOf(spell) else Ui.Colors.Muted,
			state.selected == key,
			slot.state == "Locked",
			function()
				choose(state, key)
			end
		)
	end
end

---------------------------------------------------------------------------
-- Inspector
---------------------------------------------------------------------------

local function sourceText(spell: any): string
	local source = spell.source
	if source == "Buy" or source == "Research" or source == "Loot" then
		return Text.get(`Ui.Inventory.Spells.How.{source}`)
	end
	return Text.get("Ui.Inventory.Spells.How.Other")
end

local function masteryLine(f: Facts, spellId: string): string?
	if not f.mastery then
		return nil
	end
	local xp = tonumber(f.mastery[spellId]) or 0
	local rank = InventoryLayout.masteryRank(xp)
	local nextNeed = Progression03.MasteryRanks[rank + 1]
	if nextNeed then
		return Text.format("Ui.Inventory.Spells.Mastery", {
			rank = rankName(rank),
			xp = xp,
			nextRank = rankName(rank + 1),
			need = nextNeed,
		})
	end
	return Text.format("Ui.Inventory.Spells.MasteryMax", { rank = rankName(rank), xp = xp })
end

local function spellCard(kit: MenuKit.Kit, state: State, f: Facts, spellId: string)
	local spell = (Spells :: any)[spellId]
	if not spell then
		return
	end
	local s = stateOf(spellId, f)
	local lines: { string } = {
		Text.format("Ui.Inventory.Spells.Facts", {
			element = elementName(spell),
			tier = spell.tier,
			mana = SpellTiming.manaCost(spell, FeatureFlags.isEnabled("CombatModel")), -- 0.49 F6
			cooldown = SpellTiming.cooldown(spell, FeatureFlags.isEnabled("CombatModel")),
		}),
		spell.description,
		Text.get(`Ui.Inventory.Spells.State.{s.state}`),
	}
	if s.state == "Locked" or s.state == "Unknown" or s.state == "Held" then
		table.insert(lines, sourceText(spell))
	end
	local mastery = masteryLine(f, spellId)
	if mastery then
		table.insert(lines, mastery)
	end
	local actions: { MenuKit.CardAction } = {}
	local tome = f.studyable[spellId]
	if tome then
		table.insert(actions, {
			text = Text.get("Ui.Inventory.Spells.Study"),
			onClick = function()
				Net.get("RequestStudyTome"):FireServer(tome.uid)
			end,
		})
	end
	local held = f.held[spellId]
	if held and not f.equipped[spellId] then
		table.insert(actions, {
			text = Text.get("Ui.Inventory.Spells.EquipTome"),
			onClick = function()
				state.focusItem(held)
			end,
		})
	end
	local offer = f.offers[spellId]
	if offer and not held then
		table.insert(actions, {
			text = Text.format("Ui.Inventory.Spells.BuyReplacement", { price = offer.price }),
			onClick = function()
				Net.get("RequestReplacementTome"):FireServer(offer.spellId)
			end,
		})
	end
	if f.mastery and (tonumber(f.mastery[spellId]) or 0) > 0 then
		table.insert(actions, {
			text = Text.get("Ui.Inventory.Spells.MasteryChoices"),
			onClick = function()
				Nav.open("Spells", "Mastery")
			end,
		})
	end
	if s.state == "Locked" then
		table.insert(actions, {
			text = Text.get("Ui.Inventory.Spells.WorkToward"),
			onClick = function()
				Nav.open("Journal", "Goals")
			end,
		})
	end
	kit.card({
		title = DisplayNames.spell(spellId),
		subtitle = if f.slotOf[spellId]
			then Text.format("Ui.Inventory.Spells.OnSlot", { index = f.slotOf[spellId] })
			else nil,
		lines = lines,
		actions = actions,
		accent = colorOf(spell),
	})
end

local function slotCard(kit: MenuKit.Kit, state: State, index: number)
	local inv = state.inventory or {}
	local unlocked = inv.spellSlots or PlayerConfig.BaseSpellSlots
	if index > unlocked then
		local lock, research = InventoryLayout.lockReason(index)
		kit.card({
			title = Text.format("Ui.Inventory.Locked.Title", { index = index }),
			lines = {
				if lock == "Research"
					then Text.format("Ui.Inventory.Locked.Research", { research = research or "" })
					else Text.get("Ui.Inventory.Locked.Entitlement"),
			},
			accent = Ui.Colors.Muted,
		})
		return
	end
	kit.card({
		title = Text.format("Ui.Inventory.EmptySpell", { index = index }),
		lines = { Text.get("Ui.Inventory.SlotHow.Spell") },
		actions = {
			{
				text = Text.get("Ui.Inventory.Spells.OpenInventory"),
				onClick = function()
					Nav.open("Items", "Inventory")
				end,
			},
		},
		accent = Ui.Colors.Gold,
	})
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local function sortedSpells(filter: (spellId: string, spell: any) -> boolean): { string }
	local out: { string } = {}
	for spellId, spell in Spells :: any do
		if filter(spellId, spell) then
			table.insert(out, spellId)
		end
	end
	table.sort(out, function(a, b)
		local sa, sb = (Spells :: any)[a], (Spells :: any)[b]
		if sa.tier ~= sb.tier then
			return sa.tier < sb.tier
		end
		return sa.displayName < sb.displayName
	end)
	return out
end

local function listed(spellId: string, spell: any): boolean
	return spell.source ~= "Issued" and spell.kind ~= "Police" and ReleaseGates.spellLive(spellId)
end

function SpellScreen.draw(kit: MenuKit.Kit, state: State)
	local touch = isTouch()
	local f = facts(state)
	kit.text(Text.get("Ui.Spells.How"), true)
	hotbar(kit, state, f, touch)
	-- the inspector of the selected slot or spell
	local selected = state.selected
	if selected then
		local slotIndex = string.match(selected, "^slot:(%d+)$")
		if slotIndex then
			slotCard(kit, state, tonumber(slotIndex) or 1)
		else
			spellCard(kit, state, f, selected)
		end
	else
		kit.text(Text.get("Ui.Inventory.Spells.InspectHow"), true)
	end
	local book = state.spellbook
	if not book then
		kit.heading(Text.get("Ui.Inventory.Spells.BookTitle"))
		kit.empty(Text.get("Ui.Inventory.Spells.BookAway"))
		return
	end
	-- study now / replacement tomes
	if #(book.studyable or {}) > 0 then
		kit.heading(Text.get("Ui.Spells.Study"))
		kit.text(Text.get("Ui.Inventory.Spells.StudyHow"), true)
		for _, tome in book.studyable do
			kit.card({
				title = tome.name,
				lines = { (Spells :: any)[tome.spellId] and (Spells :: any)[tome.spellId].description or "" },
				actions = {
					{
						text = Text.get("Ui.Inventory.Spells.Study"),
						onClick = function()
							Net.get("RequestStudyTome"):FireServer(tome.uid)
						end,
					},
				},
				accent = colorOf((Spells :: any)[tome.spellId]),
			})
		end
	end
	if #(book.offers or {}) > 0 then
		kit.heading(Text.get("Ui.Spells.Replacements"))
		kit.text(Text.get("Ui.Spells.ReplacementsHow"), true)
		for _, offer in book.offers do
			kit.row(
				Text.format("Ui.Menu.ReplacementTomeGold", { name = offer.name, price = offer.price }),
				Text.get("Ui.Menu.Buy"),
				function()
					Net.get("RequestReplacementTome"):FireServer(offer.spellId)
				end
			)
		end
	end
	-- learned spells
	local learned = sortedSpells(function(spellId: string)
		return f.learned ~= nil and f.learned[spellId] == true
	end)
	kit.heading(Text.format("Ui.Spells.Learned", { n = #learned }))
	if #learned == 0 then
		kit.empty(Text.get("Ui.Spells.LearnedNone"))
	else
		local canvas = tileGrid(kit, touch)
		for order, spellId in learned do
			local spell = (Spells :: any)[spellId]
			local s = stateOf(spellId, f)
			tile(
				canvas,
				order,
				DisplayNames.spell(spellId),
				spellSubtitle(spell, s, f, spellId),
				colorOf(spell),
				state.selected == spellId,
				false,
				function()
					choose(state, spellId)
				end
			)
		end
	end
	-- not learned yet, by how you get them
	kit.heading(Text.get("Ui.Inventory.Spells.NotYet"))
	kit.text(Text.get("Ui.Spells.GetMoreHow"), true)
	for _, source in SOURCES do
		local list = sortedSpells(function(spellId: string, spell: any)
			return spell.source == source
				and listed(spellId, spell)
				and not (f.learned and f.learned[spellId])
				and not f.equipped[spellId]
		end)
		if #list > 0 then
			kit.text(Text.format("Ui.Inventory.Spells.SourceGroup", {
				how = Text.get(`Ui.Inventory.Spells.How.{source}`),
				count = #list,
			}))
			local canvas = tileGrid(kit, touch)
			for order, spellId in list do
				local spell = (Spells :: any)[spellId]
				local s = stateOf(spellId, f)
				tile(
					canvas,
					order,
					DisplayNames.spell(spellId),
					spellSubtitle(spell, s, f, spellId),
					colorOf(spell),
					state.selected == spellId,
					s.state == "Locked",
					function()
						choose(state, spellId)
					end
				)
			end
		end
	end
	kit.go(Text.get("Ui.Spells.PinSpell"), "Journal", "Goals")
end

return SpellScreen
