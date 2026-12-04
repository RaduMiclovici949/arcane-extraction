--!strict
-- 0.47 Chapter B02: live loot sockets (retained Hollowmere layout + authored
-- districts, enumerated from the real builders by tests/lib/Sockets), the
-- 120 district pools and socket archetypes (Config/LootTables,
-- Util/LootRoll) and the special-acquisition source registry
-- (Config/AcquisitionSources, Shared/Util/AcquisitionKeys).
-- Reconciliation against the 1600 planning sockets: tools/audit/sockets047.py
-- -> docs/audits/0.47/B/SOCKETS.md.
local Sockets = require("./lib/Sockets")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local LootRoll = Runtime.require("ServerScriptService/Server/Util/LootRoll")
	local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
	local ReceiptLedger = Runtime.require("ServerScriptService/Server/Util/ReceiptLedger")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Items = Runtime.require(Shared .. "Config/Items")
	local MapBuildings = Runtime.require(Shared .. "Config/MapBuildings")
	local Regions = Runtime.require(Shared .. "Config/Regions")
	local Jackpots = Runtime.require(Shared .. "Config/Jackpots")
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local Sources = Runtime.require(Shared .. "Config/AcquisitionSources")
	local Shops = Runtime.require(Shared .. "Config/Shops")
	local AcquisitionKeys = Runtime.require(Shared .. "Util/AcquisitionKeys")
	local layout = Runtime.require(Shared .. "Config/Layouts/Hollowmere")

	local sockets = Sockets.enumerate(Runtime)
	local ACCESS = { public = true, ["permit or public commission"] = true, guarded = true, restricted = true }
	local CELL = 160 -- AuthoredWorld district cell

	-- valuable themes present per item tier
	local themeTiers: { [string]: { [number]: boolean } } = {}
	for _, template in Items do
		if template.kind == "Valuable" and template.theme then
			themeTiers[template.theme] = themeTiers[template.theme] or {}
			themeTiers[template.theme][template.tier] = true
		end
	end
	local districts: { [string]: any } = {}
	for _, region in Catalog.Regions do
		for _, district in region.districts do
			districts[district.id] = { region = region.id, grid = district.grid }
		end
	end

	describe("0.47 B02 | live loot sockets", function()
		it("707 live sockets (212/150/165/180), unique ids and unique catalog aliases", function()
			local counts: { [string]: number } = {}
			local ids, aliases = {}, {}
			for _, socket in sockets do
				counts[socket.region] = (counts[socket.region] or 0) + 1
				expect(type(socket.id) == "string" and ids[socket.id] == nil).toBe(true)
				ids[socket.id] = true
				if socket.alias then
					expect(aliases[socket.alias] == nil and ids[socket.alias] == nil).toBe(true)
					aliases[socket.alias] = true
				end
			end
			expect(#sockets).toBe(707)
			expect(`{counts.H} {counts.S} {counts.M} {counts.A}`).toBe("212 150 165 180")
			for alias in aliases do
				expect(ids[alias]).toBeNil() -- an alias never doubles as a second physical socket
			end
		end)

		it("every catalog socket (630) is live: built by AuthoredWorld or bound to a retained container", function()
			local live: { [string]: boolean } = {}
			for _, socket in sockets do
				live[socket.id] = true
				if socket.alias then
					live[socket.alias] = true
				end
			end
			local count = 0
			for _, region in Catalog.Regions do
				for _, district in region.districts do
					for _, socket in district.containers do
						count += 1
						expect(`{socket.id} {live[socket.id] == true}`).toBe(`{socket.id} true`)
					end
				end
			end
			expect(count).toBe(630)
		end)

		it("every socket's ContainerType is a LootTables container that rolls its region's own loot", function()
			for _, socket in sockets do
				local container = LootTables.Containers[socket.containerType]
				expect(`{socket.id} {container ~= nil}`).toBe(`{socket.id} true`)
				local own = 0
				for _, id in LootRoll.possibleValuables(socket.containerType, socket.regionTier) do
					if Items[id].theme ~= "Jackpot" then
						own += 1
					end
				end
				expect(own).toBeAtLeast(1)
			end
		end)

		it(
			"access is valid and enforced by placement: guarded/restricted behind a door, open sockets in the open",
			function()
				local byAccess = Sockets.containerTypes(Runtime)
				for _, socket in sockets do
					if socket.origin == "legacy" then
						-- the retained building's break-in (crime flow) is the access
						expect(socket.access).toBe("building")
						expect(`{socket.id} {MapBuildings[socket.buildingType] ~= nil}`).toBe(`{socket.id} true`)
						expect(socket.door).toBe(true)
					else
						expect(`{socket.id} {ACCESS[socket.access] == true}`).toBe(`{socket.id} true`)
						expect(table.find(byAccess[socket.access], socket.containerType) ~= nil).toBe(true)
						local locked = socket.access == "guarded" or socket.access == "restricted"
						expect(`{socket.id} {socket.buildingType ~= nil and socket.door}`).toBe(`{socket.id} {locked}`)
						expect(type(socket.refillSeconds) == "number" and socket.refillSeconds > 0).toBe(true)
					end
				end
			end
		)

		it("every authored pool id resolves to its region's catalog pool and a registered local item", function()
			for _, socket in sockets do
				if socket.origin == "authored" then
					local found = nil
					for _, pool in Catalog.Regions[socket.region].lootPools do
						if pool.id == socket.pool then
							found = pool
						end
					end
					expect(`{socket.id} {found ~= nil}`).toBe(`{socket.id} true`)
					expect(Items[found.localItem] ~= nil).toBe(true)
					expect(districts[socket.district].region).toBe(socket.region)
				end
			end
		end)

		it(
			"every socket is reachable: inside the playable map / its district cell, never walled into a building",
			function()
				local footprints = Sockets.legacyFootprints(Runtime)
				for _, socket in sockets do
					local ok = true
					if socket.region == "H" then
						ok = math.abs(socket.x) <= layout.playableHalf
							and math.abs(socket.z) <= layout.playableHalf
							and socket.y > -40
							and socket.y < 40
						if socket.origin == "authored" then
							-- the socket, and the storehouse room it may stand in (30 x 28),
							-- stay clear of every retained building
							local halfX, halfZ = 0, 0
							local x, z = socket.x, socket.z
							if socket.roomX then
								halfX, halfZ, x, z = 15, 14, socket.roomX, socket.roomZ
							end
							for _, rect in footprints do
								if
									x + halfX > rect.minX
									and x - halfX < rect.maxX
									and z + halfZ > rect.minZ
									and z - halfZ < rect.maxZ
								then
									ok = false
								end
							end
						end
					else
						local grid = districts[socket.district].grid
						ok = math.abs(socket.x - grid[1] * CELL) <= CELL / 2
							and math.abs(socket.z - grid[2] * CELL) <= CELL / 2
							and socket.y > 0
							and socket.y < 10
					end
					expect(`{socket.id} {ok}`).toBe(`{socket.id} true`)
				end
			end
		)
	end)

	describe("0.47 B02 | district pools and socket archetypes", function()
		it("120 pools: Trade, Work and Rare for each of the 40 catalog districts", function()
			local count = 0
			for id, pool in LootTables.DistrictPools do
				count += 1
				expect(id).toBe(`GDE.Pool.{pool.district}.{pool.kind}`)
				expect(districts[pool.district] ~= nil).toBe(true)
				expect(districts[pool.district].region).toBe(pool.region)
			end
			expect(count).toBe(120)
			for district in districts do
				for _, kind in { "Trade", "Work", "Rare" } do
					expect(LootTables.DistrictPools[`GDE.Pool.{district}.{kind}`] ~= nil).toBe(true)
				end
			end
		end)

		it(
			"every pool theme is a real valuable theme; no pool is empty at its region's tier (tiers 1-4 covered)",
			function()
				local covered: { [number]: boolean } = {}
				for id, pool in LootTables.DistrictPools do
					for _, theme in pool.themes do
						expect(`{id} {theme} {themeTiers[theme] ~= nil}`).toBe(`{id} {theme} true`)
					end
					local tier = Regions.ById[pool.region].tier
					for _, archetype in LootTables.SocketArchetypes do
						if archetype.poolKind == pool.kind then
							local own, above = 0, 0
							for _, itemId in LootRoll.possibleValuables(archetype.containerType, tier, id) do
								local template = Items[itemId]
								if template.theme ~= "Jackpot" and template.tier == tier then
									own += 1
								end
								if template.tier > tier then
									above += 1
								end
								expect(template.theme == "Jackpot" or table.find(pool.themes, template.theme) ~= nil).toBe(
									true
								)
							end
							expect(`{id}/{archetype.containerType} {own > 0}`).toBe(
								`{id}/{archetype.containerType} true`
							)
							expect(above).toBe(0)
							covered[tier] = true
						end
					end
				end
				expect(covered[1] and covered[2] and covered[3] and covered[4]).toBe(true)
			end
		)

		it(
			"the six planning container types map to runtime archetypes with valid access and their pool's empty chance",
			function()
				local count = 0
				for name, archetype in LootTables.SocketArchetypes do
					count += 1
					local container = LootTables.Containers[archetype.containerType]
					expect(`{name} {container ~= nil}`).toBe(`{name} true`)
					expect(ACCESS[archetype.access]).toBe(true)
					expect(archetype.refillSeconds > 0).toBe(true)
					expect(container.empty).toBe(LootTables.DistrictPools[`GDE.Pool.H.D01.{archetype.poolKind}`].empty)
				end
				expect(count).toBe(6)
				-- only the restricted vault is a protected source; public archetypes stay legal (no Divine)
				expect(Jackpots.sourceOf("SealedVault")).toBe("residential")
				for _, archetype in LootTables.SocketArchetypes do
					if archetype.access ~= "restricted" then
						expect(Jackpots.sourceOf(archetype.containerType)).toBe("legal")
					end
				end
			end
		)

		it("rates are sane: empties 10-25 %, one roll, extras rare, nothing empty by accident", function()
			for _, archetype in LootTables.SocketArchetypes do
				local container = LootTables.Containers[archetype.containerType]
				expect(container.rolls).toBe(1)
				expect(container.empty >= 0.1 and container.empty <= 0.25).toBe(true)
				for _, extra in container.extras or {} do
					expect(extra.chance > 0 and extra.chance <= 0.15).toBe(true)
					if extra.pool then
						expect(#LootRoll.poolCandidates(extra.pool, extra.minTier or 1, extra.maxTier or 4) > 0).toBe(
							true
						)
					else
						expect(Items[extra.id] ~= nil).toBe(true)
					end
				end
			end
			-- an unknown pool leaves the container as it is (never an accidental empty pool)
			local base = LootTables.Containers.TradeChest
			expect(LootRoll.withPool(base, "GDE.Pool.NoSuch.Trade")).toBe(base)
			expect(LootRoll.withPool(base, nil)).toBe(base)
			-- every existing container keeps a nonzero chance to give something
			for _, container in LootTables.Containers do
				expect((container.empty or 0) < 0.6).toBe(true)
			end
		end)

		it("a seeded run of 6000 North Vault sealed-vault searches (tier 3) matches the pool", function()
			local pool = LootTables.DistrictPools["GDE.Pool.M.D08.Rare"]
			local rng = Runtime.Random.new(4702)
			local empty, valuables, ownTier = 0, 0, 0
			local rarities: { [string]: number } = {}
			for _ = 1, 6000 do
				local got = 0
				for _, itemId in LootRoll.roll("SealedVault", rng, 0, 0, nil, 3, "GDE.Pool.M.D08.Rare") do
					local template = Items[itemId]
					expect(template ~= nil).toBe(true)
					if template.kind == "Valuable" and template.theme and template.theme ~= "Lore" then
						got += 1
						valuables += 1
						if template.tier == 3 then
							ownTier += 1
						end
						expect(template.theme == "Jackpot" or table.find(pool.themes, template.theme) ~= nil).toBe(true)
						local rarity = template.rarity or "?"
						rarities[rarity] = (rarities[rarity] or 0) + 1
					end
				end
				if got == 0 then
					empty += 1
				end
			end
			expect(empty / 6000).toBeNear(0.22, 0.03)
			expect(ownTier / valuables > 0.95).toBe(true)
			expect(rarities.Common).toBeNil() -- START_UNCOMMON vault
		end)

		it("a Silverport trade chest with its district pool rolls tier 2 trade goods", function()
			local rng = Runtime.Random.new(4703)
			local tier2, total = 0, 0
			for _ = 1, 3000 do
				for _, itemId in LootRoll.roll("TradeChest", rng, 0, 0, "S.P1", 2, "GDE.Pool.S.D01.Trade") do
					local template = Items[itemId]
					if template.kind == "Valuable" and template.theme and template.theme ~= "Jackpot" then
						if table.find(LootTables.DistrictPools["GDE.Pool.S.D01.Trade"].themes, template.theme) then
							total += 1
							if template.tier == 2 then
								tier2 += 1
							end
						end
					end
				end
			end
			expect(total > 3000 * 0.7).toBe(true)
			expect(tier2).toBe(total)
		end)
	end)

	describe("0.47 B02 | special-acquisition source registry", function()
		local OWNERS = { B = true, C = true, D = true, E = true, F = true, G = true, H = true }

		it("80 candidate sources with stable ids, known families, owners C-H and valid districts", function()
			expect(#Sources.Sources).toBe(80)
			for _, source in Sources.Sources do
				expect(Sources.ById[source.id]).toBe(source)
				expect(string.match(source.id, "^GDE%.SpecialSource%.[%w]+$") ~= nil).toBe(true)
				expect(Sources.Families[source.family] ~= nil).toBe(true)
				expect(OWNERS[source.owner]).toBe(true)
				expect(districts[source.district] ~= nil).toBe(true)
				expect(string.sub(source.site, 1, 9 + #source.district)).toBe(`GDE.Site.{source.district}`)
				expect(source.chance > 0 and source.chance <= 1).toBe(true)
				expect(#source.conditions > 0).toBe(true)
				if source.socket then
					expect(
						string.match(source.socket, `^GDE%.Socket%.{string.gsub(source.district, "%.", "%%.")}%.%d%d$`)
							~= nil
					).toBe(true)
				end
			end
			for _, family in Sources.Families do
				expect(OWNERS[family.owner]).toBe(true)
			end
		end)

		it("receipt keys: once per character for deterministic sources, once per instance for rolls", function()
			local instance = "0f8fad5b-d9cb-469f-a165-70867728950e"
			for _, source in Sources.Sources do
				local key, kind = AcquisitionKeys.forSource(source.id, source.chance, instance)
				expect(ReceiptLedger.validKey(key)).toBe(true)
				if source.chance >= 1 then
					expect(key).toBe(`acq:{source.id}`)
					expect(kind).toBe("Acquisition")
				else
					expect(key).toBe(`acqroll:{source.id}:{instance}`)
					expect(kind).toBe("AcquisitionRoll")
					expect(AcquisitionKeys.forSource(source.id, source.chance, nil)).toBeNil()
				end
			end
		end)

		-- 0.47 E closure OB-E-23: the 0.47 registries a trigger can live in too
		local Exploration = Runtime.require(Shared .. "Config/Exploration047")
		local Events047 = Runtime.require(Shared .. "Config/Events047")
		local Bosses047 = Runtime.require(Shared .. "Config/Bosses047")
		local SiteCounters = Runtime.require(Shared .. "Config/SiteCounters047")
		local SpecialRows = Runtime.require(Shared .. "Config/SpecialLoot047")
		local Roster = Runtime.require("ServerScriptService/Server/Config/NpcRoster047")
		-- 0.47 F professions: work sources (Gather family) and restoration caches
		local Gathering = Runtime.require(Shared .. "Config/Gathering047")
		local Restoration = Runtime.require(Shared .. "Config/Restoration047")
		-- 0.47 G commissions (OB-F-50): a Commission source's trigger can be a 0.47
		-- authored quest; its grant path is CommissionSourceService (Util/CommissionSources)
		local Quests047 = Runtime.require(Shared .. "Config/Quests047")
		local CommissionSources = Runtime.require("ServerScriptService/Server/Util/CommissionSources")
		local exploreSockets: { [string]: boolean } = {}
		for _, site in Exploration.Sites do
			for _, socket in site.sockets do
				exploreSockets[socket.id] = true
			end
		end

		-- what a trigger names at runtime, by family (nil = no runtime registry yet)
		local function resolves(source: any): boolean
			local trigger = source.trigger
			if source.family == "Event" and Events047.ById[trigger] then
				return true
			elseif source.family == "Boss" and Bosses047.ById[trigger] then
				return true
			elseif source.family == "Secret" and Exploration.SecretById[trigger] then
				return true
			elseif source.family == "Vendor" and Roster.ById[trigger] then
				return true
			elseif source.family == "Cache" and source.socket and exploreSockets[source.socket] then
				return true
			elseif source.family == "Gather" and Gathering.WorkById[trigger] then
				return true
			elseif source.family == "Commission" and Quests047.ById[trigger] then
				return true
			end
			if source.family == "Event" then
				local code, region = string.match(trigger, "^(EV%d+):(%u)$")
				local event = code and Catalog.Events[code]
				if not event then
					return false
				end
				for _, variant in event.variants do
					if variant.region == region then
						return true
					end
				end
				return false
			elseif source.family == "Boss" then
				return Catalog.Bosses[trigger] ~= nil
			elseif source.family == "Secret" then
				return Catalog.Secrets[trigger] ~= nil
			elseif source.family == "Commission" then
				return Catalog.Quests[trigger] ~= nil
			elseif source.family == "Vendor" then
				return Catalog.Npcs[trigger] ~= nil
			elseif source.family == "Craft" then
				return Crafting.Recipes[trigger] ~= nil
			end
			return Catalog.Anchors[trigger] ~= nil
		end

		-- the runtime path that grants the item FROM this source (0.47 E closure)
		local function granted(source: any): boolean
			local row = SpecialRows.ById[source.item]
			if row and (row.path == "Event" or row.path == "Jackpot" or row.path == "Secret") then
				return row.source == source.trigger
			elseif row and (row.path == "Cache" or row.path == "PuzzleCache") then
				return row.source == source.socket and (row.requires == nil or row.requires == source.trigger)
			end
			-- 0.47 F professions: a work source at its bible site, a restoration cache
			local work = Gathering.WorkById[source.trigger]
			if source.family == "Gather" and work then
				return work.item == source.item and work.source == source.id and work.site == source.site
			end
			local cache = source.socket and Restoration.CacheBySocket[source.socket]
			if cache and cache.item == source.item then
				return cache.source == source.id
			end
			-- 0.47 G commissions: the trigger quest's completion grants it
			local commission = CommissionSources.BySource[source.id]
			if source.family == "Commission" and commission then
				return commission.item == source.item and commission.quest == source.trigger
			end
			local counter = SiteCounters.ByItem[source.item]
			return counter ~= nil and counter.source == source.id and counter.site == source.site
		end

		-- 0.47 E closure OB-E-23: "bound" = live (trigger at runtime AND a grant path)
		it("a bound source is live (trigger + grant path); a pending one is not yet (its owner binds it)", function()
			local bound = 0
			for _, source in Sources.Sources do
				local live = resolves(source) and granted(source)
				expect(`{source.id} {live}`).toBe(`{source.id} {source.status == "bound"}`)
				if source.status == "bound" then
					bound += 1
				end
			end
			-- EV1:H + the M.D05 event, the GDE.Boss.07 share, 9 relic secrets / puzzle
			-- caches, 3 relic caches, 3 authored site counters (0.47 E), then the 26
			-- work sources + 2 restoration caches (0.47 F professions)
			expect(bound).toBeAtLeast(46)
		end)

		-- 0.47 C01 created the items: each is a runtime template (still
		-- sourcePending: its trigger is not live) or a recorded seam with an owner
		it("items are Chapter C candidates: a C01 template or a recorded C01 seam", function()
			local Seams = Runtime.require(Shared .. "Config/ItemSeams047")
			local SpecialLoot = Runtime.require(Shared .. "Config/SpecialLoot047")
			-- 0.47 E seams (OB-E-12): or a supply caravan sells it
			local caravanStock: { [string]: boolean } = {}
			for _, caravan in Runtime.require(Shared .. "Config/Caravans047").List do
				for _, id in caravan.stock do
					caravanStock[id] = true
				end
			end
			for _, source in Sources.Sources do
				expect(string.sub(source.item, 1, 9)).toBe("GDE.Item.")
				local template = Items[source.item]
				expect(`{source.item} {template ~= nil or Seams[source.item] ~= nil}`).toBe(`{source.item} true`)
				if template then
					-- 0.47 C seams: or a 0.47 vendor offer sells it (Vendor family)
					local sold: any = Shops.Vendor047ById.Tavern[source.item] or Shops.Vendor047ById.Home[source.item]
					-- 0.47 E closure OB-E-20: or its authored site counter (this source's binding)
					local counter = Runtime.require(Shared .. "Config/SiteCounters047").ByItem[source.item]
					if counter and counter.source == source.id and counter.site == source.site then
						sold = counter
					end
					-- 0.47 E special loot (FA-0.47-05): or a named relic with its own path
					expect(
						template.sourcePending == true
							or (sold ~= nil and source.family == "Vendor")
							or caravanStock[source.item] == true
							or SpecialLoot.ById[source.item] ~= nil
							or (source.status == "bound" and source.owner == "F")
							-- 0.47 G commissions (OB-F-50): a bound commission source
							or (source.status == "bound" and source.owner == "G" and source.family == "Commission")
					).toBe(true)
				end
			end
		end)
	end)
end
