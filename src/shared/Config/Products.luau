--!strict
-- MOCK product catalogue (Update 0.3 WP9). No Roblox product ids, no prices
-- in Robux: real purchases stay disabled until the founder, beta policy,
-- security and paid-power gates pass (A24). SKUs are stable ids; display
-- prices are candidate placeholders for UI tests only.
--
-- kind:
--   "Entitlement" permanent right (counted toward a cap, survives Ascension)
--   "Consumable"  adds to a balance (sigils, Aether Shards)
--   "Random"      paid random item: exact odds disclosed BEFORE purchase,
--                 PolicyService eligibility required (DESIGN §16)
--   "Subscription" time-limited (Archmage Club, 30 days)
--   "Pass"        season pass (Arcane Chronicle, 30 days, 30 levels)
-- Power-relevant entitlements are capped (6 spell slots total, +20% HP/MP)
-- and all count toward effective power.

export type Product = {
	sku: string,
	kind: "Entitlement" | "Consumable" | "Random" | "Subscription" | "Pass",
	grants: string, -- entitlement / balance id
	amount: number?,
	cap: number?, -- max owned of this entitlement
	days: number?,
	displayPrice: number, -- candidate, mock UI only
	power: boolean?, -- affects combat power (shown in caps / power preview)
	retired: boolean?, -- no longer sold (MON.1: a new meaning needs a new SKU); grants already owned still count
}

local list: { Product } = {
	{ sku = "SpellSlot5", kind = "Entitlement", grants = "ExtraSpellSlot", cap = 2, displayPrice = 399, power = true },
	{ sku = "SpellSlot6", kind = "Entitlement", grants = "ExtraSpellSlot", cap = 2, displayPrice = 599, power = true },
	{ sku = "VaultExpansion", kind = "Entitlement", grants = "VaultSlots25", cap = 10, displayPrice = 149 },
	{ sku = "PouchSlot", kind = "Entitlement", grants = "PouchSlot", cap = 3, displayPrice = 199 },
	{ sku = "ArchiveSlot", kind = "Entitlement", grants = "ArchiveSlot", cap = 10, displayPrice = 99 },
	-- 0.46 A06: retired (it sold +5 % HP four times); replaced by the approved
	-- +5 HP / +5 MP upgrades, two per stat, inside the shared +20 % cap.
	{
		sku = "VitalityI",
		kind = "Entitlement",
		grants = "MaxHealthPct5",
		cap = 4,
		displayPrice = 299,
		power = true,
		retired = true,
	},
	{ sku = "VitalityHP", kind = "Entitlement", grants = "MaxHealth5", cap = 2, displayPrice = 299, power = true },
	{ sku = "VitalityMP", kind = "Entitlement", grants = "MaxMana5", cap = 2, displayPrice = 299, power = true },
	{ sku = "SigilPack3", kind = "Consumable", grants = "Sigils", amount = 3, displayPrice = 249 },
	{ sku = "Shards100", kind = "Consumable", grants = "AetherShards", amount = 100, displayPrice = 99 },
	{ sku = "LineageRoll", kind = "Random", grants = "LineageRoll", displayPrice = 149 },
	{ sku = "ArchmageClub", kind = "Subscription", grants = "ArchmageClub", days = 30, displayPrice = 499 },
	{ sku = "ArcaneChronicle", kind = "Pass", grants = "ArcaneChronicle", days = 30, displayPrice = 399 },
}

local bySku: { [string]: Product } = {}
for _, product in list do
	assert(not bySku[product.sku], `Duplicate SKU {product.sku}`)
	bySku[product.sku] = table.freeze(product)
end

return table.freeze({
	Version = 1,
	List = table.freeze(list),
	BySku = table.freeze(bySku),
	ChronicleLevels = 30, -- A22
	MaxSpellSlots = 6, -- 4 ordinary + 2 paid
})
