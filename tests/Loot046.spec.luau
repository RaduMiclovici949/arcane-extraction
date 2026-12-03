--!strict
-- 0.46 WP16 batch 5 (loot and in-run inventory): independent container
-- refresh (FB.8), rare one-tier-higher gear (M3.6), in-run equip rules
-- (GC.A.11), dropped items + ground-bag lifetime and log (M7.3, GC.C.2),
-- disclosed curses (GC.D.13), consumable refill (FD42.31), preset names (QOL.17).

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local LootRoll = Runtime.require("ServerScriptService/Server/Util/LootRoll")
	local LootTables = Runtime.require("ReplicatedStorage/Shared/Config/LootTables")
	local RunEquip = Runtime.require("ServerScriptService/Server/Util/RunEquip")
	local Remains = Runtime.require("ServerScriptService/Server/Util/Remains")
	local StorageRules = Runtime.require("ServerScriptService/Server/Util/StorageRules")
	local CurseRules = Runtime.require("ReplicatedStorage/Shared/Util/CurseRules")
	local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
	local Expedition = Runtime.require("ReplicatedStorage/Shared/Config/Expedition")
	local Statuses = Runtime.require("ReplicatedStorage/Shared/Config/Statuses")
	local Announce = Runtime.require("ServerScriptService/Server/Util/Announce")
	local Rarity = Runtime.require("ReplicatedStorage/Shared/Config/Rarity")

	describe("0.46 WP16 | containers refresh on their own timer (FB.8)", function()
		it("180 s outside buildings, 300 s in homes, 600 s in secure buildings", function()
			expect(LootRoll.refreshSeconds(nil, false)).toBe(180)
			expect(LootRoll.refreshSeconds("Cottage", true)).toBe(300)
			expect(LootRoll.refreshSeconds("Strongroom", true)).toBe(600)
			expect(LootRoll.refreshSeconds("Strongroom", false)).toBe(180)
			expect(LootTables.RefreshSeconds.Legal < LootTables.RefreshSeconds.Residential).toBe(true)
		end)
	end)

	describe("0.46 WP16 | one-tier-higher gear (M3.6)", function()
		it("about 0.5% of gear draws reach one tier higher, capped at T4", function()
			expect(LootRoll.TierUpChance).toBe(0.005)
			expect(LootRoll.gearCap(1, 0.001)).toBe(2)
			expect(LootRoll.gearCap(1, 0.5)).toBe(1)
			expect(LootRoll.gearCap(3, 0)).toBe(4)
			expect(LootRoll.gearCap(4, 0)).toBe(4)
		end)
		it("higher-tier gear can't be equipped in a lower region (carried and extracted instead)", function()
			local base = {
				now = 100,
				downed = false,
				extracting = false,
				ending = false,
				police = false,
				itemTier = 2,
				regionTier = 1,
			}
			expect(RunEquip.refusal(base :: any) ~= nil).toBe(true)
			base.itemTier = 1
			expect(RunEquip.refusal(base :: any)).toBeNil()
		end)
	end)

	describe("0.46 WP16 | in-run equip only out of combat (GC.A.11)", function()
		local function state(changes: any): any
			local s: any = {
				now = 100,
				lastCombat = nil,
				downed = false,
				extracting = false,
				ending = false,
				police = false,
				itemTier = 1,
				regionTier = 1,
			}
			for k, v in changes do
				s[k] = v
			end
			return s
		end
		it("refused within 10 s of combat, allowed after", function()
			expect(RunEquip.refusal(state({ lastCombat = 95 })) ~= nil).toBe(true)
			expect(RunEquip.refusal(state({ lastCombat = 90 }))).toBeNil()
		end)
		it("never while downed, extracting, when the run is ending, or as Watch", function()
			expect(RunEquip.refusal(state({ downed = true })) ~= nil).toBe(true)
			expect(RunEquip.refusal(state({ extracting = true })) ~= nil).toBe(true)
			expect(RunEquip.refusal(state({ ending = true })) ~= nil).toBe(true)
			expect(RunEquip.refusal(state({ police = true })) ~= nil).toBe(true)
		end)
	end)

	describe("0.46 WP16 | ground bags: drops, lifetime, log (M7.3, GC.C.2)", function()
		it("a drop bag is its own kind and anyone takes it once", function()
			local ledger = Remains.new()
			local bag = Remains.add(ledger, 7, { { uid = "d1" } }, 0, 300, "drop") :: any
			expect(bag.kind).toBe("drop")
			local taken = Remains.take(ledger, bag.id, 10, function()
				return true
			end)
			expect(#taken).toBe(1)
			expect(ledger.bags[bag.id]).toBeNil()
			expect(ledger.log[#ledger.log].reason).toBe("emptied")
		end)
		it("a bag someone is interacting with doesn't expire until they stop", function()
			local ledger = Remains.new()
			local bag = Remains.add(ledger, 7, { { uid = "d1" } }, 0, 300, "drop") :: any
			expect(#Remains.expire(ledger, 400, { [bag.id] = 1 })).toBe(0)
			expect(ledger.bags[bag.id] ~= nil).toBe(true)
			expect(#Remains.expire(ledger, 401, {})).toBe(1)
			local entry = ledger.log[#ledger.log]
			expect(entry.reason).toBe("expired")
			expect(entry.items).toBe(1)
		end)
		it("confiscation is logged and the log is capped", function()
			local ledger = Remains.new()
			for i = 1, Remains.LogSize + 5 do
				local bag = Remains.add(ledger, 1, { { uid = `x{i}` } }, 0, 300) :: any
				Remains.confiscate(ledger, bag.id, 5)
			end
			expect(#ledger.log).toBe(Remains.LogSize)
			expect(ledger.log[1].reason).toBe("confiscated")
		end)
	end)

	describe("0.46 WP16 | disclosed curses (GC.D.13)", function()
		it("every cursed valuable discloses its penalty (no silent curses)", function()
			local count = 0
			for id, template in Items do
				if type(template) == "table" and template.cursed then
					count += 1
					expect(template.curse ~= nil).toBe(true)
					expect(CurseRules.text({ id = id }, Items) ~= nil).toBe(true)
					expect(CurseRules.text({ id = id, cleansed = true }, Items)).toBeNil()
				end
			end
			expect(count >= 5).toBe(true)
		end)
		it("doll noise, idol speed, phylactery regen, skull pulse, Hollow Heart lure", function()
			local carried = {
				{ id = "Val_CursedDoll" },
				{ id = "Val_CursedIdol" },
				{ id = "Val_LichsPhylactery" },
				{ id = "Val_ScreamingSkull" },
				{ id = "Val_HollowHeart" },
			}
			local active = CurseRules.active(carried, Items)
			expect(active.noise).toBe(1.2)
			expect(active.speed).toBe(0.9)
			expect(active.regen).toBe(0.8)
			expect(active.pulse > 0).toBe(true)
			expect(active.lure > 0).toBe(true)
			local clean = CurseRules.active({ { id = "Val_CursedIdol", cleansed = true } }, Items)
			expect(clean.speed).toBe(1)
			expect(Statuses.CurseWeight ~= nil).toBe(true)
		end)
	end)

	describe("0.46 WP16 | consumable refill and preset names (FD42.31, QOL.17)", function()
		it("packs owned copies first, buys only what is still missing", function()
			local stash = {
				{ uid = "a", id = "Scroll_MinorHeal" },
				{ uid = "b", id = "Scroll_MinorHeal", lk = true },
			}
			local packed = { { uid = "p", id = "Scroll_MendPlate" } }
			local pack, buy = StorageRules.planRefill(stash, packed, { Scroll_MinorHeal = 3, Scroll_MendPlate = 1 })
			expect(#pack).toBe(1)
			expect(pack[1]).toBe("a")
			expect(#buy).toBe(2)
			expect(buy[1]).toBe("Scroll_MinorHeal")
			local _, none = StorageRules.planRefill({}, packed, { Scroll_MendPlate = 1 })
			expect(#none).toBe(0)
		end)
		it("preset names come from a fixed list (no free text)", function()
			expect(#Expedition.PresetNames >= 5).toBe(true)
			for _, name in Expedition.PresetNames do
				expect(#name <= 24).toBe(true)
			end
		end)
	end)

	describe("0.46 WP16 | great-find announcements (M7.9)", function()
		local finds = {
			{ name = "Fairy in a Jar", rarity = "Legendary" },
			{ name = "Star Heart", rarity = "Divine" },
			{ name = "Spoon", rarity = "Common" },
		}
		it("several finds in one search collapse into one line, best first, no location", function()
			local text = Announce.line("Ana", Announce.select(finds, Rarity.Order, "Legendary"), "found") :: string
			expect(text).toBe("Ana found 2 great finds: Star Heart, Fairy in a Jar!")
		end)
		it("universe-wide only after extraction, Mythical+ only, rate-limited per user", function()
			expect(Announce.universe("Died", "Ana", finds, Rarity.Order, 1000, nil)).toBeNil()
			expect(Announce.universe("Extracted", "Ana", { finds[1] }, Rarity.Order, 1000, nil)).toBeNil()
			local text = Announce.universe("Extracted", "Ana", finds, Rarity.Order, 1000, nil)
			expect(text).toBe("Ana extracted a Divine Star Heart!")
			expect(Announce.universe("Extracted", "Ana", finds, Rarity.Order, 1100, 1000)).toBeNil()
			expect(Announce.universe("Extracted", "Ana", finds, Rarity.Order, 1300, 1000) ~= nil).toBe(true)
		end)
	end)

	describe("0.46 WP16 | multi-stage treasure maps (M10.17)", function()
		local TreasureHunt = Runtime.require("ServerScriptService/Server/Util/TreasureHunt")
		local Vector3 = Runtime.Vector3
		it("clues point the right way with a rough distance", function()
			local origin = Vector3.new(0, 0, 0)
			expect(TreasureHunt.direction(origin, Vector3.new(0, 0, -100))).toBe("north")
			expect(TreasureHunt.direction(origin, Vector3.new(100, 0, 0))).toBe("east")
			expect(TreasureHunt.direction(origin, Vector3.new(-70, 0, 70))).toBe("south-west")
			local text = TreasureHunt.clue(origin, Vector3.new(0, 0, -96), true)
			expect(string.find(text, "buried stash", 1, true) ~= nil).toBe(true)
			expect(string.find(text, "about 100 studs", 1, true) ~= nil).toBe(true)
		end)
		it("each stage is a valid ground spot within the step range, or none", function()
			local rolls = { 0.25, 0.5 }
			local i = 0
			local function random(): number
				i += 1
				return rolls[(i - 1) % #rolls + 1]
			end
			local site = TreasureHunt.nextSite(random, Vector3.new(0, 0, 0), function(v: Vector3)
				return v
			end) :: Vector3
			local d = Vector3.new(site.X, 0, site.Z).Magnitude
			expect(d >= TreasureHunt.MinStep and d <= TreasureHunt.MaxStep).toBe(true)
			expect(TreasureHunt.nextSite(random, Vector3.new(0, 0, 0), function()
				return nil
			end, 5)).toBeNil()
		end)
		it("only the finder's claim consumes the map", function()
			expect(TreasureHunt.consumesToken(1, 1)).toBe(true)
			expect(TreasureHunt.consumesToken(1, 2)).toBe(false)
		end)
	end)
end
