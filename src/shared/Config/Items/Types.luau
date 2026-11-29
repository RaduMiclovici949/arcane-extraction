--!strict
-- Types for item config (Config/Items). Its own module so the item files
-- can annotate their lists without requiring init (a require loop).

export type ItemKind = "Spell" | "Armor" | "Bag" | "Wand" | "Trinket" | "Valuable" | "Consumable"

-- What a consumable spell does when used (DESIGN §6):
--   Heal  : restores `amount` health
--   Plate : restores `amount` armor plates (needs armor equipped)
export type ConsumableDef = {
	effect: "Heal" | "Plate",
	amount: number,
	castTime: number, -- seconds; taking damage interrupts it
}

export type ItemTemplate = {
	id: string,
	kind: ItemKind,
	displayName: string,
	tier: number, -- 1..4
	goldValue: number, -- what a merchant pays (only Valuables are sold, DESIGN §7)
	spellId: string?, -- kind == "Spell": key into Config/Spells
	plates: number?, -- kind == "Armor": number of armor plates (Config/Player.PlateHealth each)
	bagSlots: number?, -- kind == "Bag": EXTRA carry slots on top of Config/Player.BaseCarrySlots
	trait: string?, -- Wand / Trinket / Armor: Config/Traits id (an instance may override it)
	consumable: ConsumableDef?, -- kind == "Consumable"
	cursed: boolean?, -- kind == "Valuable": cursed artifact (DESIGN §12)
	slots: number?, -- bag slots it takes (default 1; big valuables take 2)
	research: boolean?, -- kind == "Valuable": also used as a research material (CONTENT_T1 §2)
}

return {}
