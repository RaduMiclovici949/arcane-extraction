--!strict
-- Guards the save format (CODING.md §9): the template's shape is recorded per
-- DataVersion. If you change Config/Data.Template, this fails until you
-- 1) bump Template.DataVersion, 2) add a step to Util/SaveMigrations, and
-- 3) add the new shape below under the new version.

-- Shape of the template for each DataVersion: every key path and its type.
local SHAPES: { [number]: string } = {
	[8] = table.concat({
		"ClaimTimes:table",
		"Cosmetics:table",
		"Cosmetics.Aura:string",
		"Cosmetics.BroomSkin:string",
		"Cosmetics.Dye:string",
		"Cosmetics.Hat:string",
		"Cosmetics.Title:string",
		"Cosmetics.Trail:string",
		"DataVersion:number",
		"Equipped:table",
		"Equipped.Armor:boolean",
		"Equipped.Bag:boolean",
		"Equipped.Spells:table",
		"Equipped.Trinket:boolean",
		"Equipped.Wand:boolean",
		"Gold:number",
		"House:table",
		"House.Buildings:table",
		"House.Tier:number",
		"NewPlayerItemsGiven:boolean",
		"OwnedBrooms:table",
		"Packed:table",
		"Research:table",
		"Research.Done:table",
		"Stash:table",
		"StashSlots:number",
		"Stats:table",
		"Stats.Arrests:number",
		"Stats.Deaths:number",
		"Stats.Extractions:number",
		"Stats.Raids:number",
		"Unlocks:table",
		"Materials:table",
		"Materials.Bone:number",
		"Materials.Cloth:number",
		"Materials.Essence:number",
		"Materials.Gem:number",
		"Materials.Glass:number",
		"Materials.Metal:number",
		"Materials.Wood:number",
		"House.Furniture:table",
		"House.Furniture.Floor:string",
		"House.Furniture.Light:string",
		"House.Furniture.Seat:string",
		"House.Furniture.Wall:string",
		"Trophies:table",
		"Grimoire:table",
		"Level:number",
		"XP:number",
		"Quests:table",
		"Quests.Active:table",
		"Quests.Done:table",
		"Settlements:table",
	}, "\n"),
	[7] = table.concat({
		"ClaimTimes:table",
		"Cosmetics:table",
		"Cosmetics.Aura:string",
		"Cosmetics.BroomSkin:string",
		"Cosmetics.Dye:string",
		"Cosmetics.Hat:string",
		"Cosmetics.Title:string",
		"Cosmetics.Trail:string",
		"DataVersion:number",
		"Equipped:table",
		"Equipped.Armor:boolean",
		"Equipped.Bag:boolean",
		"Equipped.Spells:table",
		"Equipped.Trinket:boolean",
		"Equipped.Wand:boolean",
		"Gold:number",
		"House:table",
		"House.Buildings:table",
		"House.Tier:number",
		"NewPlayerItemsGiven:boolean",
		"OwnedBrooms:table",
		"Packed:table",
		"Research:table",
		"Research.Done:table",
		"Stash:table",
		"StashSlots:number",
		"Stats:table",
		"Stats.Arrests:number",
		"Stats.Deaths:number",
		"Stats.Extractions:number",
		"Stats.Raids:number",
		"Unlocks:table",
		"Materials:table",
		"Materials.Bone:number",
		"Materials.Cloth:number",
		"Materials.Essence:number",
		"Materials.Gem:number",
		"Materials.Glass:number",
		"Materials.Metal:number",
		"Materials.Wood:number",
		"House.Furniture:table",
		"House.Furniture.Floor:string",
		"House.Furniture.Light:string",
		"House.Furniture.Seat:string",
		"House.Furniture.Wall:string",
		"Trophies:table",
		"Grimoire:table",
		"Level:number",
		"XP:number",
		"Quests:table",
		"Quests.Active:table",
		"Quests.Done:table",
	}, "\n"),
	[6] = table.concat({
		"ClaimTimes:table",
		"Cosmetics:table",
		"Cosmetics.Aura:string",
		"Cosmetics.BroomSkin:string",
		"Cosmetics.Dye:string",
		"Cosmetics.Hat:string",
		"Cosmetics.Title:string",
		"Cosmetics.Trail:string",
		"DataVersion:number",
		"Equipped:table",
		"Equipped.Armor:boolean",
		"Equipped.Bag:boolean",
		"Equipped.Spells:table",
		"Equipped.Trinket:boolean",
		"Equipped.Wand:boolean",
		"Gold:number",
		"House:table",
		"House.Buildings:table",
		"House.Tier:number",
		"NewPlayerItemsGiven:boolean",
		"OwnedBrooms:table",
		"Packed:table",
		"Research:table",
		"Research.Done:table",
		"Stash:table",
		"StashSlots:number",
		"Stats:table",
		"Stats.Arrests:number",
		"Stats.Deaths:number",
		"Stats.Extractions:number",
		"Stats.Raids:number",
		"Unlocks:table",
		"Materials:table",
		"Materials.Bone:number",
		"Materials.Cloth:number",
		"Materials.Essence:number",
		"Materials.Gem:number",
		"Materials.Glass:number",
		"Materials.Metal:number",
		"Materials.Wood:number",
		"House.Furniture:table",
		"House.Furniture.Floor:string",
		"House.Furniture.Light:string",
		"House.Furniture.Seat:string",
		"House.Furniture.Wall:string",
		"Trophies:table",
		"Grimoire:table",
		"Level:number",
		"XP:number",
	}, "\n"),
	[5] = table.concat({
		"ClaimTimes:table",
		"Cosmetics:table",
		"Cosmetics.Aura:string",
		"Cosmetics.BroomSkin:string",
		"Cosmetics.Dye:string",
		"Cosmetics.Hat:string",
		"Cosmetics.Title:string",
		"Cosmetics.Trail:string",
		"DataVersion:number",
		"Equipped:table",
		"Equipped.Armor:boolean",
		"Equipped.Bag:boolean",
		"Equipped.Spells:table",
		"Equipped.Trinket:boolean",
		"Equipped.Wand:boolean",
		"Gold:number",
		"House:table",
		"House.Buildings:table",
		"House.Tier:number",
		"NewPlayerItemsGiven:boolean",
		"OwnedBrooms:table",
		"Packed:table",
		"Research:table",
		"Research.Done:table",
		"Stash:table",
		"StashSlots:number",
		"Stats:table",
		"Stats.Arrests:number",
		"Stats.Deaths:number",
		"Stats.Extractions:number",
		"Stats.Raids:number",
		"Unlocks:table",
		"Materials:table",
		"Materials.Bone:number",
		"Materials.Cloth:number",
		"Materials.Essence:number",
		"Materials.Gem:number",
		"Materials.Glass:number",
		"Materials.Metal:number",
		"Materials.Wood:number",
		"House.Furniture:table",
		"House.Furniture.Floor:string",
		"House.Furniture.Light:string",
		"House.Furniture.Seat:string",
		"House.Furniture.Wall:string",
		"Trophies:table",
	}, "\n"),
	[4] = table.concat({
		"ClaimTimes:table",
		"Cosmetics:table",
		"Cosmetics.Aura:string",
		"Cosmetics.BroomSkin:string",
		"Cosmetics.Dye:string",
		"Cosmetics.Hat:string",
		"Cosmetics.Title:string",
		"Cosmetics.Trail:string",
		"DataVersion:number",
		"Equipped:table",
		"Equipped.Armor:boolean",
		"Equipped.Bag:boolean",
		"Equipped.Spells:table",
		"Equipped.Trinket:boolean",
		"Equipped.Wand:boolean",
		"Gold:number",
		"House:table",
		"House.Buildings:table",
		"House.Tier:number",
		"NewPlayerItemsGiven:boolean",
		"OwnedBrooms:table",
		"Packed:table",
		"Research:table",
		"Research.Done:table",
		"Stash:table",
		"StashSlots:number",
		"Stats:table",
		"Stats.Arrests:number",
		"Stats.Deaths:number",
		"Stats.Extractions:number",
		"Stats.Raids:number",
		"Unlocks:table",
		"Materials:table",
		"Materials.Bone:number",
		"Materials.Cloth:number",
		"Materials.Essence:number",
		"Materials.Gem:number",
		"Materials.Glass:number",
		"Materials.Metal:number",
		"Materials.Wood:number",
	}, "\n"),
	[3] = table.concat({
		"ClaimTimes:table",
		"Cosmetics:table",
		"Cosmetics.Aura:string",
		"Cosmetics.BroomSkin:string",
		"Cosmetics.Dye:string",
		"Cosmetics.Hat:string",
		"Cosmetics.Title:string",
		"Cosmetics.Trail:string",
		"DataVersion:number",
		"Equipped:table",
		"Equipped.Armor:boolean",
		"Equipped.Bag:boolean",
		"Equipped.Spells:table",
		"Equipped.Trinket:boolean",
		"Equipped.Wand:boolean",
		"Gold:number",
		"House:table",
		"House.Buildings:table",
		"House.Tier:number",
		"NewPlayerItemsGiven:boolean",
		"OwnedBrooms:table",
		"Packed:table",
		"Research:table",
		"Research.Done:table",
		"Stash:table",
		"StashSlots:number",
		"Stats:table",
		"Stats.Arrests:number",
		"Stats.Deaths:number",
		"Stats.Extractions:number",
		"Stats.Raids:number",
		"Unlocks:table",
	}, "\n"),
	[2] = table.concat({
		"ClaimTimes:table",
		"DataVersion:number",
		"Equipped:table",
		"Equipped.Armor:boolean",
		"Equipped.Bag:boolean",
		"Equipped.Spells:table",
		"Equipped.Trinket:boolean",
		"Equipped.Wand:boolean",
		"Gold:number",
		"House:table",
		"House.Buildings:table",
		"House.Tier:number",
		"NewPlayerItemsGiven:boolean",
		"OwnedBrooms:table",
		"Packed:table",
		"Research:table",
		"Research.Done:table",
		"Stash:table",
		"StashSlots:number",
		"Stats:table",
		"Stats.Arrests:number",
		"Stats.Deaths:number",
		"Stats.Extractions:number",
		"Stats.Raids:number",
	}, "\n"),
	[1] = table.concat({
		"ClaimTimes:table",
		"DataVersion:number",
		"Equipped:table",
		"Equipped.Armor:boolean",
		"Equipped.Bag:boolean",
		"Equipped.Spells:table",
		"Gold:number",
		"House:table",
		"House.Buildings:table",
		"House.Tier:number",
		"NewPlayerItemsGiven:boolean",
		"OwnedBrooms:table",
		"Packed:table",
		"Research:table",
		"Research.Done:table",
		"Stash:table",
		"StashSlots:number",
		"Stats:table",
		"Stats.Arrests:number",
		"Stats.Deaths:number",
		"Stats.Extractions:number",
		"Stats.Raids:number",
	}, "\n"),
}

