--!strict
-- Economy rules that would silently break the game if a number changed:
-- no buy-here-sell-there loop, bound gear is worthless, home shop cheaper.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shops = Runtime.require("ReplicatedStorage/Shared/Config/Shops")
	local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
	local ItemRules = Runtime.require("ReplicatedStorage/Shared/Util/ItemRules")
	local GearScore = Runtime.require("ReplicatedStorage/Shared/Util/GearScore")

	describe("Selling", function()
		it("no shop item sells to a merchant for more than it costs (DESIGN §7)", function()
			for _, list in { Shops.Tavern, Shops.Home } do
				for _, offer in list do
					local sell = ItemRules.sellPrice({ id = offer.templateId }) or 0
					if sell >= offer.price then
						error(`{offer.templateId} costs {offer.price} but sells for {sell}`)
					end
				end
			end
		end)

		it("bound (free) items never sell", function()
			expect(ItemRules.sellPrice({ id = "Val_PocketWatch", bound = true })).toBeNil()
			expect(ItemRules.sellPrice({ id = "Spell_Fireball", bound = true })).toBeNil()
		end)

		it("valuables sell for their goldValue, tomes for the merchant share", function()
			expect(ItemRules.sellPrice({ id = "Val_PocketWatch" })).toBe(Items.Val_PocketWatch.goldValue)
			local tome = Items.Spell_Fireball
			expect(ItemRules.sellPrice({ id = "Spell_Fireball" })).toBe(
				math.floor(tome.goldValue * Shops.MerchantSpellShare)
			)
		end)

		it("gear and scrolls are not sellable", function()
			expect(ItemRules.sellPrice({ id = "Armor_ApprenticeRobe" })).toBeNil()
			expect(ItemRules.sellPrice({ id = "Scroll_MinorHeal" })).toBeNil()
		end)
	end)

	describe("Shops", function()
		it("the home shop is never more expensive than the Tavern", function()
			for templateId, home in Shops.HomeById do
				local tavern = Shops.TavernById[templateId]
				if tavern then
					expect(home.price).toBeAtMost(tavern.price)
				end
			end
		end)

		it("shops never sell valuables", function()
			for _, list in { Shops.Tavern, Shops.Home } do
				for _, offer in list do
					expect(Items[offer.templateId].kind ~= "Valuable").toBeTruthy()
				end
			end
		end)
	end)

	describe("Crafting", function()
		local Salvage = Runtime.require("ReplicatedStorage/Shared/Util/Salvage")
		local Crafting = Runtime.require("ReplicatedStorage/Shared/Config/Crafting")

		it("salvage gives ~1 material per 10 gold, split by theme, never for non-valuables", function()
			local yield = Salvage.yield({ id = "Val_PocketWatch" }) -- 35g Bedroom
			local total = 0
			for material, count in yield do
				expect(material == "Cloth" or material == "Gem").toBeTruthy()
				total += count
			end
			expect(total).toBe(3)
			expect(Salvage.yield({ id = "Armor_ApprenticeRobe" })).toBeNil()
		end)

		it("salvage gives at least 1, Epic+ adds Essence, the Workshop adds 25%", function()
			local cheap = Salvage.yield({ id = "Val_WoodenBowl" }) -- 5g
			expect(cheap.Metal).toBe(1)
			local epic = Salvage.yield({ id = "Val_MantelClock" }) -- 70g Epic Living
			expect((epic.Essence or 0) >= 1).toBeTruthy()
			local plain, workshop = 0, 0
			for _, count in Salvage.yield({ id = "Val_FairyInAJar" }) do
				plain += count
			end
			for _, count in Salvage.yield({ id = "Val_FairyInAJar" }, Crafting.workshopBonus) do
				workshop += count
			end
			expect(workshop > plain).toBeTruthy()
		end)

		it("every recipe makes a real item and uses real valuables", function()
			for _, recipe in Crafting.Recipes do
				expect(Items[recipe.output] ~= nil).toBeTruthy()
				for templateId in recipe.valuables or {} do
					expect(Items[templateId] ~= nil).toBeTruthy()
				end
			end
		end)
	end)

	describe("Bag slots and gear score", function()
		it("big valuables take 2 slots, everything else 1", function()
			expect(ItemRules.slotsOf({ id = "Val_PaintedPortrait" })).toBe(2)
			expect(ItemRules.slotsOf({ id = "Val_PocketWatch" })).toBe(1)
			expect(ItemRules.slotsUsed({ { id = "Val_PaintedPortrait" }, { id = "Val_PocketWatch" } })).toBe(3)
		end)

		it("gear score sums tiers, bound gear counts 0 (DESIGN §7)", function()
			local equipped = {
				Spells = { { id = "Spell_Fireball", bound = true }, { id = "Spell_Thunderbolt" }, false, false },
				Armor = { id = "Armor_BattlemageCoat" },
				Bag = false,
			}
			expect(GearScore.compute(equipped)).toBe(3 + 2)
		end)
	end)
end
