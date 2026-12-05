--!strict
-- 0.49 CH01 D49-13: the first crime of a kind asks once ("Break in? Do it
-- (turn Red) / Stay a Ghost"). Before 0.49, "Do it" only recorded the
-- choice and asked the player to hold the 4 s prompt again. Now the
-- confirmation re-runs the warned attempt through its own server handler
-- (range, state and rules re-checked); if that attempt can't run any more,
-- the old "do it again" line is sent.

local fs = require("@lune/fs")
local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect

	local function setup()
		local env = Services.engine(Runtime)
		local net = Services.net()
		local reds = 0
		local data: any = { Conduct = { Confirmed = {} } }
		local tutorial = { locked = false, decided = {} :: { (Player, string) -> () } }
		local service =
			Services.load(Runtime, "ServerScriptService/Server/Services/Map/CrimeConsentService", env, { Net = net })
		service:Init({
			DataService = {
				GetData = function()
					return data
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
			RaidService = {
				IsInRun = function()
					return true
				end,
			},
			TutorialService = {
				CrimeLocked = function()
					return tutorial.locked
				end,
				OnDecided = function(_, callback)
					table.insert(tutorial.decided, callback)
				end,
			},
		})
		service:Start()
		local player = Services.player(7, nil)
		local function consent(category: string)
			net.get("RequestCrimeConsent").OnServerEvent:Fire(player, category)
		end
		local function notices(): number
			local n = 0
			for _, sent in net.sent do
				if sent.remote == "Notify" then
					n += 1
				end
			end
			return n
		end
		local function decide(choice: string)
			tutorial.locked = false
			for _, callback in tutorial.decided do
				callback(player, choice)
			end
		end
		local function warnings(): number
			local n = 0
			for _, sent in net.sent do
				if sent.remote == "CrimeWarning" then
					n += 1
				end
			end
			return n
		end
		return service, player, consent, notices, function()
			return reds
		end, tutorial, decide, warnings
	end

	describe("0.49 D49-13 | crime consent: Do it does it", function()
		it("confirming re-runs the warned attempt once; the crime happens through the normal path", function()
			local service, player, consent, notices, reds = setup()
			local runs = 0
			local function attempt(): boolean
				runs += 1
				return service:Commit(player, "burglary", "broke into a hut", function()
					return attempt()
				end)
			end
			expect(attempt()).toBe(false) -- first time: warning, nothing happens
			expect(reds()).toBe(0)
			consent("burglary")
			expect(runs).toBe(2) -- the confirmation ran the handler again
			expect(reds()).toBe(1) -- ...which committed the crime (Red)
			expect(notices()).toBe(0) -- no "do it again" line
			consent("burglary") -- a repeated confirmation does nothing more
			expect(runs).toBe(2)
		end)

		it("an attempt that can't run any more (moved away) falls back to 'do it again'", function()
			local service, player, consent, notices, reds = setup()
			expect(service:Commit(player, "theft", "took from a chest", function()
				return false -- out of range
			end)).toBe(false)
			consent("theft")
			expect(reds()).toBe(0)
			expect(notices()).toBe(1)
		end)

		it("a confirmation for another kind of crime never runs the pending attempt", function()
			local service, player, consent, _, reds = setup()
			local ran = false
			service:Commit(player, "burglary", "broke into a hut", function()
				ran = true
				return true
			end)
			consent("theft")
			expect(ran).toBe(false)
			expect(reds()).toBe(0)
		end)

		it("a crime held during the tutorial lock: 'I understand Red' brings the consent up at once", function()
			local service, player, consent, notices, reds, tutorial, decide, warnings = setup()
			tutorial.locked = true
			local runs = 0
			local function attempt(): boolean
				runs += 1
				return service:Commit(player, "burglary", "broke into a hut", function()
					return attempt()
				end)
			end
			expect(attempt()).toBe(false) -- locked: the tutorial decision shows
			expect(warnings()).toBe(0)
			decide("Red")
			expect(runs).toBe(2) -- no second hold: the attempt ran again
			expect(warnings()).toBe(1) -- ...and the one-time consent shows
			expect(reds()).toBe(0) -- still nothing happened without "Do it"
			consent("burglary")
			expect(runs).toBe(3)
			expect(reds()).toBe(1)
			expect(notices()).toBe(0)
		end)

		it("'Stay a Ghost' forgets the attempt", function()
			local service, player, consent, _, reds, tutorial, decide, warnings = setup()
			tutorial.locked = true
			local ran = 0
			service:Commit(player, "burglary", "broke into a hut", function()
				ran += 1
				return true
			end)
			decide("Legal")
			expect(ran).toBe(0)
			expect(warnings()).toBe(0)
			consent("burglary") -- a later confirmation has nothing to resume
			expect(ran).toBe(0)
			expect(reds()).toBe(0)
		end)

		it("burglary and private-container theft pass their own server handler as the retry", function()
			local breakIn = fs.readFile("src/server/Services/Map/BreakInService.luau")
			local loot = fs.readFile("src/server/Services/Map/LootService.luau")
			expect(string.find(breakIn, "Prompts.inRange(player, state.prompt)", 1, true) ~= nil).toBe(true)
			expect(string.find(loot, "Prompts.inRange(player, state.prompt)", 1, true) ~= nil).toBe(true)
		end)
	end)
end
