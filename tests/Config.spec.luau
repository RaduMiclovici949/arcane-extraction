--!strict
-- Config integrity: every config module loads (their own asserts run), and
-- the cross-references between them point at things that exist.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Config = "ReplicatedStorage/Shared/Config/"
	local Spells = Runtime.require(Config .. "Spells")
	local Items = Runtime.require(Config .. "Items")
	local Statuses = Runtime.require(Config .. "Statuses")
	local LootTables = Runtime.require(Config .. "LootTables")
	local Research = Runtime.require(Config .. "Research")
	local Shops = Runtime.require(Config .. "Shops")
	local Roles = Runtime.require(Config .. "Roles")
	local Player = Runtime.require(Config .. "Player")

	describe("Spells", function()
		it("has all 134 spells (62 inherited + 66 from 0.47A + 6 noncombat utility, GDE-G02)", function()
			local count = 0
			for _ in Spells do
				count += 1
			end
			expect(count).toBe(134)
		end)

		it("every non-issued spell has a tome item", function()
			for id, spell in Spells do
				if spell.source ~= "Issued" then
					local tome = Items[`Spell_{id}`]
					expect(tome ~= nil and tome.spellId == id).toBeTruthy()
					expect(tome.tier).toBe(spell.tier)
				end
			end
		end)

		it("every status a spell applies exists", function()
			for _, spell in Spells do
				for _, status in spell.statuses or {} do
					expect(Statuses[status.id] ~= nil).toBeTruthy()
				end
			end
		end)

		it("every Research spell has a recipe and every recipe unlocks a real item", function()
			for id, spell in Spells do
				if spell.source == "Research" then
					expect(Research.ById[id] ~= nil).toBeTruthy()
				end
			end
			for _, def in Research.List do
				if def.unlocksItem then
					expect(Items[def.unlocksItem] ~= nil).toBeTruthy()
				end
				for _, req in def.valuables do
					expect(Items[req.templateId] ~= nil).toBeTruthy()
				end
			end
		end)

		it("the police loadout uses real spells and fits the slots", function()
			for _, id in Roles.Police.spells do
				expect(Spells[id] ~= nil).toBeTruthy()
			end
			expect(#Roles.Police.spells).toBeAtMost(Player.MaxSpellSlots)
		end)
	end)

	describe("Loot and shops", function()
		it("every container has themes and tiers, and can roll at least one valuable", function()
			local LootRoll = Runtime.require("ServerScriptService/Server/Util/LootRoll")
			for containerType, container in LootTables.Containers do
				expect(#container.themes > 0).toBeTruthy()
				for _, weight in container.tiers do
					expect(weight > 0).toBeTruthy()
				end
				if #LootRoll.possibleValuables(containerType) == 0 then
					error(`{containerType} can't roll any valuable`)
				end
			end
		end)

		it("every extra is a real item or a pool that has items", function()
			local pools = {}
			for _, template in Items do
				if template.dropPool then
					pools[template.dropPool] = true
				end
			end
			local lists = { LootTables.Common }
			for _, container in LootTables.Containers do
				table.insert(lists, container.extras or {})
			end
			for _, list in lists do
				for _, extra in list do
					expect(extra.chance > 0 and extra.chance <= 1).toBeTruthy()
					if extra.id then
						expect(Items[extra.id] ~= nil).toBeTruthy()
					else
						expect(pools[extra.pool] == true).toBeTruthy()
					end
				end
			end
		end)

		it("every shop offer is a real item", function()
			for _, list in { Shops.Tavern, Shops.Home } do
				for _, offer in list do
					expect(Items[offer.templateId] ~= nil).toBeTruthy()
				end
			end
		end)

		it("free claims reference real items", function()
			for _, claim in Player.FreeClaims do
				for _, grant in claim.items do
					expect(Items[grant.templateId] ~= nil).toBeTruthy()
				end
			end
		end)
	end)
end
