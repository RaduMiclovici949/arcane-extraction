--!strict
-- Played-save fixtures for every historical DataVersion (0.25 WP1).
-- Each one has the exact field set of Config/Data.Template at that version
-- (taken from git history) plus realistic values a player would have, so the
-- migration tests can check nothing is lost on the way to the current version.
--
--   v1  82db0cc and earlier   base save
--   v2  fcd81c0  WP2          + Equipped.Wand, Equipped.Trinket
--   v3  de4e0aa  WP3          + Unlocks, Cosmetics (items gain c / trait)
--   v4  29b26ba  WP4          + Materials
--   v5  f9ec596  WP5          + Trophies, House.Furniture
--   v6  e5190c1  WP6          + Level, XP, Grimoire
--   v7  a05765e  WP7          + Quests
--   v8  0.25 corrective H01   + Settlements
--
-- Never edit an existing fixture: they stand for saves already written by
-- players. A new DataVersion gets a new fixture.

local Saves = {}

local function v1(): { [string]: any }
	return {
		DataVersion = 1,
		Gold = 1234,
		Stash = {
			{ uid = "uid-stash-1", id = "Val_DriedMandrake", tier = 1 },
			{ uid = "uid-stash-2", id = "Bag_Satchel", tier = 1 },
		},
		StashSlots = 30,
		Equipped = {
			Spells = { { uid = "uid-spell-1", id = "Tome_FrostBolt", tier = 1 }, false },
			Armor = false,
			Bag = { uid = "uid-bag-1", id = "Bag_Satchel", tier = 1 },
		},
		NewPlayerItemsGiven = true,
		ClaimTimes = { StarterKit = 1790000000 },
		Packed = { { uid = "uid-pack-1", id = "Val_DriedMandrake", tier = 1 } },
		OwnedBrooms = { "Broom_T2" },
		House = {
			Tier = 2,
			Buildings = { { Type = "AlchemyLab", Level = 2, LastCollected = 1790000000 } },
		},
		Research = { Done = { "ThirdCircle" } },
		Stats = { Raids = 12, Extractions = 7, Deaths = 5, Arrests = 1 },
	}
end

local function v2(): { [string]: any }
	local save = v1()
	save.DataVersion = 2
	save.Equipped.Wand = { uid = "uid-wand-1", id = "Wand_Oak", tier = 1 }
	save.Equipped.Trinket = false
	return save
end

local function v3(): { [string]: any }
	local save = v2()
	save.DataVersion = 3
	table.insert(save.Stash, { uid = "uid-stash-3", id = "Val_HexBag", tier = 1, c = "P" })
	save.Unlocks = { Lore_1 = true, Cosmetic_StarCrown = true }
	save.Cosmetics = { Hat = "StarCrown", Dye = "", Trail = "", BroomSkin = "", Aura = "", Title = "" }
	return save
end

local function v4(): { [string]: any }
	local save = v3()
	save.DataVersion = 4
	save.Materials = { Cloth = 3, Metal = 1, Glass = 0, Wood = 7, Gem = 2, Bone = 0, Essence = 1 }
	return save
end

local function v5(): { [string]: any }
	local save = v4()
	save.DataVersion = 5
	save.Trophies = { { id = "Val_HexBag", c = "P", value = 300 } }
	save.House.Furniture = { Seat = "OakChair", Wall = "", Light = "", Floor = "" }
	return save
end

local function v6(): { [string]: any }
	local save = v5()
	save.DataVersion = 6
	save.Level = 12
	save.XP = 40
	save.Grimoire = { Val_DriedMandrake = true, Val_HexBag = true }
	return save
end

local function v7(): { [string]: any }
	local save = v6()
	save.DataVersion = 7
	save.Quests = { Active = { { Id = "PristineTaste", Progress = 0 } }, Done = { MayorsLedger = 1790000500 } }
	return save
end

local function v8(): { [string]: any }
	local save = v7()
	save.DataVersion = 8
	save.Settlements = {}
	return save
end

local function v9(): { [string]: any }
	local save = v8()
	save.DataVersion = 9
	save.Receipts = { ["quest:MayorsLedger:1790000500"] = { Kind = "Quest", At = 1790000500 } }
	return save
end

