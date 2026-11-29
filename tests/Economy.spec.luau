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
