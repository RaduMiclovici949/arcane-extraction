--!strict
-- 0.48 final corrections: no raw stat key reaches a player. Every stat a
-- surface can list (Config/GearStats keys incl. Path / lineage stats) and
-- every achievement counter has an authored readable name, and the client
-- surfaces that list stats go through Shared/Util/StatNames.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Shared = "ReplicatedStorage/Shared/"
	local StatNames = Runtime.require(Shared .. "Util/StatNames")
	local GearStats = Runtime.require(Shared .. "Config/GearStats")
	local Paths = Runtime.require(Shared .. "Config/Paths")
	local Lineages = Runtime.require(Shared .. "Config/Lineages")
	local Achievements = Runtime.require(Shared .. "Config/Achievements")

	local LineageOdds = Runtime.require(Shared .. "Util/LineageOdds")

	describe("0.48 final corrections | lineage roll odds disclosure (A08 / M12.3)", function()
		it("premium odds: 7 rarities 10/20/30/23/12/4/1, every one of the 49 lineages listed, sums to 100", function()
			local rows = LineageOdds.rows(true)
			local percents, names, total = {}, 0, 0
			for _, row in rows do
				table.insert(percents, tostring(row.percent))
				names += #row.names
				for _ in row.names do
					total += row.each
				end
			end
			expect(table.concat(percents, "/")).toBe("10/20/30/23/12/4/1")
			expect(names).toBe(49)
			expect(math.abs(total - 100) < 1e-9).toBe(true)
			expect(LineageOdds.format(rows[1].each)).toBe("1.43")
		end)
		it("ticket odds: 45/30/16/7/2, never Mythical or Divine", function()
			local percents = {}
			for _, row in LineageOdds.rows(false) do
				table.insert(percents, tostring(row.percent))
				expect(row.rarity ~= "Mythical" and row.rarity ~= "Divine").toBe(true)
			end
			expect(table.concat(percents, "/")).toBe("45/30/16/7/2")
		end)
		it("the store and the identity tab show every outcome", function()
			expect(
				string.find(
					fs.readFile("src/client/Controllers/Common/MenuController.luau"),
					"LineageOdds.rows(true)",
					1,
					true
				) ~= nil
			).toBe(true)
			expect(
				string.find(fs.readFile("src/client/Util/MenuSections046.luau"), "LineageOdds.rows(false)", 1, true)
					~= nil
			).toBe(true)
		end)
	end)

	local Products = Runtime.require(Shared .. "Config/Products")
	local IdentityPreview = Runtime.require(Shared .. "Util/IdentityPreview")

	describe("0.48 final corrections | lineage purchases and pending preview (A08, founder 2026-12-05)", function()
		it("premium roll 49 R$; one guaranteed product per rarity at 49/79/129/249/449/799/1499", function()
			expect(Products.BySku.LineageRoll.displayPrice).toBe(49)
			local prices = {}
			for _, rarity in { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Divine" } do
				local product = Products.BySku[`Lineage{rarity}`]
				expect(product.grants).toBe("LineageGuaranteed")
				expect(product.rarity).toBe(rarity)
				expect(product.random).toBeNil()
				table.insert(prices, tostring(product.displayPrice))
			end
			expect(table.concat(prices, "/")).toBe("49/79/129/249/449/799/1499")
		end)
		it("the purchase is checked and granted by IdentityService inside the claim; mock only", function()
			local purchase = fs.readFile("src/server/Services/Common/PurchaseService.luau")
			expect(
				string.find(purchase, "IdentityService:CanGrantLineage(player, lineageId, product.rarity)", 1, true)
					~= nil
			).toBe(true)
			expect(
				string.find(purchase, "IdentityService:GrantLineage(player, args.lineageId, product.rarity)", 1, true)
					~= nil
			).toBe(true)
			-- every granted mock purchase refreshes the identity snapshot (stale Shards fix)
			expect(string.find(purchase, 'if result == "Granted" and IdentityService then', 1, true) ~= nil).toBe(true)
			local identity = fs.readFile("src/server/Services/Common/IdentityService.luau")
			local from = string.find(identity, "function IdentityService:GrantLineage", 1, true) :: number
			local grant = string.sub(identity, from, (string.find(identity, "-- Earned lineage tickets", from, true)))
			expect(string.find(grant, "IdentityRules.addLineage", 1, true) ~= nil).toBe(true)
			expect(string.find(grant, "SaveAndWait", 1, true)).toBeNil() -- no yield inside the claim
		end)
		it("the preview names identity, rarity, benefits and the comparison in readable words", function()
			expect(IdentityPreview.title("Emberkin")).toBe("Emberkin · Uncommon · Fire family")
			local gives = IdentityPreview.describe("Emberkin")
			expect(string.find(gives, "Fire damage +", 1, true) ~= nil).toBe(true)
			expect(string.find(gives, "%l%u")).toBeNil()
			expect(IdentityPreview.compare("Emberkin", "Emberkin")).toBe("the same bonuses")
			local diff = IdentityPreview.compare("Emberkin", "Ashborn")
			expect(string.find(diff, "%l%u")).toBeNil()
			expect(diff ~= "the same bonuses").toBe(true)
		end)
	end)

	describe("0.48 final corrections | readable stat names", function()
		it("every GearStats key has an authored name that is not the key", function()
			for key in GearStats.Rules do
				-- the retired Ghost-time stat has no source and no name (Gear047)
				if key ~= "ghost" .. "Time" then
					expect(StatNames.has(key)).toBe(true)
				end
				expect(StatNames.label(key) ~= key).toBe(true)
			end
		end)
		it("Path primary / secondary and lineage secondary stats are named", function()
			for _, path in Paths.List do
				for _, part in { path.primary, path.secondary } do
					if part.stat then
						expect(StatNames.has(part.stat)).toBe(true)
					end
				end
			end
			for _, lineage in Lineages.List do
				if lineage.secondary then
					expect(StatNames.has(lineage.secondary)).toBe(true)
				end
			end
		end)
		it("achievement counters read as words; an unknown key still never shows raw", function()
			for _, feat in Achievements.List or {} do
				if feat.stat then
					expect(string.find(StatNames.feat(feat.stat), "%u%l+%u")).toBe(nil)
				end
			end
			expect(StatNames.label("someNewStat")).toBe("Some new stat")
			expect(StatNames.line("healBonus", "+12%")).toBe("Spell healing: +12%")
		end)
		it("the stat-listing surfaces use StatNames, not the raw key", function()
			local checks = {
				["src/client/Controllers/Common/IdentityController.luau"] = "StatNames.label",
				["src/client/Controllers/Common/StatSheetController.luau"] = "StatNames.line(row.key",
				["src/client/Util/MenuSections046.luau"] = "StatNames.label(modifier.stat)",
				["src/client/Util/StashWindow.luau"] = "StatNames.label(key)",
				["src/shared/Util/GrimoireDetails.luau"] = "StatNames.feat(feat.stat)",
			}
			for path, needle in checks do
				expect(string.find(fs.readFile(path), needle, 1, true) ~= nil).toBe(true)
			end
			expect(
				string.find(
					fs.readFile("src/client/Controllers/Common/StatSheetController.luau"),
					"{row.key}:",
					1,
					true
				)
			).toBe(nil)
		end)
		it("scrolling lists clip the keyboard / gamepad selection with the row (Ui048)", function()
			local ui = fs.readFile("src/client/Util/Ui.luau")
			expect(string.find(ui, "Ui.clipSelection(scroll)", 1, true) ~= nil).toBe(true)
			expect(string.find(ui, "SelectionImageObject = blank", 1, true) ~= nil).toBe(true)
			local menu = fs.readFile("src/client/Controllers/Common/MenuController.luau")
			expect(string.find(menu, "Ui.clipSelection(tabs)", 1, true) ~= nil).toBe(true)
			expect(string.find(menu, "Ui.clipSelection(sub)", 1, true) ~= nil).toBe(true)
		end)
	end)
end
