--!strict
-- 0.47 E closure OB-E-27: the boss trait cues and charge gauges
-- (BossTelegraphController) honour the player's saved settings like the
-- other HUD layers: the gauge pills follow the "Spell hotbar" HUD toggle,
-- "Reduced motion" reduces the cues ([DEFAULT]: your own draw nothing, an
-- opponent's keep a static glyph mark), and toggling back restores the full
-- cue, live (SettingsController:Watch / All, no rejoin).
-- Doc: docs/audits/0.47/E/BOSS_REWARDS.md §8.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Shared = "ReplicatedStorage/Shared/"
	local Telegraph = Runtime.require(Shared .. "Config/BossTelegraph047")
	local SettingsRules = Runtime.require(Shared .. "Util/SettingsRules")
	local BossTelegraph = Runtime.require(Shared .. "Util/BossTelegraph")

	local CONTROLLER = "src/client/Controllers/Common/BossTelegraphController.luau"
	local STATIC = { mark = true, weights = true }

	local function prefs(stored: { [string]: any }): { [string]: any }
		return SettingsRules.resolve(stored)
	end
	local function same(a: { string }, b: { string }): boolean
		if #a ~= #b then
			return false
		end
		for i, v in a do
			if b[i] ~= v then
				return false
			end
		end
		return true
	end
	local function eachPhase(fn: (style: any, phase: string, full: { string }) -> ())
		for _, style in Telegraph.Styles do
			fn(style, "fire", style.draw)
			if style.prime then
				fn(style, "prime", style.prime)
			end
		end
	end

	describe("0.47 E OB-E-27 | boss cues and gauges follow the HUD / effects settings", function()
		it("the gauge pills follow the Spell hotbar HUD toggle (default on)", function()
			expect(BossTelegraph.gaugesShown(prefs({}))).toBe(true)
			expect(BossTelegraph.gaugesShown(prefs({ Hud_Hotbar = false }))).toBe(false)
			expect(BossTelegraph.gaugesShown(prefs({ Hud_Hotbar = true }))).toBe(true)
		end)

		it("default settings draw every trait's full cue, yours and an opponent's", function()
			local default = prefs({})
			eachPhase(function(style, phase, full)
				expect(same(BossTelegraph.draws(style, phase, true, default), full)).toBe(true)
				expect(same(BossTelegraph.draws(style, phase, false, default), full)).toBe(true)
			end)
		end)

		it("Reduced motion: your own cues draw nothing", function()
			local reduced = prefs({ ReducedMotion = true })
			eachPhase(function(style, phase)
				expect(#BossTelegraph.draws(style, phase, true, reduced)).toBe(0)
			end)
		end)

		it("Reduced motion: an opponent's cue keeps only a static glyph mark (minimal counterplay cue)", function()
			local reduced = prefs({ ReducedMotion = true })
			eachPhase(function(style, phase)
				local draws = BossTelegraph.draws(style, phase, false, reduced)
				expect(#draws >= 1).toBe(true)
				for _, kind in draws do
					expect(STATIC[kind]).toBe(true)
				end
			end)
		end)

		it("toggling back restores the pills and the full cues", function()
			local stored: { [string]: any } = { Hud_Hotbar = false, ReducedMotion = true }
			expect(BossTelegraph.gaugesShown(prefs(stored))).toBe(false)
			stored.Hud_Hotbar, stored.ReducedMotion = true, false
			local back = prefs(stored)
			expect(BossTelegraph.gaugesShown(back)).toBe(true)
			eachPhase(function(style, phase, full)
				expect(same(BossTelegraph.draws(style, phase, true, back), full)).toBe(true)
			end)
		end)

		it("the controller applies them live: Watch hides the pill row, each cue reads the current prefs", function()
			local source = fs.readFile(CONTROLLER)
			expect(string.find(source, "registry.SettingsController", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "SettingsController:Watch(", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "row.Visible = BossTelegraph.gaugesShown(prefs)", 1, true) ~= nil).toBe(true)
			expect(
				string.find(source, "BossTelegraph.draws(style, fact.phase, own, SettingsController:All())", 1, true)
					~= nil
			).toBe(true)
			-- the old unconditional draw list is gone
			expect(string.find(source, "style.prime else style.draw", 1, true)).toBeNil()
		end)
	end)
end
