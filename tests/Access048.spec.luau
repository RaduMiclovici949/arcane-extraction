--!strict
-- 0.48 WP09 mobile and accessibility (flag Access048; docs/audits/0.48/ACCESS.md).
-- Pins: the touch layout (validation incl. NaN / unknown control / range /
-- extra fields, safe bounds, no overlap on every reference screen, the
-- left-handed mirror, reset, fallback, legacy prefs, Roblox frame mirror
-- math, safe-area math), the real SettingsService layout remote (flag off /
-- on, refused, reset, ack), the prefs (flagged, superseded, key conflicts),
-- audio groups, sprint hold / toggle, flight context, input kind, reading
-- pace, low-end effects, two-tap confirm, quick slots, the glossary over
-- every player string, and the source rules (registry, fonts, flag gates).

local fs = require("@lune/fs")
local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

local function luauFiles(dir: string, out: { string }): { string }
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			if name ~= "Packages" then
				luauFiles(path, out)
			end
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, path)
		end
	end
	return out
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Settings = Runtime.require(Shared .. "Config/Settings")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Data = Runtime.require(Shared .. "Config/Data")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Feedback = Runtime.require(Shared .. "Config/Feedback")
	local Access = Runtime.require(Shared .. "Config/Access")
	local TouchLayout = Runtime.require(Shared .. "Config/TouchLayout")
	local InputActions = Runtime.require(Shared .. "Config/InputActions")
	local TouchLayoutRules = Runtime.require(Shared .. "Util/TouchLayoutRules")
	local AccessRules = Runtime.require(Shared .. "Util/AccessRules")
	local SettingsRules = Runtime.require(Shared .. "Util/SettingsRules")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")

	local PRESENT = { "Cast", "Swap", "Bar" }
	local BAR = { Bar = { w = 288, h = 144 } } -- a full three-row bar (the worst case)

	local function resolve(view: any, opts: any?): any
		local o = opts or {}
		return TouchLayoutRules.resolve({
			view = view,
			layout = o.layout,
			hand = o.hand,
			moveSide = o.moveSide,
			hotbarSlots = o.slots or 4,
			present = o.present or PRESENT,
			sizes = BAR,
			legacy = o.legacy,
		})
	end

	local function inside(rect: any, view: any): boolean
		local m = TouchLayout.Margin
		return rect.x >= m - 1e-6
			and rect.y >= m - 1e-6
			and rect.x + rect.w <= view.w - m + 1e-6
			and rect.y + rect.h <= view.h - m + 1e-6
	end

	describe("0.48 WP09 | layout validation (PX06-12, 13, 20; contract C-OWN)", function()
		it("a valid entry is normalized to X / Y / S only", function()
			local ok, entry = TouchLayoutRules.validEntry("Cast", { X = 0.82345, Y = 0.7, S = 1.2 })
			expect(ok).toBe(true)
			expect(entry.X).toBe(0.823)
			expect(entry.S).toBe(1.2)
			local _, plain = TouchLayoutRules.validEntry("Swap", { X = 0.5, Y = 0.5, S = 1 })
			expect(plain.S).toBeNil() -- the default size is never stored
		end)

		it("refuses unknown controls, NaN / inf, out-of-range values, extra fields and junk", function()
			local nan = 0 / 0
			local cases: { { any } } = {
				{ "Teleport", { X = 0.5, Y = 0.5 } },
				{ 42, { X = 0.5, Y = 0.5 } },
				{ "Cast", { X = nan, Y = 0.5 } },
				{ "Cast", { X = 0.5, Y = math.huge } },
				{ "Cast", { X = -0.01, Y = 0.5 } },
				{ "Cast", { X = 0.5, Y = 1.01 } },
				{ "Cast", { X = 0.5, Y = 0.5, S = TouchLayout.MaxScale + 0.1 } },
				{ "Cast", { X = 0.5, Y = 0.5, S = TouchLayout.MinScale - 0.1 } },
				{ "Cast", { X = 0.5, Y = 0.5, S = nan } },
				{ "Cast", { X = 0.5, Y = 0.5, Owner = "me" } },
				{ "Cast", { X = "0.5", Y = 0.5 } },
				{ "Cast", "0.5,0.5" },
			}
			for index, case in cases do
				local ok = TouchLayoutRules.validEntry(case[1], case[2])
				expect(`{index} {ok}`).toBe(`{index} false`)
			end
		end)

		it("a request layout is all valid or refused as a whole; the entry count is capped", function()
			expect((TouchLayoutRules.validate({ Cast = { X = 0.8, Y = 0.6 }, Dodge = { X = 0.7, Y = 0.5 } }))).toBe(
				true
			)
			expect((TouchLayoutRules.validate({ Cast = { X = 0.8, Y = 0.6 }, Swap = { X = 0 / 0, Y = 0.5 } }))).toBe(
				false
			)
			expect((TouchLayoutRules.validate("Cast"))).toBe(false)
			local big = {}
			for i = 1, TouchLayout.MaxEntries + 1 do
				big[`k{i}`] = { X = 0.5, Y = 0.5 }
			end
			expect((TouchLayoutRules.validate(big))).toBe(false)
			expect((SettingsRules.validateLayout({}))).toBe(true) -- empty = the tested default (reset)
		end)

		it("a saved layout is cleaned entry by entry: the good ones are kept, nothing else lost", function()
			local stored = { Cast = { X = 0.8, Y = 0.6 }, Swap = { X = 0 / 0, Y = 0.5 }, Ghost = { X = 0.1, Y = 0.1 } }
			local clean = SettingsRules.layoutOf({ Layout = stored })
			expect(clean.Cast.X).toBe(0.8)
			expect(clean.Swap).toBeNil()
			expect(clean.Ghost).toBeNil()
			expect(next(SettingsRules.layoutOf({ Layout = "junk" }))).toBeNil()
			expect(next(SettingsRules.layoutOf(nil))).toBeNil()
			-- the v34 fixture's layout is valid as saved
			local save = Saves.ByVersion[Data.Template.DataVersion]()
			SaveMigrations.run(save)
			expect(type(save.Settings.Layout)).toBe("table")
			local fixture = SettingsRules.layoutOf(save.Settings)
			for id in save.Settings.Layout do
				expect(fixture[id] ~= nil).toBe(true)
			end
		end)
	end)

	describe("0.48 WP09 | layout placement: safe area, no overlap, fallback (PX06-11..15, 63)", function()
		it(
			"defaults fit every reference screen, both hands, 2 / 4 / 6 spell slots: inside, no overlap, no conflict",
			function()
				local report = {}
				for _, view in TouchLayout.ReferenceViews do
					for _, hand in { "Right", "Left" } do
						for _, slots in { 2, 4, 6 } do
							local r = resolve(view, { hand = hand, slots = slots })
							for id, placed in r.placed do
								if not inside(placed.rect, view) then
									table.insert(report, `{view.name} {hand} {slots}: {id} outside`)
								end
							end
							local overlaps = TouchLayoutRules.overlapping(r)
							if #overlaps > 0 or #r.conflicts > 0 then
								table.insert(
									report,
									`{view.name} {hand} {slots}: {table.concat(overlaps, ",")} {table.concat(
										r.conflicts,
										","
									)}`
								)
							end
							expect(r.placed.Cast ~= nil and r.placed.Swap ~= nil and r.placed.Bar ~= nil).toBe(true)
						end
					end
				end
				expect(table.concat(report, "\n")).toBe("")
			end
		)

		it("the common phone and tablet sizes keep the designed default spots (nothing moved)", function()
			for _, view in { { w = 750, h = 390 }, { w = 896, h = 414 }, { w = 1024, h = 768 }, { w = 1366, h = 1024 } } do
				local r = resolve(view, { slots = 4 })
				for id, placed in r.placed do
					expect(`{view.w}x{view.h} {id} {placed.source}`).toBe(`{view.w}x{view.h} {id} default`)
				end
			end
		end)

		it("edges are clamped into the safe area, and a spot on another control falls back to the default", function()
			local view = { w = 1024, h = 768 }
			local edge = resolve(view, { layout = { Cast = { X = 1, Y = 1, S = 1.5 } } })
			expect(inside(edge.placed.Cast.rect, view)).toBe(true)
			-- Swap saved exactly on top of Cast: Cast keeps it (placed first), Swap returns home
			local stacked = resolve(view, { layout = { Cast = { X = 0.5, Y = 0.3 }, Swap = { X = 0.5, Y = 0.3 } } })
			expect(stacked.placed.Cast.source).toBe("custom")
			expect(stacked.placed.Swap.source).toBe("fallback")
			expect(#TouchLayoutRules.overlapping(stacked)).toBe(0)
			-- a spot on Roblox's jump button / movement stick is never kept
			local jump = resolve(view, { layout = { Swap = { X = 0.9, Y = 0.83 } } })
			expect(jump.placed.Swap.source ~= "custom").toBe(true)
			expect(#TouchLayoutRules.overlapping(jump)).toBe(0)
			local stick = resolve(view, { layout = { Cast = { X = 0.1, Y = 0.8 } } })
			expect(stick.placed.Cast.source ~= "custom").toBe(true)
		end)

		it("a detached bar action gets its own spot; a never-detached one stays in the bar", function()
			local view = { w = 1024, h = 768 }
			local present = { "Cast", "Swap", "Bar", "Dodge", "Sprint" }
			local r = resolve(view, { layout = { Dodge = { X = 0.75, Y = 0.45 } }, present = present })
			expect(r.placed.Dodge.source).toBe("custom")
			expect(r.placed.Sprint).toBeNil()
			expect(r.placed.Dodge.rect.w).toBeAtLeast(TouchLayout.MinTarget)
			expect(#TouchLayoutRules.overlapping(r)).toBe(0)
		end)

		it(
			"on a crowded small screen controls move to the nearest free spot, never overlap, and shrink only to 44 px",
			function()
				local view = { w = 667, h = 375 }
				local layout = {}
				local present = table.clone(PRESENT)
				for _, name in TouchLayout.Detachable do
					layout[name] = { X = 0.85, Y = 0.5, S = 1.5 }
					table.insert(present, name)
				end
				local r = resolve(view, { layout = layout, present = present, slots = 6 })
				for id, placed in r.placed do
					expect(inside(placed.rect, view)).toBe(true)
					if id ~= "Bar" then
						expect(math.min(placed.rect.w, placed.rect.h)).toBeAtLeast(TouchLayout.MinTarget - 1e-6)
					end
					if placed.source ~= "conflict" then
						for other, o in r.placed do
							if other ~= id and o.source ~= "conflict" then
								expect(`{id}/{other} {TouchLayoutRules.overlaps(placed.rect, o.rect, 0)}`).toBe(
									`{id}/{other} false`
								)
							end
						end
						for _, zone in r.reserved do
							expect(`{id} {TouchLayoutRules.overlaps(placed.rect, zone, 0)}`).toBe(`{id} false`)
						end
					end
				end
			end
		)

		it("reset (an empty layout) restores the tested default exactly", function()
			local view = { w = 896, h = 414 }
			local custom = resolve(view, { layout = { Cast = { X = 0.6, Y = 0.3 } } })
			local reset = resolve(view, { layout = {} })
			local fresh = resolve(view, {})
			expect(custom.placed.Cast.source).toBe("custom")
			for id, placed in reset.placed do
				expect(placed.source).toBe("default")
				expect(placed.rect.x).toBe(fresh.placed[id].rect.x)
				expect(placed.rect.y).toBe(fresh.placed[id].rect.y)
			end
		end)
	end)

	describe("0.48 WP09 | left-handed preset (PX06-14)", function()
		it("Left is the exact mirror image of Right (defaults and custom spots), entries stay right-handed", function()
			local view = { w = 1024, h = 768 }
			local layout = { Cast = { X = 0.7, Y = 0.4 } }
			local right = resolve(view, { layout = layout, hand = "Right" })
			local left = resolve(view, { layout = layout, hand = "Left" })
			for id, placed in right.placed do
				local mirror = left.placed[id]
				expect(mirror.source).toBe(placed.source)
				expect(mirror.rect.x).toBeNear(view.w - placed.rect.x - placed.rect.w, 1e-6)
				expect(mirror.rect.y).toBeNear(placed.rect.y, 1e-6)
			end
			-- a spot dragged in left-handed mode is saved in right-handed form
			local entry = TouchLayoutRules.entryFor(left.placed.Cast.rect, view, 1, "Left")
			expect(entry.X).toBeNear(0.7, 1e-3)
			expect(TouchLayoutRules.mirror(TouchLayoutRules.mirror(layout)).Cast.X).toBe(0.7)
		end)

		it("if Roblox's movement stick could not be mirrored, our controls still stay clear of it", function()
			local view = { w = 1024, h = 768 }
			local r = resolve(view, { hand = "Left", moveSide = "Left" })
			expect(#TouchLayoutRules.overlapping(r)).toBe(0)
		end)

		it("the platform frame mirror keeps the element's width whatever its anchor", function()
			-- left edge 20 px, 70 px wide, anchor 0 -> new left edge 800 - 20 - 70 = 710
			local scale, offset = TouchLayoutRules.mirrorX(0, 20, 0, 70, 0)
			expect(scale * 800 + offset).toBe(710)
			-- anchor 0.5 at the centre-left quarter -> centre-right quarter
			local s2, o2 = TouchLayoutRules.mirrorX(0.25, 0, 0, 100, 0.5)
			expect(s2 * 800 + o2).toBe(600)
			-- mirroring twice restores the original
			local s3, o3 = TouchLayoutRules.mirrorX(s2, o2, 0, 100, 0.5)
			expect(s3 * 800 + o3).toBe(200)
		end)
	end)

	describe("0.48 WP09 | safe area and legacy prefs (PX06-20, 63)", function()
		it("safe-area math removes the insets, ignores bad insets and never goes negative", function()
			local rect = TouchLayoutRules.safeArea(
				{ w = 844, h = 390 },
				{ left = 47, top = 0, right = 47, bottom = 21 }
			)
			expect(rect.x).toBe(47)
			expect(rect.w).toBe(750)
			expect(rect.h).toBe(369)
			local bad = TouchLayoutRules.safeArea(
				{ w = 100, h = 100 },
				{ left = 0 / 0, top = -5, right = 500, bottom = 0 }
			)
			expect(bad.x).toBe(0)
			expect(bad.w).toBe(0)
			expect(bad.y).toBe(0)
		end)

		it(
			"0.46 Cast / Swap prefs become the layout when nothing newer is saved (nothing the player set is lost)",
			function()
				local defaults = {}
				for key, pref in Settings.Prefs do
					defaults[key] = pref.default
				end
				expect(next(TouchLayoutRules.legacy(defaults, defaults))).toBeNil()
				local prefs = table.clone(defaults)
				prefs.TouchCastX, prefs.TouchCastY, prefs.TouchCastSize = 0.7, 0.5, 120
				local legacy = TouchLayoutRules.legacy(prefs, defaults)
				expect(legacy.Cast.X).toBe(0.7)
				expect(legacy.Cast.S).toBeNear(120 / 90, 1e-3)
				local r = resolve({ w = 1024, h = 768 }, { legacy = legacy })
				expect(r.placed.Cast.source).toBe("legacy")
				-- a saved layout entry wins over the legacy prefs
				local newer = resolve(
					{ w = 1024, h = 768 },
					{ legacy = legacy, layout = { Cast = { X = 0.6, Y = 0.4 } } }
				)
				expect(newer.placed.Cast.source).toBe("custom")
			end
		)
	end)

	describe("0.48 WP09 | SettingsService touch layout remote (real service)", function()
		local function load(flagOn: boolean, layout: any?): (any, any, any, any)
			local env, fakes = Services.engine(Runtime)
			local player = Services.player(4809, fakes.Players)
			table.insert(fakes.Players.list, player)
			local net = Services.net()
			local save = Saves.ByVersion[Data.Template.DataVersion]()
			SaveMigrations.run(save)
			save.Settings.Layout = layout or {}
			local Service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/SettingsService", env, {
				Net = net,
				FeatureFlags = {
					isEnabled = function(name: string): boolean
						assert(Features.Flags[name] ~= nil, `unknown flag {name}`)
						return flagOn
					end,
					retired = function()
						return false
					end,
				},
				RateLimit = {
					new = function()
						return function()
							return true
						end
					end,
				},
			})
			Service:Init({
				DataService = {
					GetData = function()
						return save
					end,
					OnLoaded = function() end,
				},
			})
			Service:Start()
			return Service, player, net, save
		end

		local function last(net: any): any
			local found = nil
			for _, sent in net.sent do
				if sent.remote == "SettingsSnapshot" then
					found = sent.args[1]
				end
			end
			return found
		end

		it("flag on: a valid layout is saved and acknowledged; a refused one keeps the old layout", function()
			local _, player, net, save = load(true)
			local remote = net.get("RequestTouchLayout")
			remote.OnServerEvent:Fire(player, "Set", { Cast = { X = 0.8, Y = 0.55, S = 1.25 } }, 7)
			expect(save.Settings.Layout.Cast.S).toBe(1.25)
			local snap = last(net)
			expect(snap.layout.Cast.X).toBe(0.8)
			expect(snap.layoutAck.seq).toBe(7)
			expect(snap.layoutAck.ok).toBe(true)
			remote.OnServerEvent:Fire(player, "Set", { Cast = { X = 0 / 0, Y = 0.5 } }, 8)
			expect(save.Settings.Layout.Cast.X).toBe(0.8)
			expect(last(net).layoutAck.ok).toBe(false)
			remote.OnServerEvent:Fire(player, "Set", { Unknown = { X = 0.5, Y = 0.5 } }, 9)
			expect(save.Settings.Layout.Unknown).toBeNil()
			-- junk actions and arguments change nothing and never error
			for _, args in { { "Delete" }, { 42 }, { nil }, { "Set", "junk", "x" }, { "Set", nil, 0 / 0 } } do
				remote.OnServerEvent:Fire(player, table.unpack(args, 1, 3))
			end
			expect(save.Settings.Layout.Cast.X).toBe(0.8)
			remote.OnServerEvent:Fire(player, "Reset", nil, 10)
			expect(next(save.Settings.Layout)).toBeNil()
			expect(last(net).layoutAck.seq).toBe(10)
		end)

		it("flag off: the remote changes nothing and the snapshot carries no layout (0.47 behaviour)", function()
			local _, player, net, save = load(false, { Cast = { X = 0.8, Y = 0.6 } })
			net.get("RequestTouchLayout").OnServerEvent:Fire(player, "Set", { Cast = { X = 0.2, Y = 0.6 } }, 1)
			net.get("RequestTouchLayout").OnServerEvent:Fire(player, "Reset", nil, 2)
			expect(save.Settings.Layout.Cast.X).toBe(0.8)
			net.get("RequestSetPref").OnServerEvent:Fire(player, "SprintMode", "Toggle")
			expect(save.Settings.Prefs.SprintMode).toBeNil()
			local snap = last(net)
			expect(snap == nil or snap.layout == nil).toBe(true)
		end)

		it(
			"a corrupt saved entry is dropped from the snapshot (its control uses the default) but never erased",
			function()
				local _, player, net, save = load(true, { Cast = { X = 0 / 0, Y = 0.5 }, Swap = { X = 0.7, Y = 0.8 } })
				net.get("RequestSetPref").OnServerEvent:Fire(player, "SprintMode", "Toggle")
				expect(save.Settings.Prefs.SprintMode).toBe("Toggle")
				local snap = last(net)
				expect(snap.layout.Cast).toBeNil()
				expect(snap.layout.Swap.X).toBe(0.7)
				expect(save.Settings.Layout.Swap.X).toBe(0.7)
				-- superseded 0.46 touch prefs can't be set while Access048 is on
				net.get("RequestSetPref").OnServerEvent:Fire(player, "TouchCastX", 0.5)
				expect(save.Settings.Prefs.TouchCastX).toBeNil()
			end
		)
	end)

	describe("0.48 WP09 | settings (PX06-17, 20, 43, 49, 55, 65)", function()
		it("every Access pref is flagged Access048, in a known group, and resolves to a valid default", function()
			local count = 0
			for key, pref in Settings.Prefs do
				if pref.flag == "Access048" then
					count += 1
					expect(table.find(Settings.Groups, pref.group) ~= nil).toBe(true)
					if pref.kind ~= "key" then
						local ok = SettingsRules.validate(key, pref.default, nil)
						expect(`{key} {ok}`).toBe(`{key} true`)
					end
				end
			end
			expect(count).toBe(18)
		end)

		it("flag off: Access prefs are hidden, the Audio group is empty and the 0.46 touch prefs are live", function()
			FeatureFlags._set("Access048", false)
			local audioLive = false
			for _, pref in Settings.Prefs do
				if pref.flag == "Access048" then
					expect(SettingsRules.active(pref)).toBe(false)
				end
				if pref.group == "Audio" and SettingsRules.active(pref) then
					audioLive = true
				end
			end
			expect(audioLive).toBe(false)
			expect(SettingsRules.active(Settings.Prefs.TouchCastX)).toBe(true)
			-- F is free for other bindings while the quick slots are off
			expect((SettingsRules.validate("Key_Cast", "F", {}))).toBe(true)
			FeatureFlags._set("Access048", true)
			expect(SettingsRules.active(Settings.Prefs.TouchCastX)).toBe(false)
			expect(SettingsRules.active(Settings.Prefs.Volume_Music)).toBe(true)
			expect((SettingsRules.validate("Key_Cast", "F", {}))).toBe(false) -- quick slot 1 owns F
			FeatureFlags._set("Access048", nil)
		end)

		it("values are validated: enums, 0..1 volumes, NaN refused; saved legacy values still resolve", function()
			expect((SettingsRules.validate("SprintMode", "Toggle", nil))).toBe(true)
			expect((SettingsRules.validate("SprintMode", "Auto", nil))).toBe(false)
			expect((SettingsRules.validate("TouchHand", "Left", nil))).toBe(true)
			expect((SettingsRules.validate("Volume_Combat", 0 / 0, nil))).toBe(false)
			expect((SettingsRules.validate("Volume_Combat", 1.5, nil))).toBe(false)
			local _, v = SettingsRules.validate("Volume_Combat", 0.3, nil)
			expect(v).toBe(0.3)
			expect((SettingsRules.validate("QuickSlot3", "Teleport", nil))).toBe(false)
			local resolved = SettingsRules.resolve({ TouchCastX = 0.6, Volume_UI = "loud" })
			expect(resolved.TouchCastX).toBe(0.6)
			expect(resolved.Volume_UI).toBe(1)
		end)

		it("audio groups: every Feedback sound slot maps to a named group; volume is clamped", function()
			for slot in Feedback.Sounds do
				local prefix = string.match(slot, "^([%a]+)")
				expect(`{slot} {Access.SlotGroups[prefix] ~= nil}`).toBe(`{slot} true`)
				expect(table.find(Access.AudioGroups, AccessRules.audioGroup(slot)) ~= nil).toBe(true)
			end
			expect(AccessRules.audioGroup("Tell.Heavy")).toBe("Combat")
			expect(AccessRules.audioGroup("Waygate.Channel")).toBe("Ambience")
			expect(AccessRules.audioGroup(nil)).toBe("UI")
			for _, group in Access.AudioGroups do
				expect(Settings.Prefs[`Volume_{group}`] ~= nil).toBe(true)
			end
			expect(AccessRules.volume({ Volume_Music = 0.4 }, "Music")).toBe(0.4)
			expect(AccessRules.volume({ Volume_Music = 3 }, "Music")).toBe(1)
			expect(AccessRules.volume({ Volume_Music = 0 / 0 }, "Music")).toBe(1)
			expect(AccessRules.volume({}, "UI")).toBe(1)
		end)

		it("text scale follows a larger platform text size and never shrinks the player's own", function()
			expect(AccessRules.textScale(1, "Largest")).toBe(1.4)
			expect(AccessRules.textScale(1.4, "Large")).toBe(1.4)
			expect(AccessRules.textScale(1, nil)).toBe(1)
			expect(AccessRules.textScale(0 / 0, "Medium")).toBe(1)
		end)

		it("reading pace keeps timed text longer and long text never vanishes too soon", function()
			expect(AccessRules.readSeconds(3, "short", "Standard")).toBe(3)
			expect(AccessRules.readSeconds(3, "short", "Extended")).toBe(7.5)
			local long = string.rep("word ", 40)
			expect(AccessRules.readSeconds(3, long, "Standard")).toBe(12)
			expect(AccessRules.readSeconds(3, nil, "Nonsense")).toBe(3)
		end)

		it("low-end devices step decorative effects down one level; off / Automatic / opted out = unchanged", function()
			local prefs = { EffectIntensity = "Full", AutoEffects = true }
			expect(AccessRules.effectPrefs(prefs, 2, true).EffectIntensity).toBe("Reduced")
			expect(AccessRules.effectPrefs({ EffectIntensity = "Minimal" }, 1, true).EffectIntensity).toBe("Minimal")
			expect(AccessRules.effectPrefs(prefs, 8, true)).toBe(prefs)
			expect(AccessRules.effectPrefs(prefs, 0, true)).toBe(prefs)
			expect(AccessRules.effectPrefs(prefs, 2, false)).toBe(prefs)
			expect(AccessRules.effectPrefs({ EffectIntensity = "Full", AutoEffects = false }, 2, true).EffectIntensity).toBe(
				"Full"
			)
		end)
	end)

	describe("0.48 WP09 | inputs (PX06-17, 18, 34, 36, 62, 64, 67)", function()
		it("sprint hold and toggle request the same moves; an interruption always stops a sprint", function()
			local s, m = AccessRules.sprint("Hold", false, "Begin")
			expect(s).toBe(true)
			expect(m).toBe("Sprint")
			s, m = AccessRules.sprint("Hold", s, "End")
			expect(s).toBe(false)
			expect(m).toBe("Walk")
			s, m = AccessRules.sprint("Toggle", false, "Begin")
			expect(m).toBe("Sprint")
			s, m = AccessRules.sprint("Toggle", s, "End")
			expect(s).toBe(true)
			expect(m).toBeNil()
			s, m = AccessRules.sprint("Toggle", s, "Begin")
			expect(s).toBe(false)
			expect(m).toBe("Walk")
			s, m = AccessRules.sprint("Toggle", true, "Cancel")
			expect(s).toBe(false)
			expect(m).toBe("Walk")
			s, m = AccessRules.sprint("Toggle", false, "Cancel")
			expect(m).toBeNil()
		end)

		it("flight swaps ground-only actions for Climb / Descend; nothing else is hidden", function()
			expect(AccessRules.contextVisible("Sprint", "Flight")).toBe(false)
			expect(AccessRules.contextVisible("Dodge", "Flight")).toBe(false)
			expect(AccessRules.contextVisible("BroomUp", "Flight")).toBe(true)
			expect(AccessRules.contextVisible("ToggleBroom", "Flight")).toBe(true)
			expect(AccessRules.contextVisible("BroomUp", "Ground")).toBe(false)
			expect(AccessRules.contextVisible("Sprint", "Ground")).toBe(true)
			expect(AccessRules.contextVisible("Sprint", "Swimming")).toBe(true)
		end)

		it("input kind and device category follow the input in use, coarsely", function()
			expect(AccessRules.inputKind("Gamepad1", false)).toBe("Gamepad")
			expect(AccessRules.inputKind("Touch", true)).toBe("Touch")
			expect(AccessRules.inputKind("MouseMovement", true)).toBe("KeyboardMouse")
			expect(AccessRules.inputKind("Keyboard", true)).toBe("KeyboardMouse")
			expect(AccessRules.inputKind("None", true)).toBe("Touch")
			expect(AccessRules.deviceCategory({ w = 844, h = 390 }, true, false)).toBe("Phone")
			expect(AccessRules.deviceCategory({ w = 1024, h = 768 }, true, false)).toBe("Tablet")
			expect(AccessRules.deviceCategory({ w = 1920, h = 1080 }, false, false)).toBe("Desktop")
			expect(AccessRules.deviceCategory({ w = 1920, h = 1080 }, false, true)).toBe("Console")
		end)

		it("a consequential tap needs a second tap on the same thing within the window", function()
			local c = AccessRules.newConfirm()
			expect(AccessRules.confirmTap(c, "uid1", 0)).toBe(false)
			expect(AccessRules.armed(c, "uid1", 1)).toBe(true)
			expect(AccessRules.confirmTap(c, "uid2", 1)).toBe(false) -- another item re-arms
			expect(AccessRules.confirmTap(c, "uid1", 1.5)).toBe(false)
			expect(AccessRules.confirmTap(c, "uid1", 1.5 + Access.ConfirmWindow + 0.1)).toBe(false) -- too late
			expect(AccessRules.confirmTap(c, "uid1", 1.5 + Access.ConfirmWindow + 0.2)).toBe(true)
			expect(AccessRules.armed(c, "uid1", 100)).toBe(false)
		end)

		it("four item quick slots hold consumable effects only, separate from spell slots", function()
			expect(Access.QuickSlots).toBe(4)
			local prefs = SettingsRules.resolve({ QuickSlot2 = "None", QuickSlot3 = "Teleport" })
			expect(AccessRules.quickEffect(prefs, 1)).toBe("Heal")
			expect(AccessRules.quickEffect(prefs, 2)).toBeNil()
			expect(AccessRules.quickEffect(prefs, 3)).toBe("Mana") -- a bad saved value falls back to the default
			expect(AccessRules.quickEffect(prefs, 4)).toBe("Haste")
			for _, effect in Access.QuickEffects do
				if effect ~= "None" then
					expect(Strings.en[`Access.Quick.{effect}`] ~= nil).toBe(true)
				end
			end
		end)
	end)

	describe("0.48 WP09 | words (PX06-51, 52, 53, 57)", function()
		it("one term per mechanic: no avoided word in any player string outside the recorded baseline", function()
			expect(table.concat(AccessRules.glossary(Strings.en), "\n")).toBe("")
			-- the baseline doesn't rot: each known key exists and still needs its entry
			for _, entry in Access.Glossary do
				for _, key in entry.known do
					expect(Strings.en[key] ~= nil).toBe(true)
				end
			end
			-- and the check really catches a deviation
			local found = AccessRules.glossary({ ["Test.Line"] = "Run to the portal!" })
			expect(#found).toBe(1)
		end)

		it("every control and input action has a short label (icons are never unlabelled)", function()
			for id in TouchLayout.Controls do
				expect(`{id} {Strings.en[`Access.Control.{id}`] ~= nil}`).toBe(`{id} true`)
			end
			for id in InputActions do
				expect(`{id} {Strings.en[`Access.Control.{id}`] ~= nil}`).toBe(`{id} true`)
			end
			-- button words stay short so longer translations still fit (wrapped, AutomaticSize rows)
			local buttonKeys = { "Previous", "Next", "Smaller", "Larger", "Left", "Up", "Down", "Right" }
			for _, word in { "ToBar", "ToDefault", "HandRight", "HandLeft", "Reset", "Save", "Close" } do
				table.insert(buttonKeys, word)
			end
			for _, word in buttonKeys do
				local value = Strings.en[`Access.Editor.{word}`]
				expect(`{word} {value ~= nil and #value <= 14}`).toBe(`{word} true`)
			end
			for key, value in Strings.en do
				if string.sub(key, 1, 15) == "Access.Control." then
					expect(`{key} {#value <= 24}`).toBe(`{key} true`)
				end
			end
		end)
	end)

	describe("0.48 WP09 | source rules (PX06-40, 42, 61, 64; flag gates)", function()
		local files = luauFiles("src", {})
		local sources: { [string]: string } = {}
		for _, path in files do
			sources[path] = fs.readFile(path)
		end

		it(
			"every TouchActions action in src is in the shared registry, and every registered bar action is bound",
			function()
				local bound: { [string]: boolean } = {}
				for path, source in sources do
					for name in string.gmatch(source, 'TouchActions%.bind%(%s*"([%w_]+)"') do
						bound[name] = true
						expect(`{path} {name} {InputActions[name] ~= nil}`).toBe(`{path} {name} true`)
					end
					if string.find(source, "TouchActions.bind(name, name", 1, true) then
						for slot = 1, Access.QuickSlots do
							bound[`Quick{slot}`] = true
						end
					end
				end
				for name, action in InputActions do
					if action.touch == "bar" then
						expect(`{name} {bound[name] == true}`).toBe(`{name} true`)
					end
				end
				for _, name in TouchLayout.Detachable do
					expect(`{name} {InputActions[name] ~= nil and InputActions[name].touch == "bar"}`).toBe(
						`{name} true`
					)
				end
			end
		)

		it("no ContextActionService touch buttons (every touch action uses TouchActions)", function()
			-- createTouchButton = true is the third argument, right before the inputs
			for path, source in sources do
				local touchButton = string.find(source, "BindAction", 1, true) ~= nil
					and string.find(source, ",%s*true%s*,%s*Enum%.") ~= nil
				expect(`{path} {touchButton}`).toBe(`{path} false`)
			end
		end)

		it("only readable fonts are used anywhere in src", function()
			for path, source in sources do
				for font in string.gmatch(source, "Enum%.Font%.(%w+)") do
					expect(`{path} {font} {table.find(Access.ReadableFonts, font) ~= nil}`).toBe(`{path} {font} true`)
				end
			end
		end)

		it("every held / precision input has a non-hold or button alternative recorded", function()
			for name, action in InputActions do
				if action.hold then
					expect(`{name} {action.alt ~= nil}`).toBe(`{name} true`)
				end
			end
		end)

		it("settings are reachable before any risk, and no essential step needs chat or voice (PX06-58, 59)", function()
			-- the Settings tab is drawn unconditionally (every place, every flag)
			local menu = sources["src/client/Controllers/Common/MenuController.luau"]
			expect(string.find(menu, "MenuTabs.settings(ctx())", 1, true) ~= nil).toBe(true)
			-- the tutorial (the path to the first expedition) never asks to chat or talk
			local Tutorial = Runtime.require(Shared .. "Config/Tutorial")
			local steps = 0
			for _, step in Tutorial.Steps do
				steps += 1
				local words = string.lower(`{step.id} {step.signal or ""}`)
				expect(`{step.id} {string.find(words, "chat") == nil and string.find(words, "voice") == nil}`).toBe(
					`{step.id} true`
				)
			end
			expect(steps).toBeAtLeast(10)
			-- squad voice / radio stay opt-in features (off by default)
			expect(Features.Flags.VoiceChannels.default).toBe(false)
		end)

		it(
			"no essential action needs a gesture or a drag: no pinch / swipe / pan / long-press handlers, no draggable item UI (PX06-31, 39, 40)",
			function()
				for path, source in sources do
					if string.sub(path, 1, 11) == "src/client/" then
						for _, api in
							{
								"TouchPinch",
								"TouchSwipe",
								"TouchPan",
								"TouchRotate",
								"TouchLongPress",
								"Draggable",
								"DragDetector",
							}
						do
							expect(`{path} {api} {string.find(source, api, 1, true) ~= nil}`).toBe(`{path} {api} false`)
						end
					end
				end
				-- the furniture placement has button alternatives to precise aiming
				local placement = sources["src/client/Util/PlacementMode.luau"]
				expect(string.find(placement, "Access.Place.Hold", 1, true) ~= nil).toBe(true)
				expect(string.find(placement, "Rotate (R)", 1, true) ~= nil).toBe(true)
			end
		)

		it("state is never colour-only: Ghost / Red have words, targets have shapes (PX06-41)", function()
			expect(Strings.en["Ui.RunHud.GHOST"]).toBe("GHOST")
			expect(Strings.en["Ui.RunHud.RED"]).toBe("RED")
			expect(Settings.Prefs.TargetGlyphs ~= nil).toBe(true)
			expect(Settings.Prefs.Colorblind ~= nil).toBe(true)
		end)

		it("every Access change is behind Access048 (flag off = the 0.47 game)", function()
			local gated = {
				"src/server/Services/Common/SettingsService.luau",
				"src/client/Controllers/Common/AccessController.luau",
				"src/client/Controllers/Common/TouchLayoutController.luau",
				"src/client/Controllers/Common/InputController.luau",
				"src/client/Controllers/Common/MovementController.luau",
				"src/client/Controllers/Common/SettingsController.luau",
				"src/client/Controllers/Common/CaptionController.luau",
				"src/client/Controllers/Common/FixtureController.luau",
				"src/client/Controllers/Common/TutorialController.luau",
				"src/client/Controllers/Map/BroomController.luau",
				"src/client/Controllers/Map/ConsumableController.luau",
				"src/client/Controllers/Map/RunHudController.luau",
				"src/client/Util/TouchActions.luau",
				"src/client/Util/AudioGroups.luau",
				"src/client/Util/InputKind.luau",
				"src/client/Util/PlacementMode.luau",
				"src/client/Util/MenuTabs.luau",
				"src/client/Util/FeedbackFx.luau",
			}
			for _, path in gated do
				local source = sources[path]
				expect(`{path} {source ~= nil and string.find(source, 'isEnabled("Access048")', 1, true) ~= nil}`).toBe(
					`{path} true`
				)
			end
			-- the server handler checks the flag before it writes
			local service = sources["src/server/Services/Common/SettingsService.luau"]
			local handler = string.match(service, "local function onTouchLayout.-\nend\n") or ""
			local flagAt = string.find(handler, "accessOn()", 1, true) or math.huge
			local writeAt = string.find(handler, "data.Settings.Layout =", 1, true) or 0
			expect(flagAt < writeAt).toBe(true)
			expect(Features.Flags.Access048.default).toBe(false)
		end)
	end)
end
