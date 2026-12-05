--!strict
-- 0.48 founder amendment (Home lane): Journal › How it works. One handbook
-- that explains Ghost / Red / Watch, crime, the wanted level, the Arcane
-- Watch, how a run ends and EVERY currency (Shared/Util/HandbookTopics: the
-- real rules and config numbers, never invented). Topics are chips at the
-- top; each topic is cards (comparisons, have / lose chips, where to go).
-- Contextual: Util/Handbook.show(topic) opens the book here on that topic
-- (crime warning, bounty board, gold display). Display only, no requests.
-- Ui048 off: nothing is registered (the inherited book has no such page).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local HandbookTopics = require(Shared.Util.HandbookTopics)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local Nav = require(Util.Nav)
local MenuKit = require(Util.MenuKit)
local MenuPages = require(Util.MenuPages)
local CardGrid = require(Util.CardGrid)
local Handbook = require(Util.Handbook)

local LocalPlayer = Players.LocalPlayer

local HandbookController = {}

local topic = HandbookTopics.First

function HandbookController:Init(_registry) end

local function color(name: string?): Color3?
	if name == "Ghost" then
		return Ui.Colors.Ghost
	elseif name == "Red" then
		return Ui.Colors.Red
	elseif name == "Watch" or name == "Info" then
		return Ui.Colors.Info
	elseif name == "Gold" then
		return Ui.Colors.Gold
	end
	return nil
end

local function say(key: string): string
	return Text.format(key, HandbookTopics.Args)
end

local function goAction(go: HandbookTopics.Go?): { CardGrid.Action }?
	if not go then
		return nil
	end
	return {
		{
			text = Text.get("Ui.Handbook.Open"),
			onClick = function()
				Nav.open(go.destination, go.section)
			end,
		},
	}
end

local function topicCards(cards: { HandbookTopics.Card }): { CardGrid.Card }
	local out: { CardGrid.Card } = {}
	for _, card in cards do
		local chips: { CardGrid.Chip } = {}
		local source: { { key: string, good: boolean? } } = card.chips or {}
		for _, entry in source do
			table.insert(chips, { text = say(entry.key), good = entry.good })
		end
		local lines: { string } = {}
		for _, key in card.lines do
			table.insert(lines, say(key))
		end
		table.insert(out, {
			title = say(card.title),
			badge = if card.badge then say(card.badge) else nil,
			accent = color(card.accent),
			chips = chips,
			lines = lines,
			actions = goAction(card.go),
		})
	end
	return out
end

-- The live value of a currency the client can see (nil = not shown here).
local function liveValue(currency: HandbookTopics.Currency): string?
	local attribute = currency.attribute
	if not attribute then
		return nil
	end
	local value = LocalPlayer:GetAttribute(attribute)
	if type(value) ~= "number" then
		return nil
	end
	return Text.format("Ui.Handbook.YouHave", { value = value })
end

local function currencyCards(): { CardGrid.Card }
	local out: { CardGrid.Card } = {}
	for _, currency in HandbookTopics.Currencies do
		table.insert(out, {
			title = say(currency.name),
			badge = liveValue(currency),
			accent = color(currency.accent),
			subtitle = say(currency.what),
			lines = {
				Text.format("Ui.Handbook.Cur.EarnLabel", { text = say(currency.earn) }),
				Text.format("Ui.Handbook.Cur.SpendLabel", { text = say(currency.spend) }),
				Text.format("Ui.Handbook.Cur.RiskLabel", { text = say(currency.risk) }),
			},
			actions = goAction(currency.go),
		})
	end
	return out
end

local function draw(kit: MenuKit.Kit)
	local asked = Handbook.take()
	if asked then
		topic = asked
	end
	local current = HandbookTopics.ById[topic] or HandbookTopics.ById[HandbookTopics.First]
	local options: { { id: string, text: string } } = {}
	for _, entry in HandbookTopics.Topics do
		table.insert(options, { id = entry.id, text = say(entry.title) })
	end
	CardGrid.tabs(kit.canvas(), options, current.id, function(id: string)
		topic = id
		MenuPages.changed("Handbook")
	end)
	kit.heading(say(current.title))
	kit.text(say(current.summary), true)
	for _, block in current.blocks do
		if block.kind == "text" and block.key then
			kit.text(say(block.key))
		elseif block.kind == "heading" and block.key then
			kit.heading(say(block.key))
		elseif block.kind == "cards" and block.cards then
			CardGrid.render(kit.canvas(), topicCards(block.cards), { minWidth = 220 })
		end
	end
	if current.id == "Currencies" then
		CardGrid.render(kit.canvas(), currencyCards(), { minWidth = 280 })
	end
end

function HandbookController:Start()
	if not FeatureFlags.isEnabled("Ui048") then
		return
	end
	MenuPages.register("Handbook", { draw = draw })
	Handbook.onRequest(function(id: string)
		topic = id
		MenuPages.changed("Handbook")
	end)
	-- balances on the Currencies topic stay live while it is open
	for _, attribute in { "Gold", "CarriedGold", "SigilCredits", "Level", "Rep_Watch" } do
		LocalPlayer:GetAttributeChangedSignal(attribute):Connect(function()
			if topic == "Currencies" then
				MenuPages.changed("Handbook")
			end
		end)
	end
end

return HandbookController
