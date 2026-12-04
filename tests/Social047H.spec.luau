--!strict
-- 0.47 Chapter H02 (lane H-social): unranked cups through DuelService,
-- the property exhibition and the community restorations (Social047 flag).
-- Consent / refusal, no wager / inventory change / death reward, blocking
-- and privacy, the per-character cap, solo scaling, no idle reward,
-- anti-collusion, exhibition privacy, rewards paid once and flag off.

local fs = require("@lune/fs")
local task = require("@lune/task")
local roblox = require("@lune/roblox") :: any

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Social = Runtime.require(Shared .. "Config/Social047")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Cosmetics = Runtime.require(Shared .. "Config/Cosmetics")
	local Events047 = Runtime.require(Shared .. "Config/Events047")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local TournamentRules = Runtime.require(Server .. "Util/TournamentRules")
	local CommunityRules = Runtime.require(Server .. "Util/CommunityRules")
	local ExhibitionRules = Runtime.require(Server .. "Util/ExhibitionRules")
	local ReceiptLedger = Runtime.require(Server .. "Util/ReceiptLedger")
	local Services = require("./lib/Services")

	local function read(path: string): string
		return fs.readFile(path)
	end

	local function flags(on: boolean): any
		return {
			isEnabled = function(name: string)
				return on and (name == "Social047" or name == "Duels")
			end,
		}
	end

	-- A save with the records these services touch (receipts, unlocks).
	local function save(): any
		return { Receipts = {}, Unlocks = {}, Extras = { Reputation = {} }, Level = 10 }
	end

	describe("0.47 H02 | social activity data (Social_Activities.json)", function()
		it("the 2 cups, 4 community restorations and their links resolve", function()
			expect(#Social.Cups).toBe(2)
			expect(Social.CupById["GDE.Duel.Training"].name).toBe("Equal Focus Cup")
			expect(Social.CupById["GDE.Duel.Bracket"].name).toBe("Bracket Masters")
			expect(Social.CupById["GDE.Duel.Training"].normalized).toBe(true)
			expect(Social.CupById["GDE.Duel.Bracket"].bracket).toBe(true)
			for _, spellId in Social.CupById["GDE.Duel.Training"].loadout do
				expect(`{spellId} {Spells[spellId] ~= nil}`).toBe(`{spellId} true`)
			end
			expect(#Social.Communities).toBe(4)
			for _, community in Social.Communities do
				expect(community.id).toBe(`GDE.Community.{community.region}`)
				local event = Events047.ById[community.eventId]
				expect(`{community.eventId} {event ~= nil}`).toBe(`{community.eventId} true`)
				expect(community.eventId).toBe(`GDE.Event.{community.region}.Chain.3`)
				-- the ordinary work reward: the chain's own district work pool
				expect(`{event.rewardPool} {LootTables.DistrictPools[event.rewardPool] ~= nil}`).toBe(
					`{event.rewardPool} true`
				)
			end
			expect(Social.Community.Goal).toBe(20)
			expect(Social.Community.PerCharacter).toBe(5)
			expect(Social.Community.MinRequired).toBe(3)
			expect(Social.Community.ReputationPoints).toBe(5)
		end)
		it("recognition titles are cosmetic titles; receipt families are budgeted", function()
			for _, cup in Social.Cups do
				expect(`{cup.title} {Cosmetics[cup.title] and Cosmetics[cup.title].slot}`).toBe(`{cup.title} Title`)
			end
			expect(ReceiptLedger.budget(Social.Tournament.ReceiptKind)).toBeAtLeast(100)
			expect(ReceiptLedger.budget(Social.Community.ReceiptKind)).toBeAtLeast(100)
		end)
		it("flag Social047 is off by default and on in the Gameplay profile", function()
			expect(Features.Flags.Social047.default).toBe(false)
			expect(Features.Profiles.Gameplay.Social047).toBe(true)
		end)
		it("no ranked PvP, minigame, guild or companion: no tavern game is built", function()
			for _, path in
				{
					"src/server/Services/Common/TournamentService.luau",
					"src/server/Services/Common/CommunityRestorationService.luau",
					"src/server/Services/Neighborhood/ExhibitionService.luau",
					"src/shared/Config/Social047.luau",
				}
			do
				local source = read(path)
				for _, banned in { "GDE.Tavern.", "Elo", "Ladder", "Guild", "Companion", "Leaderboard" } do
					expect(`{path} {banned} {string.find(source, banned, 1, true) == nil}`).toBe(`{path} {banned} true`)
				end
			end
		end)
		it("every text key the rules return exists", function()
			for _, key in
				{
					"Tournament.NotSameBracket",
					"Community047.Invalid",
					"Community047.Closed",
					"Community047.Duplicate",
					"Community047.Capped",
					"Community047.Unavailable",
					"Exhibition047.NeedHouse",
					"Exhibition047.NeedVisits",
					"Exhibition047.NeedDisplays",
				}
			do
				expect(`{key} {Strings.en[key] ~= nil}`).toBe(`{key} true`)
			end
			for _, reason in Social.Exhibition.ReportReasons do
				local key = `Ui.Social047.Reason{reason}`
				expect(`{key} {Strings.en[key] ~= nil}`).toBe(`{key} true`)
			end
		end)
	end)

	describe("0.47 H02 | cup rules (TournamentRules)", function()
		local training = Social.CupById["GDE.Duel.Training"]
		local bracket = Social.CupById["GDE.Duel.Bracket"]
		it("best of three: the first to two knockouts wins", function()
			local m = TournamentRules.new(training.id, 1, 2)
			TournamentRules.recordBout(m, training, 1, "defeated")
			expect(m.state).toBe("Live")
			TournamentRules.recordBout(m, training, 2, "defeated")
			expect(m.state).toBe("Live")
			TournamentRules.recordBout(m, training, 1, "defeated")
			expect(m.state).toBe("Won")
			expect(m.winner).toBe(1)
			expect(m.bouts).toBe(3)
			-- a finished match takes no more bouts
			TournamentRules.recordBout(m, training, 2, "defeated")
			expect(m.bouts).toBe(3)
		end)
		it("only an authoritative knockout decides: timeouts and leaving void the match", function()
			for _, reason in { "time is up", "a duelist left", "a duelist left the grounds" } do
				local m = TournamentRules.new(training.id, 1, 2)
				TournamentRules.recordBout(m, training, 1, reason)
				expect(m.state).toBe("Void")
			end
			local m = TournamentRules.new(training.id, 1, 2)
			TournamentRules.recordBout(m, training, 99, "defeated") -- not a side
			expect(m.state).toBe("Void")
		end)
		it("Bracket Masters uses the map gear-score brackets", function()
			expect(TournamentRules.bracketOf(2, 4)).toBe("Map1")
			expect(TournamentRules.bracketOf(0, 50)).toBe(nil)
			expect(TournamentRules.entryProblem(bracket, { scoreA = 1, scoreB = 60 })).toBe("Tournament.NotSameBracket")
			expect(TournamentRules.entryProblem(bracket, { scoreA = 5, scoreB = 6 })).toBe(nil)
			expect(TournamentRules.entryProblem(training, { scoreA = 1, scoreB = 60 })).toBe(nil) -- normalized
			expect(TournamentRules.bracketOf(0 / 0, 1)).toBe(nil)
		end)
		it("anti-collusion: a repeated pair never counts twice; private servers never count", function()
			local receipts: { [string]: any } = {}
			local function won(a: number, b: number): any
				local m = TournamentRules.new(bracket.id, a, b)
				TournamentRules.recordBout(m, bracket, a, "defeated")
				TournamentRules.recordBout(m, bracket, a, "defeated")
				return m
			end
			local credit = TournamentRules.credit(won(1, 2), bracket, receipts, false, false)
			expect(credit.countWin).toBe(true)
			expect(credit.title).toBe(false)
			receipts[TournamentRules.winKey(bracket.id, 2)] = { Kind = "Tournament", At = 0 }
			-- the same opponent again (farming pair): nothing new
			for _ = 1, 5 do
				local again = TournamentRules.credit(won(1, 2), bracket, receipts, false, false)
				expect(again.countWin).toBe(false)
				expect(again.title).toBe(false)
			end
			receipts[TournamentRules.winKey(bracket.id, 3)] = { Kind = "Tournament", At = 0 }
			-- a third distinct opponent earns the title, never on a private server
			expect(TournamentRules.credit(won(1, 4), bracket, receipts, true, false).countWin).toBe(false)
			expect(TournamentRules.credit(won(1, 4), bracket, receipts, false, false).title).toBe(true)
			expect(TournamentRules.credit(won(1, 4), bracket, receipts, false, true).title).toBe(false) -- owned
			local void = TournamentRules.new(bracket.id, 1, 5)
			TournamentRules.recordBout(void, bracket, nil, "time is up")
			expect(TournamentRules.credit(void, bracket, receipts, false, false).countWin).toBe(false)
		end)
	end)

	-- TournamentService with a fake DuelService that records consent and bouts.
	local function cupHarness(on: boolean, allow: boolean?)
		local net = Services.net()
		local env, fakes = Services.engine(Runtime)
		local a = Services.player(11, fakes.Players)
		local b = Services.player(22, fakes.Players)
		fakes.Players.list = { a, b }
		local datas = { [a] = save(), [b] = save() }
		local log = { bouts = {} :: { any }, normalized = {} :: { [any]: boolean }, overrides = {} :: { [any]: any } }
		local DuelService = {
			IsEnabled = function()
				return on
			end,
			CanChallenge = function(_, player, target, answer)
				if allow == false and not answer then
					return false, `{target.DisplayName} isn't taking duel challenges from you.`
				end
				return player ~= target, nil
			end,
			Begin = function(_, p, q, onEnd)
				table.insert(
					log.bouts,
					{ p = p, q = q, onEnd = onEnd, normalized = log.normalized[p] and log.normalized[q] }
				)
				return true
			end,
		}
		local function forbidden(name: string)
			return function()
				error(`{name} must never be called by a cup`)
			end
		end
		local InventoryService = {
			GetGearScore = function(_, player)
				return if player == a then 2 else 3
			end,
			Transact = forbidden("Transact"),
			Deliver = forbidden("Deliver"),
			RemoveItem = forbidden("RemoveItem"),
		}
		local DataService = {
			GetData = function(_, player)
				return datas[player]
			end,
			AddGold = forbidden("AddGold"),
			TrySpendGold = forbidden("TrySpendGold"),
		}
		local Receipts = Services.load(Runtime, Server .. "Services/Common/ReceiptService", env, {})
		Receipts:Init({ DataService = DataService })
		local granted: { string } = {}
		local service = Services.load(
			Runtime,
			Server .. "Services/Common/TournamentService",
			env,
			{ Net = net, FeatureFlags = flags(on) }
		)
		service.BoutGapSeconds = 0
		service:Init({
			DuelService = DuelService,
			GearService = {
				SetNormalized = function(_, player, value)
					log.normalized[player] = value
				end,
			},
			PlayerStateService = {
				SetLoadoutOverride = function(_, player, spells)
					log.overrides[player] = spells
				end,
				GetMana = function()
					return 40, 100
				end,
				GiveMana = function() end,
			},
			CombatService = { SetPlateOverride = function() end },
			InventoryService = InventoryService,
			DataService = DataService,
			ReceiptService = Receipts,
			UnlockService = {
				Grant = function(_, player, id)
					local data = datas[player]
					if data.Unlocks[id] then
						return false
					end
					data.Unlocks[id] = true
					table.insert(granted, id)
					return true
				end,
			},
			SocialService = { RecordMet = function() end },
			RaidService = {
				IsInRun = function()
					return false
				end,
			},
		})
		return service, a, b, log, datas, granted, net
	end

	describe("0.47 H02 | cups run through DuelService consent and bouts", function()
		it("a challenge alone starts nothing; the same cup challenged back starts the match", function()
			local service, a, b, log = cupHarness(true)
			expect(service:Challenge(a, "GDE.Duel.Training", b)).toBe(true)
			expect(#log.bouts).toBe(0)
			expect(service:IsInMatch(a)).toBe(false)
			-- answering with another cup is a new challenge, not consent
			service:Challenge(b, "GDE.Duel.Bracket", a)
			expect(#log.bouts).toBe(0)
			service:Challenge(a, "GDE.Duel.Bracket", b)
			expect(#log.bouts).toBe(1)
			expect(service:IsInMatch(a) and service:IsInMatch(b)).toBe(true)
		end)
		it("privacy and blocks refuse a challenge (DuelService:CanChallenge)", function()
			local service, a, b, log, _, _, net = cupHarness(true, false)
			expect(service:Challenge(a, "GDE.Duel.Training", b)).toBe(false)
			expect(#log.bouts).toBe(0)
			local last = net.sent[#net.sent]
			expect(last.remote).toBe("Notify")
			expect(last.player).toBe(a)
		end)
		it("Equal Focus normalizes both duelists for every bout and restores them", function()
			local service, a, b, log, datas, granted = cupHarness(true)
			service:Challenge(a, "GDE.Duel.Training", b)
			service:Challenge(b, "GDE.Duel.Training", a)
			expect(#log.bouts).toBe(1)
			expect(log.bouts[1].normalized).toBe(true)
			expect(#log.overrides[a]).toBe(2)
			expect(a:GetAttribute("CupId")).toBe("GDE.Duel.Training")
			log.bouts[1].onEnd(a.UserId, "defeated")
			task.wait(0.05)
			expect(#log.bouts).toBe(2)
			expect(a:GetAttribute("CupScore")).toBe("1-0")
			log.bouts[2].onEnd(a.UserId, "defeated")
			task.wait(0.05)
			expect(service:IsInMatch(a)).toBe(false)
			expect(log.normalized[a]).toBe(false)
			expect(log.normalized[b]).toBe(false)
			expect(log.overrides[a]).toBe(nil)
			expect(a:GetAttribute("CupId")).toBe(nil)
			-- recognition only, once: the title and one distinct-opponent record
			expect(datas[a].Unlocks.Cosmetic_TitleEqualFocusVictor).toBe(true)
			expect(datas[a].Receipts[TournamentRules.titleKey("GDE.Duel.Training")] ~= nil).toBe(true)
			expect(#granted).toBe(1)
			expect(next(datas[b].Unlocks)).toBe(nil) -- the loser loses nothing and gains nothing
			-- the same pair again: no second payment
			service:Challenge(a, "GDE.Duel.Training", b)
			service:Challenge(b, "GDE.Duel.Training", a)
			log.bouts[3].onEnd(a.UserId, "defeated")
			task.wait(0.05)
			log.bouts[4].onEnd(a.UserId, "defeated")
			task.wait(0.05)
			expect(#granted).toBe(1)
		end)
		it("a timeout voids the match: no further bout, nothing recorded", function()
			local service, a, b, log, datas = cupHarness(true)
			service:Challenge(a, "GDE.Duel.Bracket", b)
			service:Challenge(b, "GDE.Duel.Bracket", a)
			log.bouts[1].onEnd(nil, "time is up")
			task.wait(0.05)
			expect(#log.bouts).toBe(1)
			expect(service:IsInMatch(a)).toBe(false)
			expect(next(datas[a].Receipts)).toBe(nil)
			expect(next(datas[b].Receipts)).toBe(nil)
		end)
		it("Bracket Masters needs three distinct opponents: one win records, no title yet", function()
			local service, a, b, log, datas, granted = cupHarness(true)
			service:Challenge(a, "GDE.Duel.Bracket", b)
			service:Challenge(b, "GDE.Duel.Bracket", a)
			log.bouts[1].onEnd(b.UserId, "defeated")
			task.wait(0.05)
			log.bouts[2].onEnd(b.UserId, "defeated")
			task.wait(0.05)
			expect(datas[b].Receipts[TournamentRules.winKey("GDE.Duel.Bracket", a.UserId)] ~= nil).toBe(true)
			expect(#granted).toBe(0)
		end)
		it("flag off: no cup starts", function()
			local service, a, b, log = cupHarness(false)
			expect(service:Challenge(a, "GDE.Duel.Training", b)).toBe(false)
			service:Challenge(b, "GDE.Duel.Training", a)
			expect(#log.bouts).toBe(0)
		end)
	end)

	describe("0.47 H02 | DuelService consent and authoritative results", function()
		local function duelHarness(privacy: string)
			local env, fakes = Services.engine(Runtime)
			local function character(x: number): any
				local root = { Position = roblox.Vector3.new(x, 0, 0) }
				local humanoid = { Health = 100, MaxHealth = 100 }
				return {
					FindFirstChild = function(_, name)
						return if name == "HumanoidRootPart" then root else nil
					end,
					FindFirstChildOfClass = function()
						return humanoid
					end,
				}
			end
			local a = Services.player(11, fakes.Players)
			local b = Services.player(22, fakes.Players)
			a.Character, b.Character = character(0), character(10)
			fakes.Players.list = { a, b }
			local service = Services.load(Runtime, Server .. "Services/Common/DuelService", env, {
				Net = Services.net(),
				FeatureFlags = flags(true),
				PlaceInfo = {
					kind = function()
						return "Tavern"
					end,
				},
			})
			service:Init({
				CombatService = {},
				RaidService = {
					IsInRun = function()
						return false
					end,
				},
				SocialService = {
					Allows = function()
						return privacy == "Everyone"
					end,
				},
				SquadService = {},
			})
			return service, a, b
		end
		it("CanChallenge keeps the privacy refusal, and an answer is always allowed", function()
			local service, a, b = duelHarness("Nobody")
			local ok, message = service:CanChallenge(a, b, false)
			expect(ok).toBe(false)
			expect(type(message)).toBe("string")
			expect((service:CanChallenge(a, b, true))).toBe(true)
			local open = duelHarness("Everyone")
			expect((open:CanChallenge(a, b, false))).toBe(true)
		end)
		it("Begin reports the bout result; a timeout has no winner", function()
			local service, a, b = duelHarness("Everyone")
			service.MaxSeconds = 0.01
			local results: { any } = {}
			expect(service:Begin(a, b, function(winner, reason)
				table.insert(results, { winner = winner, reason = reason })
			end)).toBe(true)
			expect(service:AreDueling(a, b)).toBe(true)
			expect((service:CanChallenge(a, b, true))).toBe(false) -- busy
			task.wait(0.1)
			expect(#results).toBe(1)
			expect(results[1].winner).toBe(nil)
			expect(results[1].reason).toBe("time is up")
			expect(service:AreDueling(a, b)).toBe(false)
		end)
	end)

	describe("0.47 H02 | normalized practice gear (static wiring)", function()
		it("gear, wand, boss traits and mastery all yield to an Equal Focus bout", function()
			local gear = read("src/server/Services/Common/GearService.luau")
			expect(string.find(gear, "RaidService:IsPolice(player) or normalized[player] == true", 1, true) ~= nil).toBe(
				true
			)
			expect(string.find(gear, 'isEnabled("CombatModel") or normalized[player]', 1, true) ~= nil).toBe(true)
			expect(string.find(gear, "if normalized[player] then", 1, true) ~= nil).toBe(true) -- max health 100
			local boss = read("src/server/Services/Common/BossGearService.luau")
			expect(string.find(boss, "GearService:IsNormalized(player)", 1, true) ~= nil).toBe(true)
			local spell = read("src/server/Services/Common/SpellService.luau")
			expect(string.find(spell, "masteryResolver(player, baseSpell)", 1, true)).toBe(nil)
			expect(string.find(spell, "resolveSpell(player, baseSpell)", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.47 H02 | community restoration rules", function()
		it("solo scaling: 3 per contributor, at least 3, at most 20", function()
			expect(CommunityRules.required(0)).toBe(3)
			expect(CommunityRules.required(1)).toBe(3)
			expect(CommunityRules.required(2)).toBe(6)
			expect(CommunityRules.required(6)).toBe(18)
			expect(CommunityRules.required(7)).toBe(20)
			expect(CommunityRules.required(50)).toBe(20)
		end)
		it("distinct receipts, at most 5 per character, closed once reached", function()
			local entry = CommunityRules.empty()
			-- seven contributors keep the goal at its full 20
			for userId = 1, 7 do
				expect((CommunityRules.contribute(entry, userId, "s:start"))).toBe(true)
			end
			expect(select(2, CommunityRules.contribute(entry, 1, "s:start"))).toBe("Community047.Duplicate")
			for n = 1, 4 do
				expect((CommunityRules.contribute(entry, 1, `r:k{n}`))).toBe(true)
			end
			expect(CommunityRules.mine(entry, 1)).toBe(5)
			expect(select(2, CommunityRules.contribute(entry, 1, "r:k9"))).toBe("Community047.Capped")
			expect(entry.reached).toBe(false)
			local n = 0
			while not entry.reached do
				n += 1
				assert(n < 50, "never reached")
				CommunityRules.contribute(entry, 2 + (n % 6), `r:x{n}`)
			end
			expect(entry.total).toBe(20)
			expect(select(2, CommunityRules.contribute(entry, 99, "r:late"))).toBe("Community047.Closed")
			expect(CommunityRules.payable(entry, 99)).toBe(false) -- no idle reward
			expect(CommunityRules.payable(entry, 1)).toBe(true)
		end)
		it("a solo wizard reaches the scaled goal alone", function()
			local entry = CommunityRules.empty()
			CommunityRules.contribute(entry, 5, "r:a")
			CommunityRules.contribute(entry, 5, "s:b")
			expect(entry.reached).toBe(false)
			CommunityRules.contribute(entry, 5, "s:c")
			expect(entry.reached).toBe(true)
		end)
		it("regions come from the place; the Tavern has none; malformed stores read empty", function()
			expect(CommunityRules.regionOf("Map", "Map1", nil)).toBe("H")
			expect(CommunityRules.regionOf("Map", "Moonspire", nil)).toBe("M")
			expect(CommunityRules.regionOf("Neighborhood", nil, "S.HOME")).toBe("S")
			expect(CommunityRules.regionOf("Tavern", nil, nil)).toBe(nil)
			expect(CommunityRules.read("junk").total).toBe(0)
			local read = CommunityRules.read({ users = { ["1"] = { "a", "b", "c", "d", "e", "f", 7 } }, reached = 1 })
			expect(read.total).toBe(5)
			expect(read.reached).toBe(false)
		end)
	end)

	local function communityHarness(on: boolean)
		local net = Services.net()
		local env, fakes = Services.engine(Runtime)
		local p = Services.player(7, fakes.Players)
		local idle = Services.player(8, fakes.Players)
		fakes.Players.list = { p, idle }
		local datas = { [p] = save(), [idle] = save() }
		local DataService = {
			GetData = function(_, player)
				return datas[player]
			end,
		}
		local Receipts = Services.load(Runtime, Server .. "Services/Common/ReceiptService", env, {})
		Receipts:Init({ DataService = DataService })
		local Store = Services.load(Runtime, Server .. "Util/CommunityStore", env, {})
		Store.UseMemory = true
		Store.reset()
		local service = Services.load(Runtime, Server .. "Services/Common/CommunityRestorationService", env, {
			Net = net,
			FeatureFlags = flags(on),
			CommunityStore = Store,
			PlaceInfo = {
				kind = function()
					return "Map"
				end,
				mapId = function()
					return "Map1"
				end,
				neighborhoodId = function()
					return nil
				end,
			},
		})
		local delivered: { any } = {}
		service:Init({
			DataService = DataService,
			ReceiptService = Receipts,
			InventoryService = {
				CreateLoot = function(_, templateId)
					return { uid = `u{#delivered + 1}`, id = templateId }
				end,
				Deliver = function(_, player, item)
					table.insert(delivered, { player = player, item = item })
					return "Stash"
				end,
			},
			ProgressExtrasService = {
				AddReputation = function(_, player, key, points)
					local rep = datas[player].Extras.Reputation
					rep[key] = (rep[key] or 0) + points
					return true
				end,
			},
			QuestService = { OnAuthoredRecorded = function() end },
		})
		return service, p, idle, datas, delivered, Store
	end

	describe("0.47 H02 | CommunityRestorationService pays contributors once", function()
		it("solo goal: three receipts pay standing 5 + one work roll, once; the idle player gets nothing", function()
			local service, p, idle, datas, delivered = communityHarness(true)
			expect((service:Contribute(p, "r:restore-1"))).toBe(true)
			expect((service:Contribute(p, "r:restore-1"))).toBe(false) -- distinct only
			expect((service:Contribute(p, "s:GDE.Site.H.D02.1"))).toBe(true)
			expect((service:Contribute(p, "s:GDE.Site.H.D10.1"))).toBe(true)
			task.wait(0.05)
			expect(datas[p].Extras.Reputation.RegionH).toBe(5)
			local paid = 0
			for key in datas[p].Receipts do
				if string.sub(key, 1, 7) == "comm:H:" then
					paid += 1
				end
			end
			expect(paid).toBe(1)
			expect(#delivered).toBeAtMost(1)
			expect(service:Settle(p)).toBe(0) -- never twice
			expect(service:Settle(idle)).toBe(0) -- no idle reward
			expect(datas[idle].Extras.Reputation.RegionH).toBe(nil)
			expect(next(datas[idle].Receipts)).toBe(nil)
			for _, entry in delivered do
				expect(entry.player).toBe(p)
			end
		end)
		it("the per-character cap holds: a second contributor raises the goal to 6", function()
			local service, p, idle = communityHarness(true)
			expect((service:Contribute(idle, "s:one", "S"))).toBe(true)
			local accepted = 0
			for n = 1, 8 do
				if service:Contribute(p, `r:k{n}`, "S") then
					accepted += 1
				end
			end
			expect(accepted).toBe(Social.Community.PerCharacter) -- 1 + 5 = 6 reached
		end)
		it("fails closed when the store is down: nothing counted, nothing paid", function()
			local service, p, _, datas, _, Store = communityHarness(true)
			Store.UseMemory = false
			Store.reset({
				UpdateAsync = function()
					error("MemoryStore down")
				end,
				GetAsync = function()
					error("MemoryStore down")
				end,
			})
			local ok, why = service:Contribute(p, "r:x")
			expect(ok).toBe(false)
			expect(why).toBe("Community047.Unavailable")
			expect(service:Settle(p)).toBe(0)
			expect(next(datas[p].Receipts)).toBe(nil)
			Store.UseMemory = true
		end)
		it("flag off: no contribution and no payout", function()
			local service, p, _, datas = communityHarness(false)
			expect((service:Contribute(p, "r:x"))).toBe(false)
			expect(service:Settle(p)).toBe(0)
			expect(next(datas[p].Receipts)).toBe(nil)
		end)
		it("only real restoration and survey facts feed it (static wiring)", function()
			local source = read("src/server/Services/Common/CommunityRestorationService.luau")
			expect(string.find(source, "event.receiptKind == Restoration.ReceiptKind", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "ExplorationService:OnSurveyPoint", 1, true) ~= nil).toBe(true)
			expect(string.find(source, 'field == "survey"', 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.47 H02 | exhibition privacy (GDE.Exhibit.Property)", function()
		local row = ExhibitionRules.row(5, "Owner", "H.HOME", "Friends", { "B", "A" })
		local function viewer(relation: string, extra: { [string]: any }?): any
			local v: { [string]: any } = { userId = 9, relation = relation, blocked = false, hidden = {}, reports = 0 }
			for k, value in extra or {} do
				v[k] = value
			end
			return v
		end
		it("a row carries fixed facts only: no UID, position, server or text", function()
			local keys = {}
			for key in row do
				table.insert(keys, key)
			end
			table.sort(keys)
			local allowed = table.clone(ExhibitionRules.Fields)
			table.sort(allowed)
			expect(table.concat(keys, ",")).toBe(table.concat(allowed, ","))
			expect(table.concat(row.displays, ",")).toBe("A,B")
			expect(
				ExhibitionRules.read({ userId = 5, name = "x", neighborhood = "H.HOME", visits = "Nope", displays = {} })
			).toBe(nil)
		end)
		it("only allowed visitors see it; blocks, hides and reports remove it", function()
			expect(ExhibitionRules.visible(row, viewer("Friend"))).toBe(true)
			expect(ExhibitionRules.visible(row, viewer("Other"))).toBe(false)
			local public = ExhibitionRules.row(5, "Owner", "H.HOME", "Public", { "A" })
			expect(ExhibitionRules.visible(public, viewer("Other"))).toBe(true)
			expect(ExhibitionRules.visible(public, viewer("Other", { blocked = true }))).toBe(false)
			expect(ExhibitionRules.visible(public, viewer("Other", { hidden = { [5] = true } }))).toBe(false)
			expect(ExhibitionRules.visible(public, viewer("Other", { reports = Social.Exhibition.ReportHide }))).toBe(
				false
			)
			local private = ExhibitionRules.row(5, "Owner", "H.HOME", "Private", { "A" })
			expect(ExhibitionRules.visible(private, viewer("Friend"))).toBe(false)
		end)
		it("opt-in needs a house, open visits and a display", function()
			expect(ExhibitionRules.openProblem(0, "Public", 1)).toBe("Exhibition047.NeedHouse")
			expect(ExhibitionRules.openProblem(1, "Private", 1)).toBe("Exhibition047.NeedVisits")
			expect(ExhibitionRules.openProblem(1, "Friends", 0)).toBe("Exhibition047.NeedDisplays")
			expect(ExhibitionRules.openProblem(1, "Friends", 1)).toBe(nil)
		end)
		it("reports: fixed reason codes, one per reporter, expiring", function()
			expect(ExhibitionRules.validReason("Offensive")).toBe(true)
			expect(ExhibitionRules.validReason("you are bad")).toBe(false)
			local reports = {}
			expect(ExhibitionRules.report(reports, 1, 100)).toBe(1)
			expect(ExhibitionRules.report(reports, 1, 110)).toBe(1)
			expect(ExhibitionRules.report(reports, 2, 120)).toBe(2)
			expect(ExhibitionRules.reportCount(reports, 120 + Social.Exhibition.ReportSeconds + 50)).toBe(0)
		end)
		it("the service moves no item and enters only through the visit rule (static)", function()
			local source = read("src/server/Services/Neighborhood/ExhibitionService.luau")
			for _, call in { "Transact", "Deliver", "RemoveItem", "AddGold", "TrySpendGold", "GiveItem" } do
				expect(`{call} {string.find(source, call .. "(", 1, true) == nil}`).toBe(`{call} true`)
			end
			expect(string.find(source, "PropertyService:Visit(player, owner)", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "JobId", 1, true)).toBe(nil)
			expect(string.find(source, "Position", 1, true)).toBe(nil)
		end)
	end)
end
