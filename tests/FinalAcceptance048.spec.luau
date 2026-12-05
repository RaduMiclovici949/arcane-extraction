--!strict
-- 0.48 final founder acceptance (2026-12-05, FA-0.48-04 / FA-0.48-05):
--   * OQ-ENTRY-01: the free initial awakening uses the approved odds
--     10 / 20 / 30 / 23 / 12 / 4 / 1 % (every rarity, Divine included);
--   * OQ-ENTRY-02: 3 starting lineage slots, 99 per permanent slot (mock
--     only), at most 49 lineage slots = every unique lineage; Ascension keeps
--     purchased capacity; real Robux stays off;
--   * menu input isolation: a press on the interface or with a modal open
--     never casts (Shared/Util/CastGuardRules, client/Util/CastGuard);
--   * the Tavern hall is a non-casting space, training corner excepted
--     (Shared/Util/CastZones, flag IndoorMagic048): refused before mana or
--     cooldown, with a throttled Tavern keeper line.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox") :: any
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Vector3, CFrame = roblox.Vector3, roblox.CFrame
	local Identity = Runtime.require(Shared .. "Config/Identity")
	local Lineages = Runtime.require(Shared .. "Config/Lineages")
	local Products = Runtime.require(Shared .. "Config/Products")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local CastZoneConfig = Runtime.require(Shared .. "Config/CastZones048")
	local CastZones = Runtime.require(Shared .. "Util/CastZones")
	local CastGuardRules = Runtime.require(Shared .. "Util/CastGuardRules")
	local IdentityRules = Runtime.require(Server .. "Util/IdentityRules")
	local Ascension = Runtime.require(Server .. "Util/Ascension")

	local function lineageCount(): number
		local n = 0
		for _ in (Lineages.ById or Lineages) do
			n += 1
		end
		return n
	end

	describe("0.48 final acceptance | FA-0.48-04 lineage decisions", function()
		it("OQ-ENTRY-01: the approved initial-roll odds, every rarity, 100 % in total", function()
			local odds = Identity.InitialRollOdds
			local approved =
				{ Common = 10, Uncommon = 20, Rare = 30, Epic = 23, Legendary = 12, Mythical = 4, Divine = 1 }
			local total = 0
			for rarity, percent in approved do
				expect(odds[rarity]).toBe(percent)
				total += odds[rarity]
			end
			expect(total).toBe(100)
		end)

		it("OQ-ENTRY-02: 3 starting slots, 99 per permanent slot, 49 slots at most = every lineage", function()
			expect(1 + Identity.ArchiveBase).toBe(3)
			local product = Products.BySku.ArchiveSlot
			expect(product.displayPrice).toBe(99)
			expect(1 + Identity.ArchiveBase + product.cap).toBe(49)
			expect(1 + Identity.ArchiveMax).toBe(49)
			expect(lineageCount()).toBe(49)
			-- purchases alone reach the maximum; ranks never push past it
			expect(IdentityRules.archiveCapacity(product.cap, 0)).toBe(Identity.ArchiveMax)
			expect(IdentityRules.archiveCapacity(product.cap, 10)).toBe(Identity.ArchiveMax)
		end)

		it("Ascension keeps purchased lineage capacity and the archive", function()
			expect(table.find(Ascension.Reset, "Entitlements")).toBe(nil)
			local data: any = Saves.ByVersion[35]()
			data.Entitlements = data.Entitlements or { Owned = {} }
			data.Entitlements.Owned = data.Entitlements.Owned or {}
			data.Entitlements.Owned.ArchiveSlot = 7
			data.Ascension = data.Ascension or { Rank = 0, Lineage = 0 }
			local before = IdentityRules.archiveCapacity(7, data.Ascension.Rank)
			Ascension.apply(data, 100)
			expect(data.Entitlements.Owned.ArchiveSlot).toBe(7)
			expect(IdentityRules.archiveCapacity(data.Entitlements.Owned.ArchiveSlot, data.Ascension.Rank) >= before).toBe(
				true
			)
		end)

		it("real Robux stays off: Monetization is off in Release and in the Gameplay profile", function()
			expect(Features.Flags.Monetization.default).toBe(false)
			expect(Features.Profiles.Gameplay.Monetization).toBe(false)
		end)
	end)

	describe("0.48 final acceptance | menu input never casts", function()
		local view = { x = 1600, y = 900 }
		local function hit(className: string, transparency: number, w: number, h: number)
			return { className = className, backgroundTransparency = transparency, sizeX = w, sizeY = h }
		end
		it("an open modal (book, station window, sheet) blocks every cast", function()
			expect(CastGuardRules.blocked(true, false, {}, view.x, view.y)).toBe(true)
			expect(CastGuardRules.blocked(true, true, {}, view.x, view.y)).toBe(true)
		end)
		it("a press on a button, text box or solid panel never casts", function()
			for _, className in { "TextButton", "ImageButton", "TextBox" } do
				expect(CastGuardRules.blocked(false, false, { hit(className, 1, 40, 40) }, view.x, view.y)).toBe(true)
			end
			expect(CastGuardRules.blocked(false, false, { hit("Frame", 0, 600, 400) }, view.x, view.y)).toBe(true)
		end)
		it("the world still casts: transparent overlays, full-screen layers, a locked mouse", function()
			expect(CastGuardRules.blocked(false, false, {}, view.x, view.y)).toBe(false)
			expect(CastGuardRules.blocked(false, false, { hit("TextLabel", 1, 300, 40) }, view.x, view.y)).toBe(false)
			expect(CastGuardRules.blocked(false, false, { hit("Frame", 0, 1600, 900) }, view.x, view.y)).toBe(false)
			expect(CastGuardRules.blocked(false, true, { hit("TextButton", 0, 40, 40) }, view.x, view.y)).toBe(false)
		end)
		it("the entry screens (main menu, Characters, Awakening, school) block casts", function()
			local source = fs.readFile("src/client/Util/CastGuard.luau")
			expect(string.find(source, '{ "EntryMenu", "EntryBack" }', 1, true) ~= nil).toBe(true)
			local menu = fs.readFile("src/client/Controllers/Tavern/MainMenuController.luau")
			expect(string.find(menu, 'Ui.screen("EntryMenu"', 1, true) ~= nil).toBe(true)
			expect(string.find(menu, 'Ui.screen("EntryBack"', 1, true) ~= nil).toBe(true)
			for _, name in { "AwakeningController", "SchoolSelectController", "CharacterSelectController" } do
				local screen = fs.readFile(`src/client/Controllers/Tavern/{name}.luau`)
				expect(string.find(screen, "Ui.screen(", 1, true) == nil).toBe(true) -- drawn inside EntryMenu
			end
		end)
		it("InputController asks the guard before every cast it starts", function()
			local source = fs.readFile("src/client/Controllers/Common/InputController.luau")
			local body = string.match(source, "local function castState%(.-\nend\n") or ""
			local guard = string.find(body, "CastGuard.allows(input)", 1, true)
			local first = string.find(body, "TryCast", 1, true)
			local placement = string.find(body, "BeginPlacement", 1, true)
			expect(guard ~= nil and first ~= nil and placement ~= nil).toBe(true)
			expect(guard < first and guard < placement).toBe(true)
			-- no other TryCast call outside castState
			local _, count = string.gsub(source, "SpellController:TryCast%(", "")
			local _, inBody = string.gsub(body, "SpellController:TryCast%(", "")
			expect(count).toBe(inBody)
		end)
	end)

	describe("0.48 final acceptance | no live casting inside the Tavern", function()
		-- the generated hall: 96 x 72, 18 high (+2), centred on the origin; stand at (-36, 1.2, 8)
		local hall = { cframe = CFrame.new(0, 9, 0), size = Vector3.new(96, 20, 72) }
		local stand = Vector3.new(-36, 1.2, 8)
		local radius = CastZoneConfig.PracticeRadius
		it("inside the hall, away from the training corner: refused", function()
			expect(CastZones.blocked(Vector3.new(0, 3, 0), { hall }, { stand }, radius)).toBe(true)
			expect(CastZones.blocked(Vector3.new(30, 3, -20), { hall }, { stand }, radius)).toBe(true)
		end)
		it("the training corner keeps the tutorial, the Ward lane and the wand trial", function()
			expect(CastZones.blocked(stand + Vector3.new(0, 2, 6), { hall }, { stand }, radius)).toBe(false)
			-- the Ward lesson lane: 12 studs from the stand, 10 long (Config/Prologue048)
			expect(CastZones.blocked(stand + Vector3.new(0, 2, 17), { hall }, { stand }, radius)).toBe(false)
			expect(radius >= 22).toBe(true) -- Ward.leaveRange
		end)
		it("outside the hall (prologue scene, maps, the Neighborhood): unchanged", function()
			expect(CastZones.blocked(Vector3.new(0, 3, 60), { hall }, { stand }, radius)).toBe(false)
			expect(CastZones.blocked(Vector3.new(5000, 3, 5000), { hall }, { stand }, radius)).toBe(false)
			expect(CastZones.blocked(Vector3.new(0, 3, 0), {}, {}, radius)).toBe(false)
		end)
		it("a rotated hand-built volume uses its own axes", function()
			local turned =
				{ cframe = CFrame.new(0, 5, 0) * CFrame.Angles(0, math.rad(90), 0), size = Vector3.new(40, 10, 4) }
			expect(CastZones.blocked(Vector3.new(0, 5, 15), { turned }, {}, radius)).toBe(true)
			expect(CastZones.blocked(Vector3.new(15, 5, 0), { turned }, {}, radius)).toBe(false)
		end)
		it("IndoorMagic048: off in Release, on in the Gameplay profile; Features.Version 43", function()
			expect(Features.Flags.IndoorMagic048.default).toBe(false)
			expect(Features.Profiles.Gameplay.IndoorMagic048).toBe(true)
			expect(Features.Version).toBe(43)
		end)
		it("the server refuses before mana and cooldown, with a throttled keeper line", function()
			local source = fs.readFile("src/server/Services/Common/SpellService.luau")
			local ready = string.match(source, "local function readyToCast%(.-\nend\n") or ""
			expect(string.find(ready, "CastZones.blockedInWorld(root.Position)", 1, true) ~= nil).toBe(true)
			local handler = string.match(source, "local function onRequestCast%(.-\nend\n") or ""
			local readyAt = string.find(handler, "readyToCast(player", 1, true)
			local costAt = string.find(handler, "IsOnCooldown", 1, true)
			expect(readyAt ~= nil and costAt ~= nil and readyAt < costAt).toBe(true)
			local reject = string.match(source, "local function reject%(.-\nend\n") or ""
			expect(string.find(reject, "CastZoneConfig.KeeperEvery", 1, true) ~= nil).toBe(true)
			expect(CastZoneConfig.KeeperEvery >= 5).toBe(true)
			expect(type(Strings.en["SpellService.TavernNoCast"])).toBe("string")
			expect(
				string.find(Strings.en["SpellService.TavernNoCast"], "Take your magic outside, wizard.", 1, true) ~= nil
			).toBe(true)
		end)
		it("the generated Tavern tags its hall as a no-cast volume", function()
			local source = fs.readFile("src/server/Services/Tavern/TavernBuilderService.luau")
			expect(string.find(source, "CollectionService:AddTag(noCast, MapTags.NoCastZone)", 1, true) ~= nil).toBe(
				true
			)
		end)
	end)
end
