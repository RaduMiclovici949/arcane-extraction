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
