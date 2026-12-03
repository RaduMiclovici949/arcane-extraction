--!strict
-- Update 0.3 WP9: mock entitlements (duplicates, out-of-order, unknown SKU,
-- policy, caps, pending, subscriptions), odds disclosure, paid power caps,
-- no prompts on the death screen, PurchaseService exactly-once, and a static
-- proof that no real purchase path exists. "Regression | ..." = intended.

local fs = require("@lune/fs")
local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

local function luauFiles(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			luauFiles(path, out)
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, path)
		end
	end
	return out
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Entitlements = Runtime.require("ServerScriptService/Server/Util/Entitlements")
	local Products = Runtime.require("ReplicatedStorage/Shared/Config/Products")
	local FeatureFlags = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")

	local allow = { purchasesAllowed = true, paidRandomItemsAllowed = true }
	local now = 1_900_000_000

	describe("Regression | entitlement fulfilment is idempotent and bounded", function()
		it("a duplicate or out-of-order receipt is applied once", function()
			local state = Entitlements.newState()
			expect(Entitlements.fulfil(state, "r2", "Shards100", allow, now)).toBe("Granted")
			expect(Entitlements.fulfil(state, "r1", "Shards100", allow, now)).toBe("Granted")
			expect(Entitlements.fulfil(state, "r2", "Shards100", allow, now)).toBe("Duplicate")
			expect(state.Balances.AetherShards).toBe(200)
		end)
		it("unknown SKU, purchases not allowed, or paid random items restricted are rejected", function()
			local state = Entitlements.newState()
			expect(Entitlements.fulfil(state, "a", "NoSuchSku", allow, now)).toBe("Rejected")
			expect(
				Entitlements.fulfil(
					state,
					"b",
					"Shards100",
					{ purchasesAllowed = false, paidRandomItemsAllowed = true },
					now
				)
			).toBe("Rejected")
			expect(
				Entitlements.fulfil(
					state,
					"c",
					"LineageRoll",
					{ purchasesAllowed = true, paidRandomItemsAllowed = false },
					now
				)
			).toBe("Rejected")
			expect(Entitlements.fulfil(state, "", "Shards100", allow, now)).toBe("Rejected")
			expect(next(state.Balances)).toBeNil()
		end)
		it("paid power is capped: at most 6 spell slots, at most +20% max health", function()
			local state = Entitlements.newState()
			expect(Entitlements.fulfil(state, "s1", "SpellSlot5", allow, now)).toBe("Granted")
			expect(Entitlements.fulfil(state, "s2", "SpellSlot6", allow, now)).toBe("Granted")
			expect(Entitlements.fulfil(state, "s3", "SpellSlot6", allow, now)).toBe("Rejected") -- cap reached
			expect(Entitlements.spellSlots(state, 4)).toBe(6)
			expect(Entitlements.spellSlots(state, 2)).toBe(4)
			-- 0.46 A06: the retired % product can't be bought; +5 HP / +5 MP, two per stat
			expect(Entitlements.fulfil(state, "v0", "VitalityI", allow, now)).toBe("Rejected")
			for i = 1, 3 do
				Entitlements.fulfil(state, `h{i}`, "VitalityHP", allow, now)
				Entitlements.fulfil(state, `m{i}`, "VitalityMP", allow, now)
			end
			expect(Entitlements.count(state, "MaxHealth5")).toBe(2)
			expect(Entitlements.count(state, "MaxMana5")).toBe(2)
			expect(Entitlements.paidMaxHealthPct(state)).toBe(0.10)
			expect(Entitlements.paidMaxManaPct(state)).toBe(0.10)
			-- shared cap with Ascension: rank 10 (+10 pp) + 2 upgrades = 20 %, a third is redundant
			local fresh = Entitlements.newState()
			Entitlements.fulfil(fresh, "a1", "VitalityHP", allow, now)
			local before, after = Entitlements.vitalityPreview(fresh, 10, "VitalityHP")
			expect(before).toBe(0.15)
			expect(after).toBe(0.20)
			Entitlements.fulfil(fresh, "a2", "VitalityHP", allow, now)
			local b2, a2 = Entitlements.vitalityPreview(fresh, 10, "VitalityHP")
			expect(a2).toBe(b2)
		end)
		it("an undeliverable purchase is kept pending and delivered later, never lost", function()
			local state = Entitlements.newState()
			expect(Entitlements.fulfil(state, "p1", "LineageRoll", allow, now, false)).toBe("Pending")
			expect(Entitlements.fulfil(state, "p1", "LineageRoll", allow, now, true)).toBe("Duplicate")
			expect(Entitlements.claimPending(state, now)).toBe(1)
			expect(state.Balances.LineageRolls).toBe(1)
			expect(Entitlements.claimPending(state, now)).toBe(0)
		end)
		it("subscriptions extend from their current end; expiry ends them", function()
			local state = Entitlements.newState()
			Entitlements.fulfil(state, "c1", "ArchmageClub", allow, now)
			Entitlements.fulfil(state, "c2", "ArchmageClub", allow, now + 86400)
			expect(state.Subscriptions.ArchmageClub).toBe(now + 60 * 86400)
			expect(Entitlements.active(state, "ArchmageClub", now + 59 * 86400)).toBe(true)
			expect(Entitlements.active(state, "ArchmageClub", now + 61 * 86400)).toBe(false)
			expect(Products.ChronicleLevels).toBe(30)
		end)
		it("history stays bounded", function()
			local state = Entitlements.newState()
			for i = 1, Entitlements.HistoryLimit + 50 do
				Entitlements.fulfil(state, `h{i}`, "Shards100", allow, now)
			end
			expect(#state.History).toBe(Entitlements.HistoryLimit)
		end)
	end)

	describe("Regression | paid random items and prompts", function()
		it("exact odds are disclosed and sum to 100", function()
			local odds = Entitlements.odds("LineageRoll")
			local total = 0
			for _, value in odds do
				total += value
			end
			expect(math.abs(total - 100) < 1e-9).toBe(true)
			expect(odds.Divine > 0).toBe(true) -- premium-only rarities are disclosed
			expect(Entitlements.odds("Shards100")).toBeNil()
		end)
		it("never prompt on the death screen, in the tutorial, or when policy forbids", function()
			expect(Entitlements.canPrompt({ screen = "Death" }, allow)).toBe(false)
			expect(Entitlements.canPrompt({ screen = "Shop", inTutorial = true }, allow)).toBe(false)
			expect(
				Entitlements.canPrompt(
					{ screen = "Shop" },
					{ purchasesAllowed = false, paidRandomItemsAllowed = false }
				)
			).toBe(false)
			expect(Entitlements.canPrompt({ screen = "Shop" }, allow)).toBe(true)
		end)
	end)

	describe("Regression | no real purchases are possible in 0.3", function()
		it("the source has no receipt handler and no purchase prompt", function()
			local forbidden = { "ProcessReceipt", "PromptProductPurchase", "PromptGamePassPurchase", "PromptPurchase(" }
			for _, path in luauFiles("src", {}) do
				if not string.find(path, "Packages", 1, true) then
					local source = fs.readFile(path)
					for _, word in forbidden do
						if string.find(source, word, 1, true) then
							error(`{path} contains {word}`)
						end
					end
				end
			end
		end)
		it("the mock path is off by default", function()
			expect(FeatureFlags.isEnabled("Monetization")).toBe(false)
		end)
	end)

	describe("Regression | PurchaseService mock purchase, exactly once", function()
		it("a retried receipt grants once; sigil packs land in the sigil balance", function()
			FeatureFlags._set("Monetization", true)
			local data = Saves.ByVersion[14]()
			data.Receipts = {}
			data.Sigils.Credits = 0
			local env = Services.engine(Runtime)
			local player = Services.player(21, nil)
			local registry: any = {
				DataService = {
					GetData = function()
						return data
					end,
				},
			}
			local receipts =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReceiptService", env, {})
			receipts:Init(registry)
			registry.ReceiptService = receipts
			registry.SigilService = { -- the owner of Sigils (found in the Studio integration run)
				AddCredits = function(_, _, amount)
					data.Sigils.Credits += amount
					return true
				end,
			}
			local service = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/PurchaseService",
				env,
				{ FeatureFlags = FeatureFlags }
			)
			service:Init(registry)
			expect(service:MockPurchase(player, "SigilPack3", "mock-1")).toBe("Granted")
			expect(service:MockPurchase(player, "SigilPack3", "mock-1")).toBe("Duplicate")
			expect(data.Sigils.Credits).toBe(3)
			expect(service:MockPurchase(player, "SpellSlot5", "mock-2")).toBe("Granted")
			expect(player:GetAttribute("SpellSlotsPaid")).toBe(1)
			FeatureFlags._set("Monetization", nil)
			expect(service:MockPurchase(player, "Shards100", "mock-3")).toBe("Rejected") -- flag off
		end)
	end)
end
