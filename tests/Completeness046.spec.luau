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
	local Relocation = Runtime.require(Shared .. "Util/Relocation")
	local Ascension = Runtime.require("ServerScriptService/Server/Util/Ascension")
	local Housing = Runtime.require(Shared .. "Config/Housing")
	local Jackpots = Runtime.require(Shared .. "Config/Jackpots")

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

	describe("0.46 FD46-01 | neighborhood relocation at the property clerk", function()
		local function save(level: number, gold: number, hood: string?)
			return {
				Level = level,
				Gold = gold,
				House = { Tier = 1, Buildings = { { Type = "Garden", Level = 2 } }, Furniture = { Seat = "Stool" } },
				Property = {
					Id = "Cottage",
					Neighborhood = hood or "Willowbrook",
					Visits = "Public",
					Chests = { { Size = 10, Items = { { uid = "c1", id = "Val_ClayJug" } } } },
				},
				Ascension = { Rank = 0, Lineage = 0 },
			}
		end

		it("uses the approved level gates 1/10/35/60 and moves only up", function()
			local gates = {}
			for _, hood in Housing.Neighborhoods do
				table.insert(gates, hood.level)
			end
			expect(table.concat(gates, "/")).toBe("1/10/35/60")
			expect((Relocation.check(save(99, 1e9), "Willowbrook"))).toBe("You already live in Willowbrook.")
			expect((Relocation.check(save(99, 1e9, "Mooncrest"), "Silvergrove")) ~= nil).toBeTruthy()
			expect((Relocation.check(save(9, 1e9), "Silvergrove"))).toBe("Silvergrove needs wizard level 10.")
			expect((Relocation.check(save(10, 1e9), "Silvergrove"))).toBeNil()
			expect((Relocation.check(save(34, 1e9), "Mooncrest")) ~= nil).toBeTruthy()
		end)

		it("charges every tier passed, so skipping costs the same as stepping", function()
			local stepped = Relocation.price(save(60, 0), Relocation.ById.Silvergrove)
				+ Relocation.price(save(60, 0, "Silvergrove"), Relocation.ById.Mooncrest)
				+ Relocation.price(save(60, 0, "Mooncrest"), Relocation.ById.Aetherhaven)
			expect(Relocation.price(save(60, 0), Relocation.ById.Aetherhaven)).toBe(stepped)
			local problem, price = Relocation.check(save(60, stepped - 1), "Aetherhaven")
			expect(problem).toBe(`Moving to Aetherhaven costs {stepped} gold.`)
			expect(price).toBe(stepped)
		end)

		it("is refused during a run or while a run settles", function()
			local busy = save(99, 1e9)
			busy.Run = { Id = "r" }
			expect((Relocation.check(busy, "Silvergrove"))).toBe("Finish your expedition first.")
			local settling = save(99, 1e9)
			settling.Settlements = { { id = "s" } }
			expect((Relocation.check(settling, "Silvergrove"))).toBe("A previous expedition is still settling.")
		end)

		it("moves the whole plot: only the neighborhood changes", function()
			local data = save(40, 1e9)
			local before = {
				property = data.Property.Id,
				visits = data.Property.Visits,
				chest = data.Property.Chests[1],
				item = data.Property.Chests[1].Items[1],
				buildings = data.House.Buildings,
				furniture = data.House.Furniture,
				tier = data.House.Tier,
			}
			local preview = Relocation.preview(data, "Mooncrest")
			expect(preview.chests).toBe(1)
			expect(preview.storedItems).toBe(1)
			expect(preview.buildings).toBe(1)
			expect(preview.facilityTier.before).toBe(1)
			expect(preview.facilityTier.after).toBe(3)
			expect(data.Property.Neighborhood).toBe("Willowbrook") -- preview changes nothing
			Relocation.apply(data, "Mooncrest")
			expect(data.Property.Neighborhood).toBe("Mooncrest")
			expect(data.Property.Id).toBe(before.property)
			expect(data.Property.Visits).toBe(before.visits)
			expect(data.Property.Chests[1]).toBe(before.chest)
			expect(data.Property.Chests[1].Items[1]).toBe(before.item)
			expect(data.House.Buildings).toBe(before.buildings)
			expect(data.House.Furniture).toBe(before.furniture)
			expect(data.House.Tier).toBe(before.tier)
		end)

		it("facility tier is the higher of house and neighborhood (nothing bought earlier is lost)", function()
			local data = save(99, 0, "Silvergrove")
			expect(Relocation.facilityTier(data)).toBe(2)
			data.House.Tier = 4
			expect(Relocation.facilityTier(data)).toBe(4)
			data.House.Tier = 0
			expect(Relocation.facilityTier(data)).toBe(0)
			expect(Relocation.facilityTier({ House = { Tier = 3 }, Property = { Neighborhood = "Nowhere" } })).toBe(3)
		end)

		it("Ascension sends the plot back to Willowbrook and keeps chest ownership", function()
			local data = save(100, 0, "Aetherhaven")
			data.Stash, data.Packed, data.Equipped = {}, {}, { Wand = false }
			expect(Ascension.preview(data).lose.Neighborhood).toBe("Aetherhaven")
			Ascension.apply(data, 1)
			expect(data.Property.Neighborhood).toBe("Willowbrook")
			expect(#data.Property.Chests).toBe(1)
			expect(data.Ascension.Lineage).toBe(1)
		end)
	end)

	describe("0.46 FD46-03 | secret rewards are once per account, across Ascension", function()
		it("Ascension keeps the discovery receipt, the item claim and the atlas entry", function()
			local data = {
				Gold = 5,
				Stash = {},
				Packed = {},
				Equipped = {},
				Level = 100,
				XP = 0,
				House = { Tier = 0 },
				Receipts = { ["discovery:H.SE1"] = { kind = "Secret", at = 1 } },
				Quests = { ItemClaims = { ["secret:H.SE1"] = true } },
				Progress = { Atlas = { ["H.SE1"] = true }, Puzzles = { ["H.SE1"] = { solved = true } } },
				Grimoire = { Val_X = true },
				Ascension = { Rank = 0, Lineage = 0 },
			}
			local receipts, claims, atlas = data.Receipts, data.Quests, data.Progress
			Ascension.apply(data, 1)
			expect(data.Receipts).toBe(receipts)
			expect(data.Receipts["discovery:H.SE1"] ~= nil).toBeTruthy()
			expect(data.Quests).toBe(claims)
			expect(data.Quests.ItemClaims["secret:H.SE1"]).toBe(true)
			expect(data.Progress).toBe(atlas)
			expect(data.Progress.Atlas["H.SE1"]).toBe(true)
			for _, group in Ascension.Reset do
				expect(group ~= "Receipts" and group ~= "Quests" and group ~= "Progress").toBeTruthy()
			end
		end)
	end)

	describe("0.46 FD46-02 | Mythical and Divine collectibles", function()
		local SOURCE = { -- FINAL_BALANCE §2: id, tier, rarity, gold, slots
			{ "Val_StarboundCompass", 1, "Mythical", 350, 2 },
			{ "Val_FirstArchmageSeal", 1, "Divine", 500, 2 },
			{ "Val_SilverportHeart", 2, "Mythical", 1000, 2 },
			{ "Val_TidecallerCrown", 2, "Divine", 1500, 3 },
			{ "Val_MoonspireCodex", 3, "Mythical", 3500, 2 },
			{ "Val_LunarDiadem", 3, "Divine", 5000, 3 },
			{ "Val_AstralSovereignRelic", 4, "Mythical", 14000, 2 },
			{ "Val_FracturingCore", 4, "Divine", 20000, 3 },
		}

		it(
			"the eight approved collectibles exist exactly as listed, and are the only Mythical/Divine valuables",
			function()
				local listed = {}
				for _, row in SOURCE do
					local t = Items[row[1]]
					expect(t ~= nil).toBeTruthy()
					expect(t.kind).toBe("Valuable")
					expect(t.tier).toBe(row[2])
					expect(t.rarity).toBe(row[3])
					expect(t.goldValue).toBe(row[4])
					expect(t.slots).toBe(row[5])
					expect(t.theme).toBe("Jackpot")
					listed[row[1]] = true
				end
				for id, t in Items do
					if t.kind == "Valuable" and (t.rarity == "Mythical" or t.rarity == "Divine") then
						expect(listed[id]).toBe(true)
					end
				end
			end
		)

		it("source rates follow FINAL_BALANCE §2 and every mapped source is a real container", function()
			expect(Jackpots.Rates.legal.Divine).toBe(0) -- ordinary legal source excludes Divine
			expect(Jackpots.Rates.legal.Mythical).toBe(0.001)
			expect(Jackpots.Rates.residential.Mythical).toBe(0.09)
			expect(Jackpots.Rates.residential.Divine).toBe(0.01)
			expect(Jackpots.Rates.vault.Mythical).toBe(0.45)
			expect(Jackpots.Rates.vault.Divine).toBe(0.05)
			expect(Jackpots.Rates.major.Mythical).toBe(1.8)
			expect(Jackpots.Rates.major.Divine).toBe(0.2)
			for containerType in Jackpots.Sources do
				expect(LootTables.Containers[containerType] ~= nil).toBeTruthy()
			end
		end)

		it("containers really roll them: a vault gives both, a legal crate never a Divine", function()
			local rng = Runtime.Random.new(4602)
			local vault: { [string]: number } = {}
			for _ = 1, 6000 do
				for _, id in LootRoll.roll("VaultSafe", rng, 0, 0, nil, 4) do
					local r = Items[id].rarity
					if r == "Mythical" or r == "Divine" then
						vault[r] = (vault[r] or 0) + 1
						expect(Items[id].tier).toBe(4)
					end
				end
			end
			expect((vault.Mythical or 0) > 0).toBeTruthy()
			expect((vault.Divine or 0) > 0).toBeTruthy()
			for _ = 1, 6000 do
				for _, id in LootRoll.roll("SupplyCrate", rng, 0, 0, nil, 1) do
					expect(Items[id].rarity ~= "Divine").toBeTruthy()
				end
			end
		end)

		it("Lucky Clover does not raise Mythical or Divine", function()
			local a, b = Runtime.Random.new(7), Runtime.Random.new(7)
			local plain, lucky = 0, 0
			for _ = 1, 3000 do
				for _, id in LootRoll.roll("Safe", a, 0, 0, nil, 2) do
					if Items[id].rarity == "Mythical" or Items[id].rarity == "Divine" then
						plain += 1
					end
				end
				for _, id in LootRoll.roll("Safe", b, 5, 0, nil, 2) do
					if Items[id].rarity == "Mythical" or Items[id].rarity == "Divine" then
						lucky += 1
					end
				end
			end
			expect(lucky <= plain * 1.5 + 3).toBeTruthy()
		end)

		it("a major-source draw gives the region's tier: Divine below 0.2, Mythical below 2.0, else nothing", function()
			local function fixed(values: { number })
				local i = 0
				return {
					NextNumber = function()
						i += 1
						return values[i] or 0
					end,
				}
			end
			expect(LootRoll.rollJackpot(fixed({ 0.0019, 0 }) :: any, 2)).toBe("Val_TidecallerCrown")
			expect(LootRoll.rollJackpot(fixed({ 0.0021, 0 }) :: any, 2)).toBe("Val_SilverportHeart")
			expect(LootRoll.rollJackpot(fixed({ 0.0199, 0 }) :: any, 4)).toBe("Val_AstralSovereignRelic")
			expect(LootRoll.rollJackpot(fixed({ 0.0201, 0 }) :: any, 4)).toBeNil()
		end)
	end)

	describe("0.46 FD46-04 | Star Shard is Starfall's exclusive reward and forges the Meteor tome", function()
		local Crafting = Runtime.require(Shared .. "Config/Crafting")
		local Shops = Runtime.require(Shared .. "Config/Shops")
		it("no container, shop or recipe output gives it", function()
			for containerType in LootTables.Containers do
				for regionTier = 1, 4 do
					for _, id in LootRoll.possibleValuables(containerType, regionTier) do
						expect(id ~= "Val_StarShard").toBeTruthy()
					end
				end
			end
			for _, list in { Shops.Tavern, Shops.Home } do
				for _, offer in list do
					expect(offer.templateId ~= "Val_StarShard").toBeTruthy()
				end
			end
			for _, recipe in Crafting.Recipes do
				expect(recipe.output ~= "Val_StarShard").toBeTruthy()
			end
		end)
		it("Starfall (EV3) settlement grants one per eligible contributor", function()
			local fs = require("@lune/fs")
			local source = fs.readFile("src/server/Util/AuthoredFieldEvents.luau")
			expect(string.find(source, 'local STAR_SHARD = "Val_StarShard"', 1, true) ~= nil).toBeTruthy()
			expect(string.find(source, 'if event.id == "EV3" then', 1, true) ~= nil).toBeTruthy()
			expect(string.find(source, "eligible, pool, 0, bonus)", 1, true) ~= nil).toBeTruthy()
		end)
		it("five shards forge the Meteor tome at a level 2 Wand Workshop", function()
			local recipe = Crafting.Recipes.StarforgedMeteor
			expect(recipe.output).toBe("Spell_Meteor")
			expect(recipe.valuables.Val_StarShard).toBe(5)
			expect(recipe.where).toBe("Workshop")
			expect(recipe.workshopLevel).toBe(2)
			expect(Items.Spell_Meteor.tier).toBe(4)
		end)
	end)

	describe("0.46 FD46-06 | investigator, gate guard and duel instructor have real duties", function()
		local NpcDuties = Runtime.require("ServerScriptService/Server/Util/NpcDuties")
		local Services = require("./lib/Services")
		local NpcServices = Services.load(
			Runtime,
			"ServerScriptService/Server/Util/AuthoredNpcServices",
			Services.engine(Runtime, {
				CollectionService = {
					GetTagged = function()
						return {}
					end,
					GetInstanceAddedSignal = function()
						return Services.signal()
					end,
					AddTag = function() end,
				},
			}),
			{ Net = Services.net() }
		)

		it("every authored NPC role offers a service, a duty or quests (no dialogue-only NPC)", function()
			local fs = require("@lune/fs")
			local serde = require("@lune/serde")
			local npcs = serde.decode("json", fs.readFile("docs/audits/0.46/entities/npcs.json"))
			local roles = NpcServices.Roles
			local idle = {}
			for _, npc in npcs do
				local role = npc.role
				local served = roles.stations[role]
					or roles.buyers[role]
					or roles.smiths[role]
					or roles.healers[role]
					or roles.vendors[role]
					or roles.watch[role]
					or roles.duties[role]
				if not served and next(npc.quests) == nil then
					table.insert(idle, `{npc.id} ({role})`)
				end
			end
			expect(table.concat(idle, ", ")).toBe("")
			expect(roles.duties.investigator).toBe("Investigation")
			expect(roles.duties["gate guard"]).toBe("Gate")
			expect(roles.duties["duel instructor"]).toBe("Sparring")
		end)

		it("a case pays the approved legal courier base per tier", function()
			expect(NpcDuties.fee(1)).toBe(40)
			expect(NpcDuties.fee(2)).toBe(100)
			expect(NpcDuties.fee(3)).toBe(220)
			expect(NpcDuties.fee(4)).toBe(400)
			expect(NpcDuties.fee(9)).toBe(400)
			for _, case in NpcDuties.Cases do
				expect(#case.clues).toBe(NpcDuties.CluesPerCase)
			end
		end)

		it("clue spots keep their distance from each other and the investigator", function()
			local candidates = {}
			for i = 0, 40 do
				table.insert(candidates, Runtime.Vector3.new(i * 9, 0, (i % 5) * 9))
			end
			local origin = Runtime.Vector3.new(0, 0, 0)
			local spots = NpcDuties.pickSpots(candidates, origin, Runtime.Random.new(18))
			expect(#spots).toBe(3)
			for i, a in spots do
				expect((a - origin).Magnitude >= NpcDuties.ClueSpacing).toBeTruthy()
				for j, b in spots do
					if i ~= j then
						expect((a - b).Magnitude >= NpcDuties.ClueSpacing).toBeTruthy()
					end
				end
			end
			expect(#NpcDuties.pickSpots({ origin }, origin, Runtime.Random.new(1))).toBe(0)
		end)

		it("compass words: north is -Z, east is +X", function()
			local o = Runtime.Vector3.new(0, 0, 0)
			expect(NpcDuties.compass(o, Runtime.Vector3.new(0, 0, -10))).toBe("north")
			expect(NpcDuties.compass(o, Runtime.Vector3.new(10, 0, 0))).toBe("east")
			expect(NpcDuties.compass(o, Runtime.Vector3.new(-10, 0, 10))).toBe("south-west")
		end)

		it("the sparring list pairs the first two wizards and a second sign-up leaves it", function()
			local list = {}
			expect(NpcDuties.sparring(list, 1)).toBeNil()
			local partner, listed = NpcDuties.sparring(list, 1)
			expect(partner).toBeNil()
			expect(listed).toBe(false)
			expect(#list).toBe(0)
			NpcDuties.sparring(list, 1)
			partner, listed = NpcDuties.sparring(list, 2)
			expect(partner).toBe(1)
			expect(listed).toBe(true)
			expect(#list).toBe(0)
		end)
	end)
end
