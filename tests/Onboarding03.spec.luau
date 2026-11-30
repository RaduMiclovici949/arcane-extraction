--!strict
-- Update 0.3 WP8: localized strings, onboarding goals, OnboardingService
-- settlement step, save v13 migration. "Regression | ..." = intended 0.3.

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Text = Runtime.require("ReplicatedStorage/Shared/Util/Text")
	local Strings = Runtime.require("ReplicatedStorage/Shared/Config/Strings")
	local Onboarding = Runtime.require("ReplicatedStorage/Shared/Util/Onboarding")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
	local FeatureFlags = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")

	describe("Regression | centralized, localization-ready text", function()
		it("formats placeholders; a missing key or value is visible, never a crash", function()
			expect(Text.format("Contracts.Complete", { gold = 50 })).toBe("Contract complete: +50 gold.")
			expect(Text.get("No.Such.Key")).toBe("No.Such.Key")
			expect(Text.format("Contracts.Complete", {})).toBe("Contract complete: +{gold} gold.")
		end)
		it("every onboarding step has its text", function()
			for _, step in Onboarding.Steps do
				expect(Strings.en[`Onboarding.{step}`] ~= nil).toBe(true)
			end
			expect(Strings.en["Onboarding.Done"] ~= nil and Strings.en["Onboarding.Skipped"] ~= nil).toBe(true)
		end)
	end)

	describe("Regression | onboarding goals", function()
		it("goals advance by real facts in any order; done is done", function()
			local state = Onboarding.newState()
			expect(Onboarding.next(state, true)).toBe("Identity")
			expect(Onboarding.complete(state, "JoinMap")).toBe(true) -- out of order is fine
			expect(Onboarding.complete(state, "JoinMap")).toBe(false)
			expect(Onboarding.complete(state, "Nope")).toBe(false)
			for _, step in Onboarding.Steps do
				Onboarding.complete(state, step)
			end
			expect(Onboarding.next(state, true)).toBe("Done")
		end)
		it("identity steps are skipped while Identities is off; skipping is final", function()
			local state = Onboarding.newState()
			expect(Onboarding.next(state, false)).toBe("ClaimKit")
			Onboarding.skip(state)
			expect(Onboarding.next(state, false)).toBe("Skipped")
			Onboarding.complete(state, "ClaimKit")
			expect(Onboarding.next(state, true)).toBe("Skipped")
		end)
		it("the v13 migration doesn't put veterans back into the tutorial", function()
			local veteran = Saves.ByVersion[12]()
			veteran.Stats.Raids = 3
			SaveMigrations.run(veteran)
			expect(veteran.Onboarding.Skipped).toBe(true)
			local newcomer = Saves.ByVersion[12]()
			newcomer.Stats.Raids = 0
			SaveMigrations.run(newcomer)
			expect(newcomer.Onboarding.Skipped).toBe(false)
		end)
	end)

	describe("Regression | OnboardingService settlement step", function()
		it("an extraction with items completes FirstLoot and Extract and updates NextGoal; grants nothing", function()
			FeatureFlags._set("Onboarding", true)
			local data = Saves.ByVersion[13]()
			data.Onboarding = { Done = {}, Skipped = false }
			local gold = data.Gold
			local env = Services.engine(Runtime)
			local player = Services.player(12, nil)
			local service =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/OnboardingService", env, {
					FeatureFlags = FeatureFlags,
					Net = {
						get = function()
							return { FireClient = function() end, OnServerEvent = Services.signal() }
						end,
					},
				})
			service:Init({
				DataService = {
					GetData = function()
						return data
					end,
				},
			})
			service:Settle(player, data, { outcome = "Extracted", items = { { uid = "x" } } })
			expect(data.Onboarding.Done.FirstLoot).toBe(true)
			expect(data.Onboarding.Done.Extract).toBe(true)
			expect(player:GetAttribute("NextGoal")).toBe("ClaimKit") -- Identities off: identity steps skipped
			expect(data.Gold).toBe(gold)
			service:Settle(player, data, { outcome = "Died", items = { { uid = "y" } } })
			expect(data.Onboarding.Done.FirstLoot).toBe(true)
			FeatureFlags._set("Onboarding", nil)
		end)
	end)
end
