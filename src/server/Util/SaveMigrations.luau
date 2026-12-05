--!strict
-- Save-data migrations (CODING.md §9). The save format stays with players
-- forever, so every change to Config/Data.Template:
--   1. bumps Template.DataVersion by 1, and
--   2. adds one step here: Steps[n] upgrades a save from version n to n+1
--      (rename / move / fill fields; adding a plain field with a default is
--      also handled by ProfileStore's Reconcile, but still gets a step,
--      even an empty one, so the version history stays complete).
-- tests/SaveData.spec.luau fails if the template's shape changes without
-- this, and records each version's shape.

local HousingMigration = require(script.Parent.HousingMigration)
local ItemLedger = require(script.Parent.ItemLedger)
local Spellbook = require(script.Parent.Spellbook)

export type Step = (data: any) -> ()

-- Fishing was retired in 0.3 and its quest became River Delivery in 0.4:
-- a completed FishingForDinner counts as a completed RiverDelivery. Keeps the
-- source entry, never overwrites an existing RiverDelivery, ignores bad values.
local function carryRiverDelivery(data: any)
	local done = if type(data.Quests) == "table" then data.Quests.Done else nil
	local completedAt = if type(done) == "table" then done.FishingForDinner else nil
	if type(completedAt) == "number" and completedAt > 0 and completedAt < math.huge and done.RiverDelivery == nil then
		done.RiverDelivery = completedAt
	end
end

