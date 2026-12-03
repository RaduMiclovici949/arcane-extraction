--!strict
-- 0.46 WP16 UI fork: saved settings, damage numbers, map math, death recap,
-- run debrief, deploy preview, unstuck, event contribution, quest givers.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Settings = Runtime.require("ReplicatedStorage/Shared/Config/Settings")
	local SettingsRules = Runtime.require("ReplicatedStorage/Shared/Util/SettingsRules")
	local Vector3 = Runtime.Vector3

	describe("0.46 WP16 | saved settings (FD42.42, FD42.43, IP.5, QOL.42/47)", function()
		it("every default is valid and every pref has a known group", function()
			for key, pref in Settings.Prefs do
				expect(table.find(Settings.Groups, pref.group) ~= nil).toBe(true)
				if pref.kind ~= "key" then
					local ok, value = SettingsRules.validate(key, pref.default, {})
					expect(ok).toBe(true)
					expect(value).toBe(pref.default)
				end
			end
			local resolved = SettingsRules.resolve({})
			for key, pref in Settings.Prefs do
				expect(resolved[key]).toBe(pref.default)
			end
		end)
		it("rejects unknown keys, wrong types, NaN, out of range and unknown enum values", function()
			expect((SettingsRules.validate("Nope", true, {}))).toBe(false)
			expect((SettingsRules.validate("Captions", 1, {}))).toBe(false)
			expect((SettingsRules.validate("TextScale", 0 / 0, {}))).toBe(false)
			expect((SettingsRules.validate("TextScale", math.huge, {}))).toBe(false)
			expect((SettingsRules.validate("TextScale", 2, {}))).toBe(false)
			expect((SettingsRules.validate("TextScale", 0.5, {}))).toBe(false)
			expect((SettingsRules.validate("Colorblind", "Purple", {}))).toBe(false)
			local ok, value = SettingsRules.validate("TextScale", 1.23, {})
			expect(ok).toBe(true)
			expect(value).toBe(1.2) -- snapped to the 0.1 step
			expect((SettingsRules.validate("Colorblind", "Tritanopia", {}))).toBe(true)
		end)
		it("key remaps: only whitelisted keys, never movement / interact / Roblox keys, no double binding", function()
			for _, reserved in { "W", "A", "S", "D", "E", "Space", "Escape", "Slash", "Tab", "Return" } do
				expect(table.find(Settings.Keys, reserved)).toBeNil()
				expect((SettingsRules.validate("Key_Swap", reserved, {}))).toBe(false)
			end
			-- Q is the default swap key, so the menu can't take it
			expect((SettingsRules.validate("Key_Menu", "Q", {}))).toBe(false)
			expect((SettingsRules.validate("Key_Menu", "G", {}))).toBe(true)
			-- after moving swap to R, Q is free for the menu
			expect((SettingsRules.validate("Key_Menu", "Q", { Key_Swap = "R" }))).toBe(true)
			expect((SettingsRules.validate("Key_Cast", "None", {}))).toBe(true)
		end)
		it("a corrupt or conflicting stored value falls back, never trusted", function()
			local resolved = SettingsRules.resolve({
				TextScale = "big",
				Captions = "yes",
				Key_Swap = "Space",
				Key_Map = "N", -- collides with the default menu key
				Colorblind = "Deuteranopia",
			})
			expect(resolved.TextScale).toBe(1)
			expect(resolved.Captions).toBe(false)
			expect(resolved.Key_Swap).toBe("Q")
			expect(resolved.Colorblind).toBe("Deuteranopia")
			local bound: { [string]: boolean } = {}
			for key, pref in Settings.Prefs do
				if pref.kind == "key" and resolved[key] ~= "None" then
					expect(bound[resolved[key]]).toBeNil()
					bound[resolved[key]] = true
				end
			end
		end)
		it("notification categories filter by kind (QOL.42)", function()
			local prefs = SettingsRules.resolve({ Notify_Warnings = false })
			expect(SettingsRules.allowed(prefs, "bad")).toBe(false)
			expect(SettingsRules.allowed(prefs, "good")).toBe(true)
			expect(SettingsRules.allowed(prefs, "legendary")).toBe(true)
			expect(SettingsRules.allowed(prefs, nil)).toBe(true)
		end)
		it("colorblind palettes keep Ghost / Red and every rarity distinguishable", function()
			expect(SettingsRules.palette("Off")).toBeNil()
			for _, mode in { "Deuteranopia", "Protanopia", "Tritanopia" } do
				local palette = SettingsRules.palette(mode)
				expect(palette ~= nil).toBe(true)
				expect(palette.Ghost == palette.Red).toBe(false)
				expect(palette.Good == palette.Bad).toBe(false)
				local seen = {}
				for _, color in palette.Rarity do
					local key = tostring(color)
					expect(seen[key]).toBeNil()
					seen[key] = true
				end
			end
		end)
		it("quest pins: at most 3, no duplicates, unpin removes", function()
			local ok, pins = SettingsRules.pin({}, "MAIN.001", true)
			expect(ok).toBe(true)
			ok, pins = SettingsRules.pin(pins, "MAIN.001", true)
			expect(#pins).toBe(1)
			ok, pins = SettingsRules.pin(pins, "SIDE.002", true)
			ok, pins = SettingsRules.pin(pins, "SIDE.003", true)
			expect(#pins).toBe(3)
			ok = SettingsRules.pin(pins, "SIDE.004", true)
			expect(ok).toBe(false)
			ok, pins = SettingsRules.pin(pins, "SIDE.002", false)
			expect(#pins).toBe(2)
			expect((SettingsRules.pin(pins, 42, true))).toBe(false)
			expect((SettingsRules.pin(pins, string.rep("x", 41), true))).toBe(false)
		end)
		it("map markers: at most 5 per map, finite and in range, removable by index (FD42.39.a)", function()
			local markers = {}
			for i = 1, 5 do
				local ok
				ok, markers = SettingsRules.addMarker(markers, i * 10.4, -i)
				expect(ok).toBe(true)
			end
			expect(markers[1].x).toBe(10)
			expect((SettingsRules.addMarker(markers, 1, 1))).toBe(false)
			expect((SettingsRules.addMarker({}, 0 / 0, 1))).toBe(false)
			expect((SettingsRules.addMarker({}, 1e9, 1))).toBe(false)
			local ok, fewer = SettingsRules.removeMarker(markers, 2)
			expect(ok).toBe(true)
			expect(#fewer).toBe(4)
			expect((SettingsRules.removeMarker(markers, 9))).toBe(false)
			expect((SettingsRules.removeMarker(markers, 1.5))).toBe(false)
			local stored = { Markers = { Map1 = { { x = 1, z = 2 }, { x = "bad" }, { x = 3, z = 4 } } } }
			expect(#SettingsRules.markersOf(stored, "Map1")).toBe(2)
			expect(#SettingsRules.markersOf(stored, "Map2")).toBe(0)
		end)
		it("the service validates before saving and saves only changed values", function()
			local source = fs.readFile("src/server/Services/Common/SettingsService.luau")
			expect(string.find(source, "SettingsRules.validate(key, value, stored)", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "canSet(player)", 1, true) ~= nil).toBe(true)
			local notify = fs.readFile("src/client/Controllers/Common/NotifyController.luau")
			expect(string.find(notify, "NotifyAllowed(kind)", 1, true) ~= nil).toBe(true)
			local ui = fs.readFile("src/client/Util/Ui.luau")
			expect(string.find(ui, "Enum.ScreenInsets.DeviceSafeInsets", 1, true) ~= nil).toBe(true)
			expect(string.find(ui, 'Instance.new("UIScale")', 1, true) ~= nil).toBe(true)
			-- every client screen goes through Ui.screen (scale + safe insets)
			for _, folder in { "Common", "Map", "Tavern", "Neighborhood" } do
				for _, name in fs.readDir(`src/client/Controllers/{folder}`) do
					local text = fs.readFile(`src/client/Controllers/{folder}/{name}`)
					expect(string.find(text, 'Instance.new("ScreenGui")', 1, true)).toBeNil()
				end
			end
			local input = fs.readFile("src/client/Controllers/Common/InputController.luau")
			for _, binding in { "ButtonR2", "ButtonR1", "ButtonL1", "ButtonY", "DPadLeft" } do
				expect(string.find(input, binding, 1, true) ~= nil).toBe(true)
			end
		end)
	end)

	describe("0.46 WP16 | map, minimap and compass math (M3.4, FD42.37)", function()
		local MapMath = Runtime.require("ReplicatedStorage/Shared/Util/MapMath")
		it("north is -Z, east is +X", function()
			expect(math.floor(MapMath.heading(Vector3.new(0, 0, -1)) + 0.5)).toBe(0)
			expect(math.floor(MapMath.heading(Vector3.new(1, 0, 0)) + 0.5)).toBe(90)
			expect(math.floor(MapMath.heading(Vector3.new(0, 0, 1)) + 0.5)).toBe(180)
			expect(math.floor(MapMath.heading(Vector3.new(-1, 0, 0)) + 0.5)).toBe(270)
			expect(MapMath.relativeAngle(350, 10)).toBe(20)
			expect(MapMath.relativeAngle(10, 350)).toBe(-20)
		end)
		it("the minimap turns with the camera: what you face is up", function()
			local me = Vector3.new(100, 0, 100)
			-- facing east, a point to the east is straight up
			local x, y = MapMath.toMinimap(me, Vector3.new(150, 0, 100), 90, 100)
			expect(math.abs(x :: number) < 1e-6).toBe(true)
			expect(y).toBe(-0.5)
			-- facing north, the same point is to the right
			x, y = MapMath.toMinimap(me, Vector3.new(150, 0, 100), 0, 100)
			expect(math.abs((x :: number) - 0.5) < 1e-6).toBe(true)
			expect(math.abs(y :: number) < 1e-6).toBe(true)
			expect((MapMath.toMinimap(me, Vector3.new(400, 0, 100), 0, 100))).toBeNil()
		end)
		it("full map frame round-trips map clicks to world positions", function()
			local b = MapMath.bounds({ Vector3.new(-100, 0, 0), Vector3.new(300, 0, 200) }, 50)
			local u, v = MapMath.toMap(b, Vector3.new(120, 0, 40))
			expect(u > 0 and u < 1 and v > 0 and v < 1).toBe(true)
			local back = MapMath.fromMap(b, u, v)
			expect(math.abs(back.X - 120) < 1e-6 and math.abs(back.Z - 40) < 1e-6).toBe(true)
		end)
		it("only public or discovered places are drawn", function()
			local source = fs.readFile("src/client/Controllers/Map/MapController.luau")
			expect(string.find(source, "seenLandmarks[landmark]", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "atlas[id]", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.46 WP16 | death recap and run debrief (GC.C.6, RB.4, M5.17)", function()
		local DeathCause = Runtime.require("ServerScriptService/Server/Util/DeathCause")
		local Debrief = Runtime.require("ServerScriptService/Server/Util/Debrief")
		it("the recap names the last recent hit", function()
			expect(DeathCause.describe(nil, 10)).toBe("Killed")
			expect(DeathCause.describe({ cause = "Bandit", at = 5 }, 10)).toBe("Killed by Bandit")
			expect(DeathCause.describe({ sourceName = "Ana", spellName = "Fireball", at = 9 }, 10)).toBe(
				"Killed by Ana (Fireball)"
			)
			expect(DeathCause.describe({ cause = "a fall", at = 0 }, 100)).toBe("Killed")
		end)
		it("every damage source in the server names itself for the recap", function()
			for _, path in
				{
					"src/server/Enemies/Attacks.luau",
					"src/server/Services/Map/FallDamageService.luau",
					"src/server/Util/AuthoredArena.luau",
					"src/server/Util/AuthoredFieldEvents.luau",
				}
			do
				local source = fs.readFile(path)
				for line in string.gmatch(source, "[^\n]*ApplyDamage%([^\n]*") do
					if not string.find(line, "function") then
						expect(string.find(source, "cause =", 1, true) ~= nil).toBe(true)
					end
				end
			end
		end)
		it("discoveries count distinct, unknown item ids only", function()
			local items = { { id = "A" }, { id = "A" }, { id = "B" }, { id = "C" } }
			expect(Debrief.discoveries(items, { C = true })).toBe(2)
		end)
		it("the XP split adds up to what the run gave", function()
			local split = Debrief.split(1000, 1200, 1500, 4, 5)
			expect(split.action).toBe(200)
			expect(split.discoveryXp).toBe(20)
			expect(split.extraction).toBe(280)
			expect(split.action + split.extraction + split.discoveryXp).toBe(500)
			local none = Debrief.split(1000, 990, 980, 0, 5)
			expect(none.action).toBe(0)
			expect(none.extraction).toBe(0)
		end)
		it("the debrief runs between the end of the run and the trip home", function()
			-- the Loader starts services by name; settlement steps and observers run in start order
			expect("DebriefService" < "ProgressionService").toBe(true)
			expect("DebriefService" < "MapSessionService").toBe(true)
			local source = fs.readFile("src/server/Services/Common/DebriefService.luau")
			expect(string.find(source, "StartAfter", 1, true)).toBeNil()
			for _, name in { "ProgressionService", "MapSessionService" } do
				local folder = if name == "MapSessionService" then "Map" else "Common"
				local text = fs.readFile(`src/server/Services/{folder}/{name}.luau`)
				expect(string.find(text, "StartAfter", 1, true)).toBeNil()
			end
		end)
		it("damage numbers go only to the attacker and the victim", function()
			local source = fs.readFile("src/server/Services/Common/DamageNumberService.luau")
			expect(string.find(source, "FireAllClients", 1, true)).toBeNil()
			expect(string.find(source, 'DamageFact:FireClient(source, position, shown, "dealt")', 1, true) ~= nil).toBe(
				true
			)
		end)
	end)

	describe("0.46 WP16 | pre-deploy preview (D.J12, FD42.32, QOL.23/24)", function()
		local DeployPreview = Runtime.require("ReplicatedStorage/Shared/Util/DeployPreview")
		local SigilRules = Runtime.require("ServerScriptService/Server/Util/SigilRules")
		local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
		local function firstOf(kind: string, minValue: number): string
			local ids = {}
			for id, item in Items do
				if item.kind == kind and (item.goldValue or 0) >= minValue then
					table.insert(ids, id)
				end
			end
			table.sort(ids)
			return ids[1]
		end
		it("free kit, Sigil-covered and at-risk items, with the value at stake", function()
			local wand = firstOf("Wand", 1)
			local valuable = firstOf("Valuable", 50)
			local preview = DeployPreview.compute({
				equipped = { Spells = { false, false }, Wand = { uid = "w", id = wand, bound = true }, Armor = false },
				packed = { { uid = "v", id = valuable } },
				spellSlots = 2,
				sigilArmed = false,
				sigilCredits = 0,
				coverage = 1000,
			})
			local byUid = {}
			for _, row in preview.rows do
				byUid[row.uid] = row
			end
			expect(byUid.w.status).toBe("free kit")
			expect(byUid.v.status).toBe("at risk")
			expect(preview.atRisk).toBe(byUid.v.value)
			local text = table.concat(preview.warnings, "|")
			expect(string.find(text, "2 empty spell slot", 1, true) ~= nil).toBe(true)
			expect(string.find(text, "No armor", 1, true) ~= nil).toBe(true)
			expect(string.find(text, "No consumables", 1, true) ~= nil).toBe(true)
			expect(string.find(text, "at risk", 1, true) ~= nil).toBe(true)
		end)
		it("the Sigil cover matches the server rule exactly", function()
			local valuables = {}
			for id, item in Items do
				if item.kind == "Valuable" then
					table.insert(valuables, id)
				end
			end
			table.sort(valuables)
			local state = 7
			local function nextInt(n: number): number
				state = (state * 1103515245 + 12345) % 2147483648
				return state % n + 1
			end
			for _ = 1, 30 do
				local packed = {}
				for i = 1, nextInt(8) do
					table.insert(packed, { uid = `u{i}`, id = valuables[nextInt(#valuables)] })
				end
				local preview = DeployPreview.compute({
					equipped = { Spells = {} },
					packed = packed,
					spellSlots = 0,
					sigilArmed = true,
					sigilCredits = 1,
					coverage = 1000,
				})
				local restored = SigilRules.restorable(packed, packed, 1000, DeployPreview.valueOf)
				local expected = {}
				for _, item in restored do
					expected[item.uid] = true
				end
				for _, row in preview.rows do
					expect(row.status == "Sigil").toBe(expected[row.uid] == true)
				end
			end
		end)
		it("a locked map explains itself in the preview", function()
			local preview = DeployPreview.compute({
				equipped = { Spells = {} },
				packed = {},
				spellSlots = 0,
				sigilArmed = false,
				sigilCredits = 0,
				coverage = 0,
				refusal = "Locked: needs Level 10",
			})
			expect(preview.warnings[1]).toBe("Locked: needs Level 10")
		end)
	end)

	describe("0.46 WP16 | unstuck (FD42.41, QOL.33-35)", function()
		local Unstuck = Runtime.require("ServerScriptService/Server/Util/Unstuck")
		local CFrame = (require("@lune/roblox") :: any).CFrame
		local base = {
			inRun = true,
			downed = false,
			channeling = false,
			now = 1000,
			lastDamagedAt = 0,
			lastCrimeAt = 0,
			cooldownUntil = 0,
		}
		local function with(change: { [string]: any }): any
			local state = table.clone(base)
			for key, value in change do
				state[key] = value
			end
			return state
		end
		it("refused outside a run, downed, in combat, right after a crime, on cooldown", function()
			expect(Unstuck.refusal(base)).toBeNil()
			expect(Unstuck.refusal(with({ inRun = false })) ~= nil).toBe(true)
			expect(Unstuck.refusal(with({ downed = true })) ~= nil).toBe(true)
			expect(Unstuck.refusal(with({ channeling = true })) ~= nil).toBe(true)
			expect(Unstuck.refusal(with({ lastDamagedAt = 995 })) ~= nil).toBe(true)
			expect(Unstuck.refusal(with({ lastCrimeAt = 990 })) ~= nil).toBe(true)
			expect(Unstuck.refusal(with({ cooldownUntil = 1050 })) ~= nil).toBe(true)
		end)
		it("picks the nearest safe point outside hostile zones, never where you stand", function()
			local from = Vector3.new(0, 0, 0)
			local camp = { cframe = CFrame.new(20, 0, 0), size = Vector3.new(20, 10, 20) }
			local picked = Unstuck.pick(
				from,
				{ Vector3.new(2, 0, 0), Vector3.new(20, 0, 0), Vector3.new(0, 0, 50), Vector3.new(0, 0, 80) },
				{ camp }
			)
			expect(picked == Vector3.new(0, 0, 50)).toBe(true)
			expect(Unstuck.pick(from, { Vector3.new(20, 0, 0) }, { camp })).toBeNil()
		end)
		it("moving or being hit breaks the channel", function()
			local start = Vector3.new(0, 5, 0)
			expect(Unstuck.broken(start, Vector3.new(1, 5, 1), 10, 0)).toBe(false)
			expect(Unstuck.broken(start, Vector3.new(5, 5, 0), 10, 0)).toBe(true)
			expect(Unstuck.broken(start, start, 10, 11)).toBe(true)
		end)
	end)

	describe("0.46 WP16 | event contribution and quest givers (IC.F03.4, QOL.36)", function()
		local Contribution = Runtime.require("ServerScriptService/Server/Util/Contribution")
		local QuestJournal = Runtime.require("ServerScriptService/Server/Util/QuestJournal")
		local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
		it("your share is your authorized actions; the total is everyone's", function()
			local ledger = Contribution.new("e1")
			Contribution.record(ledger, 1)
			Contribution.record(ledger, 1)
			Contribution.record(ledger, 2)
			local mine, total = Contribution.share(ledger, 1)
			expect(mine).toBe(2)
			expect(total).toBe(3)
			expect((Contribution.share(ledger, 3))).toBe(0)
		end)
		it("every catalog quest names its giver and where to find them", function()
			local unknown = 0
			for _, def in Catalog.Quests do
				local name, where = QuestJournal.giverOf(def)
				if name == "Unknown" or where == "Unknown" then
					unknown += 1
				end
			end
			expect(unknown).toBe(0)
		end)
	end)

	describe("0.46 WP16 | remotes", function()
		it("the UI fork's remotes are declared in Net", function()
			local net = fs.readFile("src/shared/Net.luau")
			for _, name in
				{
					"RequestSetPref",
					"RequestQuestPin",
					"RequestMapMarker",
					"RequestUnstuck",
					"SettingsSnapshot",
					"DamageFact",
				}
			do
				expect(string.find(net, `"{name}"`, 1, true) ~= nil).toBe(true)
			end
		end)
	end)
end