-- v9 (0.3 WP1): + Receipts
SHAPES[9] = SHAPES[8] .. "\nReceipts:table"
-- v10 (0.3 WP2): + Identity
SHAPES[10] = SHAPES[9]
	.. "\nIdentity:table\nIdentity.Lineage:string\nIdentity.Path:string"
	.. "\nIdentity.PathChosen:boolean\nIdentity.PathXP:number"
-- v11 (0.3 WP3): + Expedition, Sigils
SHAPES[11] = SHAPES[10]
	.. "\nExpedition:table\nExpedition.Completed:number\nExpedition.LastMapId:string"
	.. "\nExpedition.LastSettledAt:number\nSigils:table\nSigils.Armed:boolean\nSigils.Credits:number"
	.. "\nSigils.Items:table\nSigils.RunId:string"
-- v12 (0.3 WP7): + Contracts, Ascension
SHAPES[12] = SHAPES[11]
	.. "\nContracts:table\nContracts.Active:table\nContracts.Boards:table\nContracts.Next:number"
	.. "\nAscension:table\nAscension.AscendedAt:number\nAscension.Lineage:number"
	.. "\nAscension.Proofs:table\nAscension.Rank:number"
-- v13 (0.3 WP8): + Onboarding
SHAPES[13] = SHAPES[12] .. "\nOnboarding:table\nOnboarding.Done:table\nOnboarding.Skipped:boolean"
-- v14 (0.3 WP9): + Entitlements
SHAPES[14] = SHAPES[13]
	.. "\nEntitlements:table\nEntitlements.Balances:table\nEntitlements.History:table"
	.. "\nEntitlements.Owned:table\nEntitlements.Pending:table\nEntitlements.Subscriptions:table"
