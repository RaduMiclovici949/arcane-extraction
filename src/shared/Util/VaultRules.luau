--!strict
-- 0.46 M7.13: Personal Vault capacity. Pure.
-- Starts at 50 (Config/Expedition.PersonalVaultSlots), never above 300
-- (PersonalVaultMax). Expansions: gold (+10, 250 gold + 100 per earlier gold
-- expansion, stored in the existing StashSlots), housing (HouseBonuses) and
-- the mock Robux entitlement (+10 each). The cap applies to the total.

local Expedition = require(script.Parent.Parent.Config.Expedition)

local VaultRules = {}

VaultRules.GoldStep = 10
VaultRules.GoldBase = 250
VaultRules.GoldPerPrior = 100
VaultRules.PaidStep = 10

-- Gold expansions already bought (from the saved StashSlots).
function VaultRules.goldExpansions(stashSlots: number): number
	return math.max(0, math.floor((stashSlots - Expedition.PersonalVaultSlots) / VaultRules.GoldStep))
end

-- Gold price of the next gold expansion.
function VaultRules.nextCost(stashSlots: number): number
	return VaultRules.GoldBase + VaultRules.GoldPerPrior * VaultRules.goldExpansions(stashSlots)
end

-- Total capacity, capped at the maximum.
function VaultRules.capacity(stashSlots: number, houseBonus: number, paid: number): number
	return math.min(Expedition.PersonalVaultMax, stashSlots + houseBonus + VaultRules.PaidStep * paid)
end

-- Whether another gold expansion still raises the capacity.
function VaultRules.canExpand(stashSlots: number, houseBonus: number, paid: number): boolean
	return stashSlots + houseBonus + VaultRules.PaidStep * paid + VaultRules.GoldStep <= Expedition.PersonalVaultMax
end

return VaultRules
