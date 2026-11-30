--!strict
-- Small rules about item instances, shared by server logic and client UI so
-- both always agree. Pure functions over Config/Items.

local Items = require(script.Parent.Parent.Config.Items)
local Shops = require(script.Parent.Parent.Config.Shops)
local Rarity = require(script.Parent.Parent.Config.Rarity)

local ItemRules = {}

type ItemLike = { id: string, bound: boolean?, c: string? } -- c = condition code (valuables)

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
-- Valuables pay their goldValue x condition (Config/Rarity); unbound spell tomes pay a share of theirs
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
		return math.floor(template.goldValue * ItemRules.conditionMultiplier(item) + 0.5)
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

-- Rarity id of a template or item (Config/Rarity): its own, else by tier.
function ItemRules.rarityOf(templateOrItem: { id: string, rarity: string?, tier: number? }): string
	local template = Items[templateOrItem.id] or templateOrItem
	-- 0.3: found equipment carries its own rolled rarity (instance field r)
	return (templateOrItem :: any).r
		or (template :: any).rarity
		or Rarity.ByTier[math.clamp((template :: any).tier or 1, 1, 4)]
end

-- Condition id of a found valuable ("Fine" if it has none).
function ItemRules.conditionOf(item: ItemLike): string
	return item.c and Rarity.ConditionByCode[item.c] or "Fine"
end

function ItemRules.conditionMultiplier(item: ItemLike): number
	return Rarity.Conditions[ItemRules.conditionOf(item)].multiplier
end

return ItemRules