-- v15 (0.3 completion): + Storage
SHAPES[15] = SHAPES[14]
	.. "\nStorage:table\nStorage.Eternal:table\nStorage.Pouch:table\nStorage.PouchBefore:table"
	.. "\nStorage.Presets:table\nStorage.Quick:table"
-- v16 (0.3 completion): + Progress
SHAPES[16] = SHAPES[15] .. "\nProgress:table\nProgress.Achievements:table\nProgress.Atlas:table"
-- v17 (0.3 completion): + Trades
SHAPES[17] = SHAPES[16] .. "\nTrades:table\nTrades.Applied:table\nTrades.Escrow:table\nTrades.Open:table"
-- v18 (0.3 completion): + Extras, Property
SHAPES[18] = SHAPES[17]
	.. "\nExtras:table\nExtras.History:table\nExtras.Login:table\nExtras.Login.Cycle:number"
	.. "\nExtras.Login.LastDay:number\nExtras.Mastery:table\nExtras.Reputation:table"
	.. "\nExtras.Reputation.Criminal:number\nExtras.Reputation.Merchant:number\nExtras.Reputation.Watch:number"
	.. "\nExtras.Rested:table\nExtras.Rested.LastSeen:number\nExtras.Rested.Pool:number"
	.. "\nProperty:table\nProperty.Chests:table\nProperty.Id:string\nProperty.MigratedFrom:number"
	.. "\nProperty.Neighborhood:string\nProperty.Visits:string"
