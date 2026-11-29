--!strict
-- Collection sets (UPDATE_0.2 §3.3) [DEFAULT]. Selling every item of a set
-- in one sale gives Config/Rarity.SetBonus extra on those items
-- (MerchantService). Item ids from Config/Items/Valuables.

export type SetDef = { displayName: string, items: { string } }

local Sets: { [string]: SetDef } = {
	MayorsSilverware = {
		displayName = "Mayor's Silverware",
		items = { "Val_SilverSpoons", "Val_SaltCellar", "Val_SilverCandelabra" },
	},
	LadysVanity = {
		displayName = "Lady's Vanity",
		items = { "Val_PerfumeBottle", "Val_SilverHairpin", "Val_PearlEarrings", "Val_JewelryBox" },
	},
	ScholarsDesk = {
		displayName = "Scholar's Desk",
		items = { "Val_QuillSet", "Val_ReadingSpectacles", "Val_WizardsNotebook", "Val_SpellInkPot" },
	},
	GamblersKit = {
		displayName = "Gambler's Kit",
		items = { "Val_PlayingCards", "Val_DiceSet", "Val_BoneDice" },
	},
	GravekeepersHoard = {
		displayName = "Gravekeeper's Hoard",
		items = { "Val_TarnishedLocket", "Val_GraveLantern", "Val_BoneFlute" },
	},
}

for _, set in Sets do
	table.freeze(set.items)
	table.freeze(set)
end

return table.freeze(Sets)
