--!strict
-- Mythical and Divine jackpots (founder FD46-02, 0.46). Provisional rates,
-- final calibration in 0.65.
--
-- Rates are FINAL_BALANCE §2's rarity table: percent of a non-empty
-- valuable draw, by the source's risk (legal 0.001 / 0, protected
-- residential 0.09 / 0.01, secure vault 0.45 / 0.05, major contested / boss
-- 1.8 / 0.2). "Ordinary legal source excludes Divine." In a container roll
-- they are added as rarity weights next to the container's own (every
-- container's weights add up to 100, so a weight reads as a percent); the
-- rarity then picks one of the eight Jackpot collectibles of a tier the
-- container rolls (Config/Items/Valuables, theme "Jackpot"). Lucky Clover
-- does not raise them ("high rarity does not multiply").
--
-- Which container type is which source is Claude's 0.46 mapping (FB asks
-- for one category per placed source): the five secure stores that start at
-- Rare are vaults; break-in household, crypt, office and hideout stores are
-- protected residential; everything else (public, permit, wilderness,
-- camps) is legal. Bosses and event bosses (arena encounters) are major:
-- each eligible participant gets one independent jackpot draw at
-- settlement (EncounterService), delivered like any expedition reward.

export type Source = "legal" | "residential" | "vault" | "major"

local Rates: { [Source]: { Mythical: number, Divine: number } } = {
	legal = { Mythical = 0.001, Divine = 0 },
	residential = { Mythical = 0.09, Divine = 0.01 },
	vault = { Mythical = 0.45, Divine = 0.05 },
	major = { Mythical = 1.8, Divine = 0.2 },
}

local Sources: { [string]: Source } = {
	-- secure vaults
	Safe = "vault",
	VaultSafe = "vault",
	ChiefStrongbox = "vault",
	JewelCase = "vault",
	BuriedTreasure = "vault",
	-- protected residential (break-in / guarded / restricted)
	HouseChest = "residential",
	Lockbox = "residential",
	SmugglersLockbox = "residential",
	ManorGallery = "residential",
	ManorStudy = "residential",
	StudyDesk = "residential",
	MayorsDesk = "residential",
	HarborDesk = "residential",
	ForemansDesk = "residential",
	Sarcophagus = "residential",
	ChapelReliquary = "residential",
	WitchShelf = "residential",
	-- 0.47 B02: restricted district-site vault (permit or crime flow) [DEFAULT]
	SealedVault = "residential",
}

for _, rate in Rates do
	table.freeze(rate)
end

return table.freeze({
	Rates = table.freeze(Rates),
	Sources = table.freeze(Sources),
	sourceOf = function(containerType: string): Source
		return Sources[containerType] or "legal"
	end,
})