-- v19 (0.4 world): carries a quest ledger entry forward within the existing save shape.
SHAPES[19] = SHAPES[18]
-- v20 (0.45 security; v19 on the pre-integration security branch f83f787):
-- + SettledRuns (AE-SEC-001), Law.BountyPairs (AE-SEC-004)
SHAPES[20] = SHAPES[19] .. "\nLaw:table\nLaw.BountyPairs:table\nSettledRuns:table"
-- v21 (0.46): + Spellbook.Learned (A10 spell knowledge, Util/Spellbook)
SHAPES[21] = SHAPES[20] .. "\nSpellbook:table\nSpellbook.Learned:table"
-- v22 (0.46): + Conduct.Confirmed (first-crime confirmation, Util/CrimeConsent)
SHAPES[22] = SHAPES[21] .. "\nConduct:table\nConduct.Confirmed:table"
-- v23 (0.46): WP16 records, settings, recovery inbox, social, identity archive, Watch XP
SHAPES[23] = SHAPES[22]
	.. "\nExtras.Records:table"
	.. "\nExtras.Records.BestValue:number"
	.. "\nExtras.Records.MostItems:number"
	.. "\nExtras.Records.Totals:table"
	.. "\nExtras.Records.Totals.Arrested:number"
	.. "\nExtras.Records.Totals.Died:number"
	.. "\nExtras.Records.Totals.Extracted:number"
	.. "\nExtras.Records.Totals.Gold:number"
	.. "\nExtras.Records.Totals.Runs:number"
	.. "\nIdentity.Archive:table"
	.. "\nIdentity.Paths:table"
	.. "\nIdentity.Tickets:number"
	.. "\nLaw.WatchXP:number"
	.. "\nRecovery:table"
	.. "\nRecovery.Inbox:table"
	.. "\nSettings:table"
	.. "\nSettings.Prefs:table"
	.. "\nSocial:table"
	.. "\nSocial.Recent:table"
