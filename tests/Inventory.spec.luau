--!strict
-- Item ownership and all-or-nothing transactions (0.25 WP3), testing the
-- pure Util/ItemLedger that InventoryService uses.
--   "Regression | ..."        intended behavior (incl. the bugs WP3 fixed)
--   "Characterization | ..."  0.2 behavior kept on purpose

local function item(uid: string, id: string, extra: { [string]: any }?): any
	local made = { uid = uid, id = id, tier = 1 }
	for k, v in extra or {} do
		made[k] = v
	end
	return made
end

local function save(): any
	return {
		Stash = {
			item("s1", "Val_A", { c = "P" }),
			item("s2", "Val_A"),
			item("s3", "Val_B"),
			item("s4", "Val_A", { bound = true }),
		},
		Packed = { item("p1", "Val_C") },
		Equipped = {
			Spells = { item("e1", "Tome_X"), false },
			Armor = false,
			Bag = item("e2", "Bag_Y"),
			Wand = false,
			Trinket = false,
		},
		Materials = { Cloth = 5, Metal = 1, Gem = 0 },
		Run = { Carried = { item("r1", "Val_B") } },
	}
end

local function deepEqual(a: any, b: any): boolean
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local c = {}
	for k, x in v do
		c[k] = deepCopy(x)
	end
	return c
end

