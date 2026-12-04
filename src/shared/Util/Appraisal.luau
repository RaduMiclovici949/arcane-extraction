--!strict
-- Appraisal (0.47 C03, Claude autonomous design). Pure and shared:
-- AppraisalService charges the fee and sends the report, the Tavern
-- appraiser window shows the same fee before you pay.
--
-- An appraisal is a GOLD SINK that changes nothing on the item and reveals
-- nothing hidden: every line comes from rules the game already applies in
-- the open (ItemRules sell price and condition, Config/Rarity, the
-- disclosed curse text, the provenance certificate, the trade rule). It
-- puts the facts and the value in one place for a fee.
--
-- Fee: Base + Share of the merchant value, rounded up, capped at Max.
-- Items with no merchant value (gear, tools) pay Base. Bound (free-kit)
-- items can't be appraised: they have no value by rule.
--
-- 0.47 E special loot (FA-0.47-05): an appraisal LENS (a Tool with
-- `appraises` = the highest item tier it covers) pays for one appraisal
-- instead of the fee and is used up (lensFor picks the lowest tier that
-- covers the item). A collectible's report also names its historical set
-- (`collection`) and its lore. A lens never changes the item either.
--
-- 0.47 E OB-E-22 (founder FA-0.47-07): the one exception. A mysterious find
-- that spawned UNIDENTIFIED (`u`, Config/Unidentified047, a handful of
-- items) is revealed by its appraisal: the server clears `u` in the same
-- Transact that takes the fee or the lens, and the report is the first time
-- the client learns its name, value, set and lore (`identified` = true).
-- Its fee is the bible fee_candidate: 20 gold x tier (the hidden value can't
-- set it). The client lists it by its redacted copy (no real id).

local Items = require(script.Parent.Parent.Config.Items)
local Rarity = require(script.Parent.Parent.Config.Rarity)
local ItemRules = require(script.Parent.ItemRules)
local CurseRules = require(script.Parent.CurseRules)
local Provenance = require(script.Parent.Provenance)
local Unidentified = require(script.Parent.Parent.Config.Unidentified047)

local Appraisal = {}

Appraisal.Base = 10 -- [DEFAULT] (0.47 autonomous design)
Appraisal.Share = 0.05 -- [DEFAULT] (0.47 autonomous design)
Appraisal.Max = 250 -- [DEFAULT] (0.47 autonomous design)

export type Report = {
	uid: string,
	id: string,
	name: string,
	rarity: string,
	condition: string?, -- valuables only
	conditionMultiplier: number?,
	merchantValue: number?, -- what an expedition merchant pays (nil = not sold to merchants)
	tradable: boolean, -- may be listed / traded between players
	curse: string?, -- the disclosed curse text
	certificate: { string }, -- provenance lines (empty = none)
	fee: number,
	collection: string?, -- 0.47 E: the historical set of a collectible
	lore: string?, -- 0.47 E: a collectible's lore
	lens: string?, -- 0.47 E: the lens used (display name); then fee = 0
	identified: boolean?, -- 0.47 E OB-E-22: this appraisal revealed an unidentified find
}

local function isUnidentified(item: any): boolean
	return type(item) == "table" and item.u == true
end

-- Why this item can't be appraised (nil = it can).
function Appraisal.refusal(item: any): string?
	-- a client copy of an unidentified find has a placeholder id
	if isUnidentified(item) and type(item.uid) == "string" and not item.bound then
		return nil
	end
	if type(item) ~= "table" or type(item.id) ~= "string" or not Items[item.id] then
		return "Appraisal.Unknown"
	end
	if item.bound then
		return "Appraisal.Bound"
	end
	return nil
end

function Appraisal.fee(item: any): number
	if isUnidentified(item) then
		return Unidentified.FeePerTier * math.clamp(tonumber(item.tier) or 1, 1, 4)
	end
	local value = ItemRules.sellPrice(item) or 0
	return math.min(Appraisal.Max, Appraisal.Base + math.ceil(value * Appraisal.Share))
end