local Steps: { Step } = {
	-- v1 -> v2: wand and trinket slots (UPDATE_0.2 WP2)
	function(data)
		data.Equipped = data.Equipped or {}
		data.Equipped.Wand = data.Equipped.Wand or false
		data.Equipped.Trinket = data.Equipped.Trinket or false
	end,
	-- v2 -> v3: unlocks and worn cosmetics (UPDATE_0.2 WP3)
	function(data)
		data.Unlocks = data.Unlocks or {}
		data.Cosmetics = data.Cosmetics or { Hat = "", Dye = "", Trail = "", BroomSkin = "", Aura = "", Title = "" }
	end,
	-- v3 -> v4: crafting materials (UPDATE_0.2 WP4)
	function(data)
		data.Materials = data.Materials or {}
		for _, material in { "Cloth", "Metal", "Glass", "Wood", "Gem", "Bone", "Essence" } do
			data.Materials[material] = data.Materials[material] or 0
		end
	end,
	-- v4 -> v5: trophy wall and furniture (UPDATE_0.2 WP5)
	function(data)
		data.Trophies = data.Trophies or {}
		data.House = data.House or { Tier = 0, Buildings = {} }
		data.House.Furniture = data.House.Furniture or { Seat = "", Wall = "", Light = "", Floor = "" }
	end,
	-- v5 -> v6: wizard level (UPDATE_0.2 WP6)
	function(data)
		data.Level = data.Level or 1
		data.XP = data.XP or 0
		data.Grimoire = data.Grimoire or {}
	end,
	-- v6 -> v7: quests (UPDATE_0.2 WP7)
	function(data)
		data.Quests = data.Quests or { Active = {}, Done = {} }
	end,
	-- v7 -> v8: durable run settlement records (0.25 corrective H01)
	function(data)
		data.Settlements = data.Settlements or {}
	end,
	-- v8 -> v9: reward receipts (0.3 WP1, ReceiptService)
	function(data)
		data.Receipts = data.Receipts or {}
	end,
	-- v9 -> v10: lineage + Path identity (0.3 WP2, IdentityService). Empty =
	-- not rolled yet; nothing is rolled here (only on a live load, flag on).
	function(data)
		data.Identity = data.Identity or { Lineage = "", Path = "", PathChosen = false, PathXP = 0 }
	end,
	-- v10 -> v11: expedition record + Restoration Sigils (0.3 WP3); Personal
	-- Vault 50 slots (never lowers a bigger stash).
	function(data)
		data.Expedition = data.Expedition or { Completed = 0, LastMapId = "", LastSettledAt = 0 }
		data.Sigils = data.Sigils or { Credits = 0, Armed = false, RunId = "", Items = {} }
		if type(data.StashSlots) == "number" and data.StashSlots < 50 then
			data.StashSlots = 50
		end
	end,
	-- v11 -> v12: contract board + Ascension record (0.3 WP7)
	function(data)
		data.Contracts = data.Contracts or { Boards = {}, Active = {}, Next = 0 }
		data.Ascension = data.Ascension or { Rank = 0, Lineage = 0, AscendedAt = 0, Proofs = {} }
	end,
	-- v12 -> v13: onboarding goals (0.3 WP8). Existing players who already
	-- played a run count as past the tutorial (no banner for veterans).
	function(data)
		if not data.Onboarding then
			local veteran = type(data.Stats) == "table" and (data.Stats.Raids or 0) > 0
			data.Onboarding = { Done = {}, Skipped = veteran }
		end
	end,
	-- v13 -> v14: entitlements (0.3 WP9, mock purchases only)
	function(data)
		data.Entitlements = data.Entitlements
			or { Owned = {}, Balances = {}, Subscriptions = {}, Pending = {}, History = {} }
	end,
	-- v14 -> v15: pouch, Eternal Vault, quick slots, presets (0.3 completion)
	function(data)
		data.Storage = data.Storage
			or { Pouch = {}, Eternal = {}, Quick = { "", "", "", "" }, Presets = {}, PouchBefore = {} }
	end,
	-- v15 -> v16: achievements + Atlas (0.3 completion)
	function(data)
		data.Progress = data.Progress or { Achievements = {}, Atlas = {} }
	end,
	-- v16 -> v17: direct trades (0.3 completion; Market flag off)
	function(data)
		data.Trades = data.Trades or { Escrow = {}, Applied = {}, Open = {} }
	end,
	-- v17 -> v18: progression extras + the approved housing migration
	-- (0.25 House -> Property; House is kept untouched for rollback)
	function(data)
		data.Extras = data.Extras
			or {
				Rested = { Pool = 0, LastSeen = 0 },
				Login = { LastDay = 0, Cycle = 0 },
				Reputation = { Watch = 0, Criminal = 0, Merchant = 0 },
				History = {},
				Mastery = {},
			}
		if not data.Property then
			local plan = HousingMigration.plan(data.House)
			data.Property = {
				Id = plan.property,
				Neighborhood = plan.neighborhood,
				Visits = "Private",
				Chests = {},
				MigratedFrom = plan.sourceTier,
			}
		end
	end,
	-- v18 -> v19: carry historical Fishing for Dinner completion forward.
	-- Keep the source history and leave active quests and rewards alone.
	function(data)
		carryRiverDelivery(data)
	end,
	-- v19 -> v20 (0.45 security, renumbered at integration): settled-run evidence
	-- for travel (AE-SEC-001) and durable repeat-bounty history (AE-SEC-004).
	-- Two different v19 shapes exist: the world line (above step) and the
	-- pre-integration security line, whose v19 step added these two fields but
	-- never carried Fishing for Dinner forward. Fill only what is missing, and
	-- carry the quest history again (the carry only writes an absent entry), so
	-- both shapes end at the same v20 without losing data.
	function(data)
		if type(data.SettledRuns) ~= "table" then
			data.SettledRuns = {}
		end
		if type(data.Law) ~= "table" then
			data.Law = { BountyPairs = {} }
		elseif type(data.Law.BountyPairs) ~= "table" then
			data.Law.BountyPairs = {}
		end
		carryRiverDelivery(data)
	end,
	-- v20 -> v21 (0.46, A10): spell knowledge. Every tome held outside a run
	-- (stash, bag for next run, equipped) is learned, stamped 0. Write-if-absent.
	function(data)
		Spellbook.seed(data, 0)
	end,
	-- v21 -> v22 (0.46, GC B.1): first-crime confirmations, none yet (write-if-absent)
	function(data)
		if type(data.Conduct) ~= "table" then
			data.Conduct = { Confirmed = {} }
		elseif type(data.Conduct.Confirmed) ~= "table" then
			data.Conduct.Confirmed = {}
		end
	end,
	-- v22 -> v23 (0.46 WP16): records + lifetime totals, saved settings, recovery inbox,
	-- recent players, extra Paths / Essence Archive / tickets, Watch XP (write-if-absent).
	-- Spell mastery becomes XP (old cast counts x 10 per use); the rested pool becomes
	-- rested seconds, so an old XP pool restarts at 0.
	function(data)
		local function tab(parent: any, key: string): any
			if type(parent[key]) ~= "table" then
				parent[key] = {}
			end
			return parent[key]
		end
		local function num(parent: any, key: string)
			if type(parent[key]) ~= "number" then
				parent[key] = 0
			end
		end
		local extras = tab(data, "Extras")
		local records = tab(extras, "Records")
		num(records, "BestValue")
		num(records, "MostItems")
		local totals = tab(records, "Totals")
		for _, key in { "Runs", "Extracted", "Died", "Arrested", "Gold" } do
			num(totals, key)
		end
		for spellId, casts in tab(extras, "Mastery") do
			if type(casts) == "number" then
				extras.Mastery[spellId] = casts * 10
			end
		end
		if type(extras.Rested) == "table" then
			extras.Rested.Pool = 0
		end
		tab(tab(data, "Settings"), "Prefs")
		tab(tab(data, "Recovery"), "Inbox")
		tab(tab(data, "Social"), "Recent")
		local identity = data.Identity
		if type(identity) == "table" then
			tab(identity, "Paths")
			tab(identity, "Archive")
			num(identity, "Tickets")
		end
		num(tab(data, "Law"), "WatchXP")
	end,
	-- v23 -> v24 (0.46 WP16): gold-bought Sigil coverage, buy orders, gift counter,
	-- saved market searches, social privacy (write-if-absent; defaults = everyone).
	function(data)
		local function tab(parent: any, key: string): any
			if type(parent[key]) ~= "table" then
				parent[key] = {}
			end
			return parent[key]
		end
		tab(tab(data, "Sigils"), "Bought")
		local trades = tab(data, "Trades")
		tab(trades, "Orders")
		tab(trades, "Searches")
		local gifts = tab(trades, "Gifts")
		gifts.Day = if type(gifts.Day) == "number" then gifts.Day else 0
		gifts.Count = if type(gifts.Count) == "number" then gifts.Count else 0
		local privacy = tab(tab(data, "Social"), "Privacy")
		for _, key in { "Invites", "Trades", "Duels", "Inspect", "Emotes" } do
			if type(privacy[key]) ~= "string" then
				privacy[key] = "Everyone"
			end
		end
	end,
	-- v24 -> v25 (0.46 WP16): achievement counters in Stats (M9.9), Veiled / Grand
	-- Exchange reputation (M9.10), achievement titles become wearable cosmetics
	-- (were "Title_<x>" unlocks no slot could show). Write-if-absent.
	function(data)
		if type(data.Stats) ~= "table" then
			data.Stats = {}
		end
		for _, key in
			{
				"Kills",
				"Bosses",
				"Burglaries",
				"TreasureMaps",
				"Crafts",
				"Trades",
				"GoldEarned",
				"CleanExtractions",
				"CloseCalls",
			}
		do
			if type(data.Stats[key]) ~= "number" then
				data.Stats[key] = 0
			end
		end
		if type(data.Extras) == "table" and type(data.Extras.Reputation) == "table" then
			for _, key in { "Veiled", "Exchange" } do
				if type(data.Extras.Reputation[key]) ~= "number" then
					data.Extras.Reputation[key] = 0
				end
			end
		end
		if type(data.Unlocks) == "table" then
			for _, title in { "Seasoned", "Lawbringer", "Collector" } do
				if data.Unlocks[`Title_{title}`] ~= nil and data.Unlocks[`Cosmetic_Title{title}`] == nil then
					data.Unlocks[`Cosmetic_Title{title}`] = data.Unlocks[`Title_{title}`]
				end
			end
		end
	end,
	-- v25 -> v26 (0.46 WP11 housing): house themes + free-placed decor (M8.6 / M8.7),
	-- research queue (M8.27), timed crafting jobs + tracked recipes (M8.22 / QOL.13),
	-- passive businesses (M8.28) and the estate record (M8.14 / WS.18). Write-if-absent.
	-- FB.25: an Alchemy Lab becomes the Potion Distillery business at the same tier
	-- (free; its till keeps its LastCollected) and leaves the building list.
	function(data)
		if type(data.House) == "table" then
			if type(data.House.Theme) ~= "table" then
				data.House.Theme = { Interior = "", Exterior = "" }
			end
			if type(data.House.Decor) ~= "table" then
				data.House.Decor = {}
			end
		end
		if type(data.Research) == "table" and type(data.Research.Queue) ~= "table" then
			data.Research.Queue = {}
		end
		if type(data.Crafting) ~= "table" then
			data.Crafting = { Jobs = {}, Tracked = {} }
		end
		if type(data.Estate) ~= "table" then
			data.Estate = { Showcase = false, Recommends = 0, Recommended = {}, Community = { Day = 0, Count = 0 } }
		end
		if type(data.Businesses) ~= "table" then
			local businesses = { Owned = {}, LastCollected = 0 }
			local buildings = type(data.House) == "table" and data.House.Buildings
			if type(buildings) == "table" then
				for index = #buildings, 1, -1 do
					local building = buildings[index]
					if type(building) == "table" and building.Type == "AlchemyLab" then
						local level = math.clamp(math.floor(tonumber(building.Level) or 1), 1, 3)
						businesses.Owned.PotionDistillery = math.max(businesses.Owned.PotionDistillery or 0, level)
						businesses.LastCollected = tonumber(building.LastCollected) or 0
						table.remove(buildings, index)
					end
				end
			end
			data.Businesses = businesses
		end
	end,
	-- v26 -> v27 (0.46 M12.9): four cosmetic slots (WandSkin, CastEffect, ImpactEffect,
	-- ExtractEffect), empty. Write-if-absent. (FB.14 uses the v23 Recovery.Inbox.)
	function(data)
		if type(data.Cosmetics) == "table" then
			for _, slot in { "WandSkin", "CastEffect", "ImpactEffect", "ExtractEffect" } do
				if type(data.Cosmetics[slot]) ~= "string" then
					data.Cosmetics[slot] = ""
				end
			end
		end
	end,
	-- 27 -> 28 (0.47A schools): Spellbook.Starter = "" (no school chosen, the kit
	-- keeps Fireball) and the public study record. A wizard who already
	-- extracted at least once counts as proven for tier 1 (no tier is
	-- guessed beyond that). Write-if-absent.
	function(data)
		if type(data.Spellbook) == "table" and type(data.Spellbook.Starter) ~= "string" then
			data.Spellbook.Starter = ""
		end
		if type(data.Study) ~= "table" then
			local totals = type(data.Extras) == "table"
				and type(data.Extras.Records) == "table"
				and data.Extras.Records.Totals
			local extracted = type(totals) == "table" and tonumber(totals.Extracted) or 0
			data.Study = { Active = false, Proven = if extracted > 0 then 1 else 0 }
		end
	end,
	-- 28 -> 29 (0.47 E OB-E-22): item instances may carry `u = true`
	-- (unidentified until appraised). Every item that existed before v29 is
	-- identified: any stray `u` is removed. Nothing else changes.
	function(data)
		for _, at in ItemLedger.locations(data) do
			if type(at.item) == "table" and at.item.u ~= nil then
				at.item.u = nil
			end
		end
	end,
	-- 29 -> 30 (0.47 F professions): the empty profession record (no xp, no crop,
	-- no restoration yet). Nothing before v30 earned profession xp. Write-if-absent.
	function(data)
		if type(data.Professions) ~= "table" then
			data.Professions = { Xp = {}, Day = 0, Daily = {}, Done = {}, Garden = {}, Restored = {} }
		end
	end,
	-- 30 -> 31 (0.47 G02 spell mastery choices): the empty equipped-choice map
	-- (nobody chose before v31, every spell keeps its base). Mastery XP is not
	-- touched. Write-if-absent.
	function(data)
		if type(data.Extras) == "table" and type(data.Extras.MasteryChoice) ~= "table" then
			data.Extras.MasteryChoice = {}
		end
	end,
	-- 31 -> 32 (0.47 G-dual): no dual-identity secondary yet (nobody could choose
	-- one before v32). Everything else in Identity is kept. Write-if-absent.
	function(data)
		if type(data.Identity) == "table" and type(data.Identity.Secondary) ~= "string" then
			data.Identity.Secondary = ""
		end
	end,
	-- 32 -> 33 (0.47 H OB-G-46 / OB-G-52): an empty recent-run outcome history
	-- (no earlier run is reconstructed: nothing guessed, so no veteran recovery
	-- streak can come from before v33). Settlement records may now carry
	-- Evidence / LossClass / LostReal (optional; older records have none and
	-- fail closed). Everything else in Expedition is kept. Write-if-absent.
	function(data)
		if type(data.Expedition) == "table" and type(data.Expedition.Recent) ~= "table" then
			data.Expedition.Recent = {}
		end
	end,
	-- v34 (0.48 WP00): Settings.Layout (custom touch layout) and the Experience block
	-- (Discovery / Guide / Favorites / Return). Additive, write-if-absent: nothing
	-- existing changes, nothing is granted, unknown fields are kept.
	function(data)
		if type(data.Settings) == "table" and type(data.Settings.Layout) ~= "table" then
			data.Settings.Layout = {}
		end
		if type(data.Experience) ~= "table" then
			data.Experience = {}
		end
		local experience = data.Experience
		if type(experience.Discovery) ~= "table" then
			experience.Discovery = {}
		end
		if type(experience.DiscoveryMode) ~= "string" then
			experience.DiscoveryMode = "Full"
		end
		if type(experience.Guide) ~= "table" then
			experience.Guide = {}
		end
		local guide = experience.Guide
		guide.Pins = if type(guide.Pins) == "table" then guide.Pins else {}
		guide.Primary = if type(guide.Primary) == "string" then guide.Primary else ""
		guide.Interests = if type(guide.Interests) == "table" then guide.Interests else {}
		guide.Session = if type(guide.Session) == "string" then guide.Session else ""
		guide.Dismissed = if type(guide.Dismissed) == "table" then guide.Dismissed else {}
		guide.Mode = if type(guide.Mode) == "string" then guide.Mode else "Full"
		if type(experience.Favorites) ~= "table" then
			experience.Favorites = {}
		end
		if type(experience.Return) ~= "table" then
			experience.Return = { LastSeen = 0, RecapAt = 0 }
		end
	end,
	-- v35 (0.48 founder amendment, Entry048): Identity.Creation. A profile that
	-- already has a lineage finished creation long ago ("Done"); one without
	-- a lineage never had its free initial roll ("Awaken"). Write-if-absent,
	-- nothing is granted or rolled here.
	function(data)
		local identity = data.Identity
		if type(identity) == "table" and type(identity.Creation) ~= "string" then
			local lineage = identity.Lineage
			identity.Creation = if type(lineage) == "string" and lineage ~= "" then "Done" else "Awaken"
		end
	end,
}

