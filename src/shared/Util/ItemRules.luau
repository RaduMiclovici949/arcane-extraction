--!strict
-- Small rules about item instances, shared by server logic and client UI so
-- both always agree. Pure functions over Config/Items.

local Items = require(script.Parent.Parent.Config.Items)
local Shops = require(script.Parent.Parent.Config.Shops)
local Rarity = require(script.Parent.Parent.Config.Rarity)

local ItemRules = {}

type ItemLike = { id: string, bound: boolean?, c: string? } -- c = condition code (valuables)

-- 0.46 (FD42.26.d/e, QOL.5): player marks saved on the item instance.
-- `lk` = locked: no sale, salvage, market listing or trade until unlocked.
-- `fav` = favorite (display only). Death and arrest rules are unchanged.
ItemRules.Marks = table.freeze({ fav = true, lk = true })

function ItemRules.isLocked(item: any): boolean
	return item.lk == true
end

-- Bag slots an item takes (big valuables take 2, everything else 1).
-- 0.47 E OB-E-22: a client copy of an unidentified item has no real id, so
-- it carries its slot count (`slots`, Shared/Util/Identification.redact).
function ItemRules.slotsOf(item: ItemLike): number
	local template = Items[item.id]
	if not template and type((item :: any).slots) == "number" then
		return (item :: any).slots
	end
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
-- 0.46 GC D.15: a cleansed cursed artifact sells for 80 % (its curse premium
-- is gone); cleansing costs 20 % of the base sell value + tier Essence, so
-- cleansing then selling always nets less than selling it cursed.
ItemRules.CleansedResale = 0.8
ItemRules.CleanseShare = 0.2

-- Cleanse cost of a cursed artifact: gold, Essence (nil if it can't be cleansed).
function ItemRules.cleanseCost(item: ItemLike): (number?, number?)
	local template = Items[item.id]
	if not template or not template.cursed or (item :: any).cleansed then
		return nil, nil
	end
	local base = math.floor(template.goldValue * ItemRules.conditionMultiplier(item) + 0.5)
	return math.ceil(base * ItemRules.CleanseShare), template.tier
end

function ItemRules.sellPrice(item: ItemLike): number?
	if item.bound then
		return nil
	end
	local template = Items[item.id]
	if not template then
		return nil
	end
	if template.kind == "Valuable" then
		local cleansed = if (item :: any).cleansed then ItemRules.CleansedResale else 1
		return math.floor(template.goldValue * ItemRules.conditionMultiplier(item) * cleansed + 0.5)
	elseif template.kind == "Spell" then
		return math.floor(template.goldValue * Shops.MerchantSpellShare)
	end
	return nil
end

-- 0.45 founder F02: rarities whose collectible loot (kind "Valuable") may be
-- traded between players. Ordinary valuables are expedition-merchant loot:
-- they sell only to merchants in expedition maps (which turns a Ghost Red).
ItemRules.TradableValuableRarities = table.freeze({ Mythical = true, Divine = true })

-- Why this stash item can't be listed on the market or offered in a player
-- trade, or nil if it can. Server-authoritative: reads the item's template
-- (kind, rarity) from Config/Items, never client data. Equipment, tomes and
-- other non-valuable kinds keep their existing trade rules; bound items never
-- trade.
function ItemRules.tradeBlockReason(item: ItemLike): string?
	-- 0.47 E OB-E-22 [DEFAULT] (0.47 autonomous design): nobody trades a mystery
	if (item :: any).u == true then
		return "unidentified items can't be traded (appraise it first)"
	end
	local template = Items[item.id]
	if not template then
		return "unknown item"
	end
	if item.bound then
		return "free-kit items can't be traded"
	end
	if (item :: any).lk then
		return "locked items can't be traded (unlock it first)"
	end
	-- the TEMPLATE's rarity: an instance field can't upgrade a valuable
	if template.kind == "Valuable" and not ItemRules.TradableValuableRarities[ItemRules.rarityOf(template :: any)] then
		return "ordinary loot sells only to merchants in expedition maps"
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
