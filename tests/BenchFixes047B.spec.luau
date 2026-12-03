--!strict
-- 0.47 B-BENCH-2 Studio findings, pinned (docs/audits/0.47/runtime/B-BENCH-2_chapter_b.md).

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local DeepRoute = Runtime.require("ServerScriptService/Server/Util/DeepRoute")

	local function has(path: string, text: string): boolean
		return string.find(fs.readFile(path), text, 1, true) ~= nil
	end

	describe("Regression | 0.47 B-BENCH-2 fixes", function()
		it("a deep route's hazard reaches its opted-in Ghost owner (provoked)", function()
			expect(has("src/server/Services/Map/DeepExpeditionService.luau", "provoked = true")).toBe(true)
		end)
		it("the owner's death loses the route's uncashed credit even when the run goes on", function()
			expect(has("src/server/Services/Map/DeepExpeditionService.luau", 'DeepRoute.settle(state, "Died")')).toBe(
				true
			)
			local state = DeepRoute.new("GDE.DeepRoute.H.1", 0)
			state.cleared = 2
			expect(#DeepRoute.settle(state, "Died")).toBe(0)
			expect(state.status).toBe("Lost")
			expect(#DeepRoute.settle(state, "Extracted")).toBe(0) -- never pays after the loss
		end)
		it("an authored trail stash is public ground (a Ghost may dig it)", function()
			expect(has("src/server/Services/Map/TreasureMapService.luau", 'AuthoredLootAccess = "public"')).toBe(true)
		end)
		it("a roaming elite is removed the moment its window ends", function()
			expect(has("src/server/Services/Map/ExpeditionModifierService.luau", "not at its next roam")).toBe(true)
		end)
		it("every route window close (cadence or event) names the fallback gate", function()
			local source = fs.readFile("src/server/Services/Map/ExtractionService.luau")
			local _, uses = string.gsub(source, "closedCancel%(player,", "")
			expect(uses).toBe(2)
		end)
	end)
end
