--!strict
-- 0.46 WP16 progression: owned Paths, Essence Archive, lineage rolls and
-- shards (IdentityRules), XP growth per Ascension rank, faction standings,
-- achievements -> wearable titles, inspect badges, save v25.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/Util/"
	local IdentityRules = Runtime.require(Server .. "IdentityRules")
	local ProgressRules = Runtime.require(Server .. "ProgressRules")
	local SaveMigrations = Runtime.require(Server .. "SaveMigrations")
	local SaveGuard = Runtime.require(Server .. "SaveGuard")
	local Ascension = Runtime.require(Server .. "Ascension")
	local Levels = Runtime.require(Shared .. "Util/Levels")
	local Factions = Runtime.require(Shared .. "Config/Factions")
	local Achievements = Runtime.require(Shared .. "Config/Achievements")
	local Cosmetics = Runtime.require(Shared .. "Config/Cosmetics")
	local Lineages = Runtime.require(Shared .. "Config/Lineages")
	local Paths = Runtime.require(Shared .. "Config/Paths")
	local IdentityConfig = Runtime.require(Shared .. "Config/Identity")
	local Products = Runtime.require(Shared .. "Config/Products")
	local Data = Runtime.require(Shared .. "Config/Data")
	local Saves = require("./fixtures/Saves")
	local Services = require("./lib/Services")

	local function identity(): any
		return {
			Lineage = Lineages.List[1].id,
			Path = Paths.List[1].id,
			PathChosen = true,
			PathXP = 300,
			Paths = {},
			Archive = {},
			Tickets = 0,
		}
	end

	describe("0.46 WP16 | owned Paths (M5.B1/M5.B2)", function()
		it("a further Path is unlocked once, and switching keeps each Path's mastery", function()
			local id = identity()
			local second = Paths.List[2].id
			expect(IdentityRules.unlockPath(id, second)).toBe(true)
			expect(IdentityRules.unlockPath(id, second)).toBe(false)
			expect(IdentityRules.unlockPath(id, "NoSuchPath")).toBe(false)
			expect(IdentityRules.switchPath(id, second)).toBe(true)
			expect(id.Path).toBe(second)
			expect(id.PathXP).toBe(0)
			expect(id.Paths[Paths.List[1].id]).toBe(300)
			expect(IdentityRules.switchPath(id, Paths.List[1].id)).toBe(true)
			expect(id.PathXP).toBe(300)
			expect(IdentityRules.switchPath(id, Paths.List[1].id)).toBe(false) -- already active
		end)
		it("no further Path before the free first choice; unowned pool shrinks", function()
			local id = identity()
			id.PathChosen = false
			expect(IdentityRules.unlockPath(id, Paths.List[2].id)).toBe(false)
			id.PathChosen = true
			local before = #IdentityRules.unownedPaths(id)
			IdentityRules.unlockPath(id, Paths.List[3].id)
			expect(#IdentityRules.unownedPaths(id)).toBe(before - 1)
			expect(before).toBe(#Paths.List - 1)
		end)
		it("identity products exist; the random Path is flagged random (PolicyService gated)", function()
			expect(Products.BySku.IdentitySwitch ~= nil).toBe(true)
			expect(Products.BySku.PathUnlock ~= nil).toBe(true)
			expect(Products.BySku.PathRandom.random).toBe(true)
		end)
	end)

	describe("0.46 WP16 | Essence Archive and lineage rolls (A07/A09/A19)", function()
		it("capacity is 2 + paid + 1 per rank 2/4/6/8/10, never above 12", function()
			expect(IdentityRules.archiveCapacity(0, 0)).toBe(2)
			expect(IdentityRules.archiveCapacity(0, 4)).toBe(4)
			expect(IdentityRules.archiveCapacity(3, 10)).toBe(10)
			expect(IdentityRules.archiveCapacity(10, 10)).toBe(17)
			-- FA-0.48-04: purchases alone reach 49 lineage slots (1 active + 48)
			expect(IdentityRules.archiveCapacity(46, 0)).toBe(IdentityConfig.ArchiveMax)
			expect(IdentityRules.archiveCapacity(46, 10)).toBe(IdentityConfig.ArchiveMax)
		end)
		it("a lineage is archived, then pending when full; duplicates and a second pending are refused", function()
			local id = identity()
			local a, b, c, d = Lineages.List[2].id, Lineages.List[3].id, Lineages.List[4].id, Lineages.List[5].id
			expect(IdentityRules.addLineage(id, id.Lineage, 1)).toBe("duplicate")
			expect(IdentityRules.addLineage(id, a, 1)).toBe("archived")
			expect(IdentityRules.addLineage(id, a, 1)).toBe("duplicate")
			expect(IdentityRules.addLineage(id, b, 1)).toBe("pending")
			expect(IdentityRules.addLineage(id, c, 1)).toBe("blocked")
			-- replace slot 1 with the pending claim
			expect(IdentityRules.resolvePending(id, 1)).toBe(true)
			expect(#id.Archive).toBe(1)
			expect(id.Archive[1].Lineage).toBe(b)
			-- a new pending claim can be discarded
			expect(IdentityRules.addLineage(id, d, 1)).toBe("pending")
			expect(IdentityRules.resolvePending(id, 0)).toBe(true)
			expect(#id.Archive).toBe(1)
			expect(IdentityRules.resolvePending(id, 0)).toBe(false)
		end)
		it("switching swaps the active lineage with the archived one", function()
			local id = identity()
			local active = id.Lineage
			IdentityRules.addLineage(id, Lineages.List[2].id, 2)
			expect(IdentityRules.switchLineage(id, 1)).toBe(true)
			expect(id.Lineage).toBe(Lineages.List[2].id)
			expect(id.Archive[1].Lineage).toBe(active)
			expect(IdentityRules.switchLineage(id, 5)).toBe(false)
		end)
		it("rolls follow the disclosed odds: every result is a real lineage of a rolled rarity", function()
			local rng = Runtime.Random.new(7)
			local seen: { [string]: number } = {}
			for _ = 1, 2000 do
				local lineageId = IdentityRules.rollLineage(rng, false)
				local lineage = Lineages.ById[lineageId]
				expect(lineage ~= nil).toBe(true)
				seen[lineage.rarity] = (seen[lineage.rarity] or 0) + 1
			end
			-- gameplay odds 45/30/16/7/2: Common is the most frequent
			for rarity, n in seen do
				if rarity ~= "Common" then
					expect(n < seen.Common).toBe(true)
				end
			end
			expect(IdentityRules.rollLineage(rng, true) ~= nil).toBe(true)
		end)
		it("shard costs rise with rarity", function()
			local last = 0
			for _, rarity in { "Common", "Uncommon", "Rare", "Epic", "Legendary" } do
				local cost = IdentityConfig.ShardCost[rarity]
				expect(cost > last).toBe(true)
				last = cost
			end
			expect(IdentityRules.shardCost(Lineages.List[1].id)).toBe(IdentityConfig.ShardCost[Lineages.List[1].rarity])
		end)
	end)

	describe("0.46 WP16 | Ascension ranks I-X (M9.3, FD42.52.b, FB.32)", function()
		it("each rank makes every level need 10% more XP", function()
			expect(Levels.xpToNext(10, 0)).toBe(Levels.xpToNext(10))
			expect(Levels.xpToNext(10, 1)).toBe(math.floor(Levels.xpToNext(10) * 1.1))
			expect(Levels.xpToNext(10, 10)).toBe(math.floor(Levels.xpToNext(10) * 2))
			local level = Levels.add(1, 0, Levels.xpToNext(1), 0)
			expect(level).toBe(2)
			expect((Levels.add(1, 0, Levels.xpToNext(1), 5))).toBe(1)
		end)
		it("all ten ranks are enabled and each has a title", function()
			expect(Ascension.EnabledRanks).toBe(10)
			for rank = 1, 10 do
				expect(Cosmetics[`TitleAscendant{rank}`] ~= nil).toBe(true)
			end
		end)
	end)

	describe("0.46 WP16 | factions and reputation (M9.10, CC.6)", function()
		it("standings follow the thresholds", function()
			expect(select(2, Factions.standing(0))).toBe("Unknown")
			expect(select(2, Factions.standing(100))).toBe("Recognized")
			expect(select(2, Factions.standing(4999))).toBe("Honored")
			expect(select(2, Factions.standing(5000))).toBe("Exalted")
			expect(Factions.toNext(0)).toBe(100)
			expect(Factions.toNext(5000)).toBe(nil)
		end)
		it("every faction maps to a saved reputation key", function()
			local template = Data.Template.Extras.Reputation
			for _, faction in Factions.List do
				expect(template[faction.key]).toBe(0)
			end
		end)
		it("run reputation uses the scaled gains; arrest costs Hollow Hand standing", function()
			local red = ProgressRules.reputation({ outcome = "Extracted", gold = 50 }, true)
			expect(red.Criminal).toBe(Factions.Gain.RedExtract)
			expect(red.Merchant).toBe(Factions.Gain.ProfitExtract)
			expect(ProgressRules.reputation({ outcome = "Arrested" }, true).Criminal).toBe(Factions.Gain.Arrested)
		end)
	end)

	describe("0.46 WP16 | achievements and titles (M9.9, CC.10)", function()
		it("every achievement title is a wearable Title cosmetic", function()
			local titled = 0
			for _, achievement in Achievements.List do
				if achievement.title then
					titled += 1
					local cosmetic = Cosmetics[achievement.title]
					expect(cosmetic ~= nil).toBe(true)
					expect(cosmetic.slot).toBe("Title")
				end
			end
			expect(titled >= 15).toBe(true)
		end)
		it("every achievement counts a stat the save has (or a computed one)", function()
			local computed = { Grimoire = true, Atlas = true, Ascension = true }
			for _, achievement in Achievements.List do
				expect(computed[achievement.stat] or Data.Template.Stats[achievement.stat] ~= nil).toBe(true)
			end
		end)
		local env = Services.engine(Runtime)
		local AchievementService = Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Common/AchievementService",
			env,
			{ Net = Services.net() }
		)
		local SocialService = Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Common/SocialService",
			env,
			{ Net = Services.net() }
		)
		it("new counters, Atlas and Ascension rank earn achievements once", function()
			local data = Saves.ByVersion[24]()
			SaveMigrations.run(data)
			data.Progress = { Achievements = {}, Atlas = {} }
			data.Stats.Crafts = 1000
			data.Ascension.Rank = 10
			local earned = AchievementService.check(data, 10)
			local crafted, ascended = false, false
			for _, id in earned do
				local achievement = Achievements.ById[id]
				crafted = crafted or achievement.stat == "Crafts"
				ascended = ascended or achievement.stat == "Ascension"
			end
			expect(crafted).toBe(true)
			expect(ascended).toBe(true)
			expect(#AchievementService.check(data, 20)).toBe(0)
		end)
		it("the inspect card shows the worn title and earned badges", function()
			local data = Saves.ByVersion[24]()
			SaveMigrations.run(data)
			data.Progress = { Achievements = { FirstEscape = 5 }, Atlas = {} }
			data.Cosmetics.Title = "TitleFirstEscape"
			local card = SocialService.card({ UserId = 5, DisplayName = "Ada" } :: any, data, 3)
			expect(card.title).toBe("TitleFirstEscape")
			expect(card.badges[1]).toBe("FirstEscape")
		end)
	end)

	describe("0.46 WP16 | save v25", function()
		it("v24 saves gain the new counters, Veiled / Exchange reputation and wearable titles", function()
			local save24 = Saves.ByVersion[24]()
			save24.Unlocks.Title_Seasoned = 42
			save24.Stats.Extractions = 3
			SaveMigrations.run(save24)
			expect(save24.DataVersion).toBe(Data.Template.DataVersion)
			expect(save24.Stats.Extractions).toBe(3)
			expect(save24.Stats.Crafts).toBe(0)
			expect(save24.Extras.Reputation.Veiled).toBe(0)
			expect(save24.Unlocks.Cosmetic_TitleSeasoned).toBe(42)
			expect((SaveGuard.check(save24, Data.Template))).toBe("ok")
		end)
		it("migrating twice changes nothing", function()
			local save = Saves.ByVersion[24]()
			save.Stats.Crafts = 7
			SaveMigrations.run(save)
			save.DataVersion = 24
			SaveMigrations.run(save)
			expect(save.Stats.Crafts).toBe(7)
		end)
	end)

	describe("0.46 WP16 | Ascension rank trials (FB.32)", function()
		local Contracts = Runtime.require("ReplicatedStorage/Shared/Config/Contracts")
		local Cosmetics = Runtime.require("ReplicatedStorage/Shared/Config/Cosmetics")
		local FieldBoard = Runtime.require("ServerScriptService/Server/Util/AuthoredContractBoard")
		it("one unique trial per rank 1-10, each paying its own title", function()
			local titles: { [string]: boolean } = {}
			for rank = 1, 10 do
				local t = Contracts.ById["A.Trial" .. rank]
				expect(t ~= nil).toBe(true)
				expect(t.minAscension).toBe(rank)
				expect(t.category).toBe("Career")
				local cosmetic = string.gsub(t.unlock, "^Cosmetic_", "")
				expect(Cosmetics[cosmetic] ~= nil).toBe(true)
				expect(titles[t.unlock]).toBeNil()
				titles[t.unlock] = true
			end
		end)
		it("a trial is offered from its rank on and never after it was done", function()
			local trial3 = Contracts.ById["A.Trial3"]
			expect(FieldBoard.rankAllows({ Ascension = { Rank = 2 } }, trial3)).toBe(false)
			expect(FieldBoard.rankAllows({ Ascension = { Rank = 3 } }, trial3)).toBe(true)
			expect(FieldBoard.rankAllows({}, trial3)).toBe(false)
			expect(FieldBoard.rankAllows({}, Contracts.ById["C.H"])).toBe(true)
			-- done trials leave the board (CareerDone, Hollowmere career is always on)
			local data = { Level = 100, Contracts = { Active = {}, CareerDone = { ["C.H"] = true } } }
			for _, offer in FieldBoard.board(nil :: any, data, "Career", 0, nil).offers do
				expect(offer.id ~= "C.H").toBe(true)
			end
		end)
	end)

	describe("0.46 FD42.20 | story quests offer legal and criminal paths where appropriate", function()
		local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
		-- Rule (0.46 autonomous design, documented in UPDATE_0.46): every story
		-- "recover" objective after the Prologue has a legal and an alternative
		-- (ordinary crime rules) branch converging on one proof; Prologue quests stay
		-- legal-only (new players, no accidental crime); deliveries to public
		-- institutions are civic hand-ins without a crime path.
		it("every post-Prologue story recover quest has both paths converging on one proof", function()
			local checked = 0
			for id, def in Catalog.Quests do
				if string.sub(id, 1, 5) == "MAIN." and def.objective.kind == "recover" then
					if def.storySection == "Prologue" then
						expect(#(def.branches or {})).toBe(0)
					else
						checked += 1
						local paths: { [string]: boolean } = {}
						local proof: string? = nil
						for _, branch in def.branches do
							paths[branch.path] = true
							proof = proof or branch.convergesTo
							expect(branch.convergesTo).toBe(proof)
						end
						expect(`{id}:{paths.legal == true and paths.alternative == true}`).toBe(`{id}:true`)
					end
				end
			end
			expect(checked >= 4).toBe(true)
		end)
	end)
end