local function v10(): { [string]: any }
	local save = v9()
	save.DataVersion = 10
	save.Identity = { Lineage = "Ashborn", Path = "Pyromancer", PathChosen = true, PathXP = 0 }
	return save
end

local function v11(): { [string]: any }
	local save = v10()
	save.DataVersion = 11
	save.StashSlots = 50
	save.Expedition = { Completed = 2, LastMapId = "Map1", LastSettledAt = 1790000600 }
	save.Sigils = { Credits = 1, Armed = false, RunId = "", Items = {} }
	return save
end

local function v12(): { [string]: any }
	local save = v11()
	save.DataVersion = 12
	save.Contracts = { Boards = {}, Active = {}, Next = 0 }
	save.Ascension = { Rank = 0, Lineage = 0, AscendedAt = 0, Proofs = {} }
	return save
end

local function v13(): { [string]: any }
	local save = v12()
	save.DataVersion = 13
	save.Onboarding = { Done = { Identity = true }, Skipped = false }
	return save
end

local function v14(): { [string]: any }
	local save = v13()
	save.DataVersion = 14
	save.Entitlements = { Owned = {}, Balances = {}, Subscriptions = {}, Pending = {}, History = {} }
	return save
end

local function v15(): { [string]: any }
	local save = v14()
	save.DataVersion = 15
	save.Storage = {
		Pouch = { { uid = "uid-pouch-1", id = "Val_HexBag", tier = 1, c = "F" } },
		Eternal = {},
		Quick = { "", "", "", "" },
		Presets = {},
		PouchBefore = {},
	}
	return save
end

local function v16(): { [string]: any }
	local save = v15()
	save.DataVersion = 16
	save.Progress = { Achievements = { FirstEscape = 1790000700 }, Atlas = {} }
	return save
end

local function v17(): { [string]: any }
	local save = v16()
	save.DataVersion = 17
	save.Trades = { Escrow = {}, Applied = {}, Open = {} }
	return save
end

local function v18(): { [string]: any }
	local save = v17()
	save.DataVersion = 18
	save.Extras = {
		Rested = { Pool = 0, LastSeen = 0 },
		Login = { LastDay = 0, Cycle = 0 },
		Reputation = { Watch = 0, Criminal = 0, Merchant = 0 },
		History = {},
		Mastery = {},
	}
	save.Property = { Id = "Cottage", Neighborhood = "Willowbrook", Visits = "Private", Chests = {}, MigratedFrom = 1 }
	return save
end

local function v19(): { [string]: any }
	local save = v18()
	save.DataVersion = 19
	save.Quests.Done.FishingForDinner = 1790000900
	save.Quests.Done.RiverDelivery = 1790000900
	return save
end

-- v20 (0.45 integration): the security fields, renumbered from the
-- pre-integration security branch's v19.
local function v20(): { [string]: any }
	local save = v19()
	save.DataVersion = 20
	save.SettledRuns = { "Map1:1790001000" }
	save.Law = { BountyPairs = { ["7:8"] = 1790001500 } }
	return save
end

-- v21 (0.46): spell knowledge (Util/Spellbook)
local function v21(): { [string]: any }
	local save = v20()
	save.DataVersion = 21
	save.Spellbook = { Learned = { FrostBolt = 0 } }
	return save
end

-- v22 (0.46): first-crime confirmations (Util/CrimeConsent)
local function v22(): { [string]: any }
	local save = v21()
	save.DataVersion = 22
	save.Conduct = { Confirmed = { burglary = 1790002000 } }
	return save
end

-- v23 (0.46): WP16 records, settings, recovery inbox, social, identity archive, Watch XP
local function v23(): { [string]: any }
	local save = v22()
	save.DataVersion = 23
	save.Extras.Records =
		{ BestValue = 120, MostItems = 3, Totals = { Runs = 2, Extracted = 1, Died = 1, Arrested = 0, Gold = 120 } }
	save.Settings = { Prefs = { TextScale = 1.2 } }
	save.Recovery = { Inbox = {} }
	save.Social = { Recent = {} }
	save.Identity.Paths, save.Identity.Archive, save.Identity.Tickets = {}, {}, 0
	save.Law.WatchXP = 0
	return save
end

