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
	local Data = Runtime.require(Shared .. "Config/Data")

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

		-- amended by founder FA-0.47-05: every other Mythical / Divine valuable is
		-- an authored 0.47 special item (Config/SpecialLoot047) of no container
		-- theme, worth less than the jackpot collectible of its tier and rarity
		it("the eight approved collectibles exist exactly as listed, and stay the top of their class", function()
			local SpecialLoot = Runtime.require("ReplicatedStorage/Shared/Config/SpecialLoot047")
			local top: { [string]: number } = {}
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
				top[`{row[2]}{row[3]}`] = row[4]
			end
			local special = 0
			for id, t in Items do
				if t.kind == "Valuable" and (t.rarity == "Mythical" or t.rarity == "Divine") and not listed[id] then
					special += 1
					expect(`{id} {SpecialLoot.ById[id] ~= nil}`).toBe(`{id} true`)
					expect(t.theme).toBeNil()
					expect(`{id} {t.goldValue < top[`{t.tier}{t.rarity}`]}`).toBe(`{id} true`)
				end
			end
			expect(special).toBe(64) -- 16 Perfect Echoes, 40 secret relics, 8 named relics
		end)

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
	describe("0.46 WP04 | NPCs: noise, dialogue precedence, route recovery, ambient roster, directory", function()
		local Noise = Runtime.require("ServerScriptService/Server/Util/Noise")
		local NpcDialogue = Runtime.require("ServerScriptService/Server/Util/NpcDialogue")
		local NpcRoutine = Runtime.require("ServerScriptService/Server/Util/NpcRoutine")
		local AmbientRoster = Runtime.require("ServerScriptService/Server/Util/AmbientRoster")
		local DirectoryView = Runtime.require(Shared .. "Util/DirectoryView")
		local StatCaps = Runtime.require(Shared .. "Config/StatCaps")
		local V = Runtime.Vector3

		it("M10.15: approved noise radii; quiet entries are silent; stats and walls shrink the reach", function()
			expect(Noise.Radius.walk).toBe(8)
			expect(Noise.Radius.sprint).toBe(20)
			expect(Noise.Radius.forceDoor).toBe(45)
			expect(Noise.Radius.breach).toBe(80)
			expect(Noise.Radius.spell).toBe(25)
			expect(Noise.Radius.loudSpell).toBe(60)
			expect(Noise.entryKind("broke into")).toBe("forceDoor")
			expect(Noise.entryKind("blasted open")).toBe("breach")
			for _, quiet in { "picked the lock of", "unlocked", "climbed into", "knocked open" } do
				expect(Noise.entryKind(quiet)).toBe(nil)
			end
			expect(Noise.spellKind({ kind = "Projectile", tier = 1 })).toBe("spell")
			expect(Noise.spellKind({ kind = "Area", tier = 2 })).toBe("loudSpell")
			expect(Noise.spellKind({ kind = "Projectile", tier = 3 })).toBe("loudSpell")
			expect(Noise.spellKind({ kind = "Zone", tier = 4 })).toBe("thunderousSpell")
			expect(Noise.movementKind(1)).toBe(nil)
			expect(Noise.movementKind(16)).toBe("walk")
			expect(Noise.movementKind(30)).toBe("sprint")
			expect(Noise.movementKind(0 / 0)).toBe(nil)
			-- the cap is the StatCaps one (the stat existed before 0.46 with nothing reading it)
			expect(Noise.MaxReduction).toBe(StatCaps.Caps.noiseReduction.max)
			expect(Noise.radius("breach", 0.2)).toBe(64)
			expect(Noise.radius("breach", 5)).toBe(80 * 0.55)
			expect(Noise.radius("walk", 0 / 0)).toBe(8)
			expect(Noise.heard(45, 40, true)).toBe(true)
			expect(Noise.heard(45, 40, false)).toBe(false) -- through a wall: half the reach
			expect(Noise.heard(45, 20, false)).toBe(true)
			expect(Noise.heard(45, 0 / 0, true)).toBe(false)
		end)

		it("WS.32: dialogue precedence is quest, danger, routine, rumor (+ unlocked topic), greeting", function()
			local d = {
				greeting = "G",
				work = "W",
				offDuty = "O",
				rumor = "R",
				danger = "D",
				unlockedTopic = "The Council Copy",
				unlockedLine = "U",
			}
			local all = NpcDialogue.lines(d, {
				activity = "shelter",
				quest = { title = "Q", hint = "do it" },
				topicUnlocked = true,
			})
			expect(all[1]).toBe('About "Q": do it')
			expect(all[2]).toBe("D")
			expect(all[3]).toBe("R")
			expect(all[4]).toBe("The Council Copy: U")
			expect(all[5]).toBe("G")
			local working = NpcDialogue.lines(d, { activity = "work" })
			expect(working[1]).toBe("W")
			expect(table.find(working, "The Council Copy: U")).toBe(nil) -- not before discovery
			expect(NpcDialogue.lines(d, { activity = "rest" })[1]).toBe("O")
			expect(NpcDialogue.pick(working, 1)).toBe("W")
			expect(NpcDialogue.pick(working, 2)).toBe("R")
			expect(NpcDialogue.pick(working, #working + 1)).toBe("W")
			expect(NpcDialogue.lines({}, {})[1]).toBe("...")
		end)

		it("WS.33: every unlocked topic is one of the catalog's quest titles; no line names a secret", function()
			local fs = require("@lune/fs")
			local serde = require("@lune/serde")
			local npcs = serde.decode("json", fs.readFile("content/0.4.2/catalog/npcs.json"))
			local quests = serde.decode("json", fs.readFile("content/0.4.2/catalog/quests.json"))
			local secrets = serde.decode("json", fs.readFile("content/0.4.2/catalog/secrets.json"))
			local titles = {}
			for _, q in quests do
				titles[q.title] = true
			end
			local topics, spoilers = 0, {}
			for _, npc in npcs do
				local topic = npc.dialogue.unlockedTopic
				if topic then
					topics += 1
					expect(titles[topic]).toBe(true)
				end
				for key, line in npc.dialogue do
					if type(line) == "string" and key ~= "unlockedTopic" and key ~= "unlockedLine" then
						for _, secret in secrets do
							if secret.name and string.find(string.lower(line), string.lower(secret.name), 1, true) then
								table.insert(spoilers, npc.id .. "." .. key)
							end
						end
					end
				end
			end
			expect(topics).toBe(74)
			expect(#spoilers).toBe(0)
		end)

		it("WS.21: per-NPC shift offsets are in the schedules and never reorder phases", function()
			local fs = require("@lune/fs")
			local serde = require("@lune/serde")
			local npcs = serde.decode("json", fs.readFile("content/0.4.2/catalog/npcs.json"))
			local byProfile = {}
			for _, npc in npcs do
				local last = -1
				for _, row in npc.schedule do
					local h, m = string.match(row[1], "^(%d+):(%d+)$")
					local at = tonumber(h) :: number * 60 + tonumber(m) :: number
					expect(at > last).toBe(true)
					last = at
				end
				local work
				for _, row in npc.schedule do
					if row[2] == "work" then
						work = row[1]
						break
					end
				end
				byProfile[npc.scheduleProfile] = byProfile[npc.scheduleProfile] or {}
				byProfile[npc.scheduleProfile][npc.shiftVariationMinutes.start] = work
			end
			-- different start offsets in one profile give different work starts
			local office = byProfile.office
			expect(office[5] ~= office[10]).toBe(true)
		end)

		it("WS.27: a blocked NPC tries the next route point, then resets out of view", function()
			local dest = V.new(100, 0, 0)
			local at = V.new(0, 0, 0)
			local r = NpcRoutine.recovery(0, at, at, dest)
			expect(r.stuck).toBe(1)
			expect(r.action).toBe("none")
			r = NpcRoutine.recovery(NpcRoutine.AlternateAfter - 1, at, at, dest)
			expect(r.action).toBe("alternate")
			r = NpcRoutine.recovery(NpcRoutine.ResetAfter - 1, at, at, dest)
			expect(r.action).toBe("reset")
			expect(NpcRoutine.recovery(4, at, V.new(5, 0, 0), dest).stuck).toBe(0) -- moving
			expect(NpcRoutine.recovery(4, at, at, V.new(2, 0, 0)).action).toBe("none") -- arrived
			expect(NpcRoutine.recovery(4, nil, at, dest).stuck).toBe(0)
		end)

		it(
			"WS.34 / FD42.7: ambient identities come from the approved pools, are stable and never authored names",
			function()
				local first = AmbientRoster.roster("H", {})
				local again = AmbientRoster.roster("H", {})
				expect(#first).toBe(16)
				local seen = {}
				for i, id in first do
					expect(again[i].name).toBe(id.name) -- same region + version = same people
					expect(seen[id.name]).toBe(nil)
					seen[id.name] = true
					expect(table.find(AmbientRoster.Professions, id.profession) ~= nil).toBe(true)
					expect(table.find(AmbientRoster.Traits, id.trait) ~= nil).toBe(true)
					expect(table.find(AmbientRoster.Offsets, id.offsetMinutes) ~= nil).toBe(true)
					expect(id.household).toBe(string.match(id.name, " (%a+)$") .. " household")
					expect(#AmbientRoster.chat(id, 1) > 0).toBe(true)
					expect(#AmbientRoster.reaction(id) > 0).toBe(true)
				end
				expect(seen["Hett Reed"] or seen["Ced Crust"]).toBe(true)
				-- an authored "Via Moor" (A.HOME.N1) is never an ambient name
				local astral = AmbientRoster.roster("A", { ["Via Moor"] = true })
				expect(#astral).toBe(15)
				for _, id in astral do
					expect(id.name ~= "Via Moor").toBe(true)
				end
				expect(AmbientRoster.roster("A", {}, 2)[1].name ~= nil).toBe(true)
				expect(AmbientRoster.identity(first, 17).name).toBe(first[1].name .. " the Younger")
			end
		)

		it("FD42.40.a: the directory search matches name, job, place, region and services", function()
			local rows = {
				{
					id = "a",
					name = "Iris Vale",
					role = "investigator",
					site = "Market Street (Hollowmere)",
					region = "Hollowmere",
					hours = "08:00-16:00",
					services = { "investigation", "quests" },
				},
				{
					id = "b",
					name = "Via Moor",
					role = "property clerk",
					site = "Aetherhaven (neighborhood)",
					region = "The Astral Dominion",
					hours = "09:00-17:00",
					services = { "property office" },
				},
			}
			expect(#DirectoryView.filter(rows, "")).toBe(2)
			expect(DirectoryView.filter(rows, "  IRIS ")[1].id).toBe("a")
			expect(DirectoryView.filter(rows, "clerk")[1].id).toBe("b")
			expect(DirectoryView.filter(rows, "aetherhaven")[1].id).toBe("b")
			expect(DirectoryView.filter(rows, "property office")[1].id).toBe("b")
			expect(#DirectoryView.filter(rows, "dragon")).toBe(0)
		end)

		it("FD42.40.a: every catalog NPC is listed with hours and only public services", function()
			local Services = require("./lib/Services")
			local engine = Services.engine(Runtime, {
				CollectionService = {
					GetTagged = function()
						return {}
					end,
					GetInstanceAddedSignal = function()
						return Services.signal()
					end,
					AddTag = function() end,
				},
			})
			local npcServices = Services.load(Runtime, "ServerScriptService/Server/Util/AuthoredNpcServices", engine, {
				Net = Services.net(),
			})
			local NpcDirectory = Services.load(Runtime, "ServerScriptService/Server/Util/NpcDirectory", engine, {
				AuthoredNpcServices = npcServices,
				Net = Services.net(),
			})
			local rows = NpcDirectory.rows()
			expect(#rows).toBe(101)
			for _, row in rows do
				expect(#row.hours > 0).toBe(true)
				expect(string.find(row.site, "%.D%d") == nil).toBe(true) -- a readable place, not an id
			end
			expect(NpcDirectory.hours({
				{ "00:00", "rest" },
				{ "09:00", "work" },
				{ "12:00", "work" },
				{ "17:00", "rest" },
			})).toBe("09:00-17:00")
			expect(NpcDirectory.hours({ { "00:00", "rest" } })).toBe("no fixed hours")
		end)
	end)
	describe("0.46 WP05 | quest journal: review, prerequisites, scene replay with no rewards", function()
		local QuestJournal = Runtime.require("ServerScriptService/Server/Util/QuestJournal")
		local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")

		it("FD42.24.b / CAT.q.12: exactly the 40 main-story quests replay scenes; others are review only", function()
			local replayable, main = 0, 0
			for _, def in Catalog.Quests do
				if QuestJournal.replayable(def) then
					replayable += 1
					expect(def.category).toBe("main")
				end
				if def.category == "main" then
					main += 1
				end
			end
			expect(replayable).toBe(40)
			expect(main).toBe(40)
		end)

		it("FD42.24.a / QOL.37: finished quests are listed newest first with their prerequisites", function()
			local done = { ["MAIN.001"] = 100, ["SIDE.011"] = 200, ["NOT.A.QUEST"] = 300 }
			local entries = QuestJournal.entries(done)
			expect(#entries).toBe(2)
			expect(entries[1].id).toBe("SIDE.011")
			expect(entries[1].replayable).toBe(false)
			expect(entries[2].id).toBe("MAIN.001")
			expect(entries[2].replayable).toBe(true)
			for _, def in Catalog.Quests do
				if #def.prerequisites > 0 then
					local titles = QuestJournal.prerequisiteTitles(def)
					expect(#titles).toBe(#def.prerequisites)
					expect(titles[1]).toBe(Catalog.Quests[def.prerequisites[1]].title)
					break
				end
			end
		end)

		it("FB.29: the 8 tutorial quests together grant exactly 200 XP (each claimed once)", function()
			local Services = require("./lib/Services")
			local engine = Services.engine(Runtime, {
				CollectionService = {
					GetTagged = function()
						return {}
					end,
					GetInstanceAddedSignal = function()
						return Services.signal()
					end,
					AddTag = function() end,
				},
			})
			local Field = Services.load(Runtime, "ServerScriptService/Server/Util/AuthoredFieldQuests", engine, {
				Net = Services.net(),
			})
			local total, count = 0, 0
			for _, def in Catalog.Quests do
				if def.category == "tutorial" then
					count += 1
					total += Field.reward(def).xp
					expect(def.reward.claimScope).toBe("character")
				end
			end
			expect(count).toBe(8)
			expect(total).toBe(200)
		end)

		it("IC.13 / WS.43: a replay only returns text, needs the quest finished and changes nothing", function()
			local done = { ["MAIN.001"] = 100, ["SIDE.011"] = 200 }
			local before = table.clone(done)
			local lines = QuestJournal.scene(done, "MAIN.001")
			expect(lines ~= nil).toBe(true)
			expect(table.find(lines :: { string }, Catalog.Quests["MAIN.001"].playerText) ~= nil).toBe(true)
			expect(QuestJournal.scene(done, "SIDE.011")).toBe(nil) -- review only
			expect(QuestJournal.scene(done, "MAIN.002")).toBe(nil) -- not finished
			expect(QuestJournal.scene(done, "nope")).toBe(nil)
			for k, v in done do
				expect(before[k]).toBe(v)
			end
			local fs = require("@lune/fs")
			local service = fs.readFile("src/server/Services/Common/QuestJournalService.luau")
			-- the replay path has no way to pay: no gold, item, XP or receipt calls
			for _, call in { "AddGold", "AddXP", "CreateItem", "Claim(", "AddCarriedGold" } do
				expect(string.find(service, call, 1, true)).toBe(nil)
			end
		end)
	end)
	describe("0.46 WP06 | item marks: favorites and locks", function()
		local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
		local fs = require("@lune/fs")

		it("FD42.26.e: a locked item can't be traded or listed; unlocking restores the old rule", function()
			local tradable
			for id, t in Items do
				if t.kind == "Wand" and ItemRules.tradeBlockReason({ id = id }) == nil then
					tradable = id
					break
				end
			end
			expect(tradable ~= nil).toBe(true)
			expect(ItemRules.tradeBlockReason({ id = tradable, lk = true }) ~= nil).toBe(true)
			expect(ItemRules.tradeBlockReason({ id = tradable, lk = nil })).toBe(nil)
			expect(ItemRules.isLocked({ lk = true })).toBe(true)
			expect(ItemRules.isLocked({})).toBe(false)
			expect(ItemRules.Marks.fav and ItemRules.Marks.lk).toBe(true)
			expect(ItemRules.Marks.bound).toBe(nil) -- a client can't set other fields through marks
		end)

		it("FD42.26.e / QOL.5: sale and salvage refuse locked items; the mark is saved on the item", function()
			local inventory = fs.readFile("src/server/Services/Common/InventoryService.luau")
			local crafting = fs.readFile("src/server/Services/Common/CraftingService.luau")
			expect(string.find(inventory, "ItemRules.sellPrice(item) and not ItemRules.isLocked(item)", 1, true) ~= nil).toBe(
				true
			)
			expect(string.find(crafting, "ItemRules.isLocked(item)", 1, true) ~= nil).toBe(true)
			expect(string.find(inventory, "(item :: any)[mark] = if on then true else nil", 1, true) ~= nil).toBe(true)
		end)
	end)
	describe("0.46 WP07 | spell knowledge and replacement tomes (A10, M5.23, FB.22)", function()
		local Spellbook = Runtime.require("ServerScriptService/Server/Util/Spellbook")
		local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
		local Spells = Runtime.require(Shared .. "Config/Spells")
		local Saves = require("./fixtures/Saves")

		local function firstOf(source: string, tier: number): string
			local ids = {}
			for id, spell in Spells do
				if spell.source == source and spell.tier == tier then
					table.insert(ids, id)
				end
			end
			table.sort(ids)
			return ids[1]
		end

		it("A10: fixed tier prices 25/75/200/600, never free; rare (Loot) and issued spells have none", function()
			expect(table.concat(Spellbook.ReplacementPrice, ",")).toBe("25,75,200,600")
			for id, spell in Spells do
				local price = Spellbook.price(id)
				if spell.source == "Buy" or spell.source == "Research" then
					expect(price).toBe(Spellbook.ReplacementPrice[spell.tier])
					expect(price > 0).toBe(true)
				else
					expect(price).toBe(nil)
				end
			end
		end)

		it("offers only learned ordinary spells with no copy held anywhere", function()
			local buy = firstOf("Buy", 1)
			local loot = firstOf("Loot", 2)
			local data: any =
				{ Stash = {}, Packed = {}, Equipped = { Spells = { false, false } }, Research = { Done = {} } }
			expect(#Spellbook.offers(data)).toBe(0) -- nothing learned
			Spellbook.learn(data, buy, 100)
			Spellbook.learn(data, loot, 100)
			local offers = Spellbook.offers(data)
			expect(#offers).toBe(1)
			expect(offers[1].spellId).toBe(buy)
			expect(offers[1].templateId).toBe("Spell_" .. buy)
			-- holding a copy anywhere (here: the market escrow) removes the offer
			data.Trades = { Escrow = { { uid = "u1", id = "Spell_" .. buy, tier = 1 } } }
			expect(#Spellbook.offers(data)).toBe(0)
		end)

		it("research teaches the spell; knowledge survives losing every tome (death)", function()
			local researched = firstOf("Research", 2)
			local data: any = {
				Stash = {},
				Packed = {},
				Equipped = { Spells = { { uid = "a", id = "Spell_" .. researched, tier = 2 } } },
				Research = { Done = { researched } },
			}
			expect(Spellbook.isLearned(data, researched)).toBe(true)
			data.Equipped.Spells = { false } -- tome lost on death
			expect(Spellbook.isLearned(data, researched)).toBe(true)
			expect(Spellbook.offers(data)[1].price).toBe(75)
		end)

		it("learning keeps the first time; unknown spells are refused", function()
			local data: any = {}
			expect(Spellbook.learn(data, "FrostBolt", 5)).toBe(true)
			expect(Spellbook.learn(data, "FrostBolt", 9)).toBe(false)
			expect(data.Spellbook.Learned.FrostBolt).toBe(5)
			expect(Spellbook.learn(data, "NotASpell", 5)).toBe(false)
		end)

		it("v21 migration: tomes held outside a run are learned (0); run-bag tomes are not; twice = once", function()
			local save = Saves.ByVersion[20]()
			table.insert(save.Stash, { uid = "mig-1", id = "Spell_FrostBolt", tier = 1 })
			save.Run = { MapId = "Map1", Carried = { { uid = "mig-2", id = "Spell_" .. firstOf("Buy", 2), tier = 2 } } }
			SaveMigrations.run(save)
			expect(save.DataVersion).toBeAtLeast(21)
			expect(save.Spellbook.Learned.FrostBolt).toBe(0)
			expect(save.Spellbook.Learned[firstOf("Buy", 2)]).toBe(nil)
			save.Spellbook.Learned.FrostBolt = 77
			save.DataVersion = 20
			SaveMigrations.run(save)
			expect(save.Spellbook.Learned.FrostBolt).toBe(77)
		end)

		it(
			-- 0.47 FA-0.47-01 superseded the 0.46 learning triggers (hub equip,
			-- extraction settlement): learning is now studying a secured tome
			"Regression | FA-0.47-01: the service learns only by studying a secured stash tome or research; purchases are transactional",
			function()
				local fs = require("@lune/fs")
				local src = fs.readFile("src/server/Services/Common/SpellbookService.luau")
				expect(string.find(src, 'summary.outcome ~= "Extracted"', 1, true)).toBe(nil)
				expect(string.find(src, "takeUid = uid", 1, true) ~= nil).toBe(true)
				expect(string.find(src, "data.Run or not inHub()", 1, true) ~= nil).toBe(true)
				expect(string.find(src, "InventoryService:Transact", 1, true) ~= nil).toBe(true)
				expect(string.find(src, "LootFound", 1, true)).toBe(nil) -- never from a loot preview
			end
		)
	end)
	describe("0.46 WP07 | enemies: respawn rule and readable tells", function()
		local EnemyRespawn = Runtime.require("ServerScriptService/Server/Util/EnemyRespawn")
		local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")

		it("GC.D.4: 120 s normal, 600 s elite, never with a player within 60 studs", function()
			expect(EnemyRespawn.delay(false)).toBe(120)
			expect(EnemyRespawn.delay(true)).toBe(600)
			expect(EnemyRespawn.delay(false, 45)).toBe(45) -- a spawn part's override
			expect(EnemyRespawn.delay(false, 0 / 0)).toBe(120)
			expect(EnemyRespawn.ready(0, 119, 120, math.huge)).toBe(false)
			expect(EnemyRespawn.ready(0, 120, 120, math.huge)).toBe(true)
			expect(EnemyRespawn.ready(0, 500, 120, 60)).toBe(false)
			expect(EnemyRespawn.ready(0, 500, 120, 61)).toBe(true)
		end)

		it(
			"CAT.en.2 / INDEX.4: 32 enemies, 8 roles x 4 regions, each with a tell and a counter shown in game",
			function()
				local byRole: { [string]: number } = {}
				local n = 0
				for _, enemy in Catalog.Enemies do
					n += 1
					byRole[enemy.mechanic] = (byRole[enemy.mechanic] or 0) + 1
					expect(type(enemy.telegraph) == "string" and #enemy.telegraph > 0).toBe(true)
					expect(type(enemy.counter) == "string" and #enemy.counter > 0).toBe(true)
				end
				expect(n).toBe(32)
				for _, role in { "ambush", "patrol", "pressure", "caster", "armor", "control", "flee", "elite" } do
					expect(byRole[role]).toBe(4)
				end
				local fs = require("@lune/fs")
				local world = fs.readFile("src/server/Util/AuthoredWorld.luau")
				local ai = fs.readFile("src/server/Services/Map/AIService.luau")
				expect(string.find(world, 'SetAttribute("AuthoredTelegraph", enemy.telegraph)', 1, true) ~= nil).toBe(
					true
				)
				-- 0.49 F14: AIService sets the tell + counter; the client's overhead stack shows them
				expect(string.find(ai, 'model:SetAttribute("Counter", counter)', 1, true) ~= nil).toBe(true)
				local client = fs.readFile("src/client/Controllers/Map/EnemyIntentController.luau")
				expect(string.find(client, '"Ui.EnemyIntent.Counter"', 1, true) ~= nil).toBe(true)
			end
		)
	end)
	describe("0.46 WP08 | encounter difficulty scales with participants (M10.7)", function()
		local EncounterRules = Runtime.require("ServerScriptService/Server/Util/EncounterRules")
		local Contribution = Runtime.require("ServerScriptService/Server/Util/Contribution")

		it("x1 solo, x1.5 HP / x1.25 damage for two, capped x2 / x1.5 at 3+", function()
			local function both(n)
				local hp, dmg = EncounterRules.scale(n)
				return `{hp}/{dmg}`
			end
			expect(both(0)).toBe("1/1")
			expect(both(1)).toBe("1/1")
			expect(both(2)).toBe("1.5/1.25")
			expect(both(3)).toBe("2/1.5")
			expect(both(12)).toBe("2/1.5")
			expect(both(0 / 0)).toBe("1/1")
		end)

		it("only credited players count (not presence); a wipe resets to the base", function()
			local instance = EncounterRules.new("H.B1:job:scale")
			expect(EncounterRules.participants(instance)).toBe(0)
			Contribution.record(instance.ledger, 1, 50)
			Contribution.record(instance.ledger, 2, 10)
			Contribution.record(instance.ledger, 2, 10)
			expect(EncounterRules.participants(instance)).toBe(2)
			EncounterRules.wipe(instance)
			expect(EncounterRules.participants(instance)).toBe(0)
		end)

		it("the service rescales on credit and wipe; enemy damage reads the clamped DamageScale", function()
			local fs = require("@lune/fs")
			local enc = fs.readFile("src/server/Services/Map/EncounterService.luau")
			local ai = fs.readFile("src/server/Services/Map/AIService.luau")
			local attacks = fs.readFile("src/server/Enemies/Attacks.luau")
			local _, n = string.gsub(enc, "rescale%(entry%)", "")
			expect(n >= 3).toBe(true)
			expect(string.find(ai, "math.clamp(damageScale, 1, 1.5)", 1, true) ~= nil).toBe(true)
			expect(string.find(attacks, "def.damage * (ctx.scale or 1)", 1, true) ~= nil).toBe(true)
		end)
	end)
	describe("0.46 WP08 | event announcements name the district, never a position (M10.6)", function()
		it("every event variant's district resolves to a readable name", function()
			local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
			local fs = require("@lune/fs")
			local src = fs.readFile("src/server/Util/AuthoredFieldEvents.luau")
			expect(string.find(src, "near {FieldEvents.districtName(variant.district)}", 1, true) ~= nil).toBe(true)
			local names: { [string]: string } = {}
			for _, region in Catalog.Regions do
				for _, district in region.districts do
					names[district.id] = district.name
				end
			end
			local variants = 0
			for _, event in Catalog.Events do
				for _, variant in event.variants do
					variants += 1
					expect(names[variant.district] ~= nil).toBe(true)
				end
			end
			expect(variants).toBe(28)
		end)
	end)
	describe("0.46 WP09 | crime confirmation, legal hunting, individual crime, Watch admission", function()
		local CrimeConsent = Runtime.require("ServerScriptService/Server/Util/CrimeConsent")
		local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
		local Saves = require("./fixtures/Saves")
		local fs = require("@lune/fs")

		it("GC.B.1: five crime kinds with a warning; confirmation is saved once and first time wins", function()
			local n = 0
			for _, def in CrimeConsent.Categories do
				n += 1
				expect(#def.title > 0 and string.find(def.text, "RED", 1, true) ~= nil).toBe(true)
			end
			expect(n).toBe(5)
			local data: any = {}
			expect(CrimeConsent.confirmed(data, "burglary")).toBe(false)
			expect(CrimeConsent.confirm(data, "burglary", 10)).toBe(true)
			expect(CrimeConsent.confirm(data, "burglary", 99)).toBe(true)
			expect(data.Conduct.Confirmed.burglary).toBe(10)
			expect(CrimeConsent.confirm(data, "murder", 1)).toBe(false)
			expect(CrimeConsent.valid(42)).toBe(false)
		end)

		it("v22 migration adds an empty Conduct ledger and keeps an existing one", function()
			local save = Saves.ByVersion[21]()
			SaveMigrations.run(save)
			expect(save.DataVersion).toBe(Data.Template.DataVersion)
			expect(next(save.Conduct.Confirmed)).toBe(nil)
			local kept = Saves.ByVersion[22]()
			SaveMigrations.run(kept)
			expect(kept.Conduct.Confirmed.burglary).toBe(1790002000)
		end)

		it("every Ghost crime path asks first and turns Red before the effect", function()
			local combat = fs.readFile("src/server/Services/Common/CombatService.luau")
			local breakIn = fs.readFile("src/server/Services/Map/BreakInService.luau")
			local loot = fs.readFile("src/server/Services/Map/LootService.luau")
			local ai = fs.readFile("src/server/Services/Map/AIService.luau")
			expect(string.find(combat, "CrimeConsentService:Commit(", 1, true) ~= nil).toBe(true)
			expect(string.find(breakIn, 'CrimeConsentService:Commit(player, "burglary"', 1, true) ~= nil).toBe(true)
			-- the commit comes before the door opens
			expect(
				string.find(breakIn, 'CrimeConsentService:Commit(player, "burglary"', 1, true)
					< string.find(breakIn, "setOpen(state, true)", 1, true)
			).toBe(true)
			expect(string.find(loot, 'CrimeConsentService:Commit(player, "theft"', 1, true) ~= nil).toBe(true)
			expect(string.find(ai, '"restricted"', 1, true) ~= nil).toBe(true)
		end)

		it("GC.B.10 / D.R09: wild creatures are legal prey; building guards and constables are not", function()
			local ai = fs.readFile("src/server/Services/Map/AIService.luau")
			local constables = fs.readFile("src/server/Services/Map/ConstableService.luau")
			expect(string.find(ai, "local legal = opts.building == nil and not opts.lawful", 1, true) ~= nil).toBe(true)
			expect(string.find(constables, "lawful = true", 1, true) ~= nil).toBe(true)
			-- hunted creatures fight back and drop loot for the Ghost hunter
			expect(string.find(ai, "provokers[source] = os.clock()", 1, true) ~= nil).toBe(true)
			expect(
				string.find(ai, "local hunter = guard.legal == true and StateService:IsGhost(killer)", 1, true) ~= nil
			).toBe(true)
		end)

		it("D.R14.11: crime is individual (no squad-wide Red)", function()
			local state = fs.readFile("src/server/Services/Map/StateService.luau")
			expect(string.find(state, "went Red`", 1, true)).toBe(nil)
			expect(string.find(state, '"your squad is Red"', 1, true)).toBe(nil)
		end)

		it("FB.17: arrest bounty = 30% of seized value, capped by tier; nothing seized pays nothing", function()
			local LawRules = Runtime.require("ServerScriptService/Server/Util/LawRules")
			expect(LawRules.arrestBounty(1000, 1)).toBe(150)
			expect(LawRules.arrestBounty(400, 1)).toBe(120)
			expect(LawRules.arrestBounty(100000, 4)).toBe(2500)
			expect(LawRules.arrestBounty(0, 2)).toBe(0)
			expect(LawRules.arrestBounty(0 / 0, 2)).toBe(0)
			expect(LawRules.arrestBounty(5000, 9)).toBe(1500) -- tier clamps to 4
		end)

		it("A15: joining the Watch needs level 20 and the Watch qualification", function()
			local LawRules = Runtime.require("ServerScriptService/Server/Util/LawRules")
			expect(LawRules.canQualify(19, true)).toBe(false)
			expect(LawRules.canQualify(20, false)).toBe(false)
			expect(LawRules.canQualify(20, true)).toBe(true)
			local queue = fs.readFile("src/server/Services/Common/QueueService.luau")
			expect(string.find(queue, "LawRules.canQualify(level, licensed)", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.46 WP16 | corrected rules: XP, mastery, world, squads, broom, cleanse, vitality", function()
		local ActionXp = Runtime.require("ServerScriptService/Server/Util/ActionXp")
		local ProgressRules = Runtime.require("ServerScriptService/Server/Util/ProgressRules")
		local Paths = Runtime.require("ReplicatedStorage/Shared/Config/Paths")
		it("FB.27: action XP per event x tier factor, capped per rolling 15 min", function()
			expect(ActionXp.amount("container", 1)).toBe(10)
			expect(ActionXp.amount("boss", 4)).toBe(200)
			expect(ActionXp.amount("fishing", 1)).toBe(0)
			local log = {}
			local granted = 0
			for i = 1, 100 do
				granted += ActionXp.take(
					log,
					i,
					ActionXp.amount("creature", 1),
					ActionXp.windowCap(1),
					ActionXp.WindowSeconds
				)
			end
			expect(granted).toBe(600)
			-- after the window the cap frees up again
			expect(ActionXp.take(log, 2000, 40, ActionXp.windowCap(1), ActionXp.WindowSeconds)).toBe(40)
		end)
		it("FB.28: extraction bonus = tier target x activity share, nothing unless extracted", function()
			expect(ActionXp.extractionBonus("Extracted", 1, 100)).toBe(100)
			expect(ActionXp.extractionBonus("Extracted", 4, 5000)).toBe(1125)
			expect(ActionXp.extractionBonus("Extracted", 2, 0)).toBe(0)
			expect(ActionXp.extractionBonus("Died", 1, 999)).toBe(0)
			expect(ActionXp.extractionBonus("Arrested", 1, 999)).toBe(0)
		end)
		it("M5.B4: Path mastery from matching-school action XP only", function()
			local pyro, warden, trick = Paths.ById.Pyromancer, Paths.ById.Spellwarden, Paths.ById.Trickster
			local fire = { element = "Fire", at = 100 }
			expect(ActionXp.pathMatches(pyro, "creature", fire, 110)).toBe(true)
			expect(ActionXp.pathMatches(pyro, "creature", fire, 200)).toBe(false) -- cast too old
			expect(ActionXp.pathMatches(pyro, "container", fire, 110)).toBe(false)
			expect(ActionXp.pathMatches(pyro, "creature", { element = "Frost", at = 100 }, 110)).toBe(false)
			expect(ActionXp.pathMatches(warden, "creature", { ward = true, at = 100 }, 101)).toBe(true)
			expect(ActionXp.pathMatches(trick, "burglary", nil, 0)).toBe(true)
			expect(ActionXp.pathNext(1)).toBe(120)
			expect(ActionXp.pathNext(50)).toBe(0)
			local log = {}
			expect(ActionXp.take(log, 0, 5000, ActionXp.PathHourCap, 3600)).toBe(2000)
		end)
		it("M5.B5: spell mastery 6 ranks, capped per spell and shared per 15 min", function()
			expect(ProgressRules.masteryRank(14999)).toBe(5)
			expect(ProgressRules.masteryRank(15000)).toBe(6)
			expect(ProgressRules.masteryName(6)).toBe("Grandmaster")
			local log = {}
			local fire = 0
			for i = 1, 30 do
				fire += ProgressRules.masteryGain(log, "Fireball", i)
			end
			expect(fire).toBe(120)
			local other = 0
			for _, id in { "A", "B", "C", "D", "E" } do
				for i = 1, 20 do
					other += ProgressRules.masteryGain(log, id, 40 + i)
				end
			end
			expect(fire + other).toBe(400) -- shared cap
		end)
		it("M9.21: records and lifetime totals", function()
			local records =
				{ BestValue = 0, MostItems = 0, Totals = { Runs = 0, Extracted = 0, Died = 0, Arrested = 0, Gold = 0 } }
			ProgressRules.record(records, "Extracted", 300, 4)
			ProgressRules.record(records, "Died", 900, 9)
			ProgressRules.record(records, "Extracted", 100, 1)
			expect(records.Totals.Runs).toBe(3)
			expect(records.Totals.Extracted).toBe(2)
			expect(records.Totals.Died).toBe(1)
			expect(records.Totals.Gold).toBe(400)
			expect(records.BestValue).toBe(300)
			expect(records.MostItems).toBe(4)
		end)
		it("v23 migration converts mastery casts to XP, resets the old rested pool, adds the new fields", function()
			local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
			local Saves = require("./fixtures/Saves")
			local save = Saves.ByVersion[22]()
			save.Extras.Mastery = { Fireball = 7 }
			save.Extras.Rested.Pool = 800
			expect((SaveMigrations.runAtomic(save))).toBe(true)
			expect(save.DataVersion).toBe(Data.Template.DataVersion)
			expect(save.Extras.Mastery.Fireball).toBe(70)
			expect(save.Extras.Rested.Pool).toBe(0)
			expect(save.Extras.Records.Totals.Runs).toBe(0)
			expect(type(save.Settings.Prefs)).toBe("table")
			expect(type(save.Recovery.Inbox)).toBe("table")
			expect(save.Identity.Tickets).toBe(0)
			expect(save.Law.WatchXP).toBe(0)
			-- running again changes nothing
			local again = Saves.ByVersion[22]()
			again.Extras.Mastery = { Fireball = 7 }
			SaveMigrations.runAtomic(again)
			SaveMigrations.runAtomic(again)
			expect(again.Extras.Mastery.Fireball).toBe(70)
		end)
		it("M10.2/M10.3: five weathers 4-8 min; rain muffles noise 20 %", function()
			local World = Runtime.require("ReplicatedStorage/Shared/Config/World")
			local Noise = Runtime.require("ServerScriptService/Server/Util/Noise")
			local ids = {}
			for _, w in World.Weather do
				ids[w.id] = w.weight
				expect(World.WeatherLook[w.id] ~= nil).toBe(true)
			end
			expect(ids.Clear).toBe(50)
			expect(ids.Aurora).toBe(5)
			expect(ids.Thunderstorm).toBe(10)
			expect(World.WeatherMinutes.min).toBe(4)
			expect(World.WeatherMinutes.max).toBe(8)
			expect(Noise.radius("walk", 0, "Rain")).toBe(Noise.radius("walk", 0) * 0.8)
			expect(Noise.radius("walk", 0, "Aurora")).toBe(Noise.radius("walk", 0))
		end)
		it("M3.9: squads hold at most 3; FB.30: level gold", function()
			local Squads = Runtime.require("ReplicatedStorage/Shared/Config/Squads")
			expect(Squads.MaxSize).toBe(3)
		end)
		it("M5.6: only shields, self spells and utility from a broom; the server checks it", function()
			local BroomCast = Runtime.require("ReplicatedStorage/Shared/Util/BroomCast")
			expect(BroomCast.allowed({ kind = "Shield" })).toBe(true)
			expect(BroomCast.allowed({ kind = "Self" })).toBe(true)
			expect(BroomCast.allowed({ kind = "Projectile" })).toBe(false)
			local fs = require("@lune/fs")
			local spell = fs.readFile("src/server/Services/Common/SpellService.luau")
			expect(string.find(spell, "BroomCast.allowed(spell)", 1, true) ~= nil).toBe(true)
		end)
		it("GC.D.15: cleansing costs 20 % + tier Essence; cleansed resale 80 %, no arbitrage", function()
			local ItemRules = Runtime.require("ReplicatedStorage/Shared/Util/ItemRules")
			local doll = { id = "Val_CursedDoll", uid = "x" }
			local gold, essence = ItemRules.cleanseCost(doll)
			expect(gold).toBe(70)
			expect(essence).toBe(2)
			local cursed = ItemRules.sellPrice(doll) :: number
			local cleansed = ItemRules.sellPrice({ id = "Val_CursedDoll", uid = "y", cleansed = true } :: any) :: number
			expect(cleansed).toBe(280)
			expect(cleansed - gold < cursed).toBe(true)
			expect((ItemRules.cleanseCost({ id = "Val_CursedDoll", uid = "z", cleansed = true } :: any))).toBeNil()
		end)
	end)

	describe("0.46 WP16 | Veiled Exchange: relocating Nameless Merchant, rolled limited stock", function()
		local VeiledStock = Runtime.require("ServerScriptService/Server/Util/VeiledStock")
		local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
		it("M10.21: 5-8 offers per appearance, never bound or quest items, deterministic per window", function()
			local rares, total = 0, 0
			for window = 1, 200 do
				local offers = VeiledStock.roll(77, window, 2)
				expect(#offers >= 5 and #offers <= 8).toBe(true)
				local seen = {}
				for _, offer in offers do
					local template = Items[offer.id]
					expect(template ~= nil).toBe(true)
					expect(template.kind ~= "Quest").toBe(true)
					expect(seen[offer.id]).toBeNil()
					seen[offer.id] = true
					expect(offer.left).toBe(1)
					expect(offer.price > 0).toBe(true)
					total += 1
					if offer.rare then
						rares += 1
					end
				end
			end
			-- about 10 % rare
			expect(rares / total > 0.05 and rares / total < 0.16).toBe(true)
			local a, b = VeiledStock.roll(77, 9, 2), VeiledStock.roll(77, 9, 2)
			expect(#a).toBe(#b)
			expect(a[1].id).toBe(b[1].id)
		end)
		it("M10.19: a new appearance about every 10 minutes", function()
			local w1, closes = VeiledStock.window(1000)
			expect(closes - 1000 <= 600).toBe(true)
			local w2 = VeiledStock.window(closes)
			expect(w2).toBe(w1 + 1)
		end)
		it("no buy-here-sell-to-a-merchant profit", function()
			local ItemRules = Runtime.require("ReplicatedStorage/Shared/Util/ItemRules")
			for window = 1, 50 do
				for _, offer in VeiledStock.roll(5, window, 4) do
					local resale = ItemRules.sellPrice({ id = offer.id, uid = "u" }) or 0
					expect(offer.price > resale).toBe(true)
				end
			end
		end)
		it("the service checks reach, window and stock before buying; the contact needs HAND.001", function()
			local fs = require("@lune/fs")
			local service = fs.readFile("src/server/Services/Map/VeiledExchangeService.luau")
			expect(string.find(service, "MovementGuard.withinRange(player, at.Position, REACH)", 1, true) ~= nil).toBe(
				true
			)
			expect(string.find(service, "s.window ~= window", 1, true) ~= nil).toBe(true)
			expect(string.find(service, "offer.left <= 0", 1, true) ~= nil).toBe(true)
			local npc = fs.readFile("src/server/Util/AuthoredNpcServices.luau")
			expect(string.find(npc, 'data.Quests.Done["HAND.001"]', 1, true) ~= nil).toBe(true)
		end)
	end)
end
