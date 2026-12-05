--!strict
-- 0.48 FA-0.48-02 Adaptive spell targeting (contract C-TGT; flag Targeting048).
-- Pins: every spell resolves to a deliberate profile (no catch-all), target
-- eligibility (Ghost / Red / Watch / squad / duel, concealment, puzzles),
-- context strengths (PvP capped, touch wider, Manual = none), stable
-- selection (hysteresis, dwell, lock / switch / release, invalidation),
-- aim bending without lead, AoE placement (follow until commit, then
-- frozen; cancel), the look (palette + shapes), the settings (flag-off
-- parity), hotbar cast states, and the security / flag-off source rules.
-- Doc: docs/audits/0.48/TARGETING.md.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local roblox = require("@lune/roblox") :: any
	local Vector2, Vector3 = roblox.Vector2, roblox.Vector3
	local Shared = "ReplicatedStorage/Shared/"
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local Targeting = Runtime.require(Shared .. "Config/Targeting")
	local Settings = Runtime.require(Shared .. "Config/Settings")
	local TargetSelect = Runtime.require(Shared .. "Util/TargetSelect")
	local SettingsRules = Runtime.require(Shared .. "Util/SettingsRules")
	local CastState = Runtime.require(Shared .. "Util/CastState")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local AimAssist = Runtime.require("StarterPlayer/StarterPlayerScripts/Client/Util/AimAssist")

	local function resolve(id: string): any
		local r, why = TargetSelect.resolve(Spells[id])
		assert(r, why)
		return r
	end

	describe("FA-0.48-02 §7 | every spell has a deliberate targeting profile", function()
		it("every spell id in Config/Spells resolves, and all six profiles are used", function()
			local used: { [string]: number } = {}
			local count = 0
			for id, spell in Spells do
				if type(spell) == "table" and spell.kind then
					count += 1
					local r, why = TargetSelect.resolve(spell)
					expect(why).toBeNil()
					expect(r ~= nil).toBe(true)
					expect(Targeting.Profiles[r.profile] ~= nil).toBe(true)
					expect(r.spellId).toBe(id)
					used[r.profile] = (used[r.profile] or 0) + 1
				end
			end
			-- every id written in the element files (none skipped)
			local written = 0
			for _, name in fs.readDir("src/shared/Config/Spells") do
				if name ~= "init.luau" and name ~= "Types.luau" then
					local source = fs.readFile(`src/shared/Config/Spells/{name}`)
					for _ in string.gmatch(source, '\n\t\tid = "') do
						written += 1
					end
				end
			end
			expect(written).toBeAtLeast(130)
			expect(count).toBe(written)
			for _, profile in { "Hostile", "Friendly", "Environment", "Self", "Direction", "Ground" } do
				expect((used[profile] or 0) > 0).toBe(true)
			end
		end)

		it("no catch-all: an unknown kind or mode resolves to nothing", function()
			local r = TargetSelect.resolve({ id = "X", kind = "Mystery" } :: any)
			expect(r).toBeNil()
			local u = TargetSelect.resolve({ id = "Y", kind = "Utility", mode = "Unknown" } :: any)
			expect(u).toBeNil()
		end)

		it("every rule names a real spell, kind or mode (no stale rows)", function()
			local modes: { [string]: boolean } = {}
			for _, spell in Spells do
				if type(spell) == "table" and spell.kind and spell.mode then
					modes[`{spell.kind}.{spell.mode}`] = true
				end
			end
			for key in Targeting.ByMode do
				expect(`{key} {modes[key] == true}`).toBe(`{key} true`)
			end
			for id in Targeting.Overrides do
				expect(`{id} {Spells[id] ~= nil}`).toBe(`{id} true`)
			end
		end)

		it("profiles follow each spell's real mechanics", function()
			expect(resolve("Fireball").profile).toBe("Hostile")
			expect(resolve("Hex").profile).toBe("Hostile")
			expect(resolve("RadiantBeam").profile).toBe("Hostile")
			expect(resolve("ArcaneMissile").tracks).toBe(true) -- homing is the spell's own
			expect(resolve("Fireball").tracks).toBe(false)
			for _, id in { "Regrowth", "MercyTouch", "SolarAegis", "RestoringThread" } do
				expect(resolve(id).profile).toBe("Friendly")
				expect(resolve(id).classes.Ally).toBe(true)
			end
			local meteor = resolve("Meteor")
			expect(meteor.profile).toBe("Ground")
			expect(meteor.follow).toBe(true)
			expect(meteor.range).toBe(Spells.Meteor.castRange)
			local wall = resolve("IceWall")
			expect(wall.profile).toBe("Ground")
			expect(wall.follow).toBe(false)
			expect(next(wall.classes)).toBeNil() -- ground only: never selects anyone
			expect(wall.highlight).toBeNil()
			expect(resolve("BeaconGlyph").follow).toBe(false) -- never reveals hidden glyphs
			expect(resolve("FrostNova").profile).toBe("Self")
			expect(resolve("Sanctuary").profile).toBe("Self")
			expect(resolve("Dispel").profile).toBe("Self")
			expect(resolve("SirenLight").profile).toBe("Self")
			expect(resolve("Rewind").profile).toBe("Self")
			expect(resolve("Blink").profile).toBe("Direction")
			expect(resolve("CinderStep").profile).toBe("Direction")
			expect(resolve("Knock").classes.Door).toBe(true)
			expect(resolve("Telekinesis").classes.Container).toBe(true)
			expect(resolve("IceBridge").crossing).toBe(Spells.IceBridge.crossing)
			local lift = resolve("LiftFixture")
			expect(lift.profile).toBe("Environment")
			expect(lift.fixture).toBe("Levitate")
			expect(lift.classes.Fixture).toBe(true)
			local bind = resolve("Bind")
			expect(bind.profile).toBe("Hostile")
			expect(bind.watch).toBe(true)
			expect(bind.healthBelow).toBe(Spells.Bind.healthThreshold)
		end)
	end)

	describe("FA-0.48-02 §2 §8 | eligibility respects Ghost / Red / Watch / squad / PvP", function()
		it("players: Red fights Red and the Watch, the Watch fights Red, a Ghost is never offered", function()
			local hp = TargetSelect.hostilePlayer
			expect(hp("Red", "Red", false, false)).toBe(true)
			expect(hp("Red", "Police", false, false)).toBe(true)
			expect(hp("Red", "Ghost", false, false)).toBe(false)
			expect(hp("Police", "Red", false, false)).toBe(true)
			expect(hp("Police", "Police", false, false)).toBe(false)
			expect(hp("Police", "Ghost", false, false)).toBe(false)
			expect(hp("Ghost", "Red", false, false)).toBe(false) -- would be a crime: aim by hand
			expect(hp("Ghost", "Ghost", false, false)).toBe(false)
			expect(hp("Red", "Red", true, false)).toBe(false) -- squadmate
			expect(hp(nil, nil, false, true)).toBe(true) -- duel opponent (Tavern)
			expect(hp(nil, nil, false, false)).toBe(false)
		end)

		it("NPCs: legal prey and dummies always; guards only once you are Red; never townsfolk", function()
			local hn = TargetSelect.hostileNpc
			expect(hn("Ghost", true, true, false)).toBe(true)
			expect(hn(nil, false, false, true)).toBe(true)
			expect(hn("Ghost", false, true, false)).toBe(false)
			expect(hn("Police", false, true, false)).toBe(false)
			expect(hn("Red", false, true, false)).toBe(true)
			expect(hn("Red", false, false, false)).toBe(false)
		end)

		it("concealed, dead, protected or wrong-class targets are never offered", function()
			local fireball = resolve("Fireball")
			local base = { class = "Npc", alive = true, concealed = false, hostile = true }
			expect((TargetSelect.eligible(fireball, base))).toBe(true)
			local function with(patch: { [string]: any }): any
				local out = table.clone(base)
				for k, v in patch do
					out[k] = v
				end
				return out
			end
			expect(select(2, TargetSelect.eligible(fireball, with({ concealed = true })))).toBe("concealed")
			expect(select(2, TargetSelect.eligible(fireball, with({ alive = false })))).toBe("dead")
			expect(select(2, TargetSelect.eligible(fireball, with({ protected = true })))).toBe("protected")
			expect(select(2, TargetSelect.eligible(fireball, with({ hostile = false })))).toBe("ineligible")
			expect(select(2, TargetSelect.eligible(fireball, with({ class = "Ally" })))).toBe("class")
			expect(select(2, TargetSelect.eligible(fireball, with({ class = "Fixture" })))).toBe("class")
			-- a heal never offers an enemy
			expect((TargetSelect.eligible(resolve("Regrowth"), base))).toBe(false)
			expect((TargetSelect.eligible(resolve("Regrowth"), with({ class = "Ally", hostile = nil })))).toBe(true)
		end)

		it("Watch rules: Bind only on a weakened Red wizard", function()
			local bind = resolve("Bind")
			local red = { class = "Player", alive = true, concealed = false, hostile = true }
			expect((TargetSelect.eligible(bind, red))).toBe(false) -- full health
			red.healthShare = 0.2
			expect((TargetSelect.eligible(bind, red))).toBe(true)
			expect((TargetSelect.eligible(bind, { class = "Npc", alive = true, concealed = false, hostile = true }))).toBe(
				false
			)
		end)

		it("puzzles: only the spell's own fixture / crossing kind, never a solved one, never an open door", function()
			local lift = resolve("LiftFixture")
			local fixture = { class = "Fixture", alive = true, concealed = false, fixtureKind = "Levitate" }
			expect((TargetSelect.eligible(lift, fixture))).toBe(true)
			fixture.fixtureKind = "Illuminate"
			expect((TargetSelect.eligible(lift, fixture))).toBe(false)
			expect(
				(
					TargetSelect.eligible(
						lift,
						{ class = "Fixture", alive = true, concealed = false, fixtureKind = "Levitate", solved = true }
					)
				)
			).toBe(false)
			expect(
				(
					TargetSelect.eligible(
						lift,
						{ class = "Fixture", alive = true, concealed = true, fixtureKind = "Levitate" }
					)
				)
			).toBe(false)
			local bridge = resolve("IceBridge")
			expect((TargetSelect.eligible(bridge, {
				class = "Crossing",
				alive = true,
				concealed = false,
				crossingKind = Spells.IceBridge.crossing,
			}))).toBe(true)
			expect(
				(
					TargetSelect.eligible(
						bridge,
						{ class = "Crossing", alive = true, concealed = false, crossingKind = "Nope" }
					)
				)
			).toBe(false)
			local knock = resolve("Knock")
			expect((TargetSelect.eligible(knock, { class = "Door", alive = true, concealed = false, locked = true }))).toBe(
				true
			)
			expect((TargetSelect.eligible(knock, { class = "Door", alive = true, concealed = false, locked = false }))).toBe(
				false
			)
		end)
	end)

	describe("FA-0.48-02 §6 | context strengths (ED-0.48-11)", function()
		it("PvP is capped below PvE on every device; touch is wider than the mouse; Manual is nothing", function()
			for _, device in { "Mouse", "Touch", "Gamepad" } do
				local pve = TargetSelect.strength(device, "PvE", "Assisted", 1)
				local pvp = TargetSelect.strength(device, "PvP", "Assisted", 1)
				expect(pvp.bend < pve.bend).toBe(true)
				expect(pvp.cone < pve.cone).toBe(true)
				expect(pvp.bend <= Targeting.PvpCap.bend).toBe(true)
				expect(pvp.cone <= Targeting.PvpCap.cone).toBe(true)
				local manual = TargetSelect.strength(device, "PvE", "Manual", 1)
				expect(manual.cone + manual.bend + manual.acquire).toBe(0)
			end
			expect(
				TargetSelect.strength("Touch", "PvE", "Assisted", 1).cone
					> TargetSelect.strength("Mouse", "PvE", "Assisted", 1).cone
			).toBe(true)
		end)

		it("the strength setting scales the correction within limits (NaN = default)", function()
			expect(TargetSelect.strength("Touch", "PvE", "Assisted", 0).bend).toBe(0)
			expect(TargetSelect.strength("Touch", "PvE", "Assisted", 0.5).bend).toBe(0.5)
			expect(TargetSelect.strength("Touch", "PvE", "Assisted", 5).bend).toBe(1)
			expect(TargetSelect.strength("Touch", "PvE", "Assisted", 0 / 0).bend).toBe(1)
		end)

		it("a lock widens the aim cone, never beyond the PvP cap", function()
			local s = TargetSelect.strength("Mouse", "PvE", "LockOn", 1)
			expect(TargetSelect.aimCone(s, true, "Mouse", "PvE")).toBe(Targeting.LockCone.Mouse)
			expect(TargetSelect.aimCone(s, false, "Mouse", "PvE")).toBe(s.cone)
			local p = TargetSelect.strength("Touch", "PvP", "LockOn", 1)
			expect(TargetSelect.aimCone(p, true, "Touch", "PvP") <= Targeting.PvpCap.cone).toBe(true)
		end)

		it("mode: Assisted by default; the old touch AimAssist off means Manual on touch only", function()
			expect(TargetSelect.modeOf({}, false)).toBe("Assisted")
			expect(TargetSelect.modeOf({ TargetMode = "Bogus" }, true)).toBe("Assisted")
			expect(TargetSelect.modeOf({ TargetMode = "LockOn" }, false)).toBe("LockOn")
			expect(TargetSelect.modeOf({ TargetMode = "Assisted", AimAssist = false }, true)).toBe("Manual")
			expect(TargetSelect.modeOf({ TargetMode = "Assisted", AimAssist = false }, false)).toBe("Assisted")
			expect(TargetSelect.contextOf(resolve("Fireball"), "Player")).toBe("PvP")
			expect(TargetSelect.contextOf(resolve("Fireball"), "Npc")).toBe("PvE")
			expect(TargetSelect.contextOf(resolve("Regrowth"), "Ally")).toBe("Support")
			expect(TargetSelect.contextOf(resolve("LiftFixture"), "Fixture")).toBe("Puzzle")
		end)
	end)

	describe("FA-0.48-02 §1 §8 | stable selection, lock / switch / release, invalidation", function()
		local OPTS = { range = 100, acquire = 20, auto = true }
		local function c(id: string, angle: number, distance: number, patch: { [string]: any }?): any
			local out = { id = id, class = "Npc", angle = angle, distance = distance, visible = true, eligible = true }
			for k, v in patch or {} do
				out[k] = v
			end
			return out
		end

		it("picks the best target inside the cone and in range only", function()
			local s = TargetSelect.new()
			expect((TargetSelect.step(s, { c("far", 30, 10), c("out", 2, 150) }, 0, OPTS))).toBeNil()
			expect((TargetSelect.step(s, { c("a", 10, 40), c("b", 3, 40) }, 0, OPTS))).toBe("b")
			expect((TargetSelect.step(TargetSelect.new(), { c("hidden", 1, 10, { visible = false }) }, 0, OPTS))).toBeNil()
			expect((TargetSelect.step(TargetSelect.new(), { c("no", 1, 10, { eligible = false }) }, 0, OPTS))).toBeNil()
			-- a player's own (PvP) acquire cone is narrower
			expect((TargetSelect.step(TargetSelect.new(), { c("p", 15, 10, { acquire = 8 }) }, 0, OPTS))).toBeNil()
		end)

		it("no flicker: a slightly better target never steals; a clearly better one only after the dwell", function()
			local s = TargetSelect.new()
			TargetSelect.step(s, { c("a", 6, 40) }, 0, OPTS)
			expect(s.current).toBe("a")
			-- b a little better: kept on a
			TargetSelect.step(s, { c("a", 6, 40), c("b", 5, 40) }, 1, OPTS)
			expect(s.current).toBe("a")
			-- b clearly better but before the dwell: kept on a
			local s2 = TargetSelect.new()
			TargetSelect.step(s2, { c("a", 15, 40) }, 0, OPTS)
			TargetSelect.step(s2, { c("a", 15, 40), c("b", 1, 40) }, 0.1, OPTS)
			expect(s2.current).toBe("a")
			TargetSelect.step(s2, { c("a", 15, 40), c("b", 1, 40) }, 0.1 + Targeting.Selection.minDwell, OPTS)
			expect(s2.current).toBe("b")
		end)

		it("invalidation: gone, dead / ineligible, out of range x margin, out of sight after the grace", function()
			local function selected(): any
				local s = TargetSelect.new()
				TargetSelect.step(s, { c("a", 5, 50) }, 0, OPTS)
				return s
			end
			local s = selected()
			TargetSelect.step(s, {}, 1, OPTS)
			expect(s.current).toBeNil()
			expect(s.reason).toBe("gone")
			s = selected()
			TargetSelect.step(s, { c("a", 5, 50, { eligible = false }) }, 1, OPTS)
			expect(s.reason).toBe("ineligible")
			s = selected()
			TargetSelect.lock(s, { c("a", 5, 50) }, 0, OPTS)
			TargetSelect.step(s, { c("a", 5, 100 * Targeting.Selection.rangeMargin + 1) }, 1, OPTS)
			expect(s.reason).toBe("range")
			s = selected()
			TargetSelect.step(s, { c("a", 5, 50, { visible = false }) }, 1, OPTS)
			expect(s.current).toBe("a") -- still within the grace time
			TargetSelect.step(
				s,
				{ c("a", 5, 50, { visible = false }) },
				1 + Targeting.Selection.sightGrace + 0.01,
				OPTS
			)
			expect(s.current).toBeNil()
			expect(s.reason).toBe("sight")
		end)

		it("lock holds against better soft targets; switch cycles and locks; release clears", function()
			local s = TargetSelect.new()
			local list = { c("a", 4, 40), c("b", 8, 40), c("x", 12, 40) }
			expect(TargetSelect.lock(s, list, 0, OPTS)).toBe("a")
			expect(s.locked).toBe(true)
			TargetSelect.step(s, { c("a", 19, 90), c("b", 0, 5) }, 5, OPTS)
			expect(s.current).toBe("a") -- a lock is never replaced by the soft logic
			expect(TargetSelect.switch(s, list, 6, OPTS, 1)).toBe("b")
			expect(TargetSelect.switch(s, list, 6, OPTS, 1)).toBe("x")
			expect(TargetSelect.switch(s, list, 6, OPTS, 1)).toBe("a")
			expect(TargetSelect.switch(s, list, 6, OPTS, -1)).toBe("x")
			expect(s.locked).toBe(true)
			TargetSelect.release(s)
			expect(s.current).toBeNil()
			expect(s.locked).toBe(false)
			-- a tap lock needs a visible, eligible target in range
			expect(TargetSelect.lockOn(s, c("h", 1, 10, { visible = false }), 0, OPTS)).toBe(false)
			expect(TargetSelect.lockOn(s, c("t", 1, 10), 0, OPTS)).toBe(true)
			expect(s.current).toBe("t")
		end)

		it("LockOn / Manual (auto off): no soft target, a lock stays until released", function()
			local manual = { range = 100, acquire = 20, auto = false }
			local s = TargetSelect.new()
			expect((TargetSelect.step(s, { c("a", 1, 10) }, 0, manual))).toBeNil()
			TargetSelect.lock(s, { c("a", 1, 10) }, 0, manual)
			expect((TargetSelect.step(s, { c("a", 1, 10) }, 1, manual))).toBe("a")
		end)
	end)

	describe("FA-0.48-02 §1 §5 | the aim bends toward the CURRENT position, inside the cone only", function()
		local origin = Vector3.new(0, 0, 0)
		it("outside the cone, Manual or with no target: unchanged", function()
			local aim = Vector3.new(0, 0, -50)
			expect(TargetSelect.bend(origin, aim, Vector3.new(50, 0, -50), 10, 1)).toBe(aim)
			expect(TargetSelect.bend(origin, aim, nil, 10, 1)).toBe(aim)
			expect(TargetSelect.bend(origin, aim, Vector3.new(1, 0, -50), 0, 1)).toBe(aim)
		end)
		it("share 1 aims at the target's current position (no lead); a partial share stays between", function()
			local aim = Vector3.new(0, 0, -50)
			local target = Vector3.new(3, 0, -50)
			expect(TargetSelect.bend(origin, aim, target, 10, 1)).toBe(target)
			local half = TargetSelect.bend(origin, aim, target, 10, 0.5)
			expect(half.X > 0 and half.X < 3).toBe(true)
			-- a moving target: the point is where it IS, never ahead of it
			local moved = Vector3.new(4, 0, -50)
			expect(TargetSelect.bend(origin, aim, moved, 10, 1)).toBe(moved)
			-- B02 bench: the cone is measured from the camera (eye), like the
			-- selection; seen from the hand the same aim can be outside it
			local hand = Vector3.new(0, 1.5, 0)
			local eye = Vector3.new(0, 6, 8)
			local dummy = Vector3.new(0, 2, -14)
			-- the cursor 1.5 studs beside the dummy; the camera ray lands on the floor behind it
			local beside = Vector3.new(1.5, 2, -14)
			local raw = eye + (beside - eye) * 1.5
			expect(TargetSelect.angleBetween(raw - hand, dummy - hand) > 6).toBe(true)
			expect(TargetSelect.angleBetween(raw - eye, dummy - eye) <= 6).toBe(true)
			expect(TargetSelect.bend(hand, raw, dummy, 6, 1)).toBe(raw)
			expect(TargetSelect.bend(hand, raw, dummy, 6, 1, eye)).toBe(dummy)
		end)
	end)

	describe("FA-0.48-02 §4 | area placement preview", function()
		local origin = Vector3.new(0, 0, 0)
		it("centres on the target while the aim stays near it, then stays free after leading away", function()
			local p = TargetSelect.newPlacement(true)
			local target = Vector3.new(0, 0, -30)
			expect(TargetSelect.place(p, origin, Vector3.new(1, 0, -30), target, 60, 10)).toBe(target)
			-- the target moves: the preview follows until commit
			local moved = Vector3.new(2, 0, -30)
			expect(TargetSelect.place(p, origin, Vector3.new(1, 0, -30), moved, 60, 10)).toBe(moved)
			-- lead it / place between targets: free from now on
			local lead = Vector3.new(15, 0, -30)
			expect(TargetSelect.place(p, origin, lead, moved, 60, 10)).toBe(lead)
			expect(p.mode).toBe("Free")
			expect(TargetSelect.place(p, origin, Vector3.new(1, 0, -30), moved, 60, 10)).toBe(Vector3.new(1, 0, -30))
		end)
		it("ground only (no target) and clamped to the cast range exactly like the server", function()
			local p = TargetSelect.newPlacement(false)
			local far = TargetSelect.place(p, origin, Vector3.new(0, 0, -200), nil, 60, 10)
			expect(far).toBe(Vector3.new(0, 0, -60))
			local clamped = TargetSelect.clamp(origin, Vector3.new(30, 40, 0), 10)
			expect(clamped.X).toBeNear(6, 0.001)
			expect(clamped.Y).toBeNear(8, 0.001)
		end)
		it("commit freezes the point (nothing tracks afterwards); cancel casts nothing", function()
			local p = TargetSelect.newPlacement(true)
			local target = Vector3.new(0, 0, -30)
			TargetSelect.place(p, origin, target, target, 60, 10)
			expect(TargetSelect.commit(p)).toBe(target)
			expect(TargetSelect.place(p, origin, target, Vector3.new(9, 0, -30), 60, 10)).toBe(target)
			local q = TargetSelect.newPlacement(true)
			TargetSelect.place(q, origin, target, target, 60, 10)
			TargetSelect.cancel(q)
			expect(TargetSelect.commit(q)).toBeNil()
		end)
	end)

	describe("FA-0.48-02 §2 | highlight look and colour-independent shapes", function()
		it("soft colours by kind, the colour-blind palette when set, four distinct shapes", function()
			local kinds = { "Hostile", "Friendly", "Environment", "Neutral" }
			for _, mode in { "Off", "Deuteranopia", "Protanopia", "Tritanopia" } do
				local palette = SettingsRules.palette(mode)
				local seen: { [string]: boolean } = {}
				for _, kind in kinds do
					local key = tostring(TargetSelect.colorFor(kind, palette))
					expect(seen[key]).toBeNil()
					seen[key] = true
				end
			end
			expect(TargetSelect.colorFor("Hostile", nil)).toBe(Targeting.Colors.Hostile)
			local shapes: { [string]: boolean } = {}
			for _, kind in kinds do
				local glyph = TargetSelect.glyphFor(kind)
				expect(shapes[glyph]).toBeNil()
				shapes[glyph] = true
			end
		end)
	end)

	describe("FA-0.48-02 §6 / PX06-16 | settings (validated; flag off = the old settings)", function()
		it("every new pref is flagged, valid by default and range-checked", function()
			for _, key in
				{
					"TargetMode",
					"TargetStrength",
					"Key_TargetLock",
					"Key_TargetSwitch",
					"TargetHighlight",
					"TargetGlyphs",
					"CameraSensitivity",
					"AimSensitivity",
				}
			do
				expect(Settings.Prefs[key].flag).toBe("Targeting048")
			end
			expect((SettingsRules.validate("TargetMode", "Manual", {}))).toBe(true)
			expect((SettingsRules.validate("TargetMode", "Aimbot", {}))).toBe(false)
			expect((SettingsRules.validate("TargetStrength", 1.5, {}))).toBe(false)
			expect((SettingsRules.validate("TargetStrength", 0 / 0, {}))).toBe(false)
			expect((SettingsRules.validate("CameraSensitivity", 0.1, {}))).toBe(false)
			expect((SettingsRules.validate("AimSensitivity", 1.5, {}))).toBe(true)
		end)

		it("flag off: the new prefs are hidden and never block an existing binding", function()
			FeatureFlags._set("Targeting048", false)
			expect(SettingsRules.active(Settings.Prefs.TargetMode)).toBe(false)
			expect(SettingsRules.active(Settings.Prefs.Key_Swap)).toBe(true)
			expect((SettingsRules.validate("Key_Swap", "T", {}))).toBe(true) -- as before 0.48
			FeatureFlags._set("Targeting048", true)
			expect(SettingsRules.active(Settings.Prefs.TargetMode)).toBe(true)
			expect((SettingsRules.validate("Key_Swap", "T", {}))).toBe(false) -- now the lock key
			-- a key the player already bound keeps it; the new action gives way
			local resolved = SettingsRules.resolve({ Key_Cast = "T" })
			expect(resolved.Key_Cast).toBe("T")
			expect(resolved.Key_TargetLock).toBe("None")
			FeatureFlags._set("Targeting048", nil)
		end)
	end)

	describe("PX06-06 | clear cast states on the hotbar", function()
		local function facts(patch: { [string]: any }): any
			local out = {
				hasSpell = true,
				blocked = false,
				cooldown = 0,
				mana = 100,
				cost = 20,
				free = false,
				casting = false,
				interruptedAt = nil,
				now = 10,
			}
			for k, v in patch do
				out[k] = v
			end
			return out
		end
		it("Empty, Casting, Interrupted (briefly), Unavailable, Cooldown, NoMana, Ready in that order", function()
			expect(CastState.of(facts({ hasSpell = false }))).toBe("Empty")
			expect(CastState.of(facts({ casting = true, cooldown = 3 }))).toBe("Casting")
			expect(CastState.of(facts({ interruptedAt = 9.5, blocked = true }))).toBe("Interrupted")
			expect(CastState.of(facts({ interruptedAt = 10 - CastState.InterruptShow - 0.1 }))).toBe("Ready")
			expect(CastState.of(facts({ blocked = true, cooldown = 2 }))).toBe("Unavailable")
			expect(CastState.of(facts({ cooldown = 2, mana = 0 }))).toBe("Cooldown")
			expect(CastState.of(facts({ mana = 5 }))).toBe("NoMana")
			expect(CastState.of(facts({ mana = 5, free = true }))).toBe("Ready")
			expect(CastState.labelKey("NoMana")).toBe("Ui.Targeting.State.NoMana")
			expect(CastState.labelKey("Ready")).toBeNil()
		end)
	end)

	describe("C-TGT | the 0.3 touch aim assist is folded in (same pick, plus pickIndex for taps)", function()
		it("pick and pickIndex agree", function()
			local list = {
				{ screen = Vector2.new(100, 100), world = Vector3.new(1, 0, 0), onScreen = true },
				{ screen = Vector2.new(520, 300), world = Vector3.new(2, 0, 0), onScreen = true },
				{ screen = Vector2.new(505, 305), world = Vector3.new(3, 0, 0), onScreen = false },
			}
			expect(AimAssist.pickIndex(list, Vector2.new(500, 300))).toBe(2)
			expect(AimAssist.pick(list, Vector2.new(500, 300))).toBe(Vector3.new(2, 0, 0))
			expect(AimAssist.pickIndex(list, Vector2.new(900, 900), 70)).toBeNil()
		end)
	end)

	describe("FA-0.48-02 §8 | security and flag-off parity (source rules)", function()
		local controller = fs.readFile("src/client/Controllers/Common/TargetingController.luau")
		local input = fs.readFile("src/client/Controllers/Common/InputController.luau")
		local net = fs.readFile("src/shared/Net.luau")

		it("no new remote: RequestCast(slot, aimPoint, seq) stays the only intent", function()
			local from = string.find(net, "-- 0.48 Targeting (FA-0.48-02)", 1, true)
			local to = string.find(net, "-- 0.48 Feedback (WP04)", 1, true)
			expect(from ~= nil and to ~= nil).toBe(true)
			local block = string.sub(net, (from :: number) + 33, (to :: number) - 1)
			expect(string.find(block, '"', 1, true)).toBeNil()
			expect(string.find(controller, "FireServer", 1, true)).toBeNil()
			expect(string.find(controller, "TryCast", 1, true)).toBeNil() -- selecting / locking never casts
			local spell = fs.readFile("src/client/Controllers/Common/SpellController.luau")
			expect(string.find(spell, "RequestCast:FireServer(slot, aimPoint, nextSeq)", 1, true) ~= nil).toBe(true)
			local service = fs.readFile("src/server/Services/Common/SpellService.luau")
			expect(
				string.find(
					service,
					"local function onRequestCast(player: Player, slot: unknown, aimPoint: unknown, seq: unknown)",
					1,
					true
				) ~= nil
			).toBe(true)
		end)

		it("never through walls, never hidden things: occluded highlight and glyph, no secret classes", function()
			expect(string.find(controller, "HighlightDepthMode.Occluded", 1, true) ~= nil).toBe(true)
			expect(string.find(controller, "AlwaysOnTop = false", 1, true) ~= nil).toBe(true)
			expect(string.find(controller, "AlwaysOnTop = true", 1, true)).toBeNil()
			expect(string.find(controller, "GlyphAnchor", 1, true)).toBeNil()
			expect(string.find(controller, "TreasureClue", 1, true)).toBeNil()
			expect(string.find(controller, "inSight(", 1, true) ~= nil).toBe(true)
			for _, word in { "Invisible", "Glamour", "HiddenUntilSolved" } do
				expect(string.find(controller, word, 1, true) ~= nil).toBe(true)
			end
		end)

		it("flag off: the controller does nothing and input keeps the 0.3 path", function()
			expect(string.find(controller, "if not enabled() then\n\t\treturn -- flag off", 1, true) ~= nil).toBe(true)
			expect(string.find(input, 'FeatureFlags.isEnabled("Targeting048")', 1, true) ~= nil).toBe(true)
			-- a flagged pref can't be saved while its flag is off (server)
			local settingsService = fs.readFile("src/server/Services/Common/SettingsService.luau")
			expect(string.find(settingsService, "SettingsRules.active(Settings.Prefs[key])", 1, true) ~= nil).toBe(true)
			-- the 0.3 touch snap is still there for the flag-off game
			expect(string.find(input, "AimAssist.pick(candidates, screenPos)", 1, true) ~= nil).toBe(true)
			for _, path in
				{
					"src/server/Util/TrainingDummy.luau",
					"src/server/Spells/Summon.luau",
					"src/server/Services/Common/DuelService.luau",
					"src/client/Controllers/Common/HudController.luau",
				}
			do
				local source = fs.readFile(path)
				expect(`{path} {string.find(source, 'isEnabled("Targeting048")', 1, true) ~= nil}`).toBe(`{path} true`)
			end
		end)

		it("selecting a slot never casts", function()
			local at = string.find(input, "function InputController:SelectSlot", 1, true) :: number
			local body = string.sub(input, at, string.find(input, "\nend", at, true) :: number)
			expect(string.find(body, "TryCast", 1, true)).toBeNil()
			local hud = fs.readFile("src/client/Controllers/Common/HudController.luau")
			expect(string.find(hud, "TryCast", 1, true)).toBeNil()
		end)
	end)
end
