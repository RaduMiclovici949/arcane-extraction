--!strict
-- 0.49 CH01 D49-14: a guarded building's access condition is readable
-- before the player commits (Bible M02 phase 1, L18 "clear icon+text
-- warning"). Before 0.49 the door said only "Witch's Hut", the guards stood
-- idle with nothing over them, and a first burglary ended in ~4 s.

local fs = require("@lune/fs")
local Services = require("./lib/Services")
local Roblox = require("@lune/roblox")
local Vector3 = Roblox.Vector3

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect

	local function breakIn()
		local env = Services.engine(Runtime)
		return Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Map/BreakInService",
			env,
			{ Net = Services.net() }
		)
	end

	describe("0.49 D49-14 | guarded sites read as guarded", function()
		it("every guarded building type names its guard at the door; unguarded ones keep their name", function()
			local service = breakIn()
			local MapBuildings = Runtime.require("ReplicatedStorage/Shared/Config/MapBuildings")
			local Guards = Runtime.require("ReplicatedStorage/Shared/Config/Guards")
			local guarded = 0
			for _, def in MapBuildings do
				if typeof(def) ~= "table" or typeof(def.displayName) ~= "string" then
					continue
				end
				local text = service.objectText(def)
				if def.guards then
					guarded += 1
					local guard = Guards[def.guards.type]
					expect(guard ~= nil).toBe(true)
					expect(string.find(text, def.displayName, 1, true) ~= nil).toBe(true)
					expect(string.find(text, guard.displayName, 1, true) ~= nil).toBe(true)
					expect(string.find(text, "{", 1, true)).toBe(nil) -- every placeholder filled
				else
					expect(text).toBe(def.displayName)
				end
			end
			expect(guarded >= 3).toBe(true) -- Witch's Hut, Manor, Old Mine at least
			expect(service.objectText(MapBuildings.WitchHut)).toBe("Witch's Hut · guarded by Swamp Witch")
		end)

		it("a resting enemy shows its name and rank up close; active states keep the 90-stud badge", function()
			local source = fs.readFile("src/client/Controllers/Map/EnemyIntentController.luau")
			expect(string.find(source, "board.MaxDistance = RESTING_PLATE_DISTANCE", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "board.MaxDistance = 90", 1, true) ~= nil).toBe(true)
			expect(
				string.find(source, 'humanoid.DisplayName ~= "" then humanoid.DisplayName else model.Name', 1, true)
					~= nil
			).toBe(true)
		end)

		it("D49-19: Way out prefers an open Waygate over a nearer closed one", function()
			local MapLayers = Runtime.require("ReplicatedStorage/Shared/Util/MapLayers")
			local near = { position = Vector3.new(40, 0, 0), kind = "Waygate", label = "Old Oak Shrine", closed = true }
			local far = { position = Vector3.new(300, 0, 0), kind = "Waygate", label = "Town Hall Arch" }
			expect((MapLayers.nearest(Vector3.zero, { near, far }, "Waygate") :: any).label).toBe("Town Hall Arch")
			-- all closed: the nearest closed one is still shown
			local farClosed = { position = Vector3.new(300, 0, 0), kind = "Waygate", label = "Far", closed = true }
			expect((MapLayers.nearest(Vector3.zero, { farClosed, near }, "Waygate") :: any).label).toBe(
				"Old Oak Shrine"
			)
			-- open ones compare by distance as before
			local nearOpen = { position = Vector3.new(60, 0, 0), kind = "Waygate", label = "Mill Dock" }
			expect((MapLayers.nearest(Vector3.zero, { far, nearOpen, near }, "Waygate") :: any).label).toBe("Mill Dock")
		end)

		it("D49-18 / 19: the full map names gates, marks closed ones and the player apart from merchants", function()
			local source = fs.readFile("src/client/Controllers/Map/MapController.luau")
			expect(string.find(source, 'closed = channel:GetAttribute("Open") == false', 1, true) ~= nil).toBe(true)
			expect(string.find(source, "waygateMark(canvas, marker, point)", 1, true) ~= nil).toBe(true)
			expect(string.find(source, 'Text.get("Ui.Map.You")', 1, true) ~= nil).toBe(true)
			expect(string.find(source, "dot(canvas, Ui.Colors.Good, 12)", 1, true)).toBe(nil)
			expect(string.find(source, "way.TextWrapped = true", 1, true) ~= nil).toBe(true)
		end)

		it("one name for the exit: the Red HUD says Waygate, not channel", function()
			local Strings = Runtime.require("ReplicatedStorage/Shared/Config/Strings")
			local line = Strings.en["Ui.RunHud.YouCanBeAttacked"]
			expect(string.find(line, "Waygate", 1, true) ~= nil).toBe(true)
			expect(string.find(string.lower(line), "channel", 1, true)).toBe(nil)
		end)
	end)
end