local TEMPLATES = { Val_A = {}, Val_B = {}, Val_C = {}, Tome_X = {}, Bag_Y = {}, Out_Z = {} }

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Ledger = Runtime.require("ServerScriptService/Server/Util/ItemLedger")
	local minted = 0
	local function mint(templateId: string, bound: boolean?): any
		minted += 1
		return item(`new{minted}`, templateId, if bound then { bound = true } else nil)
	end

	describe("Regression | taking items by template", function()
		it("repeated requirements for one template are added up (0.2 passed them on the same items)", function()
			local data = save()
			-- 2 unbound Val_A exist; two entries asking for 2 each need 4
			local indices = Ledger.planTake(data.Stash, {
				{ templateId = "Val_A", count = 2 },
				{ templateId = "Val_A", count = 2 },
			})
			expect(indices).toBeNil()
			local ok = Ledger.planTake(
				data.Stash,
				{ { templateId = "Val_A", count = 1 }, { templateId = "Val_A", count = 1 } }
			)
			expect(ok ~= nil and #ok == 2).toBeTruthy()
		end)
		it("bound items are never taken", function()
			local data = save()
			expect(Ledger.planTake(data.Stash, { { templateId = "Val_A", count = 3 } })).toBeNil()
		end)
		it("counts must be whole, positive and finite", function()
			local data = save()
			for _, bad in { 0, -1, 1.5, 0 / 0, math.huge, 10 ^ 9, "2" :: any } do
				expect(Ledger.planTake(data.Stash, { { templateId = "Val_A", count = bad } })).toBeNil()
			end
		end)
	end)

	describe("Regression | transactions are all-or-nothing", function()
		local function rejectsWithoutChange(tx: any, slots: number?)
			local data = save()
			local before = deepCopy(data)
			local plan, reason = Ledger.check(data, tx, slots or 30, TEMPLATES)
			expect(plan).toBeNil()
			expect(type(reason)).toBe("string")
			expect(deepEqual(before, data)).toBe(true)
		end
		it("rejected requests change nothing", function()
			rejectsWithoutChange({ reason = "t", takeMaterials = { Cloth = 6 } }) -- short
			rejectsWithoutChange({ reason = "t", takeFromStash = { { templateId = "Val_C", count = 1 } } }) -- packed, not stash
			rejectsWithoutChange({ reason = "t", takeUid = "e1" }) -- equipped, not stash
			rejectsWithoutChange({ reason = "t", takeUid = "nope" }) -- foreign / invalid uid
			rejectsWithoutChange({ reason = "t", grantToStash = { { templateId = "Unknown" } } })
			rejectsWithoutChange({ reason = "t", spendGold = -5 })
			rejectsWithoutChange({ reason = "t", spendGold = 0 / 0 })
			rejectsWithoutChange({ reason = "t", grantMaterials = { Cloth = math.huge } })
			rejectsWithoutChange({ reason = "", grantToStash = { { templateId = "Out_Z" } } }) -- needs a reason
			rejectsWithoutChange({ reason = "t", grantToStash = { { templateId = "Out_Z" } } }, 4) -- stash full
		end)
		it("the same item can't be used twice in one request", function()
			rejectsWithoutChange({
				reason = "t",
				takeUid = "s3",
				takeFromStash = { { templateId = "Val_B", count = 1 } },
			})
		end)
		it("an accepted request moves exactly what it planned; UIDs and conditions are kept", function()
			local data = save()
			local tx = {
				reason = "Craft",
				takeMaterials = { Cloth = 2 },
				takeFromStash = { { templateId = "Val_A", count = 1 } },
				grantToStash = { { templateId = "Out_Z", count = 2 } },
				grantMaterials = { Gem = 1 },
			}
			local plan = Ledger.check(data, tx, 30, TEMPLATES)
			expect(plan ~= nil).toBeTruthy()
			local result = Ledger.apply(data, tx, plan, mint)
			expect(#result.removed).toBe(1)
			expect(result.removed[1].id).toBe("Val_A")
			expect(#result.granted).toBe(2)
			expect(data.Materials.Cloth).toBe(3)
			expect(data.Materials.Gem).toBe(1)
			-- the other Val_A (with its condition), the bound one and everything else are untouched
			local uids = {}
			for _, it in data.Stash do
				uids[it.uid] = it
			end
			local kept = if result.removed[1].uid == "s1" then "s2" else "s1"
			expect(uids[kept] ~= nil).toBeTruthy()
			expect(uids.s4.bound).toBe(true)
			expect(uids.s3 ~= nil).toBeTruthy()
			expect(data.Run.Carried[1].uid).toBe("r1")
			expect(data.Equipped.Bag.uid).toBe("e2")
		end)
		it("item conservation: no UID appears twice and nothing vanishes", function()
			local data = save()
			local tx = { reason = "Salvage", takeUid = "s3", grantMaterials = { Metal = 2 } }
			local plan = Ledger.check(data, tx, 30, TEMPLATES)
			local result = Ledger.apply(data, tx, plan, mint)
			expect(result.removed[1].uid).toBe("s3")
			local audit = Ledger.audit(data, TEMPLATES)
			expect(audit.ok).toBe(true)
			expect(audit.count).toBe(7) -- 8 items before (4 stash, 1 packed, 1 spell, 1 bag, 1 carried), s3 gone
		end)
		it("two competing requests for the last item: the second is rejected", function()
			local data = save()
			local tx = { reason = "t", takeFromStash = { { templateId = "Val_B", count = 1 } } }
			local first = Ledger.check(data, tx, 30, TEMPLATES)
			Ledger.apply(data, tx, first, mint)
			expect(Ledger.check(data, tx, 30, TEMPLATES)).toBeNil()
		end)
		it("force lets rewards exceed the stash size", function()
			local data = save()
			local tx = { reason = "Reward", force = true, grantToStash = { { templateId = "Out_Z" } } }
			expect(Ledger.check(data, tx, 4, TEMPLATES) ~= nil).toBeTruthy()
		end)
		it("an idempotency key applies once; the repeat gets the first result", function()
			local store = {}
			local runs = 0
			local first = Ledger.once(store, "receipt-1", function()
				runs += 1
				return { granted = 1 }
			end)
			local second, repeated = Ledger.once(store, "receipt-1", function()
				runs += 1
				return { granted = 2 }
			end)
			expect(runs).toBe(1)
			expect(repeated).toBe(true)
			expect(second).toBe(first)
		end)
		it("a failed attempt doesn't burn the key", function()
			local store = {}
			Ledger.once(store, "k", function()
				return nil
			end)
			local result = Ledger.once(store, "k", function()
				return "ok"
			end)
			expect(result).toBe("ok")
		end)
	end)

	describe("Regression | inventory audit (report, never delete)", function()
		it("finds duplicate UIDs across stash, equipment and the bag", function()
			local data = save()
			table.insert(data.Run.Carried, item("s1", "Val_A"))
			data.Equipped.Armor = item("s1", "Val_A")
			local audit = Ledger.audit(data, TEMPLATES)
			expect(audit.ok).toBe(false)
			expect(#audit.duplicates).toBe(1)
			expect(#audit.duplicates[1].places).toBe(3)
		end)
		it("reports malformed items and retired templates without touching them", function()
			local data = save()
			table.insert(data.Stash, { id = "Val_A" })
			table.insert(data.Stash, item("old", "Retired_Thing"))
			local before = deepCopy(data)
			local audit = Ledger.audit(data, TEMPLATES)
			expect(#audit.malformed).toBe(1)
			expect(#audit.unknownTemplates).toBe(1)
			expect(deepEqual(before, data)).toBe(true)
		end)
		it("a clean save passes", function()
			expect(Ledger.audit(save(), TEMPLATES).ok).toBe(true)
		end)
	end)

	describe("Characterization | extraction overflow (0.2 rule kept)", function()
		it("everything carried home goes into the stash, even past its size; UIDs kept", function()
			local stash = { item("a", "Val_A"), item("b", "Val_A") }
			local carried = { item("c", "Val_B"), item("d", "Val_B") }
			local moved = Ledger.moveAll(carried, stash)
			expect(#moved).toBe(2)
			expect(#carried).toBe(0)
			expect(#stash).toBe(4)
			expect(stash[4].uid).toBe("d")
		end)
	end)

	describe("Regression | read-only views", function()
		it("other services get frozen deep copies", function()
			local data = save()
			local view = Ledger.readOnly(data.Stash)
			expect(table.isfrozen(view)).toBe(true)
			expect(table.isfrozen(view[1])).toBe(true)
			expect(pcall(function()
				view[1].uid = "hacked"
			end)).toBe(false)
			expect(data.Stash[1].uid).toBe("s1")
		end)
	end)
end