-- v24 (0.46): WP16 gold Sigils, buy orders, gifts, saved searches, privacy
local function v24(): { [string]: any }
	local save = v23()
	save.DataVersion = 24
	save.Sigils.Bought = {}
	save.Trades.Orders, save.Trades.Searches = {}, {}
	save.Trades.Gifts = { Day = 0, Count = 0 }
	save.Social.Privacy =
		{ Invites = "Everyone", Trades = "Everyone", Duels = "Everyone", Inspect = "Everyone", Emotes = "Everyone" }
	return save
end

-- v25 (0.46): WP16 achievement counters, Veiled/Exchange reputation, wearable titles
local function v25(): { [string]: any }
	local save = v24()
	save.DataVersion = 25
	save.Stats.Kills = 0
	save.Stats.Bosses = 0
	save.Stats.Burglaries = 0
	save.Stats.TreasureMaps = 0
	save.Stats.Crafts = 0
	save.Stats.Trades = 0
	save.Stats.GoldEarned = 0
	save.Stats.CleanExtractions = 0
	save.Stats.CloseCalls = 0
	save.Extras.Reputation.Veiled, save.Extras.Reputation.Exchange = 0, 0
	return save
end

-- v26 (0.46): WP11 housing: themes, decor, research queue, timed crafting, businesses, estate
local function v26(): { [string]: any }
	local save = v25()
	save.DataVersion = 26
	save.House.Theme = { Interior = "", Exterior = "" }
	save.House.Decor = {}
	-- FB.25: the v25 Alchemy Lab (level 2) is now the Potion Distillery (tier 2)
	save.House.Buildings = {}
	save.Businesses = { Owned = { PotionDistillery = 2 }, LastCollected = 1790000000 }
	save.Research.Queue = {}
	save.Crafting = { Jobs = {}, Tracked = {} }
	save.Estate = { Showcase = false, Recommends = 0, Recommended = {}, Community = { Day = 0, Count = 0 } }
	return save
end

-- v27 (0.46 M12.9): four cosmetic slots
local function v27(): { [string]: any }
	local save = v26()
	save.DataVersion = 27
	for _, slot in { "WandSkin", "CastEffect", "ImpactEffect", "ExtractEffect" } do
		save.Cosmetics[slot] = ""
	end
	return save
end

-- v28 (0.47A): School Starter choice + public study record
local function v28(): { [string]: any }
	local save = v27()
	save.DataVersion = 28
	save.Spellbook.Starter = ""
	save.Study = { Active = false, Proven = 1 } -- v27's save had extracted once
	return save
end

-- v29 (0.47 E OB-E-22): item instances may carry u = true (unidentified until
-- appraised). Same template shape; this save holds one unidentified find.
local function v29(): { [string]: any }
	local save = v28()
	save.DataVersion = 29
	table.insert(
		save.Stash,
		{ uid = "uid-v29-mirror", id = "GDE.Item.TheMirroroftheAbsentCourt", tier = 4, c = "F", u = true }
	)
	return save
end

-- v30 (0.47 F professions): the profession record (ProfessionService). This
-- save has rank xp, a crop in its public slot and one committed restoration.
local function v30(): { [string]: any }
	local save = v29()
	save.DataVersion = 30
	save.Professions = {
		Xp = { Herbalism = 120 },
		Day = 20720,
		Daily = { ["Herbalism:GDE.Gather.H.D01.1"] = 20 },
		Done = { ["gather:GDE.Gather.H.D01.1:x"] = true },
		Garden = { public = { P = "GDE.Garden.H.D03", At = 1790200000 } },
		Restored = { ["GDE.Restore.H.D01"] = 1 },
	}
	return save
end

-- v31 (0.47 G02 spell mastery choices): the equipped choice per spell
-- (ProgressExtrasService). This save has mastery XP and one equipped choice.
local function v31(): { [string]: any }
	local save = v30()
	save.DataVersion = 31
	save.Extras.Mastery = { Fireball = 7600, FrostBolt = 250 }
	save.Extras.MasteryChoice = { Fireball = "GDE.Mastery.Fireball.B" }
	return save
end

