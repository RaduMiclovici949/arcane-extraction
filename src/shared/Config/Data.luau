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

	-- What a brand-new player starts with.
	Template = table.freeze({
		DataVersion = 1, -- for future migrations
		Gold = 0, -- owner: DataService (AddGold / TrySpendGold)
		Stash = {}, -- owner: InventoryService (not built yet)
		StashSlots = 30, -- owner: InventoryService
		Stats = table.freeze({ -- owner: RaidService (not built yet)
			Raids = 0,
			Extractions = 0,
			Deaths = 0,
		}),
	}),
})