-- 0.47 F crafted lenses (`appraiseScope`): the classes an item belongs to.
--   Equipment : wand, armor, trinket, bag, broom, runestone
--   Tome      : spell tomes and lore pages (manuscripts)
--   Boss      : boss rewards (GDE.Boss.*)
--   Relic     : collectibles (a historical `collection`) and unidentified finds
--   Valuable  : every other valuable (everyday, non-collectible)
--   Coinage   : a Valuable whose name names coin or worked metal
-- [DEFAULT] (0.47 autonomous design): the classes and the coinage words.
local EQUIPMENT = { Wand = true, Armor = true, Trinket = true, Bag = true, Broom = true, Runestone = true }
local COINAGE_WORDS = { "Coin", "Medal", "Ingot", "Sovereign", "Crown", "Brass", "Copper", "Silver", "Gold", "Pewter" }
Appraisal.CoinageWords = table.freeze(COINAGE_WORDS)

function Appraisal.classesOf(item: any): { [string]: boolean }
	local out: { [string]: boolean } = {}
	local template = if type(item) == "table" then Items[item.id] else nil
	if not template then
		if isUnidentified(item) then
			out.Relic = true -- a client copy of an unidentified find
		end
		return out
	end
	if string.sub(template.id, 1, 9) == "GDE.Boss." then
		out.Boss = true
	end
	if EQUIPMENT[template.kind] then
		out.Equipment = true
	elseif template.kind == "Spell" or string.sub(template.id, 1, 5) == "Lore_" then
		out.Tome = true
	elseif template.kind == "Valuable" then
		if template.collection or isUnidentified(item) then
			out.Relic = true
		elseif not out.Boss then
			out.Valuable = true
			for _, word in COINAGE_WORDS do
				if string.find(template.displayName, word, 1, true) then
					out.Coinage = true
					break
				end
			end
		end
	end
	return out
end

-- Does this lens template cover `item` by class (nil scope = any class)?
function Appraisal.inScope(lens: any, item: any): boolean
	local scope = lens.appraiseScope
	if scope == nil then
		return true
	end
	local classes = Appraisal.classesOf(item)
	for _, class in scope do
		if classes[class] then
			return true
		end
	end
	return false
end

-- 0.47 E: the stash lens that pays for appraising `item` (lowest covering
-- tier, then uid; never the item itself), or nil. 0.47 F: a scoped lens
-- covers only its classes (Appraisal.inScope).
function Appraisal.lensFor(stash: { any }, item: any): any?
	-- (a client copy of an unidentified find has no template: its own tier)
	local tier = if Items[item.id] then Items[item.id].tier else (tonumber(item.tier) or math.huge)
	local best: any = nil
	for _, candidate in stash do
		local template = if type(candidate) == "table" then Items[candidate.id] else nil
		if
			template
			and template.kind == "Tool"
			and type(template.appraises) == "number"
			and template.appraises >= tier
			and Appraisal.inScope(template, item)
			and candidate.uid ~= item.uid
			and not candidate.lk
		then
			local tierOf = template.appraises :: number
			local bestTier: number = if best then Items[best.id].appraises :: number else math.huge
			if tierOf < bestTier or (tierOf == bestTier and candidate.uid < best.uid) then
				best = candidate
			end
		end
	end
	return best
end

-- The report for an item (call only when refusal(item) is nil).
function Appraisal.report(item: any): Report
	local template = Items[item.id]
	local isValuable = template.kind == "Valuable"
	local condition = if isValuable then ItemRules.conditionOf(item) else nil
	return {
		uid = item.uid,
		id = item.id,
		name = template.displayName,
		rarity = ItemRules.rarityOf(item),
		condition = condition,
		conditionMultiplier = if condition then Rarity.Conditions[condition].multiplier else nil,
		merchantValue = ItemRules.sellPrice(item),
		tradable = ItemRules.tradeBlockReason(item) == nil,
		curse = CurseRules.text(item, Items),
		certificate = Provenance.lines(item),
		fee = Appraisal.fee(item),
		collection = template.collection,
		lore = template.lore,
		identified = if isUnidentified(item) then true else nil,
	}
end

return table.freeze(Appraisal)
