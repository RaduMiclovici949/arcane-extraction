--!strict
-- Small rules about item instances, shared by server logic and client UI so
-- both always agree. Pure functions over Config/Items.

local Items = require(script.Parent.Parent.Config.Items)
local Shops = require(script.Parent.Parent.Config.Shops)

local ItemRules = {}

type ItemLike = { id: string, bound: boolean? }

-- Bag slots an item takes (big valuables take 2, everything else 1).
function ItemRules.slotsOf(item: ItemLike): number
	local template = Items[item.id]
	return if template and template.slots then template.slots else 1
end

-- Total bag slots a list of items takes.
function ItemRules.slotsUsed(items: { ItemLike }): number
	local total = 0
	for _, item in items do
		total += ItemRules.slotsOf(item)
	end
	return total
end

-- What a merchant pays for this item, or nil if merchants won't buy it.
-- Valuables pay their goldValue; unbound spell tomes pay a share of theirs
-- (CONTENT_T1 §0). Bound items (free claims) are never sellable.
function ItemRules.sellPrice(item: ItemLike): number?
	if item.bound then
		return nil
	end
	local template = Items[item.id]
	if not template then
		return nil
	end
	if template.kind == "Valuable" then
		return template.goldValue
	elseif template.kind == "Spell" then
		return math.floor(template.goldValue * Shops.MerchantSpellShare)
	end
	return nil
end

-- The gear trait an item has (Config/Traits id): the instance's own trait
-- (rerolled at the Enchanting Table) or else its template's.
function ItemRules.traitOf(item: ItemLike & { trait: string? }): string?
	if item.trait then
		return item.trait
	end
	local template = Items[item.id]
	return template and template.trait
end

return ItemRules
