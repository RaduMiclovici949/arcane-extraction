--!strict
-- Types for item config (Config/Items). Its own module so the item files
-- can annotate their lists without requiring init (a require loop).

export type ItemKind =
	"Spell"
	| "Armor"
	| "Bag"
	| "Wand"
	| "Trinket"
	| "Valuable"
	| "Consumable"
	| "Tool" -- lockpick, breach charge (EntryService)
	| "Key" -- opens one building type
	| "Unlock" -- lore page / cosmetic / blueprint: becomes a permanent unlock at home (UnlockService)
	| "Material" -- crafting material: goes into Materials at home (WP4)
	| "Runestone" -- 0.47 C02: set into a gear socket (Config/Runestones, RunestoneService)
	| "Broom" -- 0.47 E special loot: flight gear flown while carried (BroomService, `broom`)

-- What a consumable spell does when used (DESIGN §6):
--   Heal  : restores `amount` health
--   Plate : restores `amount` armor plates (needs armor equipped)
--   Mana  : restores `amount` mana
--   Haste : walk speed x `amount` for `duration` seconds
--   Spell : casts `spellId` once at your aim (spell scrolls), free
-- 0.47 E closure field kit (Config/FieldKit047, FieldKitService):
--   NaturalWard    : cuts natural hazard damage of `hazardClass` by `amount` %
--                    for `duration` seconds (Warmth Elixirs)
--   NaturalCleanse : ends one natural debuff of `hazardClass` on you (Clarity Teas)
--   RouteMark      : a private route mark at your aim for `duration` seconds
--                    (0 = the run); `anchorOnly` = near a built site anchor
--                    `squad` = the owner's squad in the same run sees it too
--                    (bible "owner/squad", OB-E-19); else the owner only
--   `cooldown`: seconds before another of the same effect (shared category)
-- 0.47 F crafted kit (Config/Items/Crafted047F, CraftedKitService): a Heal /
-- Mana / Plate consumable WITH a `cooldown` follows its bible effect contract:
--   overSeconds   : restores `amount` over this many seconds, 1 s ticks
--                   (0 / nil = at once); always capped at what is missing
--   breakOnDamage : hostile damage ends the rest of an over-time restore
--   outOfCombat   : refused while you took damage in the last
--                   CraftedKit.CombatWindow seconds
--   plateHp       : Plate: HP mended per missing plate (`amount` plates)
--   safeOnly      : Plate: only at the run's safe arrival point
--   markCap       : RouteMark: at most this many live marks of this chalk
export type ConsumableDef = {
	effect: "Heal" | "Plate" | "Mana" | "Haste" | "Spell" | "NaturalWard" | "NaturalCleanse" | "RouteMark",
	amount: number,
	castTime: number, -- seconds; a heavy hit (Config/CombatFeel.HeavyHit) interrupts it
	duration: number?,
	overTime: boolean?, -- 0.46 M5.13: Heal applies over CombatFeel.HealOverTimeSeconds (you can move)
	spellId: string?,
	hazardClass: string?,
	cooldown: number?,
	anchorOnly: boolean?,
	squad: boolean?,
	overSeconds: number?,
	breakOnDamage: boolean?,
	outOfCombat: boolean?,
	plateHp: number?,
	safeOnly: boolean?,
	markCap: number?,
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
	rarity: string?, -- Config/Rarity id (else by tier, ItemRules.rarityOf)
	theme: string?, -- Valuable: which containers drop it (Config/LootTables)
	hands: boolean?, -- carried in hands: no casting or flying while in your bag
	glows: boolean?, -- visible glow while carried (cosmetic)
	opens: string?, -- Key: the BuildingType it opens
	unlockId: string?, -- Unlock: the unlock it grants (UnlockService)
	materialId: string?, -- Material: Config/Materials id
	treasureMap: boolean?, -- marks a hidden stash while carried (TreasureMapService)
	dropPool: string?, -- extra loot pool it belongs to (Config/LootTables `extras`)
	consumable: ConsumableDef?, -- kind == "Consumable"
	siteTool: string?, -- kind == "Tool": the Config/FieldKit047 site fixtures it reads (SiteToolService)
	cursed: boolean?, -- kind == "Valuable": cursed artifact (DESIGN §12)
	-- 0.46 GC.D.13: the disclosed penalty while carried (CurseService), shown
	-- at reveal, at pickup and in item info. kind: Noise (radius x amount),
	-- Pulse (noise of radius amount every 15 s), Slow (speed x amount),
	-- ManaRegen (regen x amount), Lure (creatures within amount every 10 s)
	curse: { kind: string, amount: number, text: string }?,
	slots: number?, -- bag slots it takes (default 1; big valuables take 2)
	research: boolean?, -- kind == "Valuable": also used as a research material (CONTENT_T1 §2)
	-- 0.47 C01: a curated catalogue item (Items/Catalog047) with no live
	-- acquisition yet: kept out of the Grimoire until its source chapter
	-- makes a source live (that chapter clears it and bumps the Grimoire)
	sourcePending: boolean?,
	-- 0.47 E special loot (FA-0.47-05, Config/SpecialLoot047):
	-- kind == "Broom": the bible fixed trait in percent (+ = more): flight speed,
	-- turn rate, acceleration, landing (a fall right after a broom dismount)
	broom: { speed: number?, turn: number?, accel: number?, landing: number? }?,
	appraises: number?, -- kind == "Tool": an appraisal lens for items up to this tier (AppraisalService)
	-- 0.47 F crafted lens: the item classes it may appraise (Util/Appraisal
	-- scopeOf: "Equipment", "Valuable", "Coinage", "Relic", "Boss", "Tome");
	-- nil = any item up to its tier (the 0.47 E lenses)
	appraiseScope: { string }?,
	collection: string?, -- the historical set a collectible belongs to (shown by the appraiser)
	lore: string?, -- a collectible's bible lore (shown by the appraiser)
}

return {}
