--!strict
-- Rarity and condition (UPDATE_0.2 §3.1-3.2). [DEFAULT] numbers.
--
-- Rarity is on every item template (Config/Items `rarity`; gear without one
-- falls back to its tier, ItemRules.rarityOf). A container roll picks a
-- rarity first (Weights, or the container's own), then an item of that
-- rarity from the container's themes and tiers (Util/LootRoll).
--
-- Condition is rolled for each VALUABLE when it's found and stored on the
-- item instance (`c`). Sell price = goldValue x condition multiplier.
--
-- 0.3 WP1: seven rarities (MASTER_DESIGN). The Mythical / Divine weights
-- here stay 0: since 0.46 (FD46-02) a roll takes them from the source's
-- risk in Config/Jackpots instead (FINAL_BALANCE §2), so the 0.25 odds of
-- the other five rarities are unchanged. Rarity is a template property: instances
-- never store it, so old saves need no migration.

export type RarityId = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythical" | "Divine"
export type ConditionId = "Damaged" | "Worn" | "Fine" | "Pristine"

local Order: { RarityId } = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Divine" }

return table.freeze({
	Order = table.freeze(Order),
	-- Default chance of each rarity per container roll (weights, not %)
	Weights = table.freeze({
		Common = 60,
		Uncommon = 25,
		Rare = 11,
		Epic = 3.5,
		Legendary = 0.5,
		Mythical = 0,
		Divine = 0,
	}),
	Colors = table.freeze({
		Common = Color3.fromRGB(190, 190, 190),
		Uncommon = Color3.fromRGB(90, 210, 100),
		Rare = Color3.fromRGB(80, 150, 255),
		Epic = Color3.fromRGB(190, 100, 255),
		Legendary = Color3.fromRGB(255, 195, 50),
		Mythical = Color3.fromRGB(235, 70, 70),
		Divine = Color3.fromRGB(140, 245, 255),
	}),
	-- Loot reveal (UPDATE_0.2 WP9): sound per rarity (built-in placeholder
	-- sounds), and what plays on top. "burst" = Epic, "flash" = Legendary
	-- (screen flash + gold particles + a server-wide message).
	Reveal = table.freeze({
		Common = { sound = "rbxasset://sounds/electronicpingshort.wav", volume = 0.3, pitch = 0.8 },
		Uncommon = { sound = "rbxasset://sounds/electronicpingshort.wav", volume = 0.4, pitch = 1 },
		Rare = { sound = "rbxasset://sounds/electronicpingshort.wav", volume = 0.55, pitch = 1.25 },
		Epic = { sound = "rbxasset://sounds/electronicpingshort.wav", volume = 0.8, pitch = 1.5, effect = "burst" },
		Legendary = { sound = "rbxasset://sounds/electronicpingshort.wav", volume = 1, pitch = 1.8, effect = "flash" },
		Mythical = { sound = "rbxasset://sounds/electronicpingshort.wav", volume = 1, pitch = 2, effect = "flash" },
		Divine = { sound = "rbxasset://sounds/electronicpingshort.wav", volume = 1, pitch = 2.2, effect = "flash" },
	} :: { [string]: { sound: string, volume: number, pitch: number, effect: string? } }),
	-- Gear / tools without an explicit rarity: by tier
	ByTier = table.freeze({ "Common", "Uncommon", "Rare", "Epic" }),

	-- Valuable condition: chance weight and sell multiplier. Rabbit's Foot
	-- adds to Pristine's chance (GearService pristineChance).
	Conditions = table.freeze({
		Damaged = table.freeze({ code = "D", weight = 15, multiplier = 0.7 }),
		Worn = table.freeze({ code = "W", weight = 35, multiplier = 0.9 }),
		Fine = table.freeze({ code = "F", weight = 45, multiplier = 1.0 }),
		Pristine = table.freeze({ code = "P", weight = 5, multiplier = 1.5 }),
	}),
	ConditionOrder = table.freeze({ "Damaged", "Worn", "Fine", "Pristine" } :: { ConditionId }),
	-- Instance code ("P") -> condition id
	ConditionByCode = table.freeze(
		{ D = "Damaged", W = "Worn", F = "Fine", P = "Pristine" } :: { [string]: ConditionId }
	),

	-- Selling a whole collection set in one sale (Config/Sets) pays this much more for those items
	SetBonus = 0.5,
})
