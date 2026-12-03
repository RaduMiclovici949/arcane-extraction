--!strict
-- Merchant sale price for a group of items (DESIGN §7): ItemRules.sellPrice
-- per item, plus Rarity.SetBonus on every piece of a collection set
-- (Config/Sets) sold together, times the seller's sellPrice multiplier
-- (Merchant's Coin). Pure; used by the sale and its bulk quote (0.46 QOL.8)
-- so the preview equals the result.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ItemRules = require(ReplicatedStorage.Shared.Util.ItemRules)
local Sets = require(ReplicatedStorage.Shared.Config.Sets)
local Rarity = require(ReplicatedStorage.Shared.Config.Rarity)

local SaleRules = {}

function SaleRules.total(items: { any }, multiplier: number): (number, { string })
	local total = 0
	local soldIds: { [string]: boolean } = {}
	for _, item in items do
		total += ItemRules.sellPrice(item) or 0
		soldIds[item.id] = true
	end
	local setNames: { string } = {}
	for _, set in Sets do
		local complete = true
		for _, id in set.items do
			complete = complete and soldIds[id] == true
		end
		if complete then
			for _, id in set.items do
				for _, item in items do
					if item.id == id then
						total += math.floor((ItemRules.sellPrice(item) or 0) * Rarity.SetBonus)
						break
					end
				end
			end
			table.insert(setNames, set.displayName)
		end
	end
	return math.floor(total * multiplier), setNames
end

return SaleRules
