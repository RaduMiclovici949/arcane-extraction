--!strict
-- 0.47 E closure OB-E-26 (founder FA-0.47-06: proper PvP counterplay; FA-0.47-02:
-- nothing superficial): the 32 boss piece traits are readable to both sides.
-- Every trait is driven through the REAL Spells/Context.hit / CombatService /
-- BossGearService (tests/lib/BossWorld) and must publish a "BossTraitCue"
-- fact to the wielder and to a nearby opponent (not a far one); every cue's
-- draw kinds have a client handler; charge traits publish their gauge;
-- the cue is facts only; the Attune button exists in both hubs.
-- Doc: docs/audits/0.47/E/BOSS_REWARDS.md §8.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Shared = "ReplicatedStorage/Shared/"
	local BossGear = Runtime.require(Shared .. "Config/BossGear047")
	local Telegraph = Runtime.require(Shared .. "Config/BossTelegraph047")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Rules = Runtime.require(Shared .. "Util/BossGearRules")
	local BossTelegraph = Runtime.require(Shared .. "Util/BossTelegraph")
	local BossWorld = require("./lib/BossWorld")(Runtime)
	local piece, spell, world = BossWorld.piece, BossWorld.spell, BossWorld.world
	local Vector3 = Runtime.Vector3

	local CONTROLLER = "src/client/Controllers/Common/BossTelegraphController.luau"
	local ORIGIN = Vector3.new(0, 0, 0)
	local function at(x: number): any
		return Vector3.new(x, 0, 0)
	end

	-- the 32 base traits
	local BASE: { any } = {}
	for _, def in BossGear.Traits do
		if not def.witnessed then
			table.insert(BASE, def)
		end
	end
	table.sort(BASE, function(a, b)
		return a.id < b.id
	end)

	local function cues(w: any, traitId: string?, phase: string?): { any }
		local out = {}
		for _, sent in w.net.sent do
			local data = sent.args[1]
			if
				sent.remote == "BossTraitCue"
				and (traitId == nil or data.trait == traitId)
				and (phase == nil or data.phase == phase)
			then
				table.insert(out, sent)
			end
		end
		return out
	end
	local function sentTo(list: { any }, player: any): number
		local n = 0
		for _, sent in list do
			if sent.player == player then
				n += 1
			end
		end
		return n
	end

	local function wearerWithPlates(w: any, key: string, plates: number): (any, any)
		local p, h = w.wizard(ORIGIN, { Armor = piece(key, "Wardcoat") })
		w.Combat:SetPlateOverride(p, plates)
		return p, h
	end

	-- key -> drives the trait once through the real hit / damage path.
	-- Returns the source player.
	local FOCUS: { [string]: (any) -> any } = {
		WeirBell = function(w)
			local c = w.wielder("WeirBell")
			local n = w.npc(at(10), 1000, 1000)
			for _ = 1, 3 do
				w.hit(c, n, spell("Arcane"))
			end
			return c
		end,
		BlackstoneHound = function(w)
			local c = w.wielder("BlackstoneHound")
			w.hit(c, w.npc(at(30)), spell("Fire"))
			return c
		end,
		BellDiver = function(w)
			local c = w.wielder("BellDiver")
			w.hit(c, w.npc(at(10), 1000, 1000), spell("Water"))
			return c
		end,
		Exchequer = function(w)
			local c = w.wielder("Exchequer")
			w.hit(c, w.npc(at(10), 30, 100), spell("Arcane", 10))
			return c
		end,
		ErrataChoir = function(w)
			local c = w.wielder("ErrataChoir")
			for _, id in { "A", "B", "C" } do
				w.cast(c, id)
			end
			w.hit(c, w.npc(at(10), 1000, 1000), spell("Arcane"))
			return c
		end,
		RelayCustodian = function(w)
			local c = w.wielder("RelayCustodian")
			w.hit(c, w.npc(at(10), 1000, 1000), spell("Storm"))
			return c
		end,
		CrownProxy = function(w)
			local c = w.wielder("CrownProxy")
			local n = w.npc(at(10))
			w.Combat:AddShield(n, 50, 30)
			w.hit(c, n, spell("Arcane"))
			return c
		end,
		LastAnchorage = function(w)
			local c = w.wielder("LastAnchorage")
			for i = 1, 4 do
				w.cast(c, `S{i}`)
			end
			w.hit(c, w.npc(at(20)), spell("Water"))
			return c
		end,
		Reedwheel = function(w)
			local c = w.wielder("Reedwheel")
			w.hit(c, w.npc(at(20), 1000, 1000), spell("Water"))
			return c
		end,
		Mournroot = function(w)
			local c, own = w.wielder("Mournroot")
			own.Health = 50
			local n = w.npc(at(10))
			w.status:Apply(n, "Root", { duration = 2 })
			w.hit(c, n, spell("Nature"))
			return c
		end,
		Galeheart = function(w)
			local c = w.wielder("Galeheart")
			for i = 1, 4 do
				w.cast(c, `S{i}`)
			end
			w.hit(c, w.npc(at(10), 1000, 1000), spell("Wind"))
			return c
		end,
		Tempest = function(w)
			local c = w.wielder("Tempest")
			local n = w.npc(at(20), 1000, 1000)
			w.npc(at(28), 1000, 1000)
			w.hit(c, n, spell("Storm"))
			return c
		end,
		Asterion = function(w)
			local c = w.wielder("Asterion")
			local n = w.npc(at(10), 1000, 1000)
			w.hit(c, n, spell("Fire"))
			w.hit(c, n, spell("Frost"))
			return c
		end,
		Gatekeeper = function(w)
			local c = w.wielder("Gatekeeper")
			w.hit(c, w.npc(at(10), 1000, 1000), spell("Earth"))
			return c
		end,
		Vharax = function(w)
			local c = w.wielder("Vharax")
			w.npc(at(26), 100, 100)
			w.hit(c, w.npc(at(20), 10, 100), spell("Fire"))
			return c
		end,
		HorizonSentinel = function(w)
			local c = w.wielder("HorizonSentinel")
			w.hit(c, w.npc(at(10), 1000, 1000), spell("Arcane"))
			return c
		end,
	}
	local WARDCOAT: { [string]: (any) -> any } = {
		WeirBell = function(w)
			local p, h = w.wearer("WeirBell")
			h.Health = 30
			w.take(h, { amount = 10 })
			return p
		end,
		BlackstoneHound = function(w)
			local p, h = w.wearer("BlackstoneHound")
			w.take(h, { amount = 10 })
			return p
		end,
		BellDiver = function(w)
			local p, h = w.wearer("BellDiver")
			w.take(h, { amount = 20 })
			return p
		end,
		Exchequer = function(w)
			local p, h = w.wearer("Exchequer")
			h.MaxHealth, h.Health = 1000, 1000
			for _ = 1, 5 do
				w.take(h, { amount = 10 })
			end
			return p
		end,
		ErrataChoir = function(w)
			local p, h = w.wearer("ErrataChoir")
			w.take(h, { amount = 20, isTick = true })
			return p
		end,
		RelayCustodian = function(w)
			local p, h = w.wearer("RelayCustodian")
			w.take(h, { amount = 20, element = "Storm" })
			return p
		end,
		CrownProxy = function(w)
			local p, h = w.wearer("CrownProxy")
			p:SetAttribute("ChannelSpell", "Beam")
			w.take(h, { amount = 20 })
			return p
		end,
		LastAnchorage = function(w)
			local p, h = w.wearer("LastAnchorage")
			h.Health = 60
			w.take(h, { amount = 30 })
			return p
		end,
		Reedwheel = function(w)
			local p, h = wearerWithPlates(w, "Reedwheel", 3)
			w.take(h, { amount = 10 })
			w.take(h, { amount = 20 })
			return p
		end,
		Mournroot = function(w)
			local p, h = w.wearer("Mournroot")
			w.take(h, { amount = 20 })
			w.runDelayed()
			return p
		end,
		Galeheart = function(w)
			local p, h = w.wearer("Galeheart")
			w.take(h, { amount = 20, element = "Fire" })
			return p
		end,
		Tempest = function(w)
			local p, h = w.wearer("Tempest")
			h.MaxHealth, h.Health = 1000, 1000
			for _ = 1, 3 do
				w.take(h, { amount = 10 })
			end
			return p
		end,
		Asterion = function(w)
			local p, h = w.wearer("Asterion")
			local a = w.wizard(at(10))
			a.red = true
			w.take(h, { amount = 20, source = a, direct = true })
			return p
		end,
		Gatekeeper = function(w)
			local p, h = wearerWithPlates(w, "Gatekeeper", 3)
			w.take(h, { amount = 10, direct = true })
			return p
		end,
		Vharax = function(w)
			local p, h = w.wearer("Vharax")
			w.npc(at(5))
			h.Health = 40
			w.take(h, { amount = 10 })
			return p
		end,
		HorizonSentinel = function(w)
			local p, h = w.wearer("HorizonSentinel")
			p:SetAttribute("Mana", 40)
			h.Health = 20
			w.take(h, { amount = 50 })
			return p
		end,
	}

	-- a world with an opponent watching from 60 studs and one 400 studs away
	local function watched(): (any, any, any)
		local w = world()
		local near = w.wizard(Vector3.new(0, 0, 60))
		local far = w.wizard(Vector3.new(0, 0, 400))
		return w, near, far
	end

	local function drive(def: any): (any, any, any, any)
		local w, near, far = watched()
		local driver = if def.slot == "Wand" then FOCUS[def.key] else WARDCOAT[def.key]
		local source = driver(w)
		return w, source, near, far
	end

	---------------------------------------------------------------------------
	describe("0.47 E OB-E-26 | every boss trait has a published cue and a client handler", function()
		it("the 32 traits each have one distinct cue style; every draw kind has a client handler", function()
			expect(#BASE).toBe(32)
			local count, names = 0, {}
			for _ in Telegraph.Styles do
				count += 1
			end
			expect(count).toBe(32)
			local source = fs.readFile(CONTROLLER)
			for _, kind in Telegraph.Draws do
				expect(string.find(source, `\n\t{kind} = function%(`) ~= nil).toBe(true)
			end
			for _, def in BASE do
				local style = Telegraph.Styles[def.id]
				expect(style ~= nil).toBe(true)
				expect(names[style.cue]).toBeNil()
				names[style.cue] = def.id
				expect(#style.draw >= 1).toBe(true)
				for _, list in { style.draw, style.prime or {} } do
					for _, kind in list do
						expect(table.find(Telegraph.Draws, kind) ~= nil).toBe(true)
					end
				end
				expect(typeof(style.color)).toBe("Color3")
				expect(#style.glyph > 0).toBe(true)
				-- a Witnessed piece reads like its base
				expect(BossTelegraph.style(def.witnessedId)).toBe(style)
			end
			expect(string.find(source, 'Net.get("BossTraitCue").OnClientEvent', 1, true) ~= nil).toBe(true)
		end)

		for _, def in BASE do
			it(`{def.displayName} ({def.id}) publishes a fire fact to its wielder and a nearby opponent`, function()
				local w, source, near, far = drive(def)
				local fire = cues(w, def.id, "fire")
				expect(sentTo(fire, source) >= 1).toBe(true)
				expect(sentTo(fire, near) >= 1).toBe(true)
				expect(sentTo(fire, far)).toBe(0)
				local data = fire[1].args[1]
				expect(data.source).toBe(source)
				expect(typeof(data.at)).toBe("Vector3")
				-- what the client draws reads back from the fact
				expect(BossTelegraph.read(data) ~= nil).toBe(true)
			end)
		end

		it(
			"geometry facts: the arc's end, the current's size, the nova's radius, the reflect's target, the weights",
			function()
				local function first(key: string, slot: string): any
					local def = BossGear.Traits[`Boss.{key}.{slot}`]
					local w = drive(def)
					return cues(w, def.id, "fire")[1].args[1]
				end
				local arc = first("Tempest", "Focus")
				expect(arc.to.X).toBe(28)
				local current = first("Reedwheel", "Focus")
				expect(current.radius).toBe(6)
				expect(current.duration).toBe(3)
				expect(first("Vharax", "Focus").radius).toBe(10)
				expect(first("Asterion", "Wardcoat").to.X).toBe(10)
				expect(first("BellDiver", "Focus").count).toBe(1)
				expect(first("HorizonSentinel", "Wardcoat").duration).toBe(1)
				expect(first("Tempest", "Wardcoat").duration).toBeNear(4)
			end
		)

		it("action primes: the Omen mark at the 2nd bell hit, the pending Echo then its landing", function()
			local bell = BossGear.Traits["Boss.WeirBell.Focus"]
			local w, _, near = drive(bell)
			local prime = cues(w, bell.id, "prime")
			expect(#prime >= 1).toBe(true)
			expect(sentTo(prime, near) >= 1).toBe(true)
			expect(prime[1].args[1].duration).toBe(6)
			local echo = BossGear.Traits["Boss.Mournroot.Wardcoat"]
			local w2 = drive(echo)
			local pending = cues(w2, echo.id, "prime")
			expect(#pending >= 1).toBe(true)
			expect(pending[1].args[1].duration).toBe(3)
			expect(#cues(w2, echo.id, "fire") >= 1).toBe(true) -- the echo landed
		end)

		it("the Bosses047 flag off, police runs and unequipped pieces publish nothing", function()
			local off = world({ flag = false })
			local c = off.wielder("Reedwheel")
			off.hit(c, off.npc(at(20), 1000, 1000), spell("Water"))
			expect(#cues(off)).toBe(0)
			local w = world()
			local cop = w.wielder("Reedwheel")
			cop.police = true
			w.hit(cop, w.npc(at(20), 1000, 1000), spell("Water"))
			expect(#cues(w)).toBe(0)
		end)

		it("steady reductions read at most once per SteadyInterval per wearer", function()
			local w = world()
			local _, h = w.wearer("WeirBell")
			h.MaxHealth, h.Health = 1000, 300
			for _ = 1, 3 do
				w.take(h, { amount = 5 })
			end
			expect(#cues(w, "Boss.WeirBell.Wardcoat")).toBe(1)
			w.T += Telegraph.SteadyInterval + 0.1
			w.take(h, { amount = 5 })
			expect(#cues(w, "Boss.WeirBell.Wardcoat")).toBe(2)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 E OB-E-26 | charge traits publish their gauge (HUD + nameplate glyph)", function()
		it("the gauge traits are exactly those whose rules publish a charge", function()
			local gauges = 0
			for _, def in BASE do
				local value, max = Rules.charge(Rules.newState(), def, 0)
				local style = Telegraph.Styles[def.id]
				expect(value ~= nil).toBe(style.gauge ~= nil)
				expect(max ~= nil).toBe(style.gauge ~= nil)
				if style.gauge then
					gauges += 1
				end
			end
			expect(gauges).toBe(12)
		end)

		it("equipping a gauge piece publishes value, max and trait; unequipped slots clear them", function()
			for _, def in BASE do
				if Telegraph.Styles[def.id].gauge then
					local w = world()
					local p = if def.slot == "Wand" then w.wielder(def.key) else w.wearer(def.key)
					local name = if def.slot == "Wand" then "BossCharge" else "BossWardCharge"
					expect(typeof(p:GetAttribute(name))).toBe("number")
					expect(typeof(p:GetAttribute(name .. "Max"))).toBe("number")
					expect(p:GetAttribute(name .. "Trait")).toBe(def.id)
					local text = BossTelegraph.gaugeText(def.id, p:GetAttribute(name), p:GetAttribute(name .. "Max"))
					expect(string.find(text, def.displayName, 1, true) ~= nil).toBe(true)
					expect(string.find(text, "Ui.BossTelegraph", 1, true)).toBeNil()
					local other = if def.slot == "Wand" then "BossWardCharge" else "BossCharge"
					expect(p:GetAttribute(other .. "Trait")).toBeNil()
				end
			end
		end)

		it("Third Ring counts hits (primed one short), Stamped Seal counts to the void hit", function()
			local w = world()
			local c = w.wielder("WeirBell")
			local n = w.npc(at(10), 1000, 1000)
			expect(c:GetAttribute("BossCharge")).toBe(0)
			w.hit(c, n, spell("Arcane"))
			expect(c:GetAttribute("BossCharge")).toBe(1)
			w.hit(c, n, spell("Arcane"))
			expect(c:GetAttribute("BossCharge")).toBe(2)
			expect(BossTelegraph.primed("Boss.WeirBell.Focus", 2, 3)).toBe(true)
			expect(BossTelegraph.primed("Boss.WeirBell.Focus", 1, 3)).toBe(false)
			w.hit(c, n, spell("Arcane"))
			expect(c:GetAttribute("BossCharge")).toBe(0) -- tolled
			expect(BossTelegraph.primed("Boss.Exchequer.Wardcoat", 4, 5)).toBe(true)
			expect(BossTelegraph.primed("Boss.Exchequer.Wardcoat", 3, 5)).toBe(false)
		end)

		it("decaying and cooldown gauges are re-published live (Broken Gate, Wyrmfire, Pressure Valve)", function()
			local w = world()
			local heartbeat = w.fakes.RunService.Heartbeat
			local p, h = w.wearer("BlackstoneHound")
			expect(p:GetAttribute("BossWardCharge")).toBe(1)
			w.take(h, { amount = 10 })
			expect(p:GetAttribute("BossWardCharge")).toBe(0)
			w.T += 7
			heartbeat:Fire(Telegraph.RefreshSeconds)
			expect(p:GetAttribute("BossWardCharge")).toBe(1)

			local c = w.wielder("Vharax")
			expect(c:GetAttribute("BossCharge")).toBe(1)
			w.hit(c, w.npc(at(20), 10, 100), spell("Fire"))
			expect(c:GetAttribute("BossCharge")).toBe(0)
			w.T += 7
			heartbeat:Fire(Telegraph.RefreshSeconds)
			expect(c:GetAttribute("BossCharge")).toBe(1)

			local g = w.wielder("Galeheart")
			w.cast(g, "A")
			w.cast(g, "B")
			expect(g:GetAttribute("BossCharge")).toBe(2)
			w.T += 6
			heartbeat:Fire(Telegraph.RefreshSeconds)
			expect(g:GetAttribute("BossCharge")).toBe(0)

			local r, rh = w.wearer("HorizonSentinel")
			expect(r:GetAttribute("BossWardCharge")).toBe(1)
			r:SetAttribute("Mana", 40)
			rh.Health = 20
			w.take(rh, { amount = 50 })
			expect(r:GetAttribute("BossWardCharge")).toBe(0)
			expect(BossTelegraph.gaugeText("Boss.HorizonSentinel.Wardcoat", 0, 1)).toBe(
				(string.gsub(Strings.en["Ui.BossTelegraph.Spent"], "{trait}", "Spare Relay"))
			)
		end)

		it("a gauge that becomes primed sends ONE prime fact that nearby opponents receive", function()
			local w, near = watched()
			local c = w.wielder("ErrataChoir")
			local id = "Boss.ErrataChoir.Focus"
			w.cast(c, "A")
			w.cast(c, "B")
			expect(#cues(w, id, "prime")).toBe(0)
			w.cast(c, "C")
			local prime = cues(w, id, "prime")
			expect(sentTo(prime, c)).toBe(1)
			expect(sentTo(prime, near)).toBe(1)
			w.fakes.RunService.Heartbeat:Fire(Telegraph.RefreshSeconds)
			expect(#cues(w, id, "prime")).toBe(2) -- unchanged (one to each)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 E OB-E-26 | facts only (the client trusts and decides nothing)", function()
		it("BossTraitCue is a server -> client fact: no server handler, no client send, no client state", function()
			local net = fs.readFile("src/shared/Net.luau")
			expect(string.find(net, '\n\t"BossTraitCue"', 1, true) ~= nil).toBe(true)
			local controller = fs.readFile(CONTROLLER)
			expect(string.find(controller, "FireServer", 1, true)).toBeNil()
			expect(string.find(controller, ":SetAttribute(", 1, true)).toBeNil()
			local function scan(dir: string)
				for _, name in fs.readDir(dir) do
					local path = `{dir}/{name}`
					if fs.isDir(path) then
						scan(path)
					elseif string.sub(name, -5) == ".luau" then
						local source = fs.readFile(path)
						expect(string.find(source, 'Net.get("BossTraitCue").OnServerEvent', 1, true)).toBeNil()
						if string.find(path, "src/client", 1, true) then
							expect(string.find(source, 'get("BossTraitCue"):FireServer', 1, true)).toBeNil()
						end
					end
				end
			end
			scan("src")
			local service = fs.readFile("src/server/Services/Common/BossGearService.luau")
			expect(string.find(service, "Cue:FireClient(", 1, true) ~= nil).toBe(true)
			expect(string.find(service, "Cue.OnServerEvent", 1, true)).toBeNil()
		end)

		it("the payload carries only the documented facts", function()
			local allowed = {
				trait = true,
				phase = true,
				source = true,
				at = true,
				from = true,
				to = true,
				target = true,
				radius = true,
				duration = true,
				count = true,
			}
			for _, def in BASE do
				local w = drive(def)
				for _, sent in cues(w) do
					for key in sent.args[1] do
						expect(allowed[key]).toBe(true)
					end
					expect(#sent.args).toBe(1)
				end
			end
		end)

		it("the client reader rejects junk and clamps to display bounds", function()
			local good = { trait = "Boss.Tempest.Focus", phase = "fire", at = at(1) }
			expect(BossTelegraph.read(good) ~= nil).toBe(true)
			expect(BossTelegraph.read(nil)).toBeNil()
			expect(BossTelegraph.read("x")).toBeNil()
			expect(BossTelegraph.read({ trait = "Nope", phase = "fire", at = at(1) })).toBeNil()
			expect(BossTelegraph.read({ trait = "Boss.Tempest.Focus", phase = "boom", at = at(1) })).toBeNil()
			expect(BossTelegraph.read({ trait = "Boss.Tempest.Focus", phase = "fire", at = Vector3.new(0 / 0, 0, 0) })).toBeNil()
			expect(BossTelegraph.read({ trait = "Boss.Tempest.Focus", phase = "fire", at = 5 })).toBeNil()
			local clamped = BossTelegraph.read({
				trait = "Boss.Tempest.Focus.Witnessed",
				phase = "prime",
				at = at(1),
				radius = 1e9,
				duration = math.huge,
				count = 99,
				to = "elsewhere",
			})
			expect(clamped.radius).toBe(Telegraph.MaxRadius)
			expect(clamped.duration).toBeNil() -- not finite: dropped
			expect(clamped.count).toBe(Telegraph.MaxCount)
			expect(clamped.to).toBeNil()
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 E OB-E-26 | the Attune button in both hubs", function()
		it('the Tavern workbench and the home gear bench both send RequestGearProject("Attune", uid)', function()
			local tavern = fs.readFile("src/client/Controllers/Tavern/TavernController.luau")
			expect(string.find(tavern, 'stationType = "Workbench"', 1, true) ~= nil).toBe(true)
			expect(string.find(tavern, "attune = true", 1, true) ~= nil).toBe(true)
			local window = fs.readFile("src/client/Util/CraftingWindow.luau")
			expect(string.find(window, 'if options.attune and FeatureFlags.isEnabled("Bosses047")', 1, true) ~= nil).toBe(
				true
			)
			expect(string.find(window, 'FireServer("Attune", item.uid)', 1, true) ~= nil).toBe(true)
			expect(string.find(window, 'Text.get("Ui.CraftingWindow.Attune")', 1, true) ~= nil).toBe(true)
			local home = fs.readFile("src/client/Controllers/Neighborhood/HomeStationsController.luau")
			expect(string.find(home, 'FireServer("Attune", item.uid)', 1, true) ~= nil).toBe(true)
			-- the server accepts the action in both hubs (and nowhere else)
			local service = fs.readFile("src/server/Services/Common/GearProjectService.luau")
			expect(string.find(service, 'kind ~= "Tavern" and kind ~= "Neighborhood"', 1, true) ~= nil).toBe(true)
			for _, key in { "Ui.CraftingWindow.Attune", "Ui.CraftingWindow.AttuneRow", "Ui.CraftingWindow.AttuneReady" } do
				expect(Strings.en[key] ~= nil).toBe(true)
			end
		end)
	end)
end
