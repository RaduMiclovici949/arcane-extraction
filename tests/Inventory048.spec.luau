--!strict
-- 0.48 founder amendment, Inventory lane (Ui048; docs/audits/0.48/INVENTORY.md).
-- Pins the pure rules of the inventory / equipment and spell screens
-- (Shared/Util/InventoryLayout): grid packing by item size, slot states and
-- why a spell slot is locked, what death / arrest would do in every place
-- and state, the applicable actions, the storage kinds mirrored from the
-- server's StorageRules, spell states and mastery ranks; plus the text keys
-- the pages build at runtime, and the source rules (flag gate, intent only,
-- no new remote, the read-only `brought` snapshot fact).

local fs = require("@lune/fs")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local InventoryLayout = Runtime.require(Shared .. "Util/InventoryLayout")
	local Items = Runtime.require(Shared .. "Config/Items")
	local PlayerConfig = Runtime.require(Shared .. "Config/Player")
	local Progression03 = Runtime.require(Shared .. "Config/Progression03")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Features = Runtime.require(Shared .. "Config/Features")
	local StorageRules = Runtime.require("ServerScriptService/Server/Util/StorageRules")

	local nextUid = 0
	local function item(id: string, extra: { [string]: any }?): { [string]: any }
		nextUid += 1
		local out: { [string]: any } = { uid = `u{nextUid}`, id = id, tier = 1 }
		for key, value in extra or {} do
			out[key] = value
		end
		return out
	end

	local BIG = "Val_PaintedPortrait" -- 2 bag slots
	local HEAL = "Scroll_MinorHeal"
	assert(Items.SpellScroll_FireBomb, "aimed scroll fixture")
	local TOME = "Spell_FrostBolt"

	describe("0.48 Inventory | grids (cells sized by item size)", function()
		it("a two-slot item spans two cells; empty cells fill the rest of the capacity", function()
			expect(Items[BIG].slots).toBe(2)
			local grid = InventoryLayout.pack({ item(BIG), item(HEAL) }, 8, 4, true)
			expect(grid.used).toBe(3)
			expect(grid.free).toBe(5)
			expect(grid.over).toBe(0)
			expect(grid.cells[1].w).toBe(2)
			expect(grid.cells[2].col).toBe(3)
			local empties = 0
			for _, cell in grid.cells do
				if cell.kind == "empty" then
					empties += 1
				end
			end
			expect(empties).toBe(5)
			expect(grid.rows).toBe(2)
		end)

		it("a two-cell item that doesn't fit the row starts the next row; the gap shows as free space", function()
			local grid = InventoryLayout.pack({ item(HEAL), item(HEAL), item(HEAL), item(BIG) }, 8, 4, true)
			local big = grid.cells[5]
			expect(grid.cells[4].kind).toBe("empty") -- the gap at the end of row 1
			expect(big.kind).toBe("item")
			expect(big.row).toBe(2)
			expect(big.col).toBe(1)
			expect(grid.used).toBe(5)
			local cells = 0
			for _, cell in grid.cells do
				cells += cell.w
			end
			expect(cells).toBe(8) -- never more drawn cells than capacity
		end)

		it("unsized grids count items (stash, pouch, vaults); over-capacity is reported, never negative", function()
			local grid = InventoryLayout.pack({ item(BIG), item(BIG), item(BIG) }, 2, 5, false)
			expect(grid.used).toBe(3)
			expect(grid.free).toBe(0)
			expect(grid.over).toBe(1)
			expect(grid.cells[1].w).toBe(1)
			local empty = InventoryLayout.pack({}, 0, 5, false)
			expect(#empty.cells).toBe(0)
			expect(empty.rows).toBe(0)
		end)

		it("carry capacity is base carry slots plus the equipped bag (2-slot items count twice)", function()
			local snapshot = {
				equipped = { Spells = {}, Bag = item("Bag_Satchel"), Armor = false },
				bagSlots = PlayerConfig.BaseCarrySlots + Items.Bag_Satchel.bagSlots,
				inRun = false,
				packed = { item(BIG), item(HEAL) },
				carried = {},
			}
			local carry = InventoryLayout.carry(snapshot)
			expect(carry.base).toBe(PlayerConfig.BaseCarrySlots)
			expect(carry.bag).toBe(Items.Bag_Satchel.bagSlots)
			expect(carry.total).toBe(snapshot.bagSlots)
			expect(carry.used).toBe(3)
		end)
	end)

	describe("0.48 Inventory | equipment slots (the real Equipped shape)", function()
		it("four gear slots: Wand, Armor, Trinket, Bag; filled or empty", function()
			local slots = InventoryLayout.gearSlots({ Spells = {}, Wand = item("Wand_Oak"), Armor = false })
			local kinds = {}
			for _, slot in slots do
				table.insert(kinds, `{slot.kind}:{slot.state}`)
			end
			expect(table.concat(kinds, ",")).toBe("Wand:Filled,Armor:Empty,Trinket:Empty,Bag:Empty")
		end)

		it(
			"spell slots beyond the unlocked count are locked, with research then an entitlement as the reason",
			function()
				local slots = InventoryLayout.spellSlots({ Spells = { item(TOME), false } }, 2)
				expect(#slots).toBe(PlayerConfig.MaxSpellSlots)
				expect(slots[1].state).toBe("Filled")
				expect(slots[2].state).toBe("Empty")
				expect(slots[3].state).toBe("Locked")
				expect(slots[3].lock).toBe("Research")
				expect(slots[3].research ~= nil and string.find(slots[3].research, "Third") ~= nil).toBe(true)
				expect(slots[4].lock).toBe("Research")
				expect(string.find(slots[4].research, "Fourth") ~= nil).toBe(true)
				expect(slots[5].lock).toBe("Entitlement")
				expect(slots[6].lock).toBe("Entitlement")
				-- a tome goes into the first open empty slot
				expect(InventoryLayout.firstFreeSpellSlot({ Spells = { item(TOME), false } }, 2)).toBe(2)
				expect(InventoryLayout.firstFreeSpellSlot({ Spells = { item(TOME), item(TOME) } }, 2)).toBe(1)
			end
		)

		it("the comparison picks the item of the same slot (or none for an empty slot)", function()
			local wand = item("Wand_Oak")
			local equipped = { Spells = { item(TOME), false }, Wand = wand, Armor = false }
			expect(InventoryLayout.equippedFor(equipped, item("Wand_Willow"), 2)).toBe(wand)
			expect(InventoryLayout.equippedFor(equipped, item("Armor_ApprenticeRobe"), 2)).toBe(nil)
			expect(InventoryLayout.equippedFor(equipped, item(TOME), 2)).toBe(nil) -- slot 2 is empty
			expect(InventoryLayout.equippedFor(equipped, item(HEAL), 2)).toBe(nil)
		end)
	end)

	describe("0.48 Inventory | protection (DESIGN §0: death, arrest, pouch, vaults, sigils)", function()
		local function fate(location: string, it_: any, ctx: any): string
			local f = InventoryLayout.fate(location, it_, ctx)
			return `{f.death}/{f.arrest}/{f.level}`
		end
		it("vaults are never lost; the recovery inbox is pending", function()
			for _, ctx in { { inRun = false }, { inRun = true, state = "Red" } } do
				expect(fate("Stash", item(BIG), ctx)).toBe("Kept/Kept/Safe")
				expect(fate("Eternal", item(BIG), ctx)).toBe("Kept/Kept/Safe")
			end
			expect(fate("Recovery", item(BIG), { inRun = false })).toBe("Pending/Pending/Pending")
		end)

		it("in a hub, equipped and packed items are safe now and at risk on the next expedition", function()
			expect(fate("Equipped", item("Wand_Oak"), { inRun = false })).toBe("NextRun/Kept/Guarded")
			expect(fate("Packed", item(BIG), { inRun = false })).toBe("NextRun/Kept/Guarded")
		end)

		it("a Ghost risks nothing; found loot would still be taken on a later arrest", function()
			local found = item(BIG)
			expect(fate("Equipped", item("Wand_Oak"), { inRun = true, state = "Ghost" })).toBe("Protected/Kept/Guarded")
			expect(fate("Carried", found, { inRun = true, state = "Ghost", brought = {} })).toBe(
				"Protected/Confiscated/AtRisk"
			)
		end)

		it("Red: death loses equipped and carried (bound = free); arrest keeps gear and what was brought", function()
			local brought = item(BIG)
			local found = item(BIG)
			local ctx = { inRun = true, state = "Red", brought = { [brought.uid] = true } }
			expect(fate("Equipped", item("Wand_Oak"), ctx)).toBe("Lost/Kept/AtRisk")
			expect(fate("Equipped", item("Wand_Oak", { bound = true }), ctx)).toBe("LostFree/Kept/Free")
			expect(fate("Carried", brought, ctx)).toBe("Lost/Kept/AtRisk")
			expect(fate("Carried", found, ctx)).toBe("Lost/Confiscated/AtRisk")
		end)

		it("an armed Restoration Sigil may restore what was brought, never bound or found items", function()
			local brought = item(BIG)
			local found = item(BIG)
			local ctx = { inRun = true, state = "Red", brought = { [brought.uid] = true }, sigilArmed = true }
			expect(fate("Carried", brought, ctx)).toBe("Restorable/Kept/Insured")
			expect(fate("Equipped", item("Wand_Oak"), ctx)).toBe("Restorable/Kept/Insured")
			expect(fate("Carried", found, ctx)).toBe("Lost/Confiscated/AtRisk")
			expect(fate("Equipped", item("Wand_Oak", { bound = true }), ctx)).toBe("LostFree/Kept/Free")
		end)

		it("the Soulbound Pouch survives death; on arrest what was found this run is taken", function()
			local brought = item(HEAL)
			local found = item(HEAL)
			local ctx = { inRun = true, state = "Red", brought = { [brought.uid] = true } }
			expect(fate("Pouch", brought, ctx)).toBe("Kept/Kept/Safe")
			expect(fate("Pouch", found, ctx)).toBe("Kept/Confiscated/AtRisk")
			expect(fate("Pouch", found, { inRun = false })).toBe("Kept/Kept/Safe")
		end)

		it("Watch duty costs nothing", function()
			local ctx = { inRun = true, state = "Police", brought = {} }
			expect(fate("Equipped", item("Wand_Oak"), ctx)).toBe("Kept/Kept/Safe")
			expect(fate("Carried", item(BIG), ctx)).toBe("Kept/Kept/Safe")
		end)
	end)

	describe("0.48 Inventory | actions (intents only; the server re-checks)", function()
		local hub = { inRun = false, hub = true, map = false, storage = true, pouchFree = 1, eternalFree = 3 }
		local run = { inRun = true, hub = false, map = true, storage = true, pouchFree = 1, eternalFree = 3 }
		local function actions(location: string, it_: any, ctx: any): string
			return table.concat(InventoryLayout.actions(location, it_, ctx), ",")
		end

		it("in a hub: equip / pack / vault from the stash, unequip, unpack, out of the vaults, claim", function()
			expect(actions("Stash", item("Wand_Oak"), hub)).toBe("Equip,Pack,ToEternal")
			expect(actions("Stash", item("Wand_Oak", { bound = true }), hub)).toBe("Equip,Pack")
			expect(actions("Stash", item(HEAL), hub)).toBe("Pack")
			local tome = item(TOME)
			local study = table.clone(hub) :: any
			study.studyable = { [tome.uid] = true }
			expect(actions("Stash", tome, study)).toBe("Equip,Pack,Study")
			expect(actions("Equipped", item("Wand_Oak"), hub)).toBe("Unequip")
			expect(actions("Packed", item(BIG), hub)).toBe("Unpack")
			expect(actions("Pouch", item(HEAL), hub)).toBe("FromPouch")
			expect(actions("Eternal", item(BIG), hub)).toBe("FromEternal")
			expect(actions("Recovery", item(BIG), hub)).toBe("Claim")
			-- a full vault offers no "into the vault"
			local full = table.clone(hub) :: any
			full.eternalFree = 0
			expect(actions("Stash", item("Wand_Oak"), full)).toBe("Equip,Pack")
		end)

		it("on an expedition: equip from the bag, use, pouch, drop; no stash, vault or unequip", function()
			expect(actions("Carried", item("Wand_Oak"), run)).toBe("Equip,Drop")
			expect(actions("Carried", item(HEAL), run)).toBe("Use,ToPouch,Drop")
			expect(actions("Carried", item(BIG), run)).toBe("Drop") -- too large for the pouch
			expect(actions("Carried", item(HEAL, { bound = true }), run)).toBe("Use,ToPouch")
			expect(actions("Carried", item("SpellScroll_FireBomb"), run)).toBe("ToPouch,Drop") -- aimed: quick slot
			expect(actions("Equipped", item("Wand_Oak"), run)).toBe("")
			expect(actions("Stash", item("Wand_Oak"), run)).toBe("")
			expect(actions("Eternal", item(BIG), run)).toBe("")
			expect(actions("Recovery", item(BIG), run)).toBe("")
			expect(actions("Pouch", item(HEAL), run)).toBe("FromPouch")
		end)

		it("without the storage feature there are no pouch or vault actions; unidentified items don't equip", function()
			local plain = table.clone(hub) :: any
			plain.storage = false
			expect(actions("Stash", item("Wand_Oak"), plain)).toBe("Equip,Pack")
			expect(actions("Pouch", item(HEAL), plain)).toBe("")
			expect(actions("Stash", { uid = "x", id = "Unidentified_Relic", u = true, slots = 1 }, hub)).toBe("Pack")
		end)

		it("pouch and vault kinds mirror the server's StorageRules for every item template", function()
			for kind in StorageRules.PouchKinds do
				expect(`{kind}:{InventoryLayout.PouchKinds[kind] == true}`).toBe(`{kind}:true`)
			end
			for kind in InventoryLayout.PouchKinds do
				expect(`{kind}:{StorageRules.PouchKinds[kind] == true}`).toBe(`{kind}:true`)
			end
			for kind in StorageRules.EternalKinds do
				expect(`{kind}:{InventoryLayout.EternalKinds[kind] == true}`).toBe(`{kind}:true`)
			end
			for kind in InventoryLayout.EternalKinds do
				expect(`{kind}:{StorageRules.EternalKinds[kind] == true}`).toBe(`{kind}:true`)
			end
			local checked = 0
			for id in Items do
				if type(id) == "string" then
					for _, bound in { false, true } do
						local it_ = { uid = "x", id = id, bound = bound }
						expect(`{id}:{InventoryLayout.canPouch(it_)}`).toBe(`{id}:{(StorageRules.canPouch(it_))}`)
						expect(`{id}:{InventoryLayout.canEternal(it_)}`).toBe(`{id}:{(StorageRules.canEternal(it_))}`)
					end
					checked += 1
				end
			end
			expect(checked).toBeAtLeast(100)
		end)
	end)

	describe("0.48 Inventory | spells (learned, equipped, available, locked, mastered)", function()
		it("mastery ranks follow the configured thresholds", function()
			expect(InventoryLayout.masteryRank(0)).toBe(1)
			expect(InventoryLayout.masteryRank(nil)).toBe(1)
			expect(InventoryLayout.masteryRank(Progression03.MasteryRanks[2])).toBe(2)
			expect(InventoryLayout.masteryRank(10 ^ 9)).toBe(#Progression03.MasteryRanks)
		end)

		it("a spell is equipped, studyable, learned, held, unknown (away from the Spellbook) or locked", function()
			local base = {
				equipped = { FrostBolt = true },
				learned = { Fireball = true },
				held = { Spark = true },
				studyable = { Gust = true },
				mastery = { Fireball = Progression03.MasteryRanks[3] },
			}
			expect(InventoryLayout.spellState("FrostBolt", base).state).toBe("Equipped")
			expect(InventoryLayout.spellState("Gust", base).state).toBe("Studyable")
			local fireball = InventoryLayout.spellState("Fireball", base)
			expect(fireball.state).toBe("Learned")
			expect(fireball.mastered).toBe(true)
			expect(fireball.rank).toBe(3)
			expect(InventoryLayout.spellState("Spark", base).state).toBe("Held")
			expect(InventoryLayout.spellState("Nothing", base).state).toBe("Locked")
			local away = table.clone(base) :: any
			away.learned = nil
			expect(InventoryLayout.spellState("Fireball", away).state).toBe("Unknown")
			expect(InventoryLayout.spellState("Spark", away).state).toBe("Held")
			expect(InventoryLayout.spellState("FrostBolt", away).state).toBe("Equipped")
		end)
	end)

	describe("0.48 Inventory | text keys built at runtime", function()
		it("every place, fate, level, action, status, slot and spell state has player text", function()
			local keys: { string } = {}
			local function need(prefix: string, list: { string })
				for _, name in list do
					table.insert(keys, `{prefix}{name}`)
				end
			end
			need("Ui.Inventory.Where.", { "Equipped", "Carried", "Packed", "Pouch", "Stash", "Eternal", "Recovery" })
			need("Ui.Inventory.Death.", { "Kept", "Lost", "LostFree", "Restorable", "Protected", "NextRun", "Pending" })
			need("Ui.Inventory.Arrest.", { "Kept", "Confiscated", "Pending" })
			need("Ui.Inventory.Level.", { "Safe", "Guarded", "AtRisk", "Free", "Insured", "Pending" })
			need("Ui.Inventory.Action.", {
				"Equip",
				"Unequip",
				"Pack",
				"Unpack",
				"ToPouch",
				"FromPouch",
				"ToEternal",
				"FromEternal",
				"Use",
				"Drop",
				"DropConfirm",
				"Study",
				"Claim",
			})
			for _, state in { "Hub", "Between", "Ghost", "Red", "Police" } do
				need("Ui.Inventory.Status.", { state, `{state}Body` })
			end
			need("Ui.Inventory.Slot.", { "Wand", "Armor", "Trinket", "Bag" })
			need("Ui.Inventory.SlotHow.", { "Wand", "Armor", "Trinket", "Bag", "Spell" })
			need("Ui.Inventory.Spells.State.", { "Equipped", "Studyable", "Learned", "Held", "Unknown", "Locked" })
			need("Ui.Inventory.Spells.How.", { "Buy", "Research", "Loot", "Other" })
			for _, key in keys do
				expect(`{key}:{Strings.en[key] ~= nil}`).toBe(`{key}:true`)
			end
		end)
	end)

	describe("0.48 Inventory | source rules", function()
		local controller = fs.readFile("src/client/Controllers/Common/InventoryScreenController.luau")
		local screen = fs.readFile("src/client/Util/InventoryScreen.luau")
		local spells = fs.readFile("src/client/Util/SpellScreen.luau")

		it("registers Items › Inventory and Spells › Spellbook only with Ui048 on (off in Release)", function()
			expect(string.find(controller, 'MenuPages.register("Inventory", {', 1, true) ~= nil).toBe(true)
			expect(string.find(controller, 'MenuPages.register("Spellbook", {', 1, true) ~= nil).toBe(true)
			expect(string.find(controller, 'local INVENTORY = "Inventory"', 1, true) ~= nil).toBe(true)
			expect(string.find(controller, 'local SPELLBOOK = "Spellbook"', 1, true) ~= nil).toBe(true)
			local start = string.find(controller, "function InventoryScreenController:Start()", 1, true) :: number
			local gate = string.find(controller, 'if not FeatureFlags.isEnabled("Ui048") then', start, true) :: number
			local register = string.find(controller, "MenuPages.register(", start, true) :: number
			expect(gate ~= nil and register ~= nil and gate < register).toBe(true)
			expect(Features.Flags.Ui048.default).toBe(false)
		end)

		it("client sends intent only: existing requests, no new remote, no touch button of its own", function()
			for _, source in { controller, screen, spells } do
				expect(string.find(source, 'Instance.new("RemoteEvent")', 1, true)).toBe(nil)
				expect(string.find(source, ",%s*true%s*,%s*Enum%.")).toBe(nil)
			end
			for remote in string.gmatch(screen .. spells .. controller, 'Net%.get%("([%w]+)"%)') do
				local net = fs.readFile("src/shared/Net.luau")
				expect(`{remote}:{string.find(net, `"{remote}"`, 1, true) ~= nil}`).toBe(`{remote}:true`)
			end
		end)

		it("the inventory snapshot carries the brought uids read-only (arrest keeps them)", function()
			local service = fs.readFile("src/server/Services/Common/InventoryService.luau")
			expect(string.find(service, "brought = if data.Run then data.Run.Brought else nil", 1, true) ~= nil).toBe(
				true
			)
		end)
	end)
end
