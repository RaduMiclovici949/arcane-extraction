--!strict
-- 0.47 founder amendment FA-0.47-01 (dual spell acquisition), Chapter A part:
-- research stays the guaranteed route; every Research spell's tome is also
-- expedition loot (pool "ResearchTome", sources in Chapter B); a tome found
-- on an expedition is at risk until extracted and is learned only by
-- studying (consuming) the secured copy.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Shared = "ReplicatedStorage/Shared/"
	local Spellbook = Runtime.require("ServerScriptService/Server/Util/Spellbook")
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Research = Runtime.require(Shared .. "Config/Research")
	local Strings = Runtime.require(Shared .. "Config/Strings")

	local function firstOf(source: string, tier: number?): string
		local ids = {}
		for id, spell in Spells do
			if spell.source == source and (tier == nil or spell.tier == tier) then
				table.insert(ids, id)
			end
		end
		table.sort(ids)
		return ids[1]
	end

	local function tome(spellId: string, uid: string, extra: { [string]: any }?): any
		local item: any = { uid = uid, id = `Spell_{spellId}`, tier = Spells[spellId].tier }
		for key, value in extra or {} do
			item[key] = value
		end
		return item
	end

	local function save(): any
		return {
			Stash = {},
			Packed = {},
			Equipped = { Spells = {} },
			Research = { Done = {} },
			Spellbook = { Learned = {}, Starter = "" },
		}
	end

	describe("FA-0.47-01 | dual acquisition contract (research + loot)", function()
		it("every Research spell keeps its research recipe AND has a lootable tome (pool ResearchTome)", function()
			local count = 0
			for id, spell in Spells do
				if spell.source == "Research" then
					count += 1
					expect(`{id} {Research.ById[id] ~= nil}`).toBe(`{id} true`)
					expect(`{id} {Items[`Spell_{id}`].dropPool}`).toBe(`{id} ResearchTome`)
				end
			end
			expect(count > 0).toBe(true)
		end)
		it(
			"loot-exclusive spells keep their own pool; shop spells stay shop-only; Watch spells have no tome",
			function()
				for id, spell in Spells do
					local template = Items[`Spell_{id}`]
					if spell.source == "Loot" then
						expect(template.dropPool).toBe("Tome")
					elseif spell.source == "Buy" then
						expect(template.dropPool).toBeNil()
					elseif spell.source == "Issued" then
						expect(template).toBeNil()
					end
				end
			end
		)
		it("a looted duplicate keeps a real economic value (tomes sell and trade like any item)", function()
			for id, spell in Spells do
				if spell.source == "Research" then
					expect(Items[`Spell_{id}`].goldValue > 0).toBe(true)
				end
			end
		end)
	end)

	describe("FA-0.47-01 | learning only from a secured tome, by choice", function()
		local research = firstOf("Research", 2)
		local buy = firstOf("Buy")
		local loot = firstOf("Loot")

		it("a secured, unbound ordinary tome in the stash can be studied", function()
			local data = save()
			table.insert(data.Stash, tome(research, "a"))
			expect(Spellbook.studyReason(data, data.Stash[1])).toBeNil()
			expect(Spellbook.studyReason(data, tome(buy, "b"))).toBeNil()
			local list = Spellbook.studyable(data)
			expect(#list).toBe(1)
			expect(list[1].uid).toBe("a")
		end)
		it("a tome carried on an expedition is never studyable (only the stash is secured)", function()
			local data = save()
			data.Run = { Carried = { tome(research, "c") } }
			expect(#Spellbook.studyable(data)).toBe(0)
			-- it is still at risk like any loot: not owned once the run is lost
			data.Run = nil
			expect(Spellbook.owned(data)[research]).toBeNil()
			expect(Spellbook.isLearned(data, research)).toBe(false)
		end)
		it("free-kit, loot-exclusive, locked and already-known tomes are refused with a reason", function()
			local data = save()
			expect(Spellbook.studyReason(data, { uid = "x", id = "Val_SilverChalice", tier = 1 })).toBe("NotTome")
			expect(Spellbook.studyReason(data, tome(research, "d", { bound = true }))).toBe("Bound")
			if loot then
				expect(Spellbook.studyReason(data, tome(loot, "e"))).toBe("Rare")
			end
			expect(Spellbook.studyReason(data, tome(research, "f", { lk = true }))).toBe("Locked")
			Spellbook.learn(data, research, 10)
			expect(Spellbook.studyReason(data, tome(research, "g"))).toBe("Known")
			for _, reason in { "NotTome", "Bound", "Rare", "Locked", "Known" } do
				expect(Strings.en[`Spellbook.StudyRefused{reason}`] ~= nil).toBe(true)
			end
		end)
		it("studying several copies of one spell is offered once", function()
			local data = save()
			table.insert(data.Stash, tome(research, "h1"))
			table.insert(data.Stash, tome(research, "h2"))
			expect(#Spellbook.studyable(data)).toBe(1)
		end)
		it("after studying, knowledge is permanent and the normal replacement price applies", function()
			local data = save()
			Spellbook.learn(data, research, 10)
			local offers = Spellbook.offers(data)
			expect(#offers).toBe(1)
			expect(offers[1].spellId).toBe(research)
			expect(offers[1].price).toBe(Spellbook.ReplacementPrice[Spells[research].tier])
		end)
	end)

	describe("FA-0.47-01 | the 0.46 automatic learning is replaced, not duplicated", function()
		local source = fs.readFile("src/server/Services/Common/SpellbookService.luau")
		-- FA-0.47-16: the 0.47 learning is behind SpellLearning047; the 0.46
		-- automatic learning runs only while it is off (never both)
		it("SpellbookService learns on equip or on extraction only while SpellLearning047 is off", function()
			expect(string.find(source, "OnEquippedChanged(", 1, true) ~= nil).toBe(true)
			expect(string.find(source, 'OnSettle("Spellbook"', 1, true) ~= nil).toBe(true)
			local _, equipCalls = string.gsub(source, "Spellbook%.learnEquipped%(", "")
			local _, settleCalls = string.gsub(source, "Spellbook%.learnExtracted%(", "")
			expect(equipCalls).toBe(1)
			expect(settleCalls).toBe(1)
			expect(
				string.find(source, "if data and inHub%(%) and not learningOn%(%) then\n%s*Spellbook%.learnEquipped%(")
					~= nil
			).toBe(true)
			expect(string.find(source, "if not learningOn%(%) then\n%s*Spellbook%.learnExtracted%(") ~= nil).toBe(true)
			expect(string.find(source, 'FeatureFlags.isEnabled("SpellLearning047")', 1, true) ~= nil).toBe(true)
			expect(string.find(source, '"RequestStudyTome"', 1, true) ~= nil).toBe(true)
		end)
		it("the 0.46 learning rules: equipped in a hub outside a run, or brought home by an extraction", function()
			local spellId = firstOf("Research", 1)
			local data = save()
			data.Equipped.Spells = { tome(spellId, "u1"), false }
			data.Run = { Id = "r" }
			expect(Spellbook.learnEquipped(data, 5)).toBe(0) -- never during a run
			data.Run = nil
			expect(Spellbook.learnEquipped(data, 5)).toBe(1)
			expect(Spellbook.learnEquipped(data, 6)).toBe(0) -- first time wins
			expect(data.Spellbook.Learned[spellId]).toBe(5)
			local other = firstOf("Buy")
			local items = { { id = `Spell_{other}` }, { id = "Val_HexBag" } }
			for _, outcome in { "Died", "Arrested", "Returned" } do
				expect(Spellbook.learnExtracted(data, outcome, items, 7)).toBe(0)
			end
			expect(Spellbook.learnExtracted(data, "Extracted", items, 7)).toBe(1)
			expect(Spellbook.learnExtracted(data, "Extracted", items, 8)).toBe(0)
			expect(data.Spellbook.Learned[other]).toBe(7)
		end)
		it("a studied spell opens its home-shop offer like research does", function()
			local shop = fs.readFile("src/server/Services/Common/ShopService.luau")
			expect(string.find(shop, "Spellbook.isLearned(data, offer.research)", 1, true) ~= nil).toBe(true)
		end)
	end)
end
