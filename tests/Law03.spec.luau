--!strict
-- Update 0.3 WP5: the central crime matrix, wanted levels and witnesses,
-- Arcane Watch rules (A12/A15/A16), arrest confiscation, bounty anti-farm and
-- the one-terminal-outcome rule. "Regression | ..." = intended 0.3 behavior.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local CrimePolicy = Runtime.require("ServerScriptService/Server/Util/CrimePolicy")
	local LawRules = Runtime.require("ServerScriptService/Server/Util/LawRules")

	local function verdict(action: string, context: any): any
		return CrimePolicy.classify(action, context)
	end

	describe("Regression | action matrix (who may attack whom)", function()
		local states = { "Ghost", "Red", "Police" }
		-- expected[attacker][victim] = allowed (0.25 rules, unchanged)
		local expected = {
			Ghost = { Ghost = false, Red = false, Police = false },
			Red = { Ghost = false, Red = true, Police = true },
			Police = { Ghost = false, Red = true, Police = false },
		}
		it("every attacker/victim state pair", function()
			for _, a in states do
				for _, v in states do
					local result = verdict("AttackPlayer", { actorState = a, targetState = v })
					expect(result.allowed).toBe(expected[a][v])
					expect(result.crime).toBe(false) -- only already-Red players or officers fight
				end
			end
		end)
		it("no friendly fire inside a squad, even between Red players", function()
			expect(verdict("AttackPlayer", { actorState = "Red", targetState = "Red", sameSquad = true }).allowed).toBe(
				false
			)
		end)
		it("a corrupt officer loses authority (A16)", function()
			local ctx = { actorState = "Police", targetState = "Red", actorCorrupt = true }
			expect(verdict("AttackPlayer", ctx).allowed).toBe(false)
			expect(
				verdict(
					"Arrest",
					{ actorState = "Police", targetState = "Red", targetDowned = true, actorCorrupt = true }
				).allowed
			).toBe(false)
		end)
	end)

	describe("Regression | individual crime responsibility and assisting", function()
		it("healing or reviving an active criminal makes a Ghost a criminal too", function()
			expect(verdict("HealPlayer", { actorState = "Ghost", targetState = "Red" }).crime).toBe(true)
			expect(verdict("RevivePlayer", { actorState = "Ghost", targetState = "Red", targetDowned = true }).crime).toBe(
				true
			)
			expect(verdict("HealPlayer", { actorState = "Ghost", targetState = "Ghost" }).crime).toBe(false)
			expect(verdict("HealPlayer", { actorState = "Red", targetState = "Red" }).crime).toBe(false)
		end)
		it("the Watch never aids criminals and never loots", function()
			expect(verdict("HealPlayer", { actorState = "Police", targetState = "Red" }).allowed).toBe(false)
			expect(verdict("SearchContainer", { actorState = "Police" }).allowed).toBe(false)
			expect(verdict("PickUpItem", { actorState = "Police" }).allowed).toBe(false)
		end)
		it("public loot is legal, restricted loot is a crime", function()
			expect(verdict("SearchContainer", { actorState = "Ghost", restricted = false }).crime).toBe(false)
			expect(verdict("PickUpItem", { actorState = "Ghost", restricted = true }).crime).toBe(true)
		end)
		it("arrest: officer only, Red only, downed only; surrender isn't an instant escape", function()
			expect(verdict("Arrest", { actorState = "Police", targetState = "Red", targetDowned = true }).allowed).toBe(
				true
			)
			expect(verdict("Arrest", { actorState = "Police", targetState = "Red", targetDowned = false }).allowed).toBe(
				false
			)
			expect(verdict("Arrest", { actorState = "Police", targetState = "Ghost", targetDowned = true }).allowed).toBe(
				false
			)
			expect(verdict("Arrest", { actorState = "Red", targetState = "Red", targetDowned = true }).allowed).toBe(
				false
			)
			expect(verdict("Surrender", { actorState = "Red", secondsSinceDamage = 1 }).allowed).toBe(false)
			expect(verdict("Surrender", { actorState = "Red", secondsSinceDamage = 10 }).allowed).toBe(true)
			expect(verdict("Bribe", {}).allowed).toBe(false) -- tuning not approved yet
		end)
	end)

	describe("Regression | wanted levels and witnesses", function()
		it("heat builds levels 0..5; witnessed crimes count double and reveal only a district", function()
			local wanted = LawRules.newWanted()
			LawRules.addCrime(wanted, "BreakIn", 100, nil)
			expect(LawRules.level(wanted)).toBe(1)
			expect(wanted.district).toBeNil()
			LawRules.addCrime(wanted, "Kill", 110, "NorthEast")
			expect(wanted.heat).toBe(7)
			expect(LawRules.level(wanted)).toBe(3)
			expect(wanted.district).toBe("NorthEast")
			for _ = 1, 10 do
				LawRules.addCrime(wanted, "Kill", 120, "NorthEast")
			end
			expect(LawRules.level(wanted)).toBe(5)
		end)
		it("witnesses need range and line of sight; heat decays", function()
			expect(LawRules.canWitness(50, true)).toBe(true)
			expect(LawRules.canWitness(50, false)).toBe(false)
			expect(LawRules.canWitness(500, true)).toBe(false)
			local wanted = LawRules.newWanted()
			LawRules.addCrime(wanted, "AttackPlayer", 0, nil)
			LawRules.decay(wanted, 5)
			expect(wanted.heat).toBe(0)
		end)
	end)

	describe("Regression | Arcane Watch, arrest and bounties", function()
		it("qualification needs level 20 and training (A15); at most 4 incl. reservations (A12)", function()
			expect(LawRules.canQualify(19, true)).toBe(false)
			expect(LawRules.canQualify(20, false)).toBe(false)
			expect(LawRules.canQualify(20, true)).toBe(true)
			expect(LawRules.canJoinWatch(3, 0)).toBe(true)
			expect(LawRules.canJoinWatch(3, 1)).toBe(false)
		end)
		it("arrest keeps what was brought, confiscates what was looted", function()
			local kept, taken = LawRules.confiscate(
				{ { uid = "brought" }, { uid = "looted" }, { uid = "pouch-new" } },
				{ brought = true }
			)
			expect(#kept).toBe(1)
			expect(kept[1].uid).toBe("brought")
			expect(#taken).toBe(2)
		end)
		it("bounty only once per officer/target pair per day; nothing for a non-wanted target", function()
			local history = {}
			expect(LawRules.bounty(1, 2, 3, 1000, history)).toBe(150)
			expect(LawRules.bounty(1, 2, 3, 2000, history)).toBe(0) -- repeat pair: no farming
			expect(LawRules.bounty(1, 3, 0, 2000, history)).toBe(0)
			expect(LawRules.bounty(1, 2, 3, 1000 + 24 * 3600, history)).toBe(150)
		end)
	end)

	describe("Regression | exactly one terminal outcome, whatever races", function()
		local function outcome(events: { any }): string?
			return LawRules.terminalOutcome(events)
		end
		it("bleedout vs revive vs arrest vs extract", function()
			expect(
				outcome({ { kind = "Downed", at = 1 }, { kind = "Bleedout", at = 5 }, { kind = "Arrested", at = 6 } })
			).toBe("Died")
			expect(
				outcome({ { kind = "Downed", at = 1 }, { kind = "Arrested", at = 3 }, { kind = "Bleedout", at = 5 } })
			).toBe("Arrested")
			expect(
				outcome({ { kind = "Downed", at = 1 }, { kind = "Revived", at = 2 }, { kind = "Extracted", at = 9 } })
			).toBe("Extracted")
			expect(outcome({ { kind = "Downed", at = 1 }, { kind = "Extracted", at = 2 } })).toBeNil() -- can't extract while downed
			expect(
				outcome({ { kind = "Downed", at = 1 }, { kind = "Revived", at = 2 }, { kind = "Arrested", at = 3 } })
			).toBeNil()
		end)
		it("Phoenix prevents one lethal hit; simultaneous events keep their order", function()
			expect(outcome({ { kind = "Phoenix", at = 0 }, { kind = "Died", at = 4 }, { kind = "Extracted", at = 8 } })).toBe(
				"Extracted"
			)
			expect(outcome({ { kind = "Phoenix", at = 0 }, { kind = "Died", at = 4 }, { kind = "Died", at = 5 } })).toBe(
				"Died"
			)
			expect(outcome({ { kind = "Extracted", at = 3 }, { kind = "Died", at = 3 } })).toBe("Extracted")
		end)
	end)
end
