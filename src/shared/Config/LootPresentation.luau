--!strict
-- 0.48 WP06 loot presentation data (flag Loot048; docs/audits/0.48/LOOT.md).
-- Data only: Shared/Util/LootPresentation decides, LootRevealController /
-- LootCeremonyController draw. Presentation never changes a roll, a value,
-- a rarity or what is found: it only says how a server fact is shown.
-- Every number is [DEFAULT] (0.48 autonomous design); final timings 0.65,
-- final sounds / particles / silhouettes 0.5 (sound slots stay empty).

export type Family = {
	dots: number, -- search ring segments (PX03-051: each family reads differently)
	color: Color3, -- ring colour before the dial fills (the fill keeps the 0.2 TopRarity colour)
	verb: string, -- Strings key of the searching line ("Turning the dial...")
	opened: string, -- Strings key of the opened cue
}

export type Reveal = {
	seconds: number, -- card life
	repeatSeconds: number, -- a familiar find (already in the Grimoire): faster (PX03-056)
	stagger: number, -- gap before the next card
	effect: "none" | "glow" | "burst" | "anticipation",
	sound: boolean,
}

local families: { [string]: Family } = {
	Safe = {
		dots = 24,
		color = Color3.fromRGB(120, 130, 150),
		verb = "Ui.Loot048.Verb.Safe",
		opened = "Ui.Loot048.Opened.Safe",
	},
	Tomb = {
		dots = 12,
		color = Color3.fromRGB(120, 105, 80),
		verb = "Ui.Loot048.Verb.Tomb",
		opened = "Ui.Loot048.Opened.Tomb",
	},
	Cabinet = {
		dots = 16,
		color = Color3.fromRGB(110, 85, 60),
		verb = "Ui.Loot048.Verb.Cabinet",
		opened = "Ui.Loot048.Opened.Cabinet",
	},
	Laboratory = {
		dots = 20,
		color = Color3.fromRGB(80, 140, 120),
		verb = "Ui.Loot048.Verb.Laboratory",
		opened = "Ui.Loot048.Opened.Laboratory",
	},
	Crate = {
		dots = 10,
		color = Color3.fromRGB(140, 110, 70),
		verb = "Ui.Loot048.Verb.Crate",
		opened = "Ui.Loot048.Opened.Crate",
	},
	Desk = {
		dots = 14,
		color = Color3.fromRGB(100, 90, 120),
		verb = "Ui.Loot048.Verb.Desk",
		opened = "Ui.Loot048.Opened.Desk",
	},
	Cache = {
		dots = 8,
		color = Color3.fromRGB(90, 110, 90),
		verb = "Ui.Loot048.Verb.Cache",
		opened = "Ui.Loot048.Opened.Cache",
	},
}

-- Every Config/LootTables container type -> its family (a test pins coverage).
local containerFamily: { [string]: string } = {
	Cupboard = "Cabinet",
	Wardrobe = "Cabinet",
	HouseChest = "Crate",
	GrainSack = "Crate",
	BarnCrate = "Crate",
	SupplyCrate = "Crate",
	InnRoom = "Crate",
	Bookshelf = "Cabinet",
	StudyDesk = "Desk",
	MayorsDesk = "Desk",
	Lectern = "Desk",
	OfferingBox = "Tomb",
	ChapelReliquary = "Tomb",
	Sarcophagus = "Tomb",
	Lockbox = "Safe",
	Safe = "Safe",
	SmugglersLockbox = "Safe",
	BuriedTreasure = "Cache",
	MarketCounter = "Cabinet",
	JewelCase = "Safe",
	ApothecaryShelf = "Laboratory",
	BlacksmithRack = "Cabinet",
	WarehouseCrate = "Crate",
	HarborDesk = "Desk",
	ManorStudy = "Desk",
	ManorGallery = "Cabinet",
	VaultSafe = "Safe",
	WitchShelf = "Laboratory",
	Cauldron = "Laboratory",
	BanditChest = "Crate",
	ChiefStrongbox = "Safe",
	OreCart = "Crate",
	ForemansDesk = "Desk",
	SewerNook = "Cache",
	TradeChest = "Crate",
	SampleCrate = "Laboratory",
	WorkDrawer = "Cabinet",
	ShelterCache = "Cache",
	RouteCache = "Cache",
	SealedVault = "Safe",
}

-- Rarity-scaled reveal at the FIND (PX03-055 / 056, PX04-16). Legendary and
-- above only build anticipation here: the ceremony waits for a verified
-- extraction (PX04-11 / 12).
local reveal: { [string]: Reveal } = {
	Common = { seconds = 1.6, repeatSeconds = 1.1, stagger = 0.12, effect = "none", sound = false },
	Uncommon = { seconds = 2, repeatSeconds = 1.3, stagger = 0.15, effect = "none", sound = true },
	Rare = { seconds = 2.6, repeatSeconds = 1.8, stagger = 0.25, effect = "glow", sound = true },
	Epic = { seconds = 3.2, repeatSeconds = 2.4, stagger = 0.35, effect = "burst", sound = true },
	Legendary = { seconds = 4, repeatSeconds = 3, stagger = 0.45, effect = "anticipation", sound = true },
	Mythical = { seconds = 4.5, repeatSeconds = 3.5, stagger = 0.5, effect = "anticipation", sound = true },
	Divine = { seconds = 5, repeatSeconds = 4, stagger = 0.5, effect = "anticipation", sound = true },
}

return table.freeze({
	Families = table.freeze(families),
	ContainerFamily = table.freeze(containerFamily),
	DefaultFamily = "Crate",
	Reveal = table.freeze(reveal),
	-- PX04-12: ceremonies after a verified extraction, from this rarity up
	CeremonyFrom = "Legendary",
	CeremonySeconds = 5, -- [DEFAULT] skippable at any time
	-- PX04-17: a stash item of this rarity or above can replay its reveal
	ReplayFrom = "Epic",
	-- PX04-15: a first discovery holds the card this much longer
	FirstBonusSeconds = 0.8,
	-- PX04-16: at most this many ordinary cards are drawn one by one; the
	-- rest of a big haul is summarized in one line (Loot All stays as it is)
	MaxCards = 6,
	-- 0.5 audio slots (empty until 0.5; captions always say what plays)
	Sounds = table.freeze({ Ceremony = "", FirstDiscovery = "", ContainerOpened = "" }),
})
