--!strict
-- 0.47 G03 (lane G-collections): the 24 regional collections, the 24
-- completion achievements and the 4 legendary journeys
-- (Config/Collections047, Shared/Util/CollectionRules,
-- RegionalCollectionService). Pins invariants: every id resolves, the
-- baseline achievements are unchanged, discovery is not custody, sale / loss /
-- Ascension keep progress, rewards are paid exactly once, and journeys are
-- satisfied only by their real facts.

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Collections = Runtime.require(Shared .. "Config/Collections047")
	local Rules = Runtime.require(Shared .. "Util/CollectionRules")
	local FurnitureRules = Runtime.require(Shared .. "Util/FurnitureRules")
	local Achievements = Runtime.require(Shared .. "Config/Achievements")
	local Cosmetics = Runtime.require(Shared .. "Config/Cosmetics")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Data = Runtime.require(Shared .. "Config/Data")
	local Ascension = Runtime.require("ServerScriptService/Server/Util/Ascension")
	local Services = require("./lib/Services")

	local function save(): any
		local data = deepCopy(Data.Template)
		data.Ascension = data.Ascension or { Rank = 0, Lineage = 0 }
		return data
	end

	-- records every live entry of a collection (or the first `n`)
	local function record(data: any, collection: any, n: number?)
		local done = 0
		for _, entryId in collection.entries do
			if Rules.isLive(entryId) and (n == nil or done < n) then
				local quest = FurnitureRules.questOf(entryId)
				if Rules.recordKey(entryId) and Grimoire.ChapterOf[Rules.recordKey(entryId)] then
					data.Grimoire[Rules.recordKey(entryId)] = false
				elseif quest then
					data.Quests.Done[quest] = 1
				end
				done += 1
			end
		end
	end

	describe("0.47 G03 | collections, achievements and journeys are data", function()
		it("the bible's 24 collections, 24 achievements and 4 journeys, ids verbatim", function()
			expect(#Collections.Collections).toBe(24)
			expect(#Collections.Achievements).toBe(24)
			expect(#Collections.Journeys).toBe(4)
			for _, collection in Collections.Collections do
				expect(string.match(collection.id, "^GDE%.Collection%.[HSMA]%.%a+$") ~= nil).toBe(true)
				expect(#collection.entries).toBeAtLeast(1)
				local seen: { [string]: boolean } = {}
				for _, entryId in collection.entries do
					expect(`{collection.id} {entryId} {seen[entryId] == true}`).toBe(`{collection.id} {entryId} false`)
					seen[entryId] = true
				end
			end
			for _, achievement in Collections.Achievements do
				expect(Collections.ById[achievement.collection] ~= nil).toBe(true)
				expect(achievement.percent).toBe(100)
			end
		end)
		it(
			"every entry resolves to a real runtime record; only the Fish collections are blocked (FA-0.47-09)",
			function()
				for _, collection in Collections.Collections do
					if collection.kind == "Fish" then
						expect(collection.blocked).toBe("FA-0.47-09")
						for _, entryId in collection.entries do
							-- fishing stays retired: no fish template was built for these
							expect(Rules.kindOf(entryId)).toBeNil()
							expect(Rules.isLive(entryId)).toBe(false)
						end
					else
						expect(collection.blocked).toBeNil()
						for _, entryId in collection.entries do
							expect(`{entryId} {Rules.kindOf(entryId) ~= nil}`).toBe(`{entryId} true`)
							expect(Rules.recordKey(entryId) ~= nil).toBe(true)
						end
					end
				end
			end
		)
		it("an entry that can't be recorded yet is a sourcePending template (no stand-in, counts once live)", function()
			local live, pending = 0, 0
			for _, collection in Collections.Collections do
				if not collection.blocked then
					for _, entryId in collection.entries do
						if Rules.isLive(entryId) then
							live += 1
						else
							pending += 1
							expect(`{entryId} {Items[entryId] and Items[entryId].sourcePending == true}`).toBe(
								`{entryId} true`
							)
						end
					end
				end
			end
			expect(live).toBeAtLeast(600)
			expect(pending).toBeAtMost(60)
		end)
		it("every title is a wearable Title cosmetic without stats; blocked collections register none", function()
			for _, collection in Collections.Collections do
				for _, milestone in collection.milestones do
					local cosmetic = Cosmetics[milestone.title]
					if collection.blocked then
						expect(cosmetic).toBeNil()
					else
						expect(cosmetic.slot).toBe("Title")
						expect((cosmetic :: any).stats).toBeNil()
						expect(#milestone.title).toBeAtMost(40) -- RequestEquipCosmetic limit
					end
				end
				expect(collection.milestones[#collection.milestones].plaque).toBe(true)
			end
			for _, achievement in Collections.Achievements do
				local collection = Collections.ById[achievement.collection]
				expect(achievement.title).toBe(collection.milestones[#collection.milestones].title)
				expect((achievement.blocked ~= nil) == (collection.blocked ~= nil)).toBe(true)
				if not achievement.blocked then
					expect(Cosmetics[achievement.title].displayName).toBe(achievement.displayName)
				end
			end
			for _, journey in Collections.Journeys do
				expect(Cosmetics[journey.title].slot).toBe("Title")
				expect(Cosmetics[journey.title].displayName).toBe(journey.name)
			end
		end)
		it("the 23 baseline achievements and their titles are unchanged; the new ones stay separate", function()
			local baseline: { { any } } = {
				{ "FirstEscape", "Extractions", 1, "TitleFirstEscape" },
				{ "Seasoned", "Extractions", 25, "TitleSeasoned" },
				{ "Unlucky", "Deaths", 10, false },
				{ "Unseen", "CleanExtractions", 10, "TitleUnseen" },
				{ "AgainstAllOdds", "CloseCalls", 1, "TitleAgainstAllOdds" },
				{ "Timeless", "Ascension", 10, "TitleTimeless" },
				{ "FirstHunt", "Kills", 1, false },
				{ "MonsterHunter", "Kills", 100, "TitleMonsterHunter" },
				{ "Bossbane", "Bosses", 5, "TitleBossSlayer" },
				{ "Cartographer", "Atlas", 5, false },
				{ "Pathfinder", "Atlas", 25, "TitlePathfinder" },
				{ "TreasureHunter", "TreasureMaps", 5, "TitleTreasureHunter" },
				{ "Prosperous", "GoldEarned", 10000, false },
				{ "Magnate", "GoldEarned", 250000, "TitleMagnate" },
				{ "Collector", "Grimoire", 50, "TitleCollector" },
				{ "Curator", "Grimoire", 150, false },
				{ "Lawbringer", "Arrests", 10, "TitleLawbringer" },
				{ "FirstJob", "Burglaries", 1, false },
				{ "MasterThief", "Burglaries", 50, "TitleMasterThief" },
				{ "Tinkerer", "Crafts", 5, false },
				{ "Artificer", "Crafts", 50, "TitleArtificer" },
				{ "Handshake", "Trades", 1, false },
				{ "TrustedTrader", "Trades", 25, "TitleTrader" },
			}
			for _, row in baseline do
				local achievement = Achievements.ById[row[1]]
				expect(achievement ~= nil).toBe(true)
				expect(achievement.stat).toBe(row[2])
				expect(achievement.count).toBe(row[3])
				expect(achievement.title or false).toBe(row[4])
				expect(Cosmetics[achievement.title or "TitleFirstEscape"].slot).toBe("Title")
			end
			for _, achievement in Collections.Achievements do
				expect(Achievements.ById[achievement.id]).toBeNil()
				expect(Grimoire.ChapterOf[`Feat:{achievement.id}`]).toBeNil()
			end
		end)
		it("every journey step names an existing verified fact; rewards are titles, never items", function()
			for _, journey in Collections.Journeys do
				expect(#journey.steps).toBeAtLeast(1)
				for _, step in journey.steps do
					expect(`{journey.id} {step.kind} {step.target} {Rules.stepFact(step) ~= nil}`).toBe(
						`{journey.id} {step.kind} {step.target} true`
					)
				end
				expect(Items[journey.title]).toBeNil()
			end
		end)
	end)

	describe("0.47 G03 | discovery is not custody", function()
		local relics = Collections.ById["GDE.Collection.H.Relics"]
		it("a recorded entry counts with nothing held; holding an unrecorded item counts nothing", function()
			local held = save()
			for i, entryId in relics.entries do
				held.Stash[i] = { uid = `u{i}`, id = entryId }
			end
			expect(Rules.progress(held, relics).recorded).toBe(0)
			local journal = save()
			record(journal, relics, 10)
			local progress = Rules.progress(journal, relics)
			expect(progress.recorded).toBe(10)
			expect(progress.pct).toBe(math.floor(1000 / progress.live))
			expect(progress.authored).toBe(#relics.entries)
		end)
		it("Regression | founder 2026-12-04: every 25 / 50 / 100 % title is region-specific and unique", function()
			local regionNames = { H = "Hollowmere", S = "Silverport", M = "Moonspire", A = "Astral Dominion" }
			local seen: { [string]: string } = {}
			for _, collection in Collections.ById do
				if not collection.blocked then
					local regionName = regionNames[collection.region]
					for _, milestone in collection.milestones do
						local name = Collections.Titles[milestone.title]
						expect(name ~= nil).toBe(true)
						expect(string.sub(name, 1, #regionName)).toBe(regionName)
						expect(seen[milestone.title] == nil).toBe(true)
						seen[milestone.title] = collection.id
					end
				end
			end
		end)
		it("selling, losing on death and Ascending keep progress and paid titles", function()
			local data = save()
			data.Level = 100
			record(data, relics)
			for i, entryId in relics.entries do
				data.Stash[i] = { uid = `u{i}`, id = entryId }
			end
			data.Unlocks["Cosmetic_TitleCollHRelicsInitiate"] = true
			data.Unlocks[Rules.milestoneMarker(relics.id, 25)] = true
			local before = Rules.progress(data, relics)
			expect(before.pct).toBe(100)
			data.Stash = {} -- sold / traded / lost on death
			for key in data.Equipped do
				if key ~= "Spells" then
					data.Equipped[key] = false
				end
			end
			expect(Rules.progress(data, relics).pct).toBe(100)
			Ascension.apply(data, 1000)
			expect(Rules.progress(data, relics).pct).toBe(100)
			expect(data.Unlocks["Cosmetic_TitleCollHRelicsInitiate"]).toBe(true)
			expect(#Rules.dueMilestones(data, relics)).toBe(2) -- 50 and 100: only the paid 25 is gone
		end)
		it(
			"each record kind: Grimoire item, furniture unlock / finale quest right, Atlas secret, Bestiary entry",
			function()
				local data = save()
				local secrets = Collections.ById["GDE.Collection.H.Secrets"]
				data.Grimoire[`Place:{secrets.entries[1]}`] = true
				expect(Rules.recorded(data, secrets.entries[1])).toBe(true)
				local bestiary = Collections.ById["GDE.Collection.H.Bestiary"]
				data.Grimoire[Rules.recordKey(bestiary.entries[1])] = false -- observed
				expect(Rules.recorded(data, bestiary.entries[1])).toBe(true)
				local furniture = Collections.ById["GDE.Collection.H.Furniture"]
				local questPiece, unlockPiece = nil, nil
				for _, entryId in furniture.entries do
					if FurnitureRules.questOf(entryId) and not questPiece then
						questPiece = entryId
					elseif Grimoire.ChapterOf[entryId] and not unlockPiece then
						unlockPiece = entryId
					end
				end
				expect(questPiece ~= nil and unlockPiece ~= nil).toBe(true)
				expect(Rules.recorded(data, questPiece :: any)).toBe(false)
				data.Quests.Done[FurnitureRules.questOf(questPiece :: any)] = 5
				expect(Rules.recorded(data, questPiece :: any)).toBe(true)
				data.Unlocks[`Furniture_{unlockPiece}`] = true
				expect(Rules.recorded(data, unlockPiece :: any)).toBe(true)
				-- an active (unfinished) quest proves nothing
				local other = save()
				other.Quests.Active = { { Id = FurnitureRules.questOf(questPiece :: any), Progress = 0 } }
				expect(Rules.recorded(other, questPiece :: any)).toBe(false)
			end
		)
		it("the snapshot shows custody beside the record without counting it", function()
			local data = save()
			record(data, relics, 1)
			local first: string? = nil
			for _, entryId in relics.entries do
				if Rules.recorded(data, entryId) then
					first = entryId
				end
			end
			local snap = Rules.snapshot(data, { [first :: string] = true, [relics.entries[#relics.entries]] = true })
			local view = snap.collections[1]
			expect(view.id).toBe(relics.id)
			expect(view.recorded).toBe(1)
			expect(table.find(view.states, 3) ~= nil).toBe(true)
			expect(#snap.journeys).toBe(4)
		end)
	end)

	describe("0.47 G03 | legendary journeys read only real facts", function()
		local journey = Collections.JourneyById["GDE.Legendary.H"]
		local function stepOf(kind: string): (any, number)
			for index, step in journey.steps do
				if step.kind == kind then
					return step, index
				end
			end
			error(kind)
		end
		it("quest, boss challenge, collection, deep route and research each need their own fact", function()
			local data = save()
			for index, step in journey.steps do
				expect(Rules.stepDone(data, step, journey.id, index)).toBe(false)
			end
			local story = stepOf("regional_story")
			data.Quests.Active = { { Id = story.target, Progress = 3 } }
			expect(Rules.stepDone(data, story)).toBe(false)
			data.Quests.Done[story.target] = 10
			expect(Rules.stepDone(data, story)).toBe(true)

			local boss = stepOf("boss_challenge")
			data.Grimoire[`Enemy:{boss.target}`] = true -- a defeat is not the challenge
			expect(Rules.stepDone(data, boss)).toBe(false)
			data.Unlocks[`Cosmetic_{Rules.challengeTitle(boss.target)}`] = true
			expect(Rules.stepDone(data, boss)).toBe(true)

			local collection = stepOf("collection")
			record(data, Collections.ById[collection.target], 5)
			expect(Rules.stepDone(data, collection)).toBe(false)
			record(data, Collections.ById[collection.target])
			expect(Rules.stepDone(data, collection)).toBe(true)

			local deep, deepIndex = stepOf("deep_expedition")
			local final = Rules.deepFinalReceipt(deep.target) :: string
			local first = string.sub(final, 1, -2) .. "1"
			data.Receipts[`deep:run-1:{first}`] = { Kind = "DeepExpedition", At = 1 }
			expect(Rules.stepDone(data, deep, journey.id, deepIndex)).toBe(false)
			data.Receipts[`deep:run-2:{final}`] = { Kind = "DeepExpedition", At = 2 }
			expect(Rules.stepDone(data, deep, journey.id, deepIndex)).toBe(true)

			local research = stepOf("research")
			data.Research.Active = { Id = research.target, EndsAt = 99 }
			expect(Rules.stepDone(data, research)).toBe(false)
			data.Research.Done = { research.target }
			expect(Rules.stepDone(data, research)).toBe(true)
			-- 0.47 H (OB-G-26): the five facts open the finale; the journey is
			-- done only once the finale scene is performed at its site
			expect(Rules.stepsDone(data, journey)).toBe(true)
			expect(Rules.finaleReady(data, journey)).toBe(true)
			expect(Rules.journeyDone(data, journey)).toBe(false)
			data.Unlocks[Rules.finaleMarker(journey.id)] = true
			expect(Rules.finaleReady(data, journey)).toBe(false)
			expect(Rules.journeyDone(data, journey)).toBe(true)
		end)
	end)

	describe("0.47 G03 | RegionalCollectionService pays exactly once", function()
		local function harness(flagOn: boolean)
			local data = save()
			local player = { UserId = 7, Name = "P7" }
			local net = Services.net()
			local env = Services.engine(Runtime)
			local flags = {
				isEnabled = function(name: string)
					return flagOn and name == "Collections047"
				end,
			}
			local modules = {
				Net = net,
				FeatureFlags = flags,
				CollectionRules = Rules,
				Collections047 = Collections,
				Cosmetics = Cosmetics,
			}
			local Receipts =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReceiptService", env, {})
			local Service = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/RegionalCollectionService",
				env,
				modules
			)
			local DataService = {
				GetData = function()
					return data
				end,
			}
			local granted: { string } = {}
			local UnlockService = {
				Grant = function(_, _player, id: string)
					if data.Unlocks[id] then
						return false
					end
					data.Unlocks[id] = true
					table.insert(granted, id)
					return true
				end,
			}
			local InventoryService = {
				GetStash = function()
					return data.Stash
				end,
				GetEquipped = function()
					return data.Equipped
				end,
			}
			Receipts:Init({ DataService = DataService })
			Service:Init({
				DataService = DataService,
				ReceiptService = Receipts,
				UnlockService = UnlockService,
				InventoryService = InventoryService,
			})
			return Service, data, player, granted, net
		end

		it("milestones, achievement and plaque pay once; pruned receipts and Ascension never re-pay", function()
			local Service, data, player, granted, net = harness(true)
			local secrets = Collections.ById["GDE.Collection.H.Secrets"]
			record(data, secrets, 7) -- 28 % of 25
			expect(Service:Evaluate(player)).toBe(1)
			expect(data.Unlocks["Cosmetic_TitleCollHSecretsInitiate"]).toBe(true)
			expect(Service:Evaluate(player)).toBe(0)
			record(data, secrets)
			expect(Service:Evaluate(player)).toBe(3) -- 50 %, 100 %, the completion achievement
			expect(data.Unlocks["Cosmetic_TitleCollHSecretsMaster"]).toBe(true)
			expect(data.Unlocks[Rules.plaqueId(secrets.id)]).toBe(true)
			expect(data.Unlocks[Rules.achievementMarker("GDE.Achievement.GDE.Collection.H.Secrets")]).toBe(true)
			local count = #granted
			expect(Service:Evaluate(player)).toBe(0)
			data.Receipts = {} -- receipts pruned: the permanent markers still stop it
			expect(Service:Evaluate(player)).toBe(0)
			data.Level = 100
			Ascension.apply(data, 5000)
			expect(Service:Evaluate(player)).toBe(0)
			expect(#granted).toBe(count)
			expect(data.Unlocks["Cosmetic_TitleCollHSecretsMaster"]).toBe(true)
			Service:Send(player)
			local sent = net.sent[#net.sent]
			expect(sent.remote).toBe("CollectionSnapshot")
			expect(sent.player).toBe(player)
		end)
		it("a journey pays its title once, after every real fact; the deep route fact is latched", function()
			local Service, data, player = harness(true)
			local journey = Collections.JourneyById["GDE.Legendary.H"]
			for index, step in journey.steps do
				if step.kind == "regional_story" then
					data.Quests.Done[step.target] = 1
				elseif step.kind == "boss_challenge" then
					data.Unlocks[`Cosmetic_{Rules.challengeTitle(step.target)}`] = true
				elseif step.kind == "collection" then
					record(data, Collections.ById[step.target])
				elseif step.kind == "deep_expedition" then
					data.Receipts[`deep:run-9:{Rules.deepFinalReceipt(step.target)}`] =
						{ Kind = "DeepExpedition", At = 1 }
				elseif step.kind == "research" then
					data.Research.Done = { step.target }
				end
				expect(index >= 1).toBe(true)
			end
			-- 0.47 H (OB-G-26): every step done, the finale not performed: unpaid
			Service:Evaluate(player)
			expect(data.Unlocks[Rules.journeyMarker(journey.id)]).toBeNil()
			expect(data.Unlocks[`Cosmetic_{journey.title}`]).toBeNil()
			data.Unlocks[Rules.finaleMarker(journey.id)] = true
			Service:Evaluate(player)
			expect(data.Unlocks[Rules.journeyMarker(journey.id)]).toBe(true)
			expect(data.Unlocks[`Cosmetic_{journey.title}`]).toBe(true)
			expect(Service:Evaluate(player)).toBe(0)
			-- the deep receipt is pruned a week later: the latch keeps the step
			for key in table.clone(data.Receipts) do
				if string.sub(key :: string, 1, 5) == "deep:" then
					data.Receipts[key] = nil
				end
			end
			expect(Rules.journeyDone(data, journey)).toBe(true)
		end)
		it("flag off: nothing is paid or sent", function()
			local Service, data, player, granted, net = harness(false)
			record(data, Collections.ById["GDE.Collection.H.Secrets"])
			expect(Service:Evaluate(player)).toBe(0)
			Service:Send(player)
			expect(#granted).toBe(0)
			expect(#net.sent).toBe(0)
		end)
	end)
end
