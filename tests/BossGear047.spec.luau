--!strict
-- 0.47 E closure, founder FA-0.47-06 (OB-E-16 / OB-E-17 / OB-E-18): boss
-- reward depth. Every one of the 32 boss piece traits is observed through
-- the REAL spell hit (Spells/Context.hit) and the REAL CombatService
-- (ApplyDamage: incoming modifiers, shields, plates, death preventers, kill
-- and plate-break callbacks) with the real BossGearService wired in; only
-- StatusService, PlayerStateService, InventoryService, RaidService,
-- SpellService, StateService and GearService are small fakes (they record).
-- Plus: gear score / Effective Power, caps, distinctness, lawfulness, the
-- Witness Seal (challenge incentive) and Witness attunement, the 32 distinct
-- boss materials and their Chapter F links, collectibles unchanged.
-- Doc: docs/audits/0.47/E/BOSS_REWARDS.md.

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Items = Runtime.require(Shared .. "Config/Items")
	local BossGear = Runtime.require(Shared .. "Config/BossGear047")
	local BossMaterials = Runtime.require(Shared .. "Config/BossMaterials047")
	local Traits = Runtime.require(Shared .. "Config/Traits")
	local StatCaps = Runtime.require(Shared .. "Config/StatCaps")
	local Statuses = Runtime.require(Shared .. "Config/Statuses")
	local SpellsConfig = Runtime.require(Shared .. "Config/Spells")
	local SpellBalance = Runtime.require(Shared .. "Config/SpellBalance")
	local PlayerConfig = Runtime.require(Shared .. "Config/Player")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local GearProjects = Runtime.require(Shared .. "Config/GearProjects")
	local BossPools = Runtime.require(Shared .. "Config/BossPools")
	local Text = Runtime.require(Shared .. "Util/Text")
	local Rules = Runtime.require(Shared .. "Util/BossGearRules")
	local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
	local EffectivePower = Runtime.require(Shared .. "Util/EffectivePower")
	local ItemLedger = Runtime.require(Server .. "Util/ItemLedger")
	local Vector3, CFrame = Runtime.Vector3, Runtime.CFrame
	local Caps = StatCaps.BossTraits

	-- key -> { Focus = item id, Wardcoat = item id }
	local PIECE: { [string]: { [string]: string } } = {}
	for id, t in Items do
		local def = type(t) == "table" and t.trait and BossGear.Traits[t.trait]
		if def and not def.witnessed then
			PIECE[def.key] = PIECE[def.key] or {}
			PIECE[def.key][if def.slot == "Wand" then "Focus" else "Wardcoat"] = id
		end
	end

	local uidCounter = 0
	local function piece(key: string, part: string, witnessed: boolean?): any
		uidCounter += 1
		local id = PIECE[key][part]
		local item: any = { uid = `bg{uidCounter}`, id = id, tier = Items[id].tier }
		if witnessed then
			item.trait = BossGear.Traits[Items[id].trait].witnessedId
		end
		return item
	end

	local function spell(element: string, damage: number?): any
		return { id = `Test{element}`, element = element, damage = damage or 20, kind = "Projectile" }
	end

	local function fakeInstance(className: string): any
		return {
			ClassName = className,
			Destroy = function(self)
				self.destroyed = true
			end,
		}
	end

	---------------------------------------------------------------------------
	-- the world: real Context + CombatService + BossGearService
	---------------------------------------------------------------------------
	local function world(opts: { flag: boolean? }?): any
		local o = opts or {}
		local w: any = {
			T = 100,
			npcModels = {},
			deferred = {},
			delayed = {},
			impulses = {},
			manaGiven = {},
			cuts = {},
			parts = {},
			equipCbs = {},
			runCbs = {},
			castCbs = {},
			applied = {},
			interrupted = {},
		}
		local env, fakes = Services.engine(Runtime, {
			CollectionService = {
				GetTagged = function()
					return w.npcModels
				end,
				AddTag = function() end,
				HasTag = function()
					return false
				end,
				GetInstanceAddedSignal = function()
					return Services.signal()
				end,
			},
			PhysicsService = {},
		})
		w.fakes = fakes
		local flags = { Bosses047 = o.flag ~= false }
		local fakeTask = {
			spawn = function(fn, ...)
				fn(...)
			end,
			defer = function(fn, ...)
				table.insert(w.deferred, { fn = fn, args = table.pack(...) })
			end,
			delay = function(seconds, fn, ...)
				table.insert(w.delayed, { at = w.T + seconds, fn = fn, args = table.pack(...) })
			end,
			wait = function(seconds)
				w.T += seconds or 0
			end,
		}
		local fakeOs = setmetatable({
			clock = function()
				return w.T
			end,
		}, { __index = os })
		local net = Services.net()
		w.net = net
		local modules: { [string]: any } = {
			Net = net,
			FeatureFlags = {
				isEnabled = function(name: string)
					return flags[name] == true
				end,
			},
			Items = Items,
			BossGear047 = BossGear,
			BossGearRules = Rules,
			StatCaps = StatCaps,
			Statuses = Statuses,
			Spells = SpellsConfig,
			SpellBalance = SpellBalance,
			Player = PlayerConfig,
			Strings = Strings,
			Text = Text,
		}
		local overrides = {
			game = env.game,
			workspace = env.workspace,
			Instance = { new = fakeInstance },
			task = fakeTask,
			os = fakeOs,
			warn = function() end,
			__modules = modules,
		}
		local Context = Runtime.loadFresh(Server .. "Spells/Context", overrides)
		w.Context = Context
		modules.Context = setmetatable({
			visualPart = function(name: string, size: any, cframe: any)
				local part = fakeInstance("Part")
				part.Name, part.Size, part.CFrame = name, size, cframe
				table.insert(w.parts, part)
				return part
			end,
		}, { __index = Context })

		-- fakes: StatusService (records, Frailty math as Config/Statuses)
		local active: { [any]: { [string]: { magnitude: number?, expires: number } } } = {}
		local status: any = {}
		function status:Apply(h, id, options)
			table.insert(w.applied, { h = h, id = id, options = options })
			active[h] = active[h] or {}
			active[h][id] = { magnitude = options.magnitude, expires = w.T + (options.duration or 0) }
			return true
		end
		function status:Has(h, id)
			local s = active[h] and active[h][id]
			return s ~= nil and s.expires > w.T
		end
		function status:Remove(h, id)
			if active[h] then
				active[h][id] = nil
			end
		end
		function status:Interrupt(h)
			table.insert(w.interrupted, h)
		end
		function status:HasElement()
			return false
		end
		function status:GetSource()
			return nil
		end
		function status:IsInvulnerable(h)
			return status:Has(h, "Invulnerable")
		end
		function status:DamageTakenMultiplier(h)
			local m = 1
			for id, s in active[h] or {} do
				local def = Statuses[id]
				if def and def.damageTaken == "magnitude" and s.expires > w.T then
					m *= 1 + (s.magnitude or 0)
				end
			end
			return m
		end
		function status:BreakOn() end
		function status:HealMultiplier()
			return 1
		end
		w.status = status
		local gear = {
			Get = function(_, _, stat)
				return if stat == "spellDamage" then 1 else 0
			end,
			ConsumeAmbush = function()
				return 1
			end,
			GetAll = function()
				return {}
			end,
			WandMultiplier = function()
				return 1
			end,
			DamageTakenMultiplier = function()
				return 1
			end,
		}
		local inventory = {
			GetEquipped = function(_, p)
				return p.equipped
			end,
			GetArmorPlates = function(_, p)
				local armor = p.equipped and p.equipped.Armor
				local t = type(armor) == "table" and Items[armor.id]
				return t and t.plates or 0
			end,
			OnEquippedChanged = function(_, cb)
				table.insert(w.equipCbs, cb)
			end,
		}
		local raid = {
			IsPolice = function(_, p)
				return p.police == true
			end,
			OnRunStarted = function(_, cb)
				table.insert(w.runCbs, cb)
			end,
			IsInRun = function()
				return true
			end,
		}
		local playerState = {
			ReduceCooldowns = function(_, p, seconds, except)
				table.insert(w.cuts, { p = p, seconds = seconds, except = except })
			end,
			DrainMana = function(_, p, amount)
				local mana = p:GetAttribute("Mana") or 0
				local taken = math.min(mana, amount)
				p:SetAttribute("Mana", mana - taken)
				return taken
			end,
			GiveMana = function(_, p, amount)
				table.insert(w.manaGiven, { p = p, amount = amount })
				p:SetAttribute("Mana", (p:GetAttribute("Mana") or 0) + amount)
			end,
		}
		local spellService = {
			OnCastAccepted = function(_, cb)
				table.insert(w.castCbs, cb)
			end,
			Impulse = function(_, h, v)
				table.insert(w.impulses, { h = h, v = v })
			end,
		}
		local state = {
			IsGhost = function(_, p)
				return p.ghost == true
			end,
			CanFight = function()
				return true
			end,
			CanAttack = function()
				return true
			end,
			CanBeHurt = function()
				return true
			end,
			IsRed = function(_, v)
				return v.red == true
			end,
			GhostMayAttack = function()
				return true
			end,
		}
		local Combat = Runtime.loadFresh(Server .. "Services/Common/CombatService", overrides)
		Combat:Init({
			StateService = state,
			StatusService = status,
			GearService = gear,
			InventoryService = inventory,
			RaidService = raid,
		})
		Combat:Start()
		local BossGearService = Runtime.loadFresh(Server .. "Services/Common/BossGearService", overrides)
		BossGearService:Init({
			CombatService = Combat,
			StatusService = status,
			PlayerStateService = playerState,
			InventoryService = inventory,
			RaidService = raid,
			SpellService = spellService,
			StateService = state,
		})
		BossGearService:Start()
		w.Combat, w.BossGear = Combat, BossGearService
		w.ctx = { Combat = Combat, Status = status, Gear = gear, BossGear = BossGearService, impulse = function() end }

		local function body(pos: any, health: number?, maxHealth: number?): (any, any)
			local attrs: { [string]: any } = {}
			local humanoid: any = { ClassName = "Humanoid", Health = health or 100, MaxHealth = maxHealth or 100 }
			local root = { Name = "HumanoidRootPart", Position = pos, CFrame = CFrame.new(pos) }
			local model: any = { Name = "Body" }
			function model:FindFirstChild(name)
				return if name == "HumanoidRootPart" then root else nil
			end
			function model:FindFirstChildOfClass(className)
				return if className == "Humanoid" then humanoid else nil
			end
			function model:GetAttribute(name)
				return attrs[name]
			end
			function model:SetAttribute(name, value)
				attrs[name] = value
			end
			humanoid.Parent = model
			function humanoid:TakeDamage(n)
				humanoid.Health = math.max(0, humanoid.Health - n)
			end
			function humanoid:GetAttribute()
				return nil
			end
			function humanoid:SetAttribute() end
			return humanoid, model
		end
		-- a creature (legal prey) or, with legal = false, a townsperson
		function w.npc(pos: any, health: number?, maxHealth: number?, legal: boolean?): any
			local humanoid, model = body(pos, health, maxHealth)
			model:SetAttribute("LegalHunt", legal ~= false)
			table.insert(w.npcModels, model)
			return humanoid
		end
		local nextId = 0
		function w.wizard(pos: any, equipped: { [string]: any }?): (any, any)
			nextId += 1
			local player = Services.player(nextId, fakes.Players)
			local humanoid, model = body(pos)
			player.Character = model
			player.equipped = { Wand = false, Armor = false, Bag = false, Trinket = false }
			for slot, item in equipped or {} do
				player.equipped[slot] = item
			end
			table.insert(fakes.Players.list, player)
			for _, cb in w.equipCbs do
				cb(player)
			end
			return player, humanoid
		end
		function w.flush()
			while #w.deferred > 0 do
				local job = table.remove(w.deferred, 1)
				job.fn(table.unpack(job.args, 1, job.args.n))
			end
		end
		function w.hit(caster: any, humanoid: any, s: any): number
			local dealt = Context.hit(w.ctx, caster, s, humanoid, { direct = true })
			w.flush()
			return dealt
		end
		function w.take(humanoid: any, info: any): number
			local dealt = Combat:ApplyDamage(humanoid, info)
			w.flush()
			return dealt
		end
		function w.cast(player: any, spellId: string)
			for _, cb in w.castCbs do
				cb(player, spellId)
			end
		end
		function w.runDelayed()
			local jobs = w.delayed
			w.delayed = {}
			for _, job in jobs do
				w.T = math.max(w.T, job.at)
				job.fn(table.unpack(job.args, 1, job.args.n))
			end
		end
		function w.newRun(player: any)
			for _, cb in w.runCbs do
				cb(player)
			end
		end
		function w.statusOn(h: any, id: string): any
			local found = nil
			for _, a in w.applied do
				if a.h == h and a.id == id then
					found = a
				end
			end
			return found
		end
		function w.count(list: { any }, h: any): number
			local n = 0
			for _, entry in list do
				if (entry.h or entry) == h then
					n += 1
				end
			end
			return n
		end
		-- a wearer with no plates (so `dealt` is health only)
		function w.wearer(key: string, witnessed: boolean?): (any, any)
			local p, h = w.wizard(Vector3.new(0, 0, 0), { Armor = piece(key, "Wardcoat", witnessed) })
			Combat:SetPlateOverride(p, 0)
			return p, h
		end
		function w.wielder(key: string, witnessed: boolean?): (any, any)
			return w.wizard(Vector3.new(0, 0, 0), { Wand = piece(key, "Focus", witnessed) })
		end
		return w
	end

	local ORIGIN = Vector3.new(0, 0, 0)
	local function at(x: number): any
		return Vector3.new(x, 0, 0)
	end

	---------------------------------------------------------------------------
	describe("FA-0.47-06 OB-E-16 | Focus traits through Spells/Context.hit + CombatService", function()
		it(
			"Third Ring (Weir Bell): the third hit on one target in 6 s tolls 8 + Slow 0.8, Omen marks the second",
			function()
				local w = world()
				local c = w.wielder("WeirBell")
				local n = w.npc(at(10), 1000, 1000)
				w.hit(c, n, spell("Arcane"))
				expect(w.statusOn(n, "Omen")).toBeNil()
				w.hit(c, n, spell("Arcane"))
				expect(w.statusOn(n, "Omen") ~= nil).toBe(true) -- the telegraph
				expect(n.Health).toBe(960)
				w.hit(c, n, spell("Arcane"))
				expect(n.Health).toBe(1000 - 60 - 8)
				local slow = w.statusOn(n, "Slow")
				expect(slow.options.magnitude).toBe(0.8)
				expect(slow.options.duration).toBe(0.8)
				-- outside the window the count restarts
				w.T += 7
				w.hit(c, n, spell("Arcane"))
				w.T += 7
				w.hit(c, n, spell("Arcane"))
				expect(n.Health).toBe(932 - 40)
			end
		)

		it("Long Leash (Blackstone Hound): a hit from 25+ studs deals +12 % and Slows 0.85", function()
			local w = world()
			local c = w.wielder("BlackstoneHound")
			local far = w.npc(at(30))
			local near = w.npc(at(10))
			expect(w.hit(c, far, spell("Fire"))).toBeNear(22.4)
			expect(w.statusOn(far, "Slow").options.magnitude).toBe(0.85)
			expect(w.hit(c, near, spell("Fire"))).toBe(20)
			expect(w.statusOn(near, "Slow")).toBeNil()
		end)

		it(
			"Snagged Weights (Bell Diver): every hit hangs a weight, Slow 0.9 / 0.8 / 0.7, capped at 3, gone after 2 s",
			function()
				local w = world()
				local c = w.wielder("BellDiver")
				local n = w.npc(at(10), 1000, 1000)
				local seen = {}
				for _ = 1, 4 do
					w.hit(c, n, spell("Water"))
					table.insert(seen, w.statusOn(n, "Slow").options.magnitude)
				end
				expect(string.format("%.1f %.1f %.1f %.1f", seen[1], seen[2], seen[3], seen[4])).toBe("0.9 0.8 0.7 0.7")
				w.T += 3
				w.hit(c, n, spell("Water"))
				expect(w.statusOn(n, "Slow").options.magnitude).toBeNear(0.9)
			end
		)

		it("Audit Window (Exchequer Die): +18 % on a target below 35 % health", function()
			local w = world()
			local c = w.wielder("Exchequer")
			expect(w.hit(c, w.npc(at(10), 30, 100), spell("Arcane", 10))).toBeNear(11.8)
			expect(w.hit(c, w.npc(at(10), 50, 100), spell("Arcane", 10))).toBe(10)
		end)

		it(
			"Wrong Citation (Errata Choir): 3 different spells in 8 s arm +20 % and an interrupt, 8 s cooldown",
			function()
				local w = world()
				local c = w.wielder("ErrataChoir")
				local n = w.npc(at(10), 1000, 1000)
				w.cast(c, "A")
				w.cast(c, "A")
				w.cast(c, "A")
				expect(w.hit(c, n, spell("Arcane"))).toBe(20) -- one spell repeated cites nothing
				w.cast(c, "A")
				w.cast(c, "B")
				w.cast(c, "C")
				expect(c:GetAttribute("BossCharge")).toBe(3)
				expect(w.hit(c, n, spell("Arcane"))).toBeNear(24)
				expect(w.count(w.interrupted, n)).toBe(1)
				w.cast(c, "D")
				w.cast(c, "E")
				w.cast(c, "F")
				expect(w.hit(c, n, spell("Arcane"))).toBe(20) -- cooldown
			end
		)

		it(
			"Return Current (Relay Custodian): a hit cuts your other cooldowns 0.4 s (0.5 s apart), told to the hotbar",
			function()
				local w = world()
				local c = w.wielder("RelayCustodian")
				local n = w.npc(at(10), 1000, 1000)
				w.hit(c, n, spell("Storm"))
				expect(#w.cuts).toBe(1)
				expect(w.cuts[1].seconds).toBeNear(0.4)
				expect(w.cuts[1].except).toBe("TestStorm") -- the spell that hit keeps its cooldown
				w.T += 0.2
				w.hit(c, n, spell("Storm"))
				expect(#w.cuts).toBe(1)
				w.T += 0.4
				w.hit(c, n, spell("Storm"))
				expect(#w.cuts).toBe(2)
				expect(c:GetAttribute("BossCooldownCut")).toBeNear(0.8)
			end
		)

		it("Restricted Lane (Crown Proxy): a hit on a shielded target strips every shield, 10 s cooldown", function()
			local w = world()
			local c = w.wielder("CrownProxy")
			local n = w.npc(at(10))
			w.Combat:AddShield(n, 50, 30)
			w.hit(c, n, spell("Arcane"))
			expect(w.Combat:HasShield(n)).toBe(false)
			w.Combat:AddShield(n, 50, 30)
			w.T += 5
			w.hit(c, n, spell("Arcane"))
			expect(w.Combat:HasShield(n)).toBe(true) -- cooldown: the shield only absorbed the hit
			-- control: without the Focus the shield stays
			local w2 = world()
			local plain = w2.wizard(ORIGIN)
			local n2 = w2.npc(at(10))
			w2.Combat:AddShield(n2, 50, 30)
			w2.hit(plain, n2, spell("Arcane"))
			expect(w2.Combat:HasShield(n2)).toBe(true)
		end)

		it("Anchor Tone (Last Anchorage): every 4th cast arms a pull toward you + Root 0.6 s", function()
			local w = world()
			local c = w.wielder("LastAnchorage")
			local n = w.npc(at(20))
			for i = 1, 3 do
				w.cast(c, `S{i}`)
			end
			w.hit(c, n, spell("Water"))
			expect(#w.impulses).toBe(0)
			w.cast(c, "S4")
			expect(c:GetAttribute("BossCharge")).toBe(4)
			w.hit(c, n, spell("Water"))
			expect(#w.impulses).toBe(1)
			expect(w.impulses[1].v.X < 0).toBe(true) -- toward the caster at x = 0
			expect(w.statusOn(n, "Root").options.duration).toBe(0.6)
		end)

		it(
			"Channel Current (Reedwheel): a hit leaves a visible current, 4 dps for 3 s in 6 studs, 4 s cooldown",
			function()
				local w = world()
				local c = w.wielder("Reedwheel")
				local n = w.npc(at(20), 1000, 1000)
				local beside = w.npc(at(24), 1000, 1000)
				local away = w.npc(at(40), 1000, 1000)
				w.hit(c, n, spell("Water"))
				expect(#w.parts).toBe(1)
				expect(w.parts[1].Name).toBe("BossCurrent")
				expect(w.parts[1].destroyed).toBe(true)
				expect(beside.Health).toBe(1000 - 12)
				expect(n.Health).toBe(1000 - 20 - 12)
				expect(away.Health).toBe(1000)
				w.hit(c, n, spell("Water")) -- the current took 3 s: still on cooldown
				expect(#w.parts).toBe(1)
			end
		)

		it("Heart Root (Duskroot): a hit on a Slowed or Rooted target heals you 12 % of the damage", function()
			local w = world()
			local c, own = w.wielder("Mournroot")
			own.Health = 50
			local n = w.npc(at(10))
			w.hit(c, n, spell("Nature"))
			expect(own.Health).toBe(50)
			w.status:Apply(n, "Root", { duration = 2 })
			w.hit(c, n, spell("Nature"))
			expect(own.Health).toBeNear(52.4)
		end)

		it(
			"Pressure Valve (Lowwater): 4 casts build pressure, the next hit vents +20 % and a knockback; it decays in 5 s",
			function()
				local w = world()
				local c = w.wielder("Galeheart")
				local n = w.npc(at(10), 1000, 1000)
				for i = 1, 3 do
					w.cast(c, `S{i}`)
				end
				expect(w.hit(c, n, spell("Wind"))).toBe(20)
				w.cast(c, "S4")
				expect(c:GetAttribute("BossCharge")).toBe(4)
				expect(c:GetAttribute("BossChargeMax")).toBe(4)
				expect(w.hit(c, n, spell("Wind"))).toBeNear(24)
				expect(#w.impulses).toBe(1)
				expect(w.impulses[1].v.X > 0).toBe(true) -- away from the caster
				for i = 1, 4 do
					w.cast(c, `T{i}`)
				end
				w.T += 6
				expect(w.hit(c, n, spell("Wind"))).toBe(20) -- vented into the air
			end
		)

		it(
			"Lightning Lane (Breakwatch): a Storm hit arcs 35 % to the nearest other target within 12 studs, 2 s cooldown",
			function()
				local w = world()
				local c = w.wielder("Tempest")
				local n = w.npc(at(20), 1000, 1000)
				local near = w.npc(at(28), 1000, 1000)
				local farther = w.npc(at(31), 1000, 1000)
				w.hit(c, n, spell("Fire"))
				expect(near.Health).toBe(1000) -- not Storm
				w.hit(c, n, spell("Storm"))
				expect(near.Health).toBeNear(1000 - 7)
				expect(farther.Health).toBe(1000)
				w.hit(c, n, spell("Storm"))
				expect(near.Health).toBeNear(1000 - 7) -- cooldown
			end
		)

		it("Aligned Stars (Starwatch): a hit of a different element within 5 s of your last deals +15 %", function()
			local w = world()
			local c = w.wielder("Asterion")
			local n = w.npc(at(10), 1000, 1000)
			expect(w.hit(c, n, spell("Fire"))).toBe(20)
			expect(w.hit(c, n, spell("Frost"))).toBeNear(23)
			expect(w.hit(c, n, spell("Frost"))).toBe(20)
			w.T += 6
			expect(w.hit(c, n, spell("Fire"))).toBe(20)
		end)

		it(
			"Exposed Keystone (Screeshard): an Earth / Nature hit makes the target Frail 12 % for 3 s (6 s per target)",
			function()
				local w = world()
				local c = w.wielder("Gatekeeper")
				local n = w.npc(at(10), 1000, 1000)
				w.hit(c, n, spell("Earth"))
				expect(w.statusOn(n, "Frailty").options.magnitude).toBeNear(0.12)
				-- the next hit lands through CombatService's damage-taken multiplier
				expect(w.hit(c, n, spell("Fire"))).toBeNear(22.4)
				local before = #w.applied
				w.hit(c, n, spell("Nature"))
				expect(#w.applied).toBe(before) -- per-target cooldown
				w.T += 6
				w.hit(c, n, spell("Nature"))
				expect(#w.applied).toBe(before + 1)
			end
		)

		it(
			"Wyrmfire (Far Reliquary Wyrm): a kill bursts 18 Fire within 10 studs of the fallen, 6 s cooldown",
			function()
				local w = world()
				local c = w.wielder("Vharax")
				local prey = w.npc(at(20), 10, 100)
				local beside = w.npc(at(26), 100, 100)
				local away = w.npc(at(40), 100, 100)
				w.hit(c, prey, spell("Fire"))
				expect(prey.Health).toBe(0)
				expect(beside.Health).toBe(82)
				expect(away.Health).toBe(100)
				local second = w.npc(at(20), 10, 100)
				w.hit(c, second, spell("Fire"))
				expect(beside.Health).toBe(82) -- cooldown
			end
		)

		it(
			"Reserve Drain (Horizonward): a hit drains 6 mana from a wizard (you get half) or gives 3 against a creature",
			function()
				local w = world()
				local c = w.wielder("HorizonSentinel")
				c:SetAttribute("Mana", 0)
				local n = w.npc(at(10), 1000, 1000)
				w.hit(c, n, spell("Arcane"))
				expect(c:GetAttribute("Mana")).toBe(3)
				local v, vh = w.wizard(at(12))
				v.red = true
				v:SetAttribute("Mana", 50)
				w.T += 2
				w.hit(c, vh, spell("Arcane"))
				expect(v:GetAttribute("Mana")).toBe(44)
				expect(c:GetAttribute("Mana")).toBe(6)
				w.T += 0.5
				w.hit(c, vh, spell("Arcane"))
				expect(v:GetAttribute("Mana")).toBe(44) -- 1 s cooldown
			end
		)
	end)

	---------------------------------------------------------------------------
	describe("FA-0.47-06 OB-E-16 | Wardcoat traits through CombatService:ApplyDamage", function()
		it("High-Water Mark (Weir Bell): below 40 % health you take 15 % less", function()
			local w = world()
			local _, h = w.wearer("WeirBell")
			expect(w.take(h, { amount = 10 })).toBe(10)
			h.Health = 30
			expect(w.take(h, { amount = 10 })).toBeNear(8.5)
		end)

		it("Broken Gate (Blackstone Hound): the first hit after 6 s untouched is cut 30 %", function()
			local w = world()
			local _, h = w.wearer("BlackstoneHound")
			expect(w.take(h, { amount = 10 })).toBeNear(7)
			expect(w.take(h, { amount = 10 })).toBe(10)
			w.T += 7
			expect(w.take(h, { amount = 10 })).toBeNear(7)
		end)

		it("Diving Line (Bell Diver): a hit of 15 %+ of max health gives Haste 1.25 for 2 s, 10 s cooldown", function()
			local w = world()
			local _, h = w.wearer("BellDiver")
			w.take(h, { amount = 10 })
			expect(w.statusOn(h, "Haste")).toBeNil()
			w.take(h, { amount = 20 })
			local haste = w.statusOn(h, "Haste")
			expect(haste.options.magnitude).toBe(1.25)
			expect(haste.options.duration).toBe(2)
			local before = #w.applied
			w.take(h, { amount = 20 })
			expect(#w.applied).toBe(before)
		end)

		it(
			"Stamped Seal (Exchequer Die): every 5th hit you take is stamped void (trait damage never counts)",
			function()
				local w = world()
				local p, h = w.wearer("Exchequer")
				h.MaxHealth, h.Health = 1000, 1000
				for _ = 1, 4 do
					expect(w.take(h, { amount = 10 })).toBe(10)
				end
				expect(p:GetAttribute("BossWardCharge")).toBe(4)
				expect(p:GetAttribute("BossWardChargeMax")).toBe(5)
				expect(w.take(h, { amount = 10, trait = "Boss.Vharax.Focus" })).toBe(10) -- no loop, no count
				expect(w.take(h, { amount = 10 })).toBe(0)
				expect(w.take(h, { amount = 10 })).toBe(10)
			end
		)

		it("Credited Shelf (Errata Choir): area, tick and summon damage is cut 25 %, direct hits are not", function()
			local w = world()
			local _, h = w.wearer("ErrataChoir")
			expect(w.take(h, { amount = 20, isTick = true })).toBeNear(15)
			expect(w.take(h, { amount = 20, direct = true })).toBe(20)
		end)

		it(
			"Isolation Lever (Relay Custodian): a Storm / Arcane hit grants a shield of 25 % of it after it lands, 8 s cooldown",
			function()
				local w = world()
				local p, h = w.wearer("RelayCustodian")
				w.take(h, { amount = 20, element = "Fire" })
				expect(w.Combat:HasShield(h)).toBe(false)
				expect(w.take(h, { amount = 20, element = "Storm" })).toBe(20) -- the shield never eats its own hit
				expect(p:GetAttribute("ShieldHP")).toBe(5)
				local health = h.Health
				w.take(h, { amount = 4, element = "Fire" })
				expect(h.Health).toBe(health)
			end
		)

		it("Hearing Lane (Crown Proxy): while channeling a spell or a Waygate you take 25 % less", function()
			local w = world()
			local p, h = w.wearer("CrownProxy")
			expect(w.take(h, { amount = 20 })).toBe(20)
			p:SetAttribute("ChannelSpell", "Beam")
			expect(w.take(h, { amount = 20 })).toBeNear(15)
			p:SetAttribute("ChannelSpell", nil)
			p:SetAttribute("ExtractEndsAt", 5)
			expect(w.take(h, { amount = 20 })).toBeNear(15)
		end)

		it(
			"Neutral Tension (Last Anchorage): a hit crossing 50 % health takes only half below the line, 20 s cooldown",
			function()
				local w = world()
				local _, h = w.wearer("LastAnchorage")
				h.Health = 60
				expect(w.take(h, { amount = 30 })).toBeNear(20) -- 10 above the line, 20 below halved
				expect(h.Health).toBeNear(40)
				h.Health = 60
				expect(w.take(h, { amount = 30 })).toBe(30) -- cooldown
			end
		)

		it("Raised Platform (Reedwheel): a breaking plate raises a 12 shield for 4 s, 12 s cooldown", function()
			local w = world()
			local p, h = w.wizard(ORIGIN, { Armor = piece("Reedwheel", "Wardcoat") })
			w.Combat:SetPlateOverride(p, 3)
			w.take(h, { amount = 10 })
			expect(w.Combat:HasShield(h)).toBe(false)
			w.take(h, { amount = 20 }) -- the first plate breaks
			expect(p:GetAttribute("ShieldHP")).toBe(12)
			w.T += 5
			w.take(h, { amount = 37 }) -- 12 eaten by the shield, the second plate breaks: cooldown
			expect(w.Combat:HasShield(h)).toBe(false)
		end)

		it("Mourner's Echo (Duskroot): a hit of 10 %+ max health defers 40 % of it 3 s, 6 s cooldown", function()
			local w = world()
			local _, h = w.wearer("Mournroot")
			expect(w.take(h, { amount = 5 })).toBe(5)
			expect(w.take(h, { amount = 20 })).toBeNear(12)
			expect(w.statusOn(h, "Echo").options.duration).toBe(3)
			expect(h.Health).toBeNear(83)
			w.runDelayed()
			expect(h.Health).toBeNear(75) -- the echo lands
			expect(w.take(h, { amount = 20 })).toBe(20) -- cooldown (the echo took 3 s)
		end)

		it("Cooling Core (Lowwater): Fire hits are cut 20 % and 30 % of them returns as mana", function()
			local w = world()
			local p, h = w.wearer("Galeheart")
			p:SetAttribute("Mana", 0)
			expect(w.take(h, { amount = 20, element = "Frost" })).toBe(20)
			expect(w.take(h, { amount = 20, element = "Fire" })).toBeNear(16)
			expect(p:GetAttribute("Mana")).toBeNear(6)
		end)

		it("Storm Eye (Breakwatch): 3 hits within 4 s open a 4 s eye where hits are cut 30 %, 15 s cooldown", function()
			local w = world()
			local p, h = w.wearer("Tempest")
			h.MaxHealth, h.Health = 1000, 1000
			for _ = 1, 3 do
				expect(w.take(h, { amount = 10 })).toBe(10)
			end
			expect(p:GetAttribute("BossWardCharge")).toBe(1)
			expect(w.take(h, { amount = 10 })).toBeNear(7)
			w.T += 5
			for _ = 1, 4 do
				expect(w.take(h, { amount = 10 })).toBe(10) -- cooldown
			end
		end)

		it("False Star (Starwatch): a direct hit reflects 15 % as Light to the attacker, 3 s cooldown", function()
			local w = world()
			local _, h = w.wearer("Asterion")
			local a, ah = w.wizard(at(10))
			a.red = true
			w.take(h, { amount = 20, source = a, direct = true })
			expect(ah.Health).toBeNear(97)
			w.take(h, { amount = 20, source = a, direct = true })
			expect(ah.Health).toBeNear(97) -- cooldown
			w.T += 4
			w.take(h, { amount = 20, source = a })
			expect(ah.Health).toBeNear(97) -- not a direct hit
		end)

		it("Fitted Stones (Screeshard): each intact plate (max 4) cuts direct hits 4 %", function()
			local w = world()
			local p, h = w.wizard(ORIGIN, { Armor = piece("Gatekeeper", "Wardcoat") })
			w.Combat:SetPlateOverride(p, 3)
			expect(w.take(h, { amount = 10, direct = true })).toBeNear(8.8)
			expect(w.take(h, { amount = 10 })).toBe(10)
			w.Combat:SetPlateOverride(p, 0)
			expect(w.take(h, { amount = 10, direct = true })).toBe(10)
		end)

		it(
			"Coil Pulse (Far Reliquary Wyrm): hit below 50 % health, you repel everyone within 8 studs, 12 s cooldown",
			function()
				local w = world()
				local _, h = w.wearer("Vharax")
				local n = w.npc(at(5))
				local away = w.npc(at(20))
				w.take(h, { amount = 10 })
				expect(#w.impulses).toBe(0)
				h.Health = 40
				w.take(h, { amount = 10 })
				expect(#w.impulses).toBe(1)
				expect(w.impulses[1].h).toBe(n)
				expect(w.impulses[1].v.X > 0).toBe(true)
				expect(w.count(w.impulses, away)).toBe(0)
				w.take(h, { amount = 10 })
				expect(#w.impulses).toBe(1) -- cooldown
			end
		)

		it(
			"Spare Relay (Horizonward): a lethal hit with 30+ mana leaves 1 health, spends all mana, 1 s Invulnerable, once a run",
			function()
				local w = world()
				local p, h = w.wearer("HorizonSentinel")
				p:SetAttribute("Mana", 40)
				h.Health = 20
				w.take(h, { amount = 50 })
				expect(h.Health).toBe(1)
				expect(p:GetAttribute("Mana")).toBe(0)
				expect(w.statusOn(h, "Invulnerable").options.duration).toBe(1)
				expect(#w.net.sent).toBe(1) -- told to the wearer
				w.T += 2
				p:SetAttribute("Mana", 40)
				w.take(h, { amount = 50 })
				expect(h.Health).toBe(0) -- once a run
				w.newRun(p)
				h.Health = 20
				p:SetAttribute("Mana", 20)
				w.take(h, { amount = 50 })
				expect(h.Health).toBe(0) -- not enough mana
				w.newRun(p)
				h.Health = 20
				p:SetAttribute("Mana", 40)
				w.take(h, { amount = 50, unpreventable = true })
				expect(h.Health).toBe(0) -- an arrest is never prevented
			end
		)
	end)

	---------------------------------------------------------------------------
	describe("FA-0.47-06 OB-E-16 | Witnessed, caps, rules of engagement", function()
		it("a Witnessed piece is 25 % stronger (Third Ring 10 + Slow 0.75; Long Leash +15 %)", function()
			local w = world()
			local c = w.wielder("WeirBell", true)
			local n = w.npc(at(10), 1000, 1000)
			for _ = 1, 3 do
				w.hit(c, n, spell("Arcane"))
			end
			expect(n.Health).toBe(1000 - 60 - 10)
			expect(w.statusOn(n, "Slow").options.magnitude).toBeNear(0.75)
			local leash = w.wielder("BlackstoneHound", true)
			expect(w.hit(leash, w.npc(at(30)), spell("Fire"))).toBeNear(23)
		end)

		it("StatCaps.BossTraits caps every trait, Witnessed included (and a fabricated strong trait)", function()
			for id, def in BossGear.Traits do
				for _, e in def.effects do
					local s = def.scale
					if e.kind == "amp" then
						expect(`{id} {e.amount * s <= Caps.outgoing}`).toBe(`{id} true`)
					elseif e.kind == "reduce" or e.kind == "calm" then
						expect(`{id} {1 - (1 - e.multiplier) * s >= Caps.incomingMin}`).toBe(`{id} true`)
					elseif e.kind == "reflect" then
						expect(`{id} {e.ratio * s <= Caps.reflect}`).toBe(`{id} true`)
					elseif e.kind == "heal" then
						expect(`{id} {e.ratio * s <= Caps.heal}`).toBe(`{id} true`)
					elseif e.kind == "status" and e.id == "Slow" then
						expect(`{id} {1 - (1 - e.magnitude) * s >= Caps.slowMin}`).toBe(`{id} true`)
					elseif e.kind == "status" and e.id == "Frailty" then
						expect(`{id} {e.magnitude * s <= Caps.frailty}`).toBe(`{id} true`)
					end
				end
			end
			-- the rules clamp anything stronger
			local strong: any = {
				trigger = { on = "farHit", distance = 0 },
				effects = { { kind = "amp", amount = 2 } },
				scale = 1,
			}
			local amp = Rules.outgoing(Rules.newState(), strong, { distance = 1 }, 0)
			expect(amp).toBe(Caps.outgoing)
			local guard: any = {
				trigger = { on = "channeling" },
				effects = { { kind = "reduce", multiplier = 0.1 } },
				scale = 1,
			}
			expect((Rules.incoming(Rules.newState(), guard, {
				amount = 10,
				maxHealth = 100,
				health = 100,
				channeling = true,
			}, 0))).toBe(Caps.incomingMin)
		end)

		it(
			"a Ghost's trait never turns them Red: arcs and novas skip townsfolk, legal prey still takes them",
			function()
				local w = world()
				local c = w.wielder("Tempest")
				c.ghost = true
				local prey = w.npc(at(20), 1000, 1000)
				local townsperson = w.npc(at(25), 1000, 1000, false)
				w.hit(c, prey, spell("Storm"))
				expect(townsperson.Health).toBe(1000)
				local other = w.npc(at(28), 1000, 1000)
				w.T += 3
				w.hit(c, prey, spell("Storm"))
				expect(other.Health).toBeNear(993)
				expect(townsperson.Health).toBe(1000)
				local wyrm = w.wielder("Vharax")
				wyrm.ghost = true
				local fallen = w.npc(at(60), 5, 100)
				local bystander = w.npc(at(64), 100, 100, false)
				w.hit(wyrm, fallen, spell("Fire"))
				expect(fallen.Health).toBe(0)
				expect(bystander.Health).toBe(100)
			end
		)

		it("police runs, an unequipped Focus and the Bosses047 flag off all do nothing", function()
			local w = world()
			local cop = w.wielder("BlackstoneHound")
			cop.police = true
			expect(w.hit(cop, w.npc(at(30)), spell("Fire"))).toBe(20)
			local plain = w.wizard(ORIGIN, { Armor = piece("BlackstoneHound", "Wardcoat") })
			expect(w.hit(plain, w.npc(at(30)), spell("Fire"))).toBe(20)
			local off = world({ flag = false })
			local c = off.wielder("BlackstoneHound")
			expect(off.hit(c, off.npc(at(30)), spell("Fire"))).toBe(20)
			expect(c:GetAttribute("BossCharge")).toBeNil()
		end)

		it(
			"the 32 traits are distinct: no two pieces share a trigger + effect signature; each names its synergies and counterplay",
			function()
				local seen: { [string]: string } = {}
				local count = 0
				for id, def in BossGear.Traits do
					if not def.witnessed then
						count += 1
						local kinds = {}
						for _, e in def.effects do
							table.insert(kinds, `{e.kind}:{e.id or ""}`)
						end
						local signature =
							`{def.slot}|{def.trigger.on}|{table.concat(kinds, ",")}|{def.trigger.element and table.concat(
								def.trigger.element,
								","
							) or ""}`
						expect(`{id} {seen[signature] or "unique"}`).toBe(`{id} unique`)
						seen[signature] = id
						expect(#def.favours.elements + #def.favours.paths + #def.favours.lineages > 0).toBe(true)
						expect(#def.counterplay > 0 and #def.telegraph > 0 and #def.description > 0).toBe(true)
						-- the merged Config/Traits entry is the same trait, a boss trait with no plain stats
						expect(Traits[id].boss).toBe(def.boss)
						expect(next(Traits[id].mods)).toBeNil()
						expect(Traits[def.witnessedId].boss).toBe(def.boss)
					end
				end
				expect(count).toBe(32)
				for boss, ids in BossGear.Pieces do
					expect(Items[PIECE[BossGear.Traits[ids.Focus].key].Focus].trait).toBe(ids.Focus)
					expect(Items[PIECE[BossGear.Traits[ids.Wardcoat].key].Wardcoat].trait).toBe(ids.Wardcoat)
					expect(BossGear.Traits[ids.Focus].tier).toBe(BossGear.ByBoss[boss].tier)
				end
			end
		)

		it(
			"a boss piece keeps its trait: an instance trait can only be its own Witnessed variant; the reroll skips boss traits",
			function()
				local focus = piece("WeirBell", "Focus")
				focus.trait = "OakWand"
				expect(Rules.traitOf(focus).id).toBe("Boss.WeirBell.Focus")
				expect(ItemRules.traitOf(piece("WeirBell", "Focus"))).toBe("Boss.WeirBell.Focus")
				local source = fs.readFile("src/server/Services/Common/CraftingService.luau")
				expect(string.find(source, "not trait.boss", 1, true) ~= nil).toBe(true)
				expect(string.find(source, '"BossGear.NoReroll"', 1, true) ~= nil).toBe(true)
				-- ItemLedger: setting trait to the Witnessed variant passes, anything else is refused
				local item = piece("WeirBell", "Focus")
				local data = { Stash = { item }, Equipped = {}, Gold = 0 }
				local ok = ItemLedger.check(data, {
					reason = "t",
					setFields = { uid = item.uid, fields = { trait = "Boss.WeirBell.Focus.Witnessed" } },
				}, 50, Items)
				expect(ok ~= nil).toBe(true)
				local bad, why = ItemLedger.check(data, {
					reason = "t",
					setFields = { uid = item.uid, fields = { trait = "Boss.Vharax.Focus.Witnessed" } },
				}, 50, Items)
				expect(bad).toBeNil()
				expect(why).toBe("field trait can't be set")
			end
		)
	end)

	---------------------------------------------------------------------------
	describe("FA-0.47-06 OB-E-16 | gear score and Effective Power include the traits", function()
		local function gearScore(flag: boolean): any
			return Runtime.loadFresh(Shared .. "Util/GearScore", {
				__modules = {
					Items = Items,
					BossGearRules = Rules,
					FeatureFlags = {
						isEnabled = function(name)
							return flag and name == "Bosses047"
						end,
					},
				},
			})
		end

		it("+1 per boss piece, +1 more Witnessed; bound pieces and flag off score the tier only", function()
			local on = gearScore(true)
			local focus = piece("Vharax", "Focus")
			local tier = Items[focus.id].tier
			local function gear(item: any): any
				return { Wand = item, Spells = {} }
			end
			local off = gearScore(false)
			local plain = off.compute(gear({ uid = "y", id = focus.id, tier = tier }))
			expect(on.compute(gear(focus))).toBe(plain + 1)
			local witnessed = piece("Vharax", "Focus", true)
			expect(on.compute(gear(witnessed))).toBe(plain + 2)
			expect(off.compute(gear(witnessed))).toBe(plain)
			-- a bound (claimed) piece scores nothing, trait or not
			expect(on.compute(gear({ uid = "x", id = focus.id, tier = tier, bound = true }))).toBe(0)
			expect(Rules.score(focus)).toBe(BossGear.ScorePerTrait)
			expect(Rules.score(witnessed)).toBe(BossGear.ScorePerTrait + BossGear.ScoreWitnessed)
		end)

		it("Effective Power: a Witnessed piece has its own fingerprint (the server recomputes)", function()
			local plain = EffectivePower.snapshot({ Wand = piece("Asterion", "Focus"), Spells = {} } :: any)
			local witnessed = EffectivePower.snapshot({ Wand = piece("Asterion", "Focus", true), Spells = {} } :: any)
			expect(string.find(witnessed.fingerprint, "@w", 1, true) ~= nil).toBe(true)
			expect(string.find(plain.fingerprint, "@w", 1, true)).toBeNil()
		end)
	end)

	---------------------------------------------------------------------------
	describe("FA-0.47-06 OB-E-17 | the challenge incentive: Witness Seal + Witness attunement", function()
		it("every challenger gets exactly one Witness Seal of that boss; non-challengers get none", function()
			for _, entry in BossGear.Bosses do
				local seals = Rules.challengeRewards(entry.boss, { [1] = true, [2] = false })
				expect(seals["1"]).toBe(`BossSeal_{entry.key}`)
				expect(seals["2"]).toBeNil()
				local t = Items[seals["1"]]
				expect(t.kind).toBe("Material")
				expect(t.tier).toBe(entry.tier)
				expect(t.materialId).toBeNil() -- a stash item, never a Materials counter
			end
			expect(next(Rules.challengeRewards("GDE.Boss.Event.01", { [1] = true }))).toBeNil()
		end)

		it("seals are challenge-only: no pool, shop or loot table lists them", function()
			for _, pool in BossPools.Signature.List or {} do
				for _, e in pool.entries do
					expect(string.find(e.item, "BossSeal_", 1, true)).toBeNil()
				end
			end
			for _, path in { "src/shared/Config/LootTables.luau", "src/shared/Config/Shop.luau" } do
				if fs.isFile(path) then
					expect(string.find(fs.readFile(path), "BossSeal_", 1, true)).toBeNil()
				end
			end
		end)

		-- the real InventoryService + GearProjectService (tests/Gear047 harness)
		local function attuneHarness(stash: { any }, gold: number, place: string?, run: boolean?): any
			local data = Saves.ByVersion[8]()
			data.Stash = stash
			data.StashSlots = 50
			data.Gold = gold
			data.Run = if run then { Carried = {} } else nil
			data.Equipped = {
				Spells = { false, false, false, false, false, false },
				Armor = false,
				Bag = false,
				Wand = false,
				Trinket = false,
			}
			local env, fakes = Services.engine(Runtime)
			local player = Services.player(1, fakes.Players)
			table.insert(fakes.Players.list, player)
			local dataService = {
				GetData = function(_, p)
					return if p == player then data else nil
				end,
				IsLoaded = function()
					return true
				end,
				GetGold = function()
					return data.Gold
				end,
				TrySpendGold = function(_, _, amount)
					if data.Gold < amount then
						return false
					end
					data.Gold -= amount
					return true
				end,
				AddGold = function(_, _, amount)
					data.Gold += amount
					return true, amount
				end,
				IsUsingMock = function()
					return false
				end,
			}
			local modules = {
				Net = Services.net(),
				FeatureFlags = {
					isEnabled = function(name: string)
						return name == "Bosses047" or name == "GearProgression"
					end,
				},
				PlaceInfo = {
					kind = function()
						return place or "Tavern"
					end,
					neighborhoodId = function()
						return nil
					end,
				},
			}
			local Inventory = Services.load(Runtime, Server .. "Services/Common/InventoryService", env, modules)
			Inventory:Init({ DataService = dataService })
			local Projects = Services.load(Runtime, Server .. "Services/Common/GearProjectService", env, modules)
			Projects:Init({ DataService = dataService, InventoryService = Inventory, BuildingService = {} })
			return { data = data, player = player, Projects = Projects }
		end

		it(
			"Witness attunement: one Seal of the same boss + gold makes the piece Witnessed, once, in one transaction",
			function()
				local focus = piece("ErrataChoir", "Focus")
				local seal = { uid = "seal1", id = "BossSeal_ErrataChoir", tier = 3 }
				local h = attuneHarness({ focus, seal }, 5000)
				expect(h.Projects:Attune(h.player, focus.uid)).toBeNil()
				expect(h.data.Gold).toBe(5000 - BossGear.AttuneGold[3])
				expect(#h.data.Stash).toBe(1)
				expect(h.data.Stash[1].uid).toBe(focus.uid) -- same item, same uid
				expect(h.data.Stash[1].trait).toBe("Boss.ErrataChoir.Focus.Witnessed")
				expect(Rules.isWitnessed(h.data.Stash[1])).toBe(true)
				expect(h.Projects:Attune(h.player, focus.uid)).toBe("BossGear.AttuneAlready")
			end
		)

		it("attunement refuses: another boss's seal, no gold, a run, a map, a non-boss item", function()
			local focus = piece("ErrataChoir", "Focus")
			local wrong = { uid = "s2", id = "BossSeal_WeirBell", tier = 1 }
			local mixed = attuneHarness({ focus, wrong }, 5000)
			expect(mixed.Projects:Attune(mixed.player, focus.uid)).toBe("BossGear.AttuneNeedsSeal")
			local seal = { uid = "s3", id = "BossSeal_ErrataChoir", tier = 3 }
			local poor = attuneHarness({ focus, seal }, 10)
			expect(poor.Projects:Attune(poor.player, focus.uid)).toBe("BossGear.AttuneNeedsGold")
			expect(#poor.data.Stash).toBe(2)
			local running = attuneHarness({ focus, seal }, 5000, nil, true)
			expect(running.Projects:Attune(running.player, focus.uid)).toBe("GearProject.NotDuringRun")
			local map = attuneHarness({ focus, seal }, 5000, "Map")
			expect(map.Projects:Attune(map.player, focus.uid)).toBe("GearProject.NotAvailable")
			local wand = { uid = "w1", id = "Wand_Stormcaller", tier = Items.Wand_Stormcaller.tier }
			local other = attuneHarness({ wand, seal }, 5000)
			expect(other.Projects:Attune(other.player, wand.uid)).toBe("BossGear.AttuneNotBossPiece")
		end)

		it("the incentive strings exist", function()
			for _, key in
				{
					"BossGear.NoReroll",
					"BossGear.SpareRelay",
					"BossGear.AttuneNotBossPiece",
					"BossGear.AttuneAlready",
					"BossGear.AttuneNeedsSeal",
					"BossGear.AttuneNeedsGold",
					"BossGear.Attuned",
					"ActivityAward.ChallengeSeal047",
					"Ui.HomeStations.Attune",
				}
			do
				expect(`{key} {type(Strings.en[key])}`).toBe(`{key} string`)
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe(
		"FA-0.47-06 OB-E-18 | 32 distinct boss materials, their Chapter F links; collectibles unchanged",
		function()
			local function poolOf(boss: string): any
				for _, pool in BossPools.Signature.List do
					if pool.boss == boss then
						return pool
					end
				end
				return nil
			end

			it(
				"each boss drops its own Core Fragment and Inscribed Plate: 32 distinct Material templates, no Essence / Metal alias",
				function()
					local seen: { [string]: boolean } = {}
					for _, m in BossMaterials.List do
						expect(seen[m.item]).toBeNil()
						seen[m.item] = true
						local t = Items[m.item]
						expect(`{m.item} {t.kind}`).toBe(`{m.item} Material`)
						expect(t.materialId).toBeNil()
						local suffix = if m.role == "Core" then "Core Fragment" else "Inscribed Plate"
						expect(string.sub(t.displayName, -#suffix)).toBe(suffix)
						-- dropped by its boss's signature roll (a live, weighted entry)
						local live = false
						for _, e in poolOf(m.boss).entries do
							if e.item == m.item and e.weight > 0 and not e.excluded and not e.requiresChallenge then
								live = true
							end
						end
						expect(`{m.item} {live}`).toBe(`{m.item} true`)
						expect(m.commission.id).toBe(`GDE.Service.Material.{m.item}`)
						expect(table.find(Grimoire.ById.Arcana.entries, m.item) ~= nil).toBe(true)
					end
					expect(#BossMaterials.List).toBe(32)
				end
			)

			it(
				"Chapter F links: 4 Core Fragments feed the 12 bible masterworks, 28 are OB-F-04 gaps; the projects use them now",
				function()
					local withRecipes, gaps, recipes = 0, 0, 0
					for _, m in BossMaterials.List do
						if #m.masterworks > 0 then
							withRecipes += 1
							recipes += #m.masterworks
							expect(m.role).toBe("Core")
							expect(m.gap).toBeNil()
						else
							gaps += 1
							expect(m.gap).toBe("OB-F-04")
						end
					end
					expect(withRecipes).toBe(4)
					expect(recipes).toBe(12)
					expect(gaps).toBe(28)
					for _, project in GearProjects.List do
						local m = BossMaterials.ByItem[project.trophy]
						expect(`{project.id} {m ~= nil and #m.masterworks > 0}`).toBe(`{project.id} true`)
					end
				end
			)

			it(
				"collectibles unchanged: trophy (challenge only), diorama, emblem stay valuables, the Perfect Echo stays the jackpot share",
				function()
					for _, pool in BossPools.Signature.List do
						local total, echo = 0, nil
						for _, e in pool.entries do
							total += e.weight
							local name = Items[e.item] and Items[e.item].displayName or e.item
							if e.excluded then
								echo = e
							elseif
								string.find(name, "Witness Trophy", 1, true)
								or string.find(name, "Arena Diorama", 1, true)
								or string.find(name, "Recovered Emblem", 1, true)
							then
								expect(Items[e.item].kind).toBe("Valuable")
								expect(e.requiresChallenge == true).toBe(
									string.find(name, "Witness Trophy", 1, true) ~= nil
								)
							end
						end
						expect(total).toBe(8905)
						expect(echo.excluded).toBe("jackpot")
						expect(echo.weight).toBe(5)
					end
				end
			)

			it("the 16 Witness Seals are Grimoire Arcana entries (v9)", function()
				expect(Grimoire.ById.Arcana.version).toBe(9)
				for _, entry in BossGear.Bosses do
					expect(table.find(Grimoire.ById.Arcana.entries, `BossSeal_{entry.key}`) ~= nil).toBe(true)
				end
			end)
		end
	)
end