-- v24 (0.46): WP16 gold Sigils, buy orders, gifts, saved searches, privacy
SHAPES[24] = SHAPES[23]
	.. "\nSigils.Bought:table"
	.. "\nSocial.Privacy:table"
	.. "\nSocial.Privacy.Duels:string"
	.. "\nSocial.Privacy.Emotes:string"
	.. "\nSocial.Privacy.Inspect:string"
	.. "\nSocial.Privacy.Invites:string"
	.. "\nSocial.Privacy.Trades:string"
	.. "\nTrades.Gifts:table"
	.. "\nTrades.Gifts.Count:number"
	.. "\nTrades.Gifts.Day:number"
	.. "\nTrades.Orders:table"
	.. "\nTrades.Searches:table"
-- v25 (0.46): WP16 achievement counters, Veiled/Exchange reputation, wearable titles
SHAPES[25] = SHAPES[24]
	.. "\nExtras.Reputation.Exchange:number"
	.. "\nExtras.Reputation.Veiled:number"
	.. "\nStats.Bosses:number"
	.. "\nStats.Burglaries:number"
	.. "\nStats.CleanExtractions:number"
	.. "\nStats.CloseCalls:number"
	.. "\nStats.Crafts:number"
	.. "\nStats.GoldEarned:number"
	.. "\nStats.Kills:number"
	.. "\nStats.Trades:number"
	.. "\nStats.TreasureMaps:number"
-- v26 (0.46): WP11 housing: themes, decor, research queue, timed crafting, businesses, estate
SHAPES[26] = SHAPES[25]
	.. "\nBusinesses:table"
	.. "\nBusinesses.LastCollected:number"
	.. "\nBusinesses.Owned:table"
	.. "\nCrafting:table"
	.. "\nCrafting.Jobs:table"
	.. "\nCrafting.Tracked:table"
	.. "\nEstate:table"
	.. "\nEstate.Community:table"
	.. "\nEstate.Community.Count:number"
	.. "\nEstate.Community.Day:number"
	.. "\nEstate.Recommended:table"
	.. "\nEstate.Recommends:number"
	.. "\nEstate.Showcase:boolean"
	.. "\nHouse.Decor:table"
	.. "\nHouse.Theme:table"
	.. "\nHouse.Theme.Exterior:string"
	.. "\nHouse.Theme.Interior:string"
	.. "\nResearch.Queue:table"
-- v27 (0.46 M12.9): four cosmetic slots
SHAPES[27] = SHAPES[26]
	.. "\nCosmetics.CastEffect:string\nCosmetics.ExtractEffect:string"
	.. "\nCosmetics.ImpactEffect:string\nCosmetics.WandSkin:string"
-- v28 (0.47A): school starter + public study
SHAPES[28] = SHAPES[27] .. "\nSpellbook.Starter:string\nStudy:table\nStudy.Active:boolean\nStudy.Proven:number"
-- v29 (0.47 E OB-E-22): item instances may carry u (no template change)
SHAPES[29] = SHAPES[28]
-- v30 (0.47 F professions): the profession record
SHAPES[30] = SHAPES[29]
	.. "\nProfessions:table\nProfessions.Daily:table\nProfessions.Day:number\nProfessions.Done:table"
	.. "\nProfessions.Garden:table\nProfessions.Restored:table\nProfessions.Xp:table"
