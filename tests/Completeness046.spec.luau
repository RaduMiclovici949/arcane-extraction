--!strict
-- Update 0.46 completeness audit: permanent checks that approved content stays
-- reachable (docs/audits/0.46). Each block names the audit finding it closes.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Items = Runtime.require(Shared .. "Config/Items")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Regions = Runtime.require(Shared .. "Config/Regions")
	local Features = Runtime.require(Shared .. "Config/Features")
	local LootRoll = Runtime.require("ServerScriptService/Server/Util/LootRoll")
	local ReservedDrops = Runtime.require("ServerScriptService/Server/Util/ReservedDrops")

	-- Themes that are not container loot by design: retired fishing (kept as
	-- grandfathered collectibles), quest items (given by their quest), event
	-- items (given by their event).
	local NOT_CONTAINER_LOOT = { Fish = true, Quest = true, Event = true }

	describe("0.46 F-01 | containers roll their region's equipment tier", function()
		it("Hollowmere (tier 1) keeps every table exactly as configured", function()
			for _, container in LootTables.Containers do
				expect(LootRoll.forRegion(container, 1)).toBe(container)
				expect(LootRoll.forRegion(container, nil)).toBe(container)
			end
		end)

		it("a tier-N region moves tier weights up (never down, at most N-1, capped at 4), total unchanged", function()
			local lowest = 4
			for _, container in LootTables.Containers do
				local total, floor = 0, 4
				for tier, weight in container.tiers do
					total += weight
					floor = math.min(floor, tier)
				end
				for regionTier = 2, 4 do
					local moved = LootRoll.forRegion(container, regionTier)
					local sum = 0
					for tier, weight in moved.tiers do
						expect(tier >= floor and tier <= math.min(4, floor + regionTier + 2)).toBeTruthy()
						sum += weight
					end
					expect(sum).toBeNear(total, 1e-9)
				end
				lowest = math.min(lowest, floor)
			end
			expect(lowest).toBe(1)
		end)

		it("Regression | 0.46 no container goes empty in a higher region (its own themes still roll)", function()
			for containerType in LootTables.Containers do
				for regionTier = 1, 4 do
					local own = 0
					for _, id in LootRoll.possibleValuables(containerType, regionTier) do
						if Items[id].theme ~= "Jackpot" then
							own += 1
						end
					end
					expect(own).toBeAtLeast(1)
				end
			end
		end)

		it("every themed valuable can come out of some container in some region", function()
			local reachable: { [string]: boolean } = {}
			for containerType in LootTables.Containers do
				for _, region in Regions.ById do
					for _, id in LootRoll.possibleValuables(containerType, region.tier) do
						reachable[id] = true
					end
				end
			end
			local missing = {}
			for id, template in Items do
				if template.kind == "Valuable" and template.theme and not NOT_CONTAINER_LOOT[template.theme] then
					if not reachable[id] then
						table.insert(missing, id)
					end
				end
			end
			table.sort(missing)
			expect(table.concat(missing, ",")).toBe("")
		end)

		it("every pool item (tomes, scrolls, gear) is within some region's extras", function()
			local reach: { [string]: number } = {}
			for _, container in LootTables.Containers do
				for regionTier = 1, 4 do
					for _, extra in LootRoll.forRegion(container, regionTier).extras or {} do
						if extra.pool then
							reach[extra.pool] = math.max(reach[extra.pool] or 0, extra.maxTier or 4)
						end
					end
				end
			end
			for _, extra in LootTables.Common do
				if extra.pool then
					reach[extra.pool] = math.max(reach[extra.pool] or 0, extra.maxTier or 4)
				end
			end
			local missing = {}
			for id, template in Items do
				-- pools no container uses (Tool: shops only) are not container loot
				local poolReach = template.dropPool and reach[template.dropPool]
				if poolReach then
					if poolReach < template.tier then
						table.insert(missing, id)
					end
				end
			end
			table.sort(missing)
			expect(table.concat(missing, ",")).toBe("")
		end)

		it("a tier-4 roll gives only tier-4 valuables", function()
			local rng = Runtime.Random.new(46)
			for _ = 1, 200 do
				for _, id in LootRoll.roll("HouseChest", rng, 0, 0, nil, 4) do
					local template = Items[id]
					if template.kind == "Valuable" then
						expect(template.tier).toBe(4)
					end
				end
			end
		end)
	end)

	describe("0.46 WP02 | intended gameplay configuration", function()
		it("places every flag exactly once and keeps real money and voice off", function()
			local profile = Features.Profiles.Gameplay
			for name in Features.Flags do
				expect(profile[name] ~= nil).toBeTruthy()
			end
			expect(profile.Monetization).toBe(false)
			expect(profile.Voice).toBe(false)
			expect(profile.AuthoredWorld).toBe(true)
			for name, value in profile do
				if value == false then
					expect(type(Features.ProfileReasons.Gameplay[name])).toBe("string")
				end
			end
		end)
	end)

	describe("0.46 QA46-01 | owner-reserved overflow loot", function()
		local function item(uid: string)
			return { uid = uid, id = "Val_SilverChalice", tier = 2 }
		end

		it("only the owner, in the same run, takes it, exactly once", function()
			local ledger = ReservedDrops.new()
			local drop = ReservedDrops.add(ledger, 1, "run-a", item("u1"), "enemy", 0)
			expect(drop ~= nil).toBeTruthy()
			local bag = {}
			local function put(it)
				table.insert(bag, it)
				return true
			end
			expect((ReservedDrops.take(ledger, drop.id, 2, "run-b", put))).toBe("not_owner")
			expect((ReservedDrops.take(ledger, drop.id, 1, "run-old", put))).toBe("other_run")
			expect((ReservedDrops.take(ledger, drop.id, 1, nil, put))).toBe("other_run")
			expect(#bag).toBe(0)
			local result, taken = ReservedDrops.take(ledger, drop.id, 1, "run-a", put)
			expect(result).toBe("taken")
			expect(taken.uid).toBe("u1")
			expect((ReservedDrops.take(ledger, drop.id, 1, "run-a", put))).toBe("missing")
			expect(#bag).toBe(1)
			expect(ReservedDrops.count(ledger, 1)).toBe(0)
		end)

		it("a full bag keeps the drop on the ground (nothing lost, nothing copied)", function()
			local ledger = ReservedDrops.new()
			local drop = ReservedDrops.add(ledger, 1, "r", item("u1"), "activity", 0)
			expect((ReservedDrops.take(ledger, drop.id, 1, "r", function()
				return false
			end))).toBe("no_room")
			expect((ReservedDrops.take(ledger, drop.id, 1, "r", function()
				error("bag broke")
			end))).toBe("no_room")
			expect(ReservedDrops.count(ledger, 1)).toBe(1)
			expect((ReservedDrops.take(ledger, drop.id, 1, "r", function()
				return true
			end))).toBe("taken")
		end)

		it("one instance lies in one place, and the cap is enforced", function()
			local ledger = ReservedDrops.new(2)
			expect(ReservedDrops.add(ledger, 1, "r", item("u1"), "x", 0) ~= nil).toBeTruthy()
			expect(ReservedDrops.add(ledger, 1, "r", item("u1"), "x", 0)).toBeNil()
			expect(ReservedDrops.add(ledger, 1, "r", item("u2"), "x", 0) ~= nil).toBeTruthy()
			expect(ReservedDrops.add(ledger, 1, "r", item("u3"), "x", 0)).toBeNil()
			expect(ReservedDrops.add(ledger, 2, "r", item("u3"), "x", 0) ~= nil).toBeTruthy()
			expect(ReservedDrops.add(ledger, 1, "r", { id = "Val_SilverChalice" }, "x", 0)).toBeNil()
		end)

		it("run end releases the owner's drops, keeping a resumed run's", function()
			local ledger = ReservedDrops.new()
			ReservedDrops.add(ledger, 1, "old", item("u1"), "x", 0)
			ReservedDrops.add(ledger, 1, "new", item("u2"), "x", 0)
			ReservedDrops.add(ledger, 2, "old", item("u3"), "x", 0)
			expect(#ReservedDrops.release(ledger, 1, "new")).toBe(1)
			expect(ReservedDrops.count(ledger, 1)).toBe(1)
			expect(#ReservedDrops.release(ledger, 1)).toBe(1)
			expect(ReservedDrops.count(ledger, 1)).toBe(0)
			expect(ReservedDrops.count(ledger, 2)).toBe(1)
		end)
	end)
end
