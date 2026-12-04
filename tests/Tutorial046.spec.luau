--!strict
-- 0.46 WP16 staged tutorial (RB.3, MON.10, IP.6): Config/Tutorial data,
-- the pure step machine (Shared/Util/TutorialSteps), TutorialService with
-- mocked owners, and the crime / store gates during the tutorial.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Shared = "ReplicatedStorage/Shared/"
	local Tutorial = Runtime.require(Shared .. "Config/Tutorial")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local TutorialSteps = Runtime.require(Shared .. "Util/TutorialSteps")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local SaveGuard = Runtime.require("ServerScriptService/Server/Util/SaveGuard")
	local Services = require("./lib/Services")

	local function finishThrough(state: any, lastId: string, at: number)
		for _, step in Tutorial.Steps do
			state.Steps[step.id] = at
			if step.id == lastId then
				return
			end
		end
	end

	describe("0.46 WP16 | tutorial data (RB.3, MON.10)", function()
		it("teaches every RB.3 lesson, in stages, ending with the first expedition", function()
			local ids = {}
			for index, step in Tutorial.Steps do
				expect(ids[step.id]).toBeNil() -- unique
				ids[step.id] = index
			end
			for _, lesson in
				{
					"Move",
					"Cast",
					"Sprint",
					"Crouch",
					"Dodge",
					"Mana",
					"Attack",
					"Heal",
					"Armor",
					"Broom",
					"Loot",
					"Crime",
				}
			do
				expect(ids[lesson] ~= nil).toBe(true)
			end
			expect(ids.Expedition < ids.Heal).toBe(true) -- hub lessons first, then the map
			expect(ids.Loot < ids.Crime and ids.Crime < ids.Extract).toBe(true)
			expect(Tutorial.Steps[#Tutorial.Steps].id).toBe("Extract")
		end)
		it("MON.10: the configured estimates total 3-5 minutes (180-300 s)", function()
			local total = TutorialSteps.totalEstimate()
			expect(total).toBeAtLeast(180)
			expect(total).toBeAtMost(300)
			expect(Tutorial.TargetMin).toBe(180)
			expect(Tutorial.TargetMax).toBe(300)
			-- the hub part (everything before the map) leaves the first expedition well under 10 min
			local hub = 0
			for _, step in Tutorial.Steps do
				hub += step.estimate
				if step.id == "Expedition" then
					break
				end
			end
			expect(hub).toBeAtMost(Tutorial.FirstExpeditionMax)
		end)
		it("every step has a title and a PC and touch line (Config/Strings)", function()
			for _, step in Tutorial.Steps do
				for _, part in { "Title", "Pc", "Touch" } do
					expect(Strings.en[`Tutorial.{step.id}.{part}`] ~= nil).toBe(true)
				end
			end
			for _, key in
				{
					"Progress",
					"Next",
					"Skip",
					"SkipConfirm",
					"Done",
					"CrimeLocked",
					"NoShop",
					"Crime.Legal",
					"Crime.Red",
				}
			do
				expect(Strings.en[`Tutorial.{key}`] ~= nil).toBe(true)
			end
			for _, choice in Tutorial.ById.Crime.choices do
				expect(Strings.en[`Tutorial.Crime.Chose{choice}`] ~= nil).toBe(true)
			end
		end)
		it("server signals are observed by TutorialService; stations / touch buttons exist; never the shop", function()
			local service = fs.readFile("src/server/Services/Common/TutorialService.luau")
			local tavern = fs.readFile("src/server/Services/Tavern/TavernBuilderService.luau")
			local client = ""
			for _, folder in { "src/client/Controllers/Common", "src/client/Controllers/Map" } do
				for _, name in fs.readDir(folder) do
					client ..= fs.readFile(`{folder}/{name}`)
				end
			end
			for _, step in Tutorial.Steps do
				expect(step.estimate > 0).toBe(true)
				if step.signal ~= "client" and step.signal ~= "decision" then
					expect(string.find(service, `"{step.signal}"`, 1, true) ~= nil).toBe(true)
				end
				if step.station then
					expect(step.station ~= "Shop").toBe(true) -- MON.10: no shop during onboarding
					expect(string.find(tavern, `"{step.station}"`, 1, true) ~= nil).toBe(true)
				end
				if step.touch then
					expect(string.find(client, `TouchActions.bind("{step.touch}"`, 1, true) ~= nil).toBe(true)
				end
				if step.signal == "decision" then
					expect(#(step.choices or {})).toBe(2)
				end
			end
		end)
	end)

	describe("0.46 WP16 | tutorial step machine (TutorialSteps)", function()
		it("walks the hub steps in order; the map steps wait for the map", function()
			local state = TutorialSteps.newState(1000)
			expect(TutorialSteps.view(state, "Hub")).toBe("Move")
			expect(TutorialSteps.view(state, "Map")).toBe("Move") -- Any steps work everywhere
			finishThrough(state, "Expedition", 1100)
			expect(TutorialSteps.view(state, "Map")).toBe("Heal")
			-- back in the hub with map steps left: set out again from the map board
			expect(TutorialSteps.view(state, "Hub")).toBe("Expedition")
			expect(TutorialSteps.active(state, false)).toBe(true)
		end)
		it("early signals complete their step out of order; Armor only when it is shown", function()
			local state = TutorialSteps.newState(0)
			expect(TutorialSteps.signal(state, "Sprint", "Hub", 5)).toBe("Sprint")
			expect(TutorialSteps.signal(state, "Sprint", "Hub", 6)).toBeNil() -- once
			expect(TutorialSteps.view(state, "Hub")).toBe("Move")
			expect(TutorialSteps.signal(state, "Armor", "Hub", 7)).toBeNil() -- not shown yet (load-time equip)
			finishThrough(state, "Attack", 10)
			expect(TutorialSteps.view(state, "Hub")).toBe("Armor")
			expect(TutorialSteps.signal(state, "Armor", "Hub", 11)).toBe("Armor")
			expect(TutorialSteps.signal(state, "Nope", "Hub", 12)).toBeNil()
		end)
		it("'Got it' only for the shown step, and only after ackAfter (client steps at once)", function()
			local state = TutorialSteps.newState(0)
			expect(TutorialSteps.acknowledge(state, "Cast", "Hub", 999, 1)).toBe(false) -- not shown
			expect(TutorialSteps.acknowledge(state, "Move", "Hub", 0, 1)).toBe(true) -- client step
			expect(TutorialSteps.view(state, "Hub")).toBe("Cast")
			expect(TutorialSteps.acknowledge(state, "Cast", "Hub", 10, 2)).toBe(false) -- ackAfter 45
			expect(TutorialSteps.acknowledge(state, "Cast", "Hub", 45, 3)).toBe(true)
			finishThrough(state, "Armor", 4)
			expect(TutorialSteps.view(state, "Hub")).toBe("Expedition")
			expect(TutorialSteps.acknowledge(state, "Expedition", "Hub", 9999, 5)).toBe(false) -- must really set out
			expect(TutorialSteps.acknowledge(state, "Bogus", "Hub", 9999, 5)).toBe(false)
		end)
		it("the crime decision is explicit, final, and locks crimes until made", function()
			local state = TutorialSteps.newState(0)
			expect(TutorialSteps.crimeLocked(state, false)).toBe(true)
			expect(TutorialSteps.crimeLocked(state, true)).toBe(false) -- skipped: normal consent rules
			expect(TutorialSteps.view(state, "Map", "Crime")).toBe("Crime") -- a blocked crime brings it up
			expect(TutorialSteps.decide(state, "Maybe", 5)).toBe(false)
			expect(TutorialSteps.acknowledge(state, "Crime", "Map", 9999, 5)).toBe(false) -- no "Got it"
			expect(TutorialSteps.decide(state, "Legal", 5)).toBe(true)
			expect(state.Crime).toBe("Legal")
			expect(TutorialSteps.decide(state, "Red", 6)).toBe(false)
			expect(TutorialSteps.crimeLocked(state, false)).toBe(false)
			expect(TutorialSteps.view(state, "Map", "Crime")).toBe("Move") -- focus ignored once decided
		end)
		it("MON.10 measurement: first expedition, duration and a timeline", function()
			local state = TutorialSteps.newState(1000)
			expect(TutorialSteps.firstExpeditionSeconds(state)).toBeNil()
			expect(TutorialSteps.noteRun(state, 1240)).toBe(true)
			expect(TutorialSteps.noteRun(state, 1500)).toBe(false) -- the first one only
			expect(TutorialSteps.firstExpeditionSeconds(state)).toBe(240)
			expect(TutorialSteps.duration(state)).toBeNil()
			finishThrough(state, "Loot", 1200)
			state.Steps.Crime = nil
			TutorialSteps.decide(state, "Legal", 1250)
			expect(TutorialSteps.finished(state)).toBe(false)
			expect(TutorialSteps.signal(state, "Extract", "Map", 1290)).toBe("Extract")
			expect(TutorialSteps.finished(state)).toBe(true)
			expect(TutorialSteps.duration(state)).toBe(290)
			expect(TutorialSteps.active(state, false)).toBe(false)
			local timeline = TutorialSteps.timeline(state)
			expect(#timeline).toBe(#Tutorial.Steps)
			expect(timeline[#timeline].id).toBe("Extract")
			expect(timeline[#timeline].at).toBe(290)
			local done, total = TutorialSteps.progress(state)
			expect(done).toBe(total)
		end)
		it("skipping is final and ends the crime lock", function()
			local state = TutorialSteps.newState(0)
			TutorialSteps.skip(state, 30)
			TutorialSteps.skip(state, 40)
			expect(state.SkippedAt).toBe(30)
			expect(TutorialSteps.active(state, false)).toBe(false)
			expect(TutorialSteps.crimeLocked(state, false)).toBe(false)
		end)
		it("SaveGuard accepts the optional record and rejects a malformed one", function()
			local good, bad
			for _, rule in SaveGuard.RECORDS do
				if rule.path == "Onboarding.Tutorial" then
					good = rule
				elseif rule.path == "Onboarding.Tutorial.Steps" then
					bad = rule
				end
			end
			local state = TutorialSteps.newState(5)
			TutorialSteps.noteRun(state, 9)
			state.Steps.Move = 6
			expect(good.check(state)).toBeNil()
			expect(bad.check(state.Steps)).toBeNil()
			expect(good.check({ Steps = {} }) ~= nil).toBe(true) -- StartedAt missing
			expect(bad.check({ Move = "soon" }) ~= nil).toBe(true)
			expect(bad.check({ Move = 0 / 0 }) ~= nil).toBe(true)
		end)
	end)

	-- TutorialService with mocked owners; every hook goes through the real
	-- registration (OnCastAccepted, OnDamaged, OnRunStarted ...).
	local function harness(kind: string?)
		FeatureFlags._set("Onboarding", true)
		local env, fakes = Services.engine(Runtime)
		local net = Services.net()
		local now = 10000
		local place = { kind = kind or "Tavern" }
		local player = Services.player(7, fakes.Players)
		player.Character = { Name = "char" }
		table.insert(fakes.Players.list, player)
		local data: any = {
			Gold = 50,
			Stats = { Raids = 0 },
			Onboarding = { Done = {}, Skipped = false },
			Entitlements = { Owned = {}, Balances = {}, Subscriptions = {}, Pending = {}, History = {} },
		}
		local hooks: { [string]: any } = {}
		local function hook(name: string)
			return function(_, callback)
				hooks[name] = callback
			end
		end
		local skipped = 0
		local registry: any = {
			DataService = {
				GetData = function()
					return data
				end,
				OnLoaded = hook("Loaded"),
			},
			OnboardingService = {
				Skip = function()
					skipped += 1
					data.Onboarding.Skipped = true
					return true
				end,
				OnSkipped = hook("Skipped"),
			},
			SpellService = { OnCastAccepted = hook("Cast") },
			CombatService = { OnDamaged = hook("Damaged"), OnHealed = hook("Healed") },
			InventoryService = {
				OnEquippedChanged = hook("Equipped"),
				GetEquipped = function()
					return { Armor = { uid = "robe", id = "Armor_ApprenticeRobe" } }
				end,
			},
			RaidService = {
				OnRunStarted = hook("RunStarted"),
				OnRunEnded = hook("RunEnded"),
				IsRed = function()
					return false
				end,
			},
			LootService = { OnFound = hook("Found") },
		}
		local service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/TutorialService", env, {
			Net = net,
			FeatureFlags = FeatureFlags,
			PlaceInfo = {
				kind = function()
					return place.kind
				end,
			},
			Clock = {
				now = function()
					return now
				end,
			},
		})
		service:Init(registry)
		service:Start()
		local h: any = {
			service = service,
			net = net,
			data = data,
			player = player,
			hooks = hooks,
			place = place,
			registry = registry,
		}
		function h.advance(seconds: number)
			now += seconds
		end
		function h.request(...)
			net.get("RequestTutorial").OnServerEvent:Fire(player, ...)
		end
		function h.skips()
			return skipped
		end
		function h.last(remote: string): any
			for i = #net.sent, 1, -1 do
				if net.sent[i].remote == remote then
					return net.sent[i].args[1]
				end
			end
			return nil
		end
		hooks.Loaded(player, data)
		return h
	end

	describe("0.46 WP16 | TutorialService (owner of Onboarding.Tutorial)", function()
		it("starts for a new player only; veterans and skipped players never see it", function()
			local h = harness()
			expect(h.data.Onboarding.Tutorial ~= nil).toBe(true)
			expect(h.data.Onboarding.Tutorial.StartedAt).toBe(10000)
			expect(h.player:GetAttribute("TutorialStep")).toBe("Move")
			local snap = h.last("TutorialSnapshot")
			expect(snap.step).toBe("Move")
			expect(snap.index).toBe(1)
			-- FA-0.47-16: a step whose feature flag is off (School while
			-- SpellLearning047 is off, as in Release) is passed and not counted
			local shown = 0
			for _, step in Tutorial.Steps do
				if step.flag == nil or FeatureFlags.isEnabled(step.flag) then
					shown += 1
				end
			end
			expect(shown).toBeAtLeast(#Tutorial.Steps - 1)
			expect(snap.total).toBe(shown)
			local veteran = { Stats = { Raids = 3 }, Onboarding = { Done = {}, Skipped = false } }
			expect(h.service:Begin(h.player, veteran)).toBe(false)
			local skipper = { Stats = { Raids = 0 }, Onboarding = { Done = {}, Skipped = true } }
			expect(h.service:Begin(h.player, skipper)).toBe(false)
			-- first load already inside the first run (Studio map test): the expedition counts
			local firstRun = { Stats = { Raids = 1 }, Run = { Id = "r" }, Onboarding = { Done = {}, Skipped = false } }
			expect(h.service:Begin(h.player, firstRun)).toBe(true)
			expect(firstRun.Onboarding.Tutorial.Steps.Expedition ~= nil).toBe(true)
			expect(firstRun.Onboarding.Tutorial.FirstRunAt).toBe(10000)
			expect(h.service:Begin(h.player, firstRun)).toBe(false) -- once
			FeatureFlags._set("Onboarding", nil)
		end)
		it("real server facts complete steps; nothing is granted", function()
			local h = harness()
			local state = h.data.Onboarding.Tutorial
			h.request("Step", "Move") -- the client saw the walk
			expect(state.Steps.Move ~= nil).toBe(true)
			h.hooks.Cast(h.player, "Spell_Fireball")
			expect(state.Steps.Cast ~= nil).toBe(true)
			h.player:SetAttribute("Mana", 40)
			h.player:SetAttribute("MaxMana", 100)
			h.hooks.Cast(h.player, "Spell_Fireball")
			expect(state.Steps.Mana ~= nil).toBe(true)
			-- a hit on a non-player humanoid (training dummy) by this player
			h.hooks.Damaged(
				{ Parent = { Name = "Training Dummy" } },
				{ source = h.player, amount = 10, effective = 10 }
			)
			expect(state.Steps.Attack ~= nil).toBe(true)
			h.hooks.Healed({ Parent = h.player.Character }, nil, 15)
			expect(state.Steps.Heal ~= nil).toBe(true) -- early: learned whenever it happens
			h.hooks.RunStarted(h.player)
			expect(state.Steps.Expedition ~= nil).toBe(true)
			expect(state.FirstRunAt).toBe(10000)
			h.hooks.Found(h.player, { { uid = "x" } }, {})
			expect(state.Steps.Loot ~= nil).toBe(true)
			h.hooks.RunEnded(h.player, { outcome = "Died", items = {} })
			expect(state.Steps.Extract).toBeNil()
			h.hooks.RunEnded(h.player, { outcome = "Extracted", items = {} })
			expect(state.Steps.Extract ~= nil).toBe(true)
			expect(h.data.Gold).toBe(50)
			expect(h.data.Stats.Raids).toBe(0)
			FeatureFlags._set("Onboarding", nil)
		end)
		it("validates RequestTutorial: types, lengths, rate limit, shown step, ackAfter", function()
			local h = harness()
			local state = h.data.Onboarding.Tutorial
			h.request(5, "Move")
			h.request("Step", { "Move" })
			h.request(string.rep("S", 40), "Move")
			h.request("Step", string.rep("M", 40))
			expect(state.Steps.Move).toBeNil()
			h.request("Step", "Move")
			expect(state.Steps.Move ~= nil).toBe(true)
			-- Cast is shown now; "Got it" too early is refused (and the rate limit holds)
			h.request("Step", "Cast")
			expect(state.Steps.Cast).toBeNil()
			local snap = h.last("TutorialSnapshot")
			expect(snap.step).toBe("Cast")
			expect(snap.ackIn).toBe(Tutorial.ById.Cast.ackAfter)
			h.request("Decide", "Red") -- explicit decision works from any step (no crime is committed)
			FeatureFlags._set("Onboarding", nil)
		end)
		it("a crime during the tutorial is refused and brings up the Ghost-or-Red decision", function()
			local h = harness("Map")
			expect(h.service:CrimeLocked(h.player)).toBe(true)
			expect(h.player:GetAttribute("TutorialStep")).toBe("Crime")
			local notices = 0
			for _, sent in h.net.sent do
				if sent.remote == "Notify" then
					notices += 1
				end
			end
			expect(notices).toBe(1)
			expect(h.service:CrimeLocked(h.player)).toBe(true)
			local again = 0
			for _, sent in h.net.sent do
				if sent.remote == "Notify" then
					again += 1
				end
			end
			expect(again).toBe(1) -- throttled
			h.request("Decide", "Legal")
			expect(h.data.Onboarding.Tutorial.Crime).toBe("Legal")
			expect(h.service:CrimeLocked(h.player)).toBe(false)
			expect(h.player:GetAttribute("TutorialStep")).toBe("Move")
			FeatureFlags._set("Onboarding", nil)
		end)
		it("Skip ends the tutorial and onboarding for good; the store is closed until then", function()
			local h = harness()
			expect(h.service:InTutorial(h.player)).toBe(true)
			h.request("Skip")
			expect(h.skips()).toBe(1)
			expect(h.data.Onboarding.Tutorial.SkippedAt).toBe(10000)
			expect(h.service:InTutorial(h.player)).toBe(false)
			expect(h.service:CrimeLocked(h.player)).toBe(false)
			expect(h.player:GetAttribute("TutorialStep")).toBeNil()
			expect(h.last("TutorialSnapshot").skipped).toBe(true)
			FeatureFlags._set("Onboarding", nil)
		end)
		it("inert while the Onboarding flag is off", function()
			local h = harness()
			FeatureFlags._set("Onboarding", nil)
			expect(h.service:InTutorial(h.player)).toBe(false)
			expect(h.service:CrimeLocked(h.player)).toBe(false)
			expect(h.service:Signal(h.player, "Cast")).toBeNil()
		end)
	end)

	describe("0.46 WP16 | crime and store gates during the tutorial (RB.3, MON.10)", function()
		it("CrimeConsentService refuses even a confirmed crime while the decision is open", function()
			local env = Services.engine(Runtime)
			local reds = 0
			local locked = true
			local service = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Map/CrimeConsentService",
				env,
				{ Net = Services.net() }
			)
			service:Init({
				DataService = {
					GetData = function()
						return { Conduct = { Confirmed = { burglary = 1 } } }
					end,
				},
				StateService = {
					IsRed = function()
						return reds > 0
					end,
					IsGhost = function()
						return reds == 0
					end,
					MakeRed = function()
						reds += 1
					end,
				},
				RaidService = {},
				TutorialService = {
					CrimeLocked = function()
						return locked
					end,
				},
			})
			local player = Services.player(3, nil)
			expect(service:Commit(player, "burglary", "test")).toBe(false)
			expect(reds).toBe(0)
			locked = false
			expect(service:Commit(player, "burglary", "test")).toBe(true)
			expect(reds).toBe(1)
		end)
		it("merchant sales and the Veiled Exchange wait for the decision; the store stays closed", function()
			local merchant = fs.readFile("src/server/Services/Map/MerchantService.luau")
			local _, count = string.gsub(merchant, "TutorialService:CrimeLocked%(player%)", "")
			expect(count).toBe(2) -- canSell (every sale path) + BuyVeiledStock
			FeatureFlags._set("Monetization", true)
			local env = Services.engine(Runtime)
			local inTutorial = true
			local data: any = {
				Entitlements = { Owned = {}, Balances = {}, Subscriptions = {}, Pending = {}, History = {} },
			}
			local service = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/PurchaseService",
				env,
				{ FeatureFlags = FeatureFlags }
			)
			service:Init({
				DataService = {
					GetData = function()
						return data
					end,
				},
				TutorialService = {
					InTutorial = function()
						return inTutorial
					end,
				},
			})
			local player = Services.player(4, nil)
			expect(service:Precheck(player, "SigilPack3")).toBe(Strings.en["Tutorial.NoShop"])
			inTutorial = false
			expect(service:Precheck(player, "SigilPack3")).toBeNil()
			FeatureFlags._set("Monetization", nil)
		end)
	end)
end
