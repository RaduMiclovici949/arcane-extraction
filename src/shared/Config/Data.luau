--!strict
-- Persistence settings and the saved-data template.
-- Adding a new saved field = add it to Template. ProfileStore's Reconcile
-- fills it in for existing players automatically. Never rename or remove a
-- field without a migration in DataService.

return table.freeze({
	-- Bump the suffix only to deliberately wipe everyone's data (e.g. before launch).
	StoreName = "PlayerData_v1",

	-- In Studio, use ProfileStore's in-memory mock so playtests never touch
	-- real saves. Set false to test real persistence (needs API access enabled
	-- in Game Settings > Security).
	UseMockInStudio = true,

	MaxGold = 1_000_000_000, -- hard cap; any single change above this is rejected as a bug

	-- Studio + mock store only: gold given to a brand-new mock profile so the
	-- shop can be tested (Studio saves reset every Play). Never applies to real saves.
	StudioStartingGold = 50000,
	-- Same rule: items put in a brand-new mock profile's packed bag, so a Map
	-- playtest starts with them in the bag (consumables, valuables to sell).
	StudioStartingPacked = table.freeze({
		"Scroll_MinorHeal",
		"Scroll_MendPlate",
		"Val_SilverChalice",
		"Val_SilverChalice",
	}),

	-- What a brand-new player starts with.
	Template = table.freeze({
		DataVersion = 35, -- bump + add a Util/SaveMigrations step on every template change (CODING.md §9)
		Gold = 0, -- owner: DataService (AddGold / TrySpendGold)
		-- v29 (0.47 E OB-E-22): an item instance may carry u = true (a mysterious find,
		-- unidentified until appraised: Shared/Util/Identification); absent = identified.
		Stash = {}, -- owner: InventoryService. Array of { uid, id, tier }
		StashSlots = 50, -- owner: InventoryService (Personal Vault; 30 before v11, raised by the v11 migration)
		-- owner: InventoryService. Each slot holds the item itself ({ uid, id, tier })
		-- or false when empty (empty = nothing, see Config/Player.Unarmed). An item is either in
		-- Stash or in Equipped, never both.
		-- Spells has Config/Player.MaxSpellSlots entries; InventoryService pads it if that grows.
		Equipped = table.freeze({
			Spells = table.freeze({ false, false }),
			Armor = false,
			Bag = false,
			Wand = false, -- v2
			Trinket = false, -- v2
		}),
		NewPlayerItemsGiven = false, -- owner: InventoryService (first-join claims done)
		-- owner: InventoryService. claimId -> os.time() of the last free claim
		ClaimTimes = {},
		-- owner: InventoryService. Items packed in the Tavern to take into the next
		-- run (e.g. valuables to sell). Become Run.Carried when the run starts.
		Packed = {},
		-- owner: BroomService. Broom ids bought (the free broom isn't stored). Never lost.
		OwnedBrooms = {},
		-- Neighborhood (DESIGN §8). Tier 0 = no house yet.
		House = table.freeze({
			Tier = 0, -- owner: HouseService
			Buildings = {}, -- owner: BuildingService. Array of { Type, Level, LastCollected }
			-- owner: HouseService (v5). Furniture on each spot (Config/Furniture id, "" = none)
			Furniture = table.freeze({ Seat = "", Wall = "", Light = "", Floor = "" }),
			-- owner: DecorService (v26, 0.46 M8.6). Chosen theme per slot (Config/HouseThemes id, "" = free one)
			Theme = table.freeze({ Interior = "", Exterior = "" }),
			-- owner: DecorService (v26, 0.46 M8.7). Freely placed furniture (Util/Placement):
			-- { { Id = Config/Furniture id, Zone = "Interior"|"Garden", X, Z = plot studs, R = degrees } }
			Decor = {},
		}),
		-- owner: RaidService (v5). Trophy wall: the most valuable items ever extracted, best first
		-- ({ id, c, value }), at most 5
		Trophies = {},
		-- owner: ProgressionService (v6). Wizard level 1-100, XP into the current level,
		-- and every item id you've ever extracted (first time = bonus XP).
		-- 0.46 M9.7: Grimoire entries of every chapter (Config/Grimoire): false =
		-- Discovered, true = Catalogued, never downgraded (no version change)
		Level = 1,
		XP = 0,
		Grimoire = {},
		-- owner: QuestService (v7). Active = { { Id, Progress } }, Done = { [questId] = finished at (os.time) }
		Quests = { Active = {}, Done = {} },
		-- owner: RaidService (v8, 0.25 corrective H01). Run settlements whose required
		-- steps (XP, Grimoire, quests) haven't all succeeded yet; retried on load.
		-- { { Id, Outcome, MapId, Gold, Reason?, Items, Done = { [step] = true }, At } }
		Settlements = {},
		-- owner: RaidService (v20, 0.45 AE-SEC-001). Ids of the most recent fully settled
		-- runs (newest last, bounded): the positive evidence travel waits for in a saved copy.
		SettledRuns = {},
		-- owner: ReceiptService (v9, 0.3 WP1). Reward receipts already granted, so a
		-- retry/reconnect never grants twice: { [key] = { Kind, At } } (Util/ReceiptLedger)
		Receipts = {},
		-- owner: IdentityService (v10, 0.3 WP2). Lineage = Config/Lineages id ("" = not
		-- rolled yet; rolled once, saved before shown). Path = Config/Paths id ("" = none);
		-- PathChosen = the free first choice is used. PathXP = mastery progress (WP7 sources).
		-- v23 (0.46): Paths[pathId] = mastery XP of each other unlocked Path (M5.B1); Archive =
		-- saved identities { Lineage, Path } (A19 Essence Archive); Tickets = earned lineage
		-- roll tickets (A07). v32 (0.47 G-dual): Secondary = the dual-identity secondary
		-- lineage id ("" = none; a saved archive entry of another family, founder A2).
		-- v35 (0.48 founder amendment, Entry048): Creation = where the new character
		-- stands in its creation: "Awaken" (the free initial lineage roll is not yet
		-- revealed) | "School" (school selection) | "Done". Existing profiles with a
		-- lineage migrate to "Done" (Shared/Util/EntryRules, IdentityService).
		Identity = table.freeze({
			Lineage = "",
			Path = "",
			PathChosen = false,
			PathXP = 0,
			Paths = {},
			Archive = {},
			Tickets = 0,
			Secondary = "",
			Creation = "Awaken",
		}),
		-- owner: ExpeditionService (v11, 0.3 WP3). Completed = meaningful runs (A13 beginner
		-- protection); LastMapId / LastSettledAt = reentry cooldown (A14, os.time).
		-- v33 (0.47 H OB-G-46): Recent = the last Config/Endgame047.Recovery.HistoryKept run
		-- outcomes, newest last: { R = run id, O = outcome, At = settled (os.time),
		-- L = true when it was a counted loss (Util/RunHistory: no intentional death) }.
		Expedition = table.freeze({ Completed = 0, LastMapId = "", LastSettledAt = 0, Recent = {} }),
		-- owner: SigilService (v11, 0.3 WP3, A11). Credits = unused sigils; Armed = use on the
		-- next run; RunId + Items = the covered run and the items brought into it.
		-- Bought (v24, 0.46 M6.S1) = credits bought with an explicit coverage, oldest first:
		-- { { Cover = gold appraisal covered, Gold = true if paid with gold } }; other credits
		-- cover Config/Expedition.SigilCoverage.
		Sigils = table.freeze({ Credits = 0, Armed = false, RunId = "", Items = {}, Bought = {} }),
		-- owner: ContractService (v12, 0.3 WP7, F05). Boards per category, active instances.
		Contracts = table.freeze({ Boards = {}, Active = {}, Next = 0 }),
		-- owner: AscensionService (v12, 0.3 WP7). Rank 0-10, reset Lineage (F01), Proofs[rank].
		Ascension = table.freeze({ Rank = 0, Lineage = 0, AscendedAt = 0, Proofs = {} }),
		-- owner: OnboardingService (v13, 0.3 WP8). Done[step] = true; Skipped = for good.
		-- 0.46 WP16: optional Onboarding.Tutorial (owner TutorialService, created
		-- lazily for new players; Util/TutorialSteps.State, SaveGuard.RECORDS).
		Onboarding = table.freeze({ Done = {}, Skipped = false }),
		-- owner: PurchaseService (v14, 0.3 WP9, mock only). Paid rights, balances, subscriptions,
		-- undeliverable receipts kept for later, bounded purchase history (Util/Entitlements).
		Entitlements = table.freeze({ Owned = {}, Balances = {}, Subscriptions = {}, Pending = {}, History = {} }),
		-- owner: StorageService (v15, 0.3 completion). Pouch / Eternal hold items (one location
		-- each, audited); Quick = bag consumable uids; Presets["1"-"3"] = template ids per slot.
		-- owner: AchievementService (v16, 0.3 completion). Achievements[id] / Atlas[secretId] = os.time()
		Progress = table.freeze({ Achievements = {}, Atlas = {} }),
		-- owner: TradeService (v17, 0.3 completion). Escrow = listed items (audited location);
		-- Applied["<trade>:<step>"] = done; Open[tradeId] = still to finish (Util/TradeLedger).
		-- v24 (0.46): Orders[orderId] = open buy order (funds escrowed in the record);
		-- Gifts = gifts sent today (GC.F.8); Searches = saved market searches (QOL.40).
		Trades = table.freeze({
			Escrow = {},
			Applied = {},
			Open = {},
			Orders = {},
			Gifts = table.freeze({ Day = 0, Count = 0 }),
			Searches = {},
		}),
		-- owner: ProgressExtrasService (v18). Rested pool, login cycle, reputation, history, spell mastery.
		Extras = table.freeze({
			Rested = table.freeze({ Pool = 0, LastSeen = 0 }),
			Login = table.freeze({ LastDay = 0, Cycle = 0 }),
			-- v25 (0.46 M9.10 / CC.6): Veiled Exchange + Grand Exchange factions (Config/Factions)
			Reputation = table.freeze({ Watch = 0, Criminal = 0, Merchant = 0, Veiled = 0, Exchange = 0 }),
			History = {},
			Mastery = {}, -- v23: spellId -> mastery XP (M5.B5; was cast count)
			-- v31 (0.47 G02): spellId -> the equipped mastery choice id (Config/Mastery047);
			-- absent = the base spell. Trials are permanent unlocks "MasteryTrial_<spellId>".
			MasteryChoice = {},
			-- v23 (0.46, M9.21): personal records + lifetime totals
			Records = table.freeze({
				BestValue = 0,
				MostItems = 0,
				Totals = table.freeze({ Runs = 0, Extracted = 0, Died = 0, Arrested = 0, Gold = 0 }),
			}),
		}),
		-- owner: CrimeConsentService (v22, 0.46 GC B.1). Confirmed[category] = when the player
		-- confirmed that kind of crime once (Util/CrimeConsent); later ones apply at once.
		Conduct = table.freeze({ Confirmed = {} }),
		-- owner: SpellbookService (v21, 0.46 A10). Learned[spellId] = when it was learned
		-- (0 = before v21). Knowledge is permanent; only tomes are at risk (Util/Spellbook).
		-- v28 (0.47A): Starter = the school chosen once at the School Archive ("" = not yet;
		-- Config/SchoolStudy). The free Starter Kit's spell follows it.
		Spellbook = table.freeze({ Learned = {}, Starter = "" }),
		-- owner: SchoolStudyService (v28, 0.47A public school study). Active = false or
		-- { Id, EndsAt } (one study at a time); Proven = highest region tier extracted from.
		Study = table.freeze({ Active = false, Proven = 0 }),
		-- owner: ProfessionService (v30, 0.47 F professions; Shared/Util/ProfessionRules).
		-- Xp[track] lifetime profession xp (kept by Ascension); Day + Daily["<track>:<target>"]
		-- + Done[actionKey]: today's per-target xp and credited outcomes; Garden[slot] =
		-- { P = profileId, At = plantedAt }; Restored[profileId] = committed restorations.
		Professions = table.freeze({ Xp = {}, Day = 0, Daily = {}, Done = {}, Garden = {}, Restored = {} }),
		-- owner: DownedService (v20, 0.45 AE-SEC-004). BountyPairs["<officer>:<target>"] = last
		-- bounty paid (os.time); kept in the officer's save so repeat suppression survives restarts.
		-- v23 (0.46): WatchXP = Watch rank progress (GC B.23).
		Law = table.freeze({ BountyPairs = {}, WatchXP = 0 }),
		-- owner: SettingsService (v23, 0.46 FD42.42). Prefs[key] = value (Util/SettingsRules).
		-- v34 (0.48 WP00): Layout[controlId] = { X, Y, S } custom touch control placement
		-- (scale offsets + size factor, validated by Shared/Util/SettingsRules; absent = default).
		Settings = table.freeze({ Prefs = {}, Layout = {} }),
		-- v34 (0.48 WP00, docs/audits/0.48/CONTRACTS.md). Player-experience state; grants nothing.
		--   Discovery[featureId] = state (1 encountered, 2 explained, 3 dismissed, 4 used);
		--     owner DiscoveryService. Mode = "Full" | "Brief" | "Off" hint level.
		--   Guide: owner AdventureGuideService. Pins = { goalKey } (first = highlighted),
		--     Primary = the stable current recommendation key ("" none), Interests = { tag },
		--     Session = "" | "Quick" | "Long", Dismissed[key] = os.time, Mode = "Full" | "Minimal" | "Hidden".
		--   Favorites[uid] = true: owner FavoriteService (marks only; never loss immunity).
		--   Return: owner ReturnService. LastSeen = last session end (os.time), RecapAt = last recap shown.
		Experience = table.freeze({
			Discovery = {},
			DiscoveryMode = "Full",
			Guide = table.freeze({
				Pins = {},
				Primary = "",
				Interests = {},
				Session = "",
				Dismissed = {},
				Mode = "Full",
			}),
			Favorites = {},
			Return = table.freeze({ LastSeen = 0, RecapAt = 0 }),
		}),
		-- owner: InventoryService (v23, 0.46 FB.14). Inbox = items owed to the player (sigil
		-- restorations, rewards, mock purchases) that didn't fit the stash: an audited item
		-- location, protected, never expires; RequestRecoveryClaim moves them into the stash
		-- when there is room. Items carry `rs` = where they came from.
		Recovery = table.freeze({ Inbox = {} }),
		-- owner: SocialService (v23, 0.46 QOL.50). Recent[userId] = { Name, At } squad mates.
		-- Privacy (v24, 0.46 FD42.55): who may send squad invites, trade requests, duel
		-- challenges, inspect you or see your emotes: "Everyone" | "Friends" | "Nobody".
		Social = table.freeze({
			Recent = {},
			Privacy = table.freeze({
				Invites = "Everyone",
				Trades = "Everyone",
				Duels = "Everyone",
				Inspect = "Everyone",
				Emotes = "Everyone",
			}),
		}),
		-- owner: PropertyService (v18). Migrated from House by Util/HousingMigration; Chests hold items.
		Property = table.freeze({
			Id = "TavernRoom",
			Neighborhood = "Willowbrook",
			Visits = "Private",
			Chests = {},
			MigratedFrom = 0,
		}),
		Storage = table.freeze({ Pouch = {}, Eternal = {}, Quick = { "", "", "", "" }, Presets = {}, PouchBefore = {} }),
		-- owner: ResearchService. Done = finished research ids; Active = { Id, EndsAt } while running
		-- Queue (v26, 0.46 M8.27) = paid research waiting to start: { { Id, Seconds } } (Util/JobRules)
		Research = table.freeze({
			Done = {},
			Queue = {},
		}),
		-- owner: CraftingService (v26, 0.46 M8.22 / QOL.13). Jobs[facility] = { Recipe, EndsAt } (one
		-- timed job per facility, paid at start); Tracked = recipe ids the player tracks.
		Crafting = table.freeze({ Jobs = {}, Tracked = {} }),
		-- owner: BusinessService (v26, 0.46 M8.28 / FB.24). Owned[businessId] = tier 1-3;
		-- LastCollected = when the shared till was emptied (Util/BusinessRules). FB.25: a v25
		-- Alchemy Lab became Owned.PotionDistillery at the same tier.
		Businesses = table.freeze({ Owned = {}, LastCollected = 0 }),
		-- owner: EstateService (v26, 0.46 M8.14 / WS.18). Showcase = opted in to the public showcase
		-- and directory; Recommends = recommendations received; Recommended[ownerUserId] = day you
		-- last recommended them; Community = today's community activity hand-ins.
		Estate = table.freeze({
			Showcase = false,
			Recommends = 0,
			Recommended = {},
			Community = table.freeze({ Day = 0, Count = 0 }),
		}),
		-- owner: UnlockService (v3). Permanent unlocks: "Lore_<n>", "Cosmetic_<id>",
		-- "Furniture_<id>" -> true. Never lost.
		Unlocks = {},
		-- owner: InventoryService (v4). Crafting materials (Config/Crafting), stash only
		Materials = table.freeze({ Cloth = 0, Metal = 0, Glass = 0, Wood = 0, Gem = 0, Bone = 0, Essence = 0 }),
		-- owner: UnlockService (v3). Worn cosmetic per slot (Config/Cosmetics id, "" = none)
		Cosmetics = table.freeze({
			Hat = "",
			Dye = "",
			Trail = "",
			BroomSkin = "",
			Aura = "",
			Title = "",
			WandSkin = "", -- v27, 0.46 M12.9
			CastEffect = "",
			ImpactEffect = "",
			ExtractEffect = "",
		}),
		Stats = table.freeze({ -- owner: RaidService (:CountStat); v25 adds the achievement counters (M9.9)
			Raids = 0,
			Extractions = 0,
			Deaths = 0,
			Arrests = 0,
			Kills = 0,
			Bosses = 0,
			Burglaries = 0,
			TreasureMaps = 0,
			Crafts = 0,
			Trades = 0,
			GoldEarned = 0,
			CleanExtractions = 0,
			CloseCalls = 0,
		}),
	}),
})