-- v31 (0.47 G02): the equipped mastery choice per spell
SHAPES[31] = SHAPES[30] .. "\nExtras.MasteryChoice:table"
-- v32 (0.47 G-dual): the dual-identity secondary lineage
SHAPES[32] = SHAPES[31] .. "\nIdentity.Secondary:string"
-- v33 (0.47 H OB-G-46): the bounded recent run outcome history
SHAPES[33] = SHAPES[32] .. "\nExpedition.Recent:table"
-- v34 (0.48 WP00): touch layout + the player-experience block
SHAPES[34] = SHAPES[33]
	.. "\nSettings.Layout:table"
	.. "\nExperience:table"
	.. "\nExperience.Discovery:table"
	.. "\nExperience.DiscoveryMode:string"
	.. "\nExperience.Favorites:table"
	.. "\nExperience.Guide:table"
	.. "\nExperience.Guide.Dismissed:table"
	.. "\nExperience.Guide.Interests:table"
	.. "\nExperience.Guide.Mode:string"
	.. "\nExperience.Guide.Pins:table"
	.. "\nExperience.Guide.Primary:string"
	.. "\nExperience.Guide.Session:string"
	.. "\nExperience.Return:table"
	.. "\nExperience.Return.LastSeen:number"
	.. "\nExperience.Return.RecapAt:number"
-- v35 (0.48 founder amendment, Entry048): the character creation stage
SHAPES[35] = SHAPES[34] .. "\nIdentity.Creation:string"

local function shapeOf(value: any, path: string, out: { string })
	for key, child in value do
		if type(key) == "string" then
			local childPath = if path == "" then key else `{path}.{key}`
			table.insert(out, `{childPath}:{type(child)}`)
			-- Arrays (lists of items, slots) are data, not shape
			if type(child) == "table" and #child == 0 then
				shapeOf(child, childPath, out)
			end
		end
	end
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Data = Runtime.require("ReplicatedStorage/Shared/Config/Data")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")

	describe("Save data", function()
		it("has one migration step per DataVersion bump", function()
			expect(#SaveMigrations.Steps + 1).toBe(Data.Template.DataVersion)
		end)

		it("template shape matches the recorded shape for this DataVersion", function()
			local lines = {}
			shapeOf(Data.Template, "", lines)
			table.sort(lines)
			local actual = table.concat(lines, "\n")
			local recordedLines = string.split(SHAPES[Data.Template.DataVersion] or "", "\n")
			table.sort(recordedLines)
			if table.concat(recordedLines, "\n") ~= actual then
				error(
					"Config/Data.Template changed. Bump DataVersion, add a step to Util/SaveMigrations, "
						.. "and record the new shape in tests/SaveData.spec.luau.\nCurrent shape:\n"
						.. actual
				)
			end
		end)

		it("carries completed Fishing for Dinner history to River Delivery once without granting a reward", function()
			local save = {
				DataVersion = 18,
				Gold = 40,
				XP = 25,
				Quests = { Active = {}, Done = { FishingForDinner = 100 } },
			}
			SaveMigrations.run(save)
			expect(save.Quests.Done.RiverDelivery).toBe(100)
			expect(save.Quests.Done.FishingForDinner).toBe(100)
			SaveMigrations.run(save)
			expect(save.Quests.Done.RiverDelivery).toBe(100)
			expect(save.Gold).toBe(40)
			expect(save.XP).toBe(25)
		end)

		it("preserves existing River Delivery completion and does not migrate partial fishing progress", function()
			local completed = {
				DataVersion = 18,
				Quests = { Done = { FishingForDinner = 100, RiverDelivery = 200 } },
			}
			SaveMigrations.run(completed)
			expect(completed.Quests.Done.RiverDelivery).toBe(200)
			local incomplete = {
				DataVersion = 18,
				Quests = { Active = { { Id = "FishingForDinner", Progress = 4 } }, Done = {} },
			}
			SaveMigrations.run(incomplete)
			expect(incomplete.Quests.Done.RiverDelivery).toBeNil()
			expect(incomplete.Quests.Active[1].Progress).toBe(4)
		end)

		it("migrating an old save sets the current version", function()
			local save = { DataVersion = 1 }
			SaveMigrations.run(save)
			expect(save.DataVersion).toBe(Data.Template.DataVersion)
		end)
	end)
end
