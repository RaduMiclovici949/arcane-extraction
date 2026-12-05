--!strict
-- 0.49 founder findings F18 (NPCs stack on each other) and F20 (NPCs fall
-- down open holes). Rules: Util/NpcPlacement (pure); live side Util/NpcGround
-- (claims ledger, no-go volumes, ground probe, fall watch) used by
-- TownsfolkService, NpcService and Enemies/Navigator.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local V = Runtime.Vector3
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/Util/"
	local P = Runtime.require(Server .. "NpcPlacement")
	local Hollowmere = Runtime.require(Shared .. "Config/Layouts/Hollowmere")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")

	local function has(path: string, needle: string): boolean
		return string.find(fs.readFile(path), needle, 1, true) ~= nil
	end
	local function flat(a: any, b: any): number
		return V.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
	end
	local function apart(spots: { any }): number
		local least = math.huge
		for i = 1, #spots do
			for j = i + 1, #spots do
				least = math.min(least, flat(spots[i], spots[j]))
			end
		end
		return least
	end

	local holes = P.layoutHoles(Hollowmere)

	describe("0.49 F20 | openings are known and kept clear", function()
		it("Hollowmere's open shafts and trapdoor hatches are openings", function()
			expect(#holes).toBe(5) -- 3 hatches + 2 open sewer shafts
			expect(P.inHole(holes, V.new(300, 0, -200), 0)).toBe(true) -- docks shaft
			expect(P.inHole(holes, V.new(118, 0, -196), 0)).toBe(true) -- chapel shaft
			expect(P.inHole(holes, V.new(0, 0, 0), 0)).toBe(false)
			-- the sewer tunnel under the shaft is not "at" the opening
			expect(P.inHole(holes, V.new(300, -16, -200), 0)).toBe(false)
		end)

		it("root cause: a townsfolk waypoint sat in the docks shaft; it moves to the rim", function()
			local inside = 0
			for _, point in Hollowmere.waypoints do
				if P.inHole(holes, point, 0) then
					inside += 1
				end
				local cleared = P.clearOfHoles(holes, point)
				expect(P.inHole(holes, cleared)).toBe(false)
				expect(flat(cleared, point)).toBeAtMost(P.ShaftHalf * 2 + P.HoleMargin + 1)
			end
			expect(inside).toBe(1)
		end)

		it("a straight walk across an opening is refused; one beside it is not", function()
			expect(P.crosses(holes, V.new(280, 0, -200), V.new(320, 0, -200))).toBe(true)
			expect(P.crosses(holes, V.new(280, 0, -230), V.new(320, 0, -230))).toBe(false)
			expect(P.crosses(holes, V.new(300, 0, -230), V.new(300, 0, -170))).toBe(true)
		end)

		it("every basement site has a descent well inside its walls (a no-go opening)", function()
			local wells = 0
			for _, site in Exploration.Sites do
				if site.floor == -1 then
					for _, room in site.rooms do
						if room.level == "ground" and room.id == "descent" then
							wells += 1
							local half = site.size / 2
							expect(math.abs(room.at.X - site.at.X) <= math.max(half.X, half.Z)).toBe(true)
						end
					end
				end
			end
			expect(wells).toBe(40)
			expect(has("src/server/Util/NpcGround.luau", "ExploreWorld.well(site)")).toBe(true)
		end)

		it("an NPC below a rim, or far below its last safe ground, has fallen", function()
			expect(P.fallen(holes, 0, V.new(300, -10, -200))).toBe(true) -- down the docks shaft
			expect(P.fallen(holes, 0, V.new(118, -16, -128))).toBe(true) -- through the chapel trapdoor
			expect(P.fallen(holes, 0, V.new(305, 0, -200))).toBe(false) -- standing on the rim
			expect(P.fallen(holes, 0, V.new(0, -31, 0))).toBe(true) -- off an edge, under the map
			expect(P.fallen(holes, 26, V.new(-60, 0, -196))).toBe(false) -- down Watchtower Hill, not a fall
			expect(P.fallen(holes, nil, V.new(0, -30, 0))).toBe(false) -- no safe ground known yet
		end)
	end)

	describe("0.49 F18 | NPCs never share a standing spot", function()
		it("slots: the anchor first, then three rings, all distinct", function()
			expect(P.offset(1).Magnitude).toBe(0)
			local spots = {}
			for slot = 1, P.MaxSlots do
				table.insert(spots, P.offset(slot))
			end
			expect(apart(spots)).toBeAtLeast(P.MinSeparation)
			expect(P.offset(2).Magnitude).toBeNear(P.Spacing, 0.01)
			expect(P.offset(P.MaxSlots).Magnitude).toBeNear(P.Spacing * 3, 0.01)
		end)

		it("a shared shelter: 13 NPCs get 13 separate spots, the first on the anchor", function()
			local claims = {}
			local shelter = V.new(-24, 0, 16)
			local spots = {}
			for i = 1, 13 do
				spots[i] = P.claim(claims, `npc:{i}`, shelter, holes)
			end
			expect(flat(spots[1], shelter)).toBe(0)
			expect(apart(spots)).toBeAtLeast(P.MinSeparation)
			-- the same NPC claiming again keeps a spot clear of the others
			local again = P.claim(claims, "npc:5", shelter, holes)
			for i, spot in spots do
				if i ~= 5 then
					expect(flat(again, spot)).toBeAtLeast(P.MinSeparation)
				end
			end
		end)

		it("a grid of anchors 3 studs apart, two NPCs each: still separate", function()
			local claims = {}
			local spots = {}
			for column = 0, 5 do
				for _ = 1, 2 do
					local anchor = V.new(column * 3, 0, 0)
					table.insert(spots, P.claim(claims, `npc:{#spots + 1}`, anchor, holes))
				end
			end
			expect(apart(spots)).toBeAtLeast(P.MinSeparation)
		end)

		it("an anchor beside a shaft never hands out a spot in it", function()
			local claims = {}
			for i = 1, 30 do
				local spot = P.claim(claims, `npc:{i}`, V.new(300, 0, -195), holes)
				expect(P.inHole(holes, spot)).toBe(false)
			end
		end)

		it("24 townsfolk over the Hollowmere waypoints spawn apart and off every opening", function()
			local points = {}
			for _, point in Hollowmere.waypoints do
				table.insert(points, P.clearOfHoles(holes, point))
			end
			local spots = P.spread({}, "town:", points, 24, holes)
			expect(#spots).toBe(24)
			expect(apart(spots)).toBeAtLeast(P.MinSeparation)
			for _, spot in spots do
				expect(P.inHole(holes, spot)).toBe(false)
			end
		end)

		it("a release frees the spot for the next NPC", function()
			local claims = {}
			local anchor = V.new(0, 0, 0)
			P.claim(claims, "a", anchor, holes)
			expect(flat(P.claim(claims, "b", anchor, holes), anchor) > 0).toBe(true)
			P.release(claims, "a")
			expect(flat(P.claim(claims, "c", anchor, holes), anchor)).toBe(0)
		end)

		it("walkers keep personal lanes on shared nodes", function()
			expect(P.lane(1).Magnitude).toBeNear(P.Lane, 0.01)
			expect(flat(P.lane(1), P.lane(2)) > 1).toBe(true)
			expect(P.hash("GDE.NPC.H.D01.1") ~= P.hash("GDE.NPC.H.D01.2")).toBe(true)
		end)
	end)

	describe("0.49 F18 / F20 | wiring", function()
		it("paths treat openings as no-go; townsfolk and scheduled NPCs probe the ground", function()
			local nav = "src/server/Enemies/Navigator.luau"
			expect(has(nav, "Costs = { [NpcGround.Label] = math.huge }")).toBe(true)
			expect(has(nav, "function Navigator.new(humanoid: Humanoid, root: BasePart, options: Options?): Nav")).toBe(
				true
			)
			expect(has(nav, "NpcGround.groundAhead(")).toBe(true)
			expect(has(nav, "NpcGround.crosses(")).toBe(true)
			expect(has("src/server/Util/NpcGround.luau", 'Instance.new("PathfindingModifier")')).toBe(true)
			for _, path in
				{
					"src/server/Services/Map/TownsfolkService.luau",
					"src/server/Services/Common/NpcService.luau",
				}
			do
				expect(has(path, "{ probe = true }")).toBe(true)
				expect(has(path, "NpcGround.install()")).toBe(true)
				expect(has(path, "NpcGround.setBody(model)")).toBe(true)
				expect(has(path, "NpcGround.watch(")).toBe(true)
				expect(has(path, "NpcGround.claim(")).toBe(true)
			end
		end)

		it("NPC bodies pass through each other (no NPC stands on another)", function()
			local ground = "src/server/Util/NpcGround.luau"
			expect(has(ground, "CollisionGroupSetCollidable(NpcGround.Group, NpcGround.Group, false)")).toBe(true)
		end)
	end)
end
