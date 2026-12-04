--!strict
-- 0.47A School Starter choice and public school study (Config/SchoolStudy,
-- Shared/Util/SchoolStudy), save v28.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/Util/"
	local Config = Runtime.require(Shared .. "Config/SchoolStudy")
	local SchoolStudy = Runtime.require(Shared .. "Util/SchoolStudy")
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local Research = Runtime.require(Shared .. "Config/Research")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Player = Runtime.require(Shared .. "Config/Player")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Data = Runtime.require(Shared .. "Config/Data")
	local SaveMigrations = Runtime.require(Server .. "SaveMigrations")
	local SaveGuard = Runtime.require(Server .. "SaveGuard")
	local Saves = require("./fixtures/Saves")

	local function view(overrides: { [string]: any }?): any
		local v: any = { learned = { Fireball = true }, level = 1, proven = 0, active = nil, now = 1000 }
		for key, value in overrides or {} do
			v[key] = value
		end
		return v
	end

	describe("0.47A | School Starter (A02: one-time, equivalent, no extra tome or slot)", function()
		it("lists the 7 schools once each, with a tier 1 damaging starter of that school", function()
			local seen = {}
			expect(#Config.Schools).toBe(7)
			for _, school in Config.Schools do
				expect(seen[school.id]).toBeNil()
				seen[school.id] = true
				local spell = Spells[school.starter]
				expect(spell.element).toBe(school.id)
				expect(spell.tier).toBe(1)
				expect((spell.damage or 0) > 0).toBe(true)
				expect(Items[`Spell_{school.starter}`] ~= nil).toBe(true)
				expect(Strings.en[school.blurb] ~= nil).toBe(true)
			end
		end)
		it("no choice keeps the 0.46 kit; Fire changes nothing", function()
			expect(next(SchoolStudy.kitSwap(nil))).toBeNil()
			expect(next(SchoolStudy.kitSwap(""))).toBeNil()
			expect(next(SchoolStudy.kitSwap("Fire"))).toBeNil()
			expect(next(SchoolStudy.kitSwap("Nonsense"))).toBeNil()
		end)
		it("other schools exchange the kit's Fireball for their starter, one for one", function()
			local storm = SchoolStudy.kitSwap("Storm")
			expect(storm.Spell_Fireball).toBe("Spell_Spark")
			expect(storm.Spell_FrostBolt).toBeNil()
			local count = 0
			for _ in storm do
				count += 1
			end
			expect(count).toBe(1)
		end)
		it("Frost swaps the two legacy starters so no one holds two Frost Bolts", function()
			local frost = SchoolStudy.kitSwap("Frost")
			expect(frost.Spell_Fireball).toBe("Spell_FrostBolt")
			expect(frost.Spell_FrostBolt).toBe("Spell_Fireball")
		end)
		it("the free claims still hold exactly the 0.46 spells (the swap is per player, not config)", function()
			local spells = {}
			for _, claimId in { "StarterKit", "FrostBolt" } do
				for _, grant in Player.FreeClaims[claimId].items do
					if grant.equipKind == "Spell" then
						table.insert(spells, grant.templateId)
					end
				end
			end
			expect(table.concat(spells, ",")).toBe("Spell_Fireball,Spell_FrostBolt")
			expect(Player.MaxSpellSlots).toBe(6)
			expect(Player.BaseSpellSlots).toBe(2)
		end)
	end)

	describe("0.47A | public school study (no property)", function()
		it("teaches exactly the Research spells, at 1.25x gold and 1.5x time of home research", function()
			local research = 0
			for id, spell in Spells do
				local quote = SchoolStudy.quote(id)
				if spell.source == "Research" then
					research += 1
					expect(quote ~= nil).toBe(true)
					local recipe = Research.ById[id]
					expect(quote.gold).toBe(math.floor(recipe.gold * 1.25 + 0.5))
					expect(quote.seconds).toBe(math.floor(recipe.seconds * 1.5 + 0.5))
					expect(quote.gold >= recipe.gold).toBe(true)
				else
					expect(quote).toBeNil()
				end
			end
			expect(#SchoolStudy.catalogue(view())).toBe(research)
		end)
		it("gates by school knowledge, lesson level 10/35/60 and extraction proof", function()
			expect(SchoolStudy.lessonLevel(1)).toBe(1)
			expect(SchoolStudy.lessonLevel(2)).toBe(10)
			expect(SchoolStudy.lessonLevel(3)).toBe(35)
			expect(SchoolStudy.lessonLevel(4)).toBe(60)
			expect(SchoolStudy.proofTier(1)).toBe(0)
			expect(SchoolStudy.proofTier(3)).toBe(3)
			-- Coalbrand: Fire tier 2 Research
			expect(Spells.Coalbrand.tier).toBe(2)
			expect(SchoolStudy.check(view(), "Fireball")).toBe("Unknown") -- Buy spell
			expect(SchoolStudy.check(view({ learned = { Coalbrand = true } }), "Coalbrand")).toBe("Learned")
			expect(SchoolStudy.check(view({ active = { id = "Ignite", endsAt = 2000 } }), "Coalbrand")).toBe("Busy")
			expect(SchoolStudy.check(view({ learned = { Spark = true }, level = 99, proven = 4 }), "Coalbrand")).toBe(
				"School"
			)
			expect(SchoolStudy.check(view({ level = 9, proven = 4 }), "Coalbrand")).toBe("Level")
			expect(SchoolStudy.check(view({ level = 10, proven = 1 }), "Coalbrand")).toBe("Proof")
			expect(SchoolStudy.check(view({ level = 10, proven = 2 }), "Coalbrand")).toBeNil()
		end)
		it(
			"Regression | FA-0.47-10 (OB-F-42): the public Archive teaches tiers 1-2 only; tier 3-4 is home research",
			function()
				expect(Config.PublicMaxTier).toBe(2)
				local checked = { [3] = 0, [4] = 0 }
				for _, entry in SchoolStudy.catalogue(view({ level = 99, proven = 4 })) do
					if entry.tier >= 3 then
						expect(`{entry.spellId} {entry.reason}`).toBe(`{entry.spellId} HomeOnly`)
						checked[entry.tier] += 1
					elseif entry.reason ~= nil then
						expect(entry.reason ~= "HomeOnly").toBe(true)
					end
				end
				expect(checked[3] > 0 and checked[4] > 0).toBe(true)
			end
		)
		it("a Watch-issued spell never counts as knowing a school", function()
			local issued: string? = nil
			for id, spell in Spells do
				if spell.source == "Issued" and spell.element == "Storm" then
					issued = id
				end
			end
			if issued then
				local learned = { [issued] = true }
				expect(SchoolStudy.check(view({ learned = learned, level = 99, proven = 4 }), "Thunderclap") ~= nil).toBe(
					true
				)
			end
		end)
		it("every refusal reason has player text", function()
			for _, reason in { "Unknown", "Learned", "HomeOnly", "Busy", "School", "Level", "Proof" } do
				expect(Strings.en[`SchoolStudy.Why{reason}`] ~= nil).toBe(true)
			end
		end)
		it("each school has research lessons in tiers 2, 3 and 4", function()
			local tiers: { [string]: { [number]: boolean } } = {}
			for _, entry in SchoolStudy.catalogue(view()) do
				tiers[entry.school] = tiers[entry.school] or {}
				tiers[entry.school][entry.tier] = true
			end
			for _, school in Config.Schools do
				for tier = 2, 4 do
					expect(`{school.id} T{tier} {tiers[school.id] and tiers[school.id][tier] == true}`).toBe(
						`{school.id} T{tier} true`
					)
				end
			end
		end)
		it("remaining time counts down to 0, never below", function()
			expect(SchoolStudy.remaining(view())).toBeNil()
			expect(SchoolStudy.remaining(view({ active = { id = "Coalbrand", endsAt = 1060 } }))).toBe(60)
			expect(SchoolStudy.remaining(view({ active = { id = "Coalbrand", endsAt = 900 } }))).toBe(0)
		end)
	end)

	describe("0.47A | save v28", function()
		it("v27 -> v28 adds Spellbook.Starter and Study write-if-absent; proof from past extractions", function()
			expect(Data.Template.DataVersion).toBeAtLeast(29) -- v29: 0.47 E OB-E-22
			local save = Saves.ByVersion[27]()
			SaveMigrations.run(save)
			expect(save.DataVersion).toBeAtLeast(29)
			expect(save.Spellbook.Starter).toBe("")
			expect(save.Study.Active).toBe(false)
			expect(save.Study.Proven).toBe(1) -- the fixture extracted once
			expect(save.Spellbook.Learned.FrostBolt).toBe(0) -- knowledge untouched
			expect(SaveGuard.check(save, Data.Template)).toBe("ok")
		end)
		it("never overwrites a choice or a study already present, and a fresh-ish save proves nothing", function()
			local save = Saves.ByVersion[27]()
			save.Spellbook.Starter = "Storm"
			save.Study = { Active = { Id = "Coalbrand", EndsAt = 5 }, Proven = 3 }
			save.DataVersion = 27
			SaveMigrations.run(save)
			expect(save.Spellbook.Starter).toBe("Storm")
			expect(save.Study.Proven).toBe(3)
			expect(save.Study.Active.Id).toBe("Coalbrand")
			local fresh = Saves.ByVersion[27]()
			fresh.Extras.Records.Totals.Extracted = 0
			SaveMigrations.run(fresh)
			expect(fresh.Study.Proven).toBe(0)
		end)
		it("a damaged Study record refuses the save", function()
			local save = Saves.ByVersion[28]()
			save.Study.Proven = "lots"
			expect(SaveGuard.check(save, Data.Template)).toBe("malformed")
		end)
	end)
end