-- v32 (0.47 G-dual): the dual-identity secondary (IdentityService). This
-- save is Ascension V with a Frost lineage archived as its secondary.
local function v32(): { [string]: any }
	local save = v31()
	save.DataVersion = 32
	save.Ascension.Rank = 5
	save.Identity.Archive = { { Lineage = "Northerner" } }
	save.Identity.Secondary = "Northerner"
	return save
end

-- v33 (0.47 H OB-G-46 / OB-G-52): the recent run outcome history
-- (ExpeditionService) and a pending settlement record carrying its run
-- evidence (RaidService:OnCapture) and death cause class. This save has two
-- counted hostile losses after its last extraction.
local function v33(): { [string]: any }
	local save = v32()
	save.DataVersion = 33
	save.Expedition.Recent = {
		{ R = "run-e1", O = "Extracted", At = 1790000000 },
		{ R = "run-d1", O = "Died", At = 1790000600, L = true },
		{ R = "run-r1", O = "Returned", At = 1790001200 },
		{ R = "run-d2", O = "Died", At = 1790001800, L = true },
	}
	table.insert(save.Settlements, {
		Id = "run-d3",
		Outcome = "Died",
		MapId = "Map1",
		Reason = "Killed by Bandit",
		Gold = 0,
		Items = {},
		Done = {},
		At = 1790002400,
		LossClass = "Hostile",
		LostReal = 2,
		Evidence = {
			Endgame = {
				RunId = "run-d3",
				MaxTier = 1,
				Observed = true,
				CleanBoss = 0,
				Downed = true,
				phaseActions = 0,
				survey = 0,
				dispatches = 0,
				repairs = 0,
			},
		},
	})
	return save
end

-- v34 (0.48 WP00): Settings.Layout and the Experience block (Discovery /
-- Guide / Favorites / Return). This save has a moved touch Cast button, two
-- discovery states, a pinned goal and a Brief hint mode.
local function v34(): { [string]: any }
	local save = v33()
	save.DataVersion = 34
	save.Settings.Layout = { Cast = { X = 0.82, Y = 0.7, S = 1.2 } }
	save.Experience = {
		Discovery = { Crime = 3, Loot = 4 },
		DiscoveryMode = "Brief",
		Guide = {
			Pins = { "spell:Fireball" },
			Primary = "",
			Interests = { "Exploration" },
			Session = "Quick",
			Dismissed = {},
			Mode = "Full",
		},
		Favorites = {},
		Return = { LastSeen = 1790003000, RecapAt = 0 },
	}
	return save
end

-- v35 (0.48 founder amendment, Entry048): Identity.Creation. This save has a
-- lineage, so creation is long finished.
local function v35(): { [string]: any }
	local save = v34()
	save.DataVersion = 35
	save.Identity.Creation = "Done"
	return save
end

-- Fresh copies (tests mutate them).
Saves.ByVersion = {
	v1,
	v2,
	v3,
	v4,
	v5,
	v6,
	v7,
	v8,
	v9,
	v10,
	v11,
	v12,
	v13,
	v14,
	v15,
	v16,
	v17,
	v18,
	v19,
	v20,
	v21,
	v22,
	v23,
	v24,
	v25,
	v26,
	v27,
	v28,
	v29,
	v30,
	v31,
	v32,
	v33,
	v34,
	v35,
} :: { () -> { [string]: any } }

-- The OTHER historical v19 (fix/update-0.45-security before integration,
-- commit f83f787): v18 + SettledRuns + Law, and the Fishing for Dinner
-- completion was never carried to River Delivery. Studio mock saves only, but
-- the v20 step must bring it to the same v20 as the world v19 above.
function Saves.securityV19(): { [string]: any }
	local save = v18()
	save.DataVersion = 19
	save.Quests.Done.FishingForDinner = 1790000900
	save.SettledRuns = { "Map1:1790001000" }
	save.Law = { BountyPairs = { ["7:8"] = 1790001500 } }
	return save
end

-- A v7 save written mid-run (the player disconnected in a map).
function Saves.v7MidRun(): { [string]: any }
	local save = v7()
	save.Run = {
		MapId = "Map1",
		StartedAt = 1790001000,
		CarriedGold = 55,
		Carried = { { uid = "uid-run-1", id = "Val_DriedMandrake", tier = 1, c = "F" } },
	}
	return save
end

return Saves
