--!strict
-- Spell knowledge (0.3 A10, M5.23, FB.22; built in 0.46). Pure rules over a
-- save; the owner of `data.Spellbook` is SpellbookService.
--
-- A spell becomes known (learned) through research (Research.Done holds the
-- spell id), a first successful extraction with its tome, or explicit hub
-- learning (equipping the tome in a safe hub). Never from a loot preview.
-- Knowledge is permanent: death and Ascension never remove it; only the
-- equippable tome is at risk.
-- A lost tome of a learned ORDINARY spell (source Buy or Research) can be
-- replaced at a fixed tier price (25 / 75 / 200 / 600 gold, never free).
-- Rare spells (Loot) and issued police spells are single-use: no replacement.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Spells = require(ReplicatedStorage.Shared.Config.Spells)

local Spellbook = {}

Spellbook.ReplacementPrice = table.freeze({ 25, 75, 200, 600 })

export type Offer = { spellId: string, templateId: string, price: number, name: string }

-- "Spell_FrostBolt" -> "FrostBolt" (only for real spells).
function Spellbook.spellOf(templateId: string): string?
	local id = string.match(templateId, "^Spell_(.+)$")
	if id and (Spells :: any)[id] then
		return id
	end
	return nil
end

function Spellbook.replaceable(spellId: string): boolean
	local spell = (Spells :: any)[spellId]
	return spell ~= nil and (spell.source == "Buy" or spell.source == "Research")
end

function Spellbook.price(spellId: string): number?
	local spell = (Spells :: any)[spellId]
	if not spell or not Spellbook.replaceable(spellId) then
		return nil
	end
	return Spellbook.ReplacementPrice[spell.tier]
end

local function book(data: any): { [string]: number }
	if type(data.Spellbook) ~= "table" then
		data.Spellbook = { Learned = {} }
	end
	if type(data.Spellbook.Learned) ~= "table" then
		data.Spellbook.Learned = {}
	end
	return data.Spellbook.Learned
end

-- Marks a spell learned (first time wins; returns true if it was new).
function Spellbook.learn(data: any, spellId: string, at: number): boolean
	if not (Spells :: any)[spellId] then
		return false
	end
	local learned = book(data)
	if learned[spellId] then
		return false
	end
	learned[spellId] = at
	return true
end

function Spellbook.isLearned(data: any, spellId: string): boolean
	if
		type(data.Spellbook) == "table"
		and type(data.Spellbook.Learned) == "table"
		and data.Spellbook.Learned[spellId]
	then
		return true
	end
	local research = type(data.Research) == "table" and data.Research.Done
	return type(research) == "table" and table.find(research, spellId) ~= nil
end

-- Spell ids of every tome the player holds anywhere (stash, equipped, packed,
-- run bag, pouch, Eternal Vault, house chests, market escrow).
function Spellbook.owned(data: any): { [string]: boolean }
	local out: { [string]: boolean } = {}
	local function scan(list: any)
		if type(list) ~= "table" then
			return
		end
		for _, item in list do
			if type(item) == "table" and type(item.id) == "string" then
				local id = Spellbook.spellOf(item.id)
				if id then
					out[id] = true
				end
			end
		end
	end
	scan(data.Stash)
	scan(data.Packed)
	if type(data.Equipped) == "table" then
		scan(data.Equipped.Spells)
	end
	if type(data.Run) == "table" then
		scan(data.Run.Carried)
	end
	if type(data.Storage) == "table" then
		scan(data.Storage.Pouch)
		scan(data.Storage.Eternal)
	end
	if type(data.Property) == "table" and type(data.Property.Chests) == "table" then
		for _, chest in data.Property.Chests do
			scan(chest)
		end
	end
	if type(data.Trades) == "table" then
		scan(data.Trades.Escrow)
	end
	return out
end

-- Replacement offers: learned, ordinary, and no copy held anywhere.
function Spellbook.offers(data: any): { Offer }
	local owned = Spellbook.owned(data)
	local out: { Offer } = {}
	for spellId, spell in Spells :: any do
		if not owned[spellId] and Spellbook.isLearned(data, spellId) then
			local price = Spellbook.price(spellId)
			if price then
				table.insert(out, {
					spellId = spellId,
					templateId = `Spell_{spellId}`,
					price = price,
					name = spell.displayName,
				})
			end
		end
	end
	table.sort(out, function(a, b)
		if a.price ~= b.price then
			return a.price < b.price
		end
		return a.spellId < b.spellId
	end)
	return out
end

-- Learned spell ids, sorted.
function Spellbook.list(data: any): { string }
	local out: { string } = {}
	for spellId in Spells :: any do
		if Spellbook.isLearned(data, spellId) then
			table.insert(out, spellId)
		end
	end
	table.sort(out)
	return out
end

-- Spell id of an item instance (nil for anything that isn't a tome).
function Spellbook.itemSpell(item: any): string?
	if type(item) ~= "table" or type(item.id) ~= "string" then
		return nil
	end
	return Spellbook.spellOf(item.id)
end

-- v21 migration seed: every tome held outside a run counts as learned
-- (the player already had it in a safe hub). Write-if-absent.
function Spellbook.seed(data: any, at: number)
	local learned = book(data)
	local lists: { any } = { data.Stash, data.Packed }
	if type(data.Equipped) == "table" then
		table.insert(lists, data.Equipped.Spells)
	end
	for _, list in lists do
		if type(list) == "table" then
			for _, item in list do
				local id = Spellbook.itemSpell(item)
				if id and not learned[id] then
					learned[id] = at
				end
			end
		end
	end
end

return Spellbook
