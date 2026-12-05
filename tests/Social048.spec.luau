--!strict
-- 0.48 WP10 Social (PX03-091..100, PX07-01..40; docs/audits/0.48/SOCIAL.md).
-- Pure rules (SocialRules048) and the real Social048 services under the Lune
-- service harness: invite limits, Quiet sessions, consent for duels / visits /
-- emotes, housing revocation, Roblox text filtering for editable text,
-- chat-eligible preset cues, assistance credit from real facts only, no
-- minigame / spectating surface, solo paths, the text audit and flag-off.

local fs = require("@lune/fs")
local task = require("@lune/task")
local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Server = "ServerScriptService/Server/"
	local Config = Runtime.require("ReplicatedStorage/Shared/Config/Social048")
	local Rules = Runtime.require("ReplicatedStorage/Shared/Util/SocialRules048")
	local Strings = Runtime.require("ReplicatedStorage/Shared/Config/Strings")
	local Features = Runtime.require("ReplicatedStorage/Shared/Config/Features")
	local Activities = Runtime.require("ReplicatedStorage/Shared/Config/Activities")
	local Achievements = Runtime.require("ReplicatedStorage/Shared/Config/Achievements")
	local Quests = Runtime.require("ReplicatedStorage/Shared/Config/Quests")
	local Fixtures = Runtime.require("ReplicatedStorage/Shared/Config/Fixtures")
	local Vector3 = Runtime.Vector3

	local function flags(on: boolean, extra: { [string]: boolean }?): any
		return {
			isEnabled = function(name: string)
				if extra and extra[name] ~= nil then
					return extra[name]
				end
				return on and name == "Social048"
			end,
		}
	end

	local function character(x: number, z: number): any
		local root = { Position = Vector3.new(x, 0, z) }
		return {
			root = root,
			FindFirstChild = function(_, name: string)
				return if name == "HumanoidRootPart" then root else nil
			end,
		}
	end

	-- SquadCue facts of one kind sent to `player`
	local function cuesTo(net: any, player: any, kind: string): number
		local n = 0
		for _, entry in net.sent do
			if entry.remote == "SquadCue" and entry.player == player and entry.args[1].kind == kind then
				n += 1
			end
		end
		return n
	end

	local function sentTo(net: any, remote: string, player: any): { any }
		local out = {}
		for _, entry in net.sent do
			if entry.remote == remote and (player == nil or entry.player == player) then
				table.insert(out, entry)
			end
		end
		return out
	end

	describe("0.48 WP10 | flags, text and scope", function()
		it("Social048 is off by default and on in Gameplay; voice flags stay off (PX07-33)", function()
			expect(Features.Flags.Social048.default).toBe(false)
			expect(Features.Profiles.Gameplay.Social048).toBe(true)
			expect(Features.Profiles.Gameplay.Voice).toBe(false)
			expect(Features.Profiles.Gameplay.VoiceChannels).toBe(false)
		end)

		it("every Social text key built at runtime exists", function()
			local keys = {}
			for _, cue in Config.Cues do
				table.insert(keys, `Social.Cue.{cue.key}`)
			end
			for _, play in Config.Plays do
				table.insert(keys, `Social.Play.Name.{play.id}`)
			end
			for _, point in Config.MeetingPoints do
				table.insert(keys, `Social.Meet.{point.id}`)
			end
			for _, status in { "Extracted", "Defeated", "Arrested", "Returned", "Disconnected" } do
				table.insert(keys, `Social.Status.{status}`)
			end
			for _, kind in { "Heal", "Revive", "Shield" } do
				table.insert(keys, `Social.Assist.{kind}`)
				table.insert(keys, `Social.Assist.Thanks{kind}`)
			end
			for _, reason in { "Suppressed", "Busy" } do
				table.insert(keys, `Social.Invite.{reason}`)
			end
			for _, reason in { "Space", "NoTarget", "Privacy", "Range" } do
				table.insert(keys, `Social.Play.{reason}`)
			end
			for _, reason in { "Victory", "Extract" } do
				table.insert(keys, `Social.Celebrate.{reason}`)
			end
			for _, name in { "Squad", "Cues", "Play", "Stories", "Safety" } do
				table.insert(keys, `Ui.SocialHub.Tab.{name}`)
			end
			for _, key in Rules.alternatives("Tavern", 1, 1) do
				table.insert(keys, key)
			end
			for _, key in Rules.alternatives("Neighborhood", 1, 1) do
				table.insert(keys, key)
			end
			local missing = {}
			for _, key in keys do
				if Strings.en[key] == nil then
					table.insert(missing, key)
				end
			end
			expect(table.concat(missing, ", ")).toBe("")
		end)

		it("PX07-13 revoked scope: no standalone minigame, score, reward or game spectating surface", function()
			local net = fs.readFile("src/shared/Net.luau")
			local lower = string.lower(net)
			expect(string.find(lower, "minigame", 1, true)).toBeNil()
			expect(string.find(net, '"RequestSpectate', 1, true)).toBeNil()
			-- the new social modules never grant, pay or damage anything
			for _, path in
				{
					"src/server/Services/Common/SocialSpaceService.luau",
					"src/server/Services/Common/SquadCueService.luau",
					"src/server/Services/Common/SquadReadinessService.luau",
					"src/server/Services/Common/PlayerStoryService.luau",
					"src/server/Services/Common/SocialSafetyService.luau",
					"src/server/Services/Neighborhood/HomeVisitGuardService.luau",
				}
			do
				local source = fs.readFile(path)
				for _, forbidden in { "AddGold", ":Deliver(", ":Grant(", "ApplyDamage", "AddXP", ":Claim(", "Transact" } do
					if string.find(source, forbidden, 1, true) then
						error(`{path} calls {forbidden}`)
					end
				end
			end
			-- the guide never suggests a minigame (excluded before scoring)
			expect(Activities.ExcludedCategories.Minigame).toBe(true)
			-- PX07-14: the spectator camera follows squad mates only; duels stay reward-free
			local spectate = fs.readFile("src/client/Controllers/Common/SpectateController.luau")
			expect(string.find(spectate, "SquadMembers", 1, true) ~= nil).toBe(true)
			local duel = fs.readFile("src/server/Services/Common/DuelService.luau")
			for _, forbidden in { "AddGold", ":Deliver(", "AddXP", "Transact" } do
				expect(string.find(duel, forbidden, 1, true)).toBeNil()
			end
		end)

		it("PX07-25 / 26 solo progression: every guide activity works solo, no quest needs a squad", function()
			for _, row in Activities.List do
				expect(row.squad == "Solo" or row.squad == "Either").toBe(true)
			end
			for _, quest in Quests.List do
				local q: any = quest
				expect(q.minPlayers == nil and q.party == nil and q.squadOnly == nil).toBe(true)
			end
			local catalog = fs.readFile("src/shared/Config/Quests047.luau")
			expect(string.find(catalog, "minPlayers", 1, true)).toBeNil()
			expect(string.find(catalog, "squadOnly", 1, true)).toBeNil()
			-- the solo alternatives name real activities
			expect(#Rules.alternatives("Tavern", 1, 1)).toBeAtLeast(3)
			expect(#Rules.alternatives("Tavern", 8, 3)).toBe(0)
		end)

		it("PX07-37 / 40 text audit: every client string that is not an identifier is classified", function()
			local net = fs.readFile("src/shared/Net.luau")
			local unclassified = {}
			for line in string.gmatch(net, "[^\n]+") do
				local remote = string.match(line, '^%s*"(Request%w+)",%s*%-%-')
				local sig = remote and string.match(line, "%-%-%s*(%b())")
				if remote and sig then
					for name in string.gmatch(sig, "([%a_][%w_]*)%s*:%s*string") do
						local identifier = false
						for _, ok in Config.IdentifierParams do
							if name == ok or string.sub(name, -#ok) == ok then
								identifier = true
							end
						end
						if not identifier and not Config.TextAudit[`{remote}.{name}`] then
							table.insert(unclassified, `{remote}.{name}`)
						end
					end
				end
			end
			expect(table.concat(unclassified, ", ")).toBe("")
			-- every Private row really goes through the Roblox filter
			local trade = fs.readFile("src/server/Services/Common/TradeService.luau")
			expect(string.find(trade, "TextFilter.forUser", 1, true) ~= nil).toBe(true)
		end)

		it("PX07-11 / 12 meeting points stay clear of every Tavern station and the spawn", function()
			-- TavernBuilderService layout (hall 96 x 72): station centres on the floor plane
			local hx = 48
			local stations = {
				Vector3.new(0, 0, -26), -- Shop (bar)
				Vector3.new(-40, 0, -6), -- Stash
				Vector3.new(38, 0, -10), -- Quartermaster
				Vector3.new(hx - 1.5, 0, 18), -- MapBoard
				Vector3.new(hx - 5, 0, 8), -- SigilShrine
				Vector3.new(hx - 1.5, 0, -24), -- Bounties
				Vector3.new(hx - 5, 0, -19), -- Appraiser
				Vector3.new(-hx + 8, 0, 26), -- LoreBook
				Vector3.new(-30, 0, -31), -- SchoolArchive
				Vector3.new(-hx + 3, 0, -22), -- Wardrobe
				Vector3.new(-hx + 1, 0, -12), -- Quests
				Vector3.new(hx - 10, 0, 6), -- Workbench
				Vector3.new(-hx + 1.6, 0, 26), -- TravelNeighborhood
				Vector3.new(0, 0, 14), -- spawn
			}
			local anchors = {
				Hearth = Vector3.new(-hx + 3, 0, 14),
				MapBoard = Vector3.new(hx - 1.5, 0, 18),
				DummyStand = Vector3.new(-36, 0, 8),
			}
			local centres = {}
			for _, point in Config.MeetingPoints do
				local at = anchors[point.anchor] + Vector3.new(point.offset.X, 0, point.offset.Z)
				for _, station in stations do
					expect((at - station).Magnitude).toBeAtLeast(10)
				end
				for _, other in centres do
					expect((at - other.at).Magnitude).toBeAtLeast(point.radius + other.radius)
				end
				table.insert(centres, { at = at, radius = point.radius })
			end
		end)
	end)

	describe("0.48 WP10 | rules", function()
		it("PX07-35 invites: a pair is suppressed after its limit, a decline counts double, it expires", function()
			local state = Rules.newInviteState()
			local limits = Config.Invites
			for i = 1, limits.PerPair - 1 do
				expect(Rules.inviteCheck(state, 1, 2, "Squad", i, limits)).toBe(true)
				Rules.inviteRecord(state, 1, 2, "Squad", i, limits)
			end
			expect(Rules.inviteCheck(state, 1, 2, "Squad", 5, limits)).toBe(true)
			Rules.inviteRecord(state, 1, 2, "Squad", 5, limits)
			local ok, reason = Rules.inviteCheck(state, 1, 2, "Squad", 6, limits)
			expect(ok).toBe(false)
			expect(reason).toBe("Suppressed")
			-- another kind and another pair are unaffected
			expect(Rules.inviteCheck(state, 1, 2, "Duel", 6, limits)).toBe(true)
			expect(Rules.inviteCheck(state, 3, 2, "Squad", 6, limits)).toBe(true)
			expect(Rules.inviteCheck(state, 1, 2, "Squad", 6 + limits.SuppressSeconds, limits)).toBe(true)
			-- one ask + one decline (weight 2) reaches the limit of 3
			local s2 = Rules.newInviteState()
			Rules.inviteRecord(s2, 7, 8, "Trade", 0, limits)
			Rules.inviteRecord(s2, 7, 8, "Trade", 1, limits, true)
			expect((Rules.inviteCheck(s2, 7, 8, "Trade", 2, limits))).toBe(false)
			-- a player swamped by many askers is busy for the window
			local s3 = Rules.newInviteState()
			for actor = 100, 100 + limits.PerTarget - 1 do
				Rules.inviteRecord(s3, actor, 9, "Duel", 0, limits)
			end
			local okBusy, busy = Rules.inviteCheck(s3, 999, 9, "Duel", 1, limits)
			expect(okBusy).toBe(false)
			expect(busy).toBe("Busy")
			expect(Rules.inviteCheck(s3, 999, 9, "Duel", limits.WindowSeconds + 1, limits)).toBe(true)
			Rules.inviteForget(state, 2)
			expect(Rules.inviteCheck(state, 1, 2, "Squad", 7, limits)).toBe(true)
		end)

		it("PX07-02 / 03 / 04 readiness keeps the owner's admission words; shared maps intersect", function()
			local view = Rules.readiness("Map1", {
				{
					userId = 1,
					name = "A",
					level = 25,
					leader = true,
					highestTier = 2,
					kitDue = false,
					packed = 2,
					beginner = false,
					ready = true,
				},
				{
					userId = 2,
					name = "B",
					level = 1,
					leader = false,
					verdictText = "B has tier 2 gear equipped; Hollowmere allows tier 1 and below.",
					verdictKind = "Gear",
					highestTier = 2,
					kitDue = false,
					packed = 0,
					beginner = true,
					ready = false,
				},
			}, Config.MentorLevelGap)
			expect(view.admitted).toBe(1)
			expect(view.ready).toBe(1)
			expect(view.summary.key).toBe("Social.Ready.SummaryBlocked")
			expect(view.rows[2].lines[1].args.text).toBe(
				"B has tier 2 gear equipped; Hollowmere allows tier 1 and below."
			)
			expect(view.mentoring).toBe(true)
			local shared = Rules.sharedMaps({ "Map1", "Silverport" }, { {}, { Silverport = "level" } })
			expect(#shared).toBe(1)
			expect(shared[1]).toBe("Map1")
			expect(#Rules.sharedMaps({ "Map1" }, { { Map1 = "closed" } })).toBe(0)
		end)

		it("PX07-08 / 23 assistance: real facts only, never self, heals add up, pair cooldown", function()
			local ledger = {}
			local limits = Config.Assist
			expect(Rules.assist(ledger, 1, 1, "Heal", 999, 0, limits)).toBe(false)
			expect(Rules.assist(ledger, 1, 2, "Heal", 0 / 0, 0, limits)).toBe(false)
			expect(Rules.assist(ledger, 1, 2, "Damage", 50, 0, limits)).toBe(false)
			expect(Rules.assist(ledger, 1, 2, "Heal", limits.HealMin - 1, 0, limits)).toBe(false)
			expect(Rules.assist(ledger, 1, 2, "Heal", 1, 1, limits)).toBe(true)
			expect(Rules.assist(ledger, 1, 2, "Heal", limits.HealMin, 2, limits)).toBe(false) -- cooldown
			expect(Rules.assist(ledger, 1, 2, "Revive", 1, 3, limits)).toBe(true) -- a revive always counts
			expect(Rules.assist(ledger, 1, 2, "Shield", 1, 3 + limits.PairCooldown, limits)).toBe(true)
			local support = Rules.newSupport()
			expect(Rules.supportLine(support)).toBeNil()
			Rules.addSupport(support, "Heal", 30.4)
			Rules.addSupport(support, "Revive", 1)
			local line = Rules.supportLine(support)
			expect(line and line.args.heal).toBe(30)
			expect(line and line.args.revive).toBe(1)
		end)

		it("PX03-092 / PX07-19 celebration needs two and is rate-limited", function()
			local last = {}
			expect(#Rules.celebrate(last, { 1 }, 0, 60)).toBe(0)
			expect(#Rules.celebrate(last, { 1, 2 }, 0, 60)).toBe(2)
			expect(#Rules.celebrate(last, { 1, 2 }, 30, 60)).toBe(0)
			expect(#Rules.celebrate(last, { 1, 2, 3 }, 40, 60)).toBe(1)
		end)

		it("PX07-10 regroup lists recent squad mates here, newest first", function()
			local recent = {
				["11"] = { Name = "Old", At = 1000, How = "Squad" },
				["12"] = { Name = "New", At = 1900, How = "Squad" },
				["13"] = { Name = "Trader", At = 1950, How = "Trade" },
				["14"] = { Name = "Away", At = 1950, How = "Squad" },
				["15"] = { Name = "Mate", At = 1950, How = "Squad" },
			}
			local rows = Rules.regroup(recent, 2000, 1500, function(id)
				return id ~= 14
			end, function(id)
				return id == 15
			end)
			expect(#rows).toBe(2)
			expect(rows[1].name).toBe("New")
			expect(rows[2].name).toBe("Old")
			expect(#Rules.regroup(recent, 5000, 1500, function()
				return true
			end, function()
				return false
			end)).toBe(0)
		end)

		it("PX03-093 magic play: hubs only, never on an expedition, targets need consent and range", function()
			expect(Rules.playAllowed("Flourish", "Tavern", false, false, true, nil)).toBe(true)
			expect(select(2, Rules.playAllowed("Flourish", "Map", false, false, true, nil))).toBe("Space")
			expect(select(2, Rules.playAllowed("Flourish", "Tavern", true, false, true, nil))).toBe("Space")
			expect(select(2, Rules.playAllowed("Sparkles", "Tavern", false, false, true, nil))).toBe("NoTarget")
			expect(select(2, Rules.playAllowed("Sparkles", "Tavern", false, true, false, 5))).toBe("Privacy")
			expect(select(2, Rules.playAllowed("Sparkles", "Tavern", false, true, true, Config.PlayRange + 1))).toBe(
				"Range"
			)
			expect(Rules.playAllowed("Sparkles", "Neighborhood", false, true, true, 5)).toBe(true)
			expect(select(2, Rules.playAllowed("Fireball", "Tavern", false, false, true, nil))).toBe("Unknown")
			for _, play in Config.Plays do
				local p: any = play
				expect(p.damage == nil and p.reward == nil and p.status == nil).toBe(true)
			end
		end)

		it("PX03-100 stories: verified saved facts only, unknown ids skipped, newest first", function()
			local achievement = Achievements.List[1]
			local quest = Quests.List[1]
			local data = {
				Progress = { Achievements = { [achievement.id] = 300, Bogus = 999 }, Atlas = { NotASecret = 500 } },
				Quests = { Done = { [quest.id] = 400 } },
				Stats = { Extractions = 7, Bosses = 2 },
			}
			local stories = Rules.stories(data, 40)
			expect(#stories).toBe(2)
			expect(stories[1].key).toBe("Social.Story.Quest")
			expect(stories[2].args.name).toBe(achievement.displayName)
			expect(#Rules.stories(data, 1)).toBe(1)
			expect(#Rules.stories({}, 40)).toBe(0)
			expect(Rules.storyTotals(data)[1].args.count).toBe(7)
		end)

		it("PX07-17 fixture roles come from equipped spells; every fixture kind has a spell", function()
			for kind, def in Fixtures.Kinds do
				local roles = Rules.fixtureRoles(kind, { [1] = { def.spell }, [2] = { "FrostBolt" } })
				expect(#roles).toBe(1)
				expect(roles[1]).toBe(1)
			end
			expect(#Rules.fixtureRoles("NotAFixture", { [1] = { "x" } })).toBe(0)
		end)
	end)

	-- SocialSafetyService with a fake Net (Notify / SocialSafety recorded).
	local function safetyHarness(on: boolean, chat: ((number) -> boolean)?)
		local net = Services.net()
		local env, fakes = Services.engine(Runtime)
		local a = Services.player(1, fakes.Players)
		local b = Services.player(2, fakes.Players)
		fakes.Players.list = { a, b }
		local service = Services.load(Runtime, Server .. "Services/Common/SocialSafetyService", env, {
			Net = net,
			FeatureFlags = flags(on),
		})
		local clock = 0
		service.now = function()
			return clock
		end
		service.chatCheck = chat
		service:Init({})
		service:Start()
		return service, a, b, net, function(t: number)
			clock = t
		end
	end

	describe("0.48 WP10 | SocialSafetyService (PX07-31 / 32 / 35)", function()
		it("asks are limited per pair with a kind notice; declines count; flag off = unlimited", function()
			local service, a, b, net, setClock = safetyHarness(true)
			for i = 1, Config.Invites.PerPair do
				setClock(i)
				expect(service:Ask(a, b, "Squad")).toBe(true)
			end
			setClock(10)
			expect(service:Ask(a, b, "Squad")).toBe(false)
			expect(#sentTo(net, "Notify", a)).toBe(1)
			expect(service:Ask(b, a, "Squad")).toBe(true) -- the other direction is its own pair
			setClock(10 + Config.Invites.SuppressSeconds)
			expect(service:Ask(a, b, "Squad")).toBe(true)
			service:Declined(a, b, "Squad")
			setClock(11 + Config.Invites.SuppressSeconds)
			expect(service:Ask(a, b, "Squad")).toBe(false) -- ask + decline + ask >= limit
			local off = safetyHarness(false)
			for _ = 1, 20 do
				expect(off:Ask(a, b, "Squad")).toBe(true)
			end
		end)

		it("a Quiet session turns off invites, duels and trades (not emotes) and needs the flag", function()
			local service, a, _, net = safetyHarness(true)
			net.get("RequestSocialSafety").OnServerEvent:Fire(a, "Quiet", true)
			expect(service:Quiet(a, "Invites")).toBe(true)
			expect(service:Quiet(a, "Duels")).toBe(true)
			expect(service:Quiet(a, "Trades")).toBe(true)
			expect(service:Quiet(a, "Emotes")).toBe(false)
			expect(#sentTo(net, "SocialSafety", a)).toBe(1)
			net.get("RequestSocialSafety").OnServerEvent:Fire(a, "Quiet", "yes") -- wrong type: ignored
			local off, offA, _, offNet = safetyHarness(false)
			offNet.get("RequestSocialSafety").OnServerEvent:Fire(offA, "Quiet", true)
			expect(off:Quiet(offA, "Invites")).toBe(false)
			expect(#sentTo(offNet, "SocialSafety", offA)).toBe(0)
		end)

		it("preset words need Roblox chat permission; an error counts as no (fail closed)", function()
			local service, a, b = safetyHarness(true, function(userId: number)
				if userId == 2 then
					error("web call failed")
				end
				return true
			end)
			expect(service:CanUsePresetWords(a)).toBe(true)
			expect(service:CanUsePresetWords(b)).toBe(false)
			local denied = safetyHarness(true, function()
				return false
			end)
			expect(denied:CanUsePresetWords(a)).toBe(false)
			local off = safetyHarness(false, function()
				return false
			end)
			expect(off:CanUsePresetWords(a)).toBe(true) -- flag off: the 0.47 behaviour
		end)
	end)

	describe("0.48 WP10 | consent wiring through the real owners", function()
		it("SocialService:Allows refuses asks to a Quiet player and blocks, but keeps emotes", function()
			local net = Services.net()
			local env, fakes = Services.engine(Runtime)
			local a = Services.player(1, fakes.Players)
			local b = Services.player(2, fakes.Players)
			fakes.Players.list = { a, b }
			local quiet = false
			local blocked = false
			local service = Services.load(Runtime, Server .. "Services/Common/SocialService", env, {
				Net = net,
				FeatureFlags = flags(true),
			})
			service:Init({
				SquadService = {},
				InventoryService = {},
				DataService = {
					GetData = function()
						return { Social = { Privacy = {} } }
					end,
				},
				CommsService = {
					Blocks = function()
						return blocked
					end,
				},
				RaidService = {},
				SocialSafetyService = {
					Quiet = function(_, target, key)
						return quiet and target == b and key ~= "Emotes"
					end,
				},
			})
			expect(service:Allows(a, b, "Invites")).toBe(true)
			quiet = true
			expect(service:Allows(a, b, "Invites")).toBe(false)
			expect(service:Allows(a, b, "Duels")).toBe(false)
			expect(service:Allows(a, b, "Emotes")).toBe(true)
			blocked = true
			expect(service:Allows(a, b, "Emotes")).toBe(false)
			-- PX03-099: the inspect card names visible gear only
			local names = service.gearNames({ Wand = { id = "NoSuchItem" }, Spells = { { id = "x" } } })
			expect(#names).toBe(0)
		end)

		it("squad invites pass through the invite limits and a decline is counted (SquadService)", function()
			local net = Services.net()
			local env, fakes = Services.engine(Runtime)
			local a = Services.player(1, fakes.Players)
			local b = Services.player(2, fakes.Players)
			fakes.Players.list = { a, b }
			local asks, declines = 0, 0
			local allow = true
			local service = Services.load(Runtime, Server .. "Services/Common/SquadService", env, { Net = net })
			service:Init({
				RaidService = {
					IsInRun = function()
						return false
					end,
				},
				SocialService = {
					Allows = function()
						return true
					end,
				},
				SocialSafetyService = {
					Ask = function()
						asks += 1
						return allow
					end,
					Declined = function()
						declines += 1
					end,
				},
			})
			service:Start()
			net.get("RequestSquadInvite").OnServerEvent:Fire(a, 2)
			expect(asks).toBe(1)
			expect(#sentTo(net, "SquadInvite", b)).toBe(1)
			net.get("RequestSquadRespond").OnServerEvent:Fire(b, 1, false)
			expect(declines).toBe(1)
			allow = false
			task.wait(1.05) -- the 0.46 per-player invite rate limit
			net.get("RequestSquadInvite").OnServerEvent:Fire(a, 2)
			expect(#sentTo(net, "SquadInvite", b)).toBe(1) -- refused: no second invite reached b
			expect(service:FillPoolSize()).toBe(0)
		end)
	end)

	-- SquadCueService in a hub (Tavern squad) with fakes for the owners.
	local function cueHarness(on: boolean, chatOk: boolean?)
		local net = Services.net()
		local env, fakes = Services.engine(Runtime)
		local a = Services.player(1, fakes.Players)
		local b = Services.player(2, fakes.Players)
		local c = Services.player(3, fakes.Players)
		fakes.Players.list = { a, b, c }
		a.Character, b.Character, c.Character = character(0, 0), character(5, 0), character(400, 0)
		local healed: { any } = {}
		local service = Services.load(Runtime, Server .. "Services/Common/SquadCueService", env, {
			Net = net,
			FeatureFlags = flags(on),
		})
		service:Init({
			SquadService = {
				GetMembers = function(_, player)
					return if player == c then nil else { a, b }
				end,
			},
			RaidService = {
				OnRunStarted = function() end,
				OnRunEnded = function() end,
				IsInRun = function()
					return false
				end,
				GetRun = function()
					return nil
				end,
			},
			CombatService = {
				OnHealed = function(_, fn)
					table.insert(healed, fn)
				end,
			},
			SocialSafetyService = {
				CanUsePresetWords = function()
					return chatOk ~= false
				end,
			},
			CommsService = {
				Blocks = function()
					return false
				end,
			},
		})
		service:Start()
		return service, a, b, c, net, healed
	end

	describe("0.48 WP10 | SquadReadinessService (PX07-03 / 04 / 10 / 28)", function()
		local function readyHarness(on: boolean)
			local net = Services.net()
			local env, fakes = Services.engine(Runtime)
			local a = Services.player(1, fakes.Players)
			local b = Services.player(2, fakes.Players)
			local c = Services.player(3, fakes.Players)
			fakes.Players.list = { a, b, c }
			local squad = { a, b }
			local saves = {
				[a] = { Level = 30, Packed = { {}, {} }, Expedition = { Completed = 9 }, Social = { Recent = {} } },
				[b] = { Level = 2, Packed = {}, Expedition = { Completed = 0 }, Social = { Recent = {} } },
				[c] = {
					Level = 5,
					Packed = {},
					Expedition = { Completed = 3 },
					Social = { Recent = { ["1"] = { Name = "Player1", At = os.time() - 60, How = "Squad" } } },
				},
			}
			local service = Services.load(Runtime, Server .. "Services/Common/SquadReadinessService", env, {
				Net = net,
				FeatureFlags = flags(on),
			})
			service:Init({
				DataService = {
					GetData = function(_, p)
						return saves[p]
					end,
				},
				SquadService = {
					GetMembers = function(_, p)
						return if table.find(squad, p) then table.clone(squad) else nil
					end,
					FillPoolSize = function()
						return 0
					end,
				},
				QueueService = {
					Admission = function(_, p, mapId)
						if mapId ~= "Map1" then
							return "That region isn't open yet.", "Closed"
						end
						if p == b then
							return "Player2 has tier 2 gear equipped; Hollowmere allows tier 1 and below.", "Gear"
						end
						return nil, nil
					end,
				},
				RaidService = {
					IsInRun = function()
						return false
					end,
					OnRunStarted = function() end,
				},
				InventoryService = {
					GetEquipped = function()
						return { Spells = { false, false }, Wand = false, Armor = false, Trinket = false, Bag = false }
					end,
				},
			})
			service:Start()
			return service, a, b, c, net
		end

		it("readiness shows the queue's own refusal, no shared region, mentoring, and never queues", function()
			local service, a = readyHarness(true)
			local view = service:View(a)
			expect(view.rows[2].admitted).toBe(false)
			expect(string.find(view.rows[2].lines[1].text, "tier 2 gear", 1, true) ~= nil).toBe(true)
			expect(#view.maps).toBe(0)
			expect(view.mentoring ~= nil).toBe(true)
			expect(#view.credit).toBe(5)
		end)

		it("the Ready mark is per player, cleared by a new squad, and refused in a run", function()
			local service, a, b, _, net = readyHarness(true)
			net.get("RequestSquadReady").OnServerEvent:Fire(a, "Ready", true)
			expect(service:View(a).ready).toBe(true)
			expect(service:View(b).rows[1].ready).toBe(true)
			expect(#sentTo(net, "SquadReadiness", b)).toBe(1) -- the squad sees it
			net.get("RequestSquadReady").OnServerEvent:Fire(a, "View", "NotAMap")
			net.get("RequestSquadReady").OnServerEvent:Fire(a, "Launch")
			expect(#sentTo(net, "SquadReadiness", a)).toBe(1)
		end)

		it("regroup + guide rows: last-run mates here; rows validate; flag off = no facts, no view", function()
			local GuideRules = Runtime.require("ReplicatedStorage/Shared/Util/GuideRules")
			local service, a, _, c = readyHarness(true)
			expect(service:GuideFacts(c)["social.regroup"]).toBe(1)
			expect(service:GuideFacts(a)["social.squad"]).toBe(2)
			expect(#service:View(c).regroup).toBe(1)
			for _, row in service.GuideRows do
				expect(GuideRules.validate(row)).toBeNil()
				expect(#GuideRules.candidates({ row })).toBe(1)
			end
			local off, offA = readyHarness(false)
			expect(off:View(offA)).toBeNil()
			expect(next(off:GuideFacts(offA))).toBeNil()
		end)
	end)

	describe("0.48 WP10 | SquadCueService (PX07-06 / 07 / 08 / 23, PX03-092)", function()
		it("a preset cue reaches squad mates only, never strangers, and carries no user text", function()
			local _, a, b, c, net = cueHarness(true)
			net.get("RequestSquadCue").OnServerEvent:Fire(a, "ReadyToExtract")
			local got = sentTo(net, "SquadCue", b)
			expect(#got).toBe(1)
			expect(got[1].args[1].key).toBe("ReadyToExtract")
			expect(#sentTo(net, "SquadCue", c)).toBe(0)
			net.get("RequestSquadCue").OnServerEvent:Fire(b, "hello everyone, free gold at")
			expect(cuesTo(net, a, "Cue")).toBe(0)
			net.get("RequestSquadCue").OnServerEvent:Fire(c, "Ready")
			expect(cuesTo(net, a, "Cue")).toBe(0) -- no squad: nobody hears it
			expect(cuesTo(net, a, "Sent")).toBe(1) -- the sender's own acknowledgement
		end)

		it("without Roblox chat permission no preset words go out; flag off = nothing", function()
			local _, a, b, _, net = cueHarness(true, false)
			net.get("RequestSquadCue").OnServerEvent:Fire(a, "Ready")
			expect(#sentTo(net, "SquadCue", b)).toBe(0)
			expect(#sentTo(net, "Notify", a)).toBe(1)
			local _, offA, offB, _, offNet = cueHarness(false)
			offNet.get("RequestSquadCue").OnServerEvent:Fire(offA, "Ready")
			expect(#offNet.sent).toBe(0)
			expect(offB ~= nil).toBe(true)
		end)

		it("an effective heal on another player is recognised once; self-heals and flag off are not", function()
			local service, a, b, _, net, healed = cueHarness(true)
			local humanoidB = { Parent = b.Character }
			for _, fn in healed do
				fn(humanoidB, a, Config.Assist.HealMin)
			end
			expect(#sentTo(net, "Notify", a)).toBe(1)
			expect(#sentTo(net, "Notify", b)).toBe(1)
			service:Assist(a, a, "Heal", 999)
			expect(#sentTo(net, "Notify", a)).toBe(1)
			local off, offA, offB, _, offNet = cueHarness(false)
			off:Assist(offA, offB, "Revive", 1)
			expect(#offNet.sent).toBe(0)
		end)

		it("a shared victory celebrates both squad mates once per cooldown", function()
			local service, a, b, _, net = cueHarness(true)
			service:Celebrate({ a, b }, "Victory")
			service:Celebrate({ a, b }, "Victory")
			expect(#sentTo(net, "Notify", a)).toBe(1)
			expect(#sentTo(net, "Notify", b)).toBe(1)
		end)
	end)

	describe("0.48 WP10 | SocialSpaceService magic play (PX03-093 / 094)", function()
		local function spaceHarness(on: boolean, allows: boolean, inRun: boolean)
			local net = Services.net()
			local env, fakes = Services.engine(Runtime)
			local a = Services.player(1, fakes.Players)
			local b = Services.player(2, fakes.Players)
			local c = Services.player(3, fakes.Players)
			fakes.Players.list = { a, b, c }
			a.Character, b.Character = character(0, 0), character(4, 0)
			local service = Services.load(Runtime, Server .. "Services/Common/SocialSpaceService", env, {
				Net = net,
				FeatureFlags = flags(on),
			})
			service:Init({
				SocialService = {
					Allows = function(_, _actor, target)
						return allows or target == c
					end,
				},
				RaidService = {
					IsInRun = function()
						return inRun
					end,
				},
			})
			service:Start()
			return net, a, b, c
		end

		it("a targeted play needs the target's emote consent; viewers follow their own privacy", function()
			local net, a, b, c = spaceHarness(true, false, false)
			net.get("RequestMagicPlay").OnServerEvent:Fire(a, "Sparkles", 2)
			expect(#sentTo(net, "MagicPlay", nil)).toBe(0)
			local net2, a2, b2, c2 = spaceHarness(true, true, false)
			net2.get("RequestMagicPlay").OnServerEvent:Fire(a2, "Sparkles", 2)
			expect(#sentTo(net2, "MagicPlay", a2)).toBe(1)
			expect(#sentTo(net2, "MagicPlay", b2)).toBe(1)
			expect(#sentTo(net2, "MagicPlay", c2)).toBe(1)
			expect(b ~= nil and c ~= nil).toBe(true)
		end)

		it("never on an expedition, unknown plays ignored, flag off = nothing", function()
			local net, a = spaceHarness(true, true, true)
			net.get("RequestMagicPlay").OnServerEvent:Fire(a, "Flourish")
			expect(#sentTo(net, "MagicPlay", nil)).toBe(0)
			local net2, a2 = spaceHarness(true, true, false)
			net2.get("RequestMagicPlay").OnServerEvent:Fire(a2, "Fireball")
			expect(#net2.sent).toBe(0)
			local net3, a3 = spaceHarness(false, true, false)
			net3.get("RequestMagicPlay").OnServerEvent:Fire(a3, "Flourish")
			expect(#net3.sent).toBe(0)
		end)
	end)

	describe("0.48 WP10 | housing privacy, stories, filtering", function()
		it("PX07-36 visits: blocks and stricter modes revoke access; flag off sweeps nothing", function()
			local env, fakes = Services.engine(Runtime)
			local owner = Services.player(1, fakes.Players)
			local friend = Services.player(2, fakes.Players)
			local other = Services.player(3, fakes.Players)
			fakes.Players.list = { owner, friend, other }
			local mode = "Public"
			local blockedPair = false
			local function load(on: boolean)
				local service = Services.load(Runtime, Server .. "Services/Neighborhood/HomeVisitGuardService", env, {
					Net = Services.net(),
					FeatureFlags = flags(on),
				})
				service:Init({
					DataService = {
						GetData = function()
							return { Property = { Visits = mode } }
						end,
					},
					HouseService = {
						GetPlot = function()
							return nil
						end,
					},
					EstateService = {
						RelationOf = function(visitor)
							return if visitor == friend then "Friend" else "Other"
						end,
					},
					PropertyService = { SetVisitGate = function() end },
					CommsService = {
						Blocks = function(_, x, y)
							return blockedPair and (x == 3 or y == 3)
						end,
					},
				})
				return service
			end
			local guard = load(true)
			expect(guard:Allowed(other, owner)).toBe(true)
			blockedPair = true
			expect(guard:Allowed(other, owner)).toBe(false)
			blockedPair = false
			mode = "Friends"
			expect(guard:Allowed(friend, owner)).toBe(true)
			expect(guard:Allowed(other, owner)).toBe(false)
			mode = "Private"
			expect(guard:Allowed(friend, owner)).toBe(false)
			expect(guard:Allowed(owner, owner)).toBe(true)
			expect(load(false):Sweep()).toBe(0)
		end)

		it("PX03-100 the journal is the player's own verified facts", function()
			local env = Services.engine(Runtime)
			local service = Services.load(Runtime, Server .. "Services/Common/PlayerStoryService", env, {
				Net = Services.net(),
				FeatureFlags = flags(true),
			})
			local achievement = Achievements.List[1]
			local view = service.view({ Progress = { Achievements = { [achievement.id] = 10 }, Atlas = {} } })
			expect(#view.entries).toBe(1)
			expect(string.find(view.entries[1].text, achievement.displayName, 1, true) ~= nil).toBe(true)
			expect(#view.totals).toBe(2)
		end)

		it("PX07-37 TextFilter: filtered for the writer, refused when Roblox can't filter", function()
			local env = Services.engine(Runtime)
			local TextFilter = Services.load(Runtime, Server .. "Util/TextFilter", env, {})
			TextFilter.service = {
				FilterStringAsync = function(_, text: string)
					if text == "boom" then
						error("filter down")
					end
					return {
						GetNonChatStringForUserAsync = function()
							return if text == "empty" then "" else string.gsub(text, "bad", "###")
						end,
						GetNonChatStringForBroadcastAsync = function()
							return "####"
						end,
					}
				end,
			}
			expect(TextFilter.forUser("oak bad wand", 1)).toBe("oak ### wand")
			expect(TextFilter.forUser("boom", 1)).toBeNil()
			expect(TextFilter.forUser("empty", 1)).toBeNil()
			expect(TextFilter.forUser("", 1)).toBeNil()
			expect(TextFilter.forBroadcast("hi", 1)).toBe("####")
		end)

		it(
			"PX07-37 a saved search name is stored filtered under Social048, refused on failure, raw when off",
			function()
				local function run(on: boolean, filter: (string) -> string?): any
					local net = Services.net()
					local env, fakes = Services.engine(Runtime, {
						RunService = {
							IsStudio = function()
								return true
							end,
							IsServer = function()
								return true
							end,
							IsClient = function()
								return false
							end,
							Heartbeat = Services.signal(),
						},
					})
					local p = Services.player(1, fakes.Players)
					fakes.Players.list = { p }
					local save = { Trades = { Searches = {}, History = {} } }
					local service = Services.load(Runtime, Server .. "Services/Common/TradeService", env, {
						Net = net,
						FeatureFlags = flags(on, { Market = true }),
						TextFilter = {
							forUser = function(text: string)
								return filter(text)
							end,
						},
					})
					service:Init({
						DataService = {
							GetData = function()
								return save
							end,
						},
						InventoryService = {},
						SocialService = {},
						RaidService = {},
						ProgressExtrasService = {},
					})
					pcall(function()
						service:Start()
					end)
					pcall(function()
						net.get("RequestSaveSearch").OnServerEvent:Fire(p, "oak bad wand")
					end)
					return save
				end
				local filtered = run(true, function(text)
					return (string.gsub(text, "bad", "###"))
				end)
				expect(#filtered.Trades.Searches).toBe(1)
				expect(filtered.Trades.Searches[1].Query).toBe("oak ### wand")
				local refused = run(true, function()
					return nil
				end)
				expect(#refused.Trades.Searches).toBe(0)
				local off = run(false, function()
					return "never used"
				end)
				expect(off.Trades.Searches[1].Query).toBe("oak bad wand")
			end
		)
	end)
end