local SaveMigrations = {}

SaveMigrations.Steps = Steps

-- Upgrades `data` in place to the newest version (#Steps + 1).
function SaveMigrations.run(data: any)
	local version = if typeof(data.DataVersion) == "number" then data.DataVersion else 1
	for step = version, #Steps do
		Steps[step](data)
	end
	data.DataVersion = #Steps + 1
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, entry in value do
		copy[deepCopy(key)] = deepCopy(entry)
	end
	return copy
end

-- All-or-nothing upgrade (0.45): the steps run on a copy, and `data` changes
-- only if every step succeeded. A failing step leaves `data` exactly as it
-- was loaded, so the caller can refuse + quarantine the save instead of a
-- half-migrated profile being autosaved. `steps` is for tests only.
function SaveMigrations.runAtomic(data: any, steps: { (any) -> () }?): (boolean, string?)
	local list = steps or Steps
	local copy = deepCopy(data)
	local ok, err = pcall(function()
		local version = if typeof(copy.DataVersion) == "number" then copy.DataVersion else 1
		for step = version, #list do
			list[step](copy)
		end
		copy.DataVersion = #list + 1
	end)
	if not ok then
		return false, tostring(err)
	end
	for key in data do
		data[key] = nil
	end
	for key, value in copy do
		data[key] = value
	end
	return true, nil
end

return SaveMigrations
