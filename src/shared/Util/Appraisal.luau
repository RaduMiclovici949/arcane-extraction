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

local Items = require(script.Parent.Parent.Config.Items)
local Rarity = require(script.Parent.Parent.Config.Rarity)
local ItemRules = require(script.Parent.ItemRules)
local CurseRules = require(script.Parent.CurseRules)
local Provenance = require(script.Parent.Provenance)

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
}

-- Why this item can't be appraised (nil = it can).
function Appraisal.refusal(item: any): string?
	if type(item) ~= "table" or type(item.id) ~= "string" or not Items[item.id] then
		return "Appraisal.Unknown"
	end
	if item.bound then
		return "Appraisal.Bound"
	end
	return nil
end

function Appraisal.fee(item: any): number
	local value = ItemRules.sellPrice(item) or 0
	return math.min(Appraisal.Max, Appraisal.Base + math.ceil(value * Appraisal.Share))
end

-- 0.47 E: the stash lens that pays for appraising `item` (lowest covering
-- tier, then uid; never the item itself), or nil.
function Appraisal.lensFor(stash: { any }, item: any): any?
	local tier = Items[item.id] and Items[item.id].tier or math.huge
	local best: any = nil
	for _, candidate in stash do
		local template = if type(candidate) == "table" then Items[candidate.id] else nil
		if
			template
			and template.kind == "Tool"
			and type(template.appraises) == "number"
			and template.appraises >= tier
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
	}
end

return table.freeze(Appraisal)
